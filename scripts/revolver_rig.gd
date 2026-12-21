class_name RevolverRig
extends Node2D
## Layered revolver art seen from behind (see assets/sprites/Revolver/Revolver-Godot-Handoff.md).
## Purely visual: the minigame tells it the pose, the rounds and how far each one has slid out.
## Origin = top-left of the 512x832 Aseprite canvas; every position below is in canvas pixels.
## Needs a child "Chambers" holding one ChamberZone per hole, in HOLES order. The rig keeps the
## zones on their holes and draws that node (so also the ejected rounds) behind the grip.
## Motion: `swing` moves the cylinder on an arc around the crane hinge, `spin` turns it in the flat
## pose, and the cylinder's acceleration rocks the whole gun around the hand (rock_pivot).

const DIR := "res://assets/sprites/Revolver/reload/"
const CANVAS := Vector2(512, 832)
const POSES := 4 # 0 = flat, 1 = 30 deg, 2 = 45 deg, 3 = 60 deg
const LAST_POSE := POSES - 1
const FIRST_EJECT_POSE := 2 # shell/bullet art only exists in poses 2 and 3
const MIN_SLIDE := 6.0 # Below this the wide rim is clipped by the hole edge
const CLEAR_SLIDE := {2: 90.0, 3: 111.0} # Slide at which the bullet tip has left the hole

# Canvas pixel that sits on the hole centre.
const SHELL_ANCHOR := Vector2(150, 711) # shell and bullet
const SEATED_ANCHOR := Vector2(240, 711) # shell_bottom

# HOLES[pose][chamber]; chamber: 0 top, 1 upper-left, 2 upper-right, 3 lower-left, 4 lower-right, 5 bottom.
const HOLES := [
	[Vector2(189, 471), Vector2(140, 499), Vector2(237, 499), Vector2(140, 555), Vector2(237, 554), Vector2(189, 583)],
	[Vector2(189, 476), Vector2(140, 501), Vector2(237, 501), Vector2(140, 551), Vector2(237, 550), Vector2(189, 576)],
	[Vector2(189, 482), Vector2(140, 504), Vector2(237, 504), Vector2(140, 548), Vector2(237, 547), Vector2(189, 571)],
	[Vector2(189, 501), Vector2(140, 514), Vector2(237, 514), Vector2(140, 540), Vector2(237, 540), Vector2(189, 553)],
]
## Cylinder axis in the flat pose (spin turns around it) and the radius a grab counts within.
const CYLINDER_CENTER := Vector2(189, 527)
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

# Back to front. "seat:n" / "slide:n" are the two depth slots of chamber n (fully in / partly out).
const DRAW_ORDER := [
	"barrel", "crane_arm",
	"cylinder_1_bottom",
	"slide:5",
	"cylinder_2_lower",
	"seat:5", "slide:3", "slide:4",
	"cylinder_3_upper",
	"seat:3", "seat:4", "slide:1", "slide:2", "slide:0",
	"cylinder_4_top",
	"seat:0", "seat:1", "seat:2",
	"chambers",
	"shield", "frame", "grip",
]

## Where the cylinder sits while the gun is closed, relative to swung out: hidden behind the shield.
@export var closed_offset: Vector2 = Vector2(174, -44)
## Crane hinge (canvas px): the cylinder centre swings around it between open and closed.
## Below the cylinder, so it arcs up and over like a real crane.
@export var swing_pivot: Vector2 = Vector2(291, 563)

@export_category("Rocking")
## Where the hand holds the gun (canvas px); the gun rocks around it.
@export var rock_pivot: Vector2 = Vector2(365, 780)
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
var _gun_parts: Array[Sprite2D] = []
var _cylinder_parts: Array[Sprite2D] = []
var _cylinder: Node2D # Pivot at CYLINDER_CENTER holding the cylinder layers and rounds
var _arm: Sprite2D
var _rock_speed: float = 0.0
var _base_position: Vector2
var _last_center: Vector2
var _last_velocity: Vector2 = Vector2.ZERO
var _seat_slots: Dictionary = {}
var _slide_slots: Dictionary = {}

@onready var _zones: Node2D = $Chambers

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_base_position = position
	for entry: String in DRAW_ORDER:
		var on_cylinder := entry.begins_with("cylinder") or entry.begins_with("seat:") or entry.begins_with("slide:")
		if on_cylinder and not _cylinder:
			_cylinder = Node2D.new()
			add_child(_cylinder)
		var parent: Node = _cylinder if on_cylinder else self
		if entry == "chambers":
			move_child(_zones, -1)
		elif entry == "crane_arm":
			_arm = _add_sprite(entry, self, Vector2.ZERO)
			_arm.hframes = 1
			_arm.region_enabled = true
		elif entry.begins_with("seat:"):
			_seat_slots[int(entry.get_slice(":", 1))] = _add_sprite("shell_bottom", parent, -SEATED_ANCHOR)
		elif entry.begins_with("slide:"):
			var holder := Node2D.new()
			parent.add_child(holder)
			_add_sprite("bullet", holder, -SHELL_ANCHOR)
			_add_sprite("shell", holder, -SHELL_ANCHOR)
			_slide_slots[int(entry.get_slice(":", 1))] = holder
		else:
			var parts := _cylinder_parts if on_cylinder else _gun_parts
			parts.append(_add_sprite(entry, parent, Vector2.ZERO))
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
	var arm := (center - rock_pivot).normalized()
	_rock_speed += deg_to_rad(inertia) * arm.cross(-change)
	# Damped spring back to rest (the wrist).
	var omega := TAU * rock_frequency
	_rock_speed -= (omega * omega * rock + 2.0 * rock_damping * omega * _rock_speed) * delta
	rock = clampf(rock + _rock_speed * delta, -MAX_ROCK, MAX_ROCK)
	if absf(rock) < 0.0002 and absf(_rock_speed) < 0.002:
		rock = 0.0 # Settled: back on whole pixels
		_rock_speed = 0.0
	var hand := rock_pivot * scale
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
	return CYLINDER_CENTER + _swing_offset()

## Offset from the swung-out spot: on an arc around swing_pivot (a spiral if the pivot isn't
## equally far from both ends).
func _swing_offset() -> Vector2:
	var open_arm := CYLINDER_CENTER - swing_pivot
	var closed_arm := CYLINDER_CENTER + closed_offset - swing_pivot
	var angle := open_arm.angle() + angle_difference(open_arm.angle(), closed_arm.angle()) * swing
	var radius := lerpf(open_arm.length(), closed_arm.length(), swing)
	return swing_pivot + Vector2.from_angle(angle) * radius - CYLINDER_CENTER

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

func _add_sprite(file: String, parent: Node, offset: Vector2) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = load(DIR + file + ".png")
	sprite.hframes = POSES
	sprite.centered = false
	sprite.offset = offset
	parent.add_child(sprite)
	return sprite

func _refresh() -> void:
	if not is_node_ready() and _slide_slots.is_empty():
		return # Set before _ready built the sprites; _ready refreshes again
	var shift := _swing_offset().round() # Whole pixels, or seams show between the cylinder pieces
	var turn := spin if pose == 0 else 0.0
	for part in _gun_parts:
		part.frame = pose
	_cylinder.position = CYLINDER_CENTER + shift
	_cylinder.rotation = turn
	for part in _cylinder_parts:
		part.frame = pose
		part.position = -CYLINDER_CENTER
	# The arm follows the cylinder up and down; only the part right of the cylinder's centre is drawn,
	# so it seems to extend and shorten.
	_arm.region_rect = Rect2(CANVAS.x * pose + CYLINDER_CENTER.x + shift.x, 0,
			CANVAS.x - CYLINDER_CENTER.x - shift.x, CANVAS.y)
	_arm.offset.x = CYLINDER_CENTER.x + shift.x
	_arm.position.y = shift.y
	_zones.position = shift
	for i in _rounds.size():
		var hole: Vector2 = HOLES[pose][i]
		var loaded := _rounds[i] != Gun.Chamber.EMPTY
		var sliding := pose >= FIRST_EJECT_POSE and _slides[i] >= MIN_SLIDE
		var seat: Sprite2D = _seat_slots[i]
		seat.visible = loaded and not sliding
		seat.frame = pose
		seat.position = hole - CYLINDER_CENTER
		var slot: Node2D = _slide_slots[i]
		slot.visible = loaded and sliding
		slot.position = hole - CYLINDER_CENTER + Vector2(0, roundf(_slides[i]))
		for sprite: Sprite2D in slot.get_children():
			sprite.frame = pose
		slot.get_child(0).visible = _rounds[i] == Gun.Chamber.LIVE # Bullet
		if i < _zones.get_child_count():
			var zone := _zones.get_child(i) as ChamberZone
			if zone: # Ejected rounds are added here too
				zone.position = CYLINDER_CENTER + (hole - CYLINDER_CENTER).rotated(turn)
