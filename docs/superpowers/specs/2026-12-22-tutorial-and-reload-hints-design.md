# Weapon tutorials & bold reload hints - design (approved 2026-12-22)

## Intent
Players should learn to operate and reload each weapon without time pressure, and understand every
reload step at a glance during normal levels.

## Decided with user
- A Tutorial section on the main menu, only for weapons the player has unlocked.
- Tutorials use static targets and no time limit.
- In-game reload screens are simplified: bold visual hints replace the instruction sentences.
- The tutorial is its own scene, separate from the level scene.
- All reload screens use one shared hint piece.

## Non-goals
- No changes to reload gestures, gun balance, level scoring or unlock rules.
- No final art: placeholders only, with needed art listed in `docs/ASSETS_NEEDED.txt`.
- No automated tests; checked by playing.

## Anti-goals
- A hint that blocks clicks or covers the part being handled.
- Gun settings that must be changed in two places.
- Code that branches on a specific gun in the menu, the tutorial or the hint piece.

## Approaches
Tutorial range:
1. Practice mode in the level scene: nothing duplicated, but practice checks in `main.gd`.
2. Separate tutorial scene (chosen by user): `main.gd` stays clean and the room can look different;
   some setup is repeated. Sharing the existing sub-scenes keeps that small.

Hints:
1. One shared hint piece (chosen by user): one place for the look, cheap for new guns.
2. Animations authored per reload scene: full control, but redone for each gun and layout change.

## What the player sees

### Menu
    Tutorial
      Muzzleloader
      Shotgun     - Locked
      Revolver    - Locked
      Back
- A weapon is unlocked when any unlocked level lists it in `weapon_ids`. No new save data.

### Tutorial
    Step 2 of 4: Hold left click on the gun and
    swipe DOWN to break it open.

            [ gun ]  + moving arrow

    Loaded 0 / 2                      Esc: menu
- One weapon per tutorial. No intro card, countdown, timer, score, stars or end screen.
- Order: shoot targets, reload with each step explained, then free practice until the player leaves.
- Outside a reload the text shows the current operating step. During a reload it shows the sentence
  for the reload's current step, so closing and reopening a reload always shows the right text.
- After the first full reload and another hit: "That's it! Keep practising, or press Esc to leave."
- Stationary bottles stand at fixed spots and return shortly after being broken. Two stand close
  together so one shotgun blast can hit both.
- The pause menu's Restart restarts the tutorial. Nothing is saved.

### Reload hints (levels and tutorials)
- **Swipe:** a large arrow over the gun, repeatedly moving in the swipe direction.
- **Drag:** a pulsing ring on the item and on its destination, with an arrow travelling between them.
  Once the item is held, only the destination ring stays.
- **Short cue:** a few words only where a picture is not enough.

| Gun | Steps |
|---|---|
| Muzzleloader | drag horn to muzzle -> cue "Up / Down: tilt" + powder count -> drag ball to muzzle |
| Shotgun | swipe down -> drag shells to empty barrels -> swipe up |
| Revolver | fast swipe left (cue "Faster!" if slow) -> swipe down -> swipe up -> drag rounds to empty chambers -> swipe right |

- An empty revolver still skips the down and up steps.
- The loaded count stays. Instruction sentences, hover names and ammo box captions go.
- Closing with some chambers empty still works; the tutorial text says so.

## Shape
- `scenes/ui/reload_hint.tscn` + `scripts/reload_hint.gd`: `show_swipe`, `show_drag`, `show_cue`,
  `clear`. Ignores the mouse. Arrow and ring textures, size and speed are exports; drawn shapes
  stand in until art exists.
- `ReloadMinigame` owns the hint and exposes `current_step` (the tutorial reads it every frame). Each reload script names its
  steps and says which hint each one shows. It does not know whether a tutorial is running.
- `TutorialData` resource, one file per gun in `tutorials/`: `gun_id`, title, ordered operating
  steps (text + the event that completes it), reload texts by step id, closing text.
- `scenes/tutorial.tscn` + `scripts/tutorial.gd`: uses the existing HUD, pause menu, TargetManager
  (hit detection only, no spawns), shot feedback and screen shake.
- `scenes/static_target.tscn`: extends `Target`, no movement, bottle art and break sound.
- `scenes/player_weapons.tscn`: the three guns with their settings, moved out of `main.tscn` and
  used by both scenes.
- `GameState`: tutorial list, `is_weapon_unlocked(gun_id)`, `start_tutorial(index)`.
- `docs/EXTENDING.md`: how to add a tutorial and hints for a new gun.

## My calls (correctable)
- Locked weapons are listed as "Locked" rather than hidden, like Level Select.
- A level is counted as unlocked once it can be played, so a new gun's tutorial opens before its
  first level is finished.
- Targets return after 1.5 s.
- The Controls panel stays as a quick reference.
- `main.tscn` has uncommitted edits by the user. They are kept, and committed separately before the
  guns are moved.

## Left to the builder
Exact wording, hint size and timing, and target positions.

## Done when
- With a new save only the muzzleloader tutorial opens; reaching levels 2+ opens the guns they list.
- Each tutorial can be finished from its on-screen guidance alone and never ends by itself.
- Every reload step in a normal level shows its hint, and no hint blocks a drag or swipe.
- Levels play, score and save as before.
