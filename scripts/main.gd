class_name Main
extends Node
## Level controller: intro card -> 3-2-1 -> timed play -> time up -> end screen.
## Reads the current LevelData from GameState and configures the managers from it.

enum State { INTRO, COUNTDOWN, PLAYING, ENDED }

const PLAYFIELD := Rect2(0, 0, 1920, 1080)

## Optional sounds (see docs/ASSETS_NEEDED.txt).
@export var countdown_sound: AudioStream
@export var time_up_sound: AudioStream
## Seconds "Time!" stays on screen before the end screen.
@export var end_delay: float = 1.5

@onready var tooltip_label: Label = $TooltipLabel
@onready var background: TextureRect = $Background
@onready var viewport_rect: Rect2 = background.get_viewport_rect()
@onready var hud: Hud = $Hud
@onready var level_timer: Timer = $LevelTimer
@onready var sfx_player: AudioStreamPlayer = $SfxPlayer
@onready var weapon_manager: WeaponManager = $WeaponManager
@onready var target_manager: TargetManager = $TargetManager
@onready var pause_menu: PauseMenu = $PauseMenu

var state: State = State.INTRO
var level: LevelData
var targets_destroyed: int = 0
var shots_fired: int = 0
var hits: int = 0
var reload_times: Array[float] = []
var initial_background_center: Vector2

func _ready() -> void:
	for node in get_tree().get_nodes_in_group("interactables"):
		if node is InteractableItem:
			node.hover_started.connect(_on_item_hovered)
			node.hover_ended.connect(_clear_tooltip)

	# Align background image to the center
	background.position = (viewport_rect.size - background.size) / 2.0
	initial_background_center = background.position

	level = GameState.current_level()
	if level == null:
		push_error("No level loaded; check GameState.LEVEL_PATHS")
		return

	weapon_manager.weapon_changed.connect(_on_weapon_changed)
	weapon_manager.ammo_changed.connect(hud.set_ammo)
	weapon_manager.out_of_ammo.connect(hud.show_reload_prompt)
	weapon_manager.gun_fired.connect(_on_gun_fired)
	target_manager.shot_resolved.connect(_on_shot_resolved)
	target_manager.target_destroyed.connect(_on_target_destroyed)
	weapon_manager.reload_completed.connect(_on_reload_completed)
	level_timer.timeout.connect(_on_time_up)
	hud.intro_confirmed.connect(_start_countdown)

	weapon_manager.input_enabled = false
	weapon_manager.set_allowed_weapons(level.weapon_ids)
	target_manager.configure(level)

	hud.set_targets(targets_destroyed, level.hits_for_stars.x)
	hud.set_time(level.time_limit)
	hud.show_intro(level)

func _process(delta: float) -> void:
	_align_background(delta)
	if state == State.PLAYING:
		hud.set_time(level_timer.time_left)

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
			targets_destroyed = maxi(targets_destroyed, level.hits_for_stars.x)
			hud.set_targets(targets_destroyed, level.hits_for_stars.x)
			level_timer.stop()
			_on_time_up()

func _start_countdown() -> void:
	state = State.COUNTDOWN
	for n in [3, 2, 1]:
		hud.show_center_text(str(n))
		_play_sfx(countdown_sound)
		await get_tree().create_timer(1.0, false).timeout
	hud.show_center_text("Go!")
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
	_play_sfx(time_up_sound)
	await get_tree().create_timer(end_delay, false).timeout
	GameState.finish_level(targets_destroyed, shots_fired, hits, reload_times)

# --- Scoring ---

func _on_gun_fired(_damage: int, _spread: float) -> void:
	if state == State.PLAYING:
		shots_fired += 1

func _on_shot_resolved(hit_count: int) -> void:
	if state == State.PLAYING and hit_count > 0:
		hits += 1

func _on_target_destroyed(_points: int, at: Vector2) -> void:
	if state != State.PLAYING:
		return
	targets_destroyed += 1
	hud.set_targets(targets_destroyed, level.hits_for_stars.x)
	hud.show_hit_popup("+1", at)

func _on_reload_completed(duration: float) -> void:
	if state == State.PLAYING:
		reload_times.append(duration)

func _on_weapon_changed(gun: Gun) -> void:
	hud.set_weapons(weapon_manager.weapons, gun)

# --- Helpers ---

func _play_sfx(stream: AudioStream) -> void:
	if stream:
		sfx_player.stream = stream
		sfx_player.play()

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
