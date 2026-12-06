class_name LevelData
extends Resource
## Settings for one level. Create one .tres per level in res://levels/ and list it in GameState.LEVEL_PATHS.

@export var level_name: String = "Level"
## Seconds the player has.
@export var time_limit: float = 60.0
## Score needed for 1, 2 and 3 stars. Reaching x passes the level. Each destroyed target scores the
## firing gun's points_per_target, times its multi-kill / combo multipliers (see Gun "Scoring").
@export var hits_for_stars: Vector3i = Vector3i(5, 8, 12)

@export_group("Badges (soft criteria, shown but don't affect stars)")
## Accuracy badge: shots that hit / shots fired, 0..1.
@export_range(0.0, 1.0) var target_accuracy: float = 0.6
## Reload badge: average completed reload must take at most this many seconds.
@export var target_avg_reload_time: float = 8.0
## Tempo badge: shots fired per minute must be at least this.
@export var target_shots_per_minute: float = 10.0
## Gun.gun_id values available in this level, e.g. "muzzleloader", "shotgun", "revolver".
@export var weapon_ids: Array[String] = ["muzzleloader"]
## Shown on the intro card, e.g. "New: Shotgun". Leave empty for none.
@export var new_weapon_note: String = ""
## Which targets spawn and how often.
@export var target_spawns: Array[TargetSpawn] = []
