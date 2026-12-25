extends CanvasLayer
class_name ReloadMinigame

signal reload_finished
signal minigame_closed

## Shows how far along the loading is ("Loaded 1 / 2").
@export var instruction_label: Label
## If true, closing early (R / Esc) keeps the rounds_loaded so far.
@export var partial_reload: bool = false

## Rounds inserted during this session; used for partial reloads.
var rounds_loaded: int = 0

## The arrows and rings that show what to do next: the scene's "ReloadHint" (scenes/ui/reload_hint.tscn).
@onready var hint: ReloadHint = get_node_or_null("ReloadHint")
## Name of the step the player is on. Tutorials look up their sentence for it (TutorialData.reload_texts).
var current_step: StringName = &""

## Called by WeaponManager right after the minigame is added. Override to show the gun's state.
func setup(_gun: Gun) -> void:
	pass

## Chamber-by-chamber result (Gun.Chamber values) applied to the gun when the minigame closes,
## finished or not. Empty = not used (finish fills the gun; early close uses rounds_loaded).
func result_chambers() -> Array[int]:
	return []

## True while the gun is broken open / swung out. Leaving the reload like that (R / Esc) makes the
## gun close in the player's hands.
func is_gun_open() -> bool:
	return false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if hint == null:
		push_warning("%s has no ReloadHint (instance scenes/ui/reload_hint.tscn as its last child)" % name)
		hint = load("res://scenes/ui/reload_hint.tscn").instantiate()
		add_child(hint)

## Starts a step: clears the last step's hint. Follow it with the hint call for this one.
func set_step(id: StringName) -> void:
	current_step = id
	hint.clear()

func _input(event: InputEvent) -> void:
	# If they press Reload again, or press Esc (assuming "ui_cancel" is mapped to Esc)
	if event.is_action_pressed("reload") or event.is_action_pressed("ui_cancel"):
		# Stop this input from triggering other things behind the screen
		get_viewport().set_input_as_handled() 
		minigame_closed.emit()

# Helper to get every nested child node
func _get_all_children(node: Node) -> Array:
	var nodes = []
	for child in node.get_children():
		nodes.append(child)
		nodes.append_array(_get_all_children(child))
	return nodes

# Call this from your specific minigame logic when the gun is fully loaded
func finish_minigame() -> void:
	reload_finished.emit()
