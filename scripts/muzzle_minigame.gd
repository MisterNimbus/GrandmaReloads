extends ReloadMinigame
class_name MuzzleMinigame
## Pour powder from the horn into the muzzle, then drop the lead ball in.

@export_category("Hints")
@export var horn_ring_radius: float = 240.0
@export var ball_ring_radius: float = 60.0
@export var muzzle_ring_radius: float = 140.0
## Shown while pouring: the keys that tilt the horn.
@export var tilt_cue: String = "Up / Down: tilt"

# Make sure these paths match your scene exactly
@onready var muzzle_zone: MuzzleZone = $MusketMuzzle/MuzzleZone
## Where the hints point: the mouth of the barrel (the zone itself sits deeper inside).
@onready var mouth: Marker2D = $MusketMuzzle/Mouth
## Where the ball is let go: it only goes in from above.
@onready var above_mouth: Marker2D = $MusketMuzzle/AboveMouth
@onready var horn: InteractableItem = $InteractableItem
@onready var ball: InteractableItem = $LeadBall

func _ready() -> void:
	super._ready()
	muzzle_zone.item_accepted.connect(_on_item_accepted)
	muzzle_zone.muzzle_fully_loaded.connect(_on_fully_loaded)
	_update_label()
	set_step(&"powder")
	hint.show_drag(horn.get_node("HintCenter"), horn_ring_radius, [mouth], muzzle_ring_radius)
	hint.show_cue(tilt_cue)

func _on_item_accepted(_item: InteractableItem) -> void:
	_update_label()
	if current_step == &"powder" and _powder_full():
		set_step(&"ball")
		hint.show_drag(ball, ball_ring_radius, [above_mouth], ball_ring_radius)

func _powder_full() -> bool:
	return muzzle_zone.current_powder >= muzzle_zone.required_powder_amount

func _update_label() -> void:
	if not instruction_label:
		return
	if _powder_full():
		instruction_label.text = "Loaded %d / 1" % int(muzzle_zone.has_ball)
	else:
		instruction_label.text = "Powder %d / %d" % [muzzle_zone.current_powder, muzzle_zone.required_powder_amount]

# Caught the signal! Time to close the minigame.
func _on_fully_loaded() -> void:
	hint.clear()
	# Wait a fraction of a second so the player sees the ball go in
	await get_tree().create_timer(0.5).timeout
	# Emits 'reload_finished', which tells WeaponManager to refill the gun
	finish_minigame()
