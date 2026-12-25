class_name Tutorial
extends Node2D
## Calm range for one weapon (GameState.current_tutorial): static targets, no clock, no score,
## nothing saved. Text at the top explains the current step; the player leaves from the pause menu.

## Seconds until a broken target is back.
@export var respawn_time: float = 1.5
## Added under the step text while the gun is empty.
@export var empty_text: String = "Out of rounds. Press R to reload."
@export var ambience: AudioStream
@export var ambience_volume_db: float = 0.0

var data: TutorialData
var _step: int = 0
## How often the current step's event has happened.
var _done: int = 0
var _was_reloading: bool = false

@onready var weapon_manager: WeaponManager = $WeaponManager
@onready var target_manager: TargetManager = $TargetManager
## The targets of the range, placed in the scene: any instances whose root extends Target.
@onready var targets: Node2D = $Targets
@onready var shot_feedback: ShotFeedback = $ShotFeedback
@onready var screen_shake: ScreenShake = $ScreenShake
@onready var hud: Hud = $Hud
@onready var pause_menu: PauseMenu = $PauseMenu
@onready var guide: Label = $Guide/Text
@onready var leave_hint: Label = $Guide/LeaveHint

func _ready() -> void:
	data = GameState.current_tutorial
	if data == null: # Scene run on its own from the editor
		data = GameState.tutorials[0]
		GameState.current_tutorial = data
	weapon_manager.weapon_changed.connect(func(gun: Gun) -> void: hud.set_weapons(weapon_manager.weapons, gun))
	weapon_manager.ammo_changed.connect(func(_current: int, _max: int) -> void: hud.set_ammo(weapon_manager.current_gun))
	weapon_manager.gun_fired.connect(_on_gun_fired)
	target_manager.shot_landed.connect(_on_shot_landed)
	target_manager.shot_resolved.connect(_on_shot_resolved)
	hud.hide_score_and_time()
	weapon_manager.set_allowed_weapons([data.gun_id] as Array[String])
	weapon_manager.input_enabled = true
	guide.text = "" # Filled in _process
	for target: Target in targets.get_children():
		_respawn_when_broken(target)
	GameState.play_ambience(ambience, ambience_volume_db)

func _process(_delta: float) -> void:
	var reloading := weapon_manager.is_minigame_open()
	var gun := weapon_manager.current_gun
	if reloading:
		hud.show_reload(gun, weapon_manager.active_minigame)
	elif _was_reloading and gun.current_ammo == gun.max_ammo:
		_count(TutorialStep.Event.RELOAD) # However it was closed: R would do nothing on a full gun
	_was_reloading = reloading
	leave_hint.visible = not reloading # Esc only closes the reload then
	guide.text = _reload_text() if reloading else _step_text()

func _unhandled_input(event: InputEvent) -> void:
	# Esc with a reload open is consumed by the minigame (it closes instead).
	if event.is_action_pressed("ui_cancel") and not pause_menu.visible and not weapon_manager.is_minigame_open():
		get_viewport().set_input_as_handled()
		pause_menu.open()

#region Guide

func _reload_text() -> String:
	var id := String(weapon_manager.active_minigame.current_step)
	var index := data.reload_texts.keys().find(id)
	if index < 0:
		return ""
	return "Step %d of %d: %s" % [index + 1, data.reload_texts.size(), data.reload_texts[id]]

func _step_text() -> String:
	var asks_reload := false
	var text := data.done_text
	if _step < data.steps.size():
		text = data.steps[_step].text
		asks_reload = data.steps[_step].done_on == TutorialStep.Event.RELOAD
	if weapon_manager.current_gun.current_ammo <= 0 and not asks_reload:
		text += "\n" + empty_text
	return text

func _count(event: TutorialStep.Event) -> void:
	if _step >= data.steps.size() or data.steps[_step].done_on != event:
		return
	_done += 1
	if _done >= data.steps[_step].count:
		_step += 1
		_done = 0

#endregion

## A new target of the same kind takes this one's place some time after it is broken.
func _respawn_when_broken(target: Target) -> void:
	var respawn := _place_target.bind(load(target.scene_file_path), target.transform)
	target.destroyed.connect(func(_points: int, _at: Vector2) -> void:
		get_tree().create_timer(respawn_time, false).timeout.connect(respawn))

func _place_target(scene: PackedScene, at: Transform2D) -> void:
	var target: Target = scene.instantiate()
	target.transform = at
	targets.add_child(target)
	_respawn_when_broken(target)

func _on_gun_fired(_damage: int, _spread: float) -> void:
	var gun := weapon_manager.last_fired_gun
	screen_shake.add(gun.screen_shake)
	screen_shake.kick(gun.screen_kick)
	_count(TutorialStep.Event.SHOT)

func _on_shot_landed(at: Vector2, radius: float, hit_count: int) -> void:
	shot_feedback.add_shot(at, radius, hit_count > 0, weapon_manager.last_fired_gun)

func _on_shot_resolved(hit_count: int, _kills: Array[Vector2], broken: Array[Target]) -> void:
	for target in broken:
		target.play_break_sound()
	if hit_count > 0:
		_count(TutorialStep.Event.HIT)
