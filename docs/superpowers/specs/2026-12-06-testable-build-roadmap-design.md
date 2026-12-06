# GrandmaReloads — Roadmap to a Testable Build

## Context
GrandmaReloads (Godot 4.7, GL Compatibility, 1920×1080) is a lightweight shooter: shoot thrown bottles and flying drones, reload each gun through a hands-on minigame, all against a clock. The core shooting loop and one gun's reload minigame are done, but there is no game around them yet: no start, end, timer, score or levels. Goal: a build friends can play start to finish and give feedback on.

**Decided with user:** each level has a points quota (reach it before time runs out or it's game over) · each gun gets its own reload minigame · guns unlock level by level · level settings live in `LevelData` `.tres` resource files.
**Constraints:** no TDD. Art direction stays with the user: use only placeholder visuals and Godot's default UI theme, and pick no colors or styling. List every needed asset in `docs/ASSETS_NEEDED.txt`.

## Current state (analysis)
| Area | State |
|---|---|
| Targets | `bottle.gd` (thrown arc), `drone.gd` (Curve2D route). One-hit kill, `damage` ignored, no points. Spawned by `targetManager.gd` timers (bottle 1–3 s, drone 8–12 s). |
| Guns | `gun.gd` base (ammo, fire/ignition delay, recoil, L/R/straight sprites, crosshair). MuzzleLoader (1 shot, full particles/sounds), Shotgun (2), Revolver (6). Revolver/shotgun use placeholder art. |
| Reload | `ReloadMinigame` base (`reload_overlay.gd`) + `MuzzleMinigame` (pour powder → drop ball), built on `InteractableItem`/`DropZone`. **Revolver/shotgun have no minigame, so they can never be reloaded.** Game keeps running during reload (intended: time pressure). |
| Hit detection | `targetManager._on_weapon_manager_gun_fired`: point query only; **shotgun spread is ignored**. |
| Missing | Timer, score, HUD/ammo display, out-of-ammo prompt, levels, start menu, pause, end screen, save of best scores. |
| Bugs/cruft | `main.gd` connects nonexistent `DropZone.zone_hovered`; `_on_item_hovered(item)` receives a String; debug `print`s in `muzzleloader.gd`; stray `*.tmp` files in `scenes/` and `assets/sprites/Muzzleloader/`. |

## Roadmap

### Phase 0 — Cleanup
- Delete `*.tmp` files; remove debug prints in `scripts/muzzleloader.gd`.
- `scripts/main.gd`: drop the `zone_hovered` hookup; make the tooltip handler take `hover_name: String`.

### Phase 1 — Level data & game state
- `scripts/level_data.gd` (`class_name LevelData extends Resource`): `level_name`, `time_limit` (s), `score_quota`, `weapon_ids: Array[String]` (e.g. `"muzzle_loader"`), `bottle_interval: Vector2` (min/max), `drone_interval: Vector2`, `drones_enabled`, `drone_speed`, `new_weapon_note` (text shown on the level card).
- `scripts/game_state.gd` as autoload `GameState`: `levels: Array[LevelData]` (preloaded from `res://levels/level_01.tres`…), `current_level_index`, `last_result` (score, quota, passed, shots, hits), `unlocked_level_count`, and best score per level, saved to `user://save.cfg` with `ConfigFile`. Helpers: `start_level(i)`, `finish_level(result)`, `has_next_level()`.
- `targetManager.gd`: read intervals and drone settings from `GameState.current_level()` instead of hardcoded values; add `start()`/`stop()` so spawning begins after the countdown and stops at time-up.
- `weaponManager.gd`: on `_ready`, keep only weapons whose `gun_id` is in the level's `weapon_ids`; hide the others.

### Phase 2 — Scoring & hit detection
- `target.gd`: `@export var points: int` (bottle 10, drone 25, my placeholder values) and `@export var health: float = 1.0`, so tougher targets can come later. `hit()` reduces health; on kill, emit a `destroyed(points, global_position)` signal (TargetManager connects it when spawning). Bottle/drone keep their break logic.
- Hit query: replace the point query with `PhysicsShapeQueryParameters2D` + `CircleShape2D`. Radius 4 px for single-shot guns; for the shotgun use `spread_radius` and hit **every** target in the circle. `shotgun.gd` already passes `spread_radius`.
- `main.gd` becomes the level controller: tracks `score`, `shots_fired`, `hits`. Escaped targets cost nothing (my call; easy to add later).

### Phase 3 — Level flow inside `main.tscn`
- States: **Intro card** (level name, quota, time, new-gun note; click to start) → **3-2-1 countdown** → **Playing** (Timer counts down) → **Time up**. Time up freezes shooting, closes any open minigame, and calls `GameState.finish_level(...)`, then `change_scene_to_file` to the end screen.
- Early win: reaching the quota does **not** end the level (my call: keep shooting to a higher score for the best-score board). Pass/fail is judged at time-up.

### Phase 4 — HUD (`scenes/ui/hud.tscn`, CanvasLayer)
- Time left, score / quota, current gun name + ammo (pips or "3/6"), unlocked-gun list showing the active one, a "Press R" prompt on `out_of_ammo`, and floating "+10" labels at hit positions.
- Needs a new `ammo_changed(current, max)` signal on `gun.gd`, plus `WeaponManager` forwarding `weapon_changed(gun)`.
- Built from default Godot Controls only. Create an empty `assets/ui/ui_theme.tres` and apply it to every UI root, so all styling is one file the user owns.

### Phase 5 — Reload minigames (reusing `ReloadMinigame`, `InteractableItem`, `DropZone`)
- **Shotgun** (`scenes/shotgun_reload_minigame.tscn`, `scripts/shotgun_minigame.gd`): broken-open double barrel with 2 chamber `DropZone`s (`accepted_item_ids=["shotgun_shell"]`, one shell each) and a shell box spawning draggable shells. Filling both finishes the reload.
- **Revolver** (`scenes/revolver_reload_minigame.tscn`, `scripts/revolver_minigame.gd`): open cylinder with 6 chamber `DropZone`s, plus a pile of cartridges. Filling all 6 finishes.
- **Partial reload** (my call): when a revolver/shotgun minigame is closed early (R/Esc), the gun keeps the rounds already loaded. Needs `gun.complete_reload(amount := -1)` and a `rounds_loaded` count on the minigame. The muzzleloader stays all-or-nothing.
- Wire `reload_minigame_scene` in `shotgun.tscn` / `revolver.tscn`. Hook the existing ram-rod and click sounds where they fit.

### Phase 6 — Menus & end screen
- `scenes/ui/main_menu.tscn` (becomes `run/main_scene`): title, Play (continue at highest unlocked level), Level Select (button per level: locked/unlocked + best score), Controls (text panel: LMB shoot, R reload, Q/E switch, Esc), Quit.
- `scenes/ui/level_end.tscn`: PASSED/FAILED, score vs quota, accuracy %, best score (+ "New best!"). Buttons: Next Level (only when passed and another level exists), Retry, Main Menu. After the last level, show an "All levels complete" variant.
- Pause menu in main (Esc when no minigame is open): Resume / Restart / Main Menu, using `get_tree().paused`. Pause UI uses `PROCESS_MODE_ALWAYS`. Esc closes an open minigame first (existing behavior). Fix: `ReloadMinigame` is `PROCESS_MODE_ALWAYS`, so block pausing while one is open.

### Phase 7 — Levels & test build
- `levels/level_01.tres`…`level_05.tres`, all numbers placeholders for tuning:
  1. Muzzleloader only, bottles only, 60 s, quota 100.
  2. + Shotgun, drones introduced, 75 s, quota 200.
  3. + Revolver, 90 s, quota 300.
  4–5. All guns, faster spawns, higher quotas.
- Pass for the test build: add a temporary `F9` debug key (skip level / add time), shown only in debug builds via `OS.is_debug_build()`. Set up a Windows export preset.

### Asset list → `docs/ASSETS_NEEDED.txt`
Written in Phase 0 and kept up to date. Format per line: `path | dimensions / length | what it should resemble | currently uses placeholder X`. Contents:
- **Guns:** `assets/sprites/Shotgun/{straight,left,right}.png` and `assets/sprites/Revolver/{straight,left,right}.png`, 500×500 like the Muzzleloader set. Crosshairs `assets/sprites/crosshairs/{muzzleloader,shotgun,revolver}.png` 64×64, with the shotgun's sized to show the 75 px spread.
- **Targets:** `assets/sprites/targets/bottle.png` 64×128, `drone.png` ~128×64, plus break-shard particles 8×8.
- **Shotgun minigame:** broken-open barrels (~256×512), shell (32×64), shell box (256×128).
- **Revolver minigame:** open cylinder front view (~384×384), cartridge (24×64), cartridge pile/tray (256×128).
- **UI:** main-menu background 1920×1080, title/logo ~1024×256, ammo pip icons per gun 32×32, gun icons for the HUD list 128×64, end-screen pass/fail banners ~800×200, optional UI font (`assets/ui/fonts/`).
- **Audio:** shotgun fire, revolver fire (0.5–1.5 s); shell insert, cartridge insert, cylinder close, barrel close (0.2–0.6 s); bottle break, drone hit (0.3–1 s); countdown beep, time-up horn, level pass/fail stingers (1–3 s); menu click (<0.2 s); optional menu and gameplay music loops (60–120 s).
- Header notes: viewport 1920×1080, PNG with transparency, OGG for music and WAV for SFX.

Until real art exists, the code uses the existing placeholder PNGs and plain Labels/ColorRects. Every new texture slot is an `@export` so the user can drop art in without code changes.

## Deliverables on approval
1. `docs/superpowers/specs/2026-12-06-testable-build-roadmap-design.md` with this roadmap, committed.
2. `docs/ASSETS_NEEDED.txt`.
3. Then invoke `superpowers:writing-plans` to break Phases 0–7 into tasks, with no TDD steps.

## Verification (manual; no automated tests per user)
Per phase, run the game in the Godot editor (F5) and check:
- Menu → level 1 card → countdown → bottles spawn.
- Score rises on hits; the shotgun breaks multiple bottles in its spread.
- Each gun's reload minigame refills ammo, and a partial reload keeps the rounds loaded.
- Time up → end screen shows the correct pass/fail. Next/Retry/Menu all work.
- Best score persists after restarting the game. Locked levels stay locked.
- Pause and Esc interplay with an open minigame.
- Level 2 adds the shotgun, level 3 the revolver.
- Exported Windows build launches.
