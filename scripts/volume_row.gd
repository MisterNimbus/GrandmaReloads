class_name VolumeRow
extends HBoxContainer
## One slider in the settings menu: the volume of one audio bus.
## Layout is set in scenes/ui/volume_row.tscn.

## A bus of default_bus_layout.tres.
@export var bus: StringName = &"Master"
## Click at the new volume on each step, so the player hears it. Off for buses the click isn't on.
@export var click_on_change: bool = true

@onready var _slider: HSlider = $Slider
@onready var _value: Label = $Value

func _ready() -> void:
	_slider.set_value_no_signal(GameSettings.get_volume(bus) * _slider.max_value)
	_show_value()
	_slider.value_changed.connect(_on_value_changed)

func _on_value_changed(value: float) -> void:
	GameSettings.set_volume(bus, value / _slider.max_value)
	_show_value()
	if click_on_change:
		GameState.play_ui_click()

func _show_value() -> void:
	_value.text = "%d%%" % roundi(100.0 * _slider.value / _slider.max_value)
