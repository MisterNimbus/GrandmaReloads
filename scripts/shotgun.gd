extends Gun
class_name Shotgun
## Double barrel: left mouse fires the left barrel (chamber 0), right mouse the right (chamber 1).

const LEFT := 0
const RIGHT := 1

var _firing_barrel: int = LEFT

func _init() -> void:
	display_name = "Shotgun"
	gun_id = "shotgun"
	max_ammo = 2 # Double barrel
	damage = 10 # Lightest per pellet cloud; it makes up for it with spread
	fire_delay = 0.3 # Short, so both barrels can go off in quick succession
	spread_radius = 75.0 # Pixels around the crosshair that take damage
	multi_kill_multiplier = 2 # Bunched-up targets hit by one shot count double
	screen_kick = 14.0

## Each barrel has its own trigger, so no single "next" round.
func next_display_index() -> int:
	return -1

func try_fire() -> bool:
	return _try_barrel(LEFT)

func try_fire_alt() -> bool:
	return _try_barrel(RIGHT)

func _try_barrel(index: int) -> bool:
	if not can_shoot or index >= chambers.size():
		return false
	if chambers[index] != Chamber.LIVE:
		_play_sound(empty_click_sound)
		if current_ammo <= 0:
			out_of_ammo.emit() # Only nag about reloading when the other barrel is empty too
		return false
	_firing_barrel = index
	_fire()
	return true

func _consume_round() -> void:
	chambers[_firing_barrel] = Chamber.SPENT
	current_ammo = chambers.count(Chamber.LIVE)
