class_name ShotgunMinigame
extends ChamberMinigame
## Swipe DOWN on the gun to break it open (fired barrels pop their spent shells with smoke),
## drag shells into the barrels, swipe UP to close it again (ends the reload).
##
## Z-order, back to front (z_index): Handle 0 -> Barrel 1 -> ejected Loose-Shell 2 ->
## Barrel-Open-Front-Z-Layer 3 -> Shell-Bottom / loaded rims 4 -> smoke 5.
## Chambers in scene order = barrels in Shotgun order: first LEFT, then RIGHT.

enum Step { CLOSED, OPENING, OPEN, CLOSING }

@export var swipe_zone: SwipeZone

@export_category("Animation")
## Barrel sprite whose texture steps through opening_frames.
@export var barrel_sprite: Sprite2D
## Closed -> fully open, e.g. Barrel-Straight, Starts-Opening, Mid-Opening, Open.
## The last frame is the open stage where shells can be loaded.
@export var opening_frames: Array[Texture2D] = []
## Loaded-shell overlays per opening frame for each barrel (null = none on that frame).
## On the last (open) frame each chamber's own LoadedVisual is shown instead.
@export var left_shell_frames: Array[Texture2D] = []
@export var right_shell_frames: Array[Texture2D] = []
@export var stage_shell_left: Sprite2D
@export var stage_shell_right: Sprite2D
## Shown only on the open frame, above ejected shells, below their rims.
@export var front_layer: CanvasItem
@export var frame_time: float = 0.06

@export_category("Sounds")
@export var open_sound: AudioStream
@export var eject_sound: AudioStream

var _step: Step = Step.CLOSED

func _ready() -> void:
	super._ready()
	if swipe_zone:
		swipe_zone.swiped.connect(_on_swiped)
	else:
		push_warning("ShotgunMinigame needs a swipe_zone")

func is_gun_open() -> bool:
	return _step != Step.CLOSED

func setup(gun: Gun) -> void:
	super.setup(gun)
	set_chambers_accepting(false)
	_show_frame(0)
	set_step(&"open")
	hint.show_swipe(swipe_zone.global_position, Vector2i.DOWN)

func _on_swiped(direction: Vector2i, _speed: float) -> void:
	if _step == Step.CLOSED and direction == Vector2i.DOWN:
		_step = Step.OPENING
		hint.clear()
		play_sound(open_sound)
		_play_frames(range(opening_frames.size()), _on_opened)
	elif _step == Step.OPEN and direction == Vector2i.UP:
		_step = Step.CLOSING
		set_chambers_accepting(false)
		hint.clear()
		var back := range(opening_frames.size())
		back.reverse()
		_play_frames(back, close_and_finish)

func _on_opened() -> void:
	_step = Step.OPEN
	var popped := false
	for chamber in _chambers:
		if chamber.state == Gun.Chamber.SPENT: # Fired barrel: the spent shell pops out
			eject_round(chamber, Vector2(0, -300), true)
			popped = true
	if popped:
		play_sound(eject_sound)
	set_chambers_accepting(true)
	_show_open_step()

func _on_chamber_filled() -> void:
	super._on_chamber_filled()
	_show_open_step()

## Load while a barrel is free, then close.
func _show_open_step() -> void:
	if not show_load_step():
		set_step(&"close")
		hint.show_swipe(swipe_zone.global_position, Vector2i.UP)

## Steps through frames on a tween (dies with the minigame if it is closed mid-animation).
func _play_frames(order: Array, done: Callable) -> void:
	var tween := create_tween()
	for index in order:
		tween.tween_callback(_show_frame.bind(index))
		tween.tween_interval(frame_time)
	tween.tween_callback(done)

func _show_frame(index: int) -> void:
	var last := opening_frames.size() - 1
	var open := index >= last
	if barrel_sprite and index <= last and index >= 0:
		barrel_sprite.texture = opening_frames[index]
	if front_layer:
		front_layer.visible = open
	set_chambers_visible(open)
	_show_stage_shell(stage_shell_left, left_shell_frames, index, 0, open)
	_show_stage_shell(stage_shell_right, right_shell_frames, index, 1, open)

func _show_stage_shell(sprite: Sprite2D, frames: Array[Texture2D], index: int, chamber: int, open: bool) -> void:
	if not sprite:
		return
	# Live and spent shells both sit in the barrel until it is fully open.
	var loaded := chamber < _chambers.size() and _chambers[chamber].state != Gun.Chamber.EMPTY
	var texture: Texture2D = frames[index] if index < frames.size() else null
	sprite.visible = loaded and not open and texture != null
	if sprite.visible:
		sprite.texture = texture
