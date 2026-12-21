class_name ChamberZone
extends DropZone
## One chamber/barrel that takes a single round. Its state is a Gun.Chamber value (EMPTY/LIVE/SPENT).
## Optional children: "LoadedVisual" (LIVE, and SPENT if there is no SpentVisual),
## "SpentVisual" (SPENT) and "EmptyVisual" (EMPTY).

signal chamber_filled

const GROUP := "chamber_zones"

## Optional: scene (root extends EjectedRound) thrown out of this chamber by eject_round().
## Lets each chamber have its own art and direction, e.g. left/right shotgun barrels.
@export var ejected_round_scene: PackedScene
## Launch direction in degrees (Godot angles: 0 = right, 90 = down, 270 = straight up).
@export var eject_angle_degrees: float = 270.0
## Launch speed (px/s, in the parent's space). 0 = use the minigame's default velocity.
@export var eject_speed: float = 0.0

var state: int = Gun.Chamber.EMPTY
## Off while the gun is closed; rounds dropped here are then rejected.
var accepting: bool = true:
	set(value):
		accepting = value
		input_pickable = value # No tooltip while the gun is closed

@onready var loaded_visual: CanvasItem = get_node_or_null("LoadedVisual")
@onready var spent_visual: CanvasItem = get_node_or_null("SpentVisual")
@onready var empty_visual: CanvasItem = get_node_or_null("EmptyVisual")

func _ready() -> void:
	super._ready()
	add_to_group(GROUP)
	set_state(state)

func is_live() -> bool:
	return state == Gun.Chamber.LIVE

func set_state(value: int) -> void:
	state = value
	var spent := state == Gun.Chamber.SPENT
	if spent_visual:
		spent_visual.visible = spent
	if loaded_visual:
		loaded_visual.visible = state == Gun.Chamber.LIVE or (spent and not spent_visual)
	if empty_visual:
		empty_visual.visible = state == Gun.Chamber.EMPTY

## Velocity for an ejected round, or Vector2.ZERO to use the minigame's default.
func get_eject_velocity() -> Vector2:
	if eject_speed <= 0.0:
		return Vector2.ZERO
	return Vector2.from_angle(deg_to_rad(eject_angle_degrees)) * eject_speed

func _can_accept(item: InteractableItem) -> bool:
	if not accepting or state != Gun.Chamber.EMPTY:
		return false
	# Dropped between chambers: only the nearest free one takes it.
	var my_distance := global_position.distance_squared_to(item.global_position)
	for node in get_tree().get_nodes_in_group(GROUP):
		var other := node as ChamberZone
		if other == null or other == self or not other.accepting or other.state != Gun.Chamber.EMPTY:
			continue
		if other.overlaps_body(item) and other.global_position.distance_squared_to(item.global_position) < my_distance:
			return false
	return true

func _process_accepted_item(item: InteractableItem) -> void:
	set_state(Gun.Chamber.LIVE)
	super._process_accepted_item(item)
	chamber_filled.emit()
