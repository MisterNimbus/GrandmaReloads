extends Control
## Start menu: play, level select, weapon tutorials, settings, controls, quit.

## Optional art (see docs/ASSETS_NEEDED.txt): set the textures of the Background and Logo nodes.
## The text title shows while Logo has none.
@onready var title_label: Label = $Center/VBox/Title
@onready var logo_rect: TextureRect = $Center/VBox/Logo
@onready var main_buttons: Control = $Center/VBox
@onready var level_panel: Control = $LevelSelectPanel
@onready var level_buttons: VBoxContainer = $LevelSelectPanel/VBox/LevelButtons
@onready var tutorial_panel: Control = $TutorialPanel
@onready var tutorial_buttons: VBoxContainer = $TutorialPanel/VBox/TutorialButtons
@onready var settings_panel: SettingsPanel = $SettingsPanel
@onready var controls_panel: Control = $ControlsPanel

func _ready() -> void:
	get_tree().paused = false
	Input.set_custom_mouse_cursor(null)
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	logo_rect.visible = logo_rect.texture != null
	title_label.visible = logo_rect.texture == null
	level_panel.hide()
	tutorial_panel.hide()
	settings_panel.hide()
	controls_panel.hide()
	$Center/VBox/PlayButton.pressed.connect(_on_play)
	$Center/VBox/LevelSelectButton.pressed.connect(_show_panel.bind(level_panel))
	$Center/VBox/TutorialButton.pressed.connect(_show_panel.bind(tutorial_panel))
	$Center/VBox/SettingsButton.pressed.connect(_show_panel.bind(settings_panel))
	$Center/VBox/ControlsButton.pressed.connect(_show_panel.bind(controls_panel))
	$Center/VBox/QuitButton.pressed.connect(get_tree().quit)
	$LevelSelectPanel/VBox/BackButton.pressed.connect(_show_panel.bind(null))
	$TutorialPanel/VBox/BackButton.pressed.connect(_show_panel.bind(null))
	settings_panel.closed.connect(_show_panel.bind(null))
	$ControlsPanel/VBox/BackButton.pressed.connect(_show_panel.bind(null))
	_build_level_buttons()
	_build_tutorial_buttons()

func _on_play() -> void:
	GameState.start_level(GameState.unlocked_level_count - 1)

func _show_panel(panel: Control) -> void:
	level_panel.visible = panel == level_panel
	tutorial_panel.visible = panel == tutorial_panel
	settings_panel.visible = panel == settings_panel
	controls_panel.visible = panel == controls_panel
	main_buttons.visible = panel == null

func _build_tutorial_buttons() -> void:
	var buttons := SceneList.rows(tutorial_buttons, GameState.tutorials.size())
	for index in buttons.size():
		var tutorial := GameState.tutorials[index]
		var button: Button = buttons[index]
		button.disabled = not GameState.is_weapon_unlocked(tutorial.gun_id)
		button.text = tutorial.title + ("  -  Locked" if button.disabled else "")
		button.pressed.connect(GameState.start_tutorial.bind(index))

func _build_level_buttons() -> void:
	var level_rows := SceneList.rows(level_buttons, GameState.levels.size())
	for index in level_rows.size():
		(level_rows[index] as LevelRow).setup(index)
