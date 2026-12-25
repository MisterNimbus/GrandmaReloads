extends Gun
class_name Shotgun
## Double barrel: left mouse fires the left barrel (chamber 0), right mouse the right (chamber 1).

const LEFT := 0
const RIGHT := 1

@export_category("Shotgun Particles")
## Restarted each time that barrel fires (muzzle sparks, smoke).
@export var left_barrel_particles: Array[GPUParticles2D] = []
@export var right_barrel_particles: Array[GPUParticles2D] = []

var _firing_barrel: int = LEFT

func _init() -> void:
	display_name = "Shotgun"
	gun_id = "shotgun"
	max_ammo = 2 # Double barrel
	damage = 10 # Lightest per pellet cloud; it makes up for it with spread
	fire_delay = 0.3 # Short, so both barrels can go off in quick succession
	spread_radius = 75.0 # Pixels around the crosshair that take damage
	multi_kill_multiplier = 2 # Bunched-up targets hit by one shot count double
	recoil_distance = 40.0 # Kicks hardest of the guns in the hands
	max_recoil_distance = 60.0
	recoil_recovery_time = 0.35
	screen_kick = 14.0
	screen_shake = 0.5

func _ready() -> void:
	super._ready()
	fired.connect(_on_fired)

func _on_fired(_dmg: int, _spread: float) -> void:
	var particles := left_barrel_particles if _firing_barrel == LEFT else right_barrel_particles
	for particle in particles:
		if is_instance_valid(particle):
			particle.restart()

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
