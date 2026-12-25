extends Gun
class_name Revolver
## Single action: right mouse cocks the hammer, which turns the cylinder one hole on; only a cocked
## revolver fires (left mouse), and the hammer falls on the chamber that arrived under it. An empty
## or fired chamber just clicks, so gaps in the cylinder cost a cock and a pull (Russian roulette).
## After a reload the cylinder closes uncocked with the top chamber (as seen while loading) under
## the hammer, so the first cock brings up the next chamber in firing_order and the top one fires last.

signal hammer_cocked ## Right mouse cocked it; ready to fire after cock_time
signal hammer_fell(live: bool) ## Trigger pulled; live = a round went off (false = dry click)
signal hammer_lowered ## Uncocked without firing (the cylinder was opened for a reload)

## Chamber indices in the order they come under the hammer (indices as in the reload minigame:
## 0 top, 1 upper-left, 2 upper-right, 3 lower-left, 4 lower-right, 5 bottom).
## Default turns counter-clockwise as seen from behind.
@export var firing_order: Array[int] = [0, 1, 3, 5, 4, 2]
## Seconds cocking takes; the trigger can't be pulled until it is done.
@export var cock_time: float = 0.1
## Played when the hammer is cocked (right mouse).
@export var cock_sound: AudioStream

## Position in firing_order of the chamber under the hammer.
var _hammer: int = 0
var _firing_chamber: int = 0
## The hammer is back and the cylinder has turned: the next left click fires.
var _cocked: bool = false

func _init() -> void:
	display_name = "Revolver"
	gun_id = "revolver"
	max_ammo = 6
	damage = 20 # Two hits break a health-30 target
	fire_delay = 0.4
	points_per_target = 2
	combo_window = 1.0 # Consecutive hits less than 1 s apart build a combo
	max_combo_multiplier = 3
	screen_kick = 5.0

func _ready() -> void:
	super._ready()
	fired.connect(_on_fired)

## Restarts every GPUParticles2D under Sprite2D (muzzle sparks, smoke), so effects added there in
## the scene play with the shot by themselves. A dry click never gets here.
func _on_fired(_dmg: int, _spread: float) -> void:
	for child in sprite.get_children():
		var particles := child as GPUParticles2D
		if particles:
			particles.restart()

## Right mouse: cock the hammer, turning the next chamber under it. Does nothing if already cocked.
func try_fire_alt() -> bool:
	if not can_shoot or _cocked or firing_order.is_empty():
		return false
	_hammer = (_hammer + 1) % firing_order.size()
	_cocked = true
	_play_sound(cock_sound)
	play_view(&"cocking", &"cocked", cock_time)
	hammer_cocked.emit()
	ammo_changed.emit(current_ammo, max_ammo) # The cylinder turned (the HUD turns with it)
	_lock_trigger(cock_time)
	return true

## Left mouse: only a cocked hammer falls, on whatever chamber is under it.
func try_fire() -> bool:
	if not can_shoot or not _cocked or firing_order.is_empty():
		return false
	_cocked = false
	play_view(&"fire", &"idle")
	var chamber := firing_order[_hammer]
	if chamber >= chambers.size() or chambers[chamber] != Chamber.LIVE:
		hammer_fell.emit(false)
		_play_sound(empty_click_sound)
		if current_ammo <= 0:
			out_of_ammo.emit() # Only nag about reloading when nothing is left to fire
		_lock_trigger(fire_delay) # A dry pull takes as long as a shot
		return false
	_firing_chamber = chamber
	hammer_fell.emit(true)
	_fire()
	return true

## The chamber under the hammer, lined up with the barrel: the one cocked or last fired (index as
## in chambers). The HUD cylinder keeps it at the top.
func current_chamber() -> int:
	return firing_order[_hammer % firing_order.size()] if not firing_order.is_empty() else -1

## The chamber the next pull fires: the one under a cocked hammer, else the one the next cock
## brings up (index as in chambers).
func next_chamber() -> int:
	return firing_order[_next_position() % firing_order.size()] if not firing_order.is_empty() else -1

## Chambers starting with the one the next pull fires, in the order the pulls reach them.
func display_chambers() -> Array[int]:
	var states: Array[int] = []
	for i in firing_order.size():
		var chamber := firing_order[(_next_position() + i) % firing_order.size()]
		states.append(chambers[chamber] if chamber < chambers.size() else Chamber.EMPTY)
	return states

## The first chamber in display_chambers() fires next, live or not (an empty one just clicks).
func next_display_index() -> int:
	return -1 if firing_order.is_empty() else 0

## Position in firing_order of the chamber the next pull fires.
func _next_position() -> int:
	return _hammer if _cocked else _hammer + 1

# The hammer resets before super(), which tells the HUD about the new chambers.
func set_chamber_state(state: Array[int]) -> void:
	_uncock_for_reload()
	super.set_chamber_state(state)

func complete_reload(amount: int = -1) -> void:
	_uncock_for_reload()
	super.complete_reload(amount)

## The cylinder was swung out and closed again: top chamber under the hammer, uncocked.
func _uncock_for_reload() -> void:
	_hammer = 0
	if _cocked:
		_cocked = false
		set_view_rest(&"idle")
		hammer_lowered.emit()

func _consume_round() -> void:
	chambers[_firing_chamber] = Chamber.SPENT
	current_ammo = chambers.count(Chamber.LIVE)

## Blocks cocking and firing for this many seconds (cocking, or a dry pull).
func _lock_trigger(seconds: float) -> void:
	if seconds <= 0.0:
		return
	can_shoot = false
	await get_tree().create_timer(seconds, false).timeout
	can_shoot = true
