extends Node2D
class_name Gun

signal trigger_pulled ## Emitted exactly when you click (for flash pans / trigger effects)
signal fired(damage: int, spread_radius: float) ## Emitted when the projectile actually fires
signal out_of_ammo
signal reload_requested(gun_id: String)
signal weapon_switched(crosshair: Texture2D)
signal ammo_changed(current: int, max_ammo: int)

## What is in a chamber/barrel. Firing turns LIVE into SPENT; a reload ejects SPENT (-> EMPTY)
## and loads EMPTY chambers (-> LIVE).
enum Chamber { EMPTY, LIVE, SPENT }

@export_category("Gun Stats")
@export var gun_id: String = "base_gun"
## Name shown in the HUD when there is no hud_icon.
@export var display_name: String = "Gun"
@export var max_ammo: int = 6
@export var damage: int = 10
@export var ignition_delay: float = 0.0 ## Set > 0.0 for Muzzleloader delay
@export var fire_delay: float = 0.5 
## Radius in pixels around the crosshair that gets hit. 0 = single target.
@export var spread_radius: float = 0.0

@export_category("Scoring")
## Points for each target this gun destroys.
@export var points_per_target: int = 1
## When one shot destroys 2+ targets, each one's points are multiplied by this (shotgun).
@export var multi_kill_multiplier: int = 1
## Combo: hitting shots less than this many seconds apart build a combo; 0 = no combo.
## Points are multiplied by the combo count (capped at max_combo_multiplier). A miss resets it.
@export var combo_window: float = 0.0
@export var max_combo_multiplier: int = 3

@export_category("Recoil")
@export var recoil_distance: float = 15.0 ## How far back it kicks per shot
@export var max_recoil_distance: float = 30.0 ## Max accumulation for automatic rapid fire
@export var recoil_kick_time: float = 0.05 ## How fast it snaps back (usually very quick)
@export var recoil_recovery_time: float = 0.25 ## How long it takes to settle back to normal
## Random screen shake added per shot, 0..1 (see ScreenShake on Main). 0 = none.
@export_range(0.0, 1.0) var screen_shake: float = 0.0
## Pixels the view jolts down per shot and springs back, like recoil (see ScreenShake). 0 = none.
@export var screen_kick: float = 0.0

@export_category("Visuals")
## Animated art, one row per aim direction. Unset = the three still textures below.
@export var view_model: GunViewModel
@export var view_model_straight_texture: Texture2D
@export var view_model_left_texture: Texture2D
@export var view_model_right_texture: Texture2D
@export var crosshair_texture: Texture2D 
## Shifts the sprite so it rotates from the stock/grip rather than the center
@export var sprite_offset: Vector2 = Vector2.ZERO

@export_category("Audio")
@export var shoot_sound: AudioStream
@export var empty_click_sound: AudioStream

@export_category("Reloading")
@export var reload_minigame_scene: PackedScene

@export_category("HUD")
## White side silhouette for the HUD's weapon list, tinted there. Unset = display_name as text.
@export var hud_icon: Texture2D
## Shows this gun's rounds in the HUD: a scene whose root extends AmmoDisplay
## (see scenes/ui/ammo/). Unset = a line of text.
@export var ammo_display_scene: PackedScene

var current_ammo: int ## Always the number of LIVE chambers
## One Chamber value per round the gun holds.
var chambers: Array[int] = []
var can_shoot: bool = true

## Bus/volume template for the gun's sounds (see _play_sound).
var audio_player: AudioStreamPlayer
## How many copies of one sound may ring at once (rapid fire overlapping its own tail).
const SOUND_POLYPHONY := 4
var _sound_players: Dictionary = {} ## AudioStream -> AudioStreamPlayer
var sprite: Sprite2D

## View model frame shown when no animation is playing (see set_view_rest).
var _view_rest: int = 0
var _view_tween: Tween

var sprite_original_position: Vector2
var recoil_tween: Tween

func _ready() -> void:
	chambers.clear()
	for i in max_ammo:
		chambers.append(Chamber.LIVE)
	current_ammo = max_ammo
	# Safely grab or create the Audio Player
	audio_player = get_node_or_null("AudioStreamPlayer")
	if not audio_player:
		audio_player = AudioStreamPlayer.new()
		audio_player.name = "AudioStreamPlayer"
		add_child(audio_player)
	
	# Safely grab or create the Sprite
	sprite = get_node_or_null("Sprite2D")
	if not sprite:
		sprite = Sprite2D.new()
		sprite.name = "Sprite2D"
		add_child(sprite)
	
	if view_model:
		sprite.texture = view_model.sheet
		sprite.hframes = view_model.columns()
		sprite.vframes = GunViewModel.Row.size()
	elif view_model_straight_texture:
		sprite.texture = view_model_straight_texture
		
	sprite_original_position = sprite.position

# Track the mouse every frame
func _process(_delta: float) -> void:
	if not is_visible_in_tree() or not sprite:
		return
	
	look_at(get_global_mouse_position())
	
	if view_model:
		sprite.frame_coords.y = _view_row()
		return

	if abs(global_rotation_degrees) > 100:
		sprite.texture = view_model_left_texture
	elif abs(global_rotation_degrees) < 80:
		sprite.texture = view_model_right_texture
	else:
		sprite.texture = view_model_straight_texture
		
func _view_row() -> GunViewModel.Row:
	if abs(global_rotation_degrees) > 100:
		return GunViewModel.Row.LEFT
	if abs(global_rotation_degrees) < 80:
		return GunViewModel.Row.RIGHT
	return GunViewModel.Row.CENTER

## Plays a view model animation once, then holds `rest`: the last frame of the animation named by
## it (e.g. &"cocked"). seconds = time until the rest frame shows; 0 = the art's own timing.
## Does nothing if the gun has no view model or no such animation.
func play_view(animation: StringName, rest: StringName, seconds: float = 0.0) -> void:
	if not view_model or not view_model.animations.has(animation):
		return
	set_view_rest(rest)
	var span: Vector2i = view_model.animations[animation]
	var frames := range(span.x, span.y + 1)
	if frames.back() == _view_rest:
		frames.pop_back() # The animation ends on the rest frame, which stays anyway
	var total := 0.0
	for frame: int in frames:
		total += view_model.durations[frame]
	if total <= 0.0:
		return
	var time_scale := seconds / total if seconds > 0.0 else 1.0
	_view_tween = create_tween()
	for frame: int in frames:
		_view_tween.tween_callback(_show_view_frame.bind(frame))
		_view_tween.tween_interval(view_model.durations[frame] * time_scale)
	_view_tween.tween_callback(func() -> void: _show_view_frame(_view_rest))

## Stops any view model animation and holds the last frame of the one named `rest`.
func set_view_rest(rest: StringName) -> void:
	if not view_model or not view_model.animations.has(rest):
		return
	if _view_tween and _view_tween.is_valid():
		_view_tween.kill()
	_view_rest = view_model.animations[rest].y
	_show_view_frame(_view_rest)

func _show_view_frame(frame: int) -> void:
	var empty := chambers.count(Chamber.EMPTY) == chambers.size()
	sprite.texture = view_model.empty_sheet if empty and view_model.empty_sheet else view_model.sheet
	sprite.frame_coords.x = frame

## Where shots leave the barrel (tracers start here): the "Muzzle" marker in the gun's scene.
func muzzle_position() -> Vector2:
	var muzzle := get_node_or_null("Muzzle") as Node2D
	return muzzle.global_position if muzzle else global_position

## The reload was left with the gun still open: snap it shut in the hands.
func show_closing() -> void:
	play_view(&"close", &"idle")

func equip() -> void:
	show()
	weapon_switched.emit(crosshair_texture)
	ammo_changed.emit(current_ammo, max_ammo)

func unequip() -> void:
	hide()

func try_fire() -> bool:
	if not can_shoot:
		return false
		
	if current_ammo <= 0:
		_play_sound(empty_click_sound)
		out_of_ammo.emit()
		return false
		
	_fire()
	return true

## Secondary trigger (right mouse). Guns that don't use it ignore it.
func try_fire_alt() -> bool:
	return false

## Copy of the chamber states (Chamber values). Reload minigames read this in setup().
func chamber_state() -> Array[int]:
	var state: Array[int] = []
	state.assign(chambers)
	return state

## Chamber states in the order the HUD shows them: the order they fire.
## Override for guns that fire in another order (see Revolver).
func display_chambers() -> Array[int]:
	return chamber_state()

## Index in display_chambers() of the round the next pull fires, or -1 for none
## (empty, or a trigger per barrel like the Shotgun).
func next_display_index() -> int:
	return chambers.find(Chamber.LIVE)

## Reload minigames hand back the chambers when they close.
func set_chamber_state(state: Array[int]) -> void:
	for i in chambers.size():
		chambers[i] = state[i] if i < state.size() else Chamber.EMPTY
	_sync_ammo()

## Marks the round that fires as SPENT. Default: the first LIVE chamber.
## Override to pick a specific chamber (see Shotgun).
func _consume_round() -> void:
	var index := chambers.find(Chamber.LIVE)
	if index >= 0:
		chambers[index] = Chamber.SPENT
	current_ammo = chambers.count(Chamber.LIVE)

func _sync_ammo() -> void:
	current_ammo = chambers.count(Chamber.LIVE)
	ammo_changed.emit(current_ammo, max_ammo)

func _fire() -> void:
	_consume_round()
	can_shoot = false
	ammo_changed.emit(current_ammo, max_ammo)
	
	# 1. Trigger pull (instant)
	trigger_pulled.emit()
	
	# 2. Wait for ignition delay (bypassed if 0.0)
	if ignition_delay > 0.0:
		await get_tree().create_timer(ignition_delay, false).timeout
	
	# 3. Actual firing
	_play_sound(shoot_sound)
	fired.emit(damage, spread_radius)
	_apply_recoil()
	
	# 4. Wait for mechanical cooldown
	await get_tree().create_timer(fire_delay, false).timeout
	can_shoot = true

func _apply_recoil() -> void:
	if not is_instance_valid(sprite):
		return
		
	# If a tween is already running (because of rapid fire), kill it!
	# This interrupts the recovery and lets us push the gun even further back from its current spot.
	if recoil_tween and recoil_tween.is_valid():
		recoil_tween.kill()
		
	recoil_tween = create_tween()
	
	# Calculate the target backward position. 
	# We use max() to cap it so an automatic weapon doesn't fly off the screen.
	var target_x = max(sprite.position.x - recoil_distance, sprite_original_position.x - max_recoil_distance)
	var target_pos = Vector2(target_x, sprite.position.y)
	
	# Step 1: The fast kick backward (happens in a tiny fraction of a second)
	recoil_tween.tween_property(sprite, "position", target_pos, recoil_kick_time).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	
	# Step 2: The smooth recovery back to normal. 
	# Tweens automatically queue sequentially, so this waits for Step 1 to finish.
	recoil_tween.tween_property(sprite, "position", sprite_original_position, recoil_recovery_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

## Each sound gets its own player (made on first use, with audio_player's bus and volume), so a
## new sound never cuts off one still ringing out: a cock doesn't silence the last shot's echo,
## and a quick follow-up shot overlaps the previous tail instead of chopping it.
func _play_sound(stream: AudioStream) -> void:
	if not stream or not is_instance_valid(audio_player):
		return
	var player: AudioStreamPlayer = _sound_players.get(stream)
	if not is_instance_valid(player):
		player = AudioStreamPlayer.new()
		player.stream = stream
		player.bus = audio_player.bus
		player.volume_db = audio_player.volume_db
		player.max_polyphony = SOUND_POLYPHONY
		add_child(player)
		_sound_players[stream] = player
	player.play()

func request_reload() -> void:
	if current_ammo < max_ammo:
		reload_requested.emit(gun_id)

## amount = -1 fills the gun; otherwise loads that many rounds into non-live chambers, in order.
func complete_reload(amount: int = -1) -> void:
	var to_load: int = chambers.size() if amount < 0 else amount
	for i in chambers.size():
		if to_load > 0 and chambers[i] != Chamber.LIVE:
			chambers[i] = Chamber.LIVE
			to_load -= 1
	_sync_ammo()
