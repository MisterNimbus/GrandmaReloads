class_name AmmoSpawner
extends Area2D
## A box/tray: clicking it spawns a round already held by the mouse.

@export var item_scene: PackedScene

func _input_event(viewport: Viewport, event: InputEvent, _shape_idx: int) -> void:
	if not item_scene or not event.is_action_pressed("shoot"):
		return
	var item := item_scene.instantiate() as InteractableItem
	if item == null:
		push_warning("AmmoSpawner item_scene must extend InteractableItem")
		return
	get_parent().add_child(item)
	item.global_position = viewport.get_mouse_position()
	# Picking runs a physics tick after _input; if the click was already released, don't stick the round to the cursor.
	item.is_dragged = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	viewport.set_input_as_handled()
