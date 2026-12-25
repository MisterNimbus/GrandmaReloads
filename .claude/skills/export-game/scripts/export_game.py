"""Exports Grandma Reloads, plays the exported build automatically, and only then puts it in build/.

    python .claude/skills/export-game/scripts/export_game.py [windows] [web] [--build-dir DIR]

Exits 0 only if everything passed. Anything else leaves the previous build and zip as they were.
Everything it makes goes in the build folder: the builds, the zips, and playtest/ (screenshots, logs).
"""
import argparse
import concurrent.futures
import hashlib
import os
import re
import shutil
import subprocess
import sys
import time
import zipfile
from pathlib import Path

PROJECT = Path(__file__).resolve().parents[4]
DRIVER = Path(__file__).resolve().parent / "playtest.gd"
GODOT = Path(os.environ.get("GODOT", r"D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"))
GAME = "GrandmaReloads"
## target -> (export preset, file the preset makes, zip)
TARGETS = {
    "windows": ("Windows Desktop", f"{GAME}.exe", f"{GAME}-Windows.zip"),
    "web": ("Web", "index.html", f"{GAME}-Web.zip"),
}
## Lines Godot prints for problems. Not a plain "error|fail" search: that also finds files like level-fail.wav.
PROBLEM = re.compile(r"^\s*(SCRIPT |USER |SHADER )?(ERROR|WARNING):")
ANSI = re.compile(r"\x1b\[[0-9;]*m")
## Godot 4.8 loses the values of these on export; fine in the editor.
DROPPED_ARRAY = re.compile(r"^\s*@export[^\n]*:\s*Packed\w*Array\s*=.*", re.M)


def stop(message: str) -> None:
    sys.exit(f"\nSTOPPED: {message}\nThe previous build and zip were not touched.")


def problems_in(log: Path) -> list[str]:
    text = ANSI.sub("", log.read_text(encoding="utf-8", errors="replace"))
    return [line.strip() for line in text.splitlines() if PROBLEM.match(line)]


def open_editor_titles() -> list[str]:
    """Window titles of open Godot editors. A title starting with (*) has unsaved changes."""
    command = "Get-Process | Where-Object { $_.ProcessName -like 'godot*' } | ForEach-Object { $_.MainWindowTitle }"
    result = subprocess.run(["powershell", "-NoProfile", "-Command", command], capture_output=True, text=True)
    return [title for title in result.stdout.splitlines() if title.strip()]


def saves() -> dict[str, str]:
    """The user's own save and settings files, to prove the playtest left them alone."""
    folder = Path(os.environ["APPDATA"]) / "Godot" / "app_userdata" / GAME
    return {path.name: hashlib.md5(path.read_bytes()).hexdigest() for path in folder.glob("*.cfg")}


def export(target: str, staging: Path, logs: Path) -> Path:
    preset, file_name, _zip = TARGETS[target]
    folder = staging / target
    folder.mkdir(parents=True)
    made = folder / file_name
    log = logs / f"export_{target}.log"
    started = time.time()
    with log.open("wb") as out:
        code = subprocess.run([str(GODOT), "--headless", "--path", str(PROJECT), "--export-release", preset, str(made)],
                              stdout=out, stderr=subprocess.STDOUT, timeout=600).returncode
    found = problems_in(log)
    if code != 0 or not made.exists() or found:
        stop(f"the {target} export failed (exit {code}). See {log}\n  " + "\n  ".join(found[:15]))
    print(f"exported {target} in {time.time() - started:.0f} s")
    return folder


def play(run: str, exe: Path, results: Path, home: Path) -> list[tuple[str, str]]:
    """Plays one level, tutorial or the menu in a copy of the build. Returns (what went wrong, run)."""
    (home / run).mkdir(parents=True)
    log = results / f"{run}.log"
    report = results / f"{run}.txt"
    # The copy keeps its saves under APPDATA/Godot/app_userdata/<name in override.cfg>.
    env = dict(os.environ, APPDATA=str(home / run))
    try:
        subprocess.run([str(exe), "--audio-driver", "Dummy", "--log-file", log.as_posix(),
                        "--", run, results.as_posix(), (home / run).as_posix()],
                       env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=80)
    except subprocess.TimeoutExpired:
        return [("hung for 80 s", run)]
    lines = report.read_text(encoding="utf-8").splitlines() if report.exists() else []
    wrong = [line for line in lines if line.startswith("FAIL")]
    if "FINISHED" not in lines:
        wrong.append(f"stopped early, last line: {lines[-1] if lines else 'none (did it start?)'}")
    wrong += problems_in(log) if log.exists() else ["no log written"]
    return [(line, run) for line in wrong]


def playtest(build: Path, results: Path, work: Path) -> list[str]:
    game_state = (PROJECT / "scripts" / "game_state.gd").read_text(encoding="utf-8")
    runs = ["menu"]
    runs += [f"level{i + 1}" for i in range(len(re.findall(r'"res://levels/[^"]+\.tres"', game_state)))]
    runs += [f"tutorial{i + 1}" for i in range(len(re.findall(r'"res://tutorials/[^"]+\.tres"', game_state)))]
    copy = work / "copy"
    copy.mkdir(parents=True)
    exe = copy / "Playtest.exe"
    shutil.copyfile(build / TARGETS["windows"][1], exe)
    # Godot reads override.cfg next to the exe: this is how the driver gets in without changing the build.
    (copy / "override.cfg").write_text(
        f'[application]\nconfig/name="{GAME}Playtest"\n\n'
        f'[autoload]\nPlaytest="*{DRIVER.as_posix()}"\n\n'
        "[display]\nwindow/size/no_focus=true\n"
        "window/size/window_width_override=1280\nwindow/size/window_height_override=720\n", encoding="utf-8")
    started = time.time()
    at_once = max(1, min(6, (os.cpu_count() or 2) // 2))
    with concurrent.futures.ThreadPoolExecutor(at_once) as pool:
        found = [w for each in pool.map(lambda run: play(run, exe, results, work / "home"), runs) for w in each]
    print(f"played {', '.join(runs)} in {time.time() - started:.0f} s")
    where: dict[str, list[str]] = {} # The same problem in several runs is listed once
    for what, run in found:
        if run not in where.setdefault(what, []):
            where[what].append(run)
    return [f"{what}  <- {', '.join(where[what])}" for what in where]


def contact_sheet(results: Path) -> Path | None:
    try:
        from PIL import Image, ImageDraw
    except ImportError:
        return None
    shots = sorted(results.glob("*.png"))
    if not shots:
        return None
    columns, width, height = 5, 384, 216
    sheet = Image.new("RGB", (columns * width, -(-len(shots) // columns) * (height + 14)))
    draw = ImageDraw.Draw(sheet)
    for i, shot in enumerate(shots):
        x, y = i % columns * width, i // columns * (height + 14)
        sheet.paste(Image.open(shot).convert("RGB").resize((width, height)), (x, y + 14))
        draw.text((x + 4, y + 1), shot.stem, fill="white")
    path = results / "sheet.png"
    sheet.save(path)
    return path


def deliver(target: str, folder: Path, build_dir: Path) -> None:
    """Copies the build to <build>/<target>/ with the credits, and zips exactly those files."""
    credits = [p.read_text(encoding="utf-8").strip() for p in sorted((PROJECT / "assets").glob("*/[Cc]redits.txt"))]
    (folder / "Credits.txt").write_text("\n\n".join(c for c in credits if c) + "\n", encoding="utf-8")
    files = sorted(p for p in folder.iterdir() if p.is_file())
    zip_path = build_dir / TARGETS[target][2]
    new_zip = zip_path.with_suffix(".new")
    with zipfile.ZipFile(new_zip, "w", zipfile.ZIP_DEFLATED) as z:
        for file in files:
            z.write(file, file.name)
    (build_dir / target).mkdir(exist_ok=True)
    try:
        for file in files:
            shutil.copyfile(file, build_dir / target / file.name)
        os.replace(new_zip, zip_path)
    except PermissionError as error:
        new_zip.unlink(missing_ok=True)
        sys.exit(f"\nSTOPPED: {error.filename} is in use (is the game running?). Close it and export again: "
                 f"build/{target} and its zip may not match until then.")
    print(f"ready: {zip_path} ({zip_path.stat().st_size / 1e6:.0f} MB): {', '.join(f.name for f in files)}")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("targets", nargs="*", help="windows (default), web")
    parser.add_argument("--build-dir", type=Path, default=PROJECT / "build")
    args = parser.parse_args()
    targets = args.targets or ["windows"]
    if set(targets) - set(TARGETS):
        parser.error(f"targets are {', '.join(TARGETS)}")
    if not GODOT.exists():
        stop(f"no Godot at {GODOT}. Set the GODOT environment variable to its path.")

    build_dir = args.build_dir.resolve()
    build_dir.mkdir(parents=True, exist_ok=True)
    (build_dir / ".gdignore").touch() # Keeps Godot from importing the builds
    staging, results, work = build_dir / "_staging", build_dir / "playtest", build_dir / "_work"
    for folder in (staging, results, work): # Only ever hold what this script put there
        shutil.rmtree(folder, ignore_errors=True)
    results.mkdir()

    for title in open_editor_titles():
        print(f"NOTE: Godot is open: {title}\n      Only what is saved to disk gets exported" +
              (", and this window HAS UNSAVED CHANGES." if title.startswith("(*)") else "."))
    dropped = [f"{p.relative_to(PROJECT)}: {m.group().strip()}" for p in (PROJECT / "scripts").rglob("*.gd")
               for m in DROPPED_ARRAY.finditer(p.read_text(encoding="utf-8"))]
    if dropped:
        stop("Godot 4.8 loses the value of an exported Packed array that has a default. Remove the default:\n  " +
             "\n  ".join(dropped))

    # Converted scenes and resources are cached here and don't notice script changes. Godot makes it again.
    shutil.rmtree(PROJECT / ".godot" / "exported", ignore_errors=True)
    before = saves()
    # The Windows build is always made: it is the one that can be played automatically.
    folders = {target: export(target, staging, results) for target in dict.fromkeys(["windows", *targets])}
    wrong = playtest(folders["windows"], results, work)
    shutil.rmtree(work, ignore_errors=True)
    if saves() != before:
        wrong.append("the user's own save files changed during the playtest")
    sheet = contact_sheet(results)
    print(f"screenshots: {sheet or results}")
    if wrong:
        stop(f"the playtest found problems (details in {results}; the new build is in {staging}):\n  " +
             "\n  ".join(wrong))
    print("playtest passed")
    for target in dict.fromkeys(targets):
        deliver(target, folders[target], build_dir)
    shutil.rmtree(staging, ignore_errors=True)


if __name__ == "__main__":
    main()
