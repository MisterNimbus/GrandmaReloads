class_name ChamberMinigame
extends ReloadMinigame
## Generic reload: drag rounds from an AmmoSpawner into every ChamberZone in the scene.
## Reuse it for any gun: build a scene with one ChamberZone per round (match the gun's max_ammo),
## in the same order as the gun's chamber_state(). Extend it (see ShotgunMinigame,
## RevolverMinigame) to add gesture steps around the loading.

@export var insert_sound: AudioStream
@export var finish_sound: AudioStream
## Pause after the last round so the player sees it go in.
@export var finish_delay: float = 0.3
## Finish as soon as every chamber is live. Off for guns that must be closed by a gesture.
@export var auto_finish: bool = true

@export_category("Hints")
## Radius of the hint rings around the ammo box and around each free chamber.
@export var ammo_ring_radius: float = 120.0
@export var chamber_ring_radius: float = 45.0

@export_category("Ejected rounds")
## Sprite for spent shells/casings thrown out by eject_round(). Unset = nothing is drawn.
@export var spent_round_texture: Texture2D
@export var spent_round_scale: Vector2 = Vector2(0.7, 0.7)
## Smoke puff particle sprite. Unset = Godot's default square particles.
@export var smoke_texture: Texture2D

var _chambers: Array[ChamberZone] = []
var _ammo_spawner: AmmoSpawner
var _finishing: bool = false

func _ready() -> void:
	super._ready()
	for node in _get_all_children(self):
		if node is ChamberZone:
			_chambers.append(node)
			node.chamber_filled.connect(_on_chamber_filled)
		elif node is AmmoSpawner:
			_ammo_spawner = node
	_update_label()

func setup(gun: Gun) -> void:
	var state := gun.chamber_state()
	if _chambers.size() != state.size():
		push_warning("%s has %d chambers but the gun holds %d rounds" % [name, _chambers.size(), state.size()])
	for i in mini(state.size(), _chambers.size()):
		_chambers[i].set_state(state[i])
	_update_label()
	show_load_step()

func result_chambers() -> Array[int]:
	var state: Array[int] = []
	for chamber in _chambers:
		state.append(chamber.state)
	return state

func _on_chamber_filled() -> void:
	rounds_loaded += 1
	play_sound(insert_sound)
	_update_label()
	if auto_finish:
		show_load_step()
		if filled_count() == _chambers.size():
			close_and_finish()

## Step "load": hints at the ammo and every free chamber. Returns false, with no hint, when no
## chamber is free (time to close the gun).
func show_load_step() -> bool:
	set_step(&"load")
	var free: Array[Node2D] = []
	for chamber in _chambers:
		if chamber.state == Gun.Chamber.EMPTY:
			free.append(chamber)
	if free.is_empty():
		return false
	hint.show_drag(_ammo_spawner, ammo_ring_radius, free, chamber_ring_radius)
	return true

## Plays finish_sound and finishes after finish_delay.
func close_and_finish() -> void:
	if _finishing:
		return
	_finishing = true
	play_sound(finish_sound)
	# A child timer dies with the minigame if it gets closed during the delay.
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = maxf(finish_delay, 0.01)
	timer.timeout.connect(finish_minigame)
	add_child(timer)
	timer.start()

func set_chambers_accepting(value: bool) -> void:
	for chamber in _chambers:
		chamber.accepting = value

func set_chambers_visible(value: bool) -> void:
	for chamber in _chambers:
		chamber.visible = value

func filled_count() -> int:
	return _chambers.filter(func(c: ChamberZone) -> bool: return c.is_live()).size()

## Throws the round out of a chamber and marks it EMPTY. Uses the chamber's ejected_round_scene if it has one
## (added next to the chamber so it shares its z-order and scale); otherwise spent_round_texture
## plus an optional generic smoke puff. offset moves the start point away from the chamber
## (ejected_round_scene only).
func eject_round(chamber: ChamberZone, velocity: Vector2, smoke: bool, offset: Vector2 = Vector2.ZERO) -> void:
	var live := chamber.is_live()
	chamber.set_state(Gun.Chamber.EMPTY)
	_update_label()
	if chamber.get_eject_velocity() != Vector2.ZERO:
		velocity = chamber.get_eject_velocity()
	if chamber.ejected_round_scene:
		var ejected := chamber.ejected_round_scene.instantiate() as EjectedRound
		if ejected:
			ejected.position = chamber.position + offset
			ejected.set_live(live)
			chamber.get_parent().add_child(ejected)
			ejected.launch(velocity)
			return
		push_warning("%s: ejected_round_scene root must extend EjectedRound" % chamber.name)
	var at := chamber.global_position
	if spent_round_texture:
		var shell := EjectedRound.new()
		var sprite := Sprite2D.new()
		sprite.texture = spent_round_texture
		shell.add_child(sprite)
		shell.scale = spent_round_scale
		shell.position = at
		add_child(shell)
		shell.launch(velocity)
	if smoke:
		_spawn_smoke(at)

func _spawn_smoke(at: Vector2) -> void:
	var puff := CPUParticles2D.new()
	puff.position = at
	puff.one_shot = true
	puff.amount = 14
	puff.lifetime = 0.9
	puff.explosiveness = 0.85
	puff.direction = Vector2.UP
	puff.spread = 35.0
	puff.initial_velocity_min = 40.0
	puff.initial_velocity_max = 120.0
	puff.gravity = Vector2(0, -60)
	puff.scale_amount_min = 6.0
	puff.scale_amount_max = 14.0
	if smoke_texture:
		puff.texture = smoke_texture
		puff.scale_amount_min = 0.5
		puff.scale_amount_max = 1.0
	var fade := Gradient.new() # Only fades alpha out; color comes from the texture
	fade.set_color(0, Color(1, 1, 1, 0.8))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	puff.color_ramp = fade
	add_child(puff)
	puff.emitting = true
	puff.finished.connect(puff.queue_free)

func _update_label() -> void:
	if instruction_label:
		instruction_label.text = "Loaded %d / %d" % [filled_count(), _chambers.size()]

## One-off player per sound so overlapping sounds don't cut each other off.
func play_sound(stream: AudioStream) -> void:
	if not stream:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	add_child(player)
	player.play()
	player.finished.connect(player.queue_free)
