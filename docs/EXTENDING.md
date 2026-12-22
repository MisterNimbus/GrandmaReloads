# Extending GrandmaReloads

## Add a target type
1. Create a scene whose root is a `RigidBody2D` with a script that `extends Target` (see `scripts/bottle.gd`, `scripts/drone.gd`).
2. Give it a `Sprite2D`, a `CollisionPolygon2D` or `CollisionShape2D`, optionally `BreakParticles` (GPUParticles2D, one_shot) and a `VisibleOnScreenNotifier2D`. The base class uses these for the break effect and off-screen cleanup.
3. Set `collision_layer` to the same as the other targets (layer 4, value 8) so it can be shot.
4. Override `launch(spawn_point, toward_center)` to start its movement. Override `_on_destroyed()` only if you want a different break effect.
5. Set `health` (damage needed; guns deal 10–50) in the Inspector. (`points` exists but currently does not affect the rating; scoring is set per gun, see below.)
6. In each level `.tres` where it should appear, add a `TargetSpawn` to `target_spawns` with the scene, its spawn `interval`, and any `property_overrides` (e.g. `{"flight_speed": 700.0}`).

Spawn points are every `Marker2D` child of `scenes/target_manager.tscn`. Add more in the editor. Each spawn is moved randomly by up to `spawn_jitter` pixels (TargetManager) from its marker.

## Add a gun
1. Create a scene from `scenes/gun_base.tscn` (or a `Node2D` with a script that `extends Gun`). Set a unique `gun_id`, `display_name`, `max_ammo`, `damage`, `fire_delay`, optional `ignition_delay` and `spread_radius` (more than 0 hits every target in that radius), `screen_shake` (0–1 random shake per shot) and/or `screen_kick` (pixels the view jolts down per shot), the art and sounds. For the in-hand art, set `view_model` to a `GunViewModel` (copy one from `assets/view_models/`): a sprite sheet with one column per frame and three rows (aiming left, centre, right), the frame durations, and the named animations; the gun script plays them with `play_view(animation, rest)` / `set_view_rest(rest)`, and `close` plays by itself when a reload is left with the gun open. Scale the `Sprite2D` and set `muzzle_distance` to match (sprite x + pixels from frame centre to muzzle x scale). Without a `view_model` the three still `view_model_*_texture`s are used. For the HUD, set `ammo_display_scene`: duplicate `scenes/ui/ammo/shotgun_ammo.tscn` (a `RoundsAmmoDisplay`: optional background, one round texture and position per chamber; fired rounds are greyed out) or write a script that extends `AmmoDisplay` and overrides `show_states()` (see `scripts/revolver_ammo_display.gd`). While the reload minigame is open the display shows it live from the minigame's `result_chambers()`; for a reload without chambers override `show_reload()` (see `scripts/muzzleloader_ammo_display.gd`). Without a display the HUD shows a text row.
2. Reload minigame:
   - **Drop rounds into chambers:** copy `scenes/revolver_reload_minigame.tscn`, keep one `ChamberZone` per round (`max_ammo`), and set each zone's `accepted_item_ids` and the `AmmoSpawner`'s `item_scene` to a round scene (copy `scenes/items/revolver_cartridge.tscn` with a new `item_id`).
   - **Gesture steps around loading** (break open, swing out, close...): extend `ChamberMinigame` like `scripts/shotgun_minigame.gd` / `scripts/revolver_minigame.gd`. Add a `SwipeZone` (Area2D + shape) over the gun and react to its `swiped(direction, speed)` signal; set `auto_finish = false` and call `close_and_finish()` on the closing gesture. Helpers: `set_prompt()`, `set_chambers_accepting()`, `set_chambers_visible()`, `eject_round()` (spent round + optional smoke).
   - **Chamber states:** every gun keeps `chambers` (one `Gun.Chamber` per round: `EMPTY`, `LIVE`, `SPENT`). Firing turns the first LIVE chamber SPENT; override `_consume_round()` to choose which one fires (see `scripts/shotgun.gd`). The HUD ammo row shows `display_chambers()` with `next_display_index()` in brackets; override both if the gun fires in another order (see `scripts/revolver.gd`). ChamberZones map to chambers in scene order, and `eject_round()` empties a chamber. Give a ChamberZone an `ejected_round_scene` (root extends `EjectedRound`) plus `eject_angle_degrees` / `eject_speed` for per-chamber eject art and direction. A child named `LiveVisual` in that scene (e.g. the bullet tip) is only shown when the ejected round was unfired.
   - **Secondary trigger:** override `try_fire_alt()` (right mouse, action `shoot_alt`): the shotgun fires its right barrel, the revolver cocks its hammer (`try_fire()` only fires when cocked).
   - **Something different:** make a `CanvasLayer` scene with a script that `extends ReloadMinigame` and call `finish_minigame()` when done. For partial reloads, set `partial_reload = true` and keep `rounds_loaded` up to date.
   - Assign the minigame scene to the gun's `reload_minigame_scene`.
3. Instance the gun under `WeaponManager` in `scenes/main.tscn` and add it to the `weapons` array.
4. Add its `gun_id` to `weapon_ids` in the levels that should have it, and to `new_weapon_note` on the level that introduces it.

## Add a level
Create `levels/level_NN.tres` (duplicate an existing one) and add its path to `LEVEL_PATHS` in `scripts/game_state.gd`.

## Tune ratings
Each level `.tres` has `hits_for_stars` (score for 1/2/3 stars, where 1 star = pass) and three badge goals: `target_accuracy` (0–1), `target_avg_reload_time` (seconds, completed reloads only) and `target_shots_per_minute`. Badges never change stars. Badge names are in `GameState.BADGES`.

Scoring is per gun (Inspector category "Scoring" or the gun's `_init`): `points_per_target` (muzzleloader 2), `multi_kill_multiplier` (shotgun 2: when one shot destroys 2+ targets each counts double), `combo_window` + `max_combo_multiplier` (revolver 1 s, up to x3: consecutive hits less than 1 s apart multiply points by the combo count; a miss or switching guns resets it). Any gun can combine these.
