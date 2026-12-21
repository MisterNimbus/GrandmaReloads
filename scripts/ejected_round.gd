class_name EjectedRound
extends Node2D
## A spent shell/casing flying out of a reload minigame. Pure visual: no collisions, frees itself.
## Use it as the root of a scene (child sprites with their own z_index, plus an optional
## "Smoke" CPUParticles2D that starts on launch, fired rounds only, and an optional "LiveVisual",
## e.g. the bullet, that is only shown for unfired rounds), or let ChamberMinigame build one from a texture.

@export var gravity: float = 1800.0
@export var lifetime: float = 2.0
## Scale gained per second; a shell flying toward the camera grows.
@export var grow_per_second: float = 0.0
## Random spin (radians/s) in the range -spin_range..spin_range.
@export var spin_range: float = 12.0

var velocity: Vector2
var _live: bool = false
var spin: float = 0.0

## Unfired round: shows the optional LiveVisual child and doesn't smoke.
func set_live(live: bool) -> void:
	_live = live
	var visual := get_node_or_null("LiveVisual") as CanvasItem
	if visual:
		visual.visible = live

func launch(start_velocity: Vector2) -> void:
	velocity = start_velocity
	spin = randf_range(-spin_range, spin_range)
	var smoke := get_node_or_null("Smoke") as CPUParticles2D
	if smoke and not _live:
		smoke.emitting = true

func _process(delta: float) -> void:
	velocity.y += gravity * delta
	position += velocity * delta
	rotation += spin * delta
	scale += Vector2.ONE * grow_per_second * delta
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()
