# GrandmaReloads Testable Build Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn the endless shooting sandbox into a playable game: start menu, 5 levels with a time limit and points quota, scoring, HUD, reload minigames for every gun, pause, and an end screen.

**Architecture:** A `GameState` autoload holds the level list (`LevelData` `.tres` resources), progress and best scores (`user://save.cfg`). `main.tscn` stays the single gameplay scene. `main.gd` becomes the level controller: it reads `GameState.current_level()`, configures `TargetManager`/`WeaponManager`, drives the HUD, and hands the result to `GameState`. Menus, end screen and pause are small separate UI scenes. The revolver and shotgun share one generic "chamber" minigame script.

**Tech Stack:** Godot 4.7, GDScript, GL Compatibility, 1920×1080.

**Spec:** `docs/superpowers/specs/2026-12-06-testable-build-roadmap-design.md` (asset list: `docs/ASSETS_NEEDED.txt`)

## Global Constraints

- **No automated tests and no TDD** (user decision). Every task ends with a manual check in the Godot editor (F5 / F6 on the scene) and a commit. The Godot CLI isn't on PATH.
- **Art direction belongs to the user.** Use only the default Godot theme, plain `Label`/`Button`/`ColorRect` controls and existing placeholder PNGs. Set no colors, fonts or styleboxes. Expose every new texture/sound slot as `@export` so art can be dropped in without code changes.
- UI styling goes through a single empty theme, `assets/ui/ui_theme.tres`, set project-wide (`gui/theme/custom`). This is my call: one project setting instead of assigning the theme on every UI root, same effect.
- Placeholder numbers (points, quotas, times) live in data (`.tres` / `@export`), never as magic numbers in code.
- When a task adds a new art/audio slot, also add a line for it to `docs/ASSETS_NEEDED.txt` if one isn't there.
- Commit message format matches the repo: `[feature]: …` / `[fix]: …`, ending with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. **Time-up while a reload minigame is open or an item is being dragged.** Expected: the overlay closes, the cursor resets, no orphaned items, and the end screen appears. Checked in Task 7.
2. **Esc/R with the minigame open vs. Esc during play.** Expected: Esc closes the minigame and does not also open pause. Pause can't open while a minigame is open, and pausing freezes targets and the timer. Checked in Task 9.
3. **Closing a revolver/shotgun minigame early.** Expected: the gun keeps exactly the rounds inserted, never more than `max_ammo`, and reopening shows already-loaded chambers as filled. Checked in Task 8.
4. **Shotgun spread hitting several targets.** Expected: each target scores once. A target already breaking (`broken`) doesn't score again, and one shot counts as one shot for accuracy. Checked in Task 3.
5. **Scene changes leave global state dirty.** Expected: `get_tree().paused` is false and the crosshair cursor is reset to the default arrow in menus/end screen. Checked in Tasks 6 and 9.

---

## File Map

| File | Responsibility |
|---|---|
| `scripts/level_data.gd`, `scripts/target_spawn.gd` (new) | `LevelData` and `TargetSpawn` resource definitions |
| `levels/level_01.tres` … `level_05.tres` (new) | Per-level tuning |
| `scripts/game_state.gd` (new, autoload `GameState`) | Level list, current level, last result, unlocks, best scores, save/load, scene switching |
| `scripts/target.gd`, `bottle.gd`, `drone.gd` | Points/health, `destroyed` signal, break visuals |
| `scripts/targetManager.gd` | Level-driven spawning, start/stop, area hit query |
| `scripts/gun.gd`, `shotgun.gd`, `weaponManager.gd` | Ammo signal, shared spread, weapon filtering, input gating, partial reload |
| `scripts/hud.gd` + `scenes/ui/hud.tscn` (new) | All in-level UI: timer, score, ammo, weapon list, reload prompt, popups, intro card, center text |
| `scripts/main_menu.gd` + `scenes/ui/main_menu.tscn` (new) | Start menu, level select, controls |
| `scripts/level_end.gd` + `scenes/ui/level_end.tscn` (new) | Result screen |
| `scripts/main.gd` | Level controller state machine (intro → countdown → playing → ended), pause, debug keys |
| `scripts/pause_menu.gd` + `scenes/ui/pause_menu.tscn` (new) | Pause overlay |
| `scripts/chamber_zone.gd`, `scripts/ammo_spawner.gd`, `scripts/chamber_minigame.gd` (new) | Generic "drop rounds into chambers" minigame pieces |
| `scenes/items/shotgun_shell.tscn`, `scenes/items/revolver_cartridge.tscn` (new) | Draggable rounds |
| `scenes/shotgun_reload_minigame.tscn`, `scenes/revolver_reload_minigame.tscn` (new) | Two layouts using `ChamberMinigame` |
| `scripts/reload_overlay.gd` | Base minigame: `setup()`, `rounds_loaded`, `partial_reload` |

---

### Task 1: Cleanup

**Files:**
- Modify: `scripts/main.gd`, `scripts/muzzleloader.gd`
- Delete: `scenes/*.tmp`, `assets/sprites/Muzzleloader/*.tmp`

**Interfaces:** Produces `Main._on_item_hovered(hover_name: String) -> void`.

- [ ] **Step 1:** Delete the stray `.tmp` files (`git rm` if tracked, otherwise delete).
- [ ] **Step 2:** In `main.gd`, remove the `drop_zones` loop (it connects the nonexistent `zone_hovered`) and `_on_zone_hovered`. Change `_on_item_hovered` to take `hover_name: String` and assign it to `tooltip_label.text`.
- [ ] **Step 3:** Remove the two `print(...)` lines in `muzzleloader.gd`.
- [ ] **Step 4: Verify.** F5: no errors in the Debugger panel, the game plays as before, and the muzzleloader reload still works.
- [ ] **Step 5: Commit** `[fix]: remove stale signal hookup, debug prints and tmp files`.

---

### Task 2: LevelData, GameState autoload, level files, UI theme

**Files:**
- Create: `scripts/level_data.gd`, `scripts/game_state.gd`, `levels/level_01.tres` … `levels/level_05.tres`, `assets/ui/ui_theme.tres` (empty `Theme`)
- Modify: `project.godot` (`[autoload] GameState="*res://scripts/game_state.gd"`, `[gui] theme/custom="res://assets/ui/ui_theme.tres"`)

**Interfaces — Produces:**
```gdscript
class_name LevelData extends Resource
@export var level_name: String
@export var time_limit: float          # seconds
@export var score_quota: int
@export var weapon_ids: Array[String]  # matches Gun.gun_id: "muzzle_loader", "shotgun", "revolver"
@export var new_weapon_note: String    # "" = no note on the intro card
@export var target_spawns: Array[TargetSpawn]   # one entry per target kind active in this level
```
```gdscript
class_name TargetSpawn extends Resource      # scripts/target_spawn.gd
@export var scene: PackedScene               # any scene whose root extends Target
@export var interval: Vector2 = Vector2(1, 3) # x = min, y = max seconds between spawns
@export var first_delay: float = 0.0
@export var property_overrides: Dictionary = {}  # applied with target.set(key, value) before launch, e.g. {"flight_speed": 250.0}
```
**Extensibility rule:** adding a target kind = new scene + script extending `Target` that overrides `launch()`, then add a `TargetSpawn` to levels. TargetManager must contain no per-type code.
```gdscript
# autoload GameState
const MAIN_SCENE := "res://scenes/main.tscn"
const MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const END_SCENE  := "res://scenes/ui/level_end.tscn"
var levels: Array[LevelData]           # preload of level_01..05 in order
var current_level_index: int
var unlocked_level_count: int          # >= 1
var last_result: Dictionary            # keys: level_index, score, quota, passed, shots, hits, best, new_best
func current_level() -> LevelData
func start_level(index: int) -> void   # sets index, unpauses tree, change_scene_to_file(MAIN_SCENE)
func finish_level(score: int, shots: int, hits: int) -> void  # fills last_result, updates best + unlock, saves, goes to END_SCENE
func has_next_level() -> bool
func get_best_score(index: int) -> int
func go_to_menu() -> void              # unpauses tree, change_scene_to_file(MENU_SCENE)
```
Save file: `user://save.cfg`, section `progress`, keys `unlocked_level_count` and `best_<index>`. Load it in `_ready`. A passed level unlocks `index + 1`, clamped to `levels.size()`.

- [ ] **Step 1:** Write `level_data.gd` and `game_state.gd` as above.
- [ ] **Step 2:** Create the 5 level files in the Inspector (all placeholder values):

| file | name | time | quota | weapons | note | bottle interval | drone interval (flight_speed) |
|---|---|---|---|---|---|---|---|
| 01 | Level 1 | 60 | 100 | muzzle_loader | "" | (1.5, 3.0) | none |
| 02 | Level 2 | 75 | 200 | + shotgun | "New: Shotgun" | (1.2, 2.5) | (8, 12) (200) |
| 03 | Level 3 | 90 | 300 | + revolver | "New: Revolver" | (1.0, 2.2) | (6, 10) (220) |
| 04 | Level 4 | 90 | 400 | all | "" | (0.8, 1.8) | (5, 8) (250) |
| 05 | Level 5 | 90 | 500 | all | "" | (0.6, 1.5) | (4, 7) (280) |

- [ ] **Step 3:** Create the empty theme and register the autoload and theme in Project Settings.
- [ ] **Step 4: Verify.** F5: the game still runs unchanged, and the Remote scene tree shows the `GameState` autoload with 5 levels.
- [ ] **Step 5: Commit** `[feature]: level data resources and GameState autoload`.

---

### Task 3: Target points/health and area hit detection

**Files:**
- Modify: `scripts/target.gd`, `scripts/bottle.gd`, `scripts/drone.gd`, `scripts/targetManager.gd`, `scripts/gun.gd`, `scripts/shotgun.gd`; `scenes/bottle.tscn` (points 10), `scenes/drone.tscn` (points 25)

**Interfaces — Produces:**
```gdscript
# Target
signal destroyed(points: int, at: Vector2)
@export var points: int = 10
@export var health: float = 1.0
var broken: bool = false           # moved up from bottle/drone
func hit(damage: float) -> void     # ignore if broken; health -= damage; if health <= 0: broken = true, emit destroyed, call _on_destroyed()
func _on_destroyed() -> void        # virtual; bottle/drone move their existing break code here (hide sprite, disable collision, freeze, particles, queue_free)
func launch(spawn_point: Vector2, toward_center: float) -> void  # virtual; toward_center = +1 from left edge, -1 from right. Bottle: throw_bottle; Drone: builds its own route (move generate_drone_route into drone.gd)
# Gun
@export var spread_radius: float = 0.0   # fired.emit(damage, spread_radius) in base _fire
# TargetManager
signal target_destroyed(points: int, at: Vector2)   # relayed from each spawned Target.destroyed
signal shot_resolved(hit_count: int)                # once per gun_fired
const POINT_HIT_RADIUS := 4.0
```

- [ ] **Step 1:** Update `target.gd` as above. In `bottle.gd`/`drone.gd`, delete the `hit()` overrides and the duplicate `broken` var, and put their break code in `_on_destroyed()`. Set `points` in the two scenes.
- [ ] **Step 2:** In `gun.gd`, add `spread_radius` and emit it from `_fire()`. Delete `Shotgun._fire()` (it skipped trigger, sound and recoil) and set `spread_radius = 75.0` in `Shotgun._init()`.
- [ ] **Step 3:** In `targetManager.gd`, replace the point query with `PhysicsShapeQueryParameters2D`: a `CircleShape2D` with radius `max(spread_radius, POINT_HIT_RADIUS)`, transform at the mouse position, `collide_with_bodies = true`. Call `hit(damage)` on every result where `collider is Target and not collider.broken`, with no `break`. If `spread_radius == 0`, hit only the first target. Emit `shot_resolved(count)`. In `spawn_target`, connect `target.destroyed` to re-emit `target_destroyed`.
- [ ] **Step 4: Verify.** F5: bottles/drones still break. With the shotgun, aiming between two close bottles breaks both. Temporarily connect `target_destroyed` to a `print` to see points (remove afterwards).
- [ ] **Step 5: Commit** `[feature]: target points and area hit detection with shotgun spread`.

---

### Task 4: Level-driven TargetManager and WeaponManager

**Files:**
- Modify: `scripts/targetManager.gd`, `scripts/drone.gd`, `scripts/gun.gd`, `scripts/weaponManager.gd`, `scripts/reload_overlay.gd`

**Interfaces — Produces:**
```gdscript
# TargetManager
func configure(level: LevelData) -> void   # creates one one-shot Timer child per TargetSpawn (remove Bottle_Timer/Drone_Timer and bottle_scene/drone_scene from the scene)
func start() -> void                       # starts every timer with first_delay (or a random interval if 0)
func stop() -> void                        # stops all timers; existing targets stay
func spawn(entry: TargetSpawn) -> void     # instance, apply property_overrides, add_child, set position at random marker, connect destroyed, call launch()
# Gun
signal ammo_changed(current: int, max_ammo: int)  # emitted on equip(), after ammo decrement in _fire(), and in complete_reload()
func complete_reload(amount: int = -1) -> void    # -1 = fill to max_ammo; else current = min(current + amount, max_ammo)
# WeaponManager
signal weapon_changed(gun: Gun)
signal ammo_changed(current: int, max_ammo: int)  # forwarded from the active gun only
signal out_of_ammo                                # emitted from the existing _on_out_of_ammo stub
var input_enabled: bool = false
func set_allowed_weapons(ids: Array[String]) -> void  # unequips and drops guns not in ids (keeps array order), equips index 0
func is_minigame_open() -> bool
func force_close_minigame() -> void               # applies partial reload rules, then closes; also resets cursor shape to arrow
# ReloadMinigame (base)
@export var partial_reload: bool = false
var rounds_loaded: int = 0
func setup(current_ammo: int, max_ammo: int) -> void   # virtual no-op in base
```
Partial-reload rule (in WeaponManager): when a minigame closes **without** `reload_finished` and `partial_reload and rounds_loaded > 0`, call `current_gun.complete_reload(rounds_loaded)`. On `reload_finished`, call `complete_reload()` (full). Call `setup(current_gun.current_ammo, current_gun.max_ammo)` right after instancing the minigame. `_input` returns early when `not input_enabled`.

- [ ] **Step 1:** Rewrite `targetManager.gd` spawning as above (generic, no `TargetType` enum branches; delete the enum from `target.gd`). Spawn markers: keep the existing six, but collect them as all `Marker2D` children so more can be added in the editor.
- [ ] **Step 2:** Make the `gun.gd` changes above.
- [ ] **Step 3:** Make the `weaponManager.gd` and `reload_overlay.gd` changes above.
- [ ] **Step 4:** Add temporary wiring in `main.gd._ready`: `configure(GameState.current_level())`, `set_allowed_weapons(...)`, `input_enabled = true`, `start()`. Task 7 replaces this.
- [ ] **Step 5: Verify.** F5 (level 1): only the muzzleloader is available (Q/E do nothing) and no drones appear (no drone TargetSpawn in level 1). Set `current_level_index = 2` in the Remote inspector or temporarily in code: all 3 guns, with drones.
- [ ] **Step 6: Commit** `[feature]: level-configured spawning and weapon availability`.

---

### Task 5: HUD scene

**Files:**
- Create: `scenes/ui/hud.tscn`, `scripts/hud.gd`
- Modify: `scenes/main.tscn` (instance the HUD), `scripts/gun.gd` (`@export var display_name: String`, set to "Muzzleloader"/"Shotgun"/"Revolver" in each gun's `_init`)

**Interfaces — Produces:**
```gdscript
class_name Hud extends CanvasLayer
signal intro_confirmed
func set_time(seconds_left: float) -> void        # "M:SS"
func set_score(score: int, quota: int) -> void    # "score / quota"
func set_weapons(guns: Array[Gun], active: Gun) -> void   # list of display_name, active one marked with "> " prefix (text only, no color)
func set_ammo(current: int, max_ammo: int) -> void        # "current / max"; also hides reload prompt when current > 0
func show_reload_prompt() -> void                 # "Press R to reload"
func show_points(points: int, at: Vector2) -> void        # Label "+N" at `at`, tween up ~60 px over 0.8 s, then queue_free
func show_intro(level: LevelData) -> void         # panel: name, "Score X in Y seconds", new_weapon_note, "Click to start"; a click emits intro_confirmed
func show_center_text(text: String) -> void
func hide_center_text() -> void
```
Layout (positions only, no styling): timer top-center, score top-left, weapon list + ammo bottom-right, reload prompt center-bottom, center text middle, intro panel centered. `process_mode = PROCESS_MODE_ALWAYS` isn't needed. Mouse filter `ignore` on everything except the intro panel.

- [ ] **Step 1:** Build the scene and script.
- [ ] **Step 2:** Add temporary wiring in `main.gd`: connect `weapon_changed`/`ammo_changed`/`out_of_ammo` (forwarded) and `target_destroyed` to the HUD, and keep a running score.
- [ ] **Step 3: Verify.** F5: ammo updates on fire/reload, "+10" pops on a bottle hit, and "Press R" appears on an empty click.
- [ ] **Step 4: Commit** `[feature]: in-level HUD`.

---

### Task 6: Main menu and level end screen

**Files:**
- Create: `scenes/ui/main_menu.tscn`, `scripts/main_menu.gd`, `scenes/ui/level_end.tscn`, `scripts/level_end.gd`
- Modify: `project.godot` (`run/main_scene="res://scenes/ui/main_menu.tscn"`)

**Interfaces — Consumes:** `GameState` (Task 2).

- **Main menu:** title Label "Grandma Reloads" (text placeholder for the logo) and an optional `@export var background: Texture2D` on a TextureRect.
  - **Play** → `GameState.start_level(GameState.unlocked_level_count - 1)`.
  - **Level Select** panel: one Button per level, "Level N — Best: X", disabled if `index >= unlocked_level_count`, and pressing it calls `start_level(index)`.
  - **Controls** panel with this text: `Left click: shoot / drag items while reloading` · `R: reload (R or Esc closes the reload)` · `Q / E: switch weapon` · `Esc: pause` · `Up / Down: tilt the powder horn`.
  - **Quit** → `get_tree().quit()`.
  - In `_ready`: `Input.set_custom_mouse_cursor(null)`, `get_tree().paused = false`.
- **Level end:** reads `GameState.last_result`. Shows "Level passed!" / "Time's up — quota missed", `Score: X / quota`, `Accuracy: N%` (`hits / shots`, 0 if no shots), `Best: X`, and a "New best!" line when `new_best`.
  - **Next Level**: visible only if passed and `has_next_level()`.
  - **Retry**, **Main Menu**.
  - If passed and it's the last level, the title reads "All levels complete!".
  - Same cursor/pause reset in `_ready`.
- Optional `@export` banner textures `passed_banner`/`failed_banner` (shown when set).

- [ ] **Step 1:** Build both scenes and scripts.
- [ ] **Step 2: Verify.** F5 opens the menu, and Play loads level 1. Run `level_end.tscn` alone (F6) after setting a fake `last_result` in `GameState._ready` temporarily: all labels and buttons behave. Remove the fake afterwards.
- [ ] **Step 3: Commit** `[feature]: main menu and level end screen`.

---

### Task 7: Level controller (intro → countdown → play → time up)

**Files:**
- Modify: `scripts/main.gd`, `scenes/main.tscn` (add a `LevelTimer` Timer, one_shot)

**Interfaces — Consumes:** everything from Tasks 2–6. **Produces:** `enum State { INTRO, COUNTDOWN, PLAYING, ENDED }`, `var state: State`, `var score: int`, `var shots_fired: int`, `var hits: int`.

Flow:
1. `_ready`: configure managers for `GameState.current_level()` (replaces the temporary wiring from Tasks 4–5), set `input_enabled = false`, and call `hud.show_intro(level)`.
2. `intro_confirmed` → `COUNTDOWN`: show "3", "2", "1" for 1 s each, then "Go!" for 0.5 s.
3. `PLAYING`: `weapon_manager.input_enabled = true`, `target_manager.start()`, start `LevelTimer` with `time_limit`. Update `hud.set_time(level_timer.time_left)` in `_process`.
   - `gun_fired` → `shots_fired += 1`.
   - `shot_resolved(n)` → `if n > 0: hits += 1`.
   - `target_destroyed` → add points and `show_points`.
   - Reaching the quota does **not** end the level.
4. Timeout → `ENDED`: `input_enabled = false`, `force_close_minigame()`, `target_manager.stop()`, `show_center_text("Time!")`, wait 1.5 s, then `GameState.finish_level(score, shots_fired, hits)`.

The intro-card click must not fire a shot. That's already covered by `input_enabled = false`.

Add empty `@export var countdown_sound: AudioStream` and `@export var time_up_sound: AudioStream` slots on `main.gd`, played through one AudioStreamPlayer when set. They're listed in `ASSETS_NEEDED.txt`.

- [ ] **Step 1:** Implement the flow above.
- [ ] **Step 2: Verify.** Play level 1 from the menu: intro card → countdown → timer runs → end screen with the correct pass/fail. **Review Focus 1:** start a muzzleloader reload and drag the powder horn when the timer hits 0; the overlay closes cleanly and the end screen shows. Retry and Next Level work, and the best score persists across a game restart.
- [ ] **Step 3: Commit** `[feature]: level flow with timer, quota and results`.

---

### Task 8: Revolver and shotgun reload minigames

**Files:**
- Create: `scripts/chamber_zone.gd`, `scripts/ammo_spawner.gd`, `scripts/chamber_minigame.gd`, `scenes/items/shotgun_shell.tscn`, `scenes/items/revolver_cartridge.tscn`, `scenes/shotgun_reload_minigame.tscn`, `scenes/revolver_reload_minigame.tscn`
- Modify: `scenes/shotgun.tscn`, `scenes/revolver.tscn` (set `reload_minigame_scene`)

**Interfaces — Produces:**
```gdscript
class_name ChamberZone extends DropZone
signal chamber_filled
var filled: bool = false
@onready var loaded_visual: CanvasItem = $LoadedVisual   # shown when filled (placeholder ColorRect/Sprite2D)
func set_filled(value: bool) -> void
# _can_accept: not filled; _process_accepted_item: super, set_filled(true), emit chamber_filled
```
```gdscript
class_name AmmoSpawner extends Area2D
@export var item_scene: PackedScene      # shotgun_shell.tscn / revolver_cartridge.tscn
# on left-press inside (input_event): instance item as a sibling, place at mouse, set item.is_dragged = true
```
```gdscript
class_name ChamberMinigame extends ReloadMinigame
@export var insert_sound: AudioStream    # placeholder: res://assets/sounds/old-flintlock-primer-gun-clicking.flac
@export var finish_sound: AudioStream    # placeholder: res://assets/sounds/pistol-trigger.mp3
# finds all ChamberZone descendants; setup(current, max) pre-fills the first `current` chambers;
# each chamber_filled: rounds_loaded += 1, play insert_sound, update instruction_label "Loaded N / M";
# when all filled: play finish_sound, wait 0.3 s, finish_minigame()
```
- Item scenes copy `lead_ball.tscn`'s structure (RigidBody2D + `interactableItem.gd`, `collision_mask = 5`, `input_pickable = true`). Shotgun shell: `item_id = "shotgun_shell"`, `hover_name = "Shell"`. Revolver cartridge: `"revolver_cartridge"` / `"Cartridge"`. Use the `PlaceholderGun` PNGs scaled down (or a `ColorRect` child) as the sprite.
- Minigame scenes copy the `musket_reload_minigame.tscn` layout: CanvasLayer root, the `TooltipLabel` and instruction `Label`, and `BottomBoundary` static bodies so items can't fall away. Set `partial_reload = true`.
  - Shotgun: 2 `ChamberZone`s side by side (`accepted_item_ids = ["shotgun_shell"]`).
  - Revolver: 6 `ChamberZone`s in a circle of radius ~120 px (`["revolver_cartridge"]`).
  - Plus one `AmmoSpawner` box each.
- Add these slots to `docs/ASSETS_NEEDED.txt` if not already listed: barrels/cylinder images, round images, spawner box. They're already listed.

- [ ] **Step 1:** Write the three scripts.
- [ ] **Step 2:** Build the two item scenes and two minigame scenes, and assign them to the guns.
- [ ] **Step 3: Verify.** In level 3:
  - Empty the revolver, press R, load 6 cartridges: the overlay closes and the HUD shows 6/6.
  - **Review Focus 3:** fire 4, reload 2, press R to close: the HUD shows 4/6. Reopen: 4 chambers already filled.
  - Shotgun: the same flow with 2 shells.
- [ ] **Step 4: Commit** `[feature]: revolver and shotgun reload minigames with partial reload`.

---

### Task 9: Pause menu

**Files:**
- Create: `scenes/ui/pause_menu.tscn`, `scripts/pause_menu.gd`
- Modify: `scripts/main.gd`, `scenes/main.tscn` (instance, hidden)

**Interfaces — Produces:** `PauseMenu` (CanvasLayer, `process_mode = PROCESS_MODE_ALWAYS`) with `signal resume_pressed`, `func open()`, `func close()`. Buttons:
- **Resume**: closes the menu and sets `paused = false`.
- **Restart**: `GameState.start_level(GameState.current_level_index)`.
- **Main Menu**: `GameState.go_to_menu()`.

In `main.gd._unhandled_input`, `ui_cancel` toggles pause only when `state == PLAYING and not weapon_manager.is_minigame_open()`. `ReloadMinigame._input` already consumes Esc, so the same press can't do both. Pausing sets `get_tree().paused = true`, which freezes `LevelTimer`, targets and guns. The HUD stays visible.

- [ ] **Step 1:** Build the pause menu and the main.gd hookup.
- [ ] **Step 2: Verify (Review Focus 2 & 5).**
  - Esc mid-level pauses: targets freeze and the timer stops. Resume continues.
  - Esc with a reload open only closes the reload.
  - Pause → Main Menu shows the normal cursor, and Play works again, unpaused.
- [ ] **Step 3: Commit** `[feature]: pause menu`.

---

### Task 10: Debug keys, test build, extension guide

**Files:**
- Modify: `scripts/main.gd`
- Create: `export_presets.cfg` (made through the editor)

- [ ] **Step 1:** In `main.gd._unhandled_input`, only when `OS.is_debug_build()`:
  - `KEY_F9` → add 30 s to `LevelTimer` (restart it with `time_left + 30`).
  - `KEY_F10` → set `score = level.score_quota` and end the level immediately.
- [ ] **Step 2:** Add a Windows Desktop export preset through Project → Export, exporting to `build/GrandmaReloads.exe`, and add `build/` to `.gitignore`. Export templates must be installed; if they're missing, ask the user to install them via Editor → Manage Export Templates.
- [ ] **Step 2b:** Write `docs/EXTENDING.md` (short): how to add a gun (scene from `gun_base.tscn`, unique `gun_id`, stats, reload minigame: reuse `ChamberMinigame` with N `ChamberZone`s or write a `ReloadMinigame` subclass, add under WeaponManager in `main.tscn` + `weapons` array, add id to levels) and how to add a target (scene extending `Target`, override `launch()`/`_on_destroyed()`, set `points`/`health`, add a `TargetSpawn` to levels).
- [ ] **Step 3: Verify.**
  - Full run: menu → levels 1–5 using F10 → "All levels complete!".
  - Export, launch the `.exe` and play level 1 normally. F9/F10 do nothing in a release export.
- [ ] **Step 4: Commit** `[feature]: debug skip keys and Windows export preset`.
