extends Control
## Start menu: play, level select, controls, quit.

## Optional art (see docs/ASSETS_NEEDED.txt). Leave empty to use the text title.
@export var background: Texture2D
@export var logo: Texture2D
## Opacity of badges not yet earned in level select.
@export var unearned_alpha: float = 0.35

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
		var locked: bool = index >= GameState.unlocked_level_count
		var best := GameState.get_best(index)
		var row := VBoxContainer.new()

		var button := Button.new()
		button.text = "%s  -  %d / 3 stars  -  Best: %d targets" % [
			GameState.levels[index].level_name, best.stars, best.targets]
		if locked:
			button.text = "%s  -  Locked" % GameState.levels[index].level_name
		button.disabled = locked
		button.pressed.connect(GameState.start_level.bind(index))
		row.add_child(button)

		# Badges earned on this level at any time; unearned (or locked) ones are faded.
		var badges := HBoxContainer.new()
		badges.alignment = BoxContainer.ALIGNMENT_CENTER
		badges.add_theme_constant_override("separation", 24)
		for key in GameState.BADGES:
			var label := Label.new()
			label.text = GameState.BADGES[key]
			if locked or not best.badges.get(key, false):
				label.modulate.a = unearned_alpha
			badges.add_child(label)
		row.add_child(badges)
		level_buttons.add_child(row)
