@tool # Draws a sample while its own scene is open in the editor
class_name ReloadHint
extends Node2D
## The one visual guide every reload minigame uses: a big arrow moving in the swipe direction, or
## pulsing rings on the item to drag and on the places it goes. It only draws, so it never catches
## the mouse. Shapes are placeholders: assign textures, colours and sizes in reload_hint.tscn.

enum Mode { NONE, SWIPE, DRAG }

@export_group("Art")
## Arrow art, pointing RIGHT (it is rotated). Unset = drawn arrow.
@export var arrow_texture: Texture2D
## Ring art, scaled to the item. Unset = drawn circle.
@export var ring_texture: Texture2D
@export var color: Color = Color(1, 1, 1, 0.9)
@export var outline_color: Color = Color(0, 0, 0, 0.7)
@export var line_width: float = 8.0

@export_group("Swipe")
@export var swipe_arrow_size: Vector2 = Vector2(260, 150)
## How far the arrow travels and how long each pass takes.
@export var swipe_distance: float = 220.0
@export var swipe_time: float = 1.1

@export_group("Drag")
@export var drag_arrow_size: Vector2 = Vector2(110, 80)
@export var drag_time: float = 1.3
## How much the rings grow and how long one pulse takes.
@export var pulse_amount: float = 0.15
@export var pulse_time: float = 0.8

var _mode: Mode = Mode.NONE
var _time: float = 0.0
var _at: Vector2
var _direction: Vector2
var _tempo: float = 1.0
var _item: Node2D
var _item_radius: float
var _targets: Array[Node2D] = []
var _target_radius: float

@onready var cue_label: Label = $Cue

func _ready() -> void:
	if not Engine.is_editor_hint():
		clear()

func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		if get_tree().edited_scene_root == self:
			queue_redraw() # Shows Inspector changes right away
		return
	if _mode != Mode.NONE:
		_time += delta
		queue_redraw()

## An arrow around `at` that keeps moving in `direction`. tempo > 1 = faster (for flicks).
func show_swipe(at: Vector2, direction: Vector2i, tempo: float = 1.0) -> void:
	_start(Mode.SWIPE)
	_at = at
	_direction = Vector2(direction)
	_tempo = tempo

## Rings on the item and on every target, with an arrow travelling to the first target. While the
## player holds something, only the target rings stay.
func show_drag(item: Node2D, item_radius: float, targets: Array[Node2D], target_radius: float) -> void:
	_start(Mode.DRAG)
	_item = item
	_item_radius = item_radius
	_targets = targets
	_target_radius = target_radius

## A few words, for what a picture can't say ("Faster!").
func show_cue(text: String) -> void:
	cue_label.text = text
	cue_label.show()

func clear() -> void:
	_mode = Mode.NONE
	cue_label.hide()
	queue_redraw()

func _start(mode: Mode) -> void:
	_mode = mode
	_time = 0.0
	queue_redraw()

func _draw() -> void:
	if Engine.is_editor_hint():
		if get_tree().edited_scene_root == self:
			_draw_sample()
		return
	match _mode:
		Mode.SWIPE:
			var progress := fmod(_time * _tempo / swipe_time, 1.0)
			_draw_arrow(_at + _direction * swipe_distance * (smoothstep(0.0, 0.8, progress) - 0.5),
					_direction.angle(), swipe_arrow_size, _fade(progress))
		Mode.DRAG:
			_draw_drag()

## Editor only: one of each shape, so their look can be set up. In the game the reload screens place them.
func _draw_sample() -> void:
	_draw_arrow(Vector2(960, 430), 0.0, swipe_arrow_size, 1.0)
	_draw_ring(Vector2(1300, 780), 120.0)
	_draw_arrow(Vector2(960, 780), PI, drag_arrow_size, 1.0)
	_draw_ring(Vector2(660, 780), 45.0)

func _draw_drag() -> void:
	var pulse := 1.0 + pulse_amount * (0.5 + 0.5 * sin(_time * TAU / pulse_time))
	for target in _targets:
		if is_instance_valid(target):
			_draw_ring(target.global_position, _target_radius * pulse)
	if not is_instance_valid(_item) or InteractableItem.is_any_held(get_tree()):
		return
	var from := _item.global_position
	_draw_ring(from, _item_radius * pulse)
	if _targets.is_empty() or not is_instance_valid(_targets[0]):
		return
	# Travels in the gap between the two rings.
	var path := _targets[0].global_position - from
	var start := from + path.normalized() * (_item_radius + drag_arrow_size.x)
	var end := from + path - path.normalized() * (_target_radius + drag_arrow_size.x)
	if (end - start).dot(path) <= 0.0:
		return
	var progress := fmod(_time / drag_time, 1.0)
	_draw_arrow(start.lerp(end, smoothstep(0.0, 1.0, progress)), path.angle(), drag_arrow_size, _fade(progress))

## Fades in at the start of a pass and out at its end.
func _fade(progress: float) -> float:
	return minf(smoothstep(0.0, 0.15, progress), 1.0 - smoothstep(0.85, 1.0, progress))

func _draw_ring(at: Vector2, radius: float) -> void:
	if ring_texture:
		draw_texture_rect(ring_texture, Rect2(at - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), false, color)
		return
	draw_arc(at, radius, 0.0, TAU, 48, outline_color, line_width * 2.0, true)
	draw_arc(at, radius, 0.0, TAU, 48, color, line_width, true)

func _draw_arrow(center: Vector2, angle: float, size: Vector2, alpha: float) -> void:
	draw_set_transform(center, angle)
	var tint := Color(color, color.a * alpha)
	if arrow_texture:
		draw_texture_rect(arrow_texture, Rect2(-size / 2.0, size), false, tint)
	else:
		var half := size / 2.0
		var neck := half.x - half.y # Where the head begins
		var points := PackedVector2Array([
			Vector2(-half.x, -half.y * 0.4), Vector2(neck, -half.y * 0.4), Vector2(neck, -half.y),
			Vector2(half.x, 0), Vector2(neck, half.y), Vector2(neck, half.y * 0.4),
			Vector2(-half.x, half.y * 0.4)])
		draw_colored_polygon(points, tint)
		points.append(points[0])
		draw_polyline(points, Color(outline_color, outline_color.a * alpha), line_width / 2.0, true)
	draw_set_transform(Vector2.ZERO)
