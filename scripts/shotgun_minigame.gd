class_name ShotgunMinigame
extends ChamberMinigame
## Swipe DOWN on the gun to break it open (empty barrels pop their spent shells with smoke),
## drag shells into the barrels, swipe UP to close it again (ends the reload).

enum Step { CLOSED, OPEN, CLOSING }

@export var swipe_zone: SwipeZone
## Gun sprite. Shows open_texture/closed_texture if set; otherwise it tilts as a placeholder.
@export var gun_visual: Sprite2D
@export var open_texture: Texture2D
@export var closed_texture: Texture2D
@export var open_tilt_degrees: float = 25.0
@export var open_sound: AudioStream
@export var eject_sound: AudioStream
## Launch velocity of popped shells (px/s); a little random sideways is added.
@export var eject_velocity: Vector2 = Vector2(0, -900)

var _step: Step = Step.CLOSED

func _ready() -> void:
	super._ready()
	if swipe_zone:
		swipe_zone.swiped.connect(_on_swiped)
	else:
		push_warning("ShotgunMinigame needs a swipe_zone")

func setup(gun: Gun) -> void:
	super.setup(gun)
	set_chambers_visible(false)
	set_chambers_accepting(false)
	_pose(false)
	set_prompt("Swipe DOWN on the gun to break it open")

func _on_swiped(direction: Vector2i, _speed: float) -> void:
	if _step == Step.CLOSED and direction == Vector2i.DOWN:
		_break_open()
	elif _step == Step.OPEN and direction == Vector2i.UP:
		_close()

func _break_open() -> void:
	_step = Step.OPEN
	play_sound(open_sound)
	_pose(true)
	set_chambers_visible(true)
	set_chambers_accepting(true)
	var popped := false
	for chamber in _chambers:
		if not chamber.filled: # Fired barrel: spent shell pops out
			eject_round(chamber, eject_velocity + Vector2(randf_range(-200.0, 200.0), 0.0), true)
			popped = true
	if popped:
		play_sound(eject_sound)
	set_prompt("Load shells, then swipe UP to close")

func _close() -> void:
	_step = Step.CLOSING
	set_chambers_accepting(false)
	set_chambers_visible(false)
	_pose(false)
	set_prompt("")
	close_and_finish()

func _pose(open: bool) -> void:
	if not gun_visual:
		return
	var texture := open_texture if open else closed_texture
	if texture:
		gun_visual.texture = texture
	if not open_texture: # No art yet: tilt to show the break
		var tween := create_tween()
		tween.tween_property(gun_visual, "rotation_degrees", open_tilt_degrees if open else 0.0, 0.12)
