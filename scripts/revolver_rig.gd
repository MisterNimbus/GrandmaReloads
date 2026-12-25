class_name RevolverRig
extends Node2D
## Layered revolver art seen from behind (see assets/sprites/Revolver/Revolver-Godot-Handoff.md).
## Purely visual: the minigame tells it the pose, the rounds and how far each one has slid out.
## Origin = top-left of the 512x832 Aseprite canvas; every position is in canvas pixels.
##
## Every part is a node in the scene, placed as the gun looks level with the cylinder swung out.
## Drag any of them there: the rig moves parts from where they were placed, it never replaces that.
## Node order is the draw order; the rounds sit between the cylinder layers so they come out of the holes.
## - Cylinder: its position is the cylinder's axis. Seat0-5 are rounds fully in, Slide0-5 rounds partly
##   out (art only in poses 2 and 3), numbered like the gun's chambers: 0 top, 1 upper-left,
##   2 upper-right, 3 lower-left, 4 lower-right, 5 bottom.
## - Chambers: one ChamberZone per hole, in the same order. Ejected rounds are added here too.
## - Poses: AnimationPlayer whose "tip" animation holds the four poses (time 0-3): every part's frame,
##   and the sprite offset that keeps each round on its hole. Scrub it to see a pose. It never moves
##   a node, so dragging a part moves it in every pose.
## - ClosedSpot, CraneHinge, Hand: markers for the motion.
## Motion: `swing` moves the cylinder on an arc around the crane hinge, `spin` turns it in the flat
## pose, and the cylinder's acceleration rocks the whole gun around the hand.

const CANVAS := Vector2(512, 832)
const POSES := 4 # 0 = flat, 1 = 30 deg, 2 = 45 deg, 3 = 60 deg
const LAST_POSE := POSES - 1
const FIRST_EJECT_POSE := 2 # shell/bullet art only exists in poses 2 and 3
const MIN_SLIDE := 6.0 # Below this the wide rim is clipped by the hole edge
const CLEAR_SLIDE := {2: 90.0, 3: 111.0} # Slide at which the bullet tip has left the hole

## Radius around the cylinder's axis a grab counts within.
const CYLINDER_RADIUS := 92.0
## Holes in clockwise order around the cylinder (top, upper-right, lower-right, bottom, ...).
const RING := [0, 2, 4, 5, 3, 1]
## Angle between two neighbouring holes.
const HOLE_STEP := TAU / 6.0
## Largest rock, so a hitch in the frame rate can't throw the gun around.
const MAX_ROCK := deg_to_rad(12.0)

## Chambers from the back of the draw order to the front. Release rounds in this order so a round
## that is already falling is never drawn over one still sliding past it.
const DROP_ORDER := [5, 3, 4, 1, 2, 0]

@export_category("Rocking")
## How hard the cylinder's moves rock the gun: degrees/s of gun spin per px/s the cylinder
## speeds up or stops. 0 = no rocking.
@export var inertia: float = 0.045
## How fast the wrist springs back (wobbles per second).
@export var rock_frequency: float = 3.5
## 0 = wobbles forever, 1 = settles without wobbling.
@export_range(0.0, 1.0) var rock_damping: float = 0.3

## Current pose, 0 (flat) to LAST_POSE (muzzle up).
var pose: int = 0:
	set(value):
		pose = clampi(value, 0, LAST_POSE)
		if is_node_ready():
			_poses.seek(pose, true)
			_refresh()
## 0 = swung out, 1 = closed. Tween it to swing the cylinder (in the flat pose).
var swing: float = 1.0:
	set(value):
		swing = value
		_refresh()
## Cylinder turn in radians, clockwise; only shown in the flat pose. Rounds turn with it.
var spin: float = 0.0:
	set(value):
		spin = value
		_refresh()
## Current rock of the whole gun (radians, clockwise).
var rock: float = 0.0

var _rounds: Array[int] = [0, 0, 0, 0, 0, 0] # Gun.Chamber values
var _slides: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _rock_speed: float = 0.0
var _base_position: Vector2
var _last_center: Vector2
var _last_velocity: Vector2 = Vector2.ZERO
var _seat_slots: Array[Sprite2D] = []
var _slide_slots: Array[Node2D] = []

# Where the parts are in the scene (flat pose, swung out).
var _center: Vector2 # Cylinder axis
var _arm_rest: Vector2
var _zones_rest: Vector2
var _zone_rest: Array[Vector2] = []
var _slide_rest: Array[Vector2] = []
var _seat_offset: Array[Vector2] = []

@onready var _poses: AnimationPlayer = $Poses
@onready var _cylinder: Node2D = $Cylinder
@onready var _arm: Sprite2D = $CraneArm
@onready var _zones: Node2D = $Chambers
## Cylinder axis while the gun is closed, hidden behind the shield.
@onready var _closed_spot: Vector2 = $ClosedSpot.position
## Crane hinge: the cylinder's axis swings around it between open and closed. Below the cylinder, so
## it arcs up and over like a real crane.
@onready var _hinge: Vector2 = $CraneHinge.position
## Where the hand holds the gun; the gun rocks around it.
@onready var _hand: Vector2 = $Hand.position

func _ready() -> void:
	_base_position = position
	_center = _cylinder.position
	_arm_rest = _arm.position
	_zones_rest = _zones.position
	_poses.assigned_animation = &"tip"
	_poses.seek(0.0, true)
	for chamber in _rounds.size():
		_seat_slots.append(_cylinder.get_node("Seat%d" % chamber))
		_slide_slots.append(_cylinder.get_node("Slide%d" % chamber))
		_slide_rest.append(_slide_slots[chamber].position)
		_seat_offset.append(_seat_slots[chamber].offset)
		_zone_rest.append((_zones.get_child(chamber) as ChamberZone).position)
	_poses.seek(pose, true)
	_refresh()
	_last_center = _cylinder_center()

func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	# The force that speeds up or stops the cylinder pushes the gun the other way, around the hand.
	var center := _cylinder_center()
	var velocity := (center - _last_center) / delta
	var change := velocity - _last_velocity
	_last_center = center
	_last_velocity = velocity
	var arm := (center - _hand).normalized()
	_rock_speed += deg_to_rad(inertia) * arm.cross(-change)
	# Damped spring back to rest (the wrist).
	var omega := TAU * rock_frequency
	_rock_speed -= (omega * omega * rock + 2.0 * rock_damping * omega * _rock_speed) * delta
	rock = clampf(rock + _rock_speed * delta, -MAX_ROCK, MAX_ROCK)
	if absf(rock) < 0.0002 and absf(_rock_speed) < 0.002:
		rock = 0.0 # Settled: back on whole pixels
		_rock_speed = 0.0
	var hand := _hand * scale
	rotation = rock
	position = _base_position + hand - hand.rotated(rock)

## Mouse position (global) -> cylinder angle around its axis, for turning it by dragging.
func angle_to_cylinder(global_point: Vector2) -> float:
	return (to_local(global_point) - _cylinder_center()).angle()

## True if global_point is on the cylinder.
func is_on_cylinder(global_point: Vector2) -> bool:
	return to_local(global_point).distance_to(_cylinder_center()) <= CYLINDER_RADIUS

## Cylinder centre on the canvas right now (flat-pose axis plus the swing).
func _cylinder_center() -> Vector2:
	return _center + _swing_offset()

## Offset from the swung-out spot: on an arc around the hinge (a spiral if the hinge isn't
## equally far from both ends).
func _swing_offset() -> Vector2:
	var open_arm := _center - _hinge
	var closed_arm := _closed_spot - _hinge
	var angle := open_arm.angle() + angle_difference(open_arm.angle(), closed_arm.angle()) * swing
	var radius := lerpf(open_arm.length(), closed_arm.length(), swing)
	return _hinge + Vector2.from_angle(angle) * radius - _center

## One Gun.Chamber value per hole. A SPENT round is drawn without its bullet.
func set_rounds(states: Array[int]) -> void:
	for i in mini(states.size(), _rounds.size()):
		_rounds[i] = states[i]
	_refresh()

## How far a round has slid out of its hole. Only visible from FIRST_EJECT_POSE up.
func set_slide(chamber: int, distance: float) -> void:
	_slides[chamber] = maxf(distance, 0.0)
	_refresh()

## Slide at which a round has fully left its hole in the current pose.
func clear_slide() -> float:
	return CLEAR_SLIDE.get(pose, 0.0)

func _refresh() -> void:
	if not is_node_ready():
		return # Set before the parts were read; _ready refreshes again
	var shift := _swing_offset().round() # Whole pixels, or seams show between the cylinder pieces
	var turn := spin if pose == 0 else 0.0
	_cylinder.position = _center + shift
	_cylinder.rotation = turn
	# The arm follows the cylinder up and down; only the part right of the cylinder's centre is drawn,
	# so it seems to extend and shorten.
	var cut := _center.x + shift.x - _arm_rest.x
	_arm.region_rect = Rect2(CANVAS.x * pose + cut, 0, CANVAS.x - cut, CANVAS.y)
	_arm.offset.x = cut
	_arm.position.y = _arm_rest.y + shift.y
	_zones.position = _zones_rest + shift
	for i in _rounds.size():
		var loaded := _rounds[i] != Gun.Chamber.EMPTY
		var sliding := pose >= FIRST_EJECT_POSE and _slides[i] >= MIN_SLIDE
		_seat_slots[i].visible = loaded and not sliding
		var slot := _slide_slots[i]
		slot.visible = loaded and sliding
		slot.position = _slide_rest[i] + Vector2(0, roundf(_slides[i]))
		slot.get_node("Bullet").visible = _rounds[i] == Gun.Chamber.LIVE
		# The pose moves the round's art with its hole; the zone follows.
		var hole := _zone_rest[i] + _seat_slots[i].offset - _seat_offset[i]
		_zones.get_child(i).position = _center + (hole - _center).rotated(turn)
