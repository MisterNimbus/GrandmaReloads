class_name PauseMenu
extends CanvasLayer
## Esc menu during play. Runs while the tree is paused.

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	$Center/VBox/ResumeButton.pressed.connect(close)
	$Center/VBox/RestartButton.pressed.connect(func(): GameState.start_level(GameState.current_level_index))
	$Center/VBox/MenuButton.pressed.connect(GameState.go_to_menu)

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

func open() -> void:
	show()
	get_tree().paused = true

func close() -> void:
	hide()
	get_tree().paused = false
