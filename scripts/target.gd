class_name Target
extends RigidBody2D
## Base for everything the player shoots. To add a new kind of target:
## make a scene whose root extends Target, override launch() (and _on_destroyed() if the
## default break isn't wanted), set points/health, then add a TargetSpawn for it to a level.

signal destroyed(points: int, at: Vector2)

## Score awarded when destroyed.
@export var points: int = 10
## Damage needed to destroy it. Gun damage is 10+, so 1.0 = any hit destroys it.
@export var health: float = 1.0

## A target with gravity that leaves through the top of the screen is coming back down: it gets
## this many seconds to fall back into view before it is freed. 0 = free it right away.
@export var fall_back_time: float = 4.0

## Played when destroyed by a shot (Main calls play_break_sound once the shot is scored). Use an
## AudioStreamRandomizer with random_pitch for a different pitch per target.
@export var break_sound: AudioStream
## In a combo, each hit after the first raises break_sound this many semitones (0 = no rise).
@export var combo_pitch_semitones: float = 2.0
## The combo rise stops this many semitones above normal.
@export var combo_pitch_max_semitones: float = 12.0

var broken: bool = false

func _ready() -> void:
	# Free the target once it leaves the screen (only fires after it was on screen).
	var notifier := get_node_or_null("VisibleOnScreenNotifier2D") as VisibleOnScreenNotifier2D
	if notifier:
		notifier.screen_exited.connect(_on_screen_exited.bind(notifier))

func _on_screen_exited(notifier: VisibleOnScreenNotifier2D) -> void:
	if fall_back_time > 0.0 and gravity_scale > 0.0 and global_position.y < Main.PLAYFIELD.position.y:
		# Thrown over the top: wait for it to fall back in. If it lands outside the screen
		# (e.g. it flew past a side while up there), it is freed when the time runs out.
		get_tree().create_timer(fall_back_time, false).timeout.connect(_free_if_off_screen.bind(notifier))
		return
	queue_free()

func _free_if_off_screen(notifier: VisibleOnScreenNotifier2D) -> void:
	if not is_instance_valid(notifier) or not notifier.is_on_screen():
		queue_free()

## Called by TargetManager right after the target is placed at its spawn point.
## toward_center is +1 when spawned on the left edge, -1 on the right edge.
func launch(_spawn_point: Vector2, _toward_center: float) -> void:
	pass

func hit(damage: float) -> void:
	if broken:
		return
	health -= damage
	if health > 0.0:
		return
	broken = true
	linear_velocity = Vector2.ZERO
	destroyed.emit(points, global_position)
	_on_destroyed()

## Plays break_sound, higher the longer the combo (combo = Main's count: 1 = first hit, 0 = none).
## A one-off player on the current scene (not on the target, which is about to be freed) that
## frees itself when the sound ends; several targets breaking at once each get their own.
func play_break_sound(combo: int = 0) -> void:
	if not break_sound or not is_inside_tree():
		return
	var semitones := minf(combo_pitch_semitones * maxi(combo - 1, 0), combo_pitch_max_semitones)
	var player := AudioStreamPlayer.new()
	player.stream = break_sound
	player.pitch_scale = pow(2.0, semitones / 12.0)
	player.finished.connect(player.queue_free)
	var host := get_tree().current_scene if get_tree().current_scene else get_tree().root
	host.add_child(player)
	player.play()

## Default break: hide the sprite, stop colliding, play BreakParticles, then free.
## Uses whichever of these optional children exist.
func _on_destroyed() -> void:
	var sprite := get_node_or_null("Sprite2D") as CanvasItem
	if sprite:
		sprite.hide()
	for child in get_children():
		if child is CollisionPolygon2D or child is CollisionShape2D:
			child.set_deferred("disabled", true)
	set_deferred("freeze", true)
	var particles := get_node_or_null("BreakParticles") as GPUParticles2D
	if particles:
		particles.emitting = true
		await particles.finished
	queue_free()
