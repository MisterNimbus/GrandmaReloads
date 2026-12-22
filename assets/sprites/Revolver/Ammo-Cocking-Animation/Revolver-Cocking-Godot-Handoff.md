# Revolver cocking indicator: Godot handoff

Source file: `C:\Users\ticar\Desktop\ASEPRITE\Revolver-Cocking-Improved.aseprite`

A small HUD indicator showing the revolver's state: **uncocked**, **cocked** (ready to fire) or **firing**. It shows the hammer from behind, sitting in a slot in the frame. The hammer drops down the slot as it is cocked, which uncovers a circle that lights up amber. On firing, the hammer snaps back up and the slot edge flashes.

This is separate from the large revolver with the swing-out cylinder, which is covered by `Revolver-Godot-Handoff.md`.

## Frames

Canvas 64x64, 10 frames. **Aseprite counts frames from 1, Godot from 0.** The rest of this document uses Godot numbers.

| Godot frame | Aseprite frame | Duration | What it shows |
|---|---|---|---|
| 0 | 1 | 100 ms | Uncocked, resting |
| 1-4 | 2-5 | 100 ms each | Hammer moving down |
| 5 | 6 | 100 ms | Almost cocked, circle glows dimly |
| 6 | 7 | 100 ms | Fully cocked, circle lit amber |
| 7 | 8 | 40 ms | Fire: hammer on its way back up |
| 8 | 9 | 60 ms | Fire: impact, slot edge flashes |
| 9 | 10 | 80 ms | Fire: flash fading |

Tags in the file: `Uncocked` (0), `Cocking` (0-6), `Cocked` (6), `Fire` (7-9).

## Behaviour

| State | Play | Then |
|---|---|---|
| Uncocked | Hold frame 0 | Wait |
| Cocking | 0 to 6, once | Hold frame 6 |
| Cocked | Hold frame 6 | Wait |
| Fire | 7 to 9, once | Hold frame 0 |

- Nothing loops. The durations of frames 0 and 6 only matter while the cocking animation passes through them.
- `Fire` does not end on the resting pose, so return to frame 0 afterwards. Holding frame 9 leaves the slot edge orange.
- Cocking takes 0.7 s at the file's timing, though the lit frame 6 appears after 0.6 s. Fire takes 0.18 s.
- Amber means "ready to fire". If the game allows firing before the animation ends, the light will lag behind the real state, so match the animation length to the game's cocking time.

## Export

Tested with the installed Aseprite. Set `$out` first. It writes one 640x64 sheet (10 columns, 1 row).

```powershell
$ase = "C:\Program Files (x86)\Steam\steamapps\common\Aseprite\Aseprite.exe"
$src = "C:\Users\ticar\Desktop\ASEPRITE\Revolver-Cocking-Improved.aseprite"
$out = "<godot project>\revolver"
New-Item -ItemType Directory -Force $out | Out-Null
& $ase -b $src --sheet-type horizontal --sheet "$out\cocking_indicator.png" | Out-Null
```

- Don't trim the sheet: every frame must stay 64x64.
- The art fills only x 16-47, y 1-50 of each frame (32x50 px). Allow for the empty margin when placing it on the HUD.
- Use nearest filtering and whole-number scales.

## Layers

One flattened sheet is enough. The layers, back to front, in case parts are needed separately:

| Layer | What it is |
|---|---|
| `Frame` | Body of the gun |
| `Cock-Area` | The slot and the unlit circle |
| `Hammer-Shadow` | Shadow under the hammer (frames 5 and 6 only) |
| `State-Light` | Amber light and fire flash (frames 5, 6, 8 and 9 only) |
| `Cock` | The hammer |

For a version without the coloured light and flash, add `--ignore-layer "State-Light"` before `$src`.

## Reference script

Expects the sheet at `res://revolver/cocking_indicator.png`. The script only displays state: the game's weapon code decides when to cock and fire, and calls it.

```gdscript
class_name CockingIndicator
extends Sprite2D
## Display only. Call cock(), fire() or snap_to() from the weapon code.

const SHEET := "res://revolver/cocking_indicator.png"
const UNCOCKED := 0
const COCKED := 6
const COCK_FRAMES: Array[int] = [0, 1, 2, 3, 4, 5, 6]
const FIRE_FRAMES: Array[int] = [7, 8, 9]
const DURATIONS: Array[float] = [0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.04, 0.06, 0.08]

## 1.0 = the timing in the Aseprite file. 2.0 = twice as fast.
@export var cock_speed := 1.0

var _tween: Tween

func _ready() -> void:
	texture = load(SHEET)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hframes = 10
	frame = UNCOCKED

func cock() -> void:
	_play(COCK_FRAMES, COCKED, cock_speed)

func fire() -> void:
	_play(FIRE_FRAMES, UNCOCKED, 1.0)

## Jump straight to a state, e.g. on weapon swap or when lowering the hammer.
func snap_to(cocked: bool) -> void:
	_stop()
	frame = COCKED if cocked else UNCOCKED

func _play(frames: Array[int], end_frame: int, speed: float) -> void:
	_stop()
	frame = frames[0]
	_tween = create_tween()
	for i in frames.size():
		_tween.tween_interval(DURATIONS[frames[i]] / speed)
		var next := frames[i + 1] if i + 1 < frames.size() else end_frame
		_tween.tween_callback(set_frame.bind(next))

func _stop() -> void:
	if _tween:
		_tween.kill()
```

A new call interrupts whatever is playing, so firing mid-cock works.

## What was tested

- The export command above, with and without `State-Light`, using the installed Aseprite.
- In Godot 4.4.1 (Compatibility renderer), all 10 frames drawn by the script match the Aseprite render exactly at 1x.
- `cock()`, `fire()`, `snap_to()`, `cock_speed` and firing mid-cock step through the right frames and end on the right one. Timing was within about one screen refresh of the table.
- Not tested: other Godot versions, scaled-up display, and any real game project.

## Left to decide with the user

- Which project this goes in, where it sits on the HUD, and the display scale
- Cocking speed. The 100 ms per frame is the Aseprite default, not a tuned value. 50-60 ms per frame (`cock_speed` around 1.8) is worth trying if it feels slow.
- Whether the revolver can fire without being cocked first (double action). `fire()` will play from frame 0, but the art has no separate trigger-pull animation.
- Whether the hammer can be lowered without firing. There is no art for it. `snap_to(false)` jumps there, or play 6 to 0 in reverse.
- What a dry fire (empty chamber) looks like. `Fire` always flashes. A sheet exported without `State-Light` has the same hammer motion with no flash.

## Other files in the folder

Don't use `Revolver-Cocking.aseprite` for this. It is the earlier version, with 7 frames and no light, fire frames or tags.
