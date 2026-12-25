extends Target
## Flies a curved route: spawn point -> random waypoint in the playfield -> off the top.

@export var drone_lookahead := 80.0
@export var flight_speed := 200.0
@export var steering_gain := 4.0
@export var max_steering_force := 350.0
## How far inside the playfield edges the waypoint is picked.
@export var waypoint_margin := 200.0

@export_category("Hum")
## Looping motor sound while it flies (its import must loop). Panned with the drone.
@export var hum_sound: AudioStream
@export var hum_volume_db := 0.0
## Hum pitch at full acceleration (max_steering_force); 1.0 when coasting. It revs on turns.
@export var hum_max_pitch := 1.35
## How fast the pitch follows the acceleration (higher = snappier, lower = smoother).
@export var hum_pitch_response := 6.0
## Seconds the hum takes to fade in when it appears and out when it leaves the screen.
@export var hum_fade_time := 0.3
## When shot, the hum winds down to this pitch while it fades out.
@export var hum_death_pitch := 0.5
@export var hum_death_time := 0.5

var route: Curve2D
var _hum: AudioStreamPlayer2D
var _removing := false

func launch(spawn_point: Vector2, _toward_center: float) -> void:
	route = _generate_route(spawn_point)
	_start_hum()

## The leader's route, moved over by the distance between the two.
func follow(leader: Target) -> void:
	var offset := global_position - leader.global_position
	var lead_route: Curve2D = leader.get(&"route")
	for i in route.point_count:
		route.set_point_position(i, lead_route.get_point_position(i) + offset)

func _physics_process(delta: float) -> void:
	if route == null or broken:
		return
	var progress := route.get_closest_offset(global_position)
	var lookahead := minf(progress + drone_lookahead, route.get_baked_length())
	var target := route.sample_baked(lookahead)
	var desired_velocity := global_position.direction_to(target) * flight_speed
	var steering_force := ((desired_velocity - linear_velocity) * steering_gain).limit_length(max_steering_force)
	apply_central_force(steering_force)
	if _hum and max_steering_force > 0.0:
		# Acceleration = force / mass, so its share of the maximum is the force's share.
		var revs := steering_force.length() / max_steering_force
		var pitch := lerpf(1.0, hum_max_pitch, revs)
		_hum.pitch_scale = lerpf(_hum.pitch_scale, pitch, 1.0 - exp(-hum_pitch_response * delta))

func _start_hum() -> void:
	if not hum_sound:
		return
	_hum = _make_sound_player(hum_sound)
	_hum.volume_linear = 0.0
	# Start somewhere random in the loop so several drones don't drone in unison.
	_hum.play(randf() * hum_sound.get_length())
	_fade_hum(db_to_linear(hum_volume_db), hum_fade_time)

func _fade_hum(to_linear: float, seconds: float, to_pitch: float = -1.0) -> Tween:
	var tween := create_tween().set_parallel()
	tween.tween_property(_hum, "volume_linear", to_linear, seconds) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if to_pitch > 0.0:
		tween.tween_property(_hum, "pitch_scale", to_pitch, seconds) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	return tween

## Shot down: the motor winds down and fades while it breaks apart.
func _on_destroyed() -> void:
	if _hum:
		_fade_hum(0.0, hum_death_time, hum_death_pitch)
	super._on_destroyed()

## Leaving (flown off or broken): fade the hum out before freeing, so it never cuts off.
func _remove() -> void:
	if _removing:
		return
	_removing = true
	if _hum and _hum.playing and _hum.volume_linear > 0.0:
		_fade_hum(0.0, hum_fade_time).chain().tween_callback(queue_free)
	else:
		queue_free()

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
