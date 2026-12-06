extends Control
## Start menu: play, level select, controls, quit.

## Optional art (see docs/ASSETS_NEEDED.txt). Leave empty to use the text title.
@export var background: Texture2D
@export var logo: Texture2D

@onready var background_rect: TextureRect = $Background
@onready var title_label: Label = $Center/VBox/Title
@onready var logo_rect: TextureRect = $Center/VBox/Logo
@onready var main_buttons: Control = $Center/VBox
@onready var level_panel: Control = $LevelSelectPanel
@onready var level_buttons: VBoxContainer = $LevelSelectPanel/VBox/LevelButtons
@onready var controls_panel: Control = $ControlsPanel

func _ready() -> void:
	get_tree().paused = false
	Input.set_custom_mouse_cursor(null)
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	background_rect.texture = background
	logo_rect.texture = logo
	logo_rect.visible = logo != null
	title_label.visible = logo == null
	level_panel.hide()
	controls_panel.hide()
	$Center/VBox/PlayButton.pressed.connect(_on_play)
	$Center/VBox/LevelSelectButton.pressed.connect(_show_panel.bind(level_panel))
	$Center/VBox/ControlsButton.pressed.connect(_show_panel.bind(controls_panel))
	$Center/VBox/QuitButton.pressed.connect(get_tree().quit)
	$LevelSelectPanel/VBox/BackButton.pressed.connect(_show_panel.bind(null))
	$ControlsPanel/VBox/BackButton.pressed.connect(_show_panel.bind(null))
	_build_level_buttons()

func _on_play() -> void:
	GameState.start_level(GameState.unlocked_level_count - 1)

func _show_panel(panel: Control) -> void:
	level_panel.visible = panel == level_panel
	controls_panel.visible = panel == controls_panel
	main_buttons.visible = panel == null

func _build_level_buttons() -> void:
	for child in level_buttons.get_children():
		child.queue_free()
	for index in GameState.levels.size():
		var button := Button.new()
		var best := GameState.get_best_score(index)
		button.text = "%s  -  Best: %d" % [GameState.levels[index].level_name, best]
		button.disabled = index >= GameState.unlocked_level_count
		button.pressed.connect(GameState.start_level.bind(index))
		level_buttons.add_child(button)
