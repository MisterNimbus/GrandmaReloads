extends Node
## Plays one part of an exported build by itself. export_game.py loads it into a copy of the build as
## an autoload (override.cfg) and passes: which part ("menu", "level3", "tutorial1"), the folder for
## results, and the folder the copy must keep its saves in.
## Writes <part>.txt with a PASS or FAIL line per check, then FINISHED, and screenshots.
## Names no gun or target, so new ones are covered as soon as a level or tutorial uses them.

const GIVE_UP_AFTER := 60.0
## Seconds to wait for a level to throw a target.
const TARGET_WAIT := 12.0
## Shots per gun before "never hits" counts as a failure (the real mouse may move during one).
const TRIES := 3

var _part: String
var _results: String
var _lines: PackedStringArray = []
var _game: Node ## The GameState autoload
## Kept under the crosshair until it is shot.
var _held_target: Node2D
var _hits: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	_part = args[0]
	_results = args[1]
	_game = get_node("/root/GameState")
	# Before anything can be saved: never run on the user's own saves.
	if not _check("saves are kept apart", OS.get_user_data_dir().to_lower().begins_with(args[2].to_lower()), OS.get_user_data_dir()):
		get_tree().quit(1)
		return
	get_tree().create_timer(GIVE_UP_AFTER).timeout.connect(func() -> void:
		_check("done in time", false, "gave up after %d s" % GIVE_UP_AFTER)
		get_tree().quit(1))
	await _wait(1.0)
	_check("is an exported release build", not OS.has_feature("editor") and not OS.is_debug_build())
	if _part == "menu":
		await _play_menu()
	elif _part.begins_with("level"):
		await _play_level(int(_part.trim_prefix("level")) - 1)
	else:
		await _play_tutorial(int(_part.trim_prefix("tutorial")) - 1)
	_write("FINISHED")
	get_tree().quit()

func _physics_process(_delta: float) -> void:
	if is_instance_valid(_held_target):
		_held_target.global_position = _held_target.get_global_mouse_position()

#region Parts

func _play_menu() -> void:
	_check("every level loaded", _game.levels.size() == _game.LEVEL_PATHS.size(), "%d of %d" % [_game.levels.size(), _game.LEVEL_PATHS.size()])
	_check("every tutorial loaded", _game.tutorials.size() == _game.TUTORIAL_PATHS.size(), "%d of %d" % [_game.tutorials.size(), _game.TUTORIAL_PATHS.size()])
	_check("a new player has only level 1", _game.unlocked_level_count == 1, "%d unlocked" % _game.unlocked_level_count)
	var menu := get_tree().current_scene
	await _screenshot("main")
	for button_name in ["LevelSelectButton", "TutorialButton", "SettingsButton", "ControlsButton"]:
		menu.get_node("Center/VBox/" + button_name).pressed.emit()
		await _wait(0.2)
		_check(button_name + " opens its panel", not menu.main_buttons.visible)
		await _screenshot(button_name)

func _play_level(index: int) -> void:
	_game.start_level(index)
	await _wait(0.8)
	var level: Node = get_tree().current_scene
	_check("level opens", level is Main and level.level == _game.levels[index])
	await _screenshot("intro")
	level.hud.intro_panel.hide()
	level.hud.intro_confirmed.emit()
	await _wait(3.5) # 3-2-1
	_check("play starts", level.state == Main.State.PLAYING)
	var gun_ids: Array = level.weapon_manager.weapons.map(func(gun: Node) -> String: return gun.gun_id)
	_check("has all its guns", gun_ids == Array(level.level.weapon_ids), "%s, wants %s" % [gun_ids, level.level.weapon_ids])
	await _use_every_gun(level.weapon_manager, level.target_manager)
	_check("hits score", level.score > 0, "score %d" % level.score)
	level.score = maxi(level.score, level.level.hits_for_stars.x) # Pass it
	level.level_timer.start(0.3)
	for i in 100:
		await _wait(0.1)
		if get_tree().current_scene and get_tree().current_scene.scene_file_path == _game.END_SCENE:
			break
	await _wait(0.5)
	_check("end screen comes up", get_tree().current_scene.scene_file_path == _game.END_SCENE and _game.last_result.get("passed", false))
	await _screenshot("end")
	var unlocked := mini(index + 2, _game.levels.size())
	var save := ConfigFile.new()
	var error := save.load(_game.PLAYER_SAVE_PATH)
	var saved: int = save.get_value("progress", "unlocked_level_count", 0)
	_check("passing it unlocks the next level, and is saved", error == OK and saved == unlocked, "%d saved, wants %d" % [saved, unlocked])

func _play_tutorial(index: int) -> void:
	_game.start_tutorial(index)
	await _wait(0.8)
	var tutorial: Node = get_tree().current_scene
	_check("tutorial opens", tutorial is Tutorial and tutorial.data == _game.tutorials[index])
	_check("teaches its own gun", tutorial.weapon_manager.current_gun.gun_id == tutorial.data.gun_id, tutorial.data.gun_id)
	_check("has a guide", tutorial.data.steps.size() > 0 and tutorial.data.reload_texts.size() > 0 and not tutorial.guide.text.is_empty(), tutorial.guide.text)
	await _screenshot("start")
	await _use_every_gun(tutorial.weapon_manager, tutorial.target_manager)

#endregion

## Fires each gun at a target, then opens its reload.
func _use_every_gun(weapon_manager: Node, target_manager: Node) -> void:
	target_manager.shot_resolved.connect(func(hit_count: int, _kills: Array, _broken: Array) -> void: _hits += hit_count)
	for i in weapon_manager.weapons.size():
		weapon_manager.equip_weapon(i)
		var gun: Node = weapon_manager.current_gun
		var fired := false
		var saw_target := false
		_hits = 0
		for attempt in TRIES:
			if attempt > 0:
				gun.complete_reload()
			_held_target = await _find_target()
			saw_target = saw_target or _held_target != null
			await _wait(0.1)
			fired = await _fire(gun) or fired
			if attempt == 0:
				await _screenshot("fire_" + gun.gun_id)
			await _wait(gun.ignition_delay + gun.fire_delay + 0.3)
			if _hits > 0:
				break
		_held_target = null
		_check(gun.gun_id + " fires", fired)
		_check(gun.gun_id + " hits a target", _hits > 0, "" if saw_target else "no target ever appeared")
		gun.request_reload()
		await _wait(0.6)
		var open: bool = weapon_manager.is_minigame_open()
		_check(gun.gun_id + " reload opens", open)
		await _screenshot("reload_" + gun.gun_id)
		if open:
			weapon_manager.force_close_minigame()
		await _wait(0.2)

## Pulls the trigger. A gun that doesn't fire may need its second button first (the revolver is cocked with it).
func _fire(gun: Node) -> bool:
	var before: int = gun.current_ammo
	gun.try_fire()
	if gun.current_ammo == before:
		gun.try_fire_alt()
		await _wait(0.3)
		gun.try_fire()
	return gun.current_ammo < before

func _find_target() -> Node2D:
	for i in int(TARGET_WAIT / 0.1):
		for target: Node in get_tree().root.find_children("*", "Target", true, false):
			if target.broken or target.is_queued_for_deletion():
				continue
			target.freeze = true
			# The mouse may be outside the window, and a target that leaves the screen removes itself.
			for notifier in target.find_children("*", "VisibleOnScreenNotifier2D", true, false):
				for connection in notifier.screen_exited.get_connections():
					notifier.screen_exited.disconnect(connection.callable)
			return target
		await _wait(0.1)
	return null

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _screenshot(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.resize(960, 540)
	image.save_png("%s/%s_%s.png" % [_results, _part, tag])

func _check(what: String, passed: bool, detail: Variant = "") -> bool:
	_write("%s %s%s" % ["PASS" if passed else "FAIL", what, "" if str(detail).is_empty() else " (%s)" % detail])
	return passed

func _write(line: String) -> void:
	_lines.append(line)
	var file := FileAccess.open("%s/%s.txt" % [_results, _part], FileAccess.WRITE)
	file.store_string("\n".join(_lines) + "\n")
