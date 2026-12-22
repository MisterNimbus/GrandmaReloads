class_name CockingIndicator
extends Sprite2D
## HUD picture of a hammer from behind: uncocked, cocking, cocked (amber light) and firing.
## Display only: the gun's signals drive it (see RevolverAmmoDisplay). Art and frame timing are from
## assets/sprites/Revolver/Ammo-Cocking-Animation/Revolver-Cocking-Godot-Handoff.md.

const UNCOCKED := 0
const COCKED := 6 ## Amber light on: ready to fire
const COCK_FRAMES: Array[int] = [0, 1, 2, 3, 4, 5, 6]
const FIRE_FRAMES: Array[int] = [7, 8, 9]
const DRY_FIRE_FRAMES: Array[int] = [7] ## Hammer falls without the flash (frame 7 has no light)
## Seconds per frame in the Aseprite file.
const DURATIONS: Array[float] = [0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.04, 0.06, 0.08]
## Seconds from the start of the cocking animation until frame COCKED shows, at the file's timing.
const COCK_LIT_TIME := 0.6
## Centre of the drawn art inside a 64x64 frame (it fills x 16-47, y 1-50).
const ART_CENTER := Vector2(32, 26)

const DEFAULT_SHEET := "res://assets/sprites/Revolver/Ammo-Cocking-Animation/cocking_indicator.png"

## 640x64 sheet, 10 frames side by side. Empty = DEFAULT_SHEET.
@export var sheet: Texture2D

var _tween: Tween

func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	centered = false
	offset = -ART_CENTER # The node's position is the middle of the drawn hammer

func _ready() -> void:
	texture = sheet if sheet else load(DEFAULT_SHEET)
	hframes = DURATIONS.size()
	frame = UNCOCKED

## Plays the cocking animation so the amber light comes on after `seconds` (the gun's cocking time).
func cock(seconds: float) -> void:
	_play(COCK_FRAMES, COCKED, COCK_LIT_TIME / seconds if seconds > 0.0 else 0.0)

## A round went off: hammer snaps forward and the slot flashes.
func fire() -> void:
	_play(FIRE_FRAMES, UNCOCKED, 1.0)

## The hammer fell on an empty or fired chamber: same motion, no flash.
func dry_fire() -> void:
	_play(DRY_FIRE_FRAMES, UNCOCKED, 1.0)

## Jumps straight to a state (e.g. the cylinder was opened while cocked).
func snap_to(cocked: bool) -> void:
	_stop()
	frame = COCKED if cocked else UNCOCKED

## speed 0 = jump to end_frame.
func _play(frames: Array[int], end_frame: int, speed: float) -> void:
	_stop()
	if speed <= 0.0:
		frame = end_frame
		return
	frame = frames[0]
	_tween = create_tween()
	for i in frames.size():
		_tween.tween_interval(DURATIONS[frames[i]] / speed)
		var next := frames[i + 1] if i + 1 < frames.size() else end_frame
		_tween.tween_callback(set_frame.bind(next))

func _stop() -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
