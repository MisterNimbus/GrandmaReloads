extends Node
## Autoload "GameState": level list, progress, results and best scores.

const MAIN_SCENE := "res://scenes/main.tscn"
const MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const END_SCENE := "res://scenes/ui/level_end.tscn"
const SAVE_PATH := "user://save.cfg"
const LEVEL_PATHS: Array[String] = [
	"res://levels/level_01.tres",
	"res://levels/level_02.tres",
	"res://levels/level_03.tres",
	"res://levels/level_04.tres",
	"res://levels/level_05.tres",
]

var levels: Array[LevelData] = []
var current_level_index: int = 0
var unlocked_level_count: int = 1
## Keys: level_index, score, quota, passed, shots, hits, best, new_best
var last_result: Dictionary = {}
var _best_scores: Dictionary = {}

func _ready() -> void:
	for path in LEVEL_PATHS:
		var level := load(path) as LevelData
		if level:
			levels.append(level)
		else:
			push_warning("GameState: could not load level " + path)
	_load()

func current_level() -> LevelData:
	if levels.is_empty():
		return null
	return levels[clampi(current_level_index, 0, levels.size() - 1)]

func start_level(index: int) -> void:
	current_level_index = clampi(index, 0, levels.size() - 1)
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_SCENE)

func finish_level(score: int, shots: int, hits: int) -> void:
	var level := current_level()
	var passed := score >= level.score_quota
	var previous_best := get_best_score(current_level_index)
	var new_best := score > previous_best
	if new_best:
		_best_scores[current_level_index] = score
	if passed:
		unlocked_level_count = clampi(maxi(unlocked_level_count, current_level_index + 2), 1, levels.size())
	last_result = {
		"level_index": current_level_index,
		"score": score,
		"quota": level.score_quota,
		"passed": passed,
		"shots": shots,
		"hits": hits,
		"best": maxi(score, previous_best),
		"new_best": new_best,
	}
	_save()
	get_tree().paused = false
	get_tree().change_scene_to_file(END_SCENE)

func has_next_level() -> bool:
	return current_level_index + 1 < levels.size()

func get_best_score(index: int) -> int:
	return _best_scores.get(index, 0)

func go_to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(MENU_SCENE)

func _save() -> void:
	var config := ConfigFile.new()
	config.set_value("progress", "unlocked_level_count", unlocked_level_count)
	for index in _best_scores:
		config.set_value("progress", "best_%d" % index, _best_scores[index])
	config.save(SAVE_PATH)

func _load() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	unlocked_level_count = clampi(config.get_value("progress", "unlocked_level_count", 1), 1, maxi(levels.size(), 1))
	for index in levels.size():
		var best: int = config.get_value("progress", "best_%d" % index, 0)
		if best > 0:
			_best_scores[index] = best
