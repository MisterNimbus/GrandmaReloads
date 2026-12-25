---
name: export-game
description: Use when the user wants a build of Grandma Reloads - "export the game", "make a Windows/web build", "a zip for my friends", "update the build" - or when something works in the Godot editor but is broken or missing in the exported game.
---

# Exporting Grandma Reloads

A finished export is not a working build: Godot can exit 0 with a script that doesn't compile, and
some bugs exist only in exported games. So one script exports, plays the result, and replaces the
previous build only if everything passed.

```
python .claude/skills/export-game/scripts/export_game.py            # Windows
python .claude/skills/export-game/scripts/export_game.py windows web
```

It takes about 40 s and opens a few small game windows (silent, and set not to take the focus).
The builds, the zips and `playtest/` (screenshots, logs) go in `build/`, which git ignores.

## Steps

1. **Run it** for what the user asked for; Windows if they didn't say.
2. **Pass on its NOTE** if Godot is open: only what is saved to disk is in the build. If the window
   has unsaved changes, ask the user to save first. Don't close their editor.
3. **Look at `build/playtest/sheet.png`**, also after a pass: the checks don't see missing art,
   text that doesn't fit, or a wrong screen.
4. **Web only**: the playtest plays the Windows build, so open the web one too. Serve it in the
   background with `python -m http.server 8123 --bind 127.0.0.1 --directory build/web`, open
   `http://localhost:8123` in the browser pane, start level 1, fire, press R, read the console, stop
   the server. Grey bars come from the pane's shape (the game is 16:9).
5. **Report**: the zip and its size, what was checked, and what wasn't. The playtest is silent and
   only opens the reloads, so sound and a complete reload are still the user's to try. If only one
   of the two builds was made, say how old the other zip is.

## When it stops

Fix the cause in the project and run it again. Never hand over the build in `build/_staging`, and
don't loosen a check to get past it.

| Message | Meaning |
|---|---|
| exported Packed array that has a default | Godot 4.8 loses the value on export. Declare it without `= []`. |
| export failed (exit 0) | The listed `ERROR` lines are the reason, usually a script that doesn't compile. |
| `FAIL <gun> ...`, nothing else logged | Release builds don't log script errors. Do the same thing in the editor to see the error. |
| `FAIL has all its guns` | A `weapon_ids` entry in the level matches no `gun_id`. |
| `no target ever appeared` | The level's `target_spawns` are empty or slower than `TARGET_WAIT` in `playtest.gd`. |
| ... is in use | The game is still running from `build/`. Ask the user to close it. |
| no Godot at ... | Set `GODOT` to the editor's exe. It is the Steam copy; its export templates sit beside it, not in %APPDATA%. |

## Keep it true

- **Saves**: exported games use `player_save.cfg` and `player_settings.cfg`, the editor `save.cfg`
  and `settings.cfg`, all in one folder on this PC. The playtest keeps its own elsewhere. Never
  delete the user's; a friend's copy starts clean without it.
- **New levels, tutorials, guns and targets** are covered without changes, as long as the levels and
  tutorials are listed in `scripts/game_state.gd`.
- `playtest.gd` calls the game's own code (`GameState`, `Main`, `WeaponManager`, the menu's
  buttons). If one of those was renamed, update the driver; that isn't a bug in the game.
- **Credits**: `Credits.txt` in the zip is made from the credits files in `assets/*/`. Edit those.
