class_name RevolverMinigame
extends ChamberMinigame
## Flick LEFT fast to swing the cylinder out, swipe DOWN to tip the gun so every round slides out,
## swipe UP to level it again, drag rounds in, swipe RIGHT to close it (ends the reload).
## An empty gun skips the dump: it can be loaded as soon as it is open. A round dropped in while
## the gun is still tipped up slides straight back out.
## With can_turn_cylinder, dragging on the level, open cylinder turns it; let go and it clicks into
## the nearest notch. Rounds keep their chamber zone: a click moves the states one hole along.

enum Step { CLOSED, OUT, DUMPING, EMPTIED, RAISING, HELD, CLOSING }

@export var swipe_zone: SwipeZone
@export var rig: RevolverRig
## Minimum speed (px/s) of the left flick that swings the cylinder out.
@export var flick_speed: float = 1800.0
## Let the player turn the open cylinder by dragging on it.
@export var can_turn_cylinder: bool = false
## How much faster than a normal swipe hint the arrow for the opening flick moves.
@export var flick_hint_tempo: float = 2.2

@export_category("Animation")
## Seconds the cylinder takes to swing out or in.
@export var swing_time: float = 0.18
## Seconds the cylinder takes to click into the nearest notch after it is let go.
@export var snap_time: float = 0.12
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
## Played when a turned cylinder clicks into a notch.
@export var click_sound: AudioStream

var _step: Step = Step.CLOSED
## Swiped UP while rounds were still falling (one held "down then up" drag): level out right after.
var _raise_queued: bool = false
## Rounds currently sliding out of their holes, and which chambers they are in.
var _sliding: int = 0
var _sliding_chambers: Array[int] = []
var _turning: bool = false
var _last_turn_angle: float = 0.0
var _snap_tween: Tween

func _ready() -> void:
	super._ready()
	if swipe_zone:
		swipe_zone.swiped.connect(_on_swiped)
	else:
		push_warning("RevolverMinigame needs a swipe_zone")

func is_gun_open() -> bool:
	return _step != Step.CLOSED

func setup(gun: Gun) -> void:
	super.setup(gun)
	_sync_rig()
	set_chambers_accepting(false)
	set_step(&"open")
	_hint_swipe(Vector2i.LEFT, flick_hint_tempo)

func _on_chamber_filled() -> void:
	super._on_chamber_filled()
	_sync_rig()
	if _step == Step.HELD:
		_show_held_step()
	if rig.pose >= RevolverRig.FIRST_EJECT_POSE: # Tipped up: it won't stay in
		for index in _chambers.size():
			if _chambers[index].is_live() and not _is_sliding(index):
				_slide_out(index, 0.0)

func _input(event: InputEvent) -> void:
	super._input(event)
	if event.is_action_pressed("shoot"):
		_try_grab_cylinder()
	elif event.is_action_released("shoot") and _turning:
		_turning = false
		swipe_zone.suspended = false
		_snap_cylinder()
	elif event is InputEventMouseMotion and _turning:
		var angle := rig.angle_to_cylinder(_mouse())
		rig.spin += angle_difference(_last_turn_angle, angle)
		_last_turn_angle = angle

func _try_grab_cylinder() -> void:
	if not can_turn_cylinder:
		return
	if not (_step == Step.OUT or _step == Step.HELD) or rig.pose != 0 or rig.swing != 0.0:
		return
	if _is_item_in_hand() or not rig.is_on_cylinder(_mouse()):
		return
	if _snap_tween and _snap_tween.is_running(): # Caught mid-click: keep turning from here
		_snap_tween.kill()
	_turning = true
	_last_turn_angle = rig.angle_to_cylinder(_mouse())
	swipe_zone.suspended = true # Runs before the swipe zone sees the press (picking comes later)

## Clicks into the nearest notch, then moves each round's state that many holes along.
func _snap_cylinder() -> void:
	var steps := roundi(rig.spin / RevolverRig.HOLE_STEP)
	_snap_tween = create_tween()
	_snap_tween.tween_property(rig, "spin", steps * RevolverRig.HOLE_STEP, snap_time) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_snap_tween.tween_callback(_settle_cylinder)

## Finishes a turn at once: the rounds take their new chambers and the art goes back to unturned
## (it looks the same one notch on).
func _settle_cylinder() -> void:
	if _snap_tween and _snap_tween.is_running():
		_snap_tween.kill()
	_turning = false
	swipe_zone.suspended = false
	var steps := roundi(rig.spin / RevolverRig.HOLE_STEP)
	rig.spin = 0.0
	if steps == 0:
		return
	var old := result_chambers()
	var ring := RevolverRig.RING
	for j in ring.size():
		var to: int = ring[posmod(j + steps, ring.size())]
		_chambers[to].set_state(old[ring[j]])
	_sync_rig()
	if _step == Step.HELD:
		_show_held_step() # The free chambers moved
	play_sound(click_sound)

func _mouse() -> Vector2:
	return get_viewport().get_mouse_position()

func _is_item_in_hand() -> bool:
	for node in get_tree().get_nodes_in_group(InteractableItem.GROUP):
		var item := node as InteractableItem
		if item and (item.is_dragged or item.is_hovered):
			return true
	return false

func _on_swiped(direction: Vector2i, speed: float) -> void:
	match _step:
		Step.CLOSED:
			if direction == Vector2i.LEFT:
				if speed >= flick_speed:
					_swing_out()
				else:
					hint.show_cue("Faster!")
		Step.OUT:
			if direction == Vector2i.DOWN:
				_dump()
		Step.DUMPING:
			if direction == Vector2i.UP:
				_raise_queued = true
		Step.EMPTIED:
			if direction == Vector2i.UP:
				if _sliding > 0:
					_raise_queued = true # Let the rounds finish falling first
				else:
					_raise()
		Step.HELD:
			if direction == Vector2i.RIGHT:
				_close()

func _swing_out() -> void:
	play_sound(swing_out_sound)
	_swing_cylinder(0.0)
	if _chambers.all(func(c: ChamberZone) -> bool: return c.state == Gun.Chamber.EMPTY):
		_on_raised() # Nothing to dump: load straight away
		return
	_step = Step.OUT
	set_step(&"dump")
	_hint_swipe(Vector2i.DOWN)

func _dump() -> void:
	_settle_cylinder()
	_step = Step.DUMPING
	hint.clear()
	_play_poses(range(RevolverRig.POSES), _drop_rounds)

func _drop_rounds() -> void:
	set_chambers_accepting(true) # Rounds dropped in now slide straight back out
	var delay := 0.0
	for index: int in RevolverRig.DROP_ORDER:
		if _chambers[index].state == Gun.Chamber.EMPTY:
			continue # Live rounds fall out too
		_slide_out(index, delay)
		delay += randf_range(0.0, drop_stagger)
	var done := create_tween()
	done.tween_interval(_fall_time() + delay)
	done.tween_callback(_on_dumped)
	play_sound(dump_sound)

## Seconds a round takes to slide out of its hole, starting from rest.
func _fall_time() -> float:
	return sqrt(2.0 * rig.clear_slide() / slide_gravity)

## Slides a round out of its hole under gravity, then lets it fall free.
func _slide_out(index: int, delay: float) -> void:
	var slide := rig.clear_slide()
	var fall_time := _fall_time()
	_sliding += 1
	_sliding_chambers.append(index)
	var tween := create_tween()
	if delay > 0.0:
		tween.tween_interval(delay)
	# EASE_IN + QUAD from rest is constant acceleration.
	tween.tween_method(func(distance: float) -> void: rig.set_slide(index, distance), 0.0, slide, fall_time) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(_release_round.bind(index, slide, slide_gravity * fall_time))

func _is_sliding(index: int) -> bool:
	return index in _sliding_chambers

## The round is out of its hole: swap the rig's sprite for a free-falling one at the same spot.
func _release_round(index: int, slide: float, speed: float) -> void:
	_sliding -= 1
	_sliding_chambers.erase(index)
	rig.set_slide(index, 0.0)
	var velocity := Vector2(randf_range(-drop_scatter, drop_scatter), speed)
	eject_round(_chambers[index], velocity, false, round_center + Vector2(0, slide))
	_sync_rig()
	if _step == Step.EMPTIED and _raise_queued and _sliding == 0:
		_raise()

func _on_dumped() -> void:
	_step = Step.EMPTIED
	set_step(&"raise")
	_hint_swipe(Vector2i.UP)
	if _raise_queued and _sliding == 0:
		_raise()

func _raise() -> void:
	_raise_queued = false
	_step = Step.RAISING
	set_chambers_accepting(false)
	hint.clear()
	var back := range(RevolverRig.POSES)
	back.reverse()
	_play_poses(back, _on_raised)

func _on_raised() -> void:
	_step = Step.HELD
	set_chambers_accepting(true)
	_show_held_step()

## Load while a chamber is free, then close.
func _show_held_step() -> void:
	if not show_load_step():
		set_step(&"close")
		_hint_swipe(Vector2i.RIGHT)

func _hint_swipe(direction: Vector2i, tempo: float = 1.0) -> void:
	hint.show_swipe(swipe_zone.global_position, direction, tempo)

func _close() -> void:
	_settle_cylinder()
	_step = Step.CLOSING
	set_chambers_accepting(false)
	hint.clear()
	_swing_cylinder(1.0)
	close_and_finish()

func _sync_rig() -> void:
	rig.set_rounds(result_chambers())

## Opening is a flick that slows as the crane reaches its stop; closing speeds up and slams shut.
## The rig turns the starts and stops into the gun rocking in the hand.
func _swing_cylinder(to: float) -> void:
	var closing := to > rig.swing
	create_tween().tween_property(rig, "swing", to, swing_time) \
			.set_trans(Tween.TRANS_CUBIC if closing else Tween.TRANS_QUAD) \
			.set_ease(Tween.EASE_IN if closing else Tween.EASE_OUT)

## Steps through poses on a tween (dies with the minigame if it is closed mid-animation).
func _play_poses(order: Array, done: Callable) -> void:
	var tween := create_tween()
	for index: int in order:
		tween.tween_callback(func() -> void: rig.pose = index)
		tween.tween_interval(frame_time)
	tween.tween_callback(done)
