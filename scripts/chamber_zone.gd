class_name ChamberZone
extends DropZone
## One chamber/barrel that takes a single round. Optional children:
## "LoadedVisual" (shown when filled) and "EmptyVisual" (shown when empty).

signal chamber_filled

var filled: bool = false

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
	return not filled

func _process_accepted_item(item: InteractableItem) -> void:
	set_filled(true)
	super._process_accepted_item(item)
	chamber_filled.emit()
