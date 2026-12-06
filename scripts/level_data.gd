class_name LevelData
extends Resource
## Settings for one level. Create one .tres per level in res://levels/ and list it in GameState.LEVEL_PATHS.

@export var level_name: String = "Level"
## Seconds the player has.
@export var time_limit: float = 60.0
## Points needed by the time the timer ends to pass.
@export var score_quota: int = 100
## Gun.gun_id values available in this level, e.g. "muzzle_loader", "shotgun", "revolver".
@export var weapon_ids: Array[String] = ["muzzle_loader"]
## Shown on the intro card, e.g. "New: Shotgun". Leave empty for none.
@export var new_weapon_note: String = ""
## Which targets spawn and how often.
@export var target_spawns: Array[TargetSpawn] = []
