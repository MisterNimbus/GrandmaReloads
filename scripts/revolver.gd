extends Gun
class_name Revolver

func _init() -> void:
	display_name = "Revolver"
	gun_id = "revolver"
	max_ammo = 6
	damage = 15
	fire_delay = 0.4
	combo_window = 1.0 # Consecutive hits less than 1 s apart build a combo
	max_combo_multiplier = 3
