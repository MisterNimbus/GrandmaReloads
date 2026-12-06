class_name ChamberMinigame
extends ReloadMinigame
## Generic reload: drag rounds from an AmmoSpawner into every ChamberZone in the scene.
## Reuse it for any gun: build a scene with one ChamberZone per round (match the gun's max_ammo).

@export var insert_sound: AudioStream
@export var finish_sound: AudioStream
## Pause after the last round so the player sees it go in.
@export var finish_delay: float = 0.3

var _chambers: Array[ChamberZone] = []
var _sfx: AudioStreamPlayer
var _finishing: bool = false

func _ready() -> void:
	super._ready()
	_sfx = AudioStreamPlayer.new()
	add_child(_sfx)
	for node in _get_all_children(self):
		if node is ChamberZone:
			_chambers.append(node)
			node.chamber_filled.connect(_on_chamber_filled)
	_update_label()

func setup(current_ammo: int, max_ammo: int) -> void:
	if _chambers.size() != max_ammo:
		push_warning("%s has %d chambers but the gun holds %d rounds" % [name, _chambers.size(), max_ammo])
	for i in mini(current_ammo, _chambers.size()):
		_chambers[i].set_filled(true)
	_update_label()

func _on_chamber_filled() -> void:
	rounds_loaded += 1
	_play(insert_sound)
	_update_label()
	if _filled_count() < _chambers.size() or _finishing:
		return
	_finishing = true
	_play(finish_sound)
	# A child timer dies with the minigame if it gets closed during the delay.
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = maxf(finish_delay, 0.01)
	timer.timeout.connect(finish_minigame)
	add_child(timer)
	timer.start()

func _filled_count() -> int:
	return _chambers.filter(func(c): return c.filled).size()

func _update_label() -> void:
	if instruction_label:
		instruction_label.text = "Loaded %d / %d" % [_filled_count(), _chambers.size()]

func _play(stream: AudioStream) -> void:
	if stream:
		_sfx.stream = stream
		_sfx.play()
