class_name RoundsAmmoDisplay
extends AmmoDisplay
## One sprite per chamber, optionally over a background (e.g. the shotgun's open breech).
## Loaded rounds are drawn as they are, fired ones greyed out, empty chambers not at all.
## Used by the shotgun and muzzleloader (scenes/ui/ammo/); reusable for any gun with fixed chambers.

## Drawn behind the rounds, top-left at (0, 0). Optional.
@export var background: Texture2D
## Round art per chamber, in the gun's chamber order. The last one is reused for further chambers.
@export var round_textures: Array[Texture2D] = []
## Top-left of each round, in source pixels (on the background). Chambers without one are placed
## in a row after the previous round.
@export var round_positions: Array[Vector2] = []
## Gap between rounds placed in a row (source pixels).
@export var row_gap: float = 4.0

var _art: Node2D
var _rounds: Array[Sprite2D] = []

func _ready() -> void:
	_art = make_art_root()
	if background:
		var back := Sprite2D.new()
		back.texture = background
		back.centered = false
		_art.add_child(back)
	_fit()

func show_states(states: Array[int], _current_chamber: int) -> void:
	if _rounds.size() != states.size():
		_build(states.size())
	for i in states.size():
		_rounds[i].visible = states[i] != Gun.Chamber.EMPTY
		set_spent(_rounds[i], states[i] == Gun.Chamber.SPENT)

func _build(count: int) -> void:
	for sprite in _rounds:
		sprite.queue_free()
	_rounds.clear()
	var next_x := 0.0
	for i in count:
		var sprite := Sprite2D.new()
		sprite.centered = false
		if not round_textures.is_empty():
			sprite.texture = round_textures[mini(i, round_textures.size() - 1)]
		if i < round_positions.size():
			sprite.position = round_positions[i]
		else:
			sprite.position = Vector2(next_x, 0.0)
		if sprite.texture:
			next_x = sprite.position.x + sprite.texture.get_width() + row_gap
		_art.add_child(sprite)
		_rounds.append(sprite)
	_fit()

## Reserves room for the background and every round.
func _fit() -> void:
	var bounds := Rect2()
	if background:
		bounds = Rect2(Vector2.ZERO, background.get_size())
	for sprite in _rounds:
		if sprite.texture:
			bounds = bounds.merge(Rect2(sprite.position, sprite.texture.get_size()))
	custom_minimum_size = bounds.end * display_scale
