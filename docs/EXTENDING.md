# Extending GrandmaReloads

## Edit the look by hand
Everything drawn is a node in a scene: open the scene, drag it, run the game. Scripts start from where a node was placed.
- Guns in hand: `scenes/revolver.tscn`, `shotgun.tscn`, `muzzle_loader.tscn`. `Muzzle` marks where tracers start.
- `scenes/shotgun_reload_minigame.tscn`: `Gun/Stages` has one child per frame of the opening; the game shows one at a time.
- `scenes/revolver_reload_minigame.tscn`: `Rig` holds every layer and round, placed as the level gun with the cylinder swung out. Scrub the `tip` animation of `Rig/Poses` to see the tipped poses. `ClosedSpot`, `CraneHinge` and `Hand` set the motion. The full rules are at the top of `scripts/revolver_rig.gd`.
- HUD: `scenes/ui/hud.tscn`, with the ammo pictures in `scenes/ui/ammo/`.
- Things that share a place (guns in `player_weapons.tscn`, menu panels, HUD intro card, pause menu, ammo pictures, shotgun stages) are hidden except one: use the eye icons. The game sets their visibility itself.
- Texts and rounds in the scenes are samples; the game fills in the real ones. If there are more levels, tutorials or guns than rows placed in a list, it copies the first row; spare rows are hidden (`scripts/scene_list.gd`).

## Add a target type
1. Create a scene whose root is a `RigidBody2D` with a script that `extends Target` (see `scripts/bottle.gd`, `scripts/drone.gd`).
2. Give it a `Sprite2D`, a `CollisionPolygon2D` or `CollisionShape2D`, optionally `BreakParticles` (GPUParticles2D, one_shot) and a `VisibleOnScreenNotifier2D`. The base class uses these for the break effect and off-screen cleanup.
3. Set `collision_layer` to the same as the other targets (layer 4, value 8) so it can be shot.
4. Override `launch(spawn_point, toward_center)` to start its movement. Override `_on_destroyed()` only if you want a different break effect.
5. Set `health` (damage needed; guns deal 10–50) in the Inspector. (`points` exists but currently does not affect the rating; scoring is set per gun, see below.)
6. In each level `.tres` where it should appear, add a `TargetSpawn` to `target_spawns` with the scene, its spawn `interval`, and any `property_overrides` (e.g. `{"flight_speed": 700.0}`). For several, set its `group_size` (min, max). They come at once, flying side by side `group_spacing` pixels apart (level 1), or, with a `group_delay`, one after another from the same spot, that many seconds apart (level 2; `interval` is then the pause after the last one). `alternate_sides` makes spawns come from the left and the right in turn. The same target can be in the list twice, e.g. single bottles often and a group now and then. A target whose `launch()` does more than set `linear_velocity` also needs `follow(leader)` to fly side by side.

Spawn points are every `Marker2D` child of `scenes/target_manager.tscn`. Add more in the editor. Each spawn is moved randomly by up to `spawn_jitter` pixels (TargetManager) from its marker.

## Add a gun
1. Create a scene from `scenes/gun_base.tscn` (or a `Node2D` with a script that `extends Gun`). Set a unique `gun_id`, `display_name`, `max_ammo`, `damage`, `fire_delay`, optional `ignition_delay` and `spread_radius` (more than 0 hits every target in that radius), `screen_shake` (0–1 random shake per shot) and/or `screen_kick` (pixels the view jolts down per shot), the art and sounds. For the in-hand art, set `view_model` to a `GunViewModel` (copy one from `assets/view_models/`): a sprite sheet with one column per frame and three rows (aiming left, centre, right), the frame durations, and the named animations; the gun script plays them with `play_view(animation, rest)` / `set_view_rest(rest)`, and `close` plays by itself when a reload is left with the gun open. Give the `Sprite2D` the same sheet with its `hframes` / `vframes` (3) so it shows in the editor, scale it, and drag the `Muzzle` marker onto the end of the barrel. Without a `view_model` the three still `view_model_*_texture`s are used. For the HUD, set `hud_icon` (a white 96x48 side silhouette; `scenes/ui/weapon_row.tscn` tints it and adds the number key; without one the list shows `display_name`) and `ammo_display_scene`: duplicate `scenes/ui/ammo/shotgun_ammo.tscn` (a `RoundsAmmoDisplay`: one sprite per chamber under `Art/Rounds`, in chamber order, over an optional background; fired rounds are greyed out; set the root's `custom_minimum_size` to the art's size; all ammo pictures are 176 px high) or write a script that extends `AmmoDisplay` and overrides `show_states()` (see `scripts/revolver_ammo_display.gd`). While the reload minigame is open the display shows it live from the minigame's `result_chambers()`; for a reload without chambers override `show_reload()` (see `scripts/muzzleloader_ammo_display.gd`). To see the display in the HUD while editing, also instance it in `AmmoArea` of `scenes/ui/hud.tscn`, hidden; otherwise the HUD adds it by itself. Without a display the HUD shows a text row.
2. Reload minigame:
   - **Drop rounds into chambers:** copy `scenes/revolver_reload_minigame.tscn`, keep one `ChamberZone` per round (`max_ammo`), and set each zone's `accepted_item_ids` and the `AmmoSpawner`'s `item_scene` to a round scene (copy `scenes/items/revolver_cartridge.tscn` with a new `item_id`). The spawner is an `AmmoBox`: give it a `sheet` with one cell per layer (box back, each round, box front) and set the layer counts; rounds disappear from it as they are taken. For a plain box without that, use `scripts/ammo_spawner.gd` with a `Sprite2D`.
   - **Gesture steps around loading** (break open, swing out, close...): extend `ChamberMinigame` like `scripts/shotgun_minigame.gd` / `scripts/revolver_minigame.gd`. Add a `SwipeZone` (Area2D + shape) over the gun and react to its `swiped(direction, speed)` signal; set `auto_finish = false` and call `close_and_finish()` on the closing gesture. Helpers: `set_step()` + `hint` (see "Reload hints"), `show_load_step()`, `set_chambers_accepting()`, `set_chambers_visible()`, `eject_round()` (spent round + optional smoke).
   - **Chamber states:** every gun keeps `chambers` (one `Gun.Chamber` per round: `EMPTY`, `LIVE`, `SPENT`). Firing turns the first LIVE chamber SPENT; override `_consume_round()` to choose which one fires (see `scripts/shotgun.gd`). The HUD ammo row shows `display_chambers()` with `next_display_index()` in brackets; override both if the gun fires in another order (see `scripts/revolver.gd`). ChamberZones map to chambers in scene order, and `eject_round()` empties a chamber. Give a ChamberZone an `ejected_round_scene` (root extends `EjectedRound`) plus `eject_angle_degrees` / `eject_speed` for per-chamber eject art and direction. A child named `LiveVisual` in that scene (e.g. the bullet tip) is only shown when the ejected round was unfired.
   - **Secondary trigger:** override `try_fire_alt()` (right mouse, action `shoot_alt`): the shotgun fires its right barrel, the revolver cocks its hammer (`try_fire()` only fires when cocked).
   - **Something different:** make a `CanvasLayer` scene with a script that `extends ReloadMinigame` and call `finish_minigame()` when done. For partial reloads, set `partial_reload = true` and keep `rounds_loaded` up to date.
   - Assign the minigame scene to the gun's `reload_minigame_scene`.
   - **Reload hints:** instance `scenes/ui/reload_hint.tscn` as the last child of the minigame, named `ReloadHint` (shared by all guns; its look is set there once, with a sample drawn in the editor). The script reaches it as `hint`. At the start of each step call `set_step(&"step_id")`, then `hint.show_swipe(at, direction)` or `hint.show_drag(item, item_radius, targets, target_radius)`, plus `hint.show_cue("Faster!")` if a picture isn't enough. Call `hint.clear()` while the gun animates. A `ChamberMinigame` without gestures shows its drag hints by itself; ring sizes are in its "Hints" category.
3. Instance the gun in `scenes/player_weapons.tscn` (used by the levels and the tutorials) and add it to the `weapons` array. Its place there is its place in the HUD list and its number key; the first gun a level allows is the one in hand at the start. Keep `weapon_ids` in the levels in the same order.
4. Add its `gun_id` to `weapon_ids` in the levels that should have it, and to `new_weapon_note` on the level that introduces it.

## Add a weapon tutorial
Duplicate a file in `tutorials/`, add its path to `TUTORIAL_PATHS` in `scripts/game_state.gd`, and set:
- `gun_id` and `title`. The menu unlocks it as soon as an unlocked level lists the gun in `weapon_ids`.
- `steps`: what to do outside the reload screen. Each has a `text`, what completes it (`SHOT`, `RELOAD` = a reload closed with the gun full, `HIT` = a shot hit a target) and how many times.
- `reload_texts`: one sentence per reload step id (the ids the gun's minigame passes to `set_step()`), in order.

The targets are the instances under `Targets` in `scenes/tutorial.tscn`; move them or add any target scene there. Each one comes back where it was placed.

## Add a volume slider
Every sound plays on the `Effects` audio bus unless its player is given another one (`GameState._on_node_added`); the ambience has its own. For a new group, such as music: add a bus in the editor's Audio panel (`default_bus_layout.tres`), set it as the `bus` of its players, and add a `scenes/ui/volume_row.tscn` with that `bus` under `Volumes` in `scenes/ui/settings_panel.tscn`. Its volume is saved by itself. Other settings live in `scripts/game_settings.gd`.

## Add a level
Create `levels/level_NN.tres` (duplicate an existing one) and add its path to `LEVEL_PATHS` in `scripts/game_state.gd`.

## Tune ratings
Each level `.tres` has `hits_for_stars` (score for 1/2/3 stars, where 1 star = pass) and three badge goals: `target_accuracy` (0–1), `target_avg_reload_time` (seconds, completed reloads only) and `target_shots_per_minute`. Badges never change stars. Badge names are in `GameState.BADGES`.

Scoring is per gun (Inspector category "Scoring" or the gun's `_init`): `points_per_target` (muzzleloader 4, revolver 2), `multi_kill_multiplier` (shotgun 2: when one shot destroys 2+ targets each counts double), `combo_window` + `max_combo_multiplier` (revolver 1 s, up to x3: consecutive hits less than 1 s apart multiply points by the combo count; a miss or switching guns resets it). Any gun can combine these.
