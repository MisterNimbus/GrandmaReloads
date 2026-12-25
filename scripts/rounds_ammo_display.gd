class_name RoundsAmmoDisplay
extends AmmoDisplay
## One sprite per chamber, usually over a background (e.g. the shotgun's open breech).
## Loaded rounds are drawn as they are, fired ones greyed out, empty chambers not at all.
## Everything is placed in the scene: the children of Art/Rounds are the rounds, in the gun's chamber
## order. Used by the shotgun; reusable for any gun with fixed chambers.

@onready var _rounds: Array[Node] = $Art/Rounds.get_children()

func show_states(states: Array[int], _current_chamber: int) -> void:
	if _rounds.size() != states.size():
		push_warning("%s has %d rounds under Art/Rounds but the gun holds %d" % [name, _rounds.size(), states.size()])
	for i in _rounds.size():
		var state: int = states[i] if i < states.size() else Gun.Chamber.EMPTY
		var sprite: CanvasItem = _rounds[i]
		sprite.visible = state != Gun.Chamber.EMPTY
		set_spent(sprite, state == Gun.Chamber.SPENT)
