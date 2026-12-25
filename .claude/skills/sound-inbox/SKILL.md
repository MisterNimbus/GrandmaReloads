---
name: sound-inbox
description: Turn raw sounds the user dropped into sound_inbox/ into game-ready sounds wired into Godot, or ask the user for a sound. Use when the user says they added/dropped/found a sound, asks to "process the sound inbox", asks which sounds are still needed, or when a feature needs a sound the game doesn't have yet.
---

# Sound inbox pipeline (Grandma Reloads)

The user finds sounds; Claude cuts, cleans and wires them. The user owns the choice of sound,
Claude owns everything after the file lands in `sound_inbox/`.

- Request list: `docs/SOUNDS_NEEDED.md` (ID, hook, length, what it should resemble, variants, status).
- Drop folder: `sound_inbox/` (has `.gdignore`; `README.txt` tells the user the note format).
- Tool: `tools/audio/sound_tool.py`, run with `tools/audio/.venv/Scripts/python`.
  If the venv is missing: `python -m venv tools/audio/.venv` then
  `tools/audio/.venv/Scripts/python -m pip install -r tools/audio/requirements.txt`.
- Godot: the Steam copy, 4.8 like the project:
  `D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe`. Use it to import the
  new sounds and check the wiring (end of step 5). How they sound in play is still the user's to judge.

## Asking for a sound

When a feature needs a sound (or the user asks what's needed): add or update a row in
`docs/SOUNDS_NEEDED.md` (ID in kebab-case, the hook as `scene → export` or "code needed",
length, what it should resemble, useful number of variants) and tell the user the ID. Don't pick
the sound yourself; the user chooses it.

## Processing the inbox

For each audio file in `sound_inbox/` (skip README.txt, .gdignore):

1. **Read its note** (`<same name>.txt`): `for:` IDs, which part to use, the feel expected, credit.
   No note, or the ID is unclear: ask the user before cutting. Treat the note as the user's words.
2. **Analyze**: `sound_tool.py analyze <file>` prints detected sounds with times, a level timeline,
   and a PNG in `tools/audio/out/`. Read the PNG. Match what the note asks for to the detected
   segments; tune `--threshold` (dB below peak, default -45; raise toward -35 for noisy
   recordings) and `--min-gap` until the segments match what you see.
3. **Cut**:
   - Several takes of one sound: `split <file> "assets/sounds/<Group>/<id>"` (writes `<id>0.wav`,
     `<id>1.wav`, ...; `--skip 0,3` leaves out takes the note excludes).
   - One part of a longer recording: `cut <file> <out.wav> --start S --end E`. Start a few ms before
     the first transient so it responds instantly; end before anything that isn't this sound (e.g. a
     shot after a cock) and let `--fade-out` cover the decay.
   - Layering several recordings into one sound: `mix <out.wav> --layer FILE,START,END,DB[,OFFSET[,FADE]]
     ... --loudness L` (each layer is leveled first; DB 0 = main, -3 = a bit under, -20 = very faint).
   - `--highpass 150-200` removes mic wind thumps / rumble (whooshes, handling noise): look for a
     slow low bump in the PNG, and for pieces the loudness target caps at the peak ceiling.
   - `--pre 0.03 --fade-in 20` on split keeps the swell-in of soft sounds (whooshes) instead of
     starting at the detection threshold.
   - Output goes in `assets/sounds/<Group>/` (Group = the weapon, "Targets", "UI", "Music", ...),
     file names `<id>.wav` or `<id>N.wav`.
   The tool always fades in (3 ms) and fades out to exactly zero, pads 20 ms of silence and
   normalizes to -1 dBFS peak (variants share one gain). Change `--peak` only when the note asks
   for louder/quieter relative to other sounds, or use volume in Godot instead.
   Takes from different recordings (or "make them equally loud"): peaks don't tell loudness
   (a clipped recording can be 10 dB louder at the same peak). Every write prints LUFS; cut once,
   then re-cut all with `--loudness <quietest LUFS>`. Compare with the game's other sounds of the
   same kind (loudness_max in the tool) so the new ones sit at a sensible level; the revolver shots
   are about -14.5 LUFS, the shotgun shots -13.8.
4. **Check**: run `analyze` on each output and read the PNG: one clean sound, nothing from a
   neighbouring sound at the edges, decay reaches silence.
5. **Wire into Godot** at the hook from SOUNDS_NEEDED.md. Edit the `.tscn` as text:
   `[ext_resource type="AudioStream" path="res://..." id="..."]` (no uid needed; Godot assigns one).
   - 2+ variants, or any sound heard often: an `AudioStreamRandomizer` sub_resource so it never
     repeats back to back (default playback mode), with `random_pitch` about 1.03-1.06 and
     optional `random_volume_offset_db` 1-2. Example: the `AudioStreamRandomizer_fire` block in
     `scenes/revolver.tscn`.
   - "code needed": add an `@export var <name>_sound: AudioStream` where the event happens and
     play it with that script's existing sound helper (`Gun._play_sound`, `Main._play_sfx`,
     `play_sound` in minigames). Gun sounds already get their own player per sound, so they
     overlap instead of cutting each other off; when adding a new player elsewhere, don't reuse one
     player for sounds that can overlap.
   - Loops (ambience, music beds): `sound_tool.py loop <file> <out.wav> --start S --end E
     --crossfade 3-4 --loudness -30` (integrated LUFS; ambience about -30 sits under the guns).
     It needs `crossfade` seconds of audio after E (stay clear of a recorder fade-out at the end
     and of loud one-off events in that stretch) and prints a seam check: the seam jump should be
     below the typical sample step and the level across the seam close to the whole loop's.
     Write `<out>.wav.import` BEFORE the wav (copy `assets/sounds/Ambience/village-wind-loop.wav.import`:
     `edit/loop_mode=2` = Forward) so Godot imports it looping. Level ambience plays through
     `GameState.play_ambience` (fades in/out, survives scene changes), set on Main's `ambience`.
   - Target sounds (`scripts/target.gd`): `launch_sound` (positional, at spawn), `break_sound`
     (pitched up by combo), and Drone `hum_sound` (positional loop, pitch follows acceleration).
     Sounds on a node that can be freed must fade out first (see `Target._remove`).
   - **Check it in Godot**, from the project folder (`<godot>` = the path above, quoted):
     `<godot> --headless --path . --import` imports the new sounds and writes their `.import` files, then
     `<godot> --headless --path . --audio-driver Dummy --quit-after 60 res://scenes/<scene>.tscn` for
     each scene you edited. Godot exits 0 even when something is wrong, so read the output: any
     `ERROR` or `WARNING` line is a problem (bad file, wrong path), except the ones about things
     leaked or still in use "at exit".
6. **Credit**: append a line to `assets/sounds/Credits.txt` from the note's `credit:` (or the
   freesound ID in the file name), plus which game files were cut from it. If the license is
   unknown, say so to the user rather than guessing.
7. **Clear the inbox**: move the raw file to `assets/sounds/_sources/` (Godot ignores it) and delete
   its note once everything it asked for is done. Leave a file whose note asks for something you
   couldn't do, and tell the user why.
8. **Mark DONE** in `docs/SOUNDS_NEEDED.md` with the output path(s); remove "(placeholder: ...)".
9. **Commit** on branch `anil-claude` only the files this run touched, with the `.import` files.
10. **Report** to the user: what each sound became (count, lengths), where it plays, anything in the
    note you couldn't match, and what to listen for in the play-test.
