class_name TutorialData
extends Resource
## One weapon's tutorial. Create one .tres per gun in res://tutorials/ and list it in
## GameState.TUTORIAL_PATHS. It is playable once the weapon is unlocked.

## The Gun.gun_id it teaches.
@export var gun_id: String = ""
## Name in the menu.
@export var title: String = ""
@export var steps: Array[TutorialStep] = []
## Reload step id (ReloadMinigame.current_step) -> sentence, in the order the steps come.
@export var reload_texts: Dictionary = {}
## Shown once every step is done; the player keeps practising until they leave.
@export_multiline var done_text: String = "That's it! Keep practising, or press Esc to leave."
