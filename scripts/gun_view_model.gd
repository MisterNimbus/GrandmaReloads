class_name GunViewModel
extends Resource
## A gun's in-hand art as an animated sprite sheet: one column per frame, and one row per aim
## direction (top to bottom: left, centre, right). Make one .tres per gun and assign it to
## Gun.view_model. The gun's script plays the animations by name with Gun.play_view().

enum Row { LEFT, CENTER, RIGHT }

@export var sheet: Texture2D
## Same layout with nothing in the chambers, shown while the gun is completely empty (no live or
## spent rounds). Unset = always `sheet`.
@export var empty_sheet: Texture2D
## Seconds each frame shows (the Aseprite frame durations). One entry per column of the sheet.
## No "= []" here: with that default, Godot 4.8 drops the values when exporting the game.
@export var durations: PackedFloat32Array
## Animation name -> Vector2i(first frame, last frame), as tagged in the Aseprite file.
@export var animations: Dictionary[StringName, Vector2i] = {}

func columns() -> int:
	return maxi(durations.size(), 1)
