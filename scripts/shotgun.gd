extends Gun
class_name Shotgun

func _init() -> void:
	display_name = "Shotgun"
	gun_id = "shotgun"
	max_ammo = 2 # Double barrel
	damage = 25
	fire_delay = 0.8
	spread_radius = 75.0 # Pixels around the crosshair that take damage
