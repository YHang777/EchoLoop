"""Sound effects played on the score's recorded CC0 instruments (tools/audio/sampler.py).

The interface, the "good thing / bad thing" feedback, the alarm and the story intro's musical
hits used to be synthesised (sine / triangle / square tones, a reson bell, saw chords), which
sat oddly next to the recorded score. These versions keep each sound's role, timing and
length but play it on marimba, vibraphone, glockenspiel, xylophone, woodblock, harp, piano,
strings and orchestral percussion. Footsteps, impacts, voices and machine foley stay in sfx.py.

    BANK[name] = (render(v) -> mono float array at SR, variations)   one-shots, as sfx.BANK
    INTRO[name] = render() -> mono                                    the story intro's hits

build.py renders BANK in place of sfx.BANK / interactive.FX entries of the same name (same file
names, same -20 LUFS short-term level; the mix table in sfx.gd still sets the real level).
"""
import numpy as np

import sampler
import sfx as S
from dsp import SR, add, bp, delay, fade, lp, noise, reverb, secs

burst = S.burst


def _m(x):
    return x.mean(axis=1) if x.ndim == 2 else x


def buf(sec):
    return np.zeros(int(sec * SR))


def put(x, inst, m, t, vel=0.5, dur=None, cap=1.0, release=0.2):
    """One recorded note (dur None = let it ring to the cap) into mono x at t seconds."""
    add(x, _m(sampler.note(inst, m, dur, vel, release, pick=int(t * 1000) + m, cap=cap)), int(t * SR))


def tap(x, piece, t, vel=0.5, inst=None, cap=1.0):
    inst = inst or {"b": "block", "h": "hat", "s": "shaker"}.get(piece[0], "perc")
    add(x, _m(sampler.hit(inst, piece, vel, pick=int(t * 1000), cap=cap)), int(t * SR))


def _fin(x, wet=0.1):
    return S._mono_rev(fade(np.asarray(x, dtype=float), 0.0005, 0.01), wet)


# ------------------------------------------------------------------ interface

def ui(kind, v):
    if kind == "move":                                     # a soft marimba step, four pitches
        x = buf(0.4)
        put(x, "marimba", [81, 83, 84, 86][v % 4], 0, 0.42, cap=0.35)
    elif kind == "select":                                 # marimba and a glock fifth above
        m = [79, 81, 83][v % 3]
        x = buf(0.6)
        put(x, "marimba", m, 0, 0.5, cap=0.45)
        put(x, "glock", m + 7 + 12, 0.05, 0.28, cap=0.5)
    elif kind == "back":                                   # two marimba notes down
        x = buf(0.5)
        put(x, "marimba", 81 + v, 0, 0.42, cap=0.3)
        put(x, "marimba", 76 + v, 0.06, 0.42, cap=0.4)
    elif kind == "tab":                                    # a woodblock tick and a tiny marimba
        x = buf(0.3)
        tap(x, "block", 0, 0.3)
        put(x, "marimba", 88 + v, 0.03, 0.3, cap=0.25)
    elif kind == "error":                                  # two low marimba bonks, the second lower
        x = buf(0.5)
        put(x, "marimba", 55 + v, 0, 0.55, cap=0.25)
        put(x, "marimba", 54 + v, 0.11, 0.55, cap=0.3)
    elif kind == "confirm":                                # a vibes arpeggio up
        x = buf(0.8)
        for k, m in enumerate((76, 81, 88)):
            put(x, "vibes", m + v, k * 0.06, 0.45, cap=0.6)
    elif kind == "toggle":                                 # on: a high block; off: the low block
        x = buf(0.25)
        tap(x, "block" if v == 0 else "block_lo", 0, 0.45)
    elif kind == "locked":                                 # three quick, muffled low blocks
        x = buf(0.35)
        for k in range(3):
            tap(x, "block_lo", k * 0.055, 0.32 - 0.04 * k)
    elif kind == "toast":                                  # vibes and a glock answer
        x = buf(0.9)
        put(x, "vibes", 88, 0, 0.4, cap=0.8)
        put(x, "glock", 93, 0.09, 0.3, cap=0.8)
    elif kind == "tick":                                   # a tiny high marimba
        x = buf(0.15)
        put(x, "marimba", 93 + v, 0, 0.32, cap=0.12)
    elif kind == "open":                                   # a soft swish and two marimba notes up
        x = buf(0.5)
        add(x, burst(0.3, 600, 4000, 0.07, 0.15, a=0.05), 0)
        put(x, "marimba", 72, 0.05, 0.42, cap=0.3)
        put(x, "marimba", 79, 0.1, 0.42, cap=0.35)
    else:
        raise KeyError(kind)
    return _fin(x)


def ix(kind, v):
    """The interactive layer's interface and feedback sounds (interactive.FX names)."""
    if kind == "ui_hover":
        x = buf(0.12)
        put(x, "marimba", 93 + v, 0, 0.22, cap=0.08)
    elif kind == "ui_on":
        x = buf(0.3)
        tap(x, "block", 0, 0.35)
        put(x, "marimba", 83, 0, 0.36, cap=0.15)
        put(x, "marimba", 88, 0.05, 0.36, cap=0.18)
    elif kind == "ui_off":
        x = buf(0.3)
        tap(x, "block_lo", 0, 0.35)
        put(x, "marimba", 88, 0, 0.34, cap=0.15)
        put(x, "marimba", 81, 0.05, 0.34, cap=0.18)
    elif kind == "ui_count":                               # the payout counter rolling
        x = buf(0.12)
        put(x, "glock", 96 + v, 0, 0.22, cap=0.1)
    elif kind == "ui_count_end":                           # it lands: a glock ding and a tambourine
        x = buf(1.0)
        tap(x, "tamb", 0, 0.3)
        put(x, "glock", 100, 0.03, 0.45, cap=0.9)
        put(x, "glock", 103, 0.1, 0.35, cap=0.85)
    elif kind == "wheel_open":
        x = buf(0.4)
        n = int(0.2 * SR)
        add(x, S.sweep_bp(noise(n), np.geomspace(600, 2400, n), 6) * np.hanning(n) * 0.25, 0)
        put(x, "marimba", 84, 0.12, 0.38, cap=0.25)
    elif kind == "wheel_tick":
        x = buf(0.12)
        put(x, "marimba", [86, 88, 90, 91][v % 4], 0, 0.34, cap=0.08)
    elif kind == "hold_done":                              # the hold resolves: vibes up a fifth, a latch
        x = buf(0.8)
        add(x, burst(0.04, 1200, 6000, 0.005, 0.15), 0)
        put(x, "vibes", 81, 0, 0.45, cap=0.6)
        put(x, "vibes", 88, 0.07, 0.45, cap=0.65)
    elif kind == "gadget_ready":                           # ready: a bright glock double
        x = buf(0.55)
        put(x, "glock", 91, 0, 0.4, cap=0.4)
        put(x, "glock", 96, 0.08, 0.38, cap=0.45)
    elif kind == "ui_buzz":                                # locked: two dull low marimba bonks, close
        x = buf(0.3)
        put(x, "marimba", 50, 0, 0.5, cap=0.15)
        put(x, "marimba", 49, 0.07, 0.45, cap=0.18)
        tap(x, "block_lo", 0, 0.25)
    elif kind == "hold_cancel":                            # let go early: two soft marimba notes falling
        x = buf(0.4)
        put(x, "marimba", 76, 0, 0.36, cap=0.18)
        put(x, "marimba", 71, 0.08, 0.32, cap=0.25)
    elif kind == "clock_tick":                             # the last ten seconds: a woodblock clock
        x = buf(0.12)
        tap(x, "block", 0, 0.5)
    elif kind == "clock_tock":
        x = buf(0.14)
        tap(x, "block_lo", 0, 0.5)
    else:
        raise KeyError(kind)
    return _fin(x, 0.08)


# ------------------------------------------------------------------ world feedback

def _warp(x, depth=0.03, rate=7.0):
    """A gentle pitch wobble (time-varying read): the loop wavering."""
    n = len(x)
    t = secs(n)
    pos = np.arange(n) + depth * SR / (2 * np.pi * rate) * np.sin(2 * np.pi * rate * t)
    pos = np.clip(pos, 0, n - 1)
    return np.interp(pos, np.arange(n), x)


def world(kind, v):
    r = S.R(v, 2)
    j = lambda a=0.05: 1 + r.uniform(-a, a)
    if kind == "code_ok":                                  # three marimba notes up, the bolt slides
        x = buf(0.7)
        for k, m in enumerate((86, 91, 96)):
            put(x, "marimba", m, k * 0.08, 0.45, cap=0.35)
        add(x, burst(0.1, 300, 2000, 0.02, 0.4), int(0.28 * SR))
    elif kind == "code_bad":                               # a gentle, falling bassoon "uh-oh"
        x = code_bad(CODE_BAD_PICK)
    elif kind == "beep":                                   # a device's soft confirm
        x = buf(0.25)
        put(x, "glock", 93, 0, 0.3, cap=0.18)
    elif kind == "alarm":                                  # urgent: xylophone and glock ringing, a snare roll
        x = buf(2.4)
        k = 0
        while k * 0.09 < 2.25:
            put(x, "xylo", 86 if k % 2 == 0 else 81, k * 0.09, 0.62 if k % 4 == 0 else 0.5, cap=0.3)
            if k % 4 == 0:
                put(x, "glock", 98, k * 0.09, 0.5, cap=0.35)
            k += 1
        tap(x, "snare_roll", 0, 0.32, cap=2.3)
        x *= np.minimum(1, secs(len(x)) / 0.01) * np.minimum(1, (2.4 - secs(len(x))) / 0.2)
    elif kind == "ping":                                   # a glock ping and its fifth
        m = [88, 83, 91][v % 3]
        x = buf(0.7)
        put(x, "glock", m, 0, 0.45, cap=0.6)
        put(x, "glock", m + 7, 0.07, 0.2, cap=0.5)
    elif kind == "paradox":                                # an echo caught: a vibes chord wavers
        x = buf(1.2)
        put(x, "vibes", 69, 0, 0.5, cap=1.1)
        put(x, "vibes", 76, 0, 0.4, cap=1.1)
        x = _warp(x, 0.05, 7.0) * np.exp(-secs(len(x)) / 0.6)
        x = delay(x, 0.09, 0.5, 0.5, 4000)
    elif kind == "echo_spawn":                             # the echoes arrive: harp and glock, echoed
        x = buf(1.3)
        for k, m in enumerate((81, 85, 88, 93)):
            put(x, "harp", m, k * 0.05, 0.4, cap=1.0)
            put(x, "glock", m + 12, k * 0.05, 0.16, cap=0.8)
        x = delay(x, 0.12, 0.45, 0.5, 5000)
    elif kind == "relay_ok":
        x = buf(0.55)
        for k, m in enumerate((79, 83, 88)):
            put(x, "marimba", m, k * 0.08, 0.45, cap=0.3)
    elif kind == "relay_fail":                             # a low marimba falling away
        x = buf(0.5)
        add(x, burst(0.4, 300, 2000, 0.04, 0.3), 0)
        put(x, "marimba", 64, 0, 0.5, cap=0.2)
        put(x, "marimba", 57, 0.12, 0.5, cap=0.3)
    elif kind == "ring":                                   # a small bell: click and a glock note
        x = buf(0.35)
        add(x, burst(0.03, 2000, 8000, 0.003, 0.5), 0)
        put(x, "glock", [84, 86, 88][v % 3], 0.005, 0.32, cap=0.3)
    elif kind == "grab":                                   # loot: a lift and a two-note glock glint
        x = buf(0.55)
        add(x, burst(0.12, 800, 5000, 0.04, 0.3, a=0.02), 0)
        put(x, "glock", [91, 93, 96, 95][v % 4], 0.05, 0.4, cap=0.45)
        put(x, "glock", [96, 98, 100, 100][v % 4], 0.11, 0.25, cap=0.4)
    elif kind == "unlock":                                 # two latch clicks and a glock
        x = buf(0.65)
        add(x, burst(0.05, 1500, 7000, 0.006, 0.6), 0)
        add(x, burst(0.06, 800, 5000, 0.01, 0.7), int(0.07 * SR))
        put(x, "glock", 88, 0.12, 0.32, cap=0.5)
    elif kind == "palm":                                   # a scan sweep, then a glock
        n = int(0.6 * SR)
        x = bp(noise(n), 1500, 5000) * np.hanning(n) * 0.12
        put(x, "glock", 93, 0.1, 0.35, cap=0.5)
    elif kind == "chute":
        x = buf(0.75)
        add(x, S.sweep_bp(noise(int(0.25 * SR)), np.geomspace(1500, 400, int(0.25 * SR)), 3) * 0.2, 0)
        add(x, burst(0.2, 100, 1500, 0.03, 0.7), int(0.25 * SR))
        put(x, "glock", 91, 0.27, 0.35, cap=0.45)
    elif kind == "scale_tip":
        x = buf(1.0)
        add(x, burst(0.4, 100, 3000, 0.05, 0.8), 0)
        put(x, "glock", 89, 0.08, 0.4, cap=0.85)
    elif kind == "drone_beep":                             # the drone's two-note call, on xylophone
        x = buf(0.35)
        put(x, "xylo", 86, 0, 0.36, cap=0.12)
        put(x, "xylo", 81, 0.14, 0.36, cap=0.15)
    elif kind == "jam":                                    # jammer: static and four high xylo blips
        n = int(0.8 * SR)
        x = bp(noise(n), 600, 5000) * 0.15 * np.hanning(n)
        for k in range(4):
            put(x, "xylo", 95, k * 0.17, 0.3, cap=0.08)
    elif kind == "radio_on":                               # a tiny tune from the transistor radio, lo-fi
        x = buf(1.6)
        for k, m in enumerate([74, 77, 81, 79, 77, 74, 72, 74]):
            put(x, "vibes", m, 0.1 + k * 0.16, 0.55, cap=0.45)
            if k % 2 == 0:
                put(x, "bass", [38, 41, 45, 43][k // 2], 0.1 + k * 0.16, 0.7, cap=0.4)
        x = S.sat(bp(x, 300, 3500) * 2, 1.5) * 0.4 + bp(noise(len(x)), 2000, 6000) * 0.01
        add(x, burst(0.1, 1000, 6000, 0.05, 0.25), 0)
    else:
        raise KeyError(kind)
    return _fin(x)


CODE_BAD_PICK = 1
# (first note, second note, held s each, gap s, velocity): soft legato bassoon, a fade-in on each note
CODE_BAD = {1: (50, 46, 0.11, 0.16, 0.38),        # D3 down to Bb2, a major third: the plain "uh-oh"
            2: (48, 43, 0.10, 0.15, 0.36),        # C3 down to G2, a fourth: lower and rounder
            3: (46, 45, 0.12, 0.17, 0.4)}         # Bb2 to A2, the old half-step, just softened


def code_bad(pick):
    a, b, held, gap, vel = CODE_BAD[pick]
    x = buf(0.5)
    for t, m, v in ((0.0, a, vel), (gap, b, vel * 0.85)):
        y = _m(sampler.note("bassoon", m, held, v, 0.12, pick=m, cap=0.3))
        k = int(0.025 * SR)                               # a 25 ms swell instead of the tongued attack
        y[:k] *= np.linspace(0, 1, k) ** 1.5
        add(x, y, int(t * SR))
    return x


def keytone(d):
    """Keypad keys: a marimba double-stop per digit (D major pentatonic) and the button press."""
    pent = [74, 76, 78, 81, 83, 86, 88, 90, 93, 95]
    x = buf(0.2)
    put(x, "marimba", pent[d], 0, 0.36, cap=0.15)
    put(x, "marimba", pent[d] + 7 if pent[d] + 7 <= 96 else pent[d] - 5, 0, 0.26, cap=0.15)
    add(x, burst(0.11, 1000, 5000, 0.004, 0.35), 0)
    return _fin(x, 0.06)


BANK = {}
for _k, _n in {"move": 4, "select": 3, "back": 2, "tab": 3, "error": 2, "confirm": 2, "toggle": 2, "locked": 2,
               "toast": 2, "tick": 3, "open": 2}.items():
    BANK["ui_" + _k] = (lambda v, k=_k: ui(k, v), _n)
for _k, _n in {"ui_hover": 3, "ui_on": 1, "ui_off": 1, "ui_count": 3, "ui_count_end": 1, "wheel_open": 1,
               "wheel_tick": 4, "hold_done": 1, "gadget_ready": 1, "clock_tick": 1, "clock_tock": 1,
               "ui_buzz": 1, "hold_cancel": 1}.items():
    BANK[_k] = (lambda v, k=_k: ix(k, v), _n)
for _k, _n in {"code_ok": 1, "code_bad": 1, "beep": 1, "alarm": 1, "ping": 3, "paradox": 1, "echo_spawn": 1,
               "relay_ok": 1, "relay_fail": 1, "ring": 3, "grab": 4, "unlock": 3, "palm": 1, "chute": 2,
               "scale_tip": 1, "drone_beep": 2, "jam": 1, "radio_on": 1}.items():
    BANK[_k] = (lambda v, k=_k: world(k, v), _n)
for _d in range(10):
    BANK["key_%d" % _d] = (lambda v, d=_d: keytone(d), 1)


# ------------------------------------------------------------------ the story intro's hits

def intro(kind):
    if kind == "stinger":                                  # freeze frame: a low piano chord, timpani, pizz
        x = buf(1.6)
        for m, vv in ((45, 0.55), (57, 0.5), (60, 0.45), (64, 0.45)):
            add(x, _m(sampler.piano(m, 1.0, vv, release=0.4)) * 1.0, 0)
        put(x, "timpani", 45, 0, 0.6, cap=1.5)
        put(x, "cello_pizz", 33, 0, 0.6, cap=1.0)
    elif kind == "shimmer":                                # an echo appears: a rolled glock and vibes chord
        x = buf(2.4)
        for i, m in enumerate((81, 85, 88, 93)):
            put(x, "vibes", m - 12, i * 0.09, 0.4, cap=2.2)
            put(x, "glock", m + 12, i * 0.09, 0.22, cap=2.0)
    elif kind == "boom":                                   # the title hit: timpani, bass drum, low strings, a vibes A
        x = buf(3.2)
        put(x, "timpani", 45, 0, 0.85, cap=3.0)
        tap(x, "kick", 0, 0.7, cap=3.0)
        put(x, "bass", 33, 0, 0.8, cap=3.0)
        put(x, "celli", 45, 0, 0.5, dur=2.4, release=0.6, cap=3.1)
        for m in (69, 73, 76, 81):
            put(x, "vibes", m, 0.02, 0.4, cap=3.0)
    elif kind == "clamp":                                  # the device clamps on: a click and vibes rising
        x = buf(1.5)
        add(x, burst(0.03, 1500, 7000, 0.004, 0.2), 0)
        for i, m in enumerate((76, 83, 88)):
            put(x, "vibes", m, 0.08 + i * 0.08, 0.42, cap=1.3)
    elif kind == "rewind_long":                            # the tape runs back: a reversed piano swell
        n = int(2.6 * SR)
        x = np.zeros(n)
        for i, m in enumerate((81, 76, 72, 69, 64, 60, 57, 45)):
            add(x, _m(sampler.piano(m, 0.3, 0.45, release=0.6)), int(i * 0.12 * SR))
        x = reverb(x, S.room(), 0.6).mean(axis=1)[:n]
        x = x[::-1] * np.linspace(0.2, 1.0, n) ** 1.5
        sw = _m(sampler.hit("perc", "cym_swell_s", 0.35))[:n]
        add(x, sw * 0.5, n - len(sw))
    else:
        raise KeyError(kind)
    return _fin(x, 0.12)


INTRO = {k: (lambda k=k: intro(k)) for k in ("stinger", "shimmer", "boom", "clamp", "rewind_long")}
# a little quieter than the -20 LUFS of the other one-shots (dB offset)
LEVEL = {"code_bad": -2.0}

# short-term loudness of the synth versions they replace, so the film's mix table still holds
INTRO_LEVEL = {"stinger": -16.0, "shimmer": -20.3, "boom": -5.5, "clamp": -12.8, "rewind_long": -15.6}
