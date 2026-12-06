# Gesture reloads & per-barrel shotgun — design (approved 2026-12-06)

## Intent
Make reloading feel physical and distinct per gun; make the double barrel feel like one.

## Decided with user
- Shotgun: LMB fires the left barrel, RMB the right barrel.
- Shotgun reload: swipe DOWN breaks it open -> spent shells pop with smoke -> drag in shells -> swipe UP closes (ends reload).
- Revolver reload: fast swipe LEFT swings the cylinder out -> swipe DOWN dumps all shells -> swipe UP holds the cylinder -> drag in rounds -> swipe RIGHT closes (ends reload).
- "Swipe" = hold LMB on the gun area and drag.

## My calls (correctable)
- Only empty barrels pop (an unfired shell stays). The revolver dump empties all six, live rounds included.
- A too-slow left swipe shows "Faster!". Thresholds are exports (`flick_speed`, SwipeZone `min_distance`).
- R/Esc keeps exactly what is in the chambers at that moment. Closing with chambers unfilled is allowed.
- Reload-time badge measures until the gun is closed.
- Shotgun fire_delay lowered to 0.3 s so both barrels can be fired in quick succession.

## Approaches
1. Per-gun step script on top of ChamberMinigame + one reusable SwipeZone (chosen: small, readable, easy to copy for new guns).
2. Fully data-driven step resources (rejected: more machinery than two guns need).
3. Hard-coded gesture checks inside each scene (rejected: not reusable).

## Shape
- `Gun.try_fire_alt()` (no-op by default), `Gun.chamber_state()` / `set_chamber_state()`; Shotgun overrides with per-barrel state.
- `ReloadMinigame.setup(gun)`, `result_chambers()`; WeaponManager applies the chamber result on close.
- `SwipeZone` (Area2D): `swiped(direction: Vector2i, speed: float)`.
- `ChamberMinigame.auto_finish`, chamber accept on/off, `eject_round()` helper (falling casing + optional smoke).
- `ShotgunMinigame`, `RevolverMinigame` step scripts.
