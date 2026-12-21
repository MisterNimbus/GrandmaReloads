class_name RevolverRig
extends Node2D
## Layered revolver art seen from behind (see assets/sprites/Revolver/Revolver-Godot-Handoff.md).
## Purely visual: the minigame tells it the pose, the rounds and how far each one has slid out.
## Origin = top-left of the 512x832 Aseprite canvas; every position below is in canvas pixels.
## Needs a child "Chambers" holding one ChamberZone per hole, in HOLES order. The rig keeps the
## zones on their holes and draws that node (so also the ejected rounds) behind the grip.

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
const CYLINDER_CENTER_X := 189.0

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

## Current pose, 0 (flat) to LAST_POSE (muzzle up).
var pose: int = 0:
	set(value):
		pose = clampi(value, 0, LAST_POSE)
		_refresh()
## Zero = swung out, closed_offset = closed. Tween it to swing the cylinder (in the flat pose).
var cylinder_offset: Vector2 = Vector2.ZERO:
	set(value):
		cylinder_offset = value
		_refresh()

var _rounds: Array[int] = [0, 0, 0, 0, 0, 0] # Gun.Chamber values
var _slides: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _gun_parts: Array[Sprite2D] = []
var _cylinder_parts: Array[Sprite2D] = []
var _arm: Sprite2D
var _seat_slots: Dictionary = {}
var _slide_slots: Dictionary = {}

@onready var _zones: Node2D = $Chambers

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for entry: String in DRAW_ORDER:
		if entry == "chambers":
			move_child(_zones, -1)
		elif entry == "crane_arm":
			_arm = _add_sprite(entry, self, Vector2.ZERO)
			_arm.hframes = 1
			_arm.region_enabled = true
		elif entry.begins_with("seat:"):
			_seat_slots[int(entry.get_slice(":", 1))] = _add_sprite("shell_bottom", self, -SEATED_ANCHOR)
		elif entry.begins_with("slide:"):
			var holder := Node2D.new()
			add_child(holder)
			_add_sprite("bullet", holder, -SHELL_ANCHOR)
			_add_sprite("shell", holder, -SHELL_ANCHOR)
			_slide_slots[int(entry.get_slice(":", 1))] = holder
		else:
			var parts := _cylinder_parts if entry.begins_with("cylinder") else _gun_parts
			parts.append(_add_sprite(entry, self, Vector2.ZERO))
	_refresh()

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
	var shift := cylinder_offset.round() # Whole pixels, or seams show between the cylinder pieces
	for part in _gun_parts:
		part.frame = pose
	for part in _cylinder_parts:
		part.frame = pose
		part.position = shift
	# The arm stays put; only the part right of the moving cylinder's centre is drawn, so it seems to extend.
	_arm.region_rect = Rect2(CANVAS.x * pose + CYLINDER_CENTER_X + shift.x, 0,
			CANVAS.x - CYLINDER_CENTER_X - shift.x, CANVAS.y)
	_arm.offset.x = CYLINDER_CENTER_X + shift.x
	_zones.position = shift
	for i in _rounds.size():
		var hole: Vector2 = HOLES[pose][i]
		var loaded := _rounds[i] != Gun.Chamber.EMPTY
		var sliding := pose >= FIRST_EJECT_POSE and _slides[i] >= MIN_SLIDE
		var seat: Sprite2D = _seat_slots[i]
		seat.visible = loaded and not sliding
		seat.frame = pose
		seat.position = hole + shift
		var slot: Node2D = _slide_slots[i]
		slot.visible = loaded and sliding
		slot.position = hole + shift + Vector2(0, roundf(_slides[i]))
		for sprite: Sprite2D in slot.get_children():
			sprite.frame = pose
		slot.get_child(0).visible = _rounds[i] == Gun.Chamber.LIVE # Bullet
		if i < _zones.get_child_count():
			var zone := _zones.get_child(i) as ChamberZone
			if zone: # Ejected rounds are added here too
				zone.position = hole
