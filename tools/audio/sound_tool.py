"""Cuts game-ready sounds out of raw recordings (see .claude/skills/sound-inbox/SKILL.md).

Every file it writes: 16-bit WAV, a short fade-in, a fade-out that ends at exactly zero, 20 ms of
silence after it, peak-normalized (sets of variants share one gain, so their natural loudness
differences survive). Stereo recordings whose channels are identical are written mono.
Each write prints the loudest 400 ms in LUFS (perceived loudness); to make sounds from different
recordings equally loud, cut them once, then again with --loudness set to the quietest LUFS shown.

  analyze FILE                  levels, auto-detected sounds, waveform PNG in tools/audio/out/
  split FILE OUT_PREFIX         every detected sound -> OUT_PREFIX0.wav, OUT_PREFIX1.wav, ...
  cut FILE OUT --start S --end E   one piece, times in seconds
  loop FILE OUT --start S --end E  seamless loop (ambience, music beds): no fades; the first
                                   --crossfade seconds blend in the audio just after E, so the
                                   last sample flows into the first. Needs E + crossfade <= length.
                                   Set the loop on import (.import edit/loop_mode=2, Forward).
  mix OUT --layer FILE,START,END,DB[,OFFSET[,FADE_OUT]] ...   layers parts of several recordings:
                                   each part is first set to the same loudness, then DB moves it
                                   (0 = main layer, -20 = very faint); OFFSET = seconds it starts
                                   after the mix starts. --loudness sets the whole mix.

Run with tools/audio/.venv/Scripts/python (pip install -r tools/audio/requirements.txt).
"""
import argparse
import os
import sys

import numpy as np
import soundfile as sf

OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "out")
HOP = 0.005  # envelope resolution, seconds


def load(path):
    data, sr = sf.read(path, always_2d=True)
    if data.shape[1] > 1 and np.allclose(data[:, 0], data[:, 1:].T, atol=1e-4):
        data = data[:, :1]  # identical channels: mono
    return data, sr


def envelope_db(data, sr):
    mono = np.abs(data).max(axis=1)
    hop = max(int(sr * HOP), 1)
    n = len(mono) // hop
    env = mono[: n * hop].reshape(n, hop).max(axis=1)
    return 20 * np.log10(env + 1e-9)


def detect(data, sr, threshold, min_gap, tail, pre=0.003):
    """Sounds louder than `threshold` dB below the file's peak, joined across gaps < min_gap,
    each extended by `tail` seconds (stopping short of the next sound) so its decay is kept."""
    env = envelope_db(data, sr)
    loud = np.flatnonzero(env > env.max() + threshold)
    if loud.size == 0:
        return []
    breaks = np.flatnonzero(np.diff(loud) * HOP > min_gap)
    starts = np.r_[loud[0], loud[breaks + 1]] * HOP
    ends = (np.r_[loud[breaks], loud[-1]] + 1) * HOP
    total = len(data) / sr
    segs = []
    for i, (s, e) in enumerate(zip(starts, ends)):
        nxt = starts[i + 1] - 0.005 if i + 1 < len(starts) else total
        prev_end = segs[-1][1] if segs else 0.0
        segs.append((max(s - pre, prev_end, 0.0), min(e + tail, nxt, total)))
    return segs


def highpass(x, sr, hz):
    """Removes rumble below hz (mic wind thumps, handling noise); zero-phase, so timing is kept."""
    if not hz:
        return x
    from scipy.signal import butter, sosfiltfilt  # installed with pyloudnorm
    return sosfiltfilt(butter(4, hz, btype="highpass", fs=sr, output="sos"), x, axis=0)


def shape(x, sr, fade_in_ms, fade_out):
    x = x.copy()
    n = len(x)
    fi = min(int(sr * fade_in_ms / 1000), n)
    if fi:
        x[:fi] *= (0.5 - 0.5 * np.cos(np.linspace(0, np.pi, fi)))[:, None]
    fo_s = fade_out if fade_out is not None else min(0.25, 0.35 * n / sr)
    fo = min(int(sr * fo_s), n)
    if fo:
        x[n - fo:] *= ((0.5 + 0.5 * np.cos(np.linspace(0, np.pi, fo))) ** 1.5)[:, None]
    return x


def loudness_max(x, sr):
    """Loudest 400 ms window in LUFS (ITU BS.1770 momentary loudness). Mono is measured as played
    on both speakers, so mono and stereo files compare fairly. None if pyloudnorm is missing."""
    try:
        import pyloudnorm
    except ImportError:
        return None
    if x.shape[1] == 1:
        x = np.repeat(x, 2, axis=1)
    n, hop = int(0.4 * sr), int(0.1 * sr)
    if len(x) < n:
        x = np.r_[x, np.zeros((n - len(x), x.shape[1]))]
    meter = pyloudnorm.Meter(sr, block_size=0.4)
    return max(meter.integrated_loudness(x[i:i + n]) for i in range(0, len(x) - n + 1, hop))


def write(pieces, sr, out_paths, peak_db, loudness=None):
    """Default: one gain for all pieces, loudest peak at peak_db. With loudness (LUFS): each piece
    gets its own gain to reach it, but its peak never goes above peak_db."""
    top = max(np.abs(p).max() for p in pieces) or 1.0
    ceiling = 10 ** (peak_db / 20)
    for p, path in zip(pieces, out_paths):
        gain = ceiling / top
        note = ""
        if loudness is not None:
            gain = 10 ** ((loudness - loudness_max(p, sr)) / 20)
            if np.abs(p).max() * gain > ceiling:
                gain = ceiling / np.abs(p).max()
                note = f"  (capped at {peak_db} dB peak: quieter than {loudness} LUFS)"
        os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
        y = np.r_[p * gain, np.zeros((int(sr * 0.02), p.shape[1]))]
        sf.write(path, y, sr, subtype="PCM_16")
        lufs = loudness_max(y, sr)
        print(f"wrote {path}  {len(y) / sr:.3f}s  peak {20 * np.log10(np.abs(y).max() + 1e-12):.1f} dB"
              f"  {'' if lufs is None else f'loudness {lufs:.1f} LUFS  '}{'mono' if y.shape[1] == 1 else 'stereo'}{note}")


def cmd_loop(a):
    data, sr = load(a.file)
    s, e, x = int(a.start * sr), int(a.end * sr), int(a.crossfade * sr)
    if e + x > len(data):
        sys.exit(f"need {a.crossfade}s of audio after --end; the file ends at {len(data) / sr:.3f}s")
    if x > e - s:
        sys.exit("crossfade is longer than the loop")
    body = data[s:e].copy()
    t = np.linspace(0.0, np.pi / 2, x)[:, None]
    # Equal-power: constant level for uncorrelated material (noise, ambience).
    body[:x] = data[s:s + x] * np.sin(t) + data[e:e + x] * np.cos(t)
    gain = 10 ** (a.peak / 20) / (np.abs(body).max() or 1.0)
    note = ""
    if a.loudness is not None:
        import pyloudnorm
        meas = body if body.shape[1] > 1 else np.repeat(body, 2, axis=1)
        gain = 10 ** ((a.loudness - pyloudnorm.Meter(sr).integrated_loudness(meas)) / 20)
        if np.abs(body).max() * gain > 10 ** (a.peak / 20):
            gain = 10 ** (a.peak / 20) / np.abs(body).max()
            note = f"  (capped at {a.peak} dB peak)"
    y = body * gain
    os.makedirs(os.path.dirname(os.path.abspath(a.out)), exist_ok=True)
    sf.write(a.out, y, sr, subtype="PCM_16")
    step = np.abs(np.diff(y, axis=0)).max(axis=1)
    seam = np.abs(y[0] - y[-1]).max()
    print(f"wrote {a.out}  {len(y) / sr:.3f}s loop  peak {20 * np.log10(np.abs(y).max()):.1f} dB{note}")
    print(f"  seam jump {seam:.5f} vs typical sample step {np.median(step):.5f} (99th pct {np.percentile(step, 99):.5f})")
    win = int(sr * 2)
    seam_rms = 20 * np.log10(np.sqrt((np.r_[y[-win:], y[:win]] ** 2).mean()))
    print(f"  level across the seam (+-2 s) {seam_rms:.1f} dB RMS vs whole loop {20 * np.log10(np.sqrt((y ** 2).mean())):.1f} dB RMS")


def cmd_mix(a):
    layers, sr = [], None
    for spec in a.layer:
        parts = spec.split(",")
        path, start, end, db = parts[0], float(parts[1]), float(parts[2]), float(parts[3])
        offset = float(parts[4]) if len(parts) > 4 and parts[4] else 0.0
        fade = float(parts[5]) if len(parts) > 5 and parts[5] else None
        data, lsr = load(path)
        if sr is not None and lsr != sr:
            sys.exit(f"{path} is {lsr} Hz, the other layers {sr} Hz")
        sr = lsr
        piece = shape(data[int(start * sr): int(end * sr)], sr, a.fade_in, fade)
        lufs = loudness_max(piece, sr)
        piece = piece * 10 ** ((-20.0 + db - lufs) / 20)  # all at -20 LUFS, then DB
        layers.append((int(offset * sr), piece))
    channels = max(p.shape[1] for _, p in layers)
    total = max(o + len(p) for o, p in layers)
    out = np.zeros((total, channels))
    for o, p in layers:
        out[o:o + len(p)] += p if p.shape[1] == channels else np.repeat(p, channels, axis=1)
        print(f"  layer at {o / sr:.3f}s  {len(p) / sr:.3f}s")
    write([out], sr, [a.out], a.peak, a.loudness)


def cmd_analyze(a):
    data, sr = load(a.file)
    env = envelope_db(data, sr)
    info = sf.info(a.file)
    print(f"{a.file}\n  {sr} Hz, {info.channels} ch{' (identical -> mono)' if data.shape[1] == 1 and info.channels > 1 else ''},"
          f" {len(data) / sr:.3f}s, peak {env.max():.1f} dB, quietest 5 ms {env.min():.0f} dB (noise floor)")
    segs = detect(data, sr, a.threshold, a.min_gap, a.tail, a.pre)
    print(f"  {len(segs)} sound(s) above {a.threshold} dB rel. peak (gap > {a.min_gap}s):")
    for i, (s, e) in enumerate(segs):
        seg = env[int(s / HOP): int(e / HOP)]
        pk = np.argmax(seg) * HOP + s
        print(f"   [{i}] {s:7.3f} - {e:7.3f}  ({e - s:.3f}s)  peak {seg.max():5.1f} dB at {pk:.3f}")
    step = max(int(a.step / HOP), 1)
    print(f"  level every {a.step}s (time:dB):")
    row = [f"{i * HOP:.2f}:{env[i]:.0f}" for i in range(0, len(env), step)]
    for k in range(0, len(row), 12):
        print("   " + " ".join(row[k:k + 12]))
    try:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
        os.makedirs(OUT_DIR, exist_ok=True)
        t = np.arange(len(data)) / sr
        fig, (ax1, ax2) = plt.subplots(2, 1, figsize=(16, 5), sharex=True)
        ax1.plot(t, data[:, 0], lw=0.3)
        ax1.set_ylim(-1, 1)
        ax2.plot(np.arange(len(env)) * HOP, env, lw=0.6)
        ax2.set_ylim(-90, 3)
        ax2.set_xlabel("seconds")
        ax2.set_ylabel("dB")
        for i, (s, e) in enumerate(segs):
            for ax in (ax1, ax2):
                ax.axvspan(s, e, color="orange", alpha=0.15)
            ax1.text(s, 0.9, str(i), fontsize=9)
        ax2.grid(alpha=0.3)
        png = os.path.join(OUT_DIR, os.path.splitext(os.path.basename(a.file))[0] + ".png")
        fig.savefig(png, dpi=70, bbox_inches="tight")
        print(f"  plot: {png}")
    except ImportError:
        pass


def cmd_split(a):
    data, sr = load(a.file)
    segs = detect(data, sr, a.threshold, a.min_gap, a.tail, a.pre)
    skip = {int(i) for i in a.skip.split(",")} if a.skip else set()
    keep = [(s, e) for i, (s, e) in enumerate(segs) if i not in skip]
    data = highpass(data, sr, a.highpass)
    pieces = [shape(data[int(s * sr): int(e * sr)], sr, a.fade_in, a.fade_out) for s, e in keep]
    write(pieces, sr, [f"{a.out_prefix}{i}.wav" for i in range(len(pieces))], a.peak, a.loudness)


def cmd_cut(a):
    data, sr = load(a.file)
    piece = shape(highpass(data, sr, a.highpass)[int(a.start * sr): int(a.end * sr)], sr, a.fade_in, a.fade_out)
    write([piece], sr, [a.out], a.peak, a.loudness)


def main(argv):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)

    def detection(q):
        q.add_argument("--threshold", type=float, default=-45.0, help="dB below the file's peak that counts as sound")
        q.add_argument("--min-gap", type=float, default=0.08, help="quieter stretches shorter than this (s) don't split a sound")
        q.add_argument("--tail", type=float, default=0.15, help="seconds kept after a sound drops below threshold")
        q.add_argument("--pre", type=float, default=0.003, help="seconds kept before a sound rises above threshold (swells)")

    def output(q):
        q.add_argument("--fade-in", type=float, default=3.0, help="ms")
        q.add_argument("--fade-out", type=float, default=None, help="seconds (default min(0.25, 35%% of length))")
        q.add_argument("--peak", type=float, default=-1.0, help="peak level in dBFS (the ceiling when --loudness is set)")
        q.add_argument("--loudness", type=float, default=None, help="make each piece this loud (LUFS, loudest 400 ms)")
        q.add_argument("--highpass", type=float, default=0.0, help="Hz: remove rumble / mic thumps below this")

    q = sub.add_parser("analyze")
    q.add_argument("file")
    q.add_argument("--step", type=float, default=0.02, help="seconds between printed levels")
    detection(q)
    q.set_defaults(fn=cmd_analyze)

    q = sub.add_parser("split")
    q.add_argument("file")
    q.add_argument("out_prefix")
    q.add_argument("--skip", default="", help="comma-separated indices (from analyze) to leave out")
    detection(q)
    output(q)
    q.set_defaults(fn=cmd_split)

    q = sub.add_parser("cut")
    q.add_argument("file")
    q.add_argument("out")
    q.add_argument("--start", type=float, required=True)
    q.add_argument("--end", type=float, required=True)
    output(q)
    q.set_defaults(fn=cmd_cut)

    q = sub.add_parser("loop")
    q.add_argument("file")
    q.add_argument("out")
    q.add_argument("--start", type=float, required=True)
    q.add_argument("--end", type=float, required=True)
    q.add_argument("--crossfade", type=float, default=3.0, help="seconds blended at the loop point")
    q.add_argument("--peak", type=float, default=-1.0, help="peak level in dBFS (ceiling with --loudness)")
    q.add_argument("--loudness", type=float, default=None, help="integrated LUFS of the whole loop")
    q.set_defaults(fn=cmd_loop)

    q = sub.add_parser("mix")
    q.add_argument("out")
    q.add_argument("--layer", action="append", required=True, help="FILE,START,END,DB[,OFFSET[,FADE_OUT]]")
    q.add_argument("--fade-in", type=float, default=3.0, help="ms, every layer")
    q.add_argument("--peak", type=float, default=-1.0, help="peak level in dBFS (ceiling with --loudness)")
    q.add_argument("--loudness", type=float, default=None, help="LUFS of the mix (loudest 400 ms)")
    q.set_defaults(fn=cmd_mix)

    a = p.parse_args(argv)
    a.fn(a)


if __name__ == "__main__":
    main(sys.argv[1:])
