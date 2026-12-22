SOUND INBOX
===========
Drop raw sounds here for Claude to put into the game. Godot ignores this folder (.gdignore),
so big or odd files here never get imported.

For each sound you found:

  1. Put the audio file here, as downloaded. Any format, any length, packs with many takes are fine.
  2. Next to it, write a note with the same name and .txt, e.g.
        shotgun_blasts_pack.wav
        shotgun_blasts_pack.txt
  3. Tell Claude: "process the sound inbox".

What to write in the note (plain words, all optional except the ID):

  for: shotgun-fire                      <- an ID from docs/SOUNDS_NEEDED.md, or a new idea
  use: the 3 blasts in the middle, skip the first one (it has a voice)   <- which part(s)
  expect: heavy and boomy, a bit louder than the musket                  <- how it should feel
  credit: "Shotgun Pack" by someone -- https://freesound.org/s/12345/ -- CC0   <- for Credits.txt

One file can serve several IDs. Write each with its own "for:" line, e.g. "for: revolver-cock,
the part before the shot".

When Claude is done, the file moves to assets/sounds/_sources/ (kept so it can be re-cut later)
and this folder is empty again.
