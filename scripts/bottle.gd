extends Target
## Thrown in an arc from the side of the screen.

@export var throw_speed_x: Vector2 = Vector2(500, 1200)
@export var throw_speed_y: Vector2 = Vector2(500, 1200)
@export var spin: float = 8.0

func launch(_spawn_point: Vector2, toward_center: float) -> void:
	linear_velocity = Vector2(
		toward_center * randf_range(throw_speed_x.x, throw_speed_x.y),
		-randf_range(throw_speed_y.x, throw_speed_y.y)
	)
	angular_velocity = randf_range(-spin, spin)
