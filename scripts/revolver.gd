extends Gun
class_name Revolver
## Each trigger pull first turns the cylinder one hole on, then the hammer falls on the chamber that
## arrived under it. An empty or fired chamber just clicks, so gaps in the cylinder cost a pull
## (Russian roulette). After a reload the cylinder closes with the top chamber (as seen while
## loading) under the hammer, so the first pull fires the next chamber in firing_order and the top
## one fires last.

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
	screen_kick = 5.0

func try_fire() -> bool:
	if not can_shoot or firing_order.is_empty():
		return false
	# The pull turns the cylinder first, then the hammer falls on whatever is now under it.
	_hammer = (_hammer + 1) % firing_order.size()
	var chamber := firing_order[_hammer]
	if chamber >= chambers.size() or chambers[chamber] != Chamber.LIVE:
		_play_sound(empty_click_sound)
		if current_ammo <= 0:
			out_of_ammo.emit() # Only nag about reloading when nothing is left to fire
		ammo_changed.emit(current_ammo, max_ammo) # The cylinder turned (the HUD turns with it)
		_cycle_trigger()
		return false
	_firing_chamber = chamber
	_fire()
	return true

## The chamber under the hammer, lined up with the barrel: the one the last pull fired (index as
## in chambers). The HUD cylinder keeps it at the top.
func current_chamber() -> int:
	return firing_order[_hammer % firing_order.size()] if not firing_order.is_empty() else -1

## The chamber the next pull turns under the hammer and fires (index as in chambers).
func next_chamber() -> int:
	return firing_order[(_hammer + 1) % firing_order.size()] if not firing_order.is_empty() else -1

## Chambers starting with the one the next pull fires, in the order the pulls reach them.
func display_chambers() -> Array[int]:
	var states: Array[int] = []
	for i in firing_order.size():
		var chamber := firing_order[(_hammer + 1 + i) % firing_order.size()]
		states.append(chambers[chamber] if chamber < chambers.size() else Chamber.EMPTY)
	return states

## The first chamber in display_chambers() fires next, live or not (an empty one just clicks).
func next_display_index() -> int:
	return -1 if firing_order.is_empty() else 0

# The hammer resets before super(), which tells the HUD about the new chambers.
func set_chamber_state(state: Array[int]) -> void:
	_hammer = 0 # The cylinder was swung out and closed again
	super.set_chamber_state(state)

func complete_reload(amount: int = -1) -> void:
	_hammer = 0
	super.complete_reload(amount)

func _consume_round() -> void:
	chambers[_firing_chamber] = Chamber.SPENT
	current_ammo = chambers.count(Chamber.LIVE)

## A dry pull takes as long as a shot, so empty chambers can't be clicked past instantly.
func _cycle_trigger() -> void:
	can_shoot = false
	await get_tree().create_timer(fire_delay, false).timeout
	can_shoot = true
