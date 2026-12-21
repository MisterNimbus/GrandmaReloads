class_name RevolverMinigame
extends ChamberMinigame
## Flick LEFT fast to swing the cylinder out, swipe DOWN to tip the gun so every round slides out,
## swipe UP to level it again, drag rounds in, swipe RIGHT to close it (ends the reload).

enum Step { CLOSED, OUT, DUMPING, EMPTIED, RAISING, HELD, CLOSING }

@export var swipe_zone: SwipeZone
@export var rig: RevolverRig
## Minimum speed (px/s) of the left flick that swings the cylinder out.
@export var flick_speed: float = 1800.0

@export_category("Animation")
## Seconds the cylinder takes to swing out or in.
@export var swing_time: float = 0.12
## Seconds per pose while the gun tips up or levels out.
@export var frame_time: float = 0.06
## Pull on sliding rounds (sprite px/s^2). Keep equal to the ejected round scene's gravity,
## so a round doesn't change speed as it leaves its hole.
@export var slide_gravity: float = 1800.0
## Longest random pause between two rounds starting to slide. 0 = all drop together.
@export var drop_stagger: float = 0.05
## Random sideways speed (sprite px/s) of a round leaving its hole.
@export var drop_scatter: float = 60.0
## Centre of the ejected round scene relative to the hole centre, at zero slide.
@export var round_center: Vector2 = Vector2(0, -43)

@export_category("Sounds")
@export var swing_out_sound: AudioStream
@export var dump_sound: AudioStream

var _step: Step = Step.CLOSED
## Swiped UP while rounds were still falling (one held "down then up" drag): level out right after.
var _raise_queued: bool = false

func _ready() -> void:
	super._ready()
	if swipe_zone:
		swipe_zone.swiped.connect(_on_swiped)
	else:
		push_warning("RevolverMinigame needs a swipe_zone")
	rig.cylinder_offset = rig.closed_offset

func setup(gun: Gun) -> void:
	super.setup(gun)
	_sync_rig()
	set_chambers_accepting(false)
	set_prompt("Flick LEFT fast to swing the cylinder out")

func _on_chamber_filled() -> void:
	super._on_chamber_filled()
	_sync_rig()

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
		Step.DUMPING:
			if direction == Vector2i.UP:
				_raise_queued = true
		Step.EMPTIED:
			if direction == Vector2i.UP:
				_raise()
		Step.HELD:
			if direction == Vector2i.RIGHT:
				_close()

func _swing_out() -> void:
	_step = Step.OUT
	play_sound(swing_out_sound)
	_swing_cylinder(Vector2.ZERO)
	set_prompt("Swipe DOWN to dump the shells")

func _dump() -> void:
	_step = Step.DUMPING
	set_prompt("")
	_play_poses(range(RevolverRig.POSES), _drop_rounds)

func _drop_rounds() -> void:
	var slide := rig.clear_slide()
	var fall_time := sqrt(2.0 * slide / slide_gravity)
	var tween := create_tween().set_parallel()
	var delay := 0.0
	for index: int in RevolverRig.DROP_ORDER:
		if _chambers[index].state == Gun.Chamber.EMPTY:
			continue # Live rounds fall out too
		# EASE_IN + QUAD from rest is constant acceleration.
		tween.tween_method(func(distance: float) -> void: rig.set_slide(index, distance), 0.0, slide, fall_time) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).set_delay(delay)
		tween.tween_callback(_release_round.bind(index, slide, slide_gravity * fall_time)).set_delay(delay + fall_time)
		delay += randf_range(0.0, drop_stagger)
	tween.chain().tween_callback(_on_dumped)
	play_sound(dump_sound)

## The round is out of its hole: swap the rig's sprite for a free-falling one at the same spot.
func _release_round(index: int, slide: float, speed: float) -> void:
	rig.set_slide(index, 0.0)
	var velocity := Vector2(randf_range(-drop_scatter, drop_scatter), speed)
	eject_round(_chambers[index], velocity, false, round_center + Vector2(0, slide))
	_sync_rig()

func _on_dumped() -> void:
	_step = Step.EMPTIED
	set_prompt("Swipe UP to hold the cylinder")
	if _raise_queued:
		_raise()

func _raise() -> void:
	_step = Step.RAISING
	set_prompt("")
	var back := range(RevolverRig.POSES)
	back.reverse()
	_play_poses(back, _on_raised)

func _on_raised() -> void:
	_step = Step.HELD
	set_chambers_accepting(true)
	set_prompt("Load rounds, then swipe RIGHT to close")

func _close() -> void:
	_step = Step.CLOSING
	set_chambers_accepting(false)
	set_prompt("")
	_swing_cylinder(rig.closed_offset)
	close_and_finish()

func _sync_rig() -> void:
	rig.set_rounds(result_chambers())

func _swing_cylinder(to: Vector2) -> void:
	create_tween().tween_property(rig, "cylinder_offset", to, swing_time) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## Steps through poses on a tween (dies with the minigame if it is closed mid-animation).
func _play_poses(order: Array, done: Callable) -> void:
	var tween := create_tween()
	for index: int in order:
		tween.tween_callback(func() -> void: rig.pose = index)
		tween.tween_interval(frame_time)
	tween.tween_callback(done)
