class_name RevolverAmmoDisplay
extends AmmoDisplay
## The revolver's cylinder seen from behind (the reload art and layering of RevolverRig), with a rim
## in every loaded hole. The top hole is the one under the hammer. Cocking turns the cylinder one
## hole; a trigger pull then greys the round on top once it has fired, like the real thing.
## The rims are children of the cylinder, so they turn with it.
## To the right of the cylinder a CockingIndicator shows the hammer: uncocked, cocked, firing.
## All of it is placed in the scene; Seat0-Seat5 are the rims, numbered like the gun's chambers.

## Seconds the cylinder takes to turn one hole. 0 = jump.
@export var turn_time: float = 0.12

var _seats: Array[Sprite2D] = [] # The rear face of a round, per chamber
var _angle: float = 0.0 # Cylinder rotation we are turning to, unwrapped (radians, clockwise)
var _shown: bool = false
var _turn: Tween
## Latest chamber states, applied once the cylinder has finished turning.
var _pending_states: Array[int] = []

@onready var _cylinder: Node2D = $Art/Cylinder
## Optional: without it the display just shows the cylinder.
@onready var _indicator: CockingIndicator = get_node_or_null("CockingIndicator")

func _ready() -> void:
	for chamber in RevolverRig.RING.size():
		_seats.append(_cylinder.get_node("Seat%d" % chamber))

func bind_gun(gun: Gun) -> void:
	if _indicator == null or not gun is Revolver:
		return
	var revolver := gun as Revolver
	revolver.hammer_cocked.connect(func() -> void: _indicator.cock(revolver.cock_time))
	revolver.hammer_fell.connect(func(live: bool) -> void:
		if live:
			_indicator.fire()
		else:
			_indicator.dry_fire())
	revolver.hammer_lowered.connect(_indicator.snap_to.bind(false))

func show_states(states: Array[int], current_chamber: int) -> void:
	_pending_states = states.duplicate()
	# Turn first; the rounds change when the turn ends (a fired round greys once it is on top).
	if not _turn_to(maxi(current_chamber, 0)) and not (_turn and _turn.is_running()):
		_apply_states()

func _apply_states() -> void:
	for chamber in _seats.size():
		var state: int = _pending_states[chamber] if chamber < _pending_states.size() else Gun.Chamber.EMPTY
		var seat := _seats[chamber]
		seat.visible = state != Gun.Chamber.EMPTY
		set_spent(seat, state == Gun.Chamber.SPENT)

## Turns the shortest way until `chamber` is at the top. Returns true if a turn tween started
## (it applies the pending states when it ends).
func _turn_to(chamber: int) -> bool:
	var ring_index := RevolverRig.RING.find(chamber)
	if ring_index < 0:
		return false
	# RING runs clockwise from the top, so turning back by the chamber's place brings it to the top.
	var target := -ring_index * RevolverRig.HOLE_STEP
	var turn := wrapf(target - _angle, -PI, PI)
	if _shown and is_zero_approx(turn):
		return false # Already there (or on the way): don't restart the turn
	_angle += turn
	if _turn and _turn.is_valid():
		_turn.kill()
	if not _shown or turn_time <= 0.0:
		_shown = true
		_cylinder.rotation = _angle
		return false
	_turn = create_tween()
	_turn.tween_property(_cylinder, "rotation", _angle, turn_time) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_turn.tween_callback(_apply_states)
	return true
