class_name RevolverMinigame
extends ChamberMinigame
## Flick LEFT fast to swing the cylinder out, swipe DOWN to dump every shell, swipe UP to hold
## the cylinder, drag rounds in, swipe RIGHT to close it (ends the reload).

enum Step { CLOSED, OUT, EMPTIED, HELD, CLOSING }

@export var swipe_zone: SwipeZone
## Holds the ChamberZones; slides out from under the gun. Hidden while closed.
@export var cylinder: Node2D
## Where the swung-out cylinder sits, relative to its closed position.
@export var cylinder_out_offset: Vector2 = Vector2(-380, 0)
## Minimum speed (px/s) of the left flick that swings the cylinder out.
@export var flick_speed: float = 1800.0
@export var swing_out_sound: AudioStream
@export var dump_sound: AudioStream
## Velocity of dumped shells (px/s); a little random sideways is added.
@export var dump_velocity: Vector2 = Vector2(0, 250)

var _step: Step = Step.CLOSED
var _home: Vector2

func _ready() -> void:
	super._ready()
	if swipe_zone:
		swipe_zone.swiped.connect(_on_swiped)
	else:
		push_warning("RevolverMinigame needs a swipe_zone")
	if cylinder:
		_home = cylinder.position
		cylinder.hide()

func setup(gun: Gun) -> void:
	super.setup(gun)
	set_chambers_accepting(false)
	set_prompt("Flick LEFT fast to swing the cylinder out")

func _on_swiped(direction: Vector2i, speed: float) -> void:
	match _step:
		Step.CLOSED:
			if direction == Vector2i.LEFT:
				if speed >= flick_speed:
					_swing_out()
				else:
					set_prompt("Faster! Flick LEFT to swing the cylinder out")
		Step.OUT:
			if direction == Vector2i.DOWN:
				_dump()
		Step.EMPTIED:
			if direction == Vector2i.UP:
				_hold()
		Step.HELD:
			if direction == Vector2i.RIGHT:
				_close()

func _swing_out() -> void:
	_step = Step.OUT
	play_sound(swing_out_sound)
	if cylinder:
		cylinder.show()
		_move_cylinder(_home + cylinder_out_offset, 0.12)
	set_prompt("Swipe DOWN to dump the shells")

func _dump() -> void:
	_step = Step.EMPTIED
	play_sound(dump_sound)
	for chamber in _chambers:
		if chamber.state != Gun.Chamber.EMPTY: # Live rounds fall out too
			eject_round(chamber, dump_velocity + Vector2(randf_range(-120.0, 120.0), 0.0), false)
	if cylinder: # Tip down
		_move_cylinder(_home + cylinder_out_offset + Vector2(0, 60), 0.1)
	set_prompt("Swipe UP to hold the cylinder")

func _hold() -> void:
	_step = Step.HELD
	if cylinder:
		_move_cylinder(_home + cylinder_out_offset, 0.1)
	set_chambers_accepting(true)
	set_prompt("Load rounds, then swipe RIGHT to close")

func _close() -> void:
	_step = Step.CLOSING
	set_chambers_accepting(false)
	set_prompt("")
	if cylinder:
		var tween := _move_cylinder(_home, 0.1)
		tween.tween_callback(cylinder.hide)
	close_and_finish()

func _move_cylinder(to: Vector2, seconds: float) -> Tween:
	var tween := create_tween()
	tween.tween_property(cylinder, "position", to, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	return tween
