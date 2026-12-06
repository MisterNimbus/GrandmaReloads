class_name EjectedRound
extends Sprite2D
## A spent shell/casing flying out of a reload minigame. Pure visual: no collisions, frees itself.

var velocity: Vector2
var spin: float = 0.0
var gravity: float = 1800.0
var lifetime: float = 2.0

func _process(delta: float) -> void:
	velocity.y += gravity * delta
	position += velocity * delta
	rotation += spin * delta
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()
