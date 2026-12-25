class_name ShotFeedback
extends Node2D
## Shows where each shot landed: a fading impact mark (pellet specks + spread ring for spread guns)
## and a faint tracer from the gun to each bullet or pellet. Lets players see if they were early or late.
## Visuals are placeholders: assign textures/colours in the Inspector.

## Seconds an impact mark stays visible (fades out).
@export var mark_lifetime: float = 1.0
## Optional sprite drawn at each impact (bullet hole / dust puff). Unset = drawn circle.
@export var impact_texture: Texture2D
@export var impact_size: float = 14.0
## Colour (and alpha) for shots that hit vs missed.
@export var hit_color: Color = Color(1, 1, 1, 1)
@export var miss_color: Color = Color(1, 1, 1, 0.6)
## Spread guns: how many pellet specks to scatter inside the spread circle.
@export var pellet_count: int = 9
@export var show_spread_ring: bool = true

@export_group("Tracer")
@export var show_tracer: bool = true
@export var tracer_lifetime: float = 0.12
@export var tracer_width: float = 1.5
## Strength at the impact end; the line fades to nothing at the muzzle. Times the hit/miss alpha.
@export_range(0.0, 1.0) var tracer_opacity: float = 0.35

var _marks: Array[Dictionary] = []

## Called once per shot. at = impact point, radius = gun spread (0 = single bullet).
func add_shot(at: Vector2, radius: float, hit: bool, gun: Gun) -> void:
	var pellets: Array[Vector2] = []
	if radius > 0.0:
		for i in pellet_count:
			# Uniform point in the spread circle
			pellets.append(at + Vector2.from_angle(randf() * TAU) * radius * sqrt(randf()))
	else:
		pellets.append(at)
	var muzzle := at
	if is_instance_valid(gun):
		muzzle = gun.muzzle_position()
	_marks.append({"at": at, "radius": radius, "pellets": pellets, "hit": hit,
		"muzzle": muzzle, "age": 0.0})
	queue_redraw()

func _process(delta: float) -> void:
	if _marks.is_empty():
		return
	for mark in _marks:
		mark.age += delta
	_marks.assign(_marks.filter(func(m: Dictionary) -> bool: return m.age < mark_lifetime))
	queue_redraw()

func _draw() -> void:
	for mark in _marks:
		var base: Color = hit_color if mark.hit else miss_color
		var fade: float = 1.0 - mark.age / mark_lifetime
		var color := Color(base, base.a * fade)
		var local_at := to_local(mark.at)
		if show_tracer and mark.age < tracer_lifetime:
			var tracer_fade: float = 1.0 - mark.age / tracer_lifetime
			# Clear at the muzzle, so a spread gun's lines don't pile up into a bright spot there
			var tracer_colors := PackedColorArray([Color(base, 0.0),
				Color(base, base.a * tracer_opacity * tracer_fade)])
			for pellet in mark.pellets:
				draw_polyline_colors(PackedVector2Array([to_local(mark.muzzle), to_local(pellet)]),
					tracer_colors, tracer_width, true)
		if show_spread_ring and mark.radius > 0.0:
			draw_arc(local_at, mark.radius, 0.0, TAU, 32, color, 2.0)
		var size: float = impact_size if mark.radius <= 0.0 else impact_size * 0.5
		for pellet in mark.pellets:
			var p := to_local(pellet)
			if impact_texture:
				draw_texture_rect(impact_texture, Rect2(p - Vector2.ONE * size / 2.0, Vector2.ONE * size), false, color)
			else:
				draw_circle(p, size / 2.0, color)
