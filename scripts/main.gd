class_name Main
extends Node
## Level controller: intro card -> 3-2-1 (unless turned off in the settings) -> timed play -> time up -> end screen.
## Reads the current LevelData from GameState and configures the managers from it.

enum State { INTRO, COUNTDOWN, PLAYING, ENDED }

const PLAYFIELD := Rect2(0, 0, 1920, 1080)

## Optional sounds (see docs/SOUNDS_NEEDED.md).
## Played on each of 3-2-1.
@export var countdown_sound: AudioStream
## Played on "Go!".
@export var go_sound: AudioStream
@export var time_up_sound: AudioStream
## Seconds "Time!" stays on screen before the end screen (longer if time_up_sound is longer).
@export var end_delay: float = 1.5
## In the last this-many seconds the timer pulses once per second (and the warning sounds play). 0 = off.
@export var warning_seconds: int = 10
## Looping sound (a ticking clock) heard through the last warning_seconds; stops at time up.
## Set, it replaces the once-per-second warning_sound.
@export var warning_loop: AudioStream
## Tick once per second in the last seconds, if warning_loop is unset. Unset = countdown_sound.
@export var warning_sound: AudioStream
## Played when the score reaches the pass mark, 2 stars or 3 stars.
@export var star_sound: AudioStream
## Callouts for reaching 1, 2 and 3 stars mid-level. Empty = no callout for that star.
@export var star_callouts: Array[String] = ["Passed!", "2 stars!", "3 stars!"]
## Looping background sound for the level (fades in; see GameState.play_ambience). Unset = silence.
@export var ambience: AudioStream
## Volume of the ambience, in dB (0 = as the file is).
@export var ambience_volume_db: float = 0.0

@onready var tooltip_label: Label = $TooltipLabel
@onready var background: TextureRect = $Background
@onready var viewport_rect: Rect2 = background.get_viewport_rect()
@onready var hud: Hud = $Hud
@onready var level_timer: Timer = $LevelTimer
@onready var sfx_player: AudioStreamPlayer = $SfxPlayer
@onready var weapon_manager: WeaponManager = $WeaponManager
@onready var target_manager: TargetManager = $TargetManager
@onready var pause_menu: PauseMenu = $PauseMenu
@onready var shot_feedback: ShotFeedback = $ShotFeedback
@onready var screen_shake: ScreenShake = get_node_or_null("ScreenShake")

var state: State = State.INTRO
var level: LevelData
var score: int = 0
## Combo state (see Gun.combo_window): current count, the gun building it, time of its last hit.
var combo: int = 0
var _combo_gun: Gun
var _last_combo_hit: float = -INF
var shots_fired: int = 0
var hits: int = 0
var reload_times: Array[float] = []
var initial_background_center: Vector2
var _last_warned_second: int = -1
## Stars already announced this level.
var _stars_reached: int = 0
## One player per sound (copies of SfxPlayer), so a tick doesn't cut off a star chime.
var _sfx_players: Dictionary = {} ## AudioStream -> AudioStreamPlayer

func _ready() -> void:
	for node in get_tree().get_nodes_in_group("interactables"):
		if node is InteractableItem:
			node.hover_started.connect(_on_item_hovered)
			node.hover_ended.connect(_clear_tooltip)

	# Keep the background where it is in the scene relative to the middle of the screen, which moves
	# when the window isn't 16:9
	background.position += (viewport_rect.size - PLAYFIELD.size) / 2.0
	initial_background_center = background.position

	level = GameState.current_level()
	if level == null:
		push_error("No level loaded; check GameState.LEVEL_PATHS")
		return

	weapon_manager.weapon_changed.connect(_on_weapon_changed)
	weapon_manager.ammo_changed.connect(_on_ammo_changed)
	weapon_manager.out_of_ammo.connect(hud.show_reload_prompt)
	weapon_manager.gun_fired.connect(_on_gun_fired)
	target_manager.shot_resolved.connect(_on_shot_resolved)
	target_manager.shot_landed.connect(_on_shot_landed)
	weapon_manager.reload_completed.connect(_on_reload_completed)
	level_timer.timeout.connect(_on_time_up)
	hud.intro_confirmed.connect(_start_countdown)

	weapon_manager.input_enabled = false
	weapon_manager.set_allowed_weapons(level.weapon_ids)
	target_manager.configure(level)

	hud.set_score(score, level.hits_for_stars)
	hud.set_time(level.time_limit)
	hud.show_intro(level)
	GameState.play_ambience(ambience, ambience_volume_db)

func _process(delta: float) -> void:
	_align_background(delta)
	if weapon_manager.is_minigame_open() and weapon_manager.current_gun:
		hud.show_reload(weapon_manager.current_gun, weapon_manager.active_minigame)
	if state == State.PLAYING:
		hud.set_time(level_timer.time_left)
		_warn_last_seconds()

func _unhandled_input(event: InputEvent) -> void:
	# Esc with a reload open is consumed by the minigame (it closes instead).
	if event.is_action_pressed("ui_cancel") and state == State.PLAYING and not pause_menu.visible and not weapon_manager.is_minigame_open():
		get_viewport().set_input_as_handled()
		pause_menu.open()
		return
	# Debug-only test helpers: F9 = +30 s, F10 = meet quota and end now.
	if OS.is_debug_build() and state == State.PLAYING and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F9:
			level_timer.start(level_timer.time_left + 30.0)
		elif event.keycode == KEY_F10:
			score = maxi(score, level.hits_for_stars.x)
			hud.set_score(score, level.hits_for_stars)
			level_timer.stop()
			_on_time_up()

func _start_countdown() -> void:
	state = State.COUNTDOWN
	if GameSettings.countdown:
		for n in [3, 2, 1]:
			hud.show_center_text(str(n))
			_play_sfx(countdown_sound)
			await get_tree().create_timer(1.0, false).timeout
	hud.show_center_text("Go!")
	_play_sfx(go_sound)
	_start_playing()
	await get_tree().create_timer(0.5, false).timeout
	if state == State.PLAYING:
		hud.hide_center_text()

func _start_playing() -> void:
	state = State.PLAYING
	weapon_manager.input_enabled = true
	target_manager.start()
	level_timer.start(level.time_limit)

func _on_time_up() -> void:
	if state != State.PLAYING:
		return
	state = State.ENDED
	weapon_manager.input_enabled = false
	weapon_manager.force_close_minigame()
	target_manager.stop()
	hud.set_time(0.0)
	hud.show_center_text("Time!")
	_stop_sfx(warning_loop)
	_play_sfx(time_up_sound)
	# Let the whole time-up sound ring out before the scene changes and cuts it.
	var delay := end_delay
	if time_up_sound:
		delay = maxf(delay, time_up_sound.get_length())
	await get_tree().create_timer(delay, false).timeout
	GameState.finish_level(score, shots_fired, hits, reload_times)

# --- Scoring ---

func _on_gun_fired(_damage: int, _spread: float) -> void:
	if state == State.PLAYING:
		shots_fired += 1
	var gun := weapon_manager.last_fired_gun
	if screen_shake and gun:
		screen_shake.add(gun.screen_shake)
		screen_shake.kick(gun.screen_kick)

func _on_ammo_changed(_current: int, _max_ammo: int) -> void:
	if weapon_manager.current_gun:
		hud.set_ammo(weapon_manager.current_gun)

func _on_shot_landed(at: Vector2, radius: float, hit_count: int) -> void:
	shot_feedback.add_shot(at, radius, hit_count > 0, weapon_manager.last_fired_gun)

## Scores the shot, then plays the broken targets' break sounds, pitched up by the combo it built.
func _on_shot_resolved(hit_count: int, kills: Array[Vector2], broken: Array[Target]) -> void:
	if state == State.PLAYING:
		_score_shot(hit_count, kills)
	for target in broken:
		if is_instance_valid(target):
			target.play_break_sound(combo if state == State.PLAYING else 0)

## Scores one shot using the firing gun's rules: points_per_target, multi-kill and combo.
func _score_shot(hit_count: int, kills: Array[Vector2]) -> void:
	if hit_count > 0:
		hits += 1
	var gun := weapon_manager.last_fired_gun
	if gun == null:
		return
	var multiplier := 1
	var tag := ""

	if gun != _combo_gun: # Firing another gun breaks the chain
		combo = 0
		_combo_gun = gun
	if gun.combo_window > 0.0:
		var now := level.time_limit - level_timer.time_left # Stops while paused
		if hit_count == 0:
			combo = 0
		else:
			combo = combo + 1 if combo > 0 and now - _last_combo_hit < gun.combo_window else 1
			_last_combo_hit = now
			multiplier = mini(combo, maxi(gun.max_combo_multiplier, 1))
			if combo > 1:
				tag += " Combo x%d" % multiplier

	if kills.size() >= 2 and gun.multi_kill_multiplier > 1:
		multiplier *= gun.multi_kill_multiplier
		tag += " Multi x%d" % gun.multi_kill_multiplier

	var each := gun.points_per_target * multiplier
	for at in kills:
		score += each
		hud.show_hit_popup("+%d%s" % [each, tag], at)
	hud.set_score(score, level.hits_for_stars)
	_announce_stars()

## Calls out the highest star the score has just reached (one callout if a shot jumps two).
func _announce_stars() -> void:
	var stars := 0
	for threshold in [level.hits_for_stars.x, level.hits_for_stars.y, level.hits_for_stars.z]:
		if score >= threshold:
			stars += 1
	if stars <= _stars_reached:
		return
	_stars_reached = stars
	var text: String = star_callouts[stars - 1] if stars <= star_callouts.size() else ""
	if not text.is_empty():
		hud.flash_center_text(text)
	_play_sfx(star_sound)

func _on_reload_completed(duration: float) -> void:
	if state == State.PLAYING:
		reload_times.append(duration)

func _on_weapon_changed(gun: Gun) -> void:
	hud.set_weapons(weapon_manager.weapons, gun)

# --- Helpers ---

## Once per second in the last warning_seconds: pulse the timer and tick
## (or keep warning_loop running through them).
func _warn_last_seconds() -> void:
	var left := ceili(level_timer.time_left)
	if left > warning_seconds:
		_stop_sfx(warning_loop) # Time added back (F9 debug key)
		return
	if left <= 0 or left == _last_warned_second:
		return
	_last_warned_second = left
	hud.pulse_time()
	if warning_loop:
		if not _sfx_player_for(warning_loop).playing:
			_play_sfx(warning_loop)
	else:
		_play_sfx(warning_sound if warning_sound else countdown_sound)

func _play_sfx(stream: AudioStream) -> void:
	if stream:
		_sfx_player_for(stream).play()

func _stop_sfx(stream: AudioStream) -> void:
	if stream and _sfx_players.has(stream):
		_sfx_players[stream].stop()

func _sfx_player_for(stream: AudioStream) -> AudioStreamPlayer:
	var player: AudioStreamPlayer = _sfx_players.get(stream)
	if not player:
		player = sfx_player.duplicate()
		player.stream = stream
		add_child(player)
		_sfx_players[stream] = player
	return player

func _on_item_hovered(hover_name: String) -> void:
	tooltip_label.text = hover_name

func _clear_tooltip(_item = null) -> void:
	tooltip_label.text = ""

func _align_background(delta: float) -> void:
	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	var mouse_offset = ((mouse_pos - viewport_rect.get_center()) / (viewport_rect.size / 2.0)).clamp(Vector2(-1, -1), Vector2(1, 1))
	var background_offset: Vector2 = background.size - viewport_rect.size
	var target_pos: Vector2 = initial_background_center - mouse_offset * background_offset / 2.0
	background.position = background.position.lerp(target_pos, 1.0 - exp(-5.0 * delta))
