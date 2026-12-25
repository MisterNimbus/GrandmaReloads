@tool
class_name MuzzleloaderAmmoDisplay
extends AmmoDisplay
## The muzzleloader's charge as a cut-away of the bottom of its barrel: black powder grains pile up
## in the bore as they are poured in the reload, then the ball drops onto them. On the shot (after
## the ignition delay) the powder turns to smoke and the ball accelerates out through the top.
##
## The barrel is barrel_texture (the rounded breech at its bottom). Its straight part, the rows
## above the first one that differs from the top row, is stretched up to barrel_length. The bore is
## every pixel the colour of the middle of the top row: grains, ball and smoke are drawn only there,
## and the pile follows its shape. All sizes below are in the barrel art's own pixels (the whole
## picture is then scaled by display_scale).
##
## Open its scene to tune it: the editor draws it with the charge set under "Editor preview", redraws
## it as settings change, and its buttons play the reload and the shot.

@export var barrel_texture: Texture2D
@export var grain_texture: Texture2D
@export var ball_texture: Texture2D
@export var smoke_texture: Texture2D
## Height of the barrel picture (at least the texture's height). The straight part makes up the rest.
@export var barrel_length: int = 88
## Scale of the picture (it is drawn at its source pixel size times this).
@export var display_scale: float = 1.0
## Smooth (linear) filtering. Off = crisp pixels.
@export var smooth: bool = true

@export_group("Powder")
## Grains in a full charge (the reload's powder count is scaled to this).
@export var full_grains: int = 30
## Grain size as a multiple of its texture size.
@export var grain_scale: float = 0.5
## Random shift of each grain from its place in the pile, so it looks poured.
@export var grain_jitter: float = 1.0
## Rows of grains overlap by this fraction of a grain, so the pile looks packed.
@export_range(0.0, 0.9) var grain_overlap: float = 0.2
## Seconds a grain takes to fall onto the pile.
@export var grain_drop_time: float = 0.25

@export_group("Ball")
## Ball diameter. 0 = as wide as the bore.
@export var ball_size: float = 0.0
## How far the ball sinks into the top of the pile.
@export var ball_sink: float = 1.5
## Seconds the ball takes to drop onto the powder.
@export var ball_drop_time: float = 0.3

@export_group("Shot")
## Seconds the ball takes to leave through the top (it speeds up the whole way).
@export var shot_time: float = 0.18
## Seconds the grains take to vanish into the smoke.
@export var burn_time: float = 0.08
@export var smoke_amount: int = 24
@export var smoke_lifetime: float = 1.0
## Smoke puff size as a multiple of the smoke texture's size.
@export var smoke_scale: Vector2 = Vector2(1.0, 2.0)
@export var smoke_speed: Vector2 = Vector2(5.0, 20.0)

@export_group("Editor preview")
## Share of a full charge of powder shown in the editor.
@export_range(0.0, 1.0) var preview_powder: float = 1.0
## Show the ball in the editor.
@export var preview_ball: bool = true
## Seconds between grains poured by "Play reload".
@export var preview_pour_interval: float = 0.04
@export_tool_button("Play reload", "Play") var play_reload := _preview_reload
@export_tool_button("Play shot", "Play") var play_shot := _preview_shot

## Grains, ball and smoke go under this: it only lets them show inside the bore.
var _bore: Control
## Bore columns per row of the barrel picture: x = first, y = one past the last (both 0 if none).
var _bore_rows: Array[Vector2i] = []
## One past the lowest bore row: the bottom of the pile.
var _bore_bottom: int = 0
## Where each grain of a full charge lies, bottom row first.
var _grain_spots: Array[Vector2] = []
var _grains: Array[Sprite2D] = []
var _ball: Sprite2D
var _gun: Gun
## The trigger was pulled (chamber SPENT) but the shot hasn't gone off yet: keep showing the charge.
var _awaiting_shot: bool = false
## Last show_gun() saw the gun loaded (so a change to fired means the trigger was pulled).
var _was_loaded: bool = false
var _firing: bool = false
var _initialized: bool = false
var _art: Node2D
## Goes up on every rebuild, so animations still running for the old picture stop.
var _build_id: int = 0
## Editor only: the settings the picture was last built with (see _settings()).
var _built_settings: Array = []

func _ready() -> void:
	clip_contents = true
	_build()
	set_process(Engine.is_editor_hint())
	if Engine.is_editor_hint():
		_built_settings = _settings()
		_show_preview()

## Editor only: rebuilds the picture when a setting changed.
func _process(_delta: float) -> void:
	var settings := _settings()
	if settings != _built_settings:
		_built_settings = settings
		_build()
		_show_preview()

## Everything the picture is built from (timings are read when an animation plays).
func _settings() -> Array:
	return [barrel_texture, grain_texture, ball_texture, smoke_texture, barrel_length, full_grains,
		grain_scale, grain_jitter, grain_overlap, ball_size, ball_sink, display_scale, smooth,
		preview_powder, preview_ball]

## (Re)makes the barrel, the bore and the pile's layout, empty.
func _build() -> void:
	_build_id += 1
	_firing = false
	_grains.clear()
	_ball = null
	_bore = null
	_bore_rows.clear()
	_bore_bottom = 0
	_grain_spots.clear()
	# Drop the old picture: every child the scene file didn't make (after a script reload in the
	# editor _art is reset, but its node is still here).
	for child in get_children():
		if child.owner == null:
			remove_child(child)
			child.queue_free()
	_art = make_art_root()
	var art := _art
	if barrel_texture == null:
		push_warning("MuzzleloaderAmmoDisplay: no barrel_texture")
		return
	var image := barrel_texture.get_image()
	if image.is_compressed():
		image.decompress()
	var length := maxi(barrel_length, image.get_height())
	var straight := _straight_rows(image)
	var breech := image.get_height() - straight
	_read_bore(image, length, straight)
	custom_minimum_size = Vector2(image.get_width(), length) * display_scale
	if Engine.is_editor_hint():
		size = custom_minimum_size # Also shrink the frame when the barrel gets shorter
	art.add_child(_barrel_rect(barrel_texture, breech, length))
	_bore = _barrel_rect(ImageTexture.create_from_image(_bore_mask(image)), breech, length)
	_bore.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	art.add_child(_bore)
	_layout_pile()

func bind_gun(gun: Gun) -> void:
	_gun = gun
	gun.fired.connect(_on_fired)

#region Editor preview

func _show_preview() -> void:
	_set_charge(roundi(preview_powder * full_grains), preview_ball, false)

## Pours a full charge grain by grain, then drops the ball.
func _preview_reload() -> void:
	if _bore == null:
		return
	var id := _build_id
	_set_charge(0, false, false)
	for i in full_grains:
		await get_tree().create_timer(preview_pour_interval).timeout
		if id != _build_id:
			return
		_set_charge(i + 1, false, true)
	await get_tree().create_timer(grain_drop_time).timeout
	if id == _build_id:
		_set_charge(full_grains, true, true)

## Fires the charge shown (a full one if the barrel is empty).
func _preview_shot() -> void:
	if _bore == null or _firing:
		return
	if not _has_charge():
		_set_charge(full_grains, true, false)
	_shoot()

#endregion

func show_gun(gun: Gun) -> void:
	if _firing or _bore == null:
		return # The shot animation re-syncs when it ends
	var loaded := not gun.chambers.is_empty() and gun.chambers[0] == Gun.Chamber.LIVE
	if loaded:
		_awaiting_shot = false
		_was_loaded = true
		_set_charge(full_grains, true, _initialized)
	elif _was_loaded:
		# Loaded -> fired: the trigger was pulled. Keep the charge until the shot goes off (_on_fired).
		_was_loaded = false
		_awaiting_shot = true
	elif not _awaiting_shot:
		_set_charge(0, false, false) # e.g. a reload closed early: whatever was poured is lost
	_initialized = true

func show_reload(_gun: Gun, minigame: ReloadMinigame) -> void:
	if _firing or _bore == null:
		return
	_awaiting_shot = false
	_was_loaded = false
	var zone: MuzzleZone = minigame.get("muzzle_zone") as MuzzleZone
	if zone == null:
		return
	var fraction := float(zone.current_powder) / maxf(zone.required_powder_amount, 1)
	_set_charge(roundi(clampf(fraction, 0.0, 1.0) * full_grains), zone.has_ball, true)

#region Barrel

## A Node2D child holding the picture, scaled and filtered as set above.
func make_art_root() -> Node2D:
	var art := Node2D.new()
	art.scale = Vector2.ONE * display_scale
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if smooth else CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(art)
	return art

## Rows at the top of the image that match its top row: the straight part that may be stretched.
func _straight_rows(image: Image) -> int:
	for y in range(1, image.get_height()):
		for x in image.get_width():
			if image.get_pixel(x, y) != image.get_pixel(x, 0):
				return y
	return image.get_height()

## The picture drawn `length` tall: the straight top part stretched, the bottom `breech` rows as is.
func _barrel_rect(texture: Texture2D, breech: int, length: int) -> NinePatchRect:
	var rect := NinePatchRect.new()
	rect.texture = texture
	rect.patch_margin_bottom = breech
	rect.size = Vector2(texture.get_width(), length)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect

func _is_bore(image: Image, x: int, y: int) -> bool:
	return image.get_pixel(x, y) == image.get_pixel(image.get_width() / 2, 0)

## White where the bore is, clear elsewhere.
func _bore_mask(image: Image) -> Image:
	var mask := Image.create_empty(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8)
	for y in image.get_height():
		for x in image.get_width():
			if _is_bore(image, x, y):
				mask.set_pixel(x, y, Color.WHITE)
	return mask

## Fills _bore_rows and _bore_bottom for the picture drawn `length` tall.
func _read_bore(image: Image, length: int, straight: int) -> void:
	_bore_rows.clear()
	var shift := length - image.get_height() # How far the breech rows move down
	for y in length:
		var source := y - shift if y - shift >= straight else 0
		var first := -1
		var last := -1
		for x in image.get_width():
			if _is_bore(image, x, source):
				if first < 0:
					first = x
				last = x
		_bore_rows.append(Vector2i(first, last + 1) if first >= 0 else Vector2i.ZERO)
		if first >= 0:
			_bore_bottom = y + 1

## The bore's columns at row y (the top row's above the picture).
func _bore_span(y: float) -> Vector2i:
	if _bore_rows.is_empty():
		return Vector2i.ZERO
	return _bore_rows[clampi(floori(y), 0, _bore_rows.size() - 1)]

func _bore_center_x() -> float:
	var top := _bore_span(0)
	return (top.x + top.y) * 0.5

#endregion

#region Charge

## Places a full charge's grains: rows from the bottom of the bore up, each as many as fit across
## the bore at the row's middle (so the pile follows the rounded breech; the bore clips any overhang).
func _layout_pile() -> void:
	_grain_spots.clear()
	var size := _grain_size()
	var step := size.y * (1.0 - grain_overlap)
	var rng := RandomNumberGenerator.new()
	if Engine.is_editor_hint():
		rng.seed = 1 # The same pile every rebuild, so only the setting you change moves it
	else:
		rng.randomize()
	var center_y := _bore_bottom - size.y * 0.5
	while _grain_spots.size() < full_grains and center_y > 0.0:
		var span := _bore_span(center_y)
		var width := float(span.y - span.x)
		var count := mini(maxi(floori(width / size.x), 1), full_grains - _grain_spots.size())
		var left := span.x + (width - count * size.x) * 0.5
		for i in count:
			var jitter := Vector2(rng.randf_range(-grain_jitter, grain_jitter), rng.randf_range(-grain_jitter, grain_jitter))
			_grain_spots.append(Vector2(left + (i + 0.5) * size.x, center_y) + jitter)
		center_y -= step

## Shows `count` grains and the ball or not; new ones fall in when animate is on.
func _set_charge(count: int, ball: bool, animate: bool) -> void:
	if _bore == null:
		return
	count = clampi(count, 0, _grain_spots.size())
	while _grains.size() > count:
		_grains.pop_back().queue_free()
	while _grains.size() < count:
		var grain := Sprite2D.new()
		grain.texture = grain_texture
		grain.scale = Vector2.ONE * grain_scale
		_bore.add_child(grain)
		_drop(grain, _grain_spots[_grains.size()], grain_drop_time if animate else 0.0)
		_grains.append(grain)
	if ball and _ball == null:
		_ball = Sprite2D.new()
		_ball.texture = ball_texture
		if ball_texture:
			_ball.scale = Vector2.ONE * _ball_diameter() / maxf(ball_texture.get_width(), 1)
		_bore.add_child(_ball)
		_drop(_ball, _ball_rest(), ball_drop_time if animate else 0.0)
	elif not ball and _ball != null:
		_ball.queue_free()
		_ball = null

func _has_charge() -> bool:
	return not _grains.is_empty() or _ball != null

## Falls in from above the barrel to `rest` (straight there if time is 0).
func _drop(item: Node2D, rest: Vector2, time: float) -> void:
	if time <= 0.0:
		item.position = rest
		return
	item.position = Vector2(rest.x, -_ball_diameter())
	var tween := item.create_tween()
	tween.tween_property(item, "position", rest, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

## Top of a full pile (so the ball doesn't move while powder settles).
func _pile_top() -> float:
	if _grain_spots.is_empty():
		return float(_bore_bottom)
	return _grain_spots[-1].y - _grain_size().y * 0.5

func _ball_rest() -> Vector2:
	return Vector2(_bore_center_x(), _pile_top() - _ball_diameter() * 0.5 + ball_sink)

func _ball_diameter() -> float:
	if ball_size > 0.0:
		return ball_size
	var top := _bore_span(0)
	return float(top.y - top.x)

func _grain_size() -> Vector2:
	return (grain_texture.get_size() if grain_texture else Vector2(8, 8)) * grain_scale

#endregion

#region Shot

func _on_fired(_damage: int, _spread: float) -> void:
	_awaiting_shot = false
	if _has_charge():
		_shoot()

func _shoot() -> void:
	var id := _build_id
	_firing = true
	_spawn_smoke()
	for grain in _grains:
		var burn := grain.create_tween()
		burn.tween_property(grain, "modulate:a", 0.0, burn_time)
		burn.tween_callback(grain.queue_free)
	_grains.clear()
	var ball := _ball
	_ball = null
	if ball:
		var out := ball.create_tween()
		# Speeds up the whole way, so it bursts out through the top of the barrel.
		out.tween_property(ball, "position:y", -_ball_diameter(), shot_time) \
			.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
		out.tween_callback(ball.queue_free)
	await get_tree().create_timer(maxf(shot_time, burn_time), false).timeout
	if id != _build_id:
		return
	_firing = false
	if Engine.is_editor_hint():
		# Let the smoke clear, then show the preview charge again for the next try.
		await get_tree().create_timer(smoke_lifetime).timeout
		if id == _build_id and not _firing:
			_show_preview()
	elif is_instance_valid(_gun):
		show_gun(_gun)

## A burst of smoke from where the powder lay, drifting up the bore and fading.
func _spawn_smoke() -> void:
	var top: float = _grains[-1].position.y if not _grains.is_empty() else _pile_top()
	var bottom := float(_bore_bottom)
	var span := _bore_span(0)
	var smoke := CPUParticles2D.new()
	smoke.texture = smoke_texture
	smoke.local_coords = true # Stays in the barrel's (scaled) space
	smoke.position = Vector2(_bore_center_x(), (top + bottom) * 0.5)
	smoke.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	smoke.emission_rect_extents = Vector2((span.y - span.x) * 0.45, maxf((bottom - top) * 0.5, 1.0))
	smoke.one_shot = true
	smoke.explosiveness = 0.9
	smoke.amount = maxi(smoke_amount, 1)
	smoke.lifetime = smoke_lifetime
	smoke.direction = Vector2.UP
	smoke.spread = 25.0
	smoke.gravity = Vector2(0, -15)
	smoke.initial_velocity_min = smoke_speed.x
	smoke.initial_velocity_max = smoke_speed.y
	smoke.scale_amount_min = smoke_scale.x
	smoke.scale_amount_max = smoke_scale.y
	var fade := Gradient.new() # Only fades alpha out; color comes from the texture
	fade.set_color(0, Color(1, 1, 1, 0.9))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	smoke.color_ramp = fade
	_bore.add_child(smoke)
	smoke.emitting = true
	smoke.finished.connect(smoke.queue_free)

#endregion
