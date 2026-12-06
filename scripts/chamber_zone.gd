class_name ChamberZone
extends DropZone
## One chamber/barrel that takes a single round. Optional children:
## "LoadedVisual" (shown when filled) and "EmptyVisual" (shown when empty).

signal chamber_filled

## Optional: scene (root extends EjectedRound) thrown out of this chamber by eject_round().
## Lets each chamber have its own art and direction, e.g. left/right shotgun barrels.
@export var ejected_round_scene: PackedScene
## Launch velocity for ejected_round_scene, in the parent's space. Zero = the minigame's default.
@export var eject_velocity: Vector2 = Vector2.ZERO

var filled: bool = false
## Off while the gun is closed; rounds dropped here are then rejected.
var accepting: bool = true:
	set(value):
		accepting = value
		input_pickable = value # No "Chamber" tooltip while the gun is closed

@onready var loaded_visual: CanvasItem = get_node_or_null("LoadedVisual")
@onready var empty_visual: CanvasItem = get_node_or_null("EmptyVisual")

func _ready() -> void:
	super._ready()
	set_filled(filled)

func set_filled(value: bool) -> void:
	filled = value
	if loaded_visual:
		loaded_visual.visible = filled
	if empty_visual:
		empty_visual.visible = not filled

func _can_accept(_item: InteractableItem) -> bool:
	return accepting and not filled

func _process_accepted_item(item: InteractableItem) -> void:
	set_filled(true)
	super._process_accepted_item(item)
	chamber_filled.emit()
