extends Node2D
class_name TargetManager
## Spawns targets from the current level's TargetSpawn list and resolves shots.
## Contains no per-target-type code: target behaviour lives in each Target's launch().

signal target_destroyed(points: int, at: Vector2)
## Emitted once per shot with how many targets it destroyed or damaged.
## Every shot: where it landed (the crosshair when it fired), its spread radius, how many it hit.
signal shot_landed(at: Vector2, radius: float, hit_count: int)
## kills = positions of the targets this shot destroyed; broken = those targets (still valid this
## frame, for their break sounds).
signal shot_resolved(hit_count: int, kills: Array[Vector2], broken: Array[Target])

## Hit radius for guns without spread.
const POINT_HIT_RADIUS := 4.0

## Each spawn is moved by a random amount up to this many pixels (each way, per axis) from its
## spawn point, so targets don't always start from the same few spots.
@export var spawn_jitter: Vector2 = Vector2(0, 120)

var _spawn_markers: Array[Marker2D] = []
## Timer -> TargetSpawn
var _timers: Dictionary = {}
## Series still being thrown (TargetSpawn.group_delay).
var _series: Array[Tween] = []
## TargetSpawn -> the side its latest spawn came from: 1 = left, -1 = right (TargetSpawn.alternate_sides).
var _last_sides: Dictionary = {}
var _resolving_shot: bool = false
var _shot_kills: Array[Vector2] = []

func _ready() -> void:
	# Every Marker2D child is a spawn point, so more can be added in the editor.
	for child in get_children():
		if child is Marker2D:
			_spawn_markers.append(child)

func configure(level: LevelData) -> void:
	stop()
	for timer in _timers:
		timer.queue_free()
	_timers.clear()
	_last_sides.clear()
	if level == null:
		return
	for entry in level.target_spawns:
		if entry == null or entry.scene == null:
			continue
		var timer := Timer.new()
		timer.one_shot = true
		add_child(timer)
		timer.timeout.connect(_on_spawn_timer_timeout.bind(timer))
		_timers[timer] = entry

func start() -> void:
	for timer: Timer in _timers:
		var entry: TargetSpawn = _timers[timer]
		var delay := entry.first_delay if entry.first_delay > 0.0 else _random_interval(entry)
		timer.start(delay)

func stop() -> void:
	for timer: Timer in _timers:
		timer.stop()
	for series in _series:
		series.kill()
	_series.clear()

## Spawns the entry's target, group or series. Returns the seconds until the last one is thrown.
func spawn(entry: TargetSpawn) -> float:
	if _spawn_markers.is_empty():
		push_warning("TargetManager has no Marker2D spawn points")
		return 0.0
	var spawn_point := _pick_spawn_point(entry)
	var center := spawn_point.global_position + Vector2(
		randf_range(-spawn_jitter.x, spawn_jitter.x), randf_range(-spawn_jitter.y, spawn_jitter.y))
	var toward_center := _toward_center(center)
	_last_sides[entry] = toward_center
	var count := randi_range(maxi(entry.group_size.x, 1), maxi(entry.group_size.x, entry.group_size.y))
	if entry.group_delay > 0.0:
		_launch(entry, center, toward_center)
		if count > 1:
			_start_series(entry, center, toward_center, count - 1)
		return entry.group_delay * (count - 1)
	var group: Array[Target] = []
	for place in _group_places(count, entry.group_spacing, toward_center):
		var target := _launch(entry, center + place, toward_center)
		if target == null:
			return 0.0
		if not group.is_empty():
			target.follow(group[0])
		for other in group: # Targets bounce off each other, which would scatter the group
			target.add_collision_exception_with(other)
		group.append(target)
	return 0.0

## A random spawn point; with alternate_sides one across from the entry's latest spawn, if there is any.
func _pick_spawn_point(entry: TargetSpawn) -> Marker2D:
	if entry.alternate_sides and _last_sides.has(entry):
		var across := _spawn_markers.filter(func(marker: Marker2D) -> bool:
			return _toward_center(marker.global_position) != _last_sides[entry])
		if not across.is_empty():
			return across.pick_random()
	return _spawn_markers.pick_random()

## The way to the middle of the screen: 1 = right (from the left side), -1 = left.
func _toward_center(at: Vector2) -> float:
	return 1.0 if at.x < Main.PLAYFIELD.get_center().x else -1.0

## Launches `count` more targets from the same spot, group_delay apart. stop() ends it early.
func _start_series(entry: TargetSpawn, at: Vector2, toward_center: float, count: int) -> void:
	_series = _series.filter(func(tween: Tween) -> bool: return tween.is_valid()) # Drop finished ones
	var series := create_tween()
	for i in count:
		series.tween_callback(_launch.bind(entry, at, toward_center)).set_delay(entry.group_delay)
	_series.append(series)

## Puts one new target of the entry's kind at `at` and sends it off. Null if its scene isn't a Target.
func _launch(entry: TargetSpawn, at: Vector2, toward_center: float) -> Target:
	var target := _make_target(entry)
	if target == null:
		return null
	add_child(target)
	target.global_position = at
	target.destroyed.connect(_on_target_destroyed)
	target.launch(at, toward_center)
	target.play_launch_sound()
	return target

## A target of the entry's kind with its overrides set, or null if its scene isn't a Target.
func _make_target(entry: TargetSpawn) -> Target:
	var node := entry.scene.instantiate()
	var target := node as Target
	if target == null:
		push_warning("TargetSpawn scene root must extend Target: " + entry.scene.resource_path)
		node.queue_free()
		return null
	for key in entry.property_overrides:
		target.set(key, entry.property_overrides[key])
	return target

## Where each of `count` targets that come at once starts, relative to the spawn point: on a circle with
## neighbours `spacing` apart, turned at random and kept off the screen. A single one is on the point.
func _group_places(count: int, spacing: float, toward_center: float) -> Array[Vector2]:
	if count <= 1:
		return [Vector2.ZERO]
	var radius := spacing / (2.0 * sin(PI / count))
	var turn := randf() * TAU
	var places: Array[Vector2] = []
	for i in count:
		places.append(Vector2(-toward_center * radius, 0) + Vector2.from_angle(turn + TAU * i / count) * radius)
	return places

func _on_spawn_timer_timeout(timer: Timer) -> void:
	var entry: TargetSpawn = _timers.get(timer)
	if entry == null:
		return
	timer.start(spawn(entry) + _random_interval(entry))

func _random_interval(entry: TargetSpawn) -> float:
	return randf_range(entry.interval.x, maxf(entry.interval.x, entry.interval.y))

func _on_target_destroyed(points: int, at: Vector2) -> void:
	if _resolving_shot:
		_shot_kills.append(at)
	target_destroyed.emit(points, at)

# Hit detection: a circle at the crosshair. Spread guns hit every target inside it.
func _on_weapon_manager_gun_fired(damage: int, spread_radius: float) -> void:
	var circle := CircleShape2D.new()
	circle.radius = maxf(spread_radius, POINT_HIT_RADIUS)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.transform = Transform2D(0.0, get_global_mouse_position())
	query.collide_with_bodies = true
	query.collide_with_areas = false

	var hit_count := 0
	_resolving_shot = true
	_shot_kills = []
	var broken: Array[Target] = []
	# A concave target is split into several shapes and can appear once per shape.
	var already_hit := {}
	for result in get_world_2d().direct_space_state.intersect_shape(query, 32):
		var target = result.collider
		if not target is Target or target.broken or already_hit.has(target):
			continue
		already_hit[target] = true
		target.hit(damage)
		if target.broken:
			broken.append(target)
		hit_count += 1
		if spread_radius <= 0.0:
			break
	_resolving_shot = false
	shot_landed.emit(query.transform.origin, spread_radius, hit_count)
	shot_resolved.emit(hit_count, _shot_kills, broken)
