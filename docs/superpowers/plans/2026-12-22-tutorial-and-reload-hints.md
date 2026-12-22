# Weapon Tutorials & Bold Reload Hints Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans (user prefers Native execution). Steps use checkbox syntax.

**Goal:** A Tutorial menu section teaching each unlocked weapon on a calm range, and visual reload hints in place of instruction sentences.

**Architecture:** Every `ReloadMinigame` owns one shared `ReloadHint` and exposes `current_step`. A separate `tutorial.tscn` reuses the HUD, pause menu, guns, TargetManager and feedback nodes, driven by one `TutorialData` file per gun.

**Tech Stack:** Godot 4.8, GDScript, GL Compatibility, 1920x1080.

**Spec:** `docs/superpowers/specs/2026-12-22-tutorial-and-reload-hints-design.md`

## Global Constraints
- Branch `anil-claude`. No automated tests in the repo; check by running the game.
- Placeholder art only; every new art slot is an `@export` and is listed in `docs/ASSETS_NEEDED.txt`.
- No per-gun branches in the menu, tutorial or hint scripts.
- Check in a scratch copy with another project name, so the user's save and open editor are untouched.

## Review Focus
1. Reload closed early (R / Esc), empty, partial or full: guidance matches the gun and never dead-ends (Task 3).
2. Every shot misses: the player is told to reload and can still finish (Task 3).
3. A hint under the cursor: drags and swipes still register (Task 1).
4. Restart from the pause menu: restarts the tutorial, or the level when in a level (Task 3).
5. Revolver opened when empty, or rounds dropped in while tipped: the hint matches the real step (Task 1).

### Task 1: Shared hint and simplified reload screens
**Files:** create `scripts/reload_hint.gd`, `scenes/ui/reload_hint.tscn`; modify `scripts/reload_overlay.gd`, `chamber_minigame.gd`, `shotgun_minigame.gd`, `revolver_minigame.gd`, `muzzle_minigame.gd`, the three `scenes/*_reload_minigame.tscn`.

**Produces:**
- `ReloadHint.show_swipe(at: Vector2, direction: Vector2i, tempo := 1.0)`, `show_drag(item: Node2D, item_radius: float, targets: Array[Node2D], target_radius: float)`, `show_cue(text: String)`, `clear()`
- `ReloadMinigame.hint: ReloadHint`, `current_step: StringName`, `set_step(id: StringName)` (also clears the hint)
- Step ids: muzzleloader `powder`, `ball`; shotgun `open`, `load`, `close`; revolver `open`, `dump`, `raise`, `load`, `close`

- [ ] Build the hint and wire each step to it
- [ ] Remove sentences, hover names and ammo box captions; keep the count
- [ ] Run each reload with simulated input, screenshot each step; commit

### Task 2: Shared guns scene
**Files:** create `scenes/player_weapons.tscn`; modify `scenes/main.tscn`.
- [ ] Move WeaponManager and its guns, with every override, into the new scene; instance it in main as `WeaponManager`
- [ ] Compare the guns' properties before and after; commit

### Task 3: Tutorial scene and data
**Files:** create `scripts/tutorial_step.gd`, `tutorial_data.gd`, `tutorial.gd`, `static_target.gd`, `scenes/tutorial.tscn`, `scenes/static_target.tscn`, `tutorials/{muzzleloader,shotgun,revolver}.tres`; modify `game_state.gd`, `hud.gd`, `pause_menu.gd`.

**Produces:**
- `TutorialStep`: `text`, `done_on: Event {SHOT, RELOAD, HIT}`, `count`
- `TutorialData`: `gun_id`, `title`, `steps`, `reload_texts` (step id -> sentence, in order), `done_text`
- `GameState.tutorials`, `current_tutorial`, `is_weapon_unlocked(gun_id) -> bool`, `start_tutorial(index)`, `restart()`; `Hud.hide_score_and_time()`
- RELOAD counts when a reload closes with the gun full, however it was closed. An empty gun adds a "press R" line.

- [ ] Build; play each tutorial through with simulated input, including misses and early closes; commit

### Task 4: Menu and docs
**Files:** modify `main_menu.gd`, `scenes/ui/main_menu.tscn`, `docs/EXTENDING.md`, `docs/ASSETS_NEEDED.txt`.
- [ ] Tutorial button and panel listing `GameState.tutorials`, locked ones disabled as "<title>  -  Locked"
- [ ] Check with 1, 2 and 3 levels unlocked; play a level through to the end screen; commit
