"""A small SFZ sample player for the score's acoustic piano.

The piano is FreePats "Upright Piano KW" (a Kawai upright, CC0 1.0, see docs/ASSETS.md). Its
samples are not in the repository: put the SFZ+FLAC set in tools/audio/samples/UprightPianoKW/
(or point ECHOLOOP_PIANO at it). Only the rendered music ships.

    piano(m, dur, vel)  ->  stereo float array (n, 2) at dsp.SR: the note at MIDI m, held for
                            dur seconds (the damper then falls over `release`), vel 0..1.
"""
import os
import re
import subprocess

import numpy as np

from dsp import SR

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.environ.get("ECHOLOOP_PIANO") or os.path.join(HERE, "samples", "UprightPianoKW")

_regions = None
_audio = {}


def _sfz():
    path = next((os.path.join(ROOT, f) for f in os.listdir(ROOT) if f.endswith(".sfz")), None)
    if path is None:
        raise FileNotFoundError("no .sfz in %s (see tools/audio/sampler.py)" % ROOT)
    regions, group = [], {}
    cur = None
    for raw in open(path, encoding="utf-8", errors="replace"):
        line = raw.split("//")[0].strip()
        if not line:
            continue
        for tag in re.findall(r"<(\w+)>", line):
            if tag == "group":
                group, cur = {}, None
            elif tag == "region":
                cur = dict(group)
                regions.append(cur)
        for k, v in re.findall(r"(\w+)=(\S+)", line):
            (cur if cur is not None else group)[k] = v
    out = []
    for r in regions:
        if "key" in r:       # key=N: one note (lokey = hikey = pitch_keycenter = N)
            for k in ("lokey", "hikey", "pitch_keycenter"):
                r.setdefault(k, r["key"])
        out.append({"lo": int(r["lokey"]), "hi": int(r["hikey"]), "key": int(r["pitch_keycenter"]),
                    "lovel": int(r.get("lovel", 0)), "hivel": int(r.get("hivel", 127)),
                    "file": os.path.join(ROOT, r["sample"].replace("\\", "/"))})
    return out


def _load(path):
    if path not in _audio:
        raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"],
                             capture_output=True, check=True).stdout
        _audio[path] = np.frombuffer(raw, dtype=np.float32).reshape(-1, 2).astype(np.float64)
    return _audio[path]


def _region(m, midi_vel):
    global _regions
    if _regions is None:
        _regions = _sfz()
    hits = [r for r in _regions if r["lo"] <= m <= r["hi"] and r["lovel"] <= midi_vel <= r["hivel"]]
    if not hits:      # outside a layer's range: the nearest region of any layer
        hits = sorted(_regions, key=lambda r: abs(r["key"] - m))[:1]
    return hits[0]


def piano(m, dur, vel=0.6, release=0.35):
    """One note. Soft playing picks the soft layer (it is also darker); the level follows vel."""
    vel = float(np.clip(vel, 0.02, 1.0))
    midi_vel = int(20 + 100 * vel)
    r = _region(int(m), midi_vel)
    x = _load(r["file"])
    ratio = 2.0 ** ((m - r["key"]) / 12.0)
    n = int((dur + release) * SR) + 1
    idx = np.arange(n) * ratio
    idx = idx[idx < len(x) - 1]
    i0 = idx.astype(np.int64)
    fr = (idx - i0)[:, None]
    y = x[i0] * (1.0 - fr) + x[i0 + 1] * fr
    t = np.arange(len(y)) / SR
    env = np.where(t < dur, 1.0, np.exp(-(t - dur) / (release / 4.0)))     # the damper falls
    env *= np.minimum(1.0, t / 0.002)
    gain = (0.35 + 0.65 * vel) * vel
    return y * env[:, None] * gain
