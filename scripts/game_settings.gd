class_name GameSettings
## What the player sets in the settings menu. Saved apart from progress, so resetting progress keeps it.
## The volumes are those of the audio buses (default_bus_layout.tres); every bus is saved.

## As with progress (see GameState), exported builds don't share the editor's file.
const EDITOR_SAVE_PATH := "user://settings.cfg"
const PLAYER_SAVE_PATH := "user://player_settings.cfg"

## Whether a level starts with 3-2-1.
static var countdown: bool = true

static func set_countdown(on: bool) -> void:
	countdown = on
	_save()

## 0 = silent, 1 = as mixed.
static func get_volume(bus: StringName) -> float:
	return AudioServer.get_bus_volume_linear(AudioServer.get_bus_index(bus))

static func set_volume(bus: StringName, volume: float) -> void:
	AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(bus), volume)
	_save()

## Called once by GameState when the game starts.
static func load_saved() -> void:
	var config := ConfigFile.new()
	if config.load(_save_path()) != OK:
		return
	countdown = config.get_value("game", "countdown", true)
	for bus in AudioServer.bus_count:
		var saved: float = config.get_value("volume", AudioServer.get_bus_name(bus), AudioServer.get_bus_volume_linear(bus))
		AudioServer.set_bus_volume_linear(bus, saved)

static func _save() -> void:
	var config := ConfigFile.new()
	config.set_value("game", "countdown", countdown)
	for bus in AudioServer.bus_count:
		config.set_value("volume", AudioServer.get_bus_name(bus), AudioServer.get_bus_volume_linear(bus))
	config.save(_save_path())

static func _save_path() -> String:
	return EDITOR_SAVE_PATH if OS.has_feature("editor") else PLAYER_SAVE_PATH
