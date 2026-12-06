extends Control
## Result screen after a level. Reads GameState.last_result.

## Optional banners (see docs/ASSETS_NEEDED.txt). Shown above the title when set.
@export var passed_banner: Texture2D
@export var failed_banner: Texture2D

@onready var banner: TextureRect = $Center/VBox/Banner
@onready var title_label: Label = $Center/VBox/Title
@onready var score_label: Label = $Center/VBox/Score
@onready var accuracy_label: Label = $Center/VBox/Accuracy
@onready var best_label: Label = $Center/VBox/Best
@onready var new_best_label: Label = $Center/VBox/NewBest
@onready var next_button: Button = $Center/VBox/Buttons/NextButton

func _ready() -> void:
	get_tree().paused = false
	Input.set_custom_mouse_cursor(null)
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)

	var result := GameState.last_result
	var passed: bool = result.get("passed", false)
	var shots: int = result.get("shots", 0)
	var hits: int = result.get("hits", 0)
	var is_last := not GameState.has_next_level()

	if passed and is_last:
		title_label.text = "All levels complete!"
	elif passed:
		title_label.text = "Level passed!"
	else:
		title_label.text = "Time's up - quota missed"
	score_label.text = "Score: %d / %d" % [result.get("score", 0), result.get("quota", 0)]
	accuracy_label.text = "Accuracy: %d%%" % (roundi(100.0 * hits / shots) if shots > 0 else 0)
	best_label.text = "Best: %d" % result.get("best", 0)
	new_best_label.visible = result.get("new_best", false)

	banner.texture = passed_banner if passed else failed_banner
	banner.visible = banner.texture != null

	next_button.visible = passed and not is_last
	next_button.pressed.connect(func(): GameState.start_level(GameState.current_level_index + 1))
	$Center/VBox/Buttons/RetryButton.pressed.connect(func(): GameState.start_level(GameState.current_level_index))
	$Center/VBox/Buttons/MenuButton.pressed.connect(GameState.go_to_menu)
