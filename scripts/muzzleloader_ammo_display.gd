class_name MuzzleloaderAmmoDisplay
extends AmmoDisplay
## The muzzleloader's charge as a cut-away: black powder grains pile up as they are poured in the
## reload, then the ball drops onto them. On the shot (after the ignition delay) the powder turns
## to smoke and the ball accelerates out through the top. Everything is clipped to this control's
## rect: that is the border the ball leaves through.

@export var grain_texture: Texture2D
@export var ball_texture: Texture2D
@export var smoke_texture: Texture2D
## Size of the picture in screen pixels. Art outside it is clipped.
@export var frame_size: Vector2 = Vector2(56, 110)

@export_group("Powder")
## Grains in a full charge (the reload's powder count is scaled to this).
@export var full_grains: int = 30
@export var grains_per_row: int = 6
## Grain size on screen as a multiple of its texture size.
@export var grain_scale: float = 1.0
## Random shift of each grain from its place in the pile (pixels), so it looks poured.
@export var grain_jitter: float = 2.0
## Seconds a grain takes to fall onto the pile.
@export var grain_drop_time: float = 0.25

@export_group("Ball")
## Ball diameter on screen (pixels).
@export var ball_size: float = 40.0
## How far the ball sinks into the top of the pile (pixels).
@export var ball_sink: float = 3.0
## Seconds the ball takes to drop onto the powder.
@export var ball_drop_time: float = 0.3

@export_group("Shot")
## Seconds the ball takes to leave through the top (it speeds up the whole way).
@export var shot_time: float = 0.18
## Seconds the grains take to vanish into the smoke.
@export var burn_time: float = 0.08
@export var smoke_amount: int = 24
@export var smoke_lifetime: float = 1.0
## Smoke puff size on screen as a multiple of the smoke texture's size.
@export var smoke_scale: Vector2 = Vector2(2.0, 4.0)
@export var smoke_speed: Vector2 = Vector2(10.0, 40.0)

var _art: Node2D
var _grains: Array[Sprite2D] = []
var _grain_offsets: Array[Vector2] = []
var _ball: Sprite2D
var _gun: Gun
## The trigger was pulled (chamber SPENT) but the shot hasn't gone off yet: keep showing the charge.
var _awaiting_shot: bool = false
## Last show_gun() saw the gun loaded (so a change to fired means the trigger was pulled).
var _was_loaded: bool = false
var _firing: bool = false
var _initialized: bool = false

func _ready() -> void:
	clip_contents = true
	custom_minimum_size = frame_size
	_art = make_art_root()
	for i in full_grains:
		_grain_offsets.append(Vector2(randf_range(-grain_jitter, grain_jitter), randf_range(-grain_jitter, grain_jitter)))

func bind_gun(gun: Gun) -> void:
	_gun = gun
	gun.fired.connect(_on_fired)

func show_gun(gun: Gun) -> void:
	if _firing:
		return # The shot animation re-syncs when it ends
	var loaded := not gun.chambers.is_empty() and gun.chambers[0] == Gun.Chamber.LIVE
	if loaded:
		_awaiting_shot = false
		_was_loaded = true
		_set_charge(full_grains, true, _initialized)
	elif _was_loaded:
		# Loaded -> fired: the trigger was pulled. Keep the charge until the shot goes off (_on_fired).
		_was_loaded = false
		_awaiting_shot = true
	elif not _awaiting_shot:
		_set_charge(0, false, false) # e.g. a reload closed early: whatever was poured is lost
	_initialized = true

func show_reload(_gun: Gun, minigame: ReloadMinigame) -> void:
	if _firing:
		return
	_awaiting_shot = false
	_was_loaded = false
	var zone: MuzzleZone = minigame.get("muzzle_zone") as MuzzleZone
	if zone == null:
		return
	var fraction := float(zone.current_powder) / maxf(zone.required_powder_amount, 1)
	_set_charge(roundi(clampf(fraction, 0.0, 1.0) * full_grains), zone.has_ball, true)

func _has_charge() -> bool:
	return not _grains.is_empty() or _ball != null

## Shows `count` grains and the ball or not; new ones fall in when animate is on.
func _set_charge(count: int, ball: bool, animate: bool) -> void:
	count = clampi(count, 0, full_grains)
	while _grains.size() > count:
		_grains.pop_back().queue_free()
	while _grains.size() < count:
		var grain := Sprite2D.new()
		grain.texture = grain_texture
		grain.scale = Vector2.ONE * grain_scale
		grain.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var rest := _grain_rest(_grains.size())
		_art.add_child(grain)
		_grains.append(grain)
		_drop(grain, rest, grain_drop_time if animate else 0.0)
	if ball and _ball == null:
		_ball = Sprite2D.new()
		_ball.texture = ball_texture
		if ball_texture:
			_ball.scale = Vector2.ONE * ball_size / maxf(ball_texture.get_width(), 1)
		_art.add_child(_ball)
		_drop(_ball, _ball_rest(), ball_drop_time if animate else 0.0)
	elif not ball and _ball != null:
		_ball.queue_free()
		_ball = null

## Falls in from above the frame to `rest` (straight there if time is 0).
func _drop(item: Node2D, rest: Vector2, time: float) -> void:
	if time <= 0.0:
		item.position = rest
		return
	item.position = Vector2(rest.x, -ball_size)
	var tween := item.create_tween()
	tween.tween_property(item, "position", rest, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

## Where grain i lies in the pile: rows from the bottom, every other row shifted half a grain.
func _grain_rest(i: int) -> Vector2:
	var size := _grain_size()
	var per_row := maxi(grains_per_row, 1)
	var row := i / per_row
	var column := i % per_row
	var cell := frame_size.x / per_row
	var x := (column + 0.5 + (0.25 if row % 2 == 1 else -0.25)) * cell
	var y := frame_size.y - size.y * 0.5 - row * size.y * 0.8
	return Vector2(x, y) + (_grain_offsets[i] if i < _grain_offsets.size() else Vector2.ZERO)

## The ball sits on the top of the pile (a full charge, so it doesn't move while powder settles).
func _ball_rest() -> Vector2:
	var rows := ceili(float(full_grains) / maxi(grains_per_row, 1))
	var pile_top := frame_size.y - rows * _grain_size().y * 0.8
	return Vector2(frame_size.x * 0.5, pile_top - ball_size * 0.5 + ball_sink)

func _grain_size() -> Vector2:
	return (grain_texture.get_size() if grain_texture else Vector2(8, 8)) * grain_scale

func _on_fired(_damage: int, _spread: float) -> void:
	if not _has_charge():
		_awaiting_shot = false
		return
	_awaiting_shot = false
	_firing = true
	_spawn_smoke()
	for grain in _grains:
		var burn := grain.create_tween()
		burn.tween_property(grain, "modulate:a", 0.0, burn_time)
		burn.tween_callback(grain.queue_free)
	_grains.clear()
	var ball := _ball
	_ball = null
	if ball:
		var out := ball.create_tween()
		# Speeds up the whole way, so it bursts out through the top border.
		out.tween_property(ball, "position:y", -ball_size, shot_time) \
			.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
		out.tween_callback(ball.queue_free)
	await get_tree().create_timer(maxf(shot_time, burn_time), false).timeout
	_firing = false
	if is_instance_valid(_gun):
		show_gun(_gun)

## A burst of smoke from where the powder lay, drifting up and fading.
func _spawn_smoke() -> void:
	var pile_top := _grain_rest(maxi(_grains.size() - 1, 0)).y
	var bottom := frame_size.y
	var smoke := CPUParticles2D.new()
	smoke.texture = smoke_texture
	smoke.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	smoke.position = Vector2(frame_size.x * 0.5, (pile_top + bottom) * 0.5)
	smoke.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	smoke.emission_rect_extents = Vector2(frame_size.x * 0.45, maxf((bottom - pile_top) * 0.5, 2.0))
	smoke.one_shot = true
	smoke.explosiveness = 0.9
	smoke.amount = maxi(smoke_amount, 1)
	smoke.lifetime = smoke_lifetime
	smoke.direction = Vector2.UP
	smoke.spread = 25.0
	smoke.gravity = Vector2(0, -30)
	smoke.initial_velocity_min = smoke_speed.x
	smoke.initial_velocity_max = smoke_speed.y
	smoke.scale_amount_min = smoke_scale.x
	smoke.scale_amount_max = smoke_scale.y
	var fade := Gradient.new() # Only fades alpha out; color comes from the texture
	fade.set_color(0, Color(1, 1, 1, 0.9))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	smoke.color_ramp = fade
	_art.add_child(smoke)
	smoke.emitting = true
	smoke.finished.connect(smoke.queue_free)
