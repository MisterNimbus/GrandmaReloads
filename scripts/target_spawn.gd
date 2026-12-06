class_name TargetSpawn
extends Resource
## One kind of target that spawns during a level. Add one per target type to LevelData.target_spawns.

## Any scene whose root script extends Target.
@export var scene: PackedScene
## Seconds between spawns: x = min, y = max.
@export var interval: Vector2 = Vector2(1.0, 3.0)
## Seconds before the first spawn. 0 = a random interval.
@export var first_delay: float = 0.0
## Properties set on each spawned target before launch, e.g. {"flight_speed": 250.0}.
@export var property_overrides: Dictionary = {}
