extends Gun
class_name Revolver
## Each trigger pull fires the chamber under the hammer and turns the cylinder one hole on.
## An empty or fired chamber just clicks, so gaps in the cylinder cost a pull (Russian roulette).
## After a reload the cylinder closes with the top chamber (as seen while loading) under the hammer.

## Chamber indices in the order they come under the hammer (indices as in the reload minigame:
## 0 top, 1 upper-left, 2 upper-right, 3 lower-left, 4 lower-right, 5 bottom).
## Default turns counter-clockwise as seen from behind.
@export var firing_order: Array[int] = [0, 1, 3, 5, 4, 2]

## Position in firing_order of the chamber under the hammer.
var _hammer: int = 0
var _firing_chamber: int = 0

func _init() -> void:
	display_name = "Revolver"
	gun_id = "revolver"
	max_ammo = 6
	damage = 15
	fire_delay = 0.4
	combo_window = 1.0 # Consecutive hits less than 1 s apart build a combo
	max_combo_multiplier = 3

func try_fire() -> bool:
	if not can_shoot or firing_order.is_empty():
		return false
	var chamber := firing_order[_hammer % firing_order.size()]
	_hammer = (_hammer + 1) % firing_order.size() # The pull turns the cylinder either way
	if chamber >= chambers.size() or chambers[chamber] != Chamber.LIVE:
		_play_sound(empty_click_sound)
		if current_ammo <= 0:
			out_of_ammo.emit() # Only nag about reloading when nothing is left to fire
		_cycle_trigger()
		return false
	_firing_chamber = chamber
	_fire()
	return true

## The chamber that fires on the next pull (index as in chambers).
func next_chamber() -> int:
	return firing_order[_hammer % firing_order.size()] if not firing_order.is_empty() else -1

func set_chamber_state(state: Array[int]) -> void:
	super.set_chamber_state(state)
	_hammer = 0 # The cylinder was swung out and closed again

func complete_reload(amount: int = -1) -> void:
	super.complete_reload(amount)
	_hammer = 0

func _consume_round() -> void:
	chambers[_firing_chamber] = Chamber.SPENT
	current_ammo = chambers.count(Chamber.LIVE)

## A dry pull takes as long as a shot, so empty chambers can't be clicked past instantly.
func _cycle_trigger() -> void:
	can_shoot = false
	await get_tree().create_timer(fire_delay, false).timeout
	can_shoot = true
