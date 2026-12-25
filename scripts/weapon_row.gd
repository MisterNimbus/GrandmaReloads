class_name WeaponRow
extends HBoxContainer
## One gun in the HUD's weapon list: its number key and its silhouette.
## Layout, digit size and tints are set in scenes/ui/weapon_row.tscn.

## Tint of the whole row. The silhouettes are white, so these are the colours seen on screen.
@export var chosen_color: Color = Color(1, 1, 1, 0.85)
@export var idle_color: Color = Color(0.75, 0.75, 0.75, 0.55)

@onready var _key: Label = $Key
@onready var _icon: TextureRect = $Icon
@onready var _name: Label = $Name

## number = the key that picks this gun; there are only keys for 1-9.
func setup(gun: Gun, number: int) -> void:
	_key.text = str(number) if number <= 9 else ""
	_icon.texture = gun.hud_icon
	_icon.visible = gun.hud_icon != null
	_name.text = gun.display_name
	_name.visible = gun.hud_icon == null

func set_chosen(chosen: bool) -> void:
	modulate = chosen_color if chosen else idle_color
