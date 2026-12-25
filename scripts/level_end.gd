extends Control
## Result screen after a level. Reads GameState.last_result.

## Optional art (see docs/ASSETS_NEEDED.txt). The banners are the textures of the PassedBanner and
## FailedBanner nodes. With both star textures set here, stars show as images.
@export var star_filled: Texture2D
@export var star_empty: Texture2D
## Opacity of badges that weren't earned.
@export var unearned_alpha: float = 0.35
## Played when the screen opens (see docs/SOUNDS_NEEDED.md).
@export var pass_sound: AudioStream
@export var fail_sound: AudioStream

@onready var passed_banner: TextureRect = $Center/VBox/PassedBanner
@onready var failed_banner: TextureRect = $Center/VBox/FailedBanner
@onready var title_label: Label = $Center/VBox/Title
@onready var stars_label: Label = $Center/VBox/Stars
@onready var star_images: HBoxContainer = $Center/VBox/StarImages
@onready var targets_label: Label = $Center/VBox/Targets
@onready var badge_list: VBoxContainer = $Center/VBox/Badges
@onready var best_label: Label = $Center/VBox/Best
@onready var new_best_label: Label = $Center/VBox/NewBest
@onready var next_button: Button = $Center/VBox/Buttons/NextButton

func _ready() -> void:
	get_tree().paused = false
	Input.set_custom_mouse_cursor(null)
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)

	var r := GameState.last_result
	var level := GameState.current_level()
	var passed: bool = r.get("passed", false)
	var stars: int = r.get("stars", 0)
	var thresholds: Vector3i = r.get("hits_for_stars", Vector3i.ZERO)
	var is_last := not GameState.has_next_level()

	if passed and is_last:
		title_label.text = "All levels complete!"
	elif passed:
		title_label.text = "Level passed!"
	else:
		title_label.text = "Time's up - not enough points"

	_show_stars(stars)
	targets_label.text = "Score: %d   (1 star: %d, 2 stars: %d, 3 stars: %d)" % [
		r.get("score", 0), thresholds.x, thresholds.y, thresholds.z]

	var badges: Dictionary = r.get("badges", {})
	var avg_reload: float = r.get("avg_reload", -1.0)
	var lines := {
		"accuracy": "%s: %d%%  (goal %d%%)" % [GameState.BADGES.accuracy,
			roundi(100.0 * r.get("accuracy", 0.0)), roundi(100.0 * level.target_accuracy)],
		"reload": "%s: %s  (goal %.1f s)" % [GameState.BADGES.reload,
			("%.1f s" % avg_reload) if avg_reload >= 0.0 else "-", level.target_avg_reload_time],
		"tempo": "%s: %.1f  (goal %.1f)" % [GameState.BADGES.tempo,
			r.get("shots_per_minute", 0.0), level.target_shots_per_minute],
	}
	var labels := SceneList.rows(badge_list, GameState.BADGES.size())
	for i in labels.size():
		var key: String = GameState.BADGES.keys()[i]
		var earned: bool = badges.get(key, false)
		var label: Label = labels[i]
		label.text = ("[earned] " if earned else "[missed] ") + lines[key]
		label.modulate.a = 1.0 if earned else unearned_alpha

	best_label.text = "Best: %d / 3 stars, %d points" % [r.get("best_stars", 0), r.get("best_score", 0)]
	new_best_label.visible = r.get("new_best", false)

	passed_banner.visible = passed and passed_banner.texture != null
	failed_banner.visible = not passed and failed_banner.texture != null

	next_button.visible = passed and not is_last
	_play_result_sound(pass_sound if passed else fail_sound)
	next_button.pressed.connect(func(): GameState.start_level(GameState.current_level_index + 1))
	$Center/VBox/Buttons/RetryButton.pressed.connect(func(): GameState.start_level(GameState.current_level_index))
	$Center/VBox/Buttons/MenuButton.pressed.connect(GameState.go_to_menu)

func _play_result_sound(stream: AudioStream) -> void:
	if not stream:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	add_child(player)
	player.play()

func _show_stars(stars: int) -> void:
	stars_label.text = "%d / 3 stars" % stars
	var use_images := star_filled != null and star_empty != null
	star_images.visible = use_images
	stars_label.visible = not use_images
	if not use_images:
		return
	for i in star_images.get_child_count():
		(star_images.get_child(i) as TextureRect).texture = star_filled if i < stars else star_empty
