class_name PauseMenu
extends CanvasLayer
## Esc menu during play. Runs while the tree is paused.

@onready var buttons: Control = $Center
@onready var settings_panel: SettingsPanel = $SettingsPanel

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	_show_settings(false)
	$Center/VBox/ResumeButton.pressed.connect(close)
	$Center/VBox/RestartButton.pressed.connect(GameState.restart)
	$Center/VBox/SettingsButton.pressed.connect(_show_settings.bind(true))
	settings_panel.closed.connect(_show_settings.bind(false))
	$Center/VBox/MenuButton.pressed.connect(GameState.go_to_menu)

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if settings_panel.visible:
			_show_settings(false)
		else:
			close()

## The settings take the place of the buttons.
func _show_settings(on: bool) -> void:
	settings_panel.visible = on
	buttons.visible = not on

func open() -> void:
	show()
	get_tree().paused = true

func close() -> void:
	hide()
	get_tree().paused = false
