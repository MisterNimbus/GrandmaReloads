class_name ScreenShake
extends Node
## Moves the playfield: everything not on a CanvasLayer, so the HUD and reload minigames stay still.
## Two effects, both driven by the firing gun (see Gun "Recoil"):
## - add(): random shake. Builds up from repeated shots (capped at 1) and dies off over time; the
##   offset grows with its square, so small values stay subtle.
## - kick(): the view jolts down by some pixels and springs back, like recoil. Kicks add up.

@export_group("Shake")
## Largest offset in pixels, at full shake (1.0).
@export var max_offset: float = 20.0
## Shake lost per second.
@export var decay: float = 2.0
## How quickly the shake wobbles. Higher = more jittery.
@export var frequency: float = 30.0

@export_group("Kick")
## Direction the view jolts in (screen pixels; +Y = down).
@export var kick_direction: Vector2 = Vector2.DOWN
## How fast the view springs back (1/s). Higher = shorter, snappier kick. A kick peaks after
## 1/kick_spring seconds and is mostly settled after about 5x that.
@export var kick_spring: float = 18.0
## Largest total kick in pixels, however many shots stack up.
@export var max_kick: float = 40.0

var _trauma: float = 0.0
var _time: float = 0.0
var _noise := FastNoiseLite.new()
var _kick: float = 0.0
var _kick_speed: float = 0.0

func _ready() -> void:
	_noise.seed = randi()
	_noise.frequency = 1.0

## amount: 0..1, added to the current shake.
func add(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)

## Jolts the view by about this many pixels along kick_direction, then springs back.
func kick(pixels: float) -> void:
	if pixels <= 0.0:
		return
	# Impulse for a critically damped spring: the offset peaks at exactly `pixels`.
	_kick_speed += pixels * kick_spring * exp(1.0)

func _process(delta: float) -> void:
	var kicking := absf(_kick) > 0.05 or absf(_kick_speed) > 0.5
	if _trauma <= 0.0 and not kicking:
		if _kick != 0.0:
			_kick = 0.0
			_kick_speed = 0.0
			_apply(Vector2.ZERO)
		return
	var offset := Vector2.ZERO
	if _trauma > 0.0:
		_trauma = maxf(_trauma - decay * delta, 0.0)
		_time += delta * frequency
		var strength := _trauma * _trauma * max_offset
		offset = Vector2(_noise.get_noise_2d(_time, 0.0), _noise.get_noise_2d(0.0, _time)) * strength
	if kicking:
		_step_kick(delta)
		offset += kick_direction.normalized() * _kick
	_apply(offset)

## Critically damped spring back to 0, in small steps so it stays stable at low frame rates.
func _step_kick(delta: float) -> void:
	var left := delta
	while left > 0.0:
		var step := minf(left, 1.0 / 120.0)
		left -= step
		_kick_speed += (-kick_spring * kick_spring * _kick - 2.0 * kick_spring * _kick_speed) * step
		_kick = clampf(_kick + _kick_speed * step, -max_kick, max_kick)

func _notification(what: int) -> void:
	# Don't leave the view off-centre behind the pause menu or in the next scene.
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_EXIT_TREE:
		_apply(Vector2.ZERO)

func _apply(offset: Vector2) -> void:
	if is_inside_tree():
		get_viewport().canvas_transform = Transform2D(0.0, offset)
