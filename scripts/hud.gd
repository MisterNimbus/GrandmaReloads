class_name Hud
extends CanvasLayer
## All in-level UI. Layout lives in hud.tscn; styling comes from assets/ui/ui_theme.tres.

signal intro_confirmed

## How far "+N" popups rise and how long they last.
@export var popup_rise: float = 60.0
@export var popup_time: float = 0.8
## Size the timer jumps to on each last-seconds tick before shrinking back.
@export var time_pulse_scale: float = 1.4
@export var time_pulse_time: float = 0.3

## Seconds a mid-level callout ("Passed!") stays before fading.
@export var callout_time: float = 1.0

@export_group("Ammo row")
## Text for a loaded, fired and empty chamber, for guns without an ammo_display_scene.
@export var live_glyph: String = "o"
@export var spent_glyph: String = "x"
@export var empty_glyph: String = "-"

var _time_pulse: Tween
var _center_flash: Tween
## Gun -> its AmmoDisplay (one per gun, so e.g. the revolver's cylinder keeps its turn).
var _ammo_displays: Dictionary = {}

@onready var score_label: Label = $ScoreLabel
@onready var time_label: Label = $TimeLabel
@onready var weapon_list: Label = $WeaponPanel/WeaponList
@onready var ammo_label: Label = $WeaponPanel/AmmoLabel
@onready var reload_prompt: Label = $ReloadPrompt
@onready var center_label: Label = $CenterLabel
@onready var intro_panel: Control = $IntroPanel
@onready var intro_title: Label = $IntroPanel/VBox/Title
@onready var intro_goal: Label = $IntroPanel/VBox/Goal
@onready var intro_note: Label = $IntroPanel/VBox/Note

func _ready() -> void:
	reload_prompt.hide()
	center_label.hide()
	intro_panel.hide()

func _input(event: InputEvent) -> void:
	if intro_panel.visible and event.is_action_pressed("shoot"):
		get_viewport().set_input_as_handled()
		intro_panel.hide()
		intro_confirmed.emit()

## For play without a score or a clock (tutorials).
func hide_score_and_time() -> void:
	score_label.hide()
	time_label.hide()

func set_time(seconds_left: float) -> void:
	var total := ceili(maxf(seconds_left, 0.0))
	time_label.text = "%d:%02d" % [total / 60, total % 60]

## Briefly enlarges the timer (last-seconds warning).
func pulse_time() -> void:
	if _time_pulse and _time_pulse.is_valid():
		_time_pulse.kill()
	time_label.pivot_offset = time_label.size / 2.0
	time_label.scale = Vector2.ONE * time_pulse_scale
	_time_pulse = create_tween()
	_time_pulse.tween_property(time_label, "scale", Vector2.ONE, time_pulse_time) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## stars_at = score needed for 1, 2 and 3 stars. Shows the next goal still ahead.
func set_score(score: int, stars_at: Vector3i) -> void:
	if score < stars_at.x:
		score_label.text = "Score: %d / %d to pass" % [score, stars_at.x]
	elif score < stars_at.y:
		score_label.text = "Score: %d / %d for 2 stars" % [score, stars_at.y]
	elif score < stars_at.z:
		score_label.text = "Score: %d / %d for 3 stars" % [score, stars_at.z]
	else:
		score_label.text = "Score: %d (3 stars)" % score

func set_weapons(guns: Array[Gun], active: Gun) -> void:
	var lines: PackedStringArray = []
	for gun in guns:
		lines.append(("> " if gun == active else "   ") + gun.display_name)
	weapon_list.text = "\n".join(lines)

## Ammo count plus the gun's AmmoDisplay (its rounds as art). Guns without one get a text row:
## one glyph per chamber in the order they fire, the next one in brackets.
func set_ammo(gun: Gun) -> void:
	if gun.current_ammo > 0:
		reload_prompt.hide()
	var display := _ammo_display_for(gun)
	for other: Gun in _ammo_displays:
		_ammo_displays[other].visible = other == gun
	if display:
		display.show_gun(gun)
		ammo_label.text = "Ammo: %d / %d" % [gun.current_ammo, gun.max_ammo]
		return
	var states := gun.display_chambers()
	var next := gun.next_display_index()
	var row: PackedStringArray = []
	for i in states.size():
		var glyph := live_glyph
		if states[i] == Gun.Chamber.SPENT:
			glyph = spent_glyph
		elif states[i] == Gun.Chamber.EMPTY:
			glyph = empty_glyph
		row.append("[%s]" % glyph if i == next else glyph)
	ammo_label.text = "Ammo: %d / %d   %s" % [gun.current_ammo, gun.max_ammo, " ".join(row)]

## The gun's AmmoDisplay, made on first use and placed above the ammo count. Null if it has none.
func _ammo_display_for(gun: Gun) -> AmmoDisplay:
	if _ammo_displays.has(gun):
		return _ammo_displays[gun]
	if gun.ammo_display_scene == null:
		return null
	var display := gun.ammo_display_scene.instantiate() as AmmoDisplay
	if display == null:
		push_warning("%s: ammo_display_scene root must extend AmmoDisplay" % gun.name)
		return null
	display.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var panel := ammo_label.get_parent()
	panel.add_child(display)
	panel.move_child(display, ammo_label.get_index())
	_ammo_displays[gun] = display
	display.bind_gun(gun)
	return display

## Called every frame while `gun`'s reload minigame is open: its display shows the loading live.
func show_reload(gun: Gun, minigame: ReloadMinigame) -> void:
	var display := _ammo_display_for(gun)
	if display:
		display.show_reload(gun, minigame)

func show_reload_prompt() -> void:
	reload_prompt.show()

func show_hit_popup(text: String, at: Vector2) -> void:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	label.position = at
	var tween := label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", at.y - popup_rise, popup_time)
	tween.tween_property(label, "modulate:a", 0.0, popup_time)
	tween.chain().tween_callback(label.queue_free)

func show_intro(level: LevelData) -> void:
	intro_title.text = level.level_name
	intro_goal.text = "Score %d points in %d seconds
(%d for 2 stars, %d for 3 stars)" % [
		level.hits_for_stars.x, int(level.time_limit), level.hits_for_stars.y, level.hits_for_stars.z]
	intro_note.text = level.new_weapon_note
	intro_note.visible = level.new_weapon_note != ""
	intro_panel.show()

func show_center_text(text: String) -> void:
	_stop_center_flash()
	center_label.text = text
	center_label.show()

## Shows text in the centre with a pop, then fades it out (mid-level callouts).
func flash_center_text(text: String) -> void:
	show_center_text(text)
	center_label.pivot_offset = center_label.size / 2.0
	center_label.scale = Vector2.ONE * time_pulse_scale
	_center_flash = create_tween()
	_center_flash.tween_property(center_label, "scale", Vector2.ONE, time_pulse_time) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_center_flash.tween_interval(callout_time)
	_center_flash.tween_property(center_label, "modulate:a", 0.0, 0.3)
	_center_flash.tween_callback(hide_center_text)

func hide_center_text() -> void:
	_stop_center_flash()
	center_label.hide()

## Ends a running flash and restores the label, so later text (e.g. "Time!") shows normally.
func _stop_center_flash() -> void:
	if _center_flash and _center_flash.is_valid():
		_center_flash.kill()
	center_label.scale = Vector2.ONE
	center_label.modulate.a = 1.0
