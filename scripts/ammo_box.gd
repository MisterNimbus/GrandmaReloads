@tool
class_name AmmoBox
extends AmmoSpawner
## An AmmoSpawner drawn as a full box: every round taken disappears from it. Refills when empty.
## The sheet has one cell per art layer, all the same size, in drawing order (back to front):
## back_layers cells of box, one cell per round, then the box parts in front of the rounds.
## The node's position is the middle of the rounds, so the hint ring lands on them.

@export var sheet: Texture2D:
	set(value):
		sheet = value
		queue_redraw()
## Size of one cell in the sheet.
@export var cell_size: Vector2i = Vector2i(247, 309):
	set(value):
		cell_size = value
		queue_redraw()
## Cells drawn behind the rounds.
@export var back_layers: int = 7:
	set(value):
		back_layers = value
		queue_redraw()
@export var round_count: int = 16:
	set(value):
		round_count = value
		queue_redraw()
## Cells drawn over the rounds.
@export var front_layers: int = 2:
	set(value):
		front_layers = value
		queue_redraw()
## Point in the cell that sits on the node's position.
@export var origin: Vector2 = Vector2(138, 204):
	set(value):
		origin = value
		queue_redraw()

## Indices of the rounds already taken out.
var _taken: Array[int] = []
var _image: Image

func _ready() -> void:
	if sheet and not Engine.is_editor_hint():
		_image = sheet.get_image()

func _draw() -> void:
	if not sheet:
		return
	for layer in back_layers + round_count + front_layers:
		if not (layer - back_layers) in _taken:
			draw_texture_rect_region(sheet, Rect2(-origin, cell_size), _cell(layer))

func _on_round_spawned(at: Vector2) -> void:
	var index := _round_at(to_local(at))
	if index < 0:
		return
	_taken.append(index)
	if _taken.size() >= round_count:
		_taken.clear()
	queue_redraw()

## The round drawn under a point, or the front-most one left if the click missed them all.
func _round_at(point: Vector2) -> int:
	var pixel := Vector2i((point + origin).floor())
	var on_cell := Rect2i(Vector2i.ZERO, cell_size).has_point(pixel)
	var front := -1
	for index in range(round_count - 1, -1, -1):
		if index in _taken:
			continue
		if front < 0:
			front = index
		if on_cell and _image and _image.get_pixelv(Vector2i(_cell(back_layers + index).position) + pixel).a > 0.0:
			return index
	return front

func _cell(layer: int) -> Rect2:
	@warning_ignore_start("integer_division")
	var columns := maxi(sheet.get_width() / cell_size.x, 1)
	return Rect2(Vector2i(layer % columns, layer / columns) * cell_size, cell_size)
