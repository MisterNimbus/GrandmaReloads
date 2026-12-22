@tool # So displays that preview themselves in the editor (e.g. the muzzleloader) can use the helpers
class_name AmmoDisplay
extends Control
## Base for a gun's ammo picture in the HUD. Make a scene whose root extends this and assign it to
## the gun's ammo_display_scene. The HUD keeps one instance per gun and:
## - calls bind_gun() once,
## - calls show_gun() whenever that gun's rounds change (fired, reloaded, cylinder turned...),
## - calls show_reload() every frame while the gun's reload minigame is open, so loading shows live.
## Most displays only override show_states(); the defaults feed it the gun's chambers, or the
## minigame's chambers while reloading (ReloadMinigame.result_chambers()).
## Draw the art under a child Node2D (make_art_root()); custom_minimum_size reserves the space.

## Scale of the art (it is drawn at its source pixel size times this).
@export var display_scale: float = 1.0
## Smooth (linear) filtering. Off = crisp pixels, but turned or scaled pixel art looks jagged.
@export var smooth: bool = true
## Brightness of fired rounds once greyed out (1 = only drained of colour).
@export_range(0.0, 1.0) var spent_brightness: float = 0.6

const _GREY_SHADER_CODE := """
shader_type canvas_item;
uniform float brightness = 0.6;
void fragment() {
	float grey = dot(COLOR.rgb, vec3(0.299, 0.587, 0.114));
	COLOR.rgb = vec3(grey * brightness);
}
"""

var _spent_material: ShaderMaterial
var _last_states: Array[int] = []
var _last_current: int = -2

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## Called once, right after the HUD creates this display for `gun`.
func bind_gun(_gun: Gun) -> void:
	pass

## The gun's own rounds. The chamber in firing position comes from the gun's current_chamber()
## if it has one (Revolver: the chamber under the hammer), otherwise the first loaded chamber.
func show_gun(gun: Gun) -> void:
	var current: int = gun.call("current_chamber") if gun.has_method("current_chamber") else gun.chambers.find(Gun.Chamber.LIVE)
	_update(gun.chamber_state(), current)

## Every frame while the gun's reload minigame is open. Default: the minigame's chambers, with the
## first chamber in firing position (a revolver closes with it under the hammer).
func show_reload(_gun: Gun, minigame: ReloadMinigame) -> void:
	var states := minigame.result_chambers()
	if not states.is_empty():
		_update(states, 0)

## Draw these chamber states (Gun.Chamber values, in the gun's chamber order); current_chamber is
## the one in firing position (e.g. under the hammer), or -1.
func show_states(_states: Array[int], _current_chamber: int) -> void:
	pass

## Calls show_states() only when something changed (show_reload() runs every frame).
func _update(states: Array[int], current_chamber: int) -> void:
	if states == _last_states and current_chamber == _last_current:
		return
	_last_states = states.duplicate()
	_last_current = current_chamber
	show_states(states, current_chamber)

## Greys out a fired round's sprite, or restores it.
func set_spent(item: CanvasItem, spent: bool) -> void:
	if spent and _spent_material == null:
		var shader := Shader.new()
		shader.code = _GREY_SHADER_CODE
		_spent_material = ShaderMaterial.new()
		_spent_material.shader = shader
		_spent_material.set_shader_parameter("brightness", spent_brightness)
	item.material = _spent_material if spent else null

## A Node2D child holding the art, scaled and filtered as set above.
func make_art_root() -> Node2D:
	var art := Node2D.new()
	art.scale = Vector2.ONE * display_scale
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if smooth else CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(art)
	return art
