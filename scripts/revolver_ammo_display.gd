class_name RevolverAmmoDisplay
extends AmmoDisplay
## The revolver's cylinder seen from behind (the reload art and layering of RevolverRig), with a rim
## in every loaded hole. The top hole is the one under the hammer. Cocking turns the cylinder one
## hole; a trigger pull then greys the round on top once it has fired, like the real thing.
## The rims are children of the cylinder, so they turn with it.
## To the right of the cylinder a CockingIndicator shows the hammer: uncocked, cocked, firing.

## Seconds the cylinder takes to turn one hole. 0 = jump.
@export var turn_time: float = 0.12
## Room reserved around the cylinder axis, in source pixels (the cylinder plus its rims).
@export var radius: float = 100.0

@export_group("Cocking indicator")
## Whole-number scale of the hammer art (pixel art: keep it a whole number). 0 = no indicator.
@export var cock_indicator_scale: int = 2
## Screen pixels between the cylinder and the hammer art.
@export var cock_indicator_gap: float = 12.0

var _art: Node2D
var _cylinder: Node2D
var _seats: Dictionary = {} # chamber -> Sprite2D (rear face of a round)
var _angle: float = 0.0 # Cylinder rotation we are turning to, unwrapped (radians, clockwise)
var _shown: bool = false
var _turn: Tween
## Latest chamber states, applied once the cylinder has finished turning.
var _pending_states: Array[int] = []
var _indicator: CockingIndicator

func _ready() -> void:
	_art = make_art_root()
	custom_minimum_size = Vector2.ONE * _cylinder_size()
	if cock_indicator_scale > 0:
		_indicator = CockingIndicator.new()
		_indicator.scale = Vector2.ONE * cock_indicator_scale
		add_child(_indicator)
		custom_minimum_size.x += cock_indicator_gap + _indicator_size().x
		custom_minimum_size.y = maxf(custom_minimum_size.y, _indicator_size().y)
	resized.connect(_center_art)
	_center_art()
	_cylinder = Node2D.new()
	_art.add_child(_cylinder)
	# Same back-to-front order as the reload rig, minus the gun body and the sliding slots.
	for entry: String in RevolverRig.DRAW_ORDER:
		if entry.begins_with("cylinder"):
			_add_sprite(entry, -RevolverRig.CYLINDER_CENTER)
		elif entry.begins_with("seat:"):
			var chamber := int(entry.get_slice(":", 1))
			var seat := _add_sprite("shell_bottom", -RevolverRig.SEATED_ANCHOR)
			seat.position = RevolverRig.HOLES[0][chamber] - RevolverRig.CYLINDER_CENTER
			_seats[chamber] = seat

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
	for chamber: int in _seats:
		var state: int = _pending_states[chamber] if chamber < _pending_states.size() else Gun.Chamber.EMPTY
		var seat: Sprite2D = _seats[chamber]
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

func _add_sprite(file: String, offset: Vector2) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = load(RevolverRig.DIR + file + ".png")
	sprite.hframes = RevolverRig.POSES
	sprite.frame = 0 # Flat pose
	sprite.centered = false
	sprite.offset = offset
	_cylinder.add_child(sprite)
	return sprite

## Cylinder on the left, hammer to its right, the pair centred in the control.
func _center_art() -> void:
	if not _art:
		return
	var width := _cylinder_size()
	if _indicator:
		width += cock_indicator_gap + _indicator_size().x
	var left := (size.x - width) / 2.0
	_art.position = Vector2(left + _cylinder_size() / 2.0, size.y / 2.0)
	if _indicator:
		# Whole pixels keep the pixel art crisp.
		_indicator.position = Vector2(left + _cylinder_size() + cock_indicator_gap + _indicator_size().x / 2.0, size.y / 2.0).round()

func _cylinder_size() -> float:
	return radius * 2.0 * display_scale

## Screen size of the drawn hammer art (32x50 source pixels).
func _indicator_size() -> Vector2:
	return Vector2(32, 50) * cock_indicator_scale
