# Grandma Reloads: sounds needed

How it works (details in `sound_inbox/README.txt`):
1. Pick a row below whose status is **needed** (or ask Claude for a new one; it adds a row).
2. Find a sound, drop the file into `sound_inbox/` with a `.txt` note of the same name saying
   which ID it is for and what you expect.
3. Tell Claude "process the sound inbox". It cuts and cleans the sound, puts it in the game,
   credits it, and marks the row **DONE**.

Any length or format is fine for the raw file (WAV, MP3, OGG, FLAC: the tool converts).
Packs with several takes are welcome: more takes = less repetitive in game.

**Hook** = where the game plays it. "code needed" = Claude also adds the code that plays it.
**Variants** = how many different takes are worth having (the game picks one at random each time).

## Weapons

| ID | Hook | Length | Should resemble | Variants | Status |
|---|---|---|---|---|---|
| revolver-fire | `scenes/revolver.tscn` → shoot_sound | 0.5-1.0 s | Revolver shot | 3+ | DONE: `assets/sounds/Revolver Fire/revolver-fire0-6.wav` |
| revolver-cock | `scenes/revolver.tscn` → cock_sound | < 0.5 s | Hammer pulled back, cylinder clicks round (right mouse) | 1-3 | DONE: `assets/sounds/Revolver Fire/revolver-cock.wav` |
| revolver-dry-fire | `scenes/main.tscn` Revolver → empty_click_sound | < 0.2 s | Hammer falling on an empty chamber | 1-3 | needed (placeholder: pistol-trigger.mp3) |
| shotgun-fire | `scenes/shotgun.tscn` → shoot_sound | 0.8-1.5 s | Double-barrel shotgun blast | 3+ | DONE: `assets/sounds/Shotgun/shotgun-fire0-1.wav` (2 takes; more welcome) |
| shotgun-dry-fire | `scenes/main.tscn` Shotgun → empty_click_sound | < 0.2 s | Shotgun trigger on an empty barrel | 1-3 | needed (placeholder: pistol-trigger.mp3) |

## Reloading

| ID | Hook | Length | Should resemble | Variants | Status |
|---|---|---|---|---|---|
| shotgun-break-open | `scenes/shotgun_reload_minigame.tscn` → open_sound | 0.3-0.6 s | Shotgun action breaking open | 1-2 | DONE: `assets/sounds/Shotgun/shotgun-break-open.wav` |
| shell-eject | `scenes/shotgun_reload_minigame.tscn` → eject_sound | 0.2-0.5 s | Spent shells popping out of the barrels | 1-3 | needed |
| shell-insert | `scenes/shotgun_reload_minigame.tscn` → insert_sound | 0.2-0.4 s | Shell sliding into a barrel | 2-4 | needed (placeholder: ram-rod-slide-in.mp3) |
| barrel-close | `scenes/shotgun_reload_minigame.tscn` → finish_sound | 0.3-0.6 s | Shotgun snapping shut | 1-2 | DONE: `assets/sounds/Shotgun/barrel-close.wav` |
| cylinder-swing-out | `scenes/revolver_reload_minigame.tscn` → swing_out_sound | 0.2-0.5 s | Revolver cylinder flicked out | 1-2 | needed |
| casings-drop | `scenes/revolver_reload_minigame.tscn` → dump_sound | 0.5-1.0 s | Six brass casings clattering onto a table | 1-3 | needed |
| cartridge-insert | `scenes/revolver_reload_minigame.tscn` → insert_sound | 0.2-0.4 s | Cartridge dropping into a chamber | 2-4 | needed (placeholder: ram-rod-slide-in.mp3) |
| cylinder-click | `scenes/revolver_reload_minigame.tscn` → click_sound | < 0.2 s | Cylinder turned by hand, clicking into a notch | 2-4 | needed |
| cylinder-close | `scenes/revolver_reload_minigame.tscn` → finish_sound | 0.3-0.6 s | Cylinder clicking shut | 1-2 | needed (placeholder: pistol-trigger.mp3) |

## Targets and game flow

| ID | Hook | Length | Should resemble | Variants | Status |
|---|---|---|---|---|---|
| bottle-break | `scenes/bottle.tscn` → break_sound (any Target) | 0.3-1.0 s | Glass bottle shattering | 3+ | DONE: `assets/sounds/Targets/bottle-break.wav` (1 take, pitch varies per bottle; more takes welcome) |
| drone-hit | `scenes/drone.tscn` → break_sound (destroyed) | 0.3-1.0 s | Drone hit: sparks, crunch, crash | 2-3 | DONE: `assets/sounds/Targets/drone-break.wav` (layered: break04 + .22 ricochet + faint velcro spark) |
| drone-hum | `scenes/drone.tscn` → hum_sound (loop; pitch follows acceleration) | seamless loop | Small drone motor buzz, a bit annoying | 1 | DONE: `assets/sounds/Targets/drone-hum.wav` (18 s loop) |
| bottle-throw | `scenes/bottle.tscn` → launch_sound (any Target) | 0.2-0.4 s | Whoosh of a bottle being thrown | 5+ | DONE: `assets/sounds/Targets/bottle-throw0-28.wav` |
| countdown-beep | `scenes/main.tscn` Main → countdown_sound | 0.1-0.3 s | 3-2-1 tick; also the last-seconds tick unless last-seconds-tick exists | 1 | needed |
| last-seconds-tick (optional) | `scenes/main.tscn` Main → warning_sound | 0.1-0.3 s | Clock tick / urgent beep for the last 5 seconds | 1 | needed |
| time-up | `scenes/main.tscn` Main → time_up_sound | 1-2 s | Round-over horn or bell | 1 | needed |
| star-reached | `scenes/main.tscn` Main → star_sound | 0.3-1 s | Short chime when the score reaches the pass mark / 2 / 3 stars | 1 | needed |
| level-pass | code needed (end screen) | 1-3 s | Short victory stinger | 1 | needed |
| level-fail | code needed (end screen) | 1-3 s | Short failure stinger | 1 | needed |
| ui-click | code needed (menu buttons) | < 0.2 s | Menu button click | 1-3 | needed |

## Ambience

| ID | Hook | Length | Should resemble | Variants | Status |
|---|---|---|---|---|---|
| level-ambience | `scenes/main.tscn` Main → ambience (+ ambience_volume_db) | 30 s+ seamless loop | Outdoor background: wind, distant village life | 1 | DONE: `assets/sounds/Ambience/village-wind-loop.wav` (82 s loop) |

## Music (optional)

| ID | Hook | Length | Should resemble | Variants | Status |
|---|---|---|---|---|---|
| menu-music | code needed (main menu) | 60-120 s loop | Main menu music | 1 | needed |
| gameplay-music | code needed (levels) | 60-120 s loop | In-level music that sits under gunfire | 1 | needed |
