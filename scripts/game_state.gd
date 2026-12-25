extends Node
## Autoload "GameState": level list, progress, results and best scores.

const MAIN_SCENE := "res://scenes/main.tscn"
const MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const END_SCENE := "res://scenes/ui/level_end.tscn"
## Progress made while running from the editor.
const EDITOR_SAVE_PATH := "user://save.cfg"
## Exported builds keep their own save, so they never start with (or change) the editor's.
const PLAYER_SAVE_PATH := "user://player_save.cfg"
const LEVEL_PATHS: Array[String] = [
	"res://levels/level_01.tres",
	"res://levels/level_02.tres",
	"res://levels/level_03.tres",
	"res://levels/level_04.tres",
	"res://levels/level_05.tres",
]
const TUTORIAL_SCENE := "res://scenes/tutorial.tscn"
## One per weapon, in menu order.
const TUTORIAL_PATHS: Array[String] = [
	"res://tutorials/muzzleloader.tres",
	"res://tutorials/shotgun.tres",
	"res://tutorials/revolver.tres",
]

## Soft criteria shown as badges. Key -> display name.
const BADGES := {
	"accuracy": "Accuracy",
	"reload": "Reload speed",
	"tempo": "Shots per minute",
}

var levels: Array[LevelData] = []
var tutorials: Array[TutorialData] = []
## The weapon tutorial being played; null in a level.
var current_tutorial: TutorialData
var current_level_index: int = 0
var unlocked_level_count: int = 1
## Filled by finish_level(). Keys: level_index, score, stars, passed, hits_for_stars,
## shots, hits, accuracy, avg_reload (-1 = no reloads), shots_per_minute,
## badges {key: bool}, best_stars, best_score, new_best
var last_result: Dictionary = {}
## level index -> {"stars": int, "score": int, "badges": {key: bool}}
var _best: Dictionary = {}

## Audio buses (default_bus_layout.tres) with a slider each in the settings menu.
const EFFECTS_BUS := &"Effects"
const AMBIENCE_BUS := &"Ambience"

## Seconds the background ambience takes to fade in or out.
const AMBIENCE_FADE := 1.5
## Plays the level's background ambience. It lives here, not in the level, so it carries on
## unbroken through the end screen and retries; it fades out on the way to the menu.
var _ambience_player: AudioStreamPlayer
var _ambience_tween: Tween

## Click for every button in the game (any BaseButton, menus included). Played from here so a
## button that changes the scene doesn't cut its own click off.
const UI_CLICK_SOUND_PATH := "res://assets/sounds/UI/ui-click.wav"
var _ui_click_player: AudioStreamPlayer

## Connected before the first scene enters the tree, so its buttons and sounds are included.
func _enter_tree() -> void:
	get_tree().node_added.connect(_on_node_added)

func _ready() -> void:
	GameSettings.load_saved()
	for path in LEVEL_PATHS:
		var level := load(path) as LevelData
		if level:
			levels.append(level)
		else:
			push_warning("GameState: could not load level " + path)
	for path in TUTORIAL_PATHS:
		var tutorial := load(path) as TutorialData
		if tutorial:
			tutorials.append(tutorial)
		else:
			push_warning("GameState: could not load tutorial " + path)
	_load()
	_ambience_player = AudioStreamPlayer.new()
	_ambience_player.name = "Ambience"
	_ambience_player.bus = AMBIENCE_BUS
	_ambience_player.process_mode = Node.PROCESS_MODE_ALWAYS # Pausing doesn't cut it off
	add_child(_ambience_player)
	_ui_click_player = AudioStreamPlayer.new()
	_ui_click_player.name = "UiClick"
	_ui_click_player.bus = EFFECTS_BUS
	_ui_click_player.process_mode = Node.PROCESS_MODE_ALWAYS # Pause menu buttons click too
	_ui_click_player.stream = load(UI_CLICK_SOUND_PATH)
	add_child(_ui_click_player)

## Every button clicks, and every sound player not given a bus of its own is a sound effect.
func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		node.pressed.connect(play_ui_click)
	elif (node is AudioStreamPlayer or node is AudioStreamPlayer2D) and node.bus == &"Master":
		node.bus = EFFECTS_BUS

func play_ui_click() -> void:
	_ui_click_player.pitch_scale = randf_range(0.97, 1.03)
	_ui_click_player.play()

## Fades in a looping background sound (its import must set the loop). Already playing the same
## stream: it keeps going, only its volume moves to volume_db. null = fade out.
func play_ambience(stream: AudioStream, volume_db: float = 0.0) -> void:
	if stream == null:
		stop_ambience()
		return
	if _ambience_player.stream != stream or not _ambience_player.playing:
		_ambience_player.stream = stream
		_ambience_player.volume_linear = 0.0
		_ambience_player.play()
	_fade_ambience(db_to_linear(volume_db), false)

## Fades the ambience out and stops it.
func stop_ambience() -> void:
	if _ambience_player.playing:
		_fade_ambience(0.0, true)

func _fade_ambience(to_linear: float, then_stop: bool) -> void:
	if _ambience_tween and _ambience_tween.is_valid():
		_ambience_tween.kill()
	_ambience_tween = _ambience_player.create_tween()
	_ambience_tween.tween_property(_ambience_player, "volume_linear", to_linear, AMBIENCE_FADE) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if then_stop:
		_ambience_tween.tween_callback(_ambience_player.stop)

func current_level() -> LevelData:
	if levels.is_empty():
		return null
	return levels[clampi(current_level_index, 0, levels.size() - 1)]

## A weapon is unlocked once a level that has it can be played.
func is_weapon_unlocked(gun_id: String) -> bool:
	for index in mini(unlocked_level_count, levels.size()):
		if gun_id in levels[index].weapon_ids:
			return true
	return false

func start_tutorial(index: int) -> void:
	current_tutorial = tutorials[index]
	get_tree().paused = false
	get_tree().change_scene_to_file(TUTORIAL_SCENE)

## Starts the current level or tutorial again.
func restart() -> void:
	if current_tutorial:
		start_tutorial(tutorials.find(current_tutorial))
	else:
		start_level(current_level_index)

func start_level(index: int) -> void:
	current_tutorial = null
	current_level_index = clampi(index, 0, levels.size() - 1)
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_SCENE)

## score = points scored, shots = shots fired, hits = shots that hit something,
## reload_times = seconds of each completed reload.
func finish_level(score: int, shots: int, hits: int, reload_times: Array[float]) -> void:
	var level := current_level()
	var stars := 0
	for threshold in [level.hits_for_stars.x, level.hits_for_stars.y, level.hits_for_stars.z]:
		if score >= threshold:
			stars += 1

	var accuracy := float(hits) / shots if shots > 0 else 0.0
	var avg_reload := -1.0
	if not reload_times.is_empty():
		var total := 0.0
		for t in reload_times:
			total += t
		avg_reload = total / reload_times.size()
	var shots_per_minute := shots / maxf(level.time_limit / 60.0, 0.001)
	var badges := {
		"accuracy": shots > 0 and accuracy >= level.target_accuracy,
		"reload": avg_reload >= 0.0 and avg_reload <= level.target_avg_reload_time,
		"tempo": shots_per_minute >= level.target_shots_per_minute,
	}

	var best := get_best(current_level_index)
	var new_best: bool = stars > best.stars or (stars == best.stars and score > best.score)
	best.stars = maxi(best.stars, stars)
	best.score = maxi(best.score, score)
	for key in badges:
		best.badges[key] = best.badges.get(key, false) or badges[key]
	_best[current_level_index] = best

	if stars >= 1:
		unlocked_level_count = clampi(maxi(unlocked_level_count, current_level_index + 2), 1, levels.size())

	last_result = {
		"level_index": current_level_index,
		"score": score,
		"stars": stars,
		"passed": stars >= 1,
		"hits_for_stars": level.hits_for_stars,
		"shots": shots,
		"hits": hits,
		"accuracy": accuracy,
		"avg_reload": avg_reload,
		"shots_per_minute": shots_per_minute,
		"badges": badges,
		"best_stars": best.stars,
		"best_score": best.score,
		"new_best": new_best,
	}
	_save()
	get_tree().paused = false
	get_tree().change_scene_to_file(END_SCENE)

func has_next_level() -> bool:
	return current_level_index + 1 < levels.size()

## Returns {"stars": int, "score": int, "badges": {key: bool}} (zeros if never played).
func get_best(index: int) -> Dictionary:
	if _best.has(index):
		var best: Dictionary = _best[index].duplicate(true)
		if not best.has("score"): # Saves from before scoring counted targets
			best.score = best.get("targets", 0)
			best.erase("targets")
		return best
	return {"stars": 0, "score": 0, "badges": {}}

## Back to a first start: only level 1 unlocked, no stars or scores. Settings stay.
func reset_progress() -> void:
	unlocked_level_count = 1
	current_level_index = 0
	_best.clear()
	last_result = {}
	_save()

func go_to_menu() -> void:
	stop_ambience()
	get_tree().paused = false
	get_tree().change_scene_to_file(MENU_SCENE)

func _save_path() -> String:
	return EDITOR_SAVE_PATH if OS.has_feature("editor") else PLAYER_SAVE_PATH

func _save() -> void:
	var config := ConfigFile.new()
	config.set_value("progress", "unlocked_level_count", unlocked_level_count)
	for index in _best:
		config.set_value("best", "level_%d" % index, _best[index])
	config.save(_save_path())

func _load() -> void:
	var config := ConfigFile.new()
	if config.load(_save_path()) != OK:
		return
	unlocked_level_count = clampi(config.get_value("progress", "unlocked_level_count", 1), 1, maxi(levels.size(), 1))
	# Old points-based "best_N" keys are ignored.
	for index in levels.size():
		var best = config.get_value("best", "level_%d" % index, {})
		if best is Dictionary and not best.is_empty():
			_best[index] = best
