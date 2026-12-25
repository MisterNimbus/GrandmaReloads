class_name SettingsPanel
extends PanelContainer
## Settings, shared by the main menu and the pause menu. Changes apply and save at once.

## Back was pressed; whoever shows the panel hides it.
signal closed

## Off in the pause menu: progress can't be erased in the middle of a level.
@export var can_reset_progress: bool = true

@onready var _countdown: CheckButton = $Margin/VBox/Countdown
@onready var _reset_button: Button = $Margin/VBox/ResetButton
@onready var _reset_confirm: Control = $Margin/VBox/ResetConfirm

func _ready() -> void:
	_countdown.set_pressed_no_signal(GameSettings.countdown)
	_countdown.toggled.connect(GameSettings.set_countdown)
	_reset_button.pressed.connect(_ask_reset.bind(true))
	$Margin/VBox/ResetConfirm/Buttons/CancelButton.pressed.connect(_ask_reset.bind(false))
	$Margin/VBox/ResetConfirm/Buttons/EraseButton.pressed.connect(_erase_progress)
	$Margin/VBox/BackButton.pressed.connect(closed.emit)
	visibility_changed.connect(_ask_reset.bind(false)) # Never reopens on the question
	_ask_reset(false)

## Shows "are you sure?" in place of the reset button.
func _ask_reset(asking: bool) -> void:
	_reset_confirm.visible = asking and can_reset_progress
	_reset_button.visible = not asking and can_reset_progress

func _erase_progress() -> void:
	GameState.reset_progress()
	GameState.go_to_menu() # Loads the menu again, with the levels and tutorials locked
