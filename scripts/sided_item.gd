class_name SidedItem
extends InteractableItem
## Draggable item drawn from one of two angles: left_texture while left of middle_x,
## right_texture while right of it (e.g. a shotgun shell seen from either side of the gun).

@export var left_texture: Texture2D
@export var right_texture: Texture2D
## Screen x of the dividing line (the gun's centre line).
@export var middle_x: float = 960.0

func _process(_delta: float) -> void:
	if not sprite:
		return
	var texture := left_texture if global_position.x < middle_x else right_texture
	if texture and sprite.texture != texture:
		sprite.texture = texture
