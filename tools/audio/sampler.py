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


# ------------------------------------------------------------------ the sampled band
#
# Every other cue plays CC0 recorded instruments (docs/ASSETS.md), loaded from SFZ files:
#   VSCO2CE   Versilian Studios Chamber Orchestra 2, Community Edition (CC0): its own .sfz files
#             (branch SFZ) and their WAVs, copied to tools/audio/samples/VSCO2CE/
#   VCSL      Versilian Community Sample Library (CC0): WAVs in tools/audio/samples/VCSL/, mapped
#             by the small .sfz files of tools/audio/sfz/ (written for this project)
# Like the piano, no samples are committed; only the rendered music ships.
#
#   note(name, m, dur, vel)   one note of instrument `name` (see BAND), stereo (n, 2) at SR
#   hit(name, key, vel)       one percussion hit (the whole sample)

SAMPLES = os.environ.get("ECHOLOOP_SAMPLES") or os.path.join(HERE, "samples")
OWN_SFZ = os.path.join(HERE, "sfz")

# name -> (set folder, sfz file: in the set folder, or in tools/audio/sfz/ for VCSL[, transpose]);
# notes are asked for at the pitch they sound (checked by pitch analysis of every set)
BAND = {
    "bass": ("VSCO2CE", "ContrabassPizz.sfz"),           # solo double bass, pizzicato
    "bass_arco": ("VSCO2CE", "ContrabassSpic.sfz"),      # double bass, short bowed
    "cello_pizz": ("VSCO2CE", "CelloEnsPizz.sfz"),
    "viola_pizz": ("VSCO2CE", "ViolaEnsPizz.sfz"),
    "violin_pizz": ("VSCO2CE", "ViolinEnsPizz.sfz"),
    "violins": ("VSCO2CE", "ViolinEnsSusVib-Quiet.sfz"),
    "violas": ("VSCO2CE", "ViolaEnsSusVib-Quiet.sfz"),
    "celli": ("VSCO2CE", "CelloEnsSusVib-Quiet.sfz"),
    "violin_trem": ("VSCO2CE", "ViolinEnsTrem.sfz"),
    "cello_trem": ("VSCO2CE", "CelloEnsTrem.sfz"),
    "violin_spic": ("VSCO2CE", "ViolinEnsSpic.sfz"),
    "cello_spic": ("VSCO2CE", "CelloEnsSpic.sfz"),
    "bassoon": ("VSCO2CE", "BassoonSus.sfz"),
    "bassoon_stac": ("VSCO2CE", "BassoonStac.sfz"),
    "clarinet": ("VSCO2CE", "ClarinetSus.sfz"),
    "clarinet_stac": ("VSCO2CE", "ClarinetStac.sfz"),
    "flute": ("VSCO2CE", "FluteSusVib.sfz"),
    "flute_stac": ("VSCO2CE", "FluteStac.sfz"),
    "oboe": ("VSCO2CE", "OboeSusVib.sfz"),
    "horn": ("VSCO2CE", "FHornSus.sfz"),
    "horn_stac": ("VSCO2CE", "FHornStac.sfz"),
    "tuba": ("VSCO2CE", "TubaSus.sfz"),
    "tuba_stac": ("VSCO2CE", "TubaStac.sfz"),
    "harp": ("VSCO2CE", "Harp.sfz", 0.1),                # its samples sit 10 cents flat
    "glock": ("VSCO2CE", "Glockenspiel.sfz", -12),       # mapped an octave below where it sounds
    "marimba": ("VSCO2CE", "Marimba.sfz"),
    "xylo": ("VSCO2CE", "Xylophone.sfz", -12),
    "timpani": ("VSCO2CE", "Timpani.sfz"),
    "timp_roll": ("VSCO2CE", "TimpaniRolls.sfz"),
    "perc": ("VSCO2CE", "GM-StylePerc.sfz"),             # orchestral kit: GM-style keys (PERC below)
    "vibes": ("VCSL", "VCSL-Vibes.sfz"),                 # vibraphone, soft mallets
    "hat": ("VCSL", "VCSL-HiHat.sfz"),
    "shaker": ("VCSL", "VCSL-Shaker.sfz"),
    "block": ("VCSL", "VCSL-Woodblock.sfz"),
    "bongo": ("VCSL", "VCSL-Bongos.sfz"),
}

# keys of the "perc" kit (VSCO2 GM-StylePerc.sfz) and of the VCSL kits (tools/audio/sfz/)
PERC = {"kick": 36, "snare_tap": 37, "snare": 38, "snare_roll": 39, "snare_off": 40, "cym_swell_s": 47,
        "cym_swell_m": 48, "crash": 49, "cym_swell_l": 50, "cymbal": 51, "tamb_shake": 53, "tamb": 54,
        "tamb_roll": 55, "cowbell": 56, "ride": 59, "quinto_tap": 60, "quinto": 61, "conga_tap": 62, "conga": 63,
        "tumba_tap": 64, "tumba": 65, "guiro": 72, "claves": 75, "log_hi": 76, "log_lo": 77, "triangle_m": 78,
        "triangle": 79, "sleigh": 82, "bell_tree": 83}
KIT = {"hat": 42, "hat_open": 46, "hat_loose": 44, "hat_foot": 43,               # VCSL-HiHat.sfz
       "shake": 70, "shake_up": 71, "shake_slap": 72,                             # VCSL-Shaker.sfz
       "block": 76, "block_lo": 77,                                                # VCSL-Woodblock.sfz
       "bongo_hi": 60, "bongo_lo": 61, "bongo_hi_m": 62, "bongo_lo_m": 63}        # VCSL-Bongos.sfz


class Instrument:
    """One SFZ instrument: regions by key and velocity, round robins, region volume and tune."""

    def __init__(self, sfz, root):
        self.root = root
        self.regions = []
        self.rr = {}
        ctl, glob, grp, cur = {}, {}, {}, None
        level = "control"
        for raw in open(sfz, encoding="utf-8", errors="replace"):
            line = raw.split("//")[0].strip()
            if not line:
                continue
            for tag, body in re.findall(r"<(\w+)>([^<]*)", line) or [(None, line)]:
                if tag == "control":
                    level = "control"
                elif tag == "global":
                    level, cur = "global", None
                elif tag == "group":
                    level, grp, cur = "group", {}, None
                elif tag == "region":
                    level = "region"
                    cur = {}
                    self.regions.append((cur, dict(grp)))
                for k, v in re.findall(r"(\w+)=([^=]+?)(?=\s+\w+=|$)", body.strip()):
                    v = v.strip()
                    {"control": ctl, "global": glob, "group": grp}.get(level, cur)[k] = v
        out = []
        for reg, g in self.regions:
            r = dict(glob)
            r.update(g)
            r.update(reg)
            if "sample" not in r:
                continue
            if "key" in r:
                for k in ("lokey", "hikey", "pitch_keycenter"):
                    r.setdefault(k, r["key"])
            path = (ctl.get("default_path", "") + r["sample"]).replace("\\", "/")
            out.append({"lo": int(r.get("lokey", 0)), "hi": int(r.get("hikey", 127)),
                        "key": int(r.get("pitch_keycenter", r.get("lokey", 60))),
                        "lovel": int(r.get("lovel", 0)), "hivel": int(r.get("hivel", 127)),
                        "vol": float(r.get("volume", 0)),
                        "tune": float(r.get("tune", 0)), "file": os.path.join(root, path),
                        "seq": int(r.get("seq_position", 1)), "rand": float(r.get("lorand", 0))})
        self.regions = out
        self.norm = None

    def region(self, m, midi_vel, pick=0):
        hits = [r for r in self.regions if r["lo"] <= m <= r["hi"] and r["lovel"] <= midi_vel <= r["hivel"]]
        if not hits:
            near = min(self.regions, key=lambda r: (abs(r["key"] - m), abs((r["lovel"] + r["hivel"]) / 2 - midi_vel)))
            hits = [r for r in self.regions if r["key"] == near["key"] and r["lovel"] == near["lovel"]] or [near]
        hits.sort(key=lambda r: (r["seq"], r["rand"], r["file"]))
        return hits[pick % len(hits)]

    def render(self, m, dur, vel, release=0.3, pick=0, cap=8.0):
        vel = float(np.clip(vel, 0.02, 1.0))
        r = self.region(int(round(m)), int(np.clip(10 + 117 * vel, 1, 127)), pick)
        x = _load_trimmed(r["file"])
        ratio = 2.0 ** ((m - r["key"]) / 12.0 + r["tune"] / 1200.0)
        total = cap if dur is None else min(cap, dur + release)
        n = int(total * SR) + 1
        idx = np.arange(n) * ratio
        idx = idx[idx < len(x) - 1]
        i0 = idx.astype(np.int64)
        fr = (idx - i0)[:, None]
        y = x[i0] * (1.0 - fr) + x[i0 + 1] * fr
        t = np.arange(len(y)) / SR
        if dur is not None:
            env = np.where(t < dur, 1.0, np.exp(-np.maximum(0.0, t - dur) / max(1e-3, release / 4.0)))
        else:
            env = np.ones(len(y))
        if dur is None:                          # let ring, then damp it gently at the cap
            k = min(len(env) // 4, int(0.25 * SR))
            k = max(k, min(len(env), int(0.01 * SR)))
            env[-k:] *= 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, k))
        else:                                    # never end on a cut (sample end or the cap)
            k = min(len(env), int(0.012 * SR))
            env[-k:] *= np.linspace(1, 0, k)
        k = min(len(env), int(0.0015 * SR))
        env[:k] *= np.linspace(0, 1, k)          # nor start on one (the trimmed head)
        y = y * env[:, None]
        return y * (10 ** (r["vol"] / 20.0)) * (0.25 + 0.75 * vel) * vel


_trim = {}


def _load_trimmed(path):
    """The sample from just before its onset (a few have silence at the head)."""
    if path not in _trim:
        x = _load(path)
        m = np.abs(x).max(axis=1)
        pk = m.max() + 1e-12
        on = int(np.argmax(m > pk * 0.03))
        _trim[path] = x[max(0, on - int(0.003 * SR)):]
    return _trim[path]


_band = {}


def _set_root(folder):
    return os.path.join(SAMPLES, folder)


def instrument(name):
    if name not in _band:
        folder, sfz = BAND[name][:2]
        root = _set_root(folder)
        path = os.path.join(root, sfz)
        if not os.path.exists(path):
            path = os.path.join(OWN_SFZ, sfz)
        if not os.path.exists(path):
            raise FileNotFoundError("%s: no %s (see tools/audio/sampler.py and docs/ASSETS.md)" % (name, sfz))
        ins = Instrument(path, root)
        # level-match: a mid note at vel 0.7 sits at -18 dBFS RMS over its first 300 ms
        mid = sorted(r["key"] for r in ins.regions)[len(ins.regions) // 2]     # (the mapped key)
        ref = ins.render(mid, None if name in ("perc",) else 1.0, 0.7, pick=0)
        k = max(64, min(len(ref), int(0.3 * SR)))
        rms = np.sqrt(np.mean(ref[:k] ** 2)) + 1e-9
        ins.norm = 10 ** (-18 / 20) / rms
        _band[name] = ins
    return _band[name]


def note(name, m, dur, vel=0.6, release=0.3, pick=0, cap=8.0):
    """One note: held dur seconds (None = let the sample ring out), then released."""
    ins = instrument(name)
    shift = BAND[name][2] if len(BAND[name]) > 2 else 0
    return ins.render(m + shift, dur, vel, release, pick, cap) * ins.norm


def hit(name, key, vel=0.7, pick=0, cap=4.0):
    """One percussion hit: `key` is a MIDI key or a PERC / KIT name."""
    if isinstance(key, str):
        key = PERC.get(key, KIT.get(key))
    ins = instrument(name)
    if (name, key) not in _hit_norm:        # each piece of a kit peaks at -6 dBFS at vel 0.7
        ref = ins.render(key, None, 0.7, 0.0, 0, cap)
        _hit_norm[(name, key)] = 0.5 / (np.abs(ref).max() + 1e-9)
    return ins.render(key, None, vel, 0.0, pick, cap) * _hit_norm[(name, key)]


_hit_norm = {}
