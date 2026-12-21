# Revolver sprite: Godot handoff

Source file: `C:\Users\ticar\Desktop\ASEPRITE\Revolver-Split.aseprite`

A revolver seen from behind, with its cylinder swung out to the left. It tips muzzle-up over four poses so rounds can fall out of the cylinder. The file holds **art and poses only**. Rounds sliding out are not animated in it: each round is a separate entity that the game moves.

The cylinder is cut into four layers so a round can be drawn *between* them and look like it is coming out of its hole. With no rounds, the four layers stack back into the original cylinder exactly.

## Rules that must hold

1. Export every layer at the full 512x832 canvas and draw them all at the same origin. Don't trim them unless you restore the trim offsets.
2. Change the pose on every part at once, rounds included.
3. Use the draw order below. It is what makes the effect work.
4. Use nearest filtering and whole-pixel positions, or seams may show between the cylinder pieces.

## Poses

Canvas 512x832, 4 frames, 100 ms each (the Aseprite default, not a tuned timing). The tag `Tipped` covers all four.

| Aseprite frame | Godot `frame` | Tilt (nominal) | Shell and Bullet art? |
|---|---|---|---|
| 1 | 0 | Flat | No |
| 2 | 1 | 30 deg | No |
| 3 | 2 | 45 deg | Yes |
| 4 | 3 | 60 deg | Yes |

**Rounds can only slide out in Godot frames 2 and 3.** In frames 0 and 1 the only round art is `Shell-bottom`.

## Layers

Listed back to front, as in the file.

| Aseprite layer | Export name | What it is |
|---|---|---|
| Rest-back / Chamber Guides | not exported | Drawing guide. Hidden, frame 1 only. |
| Rest-back / BarrelSilhouette | `barrel` | Barrel and front sight |
| Rest-back / Layer 1 | `crane_arm` | Arm joining the cylinder to the gun |
| Revolver-Split / Revolver-1-Bottom | `cylinder_1_bottom` | Bottom hole and lower rim |
| Revolver-Split / Revolver-2-Lower | `cylinder_2_lower` | Lower-left and lower-right holes |
| Revolver-Split / Revolver-3-Upper | `cylinder_3_upper` | Top, upper-left and upper-right holes, centre pin |
| Revolver-Split / Revolver-4-Top | `cylinder_4_top` | Everything above the top three holes |
| Shell-bottom | `shell_bottom` | Rear face of a round. Use for a **loaded** round. |
| Bullet | `bullet` | Lead tip. Draw behind Shell. |
| Shell | `shell` | Full casing including its rear face. Use for a **sliding** round. |
| Rest-front / Shield | `shield` | Round plate behind the cylinder |
| Rest-front / Frame | `frame` | Frame, hammer, rear sight |
| Rest-front / Grip | `grip` | Wooden grip |

`Shell-bottom`, `Bullet` and `Shell` are single samples parked below the cylinder in the file. Reuse them for all six chambers. Don't draw them where they are parked.

## Draw order

Chambers: 0 top, 1 upper-left, 2 upper-right, 3 lower-left, 4 lower-right, 5 bottom.

Each chamber has two depth slots: *slide* (partly out) and *loaded* (fully in).

1. `barrel`, `crane_arm`
2. `cylinder_1_bottom`
3. slide 5
4. `cylinder_2_lower`
5. loaded 5, then slide 3 and 4
6. `cylinder_3_upper`
7. loaded 3 and 4, then slide 1 and 2, then slide 0
8. `cylinder_4_top`
9. loaded 0, 1 and 2
10. `shield`, `frame`, `grip`

Why there are two slots: the rim of a round is wider than its hole. A loaded rim must cover the metal around the hole, while a sliding round must be hidden by the hole's top edge. Don't draw all loaded rounds on top of everything: a loaded lower round would then cover an upper one sliding past it.

## Placing rounds

Hole centres in canvas pixels, origin top-left:

| Godot frame | 0 top | 1 up-left | 2 up-right | 3 low-left | 4 low-right | 5 bottom |
|---|---|---|---|---|---|---|
| 0 | 189,471 | 140,499 | 237,499 | 140,555 | 237,554 | 189,583 |
| 1 | 189,476 | 140,501 | 237,501 | 140,551 | 237,550 | 189,576 |
| 2 | 189,482 | 140,504 | 237,504 | 140,548 | 237,547 | 189,571 |
| 3 | 189,501 | 140,514 | 237,514 | 140,540 | 237,540 | 189,553 |

The 1 px left/right differences are in the art, so keep them.

- Anchor for `shell` and `bullet`: canvas pixel (150, 711)
- Anchor for `shell_bottom`: canvas pixel (240, 711)
- Position = hole centre - anchor. In Godot: `centered = false`, `offset = -anchor`, `position = hole centre`.
- **Slide straight down (+Y)** by adding to `position.y`. Move Shell and Bullet together.
- Show `shell_bottom` below a 6 px slide, and `shell` + `bullet` from 6 px up. Under that, the rim gets clipped by the hole edge.
- The round has fully left its hole at **90 px** in frame 2 and **111 px** in frame 3. From there, hide it in the rig and spawn a free-falling one.

## Export

Tested with the installed Aseprite. Set `$out` first. It writes one 2048x832 sheet per layer (4 columns, 1 row).

```powershell
$ase = "C:\Program Files (x86)\Steam\steamapps\common\Aseprite\Aseprite.exe"
$src = "C:\Users\ticar\Desktop\ASEPRITE\Revolver-Split.aseprite"
$out = "<godot project>\revolver"
$layers = [ordered]@{
  "BarrelSilhouette"="barrel"; "Layer 1"="crane_arm"
  "Revolver-1-Bottom"="cylinder_1_bottom"; "Revolver-2-Lower"="cylinder_2_lower"
  "Revolver-3-Upper"="cylinder_3_upper"; "Revolver-4-Top"="cylinder_4_top"
  "Shell-bottom"="shell_bottom"; "Bullet"="bullet"; "Shell"="shell"
  "Shield"="shield"; "Frame"="frame"; "Grip"="grip"
}
New-Item -ItemType Directory -Force $out | Out-Null
foreach ($l in $layers.Keys) {
  & $ase -b --layer "$l" $src --sheet-type horizontal --sheet "$out\$($layers[$l]).png" | Out-Null
}
```

## Reference script

Builds the whole rig in code. It expects the PNGs in `res://revolver/`.

```gdscript
class_name RevolverRig
extends Node2D
## Origin = top-left of the 512x832 Aseprite canvas. Poses are 0-based.

const DIR := "res://revolver/"
const POSES := 4                     # 0 = flat, 1 = 30 deg, 2 = 45 deg, 3 = 60 deg
const FIRST_EJECT_POSE := 2          # Shell/Bullet art only exists in poses 2 and 3
const MIN_SLIDE := 6.0               # below this the wide rim is clipped by the hole edge
const CLEAR_SLIDE := {2: 90.0, 3: 111.0}  # slide at which the bullet tip has left the hole

# Canvas pixel that sits on the hole centre.
const SHELL_ANCHOR := Vector2(150, 711)   # Shell and Bullet
const SEATED_ANCHOR := Vector2(240, 711)  # Shell-bottom

# HOLES[pose][chamber]; chamber: 0 top, 1 upper-left, 2 upper-right,
# 3 lower-left, 4 lower-right, 5 bottom.
const HOLES := [
	[Vector2(189, 471), Vector2(140, 499), Vector2(237, 499), Vector2(140, 555), Vector2(237, 554), Vector2(189, 583)],
	[Vector2(189, 476), Vector2(140, 501), Vector2(237, 501), Vector2(140, 551), Vector2(237, 550), Vector2(189, 576)],
	[Vector2(189, 482), Vector2(140, 504), Vector2(237, 504), Vector2(140, 548), Vector2(237, 547), Vector2(189, 571)],
	[Vector2(189, 501), Vector2(140, 514), Vector2(237, 514), Vector2(140, 540), Vector2(237, 540), Vector2(189, 553)],
]

# Back to front. "seat:n" / "slide:n" are the two depth slots of chamber n.
const DRAW_ORDER := [
	"barrel", "crane_arm",
	"cylinder_1_bottom",
	"slide:5",
	"cylinder_2_lower",
	"seat:5", "slide:3", "slide:4",
	"cylinder_3_upper",
	"seat:3", "seat:4", "slide:1", "slide:2", "slide:0",
	"cylinder_4_top",
	"seat:0", "seat:1", "seat:2",
	"shield", "frame", "grip",
]

var pose := 0
var loaded := [true, true, true, true, true, true]
var slide := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]   # canvas px, along +Y

var _parts: Array[Sprite2D] = []
var _seat := {}
var _slide := {}

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for entry: String in DRAW_ORDER:
		if entry.begins_with("seat:"):
			_seat[int(entry.get_slice(":", 1))] = _sprite("shell_bottom", self, -SEATED_ANCHOR)
		elif entry.begins_with("slide:"):
			var holder := Node2D.new()
			add_child(holder)
			_sprite("bullet", holder, -SHELL_ANCHOR)
			_sprite("shell", holder, -SHELL_ANCHOR)
			_slide[int(entry.get_slice(":", 1))] = holder
		else:
			_parts.append(_sprite(entry, self, Vector2.ZERO))
	refresh()

func _sprite(file: String, parent: Node, off: Vector2) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = load(DIR + file + ".png")
	s.hframes = POSES
	s.centered = false
	s.offset = off
	parent.add_child(s)
	return s

func set_pose(p: int) -> void:
	pose = clampi(p, 0, POSES - 1)
	refresh()

func set_slide(chamber: int, px: float) -> void:
	slide[chamber] = maxf(px, 0.0)
	refresh()

## True once the round is out: hide it here and spawn a free-falling one.
func is_clear(chamber: int) -> bool:
	return pose >= FIRST_EJECT_POSE and slide[chamber] >= CLEAR_SLIDE[pose]

func refresh() -> void:
	for s in _parts:
		s.frame = pose
	for c in 6:
		var out: bool = pose >= FIRST_EJECT_POSE and slide[c] >= MIN_SLIDE
		var hole: Vector2 = HOLES[pose][c]
		_seat[c].visible = loaded[c] and not out
		_seat[c].frame = pose
		_seat[c].position = hole
		_slide[c].visible = loaded[c] and out
		_slide[c].position = hole + Vector2(0, roundf(slide[c]))
		for s: Sprite2D in _slide[c].get_children():
			s.frame = pose
```

Example, to eject a round (call from a script that holds `rig`):

```gdscript
rig.set_pose(3)
var tw := create_tween()
tw.tween_method(func(px: float): rig.set_slide(0, px), 0.0, 111.0, 0.25)
await tw.finished
if rig.is_clear(0):
	rig.loaded[0] = false
	rig.refresh()
	# spawn the falling round at rig.to_global(rig.HOLES[3][0] + Vector2(0, 111))
```

## What was tested

- In Godot 4.4.1 (Compatibility renderer), the script with no rounds matches the Aseprite render exactly in all four poses.
- Loaded, sliding and mixed rounds were checked by eye in Godot screenshots.
- The eject example runs and reports the round as clear. Its motion was not watched on screen.
- Not tested: other Godot versions, and any real game project.

## Known limits

- At 45 deg a 1 px dark line can show beside the top hole, because the shell art is slightly wider than the hole.
- There is no spent-casing variant. An empty casing could be `shell` without `bullet`, but its open mouth isn't drawn.
- The cylinder has no rotation frames.

## Left to decide with the user

- Which project this goes in, and the display scale
- Pose timing, slide speed, and whether rounds drop together or one by one
- How a round behaves after it leaves the hole

## Other files in the folder

Don't use these for this feature: `Revolver.aseprite` (original single-frame layout), `Revolver-Frames.aseprite` and `Revolver-Frames-Tipped.aseprite` (earlier steps, cylinder not split), and `Revolver.png` / `Revolver.json` (old export with 256x512 frames).
