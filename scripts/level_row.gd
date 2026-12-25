class_name LevelRow
extends VBoxContainer
## One level in the menu's level select: its button, and the badges earned on it at any time.
## Layout is set in scenes/ui/level_row.tscn.

## Opacity of badges not yet earned.
@export var unearned_alpha: float = 0.35

@onready var _button: Button = $Button
@onready var _badges: HBoxContainer = $Badges

## index = the level's place in GameState.levels.
func setup(index: int) -> void:
	var level := GameState.levels[index]
	var locked: bool = index >= GameState.unlocked_level_count
	var best := GameState.get_best(index)
	_button.text = "%s  -  %d / 3 stars  -  Best: %d points" % [level.level_name, best.stars, best.score]
	if locked:
		_button.text = "%s  -  Locked" % level.level_name
	_button.disabled = locked
	_button.pressed.connect(GameState.start_level.bind(index))
	var labels := SceneList.rows(_badges, GameState.BADGES.size())
	for i in labels.size():
		var key: String = GameState.BADGES.keys()[i]
		var label: Label = labels[i]
		label.text = GameState.BADGES[key]
		# Unearned (or locked) ones are faded.
		label.modulate.a = 1.0 if best.badges.get(key, false) and not locked else unearned_alpha
