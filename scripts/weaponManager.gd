extends Node2D
class_name WeaponManager
## Owns the player's guns: switching, firing input, and opening reload minigames.
## To add a gun: instance its scene under WeaponManager in main.tscn, add it to `weapons`,
## and add its gun_id to the levels that should have it.

signal gun_fired(damage: int, spread_radius: float)
signal weapon_changed(gun: Gun)
signal ammo_changed(current: int, max_ammo: int) ## Only for the active gun
signal out_of_ammo ## Active gun clicked while empty
signal reload_completed(duration: float) ## Seconds a fully completed reload took

@export_category("Weapon Setup")
## Expand this array in the Inspector and drag your Gun nodes here
@export var weapons: Array[Gun] = []
## The index of the weapon the player starts the level with (0 is the first)
@export var starting_weapon_index: int = 0

@export_category("Input Actions")
@export var shoot_action: String = "shoot"
@export var shoot_alt_action: String = "shoot_alt"
@export var reload_action: String = "reload"
@export var next_weapon_action: String = "next_weapon"
@export var prev_weapon_action: String = "prev_weapon"
## Number keys 1-9 equip the level's 1st-9th gun directly.
@export var number_keys_select_weapon: bool = true

## A click made while the gun is still cooling down is kept this many seconds and fired
## as soon as the gun is ready, so slightly early clicks aren't lost. 0 = off.
@export var fire_buffer_time: float = 0.12

## Off during intro/countdown/end; the level controller turns it on.
var input_enabled: bool = false
## Buffered trigger: the action ("" = none) and when it was clicked.
var _buffered_action: String = ""
var _buffered_msec: int = 0

var active_minigame: ReloadMinigame
## The gun behind the latest gun_fired (it can differ from current_gun after a quick switch).
var last_fired_gun: Gun
var active_weapon_index: int = -1
var current_gun: Gun
var _reload_started_msec: int = 0

func _ready() -> void:
	# Clean the array to remove any <empty> slots left in the Inspector
	var valid_weapons: Array[Gun] = []
	for weapon in weapons:
		if is_instance_valid(weapon):
			valid_weapons.append(weapon)
	weapons = valid_weapons

	if weapons.is_empty():
		push_warning("WeaponManager has no valid weapons assigned!")
		return

	for weapon in weapons:
		weapon.fired.connect(_on_gun_fired.bind(weapon))
		weapon.out_of_ammo.connect(_on_out_of_ammo)
		weapon.reload_requested.connect(_on_reload_requested)
		weapon.weapon_switched.connect(_on_weapon_switched)
		weapon.ammo_changed.connect(_on_gun_ammo_changed.bind(weapon))
		weapon.unequip()

	starting_weapon_index = clampi(starting_weapon_index, 0, weapons.size() - 1)
	equip_weapon(starting_weapon_index)

## Keeps only guns whose gun_id is listed (in their existing order) and equips the first.
func set_allowed_weapons(ids: Array[String]) -> void:
	var allowed: Array[Gun] = []
	for weapon in weapons:
		if weapon.gun_id in ids:
			allowed.append(weapon)
	if allowed.is_empty():
		# Keep every gun rather than leave the player unarmed (likely a gun_id typo in the level).
		var known: Array[String] = []
		for weapon in weapons:
			known.append(weapon.gun_id)
		push_warning("No weapons match this level's weapon_ids %s; known gun_ids: %s" % [ids, known])
		return
	for weapon in weapons:
		if not weapon in allowed:
			weapon.unequip()
			weapon.process_mode = Node.PROCESS_MODE_DISABLED
	weapons = allowed
	if is_instance_valid(current_gun):
		current_gun.unequip()
	active_weapon_index = -1
	current_gun = null
	equip_weapon(0)

func _process(_delta: float) -> void:
	if _buffered_action.is_empty():
		return
	if not input_enabled or not is_instance_valid(current_gun) or is_instance_valid(active_minigame) \
			or Time.get_ticks_msec() - _buffered_msec > fire_buffer_time * 1000.0:
		_buffered_action = ""
		return
	if current_gun.can_shoot:
		var action := _buffered_action
		_buffered_action = ""
		_pull_trigger(action)

func _input(event: InputEvent) -> void:
	if not input_enabled or not is_instance_valid(current_gun):
		return
	if is_instance_valid(active_minigame):
		return

	if event.is_action_pressed(shoot_action):
		_pull_trigger(shoot_action)
	elif event.is_action_pressed(shoot_alt_action):
		_pull_trigger(shoot_alt_action)
	elif event.is_action_pressed(reload_action):
		current_gun.request_reload()
	elif event.is_action_pressed(next_weapon_action):
		_switch_weapon(1)
	elif event.is_action_pressed(prev_weapon_action):
		_switch_weapon(-1)
	elif number_keys_select_weapon and event is InputEventKey and event.pressed and not event.echo:
		# 1..9 pick the Nth gun of this level, in the order the HUD lists them.
		var slot: int = event.physical_keycode - KEY_1
		if slot >= 0 and slot < mini(weapons.size(), 9) and slot != active_weapon_index:
			equip_weapon(slot)

## Fires now, or buffers the click if the gun is still cooling down and has rounds left
## (an empty gun's click isn't buffered, so a double-click doesn't add a dry click).
func _pull_trigger(action: String) -> void:
	if not current_gun.can_shoot:
		if fire_buffer_time > 0.0 and current_gun.current_ammo > 0:
			_buffered_action = action
			_buffered_msec = Time.get_ticks_msec()
		return
	if action == shoot_alt_action:
		current_gun.try_fire_alt()
	else:
		current_gun.try_fire()

func _switch_weapon(direction: int) -> void:
	if weapons.size() <= 1:
		return
	equip_weapon(posmod(active_weapon_index + direction, weapons.size()))

func equip_weapon(index: int) -> void:
	if index < 0 or index >= weapons.size():
		return
	var next_gun = weapons[index]
	if not is_instance_valid(next_gun):
		return
	if active_weapon_index != -1 and is_instance_valid(current_gun):
		current_gun.unequip()
	active_weapon_index = index
	current_gun = next_gun
	_buffered_action = "" # A click buffered for the old gun doesn't carry over
	weapon_changed.emit(current_gun)
	current_gun.equip()

func is_minigame_open() -> bool:
	return is_instance_valid(active_minigame)

## Closes any open reload minigame (e.g. when time runs out), keeping partially loaded rounds.
func force_close_minigame() -> void:
	_close_minigame(false)
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)

# --- Signal Callbacks ---

func _on_gun_fired(damage: int, spread: float, gun: Gun) -> void:
	last_fired_gun = gun
	gun_fired.emit(damage, spread)

func _on_gun_ammo_changed(current: int, max_ammo: int, gun: Gun) -> void:
	if gun == current_gun:
		ammo_changed.emit(current, max_ammo)

func _on_out_of_ammo() -> void:
	out_of_ammo.emit()

func _on_reload_requested(_gun_id: String) -> void:
	if is_instance_valid(active_minigame):
		return
	if not current_gun.reload_minigame_scene:
		push_warning("No minigame assigned to " + current_gun.name)
		return
	active_minigame = current_gun.reload_minigame_scene.instantiate()
	_reload_started_msec = Time.get_ticks_msec()
	current_gun.hide() # Hands are busy reloading
	add_child(active_minigame)
	active_minigame.setup(current_gun)
	active_minigame.reload_finished.connect(_on_minigame_finished)
	active_minigame.minigame_closed.connect(_close_minigame.bind(false)) # Early exit (R / Esc)

func _on_minigame_finished() -> void:
	_close_minigame(true)

func _on_weapon_switched(crosshair: Texture2D) -> void:
	if crosshair:
		Input.set_custom_mouse_cursor(crosshair, Input.CURSOR_ARROW, crosshair.get_size() / 2.0)

## finished = the minigame was completed. Minigames that report result_chambers() set the
## gun's chambers exactly; otherwise finish fills the gun and partial ones hand over rounds_loaded.
func _close_minigame(finished: bool) -> void:
	if not is_instance_valid(active_minigame):
		active_minigame = null
		return
	if is_instance_valid(current_gun):
		current_gun.show()
		var result := active_minigame.result_chambers()
		if not result.is_empty():
			current_gun.set_chamber_state(result)
		elif finished:
			current_gun.complete_reload()
		elif active_minigame.partial_reload and active_minigame.rounds_loaded > 0:
			current_gun.complete_reload(active_minigame.rounds_loaded)
		if not finished and active_minigame.is_gun_open():
			current_gun.show_closing()
		if finished:
			reload_completed.emit((Time.get_ticks_msec() - _reload_started_msec) / 1000.0)
		# Even if nothing was loaded: the HUD was showing the reload live and goes back to the gun.
		ammo_changed.emit(current_gun.current_ammo, current_gun.max_ammo)
	active_minigame.queue_free()
	active_minigame = null
