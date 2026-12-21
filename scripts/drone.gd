extends Target
## Flies a curved route: spawn point -> random waypoint in the playfield -> off the top.

@export var drone_lookahead := 80.0
@export var flight_speed := 200.0
@export var steering_gain := 4.0
@export var max_steering_force := 350.0
## How far inside the playfield edges the waypoint is picked.
@export var waypoint_margin := 200.0

var route: Curve2D

func launch(spawn_point: Vector2, _toward_center: float) -> void:
	route = _generate_route(spawn_point)

func _physics_process(_delta: float) -> void:
	if route == null or broken:
		return
	var progress := route.get_closest_offset(global_position)
	var lookahead := minf(progress + drone_lookahead, route.get_baked_length())
	var target := route.sample_baked(lookahead)
	var desired_velocity := global_position.direction_to(target) * flight_speed
	var steering_force := (desired_velocity - linear_velocity) * steering_gain
	apply_central_force(steering_force.limit_length(max_steering_force))

func _generate_route(start_point: Vector2) -> Curve2D:
	var rect := Main.PLAYFIELD.grow(-waypoint_margin)
	var waypoint := Vector2(
		randf_range(rect.position.x, rect.end.x),
		randf_range(rect.position.y, rect.end.y)
	)
	var path := Curve2D.new()
	path.add_point(start_point)
	path.add_point(waypoint)
	path.add_point(Vector2(waypoint.x, Main.PLAYFIELD.size.y * -2))
	return path
