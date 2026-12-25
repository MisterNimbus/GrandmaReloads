class_name TargetSpawn
extends Resource
## One kind of target that spawns during a level. Add one per target type to LevelData.target_spawns.

## Any scene whose root script extends Target.
@export var scene: PackedScene
## Seconds between spawns: x = min, y = max.
@export var interval: Vector2 = Vector2(1.0, 3.0)
## Seconds before the first spawn. 0 = a random interval.
@export var first_delay: float = 0.0
## Each spawn (a whole group or series) comes from the other side of the screen than the one before.
## Off = any spawn point.
@export var alternate_sides: bool = false
## Properties set on each spawned target before launch, e.g. {"flight_speed": 250.0}.
@export var property_overrides: Dictionary = {}

@export_group("Group")
## How many come in one spawn: x = min, y = max.
@export var group_size: Vector2i = Vector2i(1, 1)
## 0 = all at once, flying side by side (Target.follow). More = a series: one after another from the
## same spot, this many seconds apart, each on its own path. interval then counts from the last one,
## so series never overlap.
@export var group_delay: float = 0.0
## Pixels between neighbours that come at once (not for a series). For one shotgun blast to catch
## them all, stay below its spread_radius.
@export var group_spacing: float = 70.0
