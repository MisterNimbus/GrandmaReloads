extends Gun
class_name MuzzleLoader

@export_category("Muzzleloader Particles")
@export var flash_pan_particles: Array[GPUParticles2D] = []
@export var muzzle_particles: Array[GPUParticles2D] = []

func _init() -> void:
	display_name = "Muzzleloader"
	gun_id = "muzzleloader"
	max_ammo = 1
	damage = 50 # Hits hardest: muzzleloader > revolver > shotgun
	fire_delay = 0.1
	ignition_delay = 0.15 # This creates the classic flintlock delay
	points_per_target = 2 # Hardest gun to hit with
	muzzle_distance = 239.0 # Sprite offset 81 + muzzle particles 158
	screen_shake = 0.6

func _ready() -> void:
	super._ready() # Crucial: Runs the node generation/adoption in the base Gun script!
	
	trigger_pulled.connect(_on_trigger_pulled)
	fired.connect(_on_fired)
	set_view_rest(&"cocked") # Starts loaded, so ready to fire

func _on_trigger_pulled() -> void:
	play_view(&"fire", &"rest") # The cock falls; the shot follows after ignition_delay
	for particle in flash_pan_particles:
		if is_instance_valid(particle):
			particle.restart()

## Loaded again: the cock is pulled back as the gun comes up.
func complete_reload(amount: int = -1) -> void:
	super.complete_reload(amount)
	if current_ammo > 0:
		play_view(&"cocking", &"cocked")

func _on_fired(_dmg: int, _spread: float) -> void:
	
	for particle in muzzle_particles:
		if is_instance_valid(particle):
			particle.restart()
