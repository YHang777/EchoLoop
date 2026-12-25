"""Small sounds for the newer features (trophies, hats, pings, echo notes, the ready mat, the
results card, the loop choice, the guide and the title's peeking crew), on the score's recorded
upright piano (tools/audio/sampler.py, FreePats "Upright Piano KW", CC0) with a few soft
synthesised touches (a bubble pop, a paper flutter, a swish). Mostly D major like the score;
short, dry, soft attacks, so they stay friendly on repeat.

    python tools/audio/feature_sfx.py           (needs the piano samples, numpy, scipy, ffmpeg)
    python tools/audio/feature_sfx.py --only ping_here,star_lo

Writes assets/audio/sfx/<name>.ogg (or <name>_N.ogg for variations): mono, Ogg q4, at the
one-shots' -20 LUFS short-term level (build.py SFX_TARGET); the mix table in scripts/sfx.gd
sets the real level of each.
"""
import os
import sys
import tempfile

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import dsp  # noqa: E402
from dsp import SR, add, bp, lp, noise, secs  # noqa: E402
import sampler  # noqa: E402

OUT = os.path.abspath(os.path.join(HERE, "..", "..", "assets", "audio", "sfx"))
TARGET = -20.0
_IR = None


def _room():
    global _IR
    if _IR is None:
        _IR = dsp.ir(0.7, 0.006, bright=5500.0, seed_=33)
    return _IR


def buf(sec):
    return np.zeros(int(sec * SR))


def pno(x, m, t, vel=0.4, dur=0.12, release=0.25):
    """One piano note (mono) into x at t seconds."""
    y = sampler.piano(m, dur, vel, release=release).mean(axis=1)
    add(x, y, int(t * SR))


def pop(x, t, f0=520.0, f1=1150.0, dur=0.05, vol=0.22):
    """A soft bubble pop: a rounded sine chirp up, very short."""
    n = int(dur * SR)
    tt = secs(n)
    f = np.geomspace(f0, f1, n)
    y = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.sin(np.pi * np.minimum(tt / dur, 1.0)) ** 1.5 * vol
    add(x, y, int(t * SR))


def boop(x, t, f0=600.0, f1=430.0, dur=0.12, vol=0.25):
    """A tiny round "boop": a sine gliding down with a quick swell and fade."""
    n = int(dur * SR)
    tt = secs(n)
    f = np.geomspace(f0, f1, n)
    env = np.minimum(1.0, tt / 0.012) * np.exp(-tt / (dur * 0.45))
    y = np.sin(2 * np.pi * np.cumsum(f) / SR) * env * vol
    y += np.sin(4 * np.pi * np.cumsum(f) / SR) * env * vol * 0.12    # a touch of the octave: rounder, not a beep
    add(x, y, int(t * SR))


def swish(x, t, dur=0.22, lo=500.0, hi=3500.0, vol=0.12, up=True):
    """Air moving: band-limited noise swept up (or down), faded in and out."""
    n = int(dur * SR)
    c = np.geomspace(lo, hi, n) if up else np.geomspace(hi, lo, n)
    y = dsp.sweep_bp(noise(n), c, 3.0) * np.hanning(n) * vol
    add(x, y, int(t * SR))


def flutter(x, t, dur=0.18, vol=0.1):
    """A card or a paper note settling: soft filtered noise with a few flaps."""
    n = int(dur * SR)
    tt = secs(n)
    flap = 0.55 + 0.45 * np.sin(2 * np.pi * 24.0 * tt) ** 2
    y = bp(noise(n), 900, 4500) * flap * np.hanning(n) * vol
    add(x, y, int(t * SR))


def thump(x, t, f=95.0, dur=0.12, vol=0.35):
    """A soft cushioned thump (stepping on the mat)."""
    n = int(dur * SR)
    tt = secs(n)
    y = np.sin(2 * np.pi * f * tt * (1.0 - 0.25 * tt / dur)) * np.exp(-tt / 0.035) * vol
    y += lp(noise(n), 900) * np.exp(-tt / 0.02) * vol * 0.35
    add(x, y, int(t * SR))


def knock(x, t, vol=0.3):
    """A small wooden knock (a door ping)."""
    n = int(0.06 * SR)
    tt = secs(n)
    y = (np.sin(2 * np.pi * 420 * tt) * 0.6 + np.sin(2 * np.pi * 1130 * tt) * 0.25) * np.exp(-tt / 0.012) * vol
    y += bp(noise(n), 800, 3000) * np.exp(-tt / 0.004) * vol * 0.4
    add(x, y, int(t * SR))


def reverse_swell(x, t, notes, dur=0.6, vol=1.0):
    """A short reversed piano phrase (a tape running back), faded in."""
    n = int(dur * SR)
    y = np.zeros(n + int(0.6 * SR))
    for i, m in enumerate(notes):
        add(y, sampler.piano(m, 0.12, 0.38, release=0.3).mean(axis=1), int(i * dur / max(len(notes), 1) * 0.6 * SR))
    y = dsp.reverb(y, _room(), 0.4).mean(axis=1)[:n]
    y = y[::-1] * np.linspace(0.0, 1.0, n) ** 1.6 * vol
    add(x, y, int(t * SR))


def fin(x, wet=0.12, tail=0.05):
    x = np.asarray(x, dtype=float)
    y = dsp.reverb(x, _room(), wet).mean(axis=1)[:len(x)]
    return dsp.fade(y, 0.0015, tail)


# ------------------------------------------------------------------ the sounds
# name: (render(v) -> mono, variations)

def trophy_new(v):          # a sparkling run up and a soft high chord: something for the shelf
    x = buf(1.6)
    for i, m in enumerate((74, 78, 81, 86)):
        pno(x, m, i * 0.06, 0.34 + 0.03 * i, 0.1)
    for m, vv in ((86, 0.36), (90, 0.32), (93, 0.3), (98, 0.2)):
        pno(x, m, 0.26, vv, 0.6, 0.5)
    pop(x, 0.25, 700, 1500, 0.045, 0.12)
    return fin(x, 0.18, 0.3)


def trophy_card(v):         # the shelf's card slides open: a swish and two notes up a fourth
    x = buf(0.7)
    swish(x, 0.0, 0.18, 700, 3200, 0.07)
    pno(x, 81, 0.07, 0.3, 0.1)
    pno(x, 86, 0.14, 0.3, 0.18, 0.3)
    return fin(x, 0.14, 0.15)


def hat_on(v):              # a hat pops on: a bubble pop and a bright plink
    x = buf(0.55)
    pop(x, 0.0, [520, 580][v % 2], [1150, 1300][v % 2], 0.05, 0.22)
    pno(x, [86, 88][v % 2], 0.04, 0.36, 0.08)
    pno(x, [93, 95][v % 2], 0.09, 0.22, 0.12, 0.3)
    return fin(x, 0.1, 0.12)


def wear_on(v):             # anything else from the wardrobe: a soft fabric swish and a plink
    x = buf(0.5)
    swish(x, 0.0, 0.16, 400, 2400, 0.09)
    pno(x, [79, 81][v % 2], 0.08, 0.32, 0.1)
    pno(x, [86, 88][v % 2], 0.13, 0.22, 0.12, 0.3)
    return fin(x, 0.1, 0.12)


def ping_here(v):           # "Here!": two light notes up
    x = buf(0.45)
    pno(x, 81, 0.0, 0.34, 0.06)
    pno(x, 86, 0.07, 0.32, 0.12)
    return fin(x, 0.1, 0.1)


def ping_guard(v):          # "Guard!": a careful little low-mid pair, the second a step down
    x = buf(0.5)
    pno(x, 69, 0.0, 0.42, 0.07)
    pno(x, 68, 0.11, 0.4, 0.14)
    pno(x, 57, 0.11, 0.24, 0.14)
    return fin(x, 0.1, 0.12)


def ping_loot(v):           # "Loot!": a quick glint of three high notes
    x = buf(0.5)
    for i, m in enumerate((86, 90, 93)):
        pno(x, m, i * 0.04, 0.3, 0.07)
    pop(x, 0.0, 900, 1800, 0.03, 0.08)
    return fin(x, 0.12, 0.12)


def ping_door(v):           # "Door!": knock-knock and a low note
    x = buf(0.45)
    knock(x, 0.0, 0.32)
    knock(x, 0.09, 0.28)
    pno(x, 62, 0.09, 0.32, 0.1)
    return fin(x, 0.1, 0.1)


def note_drop(v):           # an echo note dropped at your feet: a paper flutter and a soft note
    x = buf(0.5)
    flutter(x, 0.0, 0.16, 0.12)
    pno(x, 74, 0.1, 0.3, 0.1)
    pno(x, 81, 0.1, 0.18, 0.1)
    return fin(x, 0.1, 0.12)


def note_bounce(v):         # a note's moment: a little boing, high then a fourth down
    x = buf(0.45)
    pop(x, 0.0, 420, 900, 0.04, 0.1)
    pno(x, 86, 0.02, 0.26, 0.06)
    pno(x, 81, 0.1, 0.24, 0.1)
    return fin(x, 0.12, 0.1)


def echo_warn(v):           # an echo is about to act: one faint high ting with a soft echo
    x = buf(0.9)
    pno(x, 93, 0.0, 0.22, 0.05, 0.4)
    pno(x, 88, 0.0, 0.1, 0.05, 0.4)
    x = dsp.delay(x, 0.11, 0.35, 0.35, 4500)[:len(x)]
    return fin(x, 0.22, 0.3)


def ready_step(v):          # stepping onto the ready mat: a cushioned thump and a soft note
    x = buf(0.4)
    thump(x, 0.0, 92.0, 0.12, 0.3)
    pno(x, 74, 0.02, 0.3, 0.1)
    return fin(x, 0.08, 0.1)


def ready_on(v):            # ready (the tick): bright notes up a fifth and an octave
    x = buf(0.6)
    pno(x, 74, 0.0, 0.34, 0.07)
    pno(x, 81, 0.06, 0.36, 0.08)
    pno(x, 86, 0.12, 0.34, 0.2, 0.3)
    return fin(x, 0.12, 0.15)


def count_beep(v):          # the 3-2-1 countdown: one round note (pitched per beat in sfx.gd)
    x = buf(0.4)
    pno(x, 81, 0.0, 0.4, 0.1)
    pno(x, 69, 0.0, 0.2, 0.1)
    return fin(x, 0.08, 0.12)


def ready_go(v):            # "Go!": a rolled D major chord into a high sparkle and a pop
    x = buf(1.1)
    for i, m in enumerate((62, 69, 74, 78, 81, 86)):
        pno(x, m, i * 0.025, 0.4 if m > 70 else 0.34, 0.35, 0.4)
    pno(x, 90, 0.16, 0.28, 0.3, 0.4)
    pno(x, 93, 0.2, 0.24, 0.3, 0.4)
    pop(x, 0.0, 500, 1300, 0.05, 0.14)
    return fin(x, 0.14, 0.25)


def _star(m):
    x = buf(0.7)
    pop(x, 0.0, 650, 1400, 0.04, 0.12)
    pno(x, m, 0.0, 0.38, 0.12, 0.3)
    pno(x, m + 12, 0.02, 0.2, 0.12, 0.3)
    return fin(x, 0.14, 0.2)


def star_lo(v):             # the first star pops in ...
    return _star(81)


def star_mid(v):            # ... the second a step higher ...
    return _star(85)


def star_hi(v):             # ... the third the top of the chord
    return _star(88)


def record_new(v):          # "New record!": a quick run up, a bright chord and a high answer
    x = buf(1.4)
    for i, m in enumerate((74, 76, 78, 81, 83, 86)):
        pno(x, m, i * 0.04, 0.3 + 0.02 * i, 0.07)
    for m, vv in ((86, 0.38), (90, 0.34), (93, 0.32)):
        pno(x, m, 0.26, vv, 0.4, 0.4)
    pno(x, 98, 0.42, 0.22, 0.2, 0.4)
    return fin(x, 0.16, 0.3)


def loot_tick(v):           # "+$250": a small cash-register glint, two quick high notes
    m = [93, 95, 91][v % 3]
    x = buf(0.35)
    pno(x, m, 0.0, 0.28, 0.05)
    pno(x, m + 5, 0.05, 0.24, 0.08)
    return fin(x, 0.1, 0.1)


def rewind_whoosh(v):       # Rewind replay: a short reversed piano phrase and a falling swish
    x = buf(0.85)
    reverse_swell(x, 0.0, (86, 81, 78, 74, 69), 0.6, 1.0)
    swish(x, 0.25, 0.45, 300, 3000, 0.08, up=False)
    pno(x, 62, 0.58, 0.28, 0.15, 0.3)
    return fin(x, 0.14, 0.15)


def start_swish(v):          # Start: a light swish up into one note (the GO sting follows)
    x = buf(0.45)
    swish(x, 0.0, 0.16, 600, 3800, 0.08)
    pno(x, 86, 0.11, 0.3, 0.12, 0.25)
    return fin(x, 0.1, 0.1)


def choice_tick(v):         # the 3 s auto-start: a soft, short high tick
    x = buf(0.22)
    pno(x, 93, 0.0, 0.18, 0.03, 0.12)
    knock(x, 0.0, 0.08)
    return fin(x, 0.06, 0.06)


def guide_step(v):          # a guide step done: two notes up a fifth and a faint sparkle
    x = buf(0.8)
    pno(x, 81, 0.0, 0.32, 0.08)
    pno(x, 88, 0.08, 0.32, 0.25, 0.35)
    pno(x, 93, 0.14, 0.14, 0.2, 0.35)
    return fin(x, 0.14, 0.2)


def guide_skip(v):          # skip the guide: two gentle notes down
    x = buf(0.5)
    pno(x, 81, 0.0, 0.28, 0.07)
    pno(x, 74, 0.08, 0.26, 0.14, 0.3)
    return fin(x, 0.1, 0.12)


def peek_boop(v):           # a crewmate waves at the menu: a tiny boop and a whisper of piano
    x = buf(0.35)
    boop(x, 0.0, [620, 700, 560][v % 3], [440, 500, 400][v % 3], 0.12, 0.22)
    pno(x, [86, 88, 84][v % 3], 0.02, 0.12, 0.05, 0.2)
    return fin(x, 0.08, 0.1)


BANK = {
    "trophy_new": (trophy_new, 1), "trophy_card": (trophy_card, 1),
    "hat_on": (hat_on, 2), "wear_on": (wear_on, 2),
    "ping_here": (ping_here, 1), "ping_guard": (ping_guard, 1), "ping_loot": (ping_loot, 1), "ping_door": (ping_door, 1),
    "note_drop": (note_drop, 1), "note_bounce": (note_bounce, 1), "echo_warn": (echo_warn, 1),
    "ready_step": (ready_step, 1), "ready_on": (ready_on, 1), "count_beep": (count_beep, 1), "ready_go": (ready_go, 1),
    "star_lo": (star_lo, 1), "star_mid": (star_mid, 1), "star_hi": (star_hi, 1), "record_new": (record_new, 1),
    "loot_tick": (loot_tick, 3),
    "rewind_whoosh": (rewind_whoosh, 1), "start_swish": (start_swish, 1), "choice_tick": (choice_tick, 1),
    "guide_step": (guide_step, 1), "guide_skip": (guide_skip, 1),
    "peek_boop": (peek_boop, 3),
}


def main():
    only = None
    if "--only" in sys.argv:
        only = set(sys.argv[sys.argv.index("--only") + 1].split(","))
    tmp = tempfile.mkdtemp(prefix="echoloop_feature_")
    for name, (fn, nv) in BANK.items():
        if only and name not in only:
            continue
        for v in range(nv):
            dsp.seed(1000 + v)
            x = dsp.normalise(fn(v), TARGET, short=True, ceiling=-1.0)
            p = os.path.join(OUT, ("%s.ogg" % name) if nv == 1 else ("%s_%d.ogg" % (name, v + 1)))
            dsp.write_ogg(p, x, tmp, q=4)
            print("wrote %-28s %.2f s  %5.1f KB" % (os.path.basename(p), len(x) / SR, os.path.getsize(p) / 1024))


if __name__ == "__main__":
    main()
