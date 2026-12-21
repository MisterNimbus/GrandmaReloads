class_name SwipeZone
extends Area2D
## Press the left mouse inside this area and drag: emits `swiped` each time the drag covers
## min_distance, so a held drag can chain swipes (down, then up...) without letting go.
## direction is one of Vector2i.LEFT/RIGHT/UP/DOWN (dominant axis); speed is px/s over the drag.
## Reload minigames use it for gestures like "swipe down to break the shotgun open".

signal swiped(direction: Vector2i, speed: float)

## Drag length (px) that counts as a swipe.
@export var min_distance: float = 120.0
## If the mouse rests (slower than this, px/s) mid-drag, the swipe restarts from there,
## so a pause before flicking doesn't lower the measured speed.
@export var rest_speed: float = 60.0

## While true, presses don't start swipes (e.g. the minigame is using this drag to turn a part).
var suspended: bool = false

var _dragging: bool = false
var _start_pos: Vector2
var _start_msec: int

func _ready() -> void:
	input_pickable = true

func _input_event(viewport: Viewport, event: InputEvent, _shape_idx: int) -> void:
	if event.is_action_pressed("shoot") and not suspended and not _is_item_held():
		_begin(viewport.get_mouse_position())

func _input(event: InputEvent) -> void:
	if not _dragging:
		return
	if event.is_action_released("shoot") or _is_item_held():
		_dragging = false
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		var pos := get_viewport().get_mouse_position()
		if motion.velocity.length() < rest_speed:
			_begin(pos)
			return
		var delta := pos - _start_pos
		if delta.length() < min_distance:
			return
		var seconds := maxf((Time.get_ticks_msec() - _start_msec) / 1000.0, 0.001)
		# Keep tracking from here so one held drag can chain gestures (e.g. down then up).
		_begin(pos)
		swiped.emit(_direction_of(delta), delta.length() / seconds)

func _begin(pos: Vector2) -> void:
	_dragging = true
	_start_pos = pos
	_start_msec = Time.get_ticks_msec()

func _direction_of(delta: Vector2) -> Vector2i:
	if absf(delta.x) >= absf(delta.y):
		return Vector2i.RIGHT if delta.x > 0 else Vector2i.LEFT
	return Vector2i.DOWN if delta.y > 0 else Vector2i.UP

func _is_item_held() -> bool:
	for node in get_tree().get_nodes_in_group(InteractableItem.GROUP):
		var item := node as InteractableItem
		if item and item.is_dragged:
			return true
	return false
