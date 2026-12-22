class_name TutorialStep
extends Resource
## One thing the player is asked to do outside the reload screen.

## SHOT = the gun fired, RELOAD = a reload was closed with the gun full, HIT = a shot hit a target.
enum Event { SHOT, RELOAD, HIT }

@export_multiline var text: String = ""
@export var done_on: Event = Event.SHOT
## How many times it must happen.
@export var count: int = 1
