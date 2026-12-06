extends Gun
class_name Shotgun
## Double barrel: left mouse fires the left barrel, right mouse the right barrel.

const LEFT := 0
const RIGHT := 1

var barrels: Array[bool] = [true, true]

func _init() -> void:
	display_name = "Shotgun"
	gun_id = "shotgun"
	max_ammo = 2 # Double barrel
	damage = 25
	fire_delay = 0.3 # Short, so both barrels can go off in quick succession
	spread_radius = 75.0 # Pixels around the crosshair that take damage

func try_fire() -> bool:
	return _try_barrel(LEFT)

func try_fire_alt() -> bool:
	return _try_barrel(RIGHT)

func _try_barrel(index: int) -> bool:
	if not can_shoot:
		return false
	if not barrels[index]:
		_play_sound(empty_click_sound)
		out_of_ammo.emit()
		return false
	barrels[index] = false
	_fire()
	return true

func chamber_state() -> Array[bool]:
	var state: Array[bool] = []
	state.assign(barrels)
	return state

func set_chamber_state(state: Array[bool]) -> void:
	for i in barrels.size():
		barrels[i] = i < state.size() and state[i]
	super.set_chamber_state(barrels)

func complete_reload(amount: int = -1) -> void:
	# Fill empty barrels left to right
	var to_load: int = barrels.size() if amount < 0 else amount
	for i in barrels.size():
		if to_load > 0 and not barrels[i]:
			barrels[i] = true
			to_load -= 1
	super.set_chamber_state(barrels)
