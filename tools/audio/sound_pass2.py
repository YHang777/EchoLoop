"""Sound pass 2 (docs/AUDIO.md "Sound pass 2"): guard voice barks, floor footsteps for guards,
paws and the crew's gaits, per-heist ambience one-shots and the city-night bed, loot sparkle
and ka-ching, gadget sounds and the echo whoosh. All synthesised here (numpy / scipy, reusing
tools/audio/sfx.py's voice and footstep models); nothing downloaded. Deterministic (fixed seeds).

    python tools/audio/sound_pass2.py            (needs numpy, scipy, ffmpeg with libvorbis)
    python tools/audio/sound_pass2.py --only bark_hey,dog_alert

Writes assets/audio/sfx/<name>_N.ogg (mono, Ogg q3, one-shots at -20 LUFS short-term like
build.py; Sfx.EVENTS sets the real level) and assets/audio/amb/amb_city.ogg (stereo, a seamless
loop at -24 LUFS; it ships in the browser's heist music pack). Then decodes every written file
again with ffmpeg and writes assets/audio/sound_pass2_report.json: length, peak and RMS (dBFS)
of what actually ships, which tests/sound_pass2_test.gd checks (no silent or clipping file).
"""
import json
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import dsp  # noqa: E402
from dsp import SR, add, bp, hp, ir, lp, noise, pink, brown, reverb, saw, secs, sine, tri  # noqa: E402
import sfx as S  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "assets", "audio")
SFX_TARGET = -20.0
LOOP_TARGET = -24.0
Q = 3


def R(name, v):
    return np.random.default_rng(abs(hash_s(name)) % 100000 + v * 977)


def hash_s(s):
    h = 5381
    for ch in s:
        h = (h * 33 + ord(ch)) & 0xFFFFFFFF
    return h


def buf(sec):
    return np.zeros(int(sec * SR))


def env(n, a=0.01, r=0.05):
    e = np.ones(n)
    ka = max(1, int(a * SR))
    kr = max(1, int(r * SR))
    e[:ka] = np.linspace(0, 1, ka)
    e[-kr:] *= np.linspace(1, 0, kr)
    return e


def far(x, lp_hz=1800.0, wet=0.9, room=2.4, seed_=61):
    """Something heard from outside / far away: dull and roomy, a tail that fades out."""
    y = lp(x, lp_hz)
    y = reverb(y, ir(room, 0.04, 2500, seed_=seed_), wet)
    y = y.mean(axis=1) if y.ndim == 2 else y
    return dsp.fade(y, 0.01, 0.4)


# ------------------------------------------------------------------ guard voices ("guard" set)

GP = 170.0     # the round night guard's voice (sfx.guard)


def bark(key, v):
    r = R(key, v)
    p = GP * r.uniform(0.92, 1.1)
    V = "aeouo"
    if key == "idle":
        if v % 2 == 0:      # a little hum to himself, mouth shut
            notes = [1.0, 1.125, 1.26, 1.125, 1.0][: 3 + v % 3]
            s = [("m", r.uniform(0.16, 0.24), p * k, p * k * 1.01, "") for k in notes]
            return S.voice(s, 1.0, breath=0.02, v=v) * 0.8
        # a whistled tune: a pure tone with vibrato and little slides
        n_notes = 4
        x = buf(1.3)
        t0 = 0.02
        for i in range(n_notes):
            f0 = 1046.5 * [1.0, 1.26, 1.5, 1.335, 1.12, 1.0][(i + v) % 6] * r.uniform(0.98, 1.02)
            d = r.uniform(0.14, 0.26)
            n = int(d * SR)
            t = secs(n)
            f = f0 * (1 + 0.012 * np.sin(2 * np.pi * 5.5 * t)) * np.geomspace(0.96, 1.0, n)
            y = sine(f, n) * env(n, 0.02, 0.05) * 0.35 + bp(noise(n), f0 * 0.8, f0 * 1.3) * 0.02
            add(x, y, int(t0 * SR))
            t0 += d + 0.03
        return S._mono_rev(x[: int((t0 + 0.1) * SR)], 0.15)
    if key == "sus":         # "Hm?"
        s = [("m", 0.13, p, p * 0.97, ""), ("e" if v % 2 else "u", 0.2, p * 0.98, p * r.uniform(1.5, 1.7), "h")]
        return S.voice(s, 1.0, breath=0.04, rough=0.08, v=v) * 0.9
    if key == "hey":         # "Hey!": up high and falling, a little rough
        s = [("e", 0.18, p * 1.6, p * 1.95, "h"), ("y", 0.1, p * 1.9, p * 1.45, "")]
        return S.voice(s, 1.0, breath=0.05, rough=0.18, v=v + 3)
    if key == "search":      # a low mutter to himself
        s = []
        for i in range(r.integers(4, 7)):
            s.append((V[r.integers(5)] if i % 2 else "m", r.uniform(0.06, 0.12), p * r.uniform(0.82, 1.0),
                      p * r.uniform(0.78, 0.96), "" if i % 3 else "pkw"[r.integers(3)]))
        return S.voice(s, 1.0, breath=0.06, rough=0.05, v=v) * 0.75
    if key == "giveup":      # a long sigh: breath out, a falling "hhoh"
        n = int(0.75 * SR)
        t = secs(n)
        br = dsp.sweep_bp(noise(n), np.geomspace(1500, 500, n), 1.5) * np.sin(np.pi * t / 0.75) ** 1.3 * 0.25
        vo = S.voice([("o", 0.42, p * 1.15, p * 0.72, "h")], 1.0, breath=0.12, v=v)
        x = buf(1.0)
        add(x, br, 0)
        add(x, vo * 0.7, int(0.1 * SR))
        return x
    if key == "gotcha":      # "Ha-HA!": spotting a cuffed crewmate, pleased with himself
        s = [("a", 0.1, p * 1.25, p * 1.35, "h"), ("a", 0.2, p * 1.6, p * 1.85, "h")]
        if v % 2:
            s = [("o", 0.09, p * 1.2, p * 1.3, "k"), ("a", 0.09, p * 1.35, p * 1.4, "t"), ("a", 0.2, p * 1.7, p * 1.5, "")]
        return S.voice(s, 1.0, breath=0.04, rough=0.12, v=v)
    if key == "talk":        # two guards nattering (question / answer contours)
        q = v % 2 == 0
        s = []
        cnt = int(r.integers(4, 7))
        for i in range(cnt):
            k = (1 + 0.35 * i / cnt) if q else (1.25 - 0.3 * i / cnt)
            s.append((V[r.integers(5)], r.uniform(0.07, 0.13), p * k * r.uniform(0.95, 1.05), p * k * r.uniform(0.92, 1.08),
                      "" if i % 2 else "pkwh"[r.integers(4)]))
        return S.voice(s, 1.0, breath=0.04, rough=0.08, v=v) * 0.85
    raise KeyError(key)


# ------------------------------------------------------------------ the pups ("dog" set)

def woof(f0, f1, dur, rough=0.3, br=0.15, v=0):
    n = int(dur * SR)
    t = secs(n)
    f = np.geomspace(f0, f1, n)
    src = saw(f, n) * 0.6 + sine(f, n) * 0.4
    src *= 1 + rough * np.sin(2 * np.pi * f * 0.5 * t)
    src += noise(n) * br
    x = S.reson(src, 700, 5) + S.reson(src, 1300, 8) * 0.5 + S.reson(src, 2600, 12) * 0.2
    e = np.minimum(1, t / 0.008) * np.exp(-t / (dur * 0.5))
    return x * e


def dog(key, v):
    r = R("dog" + key, v)
    p = 1.0 * r.uniform(0.94, 1.08)
    x = buf(1.0)
    if key == "idle":         # happy panting
        for i in range(5):
            k = int(0.09 * SR)
            y = bp(noise(k), 700, 3200) * np.sin(np.pi * np.linspace(0, 1, k)) ** 2 * (0.3 if i % 2 == 0 else 0.18)
            add(x, y, int(i * 0.13 * SR))
        x = x[: int(0.75 * SR)]
    elif key == "sus":        # "Wuf?"
        add(x, woof(420 * p, 560 * p, 0.17, v=v), 0)
        x = x[: int(0.4 * SR)]
    elif key == "hey":        # "Arf! Arf!"
        add(x, woof(620 * p, 430 * p, 0.12, 0.4, v=v), 0)
        add(x, woof(660 * p, 450 * p, 0.12, 0.4, v=v), int(0.19 * SR))
        x = x[: int(0.5 * SR)]
    elif key == "giveup":     # a little whine
        n = int(0.55 * SR)
        t = secs(n)
        f = 900 * p * np.geomspace(1.25, 0.8, n) * (1 + 0.02 * np.sin(2 * np.pi * 7 * t))
        y = sine(f, n) * 0.5 + sine(f * 2, n) * 0.12
        x = lp(y, 2500) * np.sin(np.pi * t / 0.55) ** 1.2 * 0.6
    elif key == "gotcha":     # yip yip yip!
        for i in range(3):
            add(x, woof(900 * p * (1 + 0.08 * i), 700 * p, 0.07, 0.2, 0.08, v=v), int(i * 0.11 * SR))
        x = x[: int(0.45 * SR)]
    return S._mono_rev(x, 0.1)


# ------------------------------------------------------------------ the lamp drone ("bot" set)

def blip(f0, f1, dur, vol=0.35):
    n = int(dur * SR)
    t = secs(n)
    f = np.geomspace(f0, f1, n)
    y = (sine(f, n) * 0.8 + tri(f, n) * 0.2) * np.minimum(1, t / 0.004) * np.exp(-t / (dur * 0.6))
    return y * vol


def bot(key, v):
    r = R("bot" + key, v)
    p = r.uniform(0.96, 1.05)
    x = buf(0.8)
    if key == "idle":
        add(x, blip(1200 * p, 1250 * p, 0.07), 0)
        add(x, blip(1500 * p, 1480 * p, 0.09), int(0.1 * SR))
    elif key == "sus":        # "bwee?"
        add(x, blip(800 * p, 1700 * p, 0.22), 0)
    elif key == "hey":        # beep-beep-BEEP up
        for i, f in enumerate((1300, 1600, 2000)):
            add(x, blip(f * p, f * p, 0.07, 0.4), int(i * 0.09 * SR))
    elif key == "search":     # a scanning burble
        for i in range(6):
            f = 900 * p * r.uniform(0.8, 1.6)
            add(x, blip(f, f * r.uniform(0.9, 1.1), 0.045, 0.25), int(i * 0.06 * SR))
    elif key == "giveup":     # "bwoo"
        add(x, blip(1400 * p, 600 * p, 0.35), 0)
    x = lp(x, 6000)
    return S._mono_rev(x[: int(0.6 * SR)], 0.08)


# ------------------------------------------------------------------ the night owl ("owl" set)

def hoo(f0, f1, dur, vol=0.5):
    n = int(dur * SR)
    t = secs(n)
    f = np.geomspace(f0, f1, n)
    y = sine(f, n) + 0.15 * sine(f * 2, n) + bp(noise(n), f0 * 0.8, f0 * 2.5) * 0.06
    return lp(y, 1600) * np.sin(np.pi * np.minimum(t / dur, 1)) ** 0.8 * vol


def owl(key, v):
    r = R("owl" + key, v)
    p = r.uniform(0.95, 1.06)
    x = buf(1.0)
    if key == "idle":
        add(x, hoo(380 * p, 360 * p, 0.2), 0)
        add(x, hoo(360 * p, 330 * p, 0.32), int(0.3 * SR))
        x = x[: int(0.75 * SR)]
    elif key == "sus":
        add(x, hoo(360 * p, 470 * p, 0.3), 0)
        x = x[: int(0.45 * SR)]
    elif key == "hey":
        add(x, hoo(480 * p, 520 * p, 0.12, 0.7), 0)
        add(x, hoo(430 * p, 380 * p, 0.25, 0.55), int(0.16 * SR))
        x = x[: int(0.55 * SR)]
    return S._mono_rev(x, 0.15)


# ------------------------------------------------------------------ the night cat ("cat" set) + laser pointer

def mew(f0, fpk, f1, dur, vol=0.5, bright=1.0):
    """A cartoon cat voice: a buzzy tone whose pitch rises then falls, through two vowel
    formants that open from "m" to "ee-ow" (sweep_bp) ."""
    n = int(dur * SR)
    t = secs(n)
    k = t / dur
    f = np.where(k < 0.4, f0 * (fpk / f0) ** (k / 0.4), fpk * (f1 / fpk) ** ((k - 0.4) / 0.6))
    f = f * (1 + 0.012 * np.sin(2 * np.pi * 6.5 * t))
    src = saw(f, n) * 0.55 + sine(f, n) * 0.45
    form = np.where(k < 0.35, 700 + 2300 * (k / 0.35), 3000 - 1900 * ((k - 0.35) / 0.65))
    y = dsp.sweep_bp(src, form, 2.2) * 0.9 + lp(src, 900) * 0.35
    y = lp(y, 5200 * bright)
    e = np.minimum(1, t / 0.03) * np.sin(np.pi * np.minimum(k, 1)) ** 0.6
    return y * e * vol


def purr_buzz(dur, vol=0.5, rate=24.0):
    n = int(dur * SR)
    t = secs(n)
    am = (0.55 + 0.45 * np.sin(2 * np.pi * rate * t)) ** 2
    breath = 0.5 + 0.5 * np.sin(2 * np.pi * 1.1 * t - 1.2)
    y = (lp(brown(n), 320) * 2.2 + sine(48 + 4 * breath, n) * 0.25) * am * (0.35 + 0.65 * breath)
    return lp(y, 900) * np.sin(np.pi * t / dur) ** 0.4 * vol


def cat(key, v):
    r = R("cat" + key, v)
    p = r.uniform(0.95, 1.07)
    x = buf(1.0)
    if key == "idle":         # a contented little trill: "prrrrt"
        add(x, purr_buzz(0.35, 0.5, 30.0), 0)
        add(x, mew(560 * p, 700 * p, 640 * p, 0.18, 0.28, 0.8), int(0.25 * SR))
        x = x[: int(0.6 * SR)]
    elif key == "sus":        # "Mrrp?" rising
        add(x, mew(480 * p, 620 * p, 880 * p, 0.3, 0.55), 0)
        x = x[: int(0.42 * SR)]
    elif key == "hey":        # "MREOW!"
        add(x, mew(620 * p, 1050 * p, 520 * p, 0.42, 0.7, 1.1), 0)
        x = x[: int(0.55 * SR)]
    return S._mono_rev(x, 0.1)


def meow(v):
    """The cat spots a laser dot: an excited chirpy double "mew-mew!"."""
    r = R("meow", v)
    p = r.uniform(0.96, 1.06)
    x = buf(0.7)
    add(x, mew(700 * p, 1150 * p, 900 * p, 0.14, 0.55, 1.1), 0)
    add(x, mew(760 * p, 1250 * p, 820 * p, 0.17, 0.6, 1.1), int(0.17 * SR))
    return S._mono_rev(x[: int(0.5 * SR)], 0.1)


def purr(v):
    x = purr_buzz(1.1, 0.7)
    return S._mono_rev(x, 0.06)


def pointer_on(v):
    """The laser pointer clicks on: a plastic click, then a thin bright 'ziing' that fades."""
    r = R("pointer", v)
    x = buf(0.6)
    k = int(0.012 * SR)
    add(x, bp(noise(k), 2000, 9000) * np.exp(-secs(k) / 0.003) * 0.8, 0)
    n = int(0.35 * SR)
    t = secs(n)
    f = 3520 * r.uniform(0.99, 1.01) * (1 + 0.004 * np.sin(2 * np.pi * 30 * t))
    z = (sine(f, n) * 0.6 + sine(f * 1.5, n) * 0.15) * np.exp(-t / 0.12) * np.minimum(1, t / 0.01) * 0.25
    add(x, z, int(0.01 * SR))
    return S._mono_rev(lp(x, 9000), 0.06)


# ------------------------------------------------------------------ footsteps

def guard_step(surface, v):
    return S.step(surface, v + 20, heavy=True)


def paw(v):
    """Small soft pads: four quick pats (a pup trots)."""
    r = R("paw", v)
    x = buf(0.3)
    for i in range(2):
        k = int(0.03 * SR)
        y = bp(noise(k), 500, 3500) * np.exp(-secs(k) / 0.006) * 0.5
        y += sine(260 * r.uniform(0.9, 1.1), k) * np.exp(-secs(k) / 0.01) * 0.3
        add(x, y, int((i * 0.06 + r.uniform(0, 0.01)) * SR))
    add(x, bp(noise(int(0.02 * SR)), 3000, 7000) * 0.04, int(0.02 * SR))     # a claw tick
    return S._mono_rev(lp(x, 6000), 0.06)


def tiptoe(v):
    """The crew sneaking: a tiny soft tap on the toes, a squeak of a rubbery egg foot."""
    r = R("tiptoe", v)
    x = buf(0.25)
    k = int(0.025 * SR)
    y = bp(noise(k), 800, 4000) * np.exp(-secs(k) / 0.004) * 0.4 + sine(520 * r.uniform(0.9, 1.1), k) * np.exp(-secs(k) / 0.008) * 0.25
    add(x, y, 0)
    if v % 2:
        n = int(0.05 * SR)
        add(x, sine(np.geomspace(1700, 2100, n), n) * np.hanning(n) * 0.04, int(0.02 * SR))
    return S._mono_rev(lp(x, 6500), 0.05)


def run_patter(v):
    """Sprinting: a quick pitter-patter scuffle under the step (soft rubber feet on the floor)."""
    r = R("run", v)
    x = buf(0.3)
    for i in range(3):
        k = int(0.02 * SR)
        y = bp(noise(k), 600, 5000) * np.exp(-secs(k) / 0.005) * (0.45 - 0.1 * i)
        add(x, y, int((i * 0.035 + r.uniform(0, 0.008)) * SR))
    n = int(0.12 * SR)
    add(x, bp(noise(n), 1500, 6000) * np.hanning(n) * 0.06, int(0.03 * SR))   # a scuff
    return S._mono_rev(lp(x, 7000), 0.05)


def goo_step(v):
    """Walking through the sticky goo: a wet squelch and a little suck as the foot comes up."""
    r = R("goo", v)
    x = buf(0.45)
    n = int(0.12 * SR)
    t = secs(n)
    y = dsp.sweep_bp(noise(n), np.geomspace(300, 1400, n), 3.0) * np.exp(-t / 0.05) * 0.6
    add(x, y, 0)
    m = int(0.09 * SR)
    f = np.geomspace(500 * r.uniform(0.9, 1.1), 1300, m)
    add(x, sine(f, m) * np.hanning(m) * 0.25, int(0.16 * SR))      # the suck-pop
    return S._mono_rev(lp(x, 5000), 0.08)


# ------------------------------------------------------------------ ambience one-shots

def amb_siren(v):
    x = S.siren(3.8, far=False)[:, 0]
    x = x * np.hanning(len(x)) ** 0.6 * (0.8 + 0.2 * v)
    return far(x, 1300, 1.0, 2.6, 61 + v)


def amb_dog(v):
    r = R("ambdog", v)
    x = buf(2.2)
    for i in range(2 + v):
        add(x, woof(330 * r.uniform(0.9, 1.1), 230, 0.16, 0.5, v=v), int((0.1 + i * r.uniform(0.32, 0.45)) * SR))
    return far(x, 1500, 1.0, 2.8, 71 + v)


def amb_car(v):
    n = int(3.6 * SR)
    t = secs(n)
    sw = np.exp(-((t - 1.6 - 0.2 * v) / 0.7) ** 2)
    x = bp(pink(n), 120, 1200) * sw * 0.6 + sine(70 * (1.06 - 0.1 * np.tanh((t - 1.6) * 2)), n) * sw * 0.15
    return far(x, 1200, 0.6, 1.8, 81 + v)


def amb_chime(v):
    n = int(3.5 * SR)
    t = secs(n)
    f = 220.0
    x = (sine(f, n) + 0.5 * sine(f * 2.4, n) * np.exp(-t / 0.8) + 0.25 * sine(f * 3.0, n) * np.exp(-t / 0.5)) * np.exp(-t / 1.4)
    x *= np.minimum(1, t / 0.003) * 0.5
    return far(x, 2200, 0.8, 3.0, 91)


def amb_creak(v):
    x = S.world("creak", 40 + v)
    return far(x * 0.9, 2400, 0.7, 2.2, 101 + v)


def amb_pipe(v):
    r = R("pipe", v)
    x = buf(1.6)
    for i in range(3 + v):
        k = int(0.06 * SR)
        y = sine(r.uniform(700, 1100), k) * np.exp(-secs(k) / 0.02) * 0.4 + bp(noise(k), 1000, 4000) * np.exp(-secs(k) / 0.004) * 0.3
        add(x, y, int((0.05 + i * r.uniform(0.18, 0.35)) * SR))
    return far(x, 3000, 0.5, 1.4, 111 + v)


def amb_phone(v):
    x = buf(3.2)
    for k in range(2):
        n = int(0.9 * SR)
        t = secs(n)
        y = (sine(440, n) + sine(480, n)) * 0.2 * (0.6 + 0.4 * np.sign(np.sin(2 * np.pi * 20 * t)))
        add(x, y * env(n, 0.01, 0.03), int(k * 1.6 * SR))
    return far(x, 1400, 0.9, 2.0, 121)


def amb_slots(v):
    r = R("slots", v)
    x = buf(1.8)
    for i in range(7):
        f = 880 * 2 ** ([0, 4, 7, 12, 7, 12, 16][i] / 12) * r.uniform(0.995, 1.005)
        add(x, S.chime(f, 0.35, 0.25), int(i * 0.08 * SR))
    for i in range(8):
        add(x, S.world("coin", int(r.integers(0, 30))) * 0.15, int((0.5 + i * 0.07) * SR))
    return far(x, 2600, 0.8, 2.4, 131 + v)


def amb_horn(v):
    n = int(3.4 * SR)
    t = secs(n)
    f = 98.0
    x = (saw(f, n) * 0.4 + saw(f * 1.5, n) * 0.25) * np.minimum(1, t / 0.3) * np.minimum(1, (3.0 - t).clip(0) / 0.6)
    return far(lp(x, 700), 900, 1.0, 3.2, 141)


def amb_gull(v):
    r = R("gull", v)
    x = buf(2.0)
    for i in range(2 + v):
        n = int(0.28 * SR)
        t = secs(n)
        f = 1700 * r.uniform(0.9, 1.1) * np.geomspace(1.15, 0.7, n)
        y = (sine(f, n) + 0.3 * saw(f, n) * 0.2) * np.sin(np.pi * t / 0.28) * 0.35
        add(x, bp(y, 900, 4000), int((0.05 + i * 0.36) * SR))
    return far(x, 4000, 0.6, 2.4, 151 + v)


def amb_buoy(v):
    n = int(3.0 * SR)
    t = secs(n)
    x = np.zeros(n)
    for k, at in enumerate((0.0, 1.3)):
        m = n - int(at * SR)
        tt = secs(m)
        y = (sine(520, m) + 0.6 * sine(520 * 2.7, m) * np.exp(-tt / 0.4)) * np.exp(-tt / 1.0) * (0.4 - 0.15 * k)
        add(x, y, int(at * SR))
    return far(x, 2500, 0.9, 2.6, 161)


def city_bed(sec=20.0):
    """City night through the doors and windows: a far traffic wash, a breeze, a far horn."""
    n = int(sec * SR)
    t = secs(n)
    rng = np.random.default_rng(77)
    L = np.zeros((n, 2))
    for ch in range(2):
        wash = lp(brown(n), 350) * 0.5 + bp(pink(n), 200, 1400) * 0.06
        swell = 0.75 + 0.25 * np.sin(2 * np.pi * (t / sec * 2 + ch * 0.3))       # whole cycles: it loops
        L[:, ch] = wash * swell
    breeze = bp(pink(n), 600, 3500) * (0.5 + 0.5 * np.sin(2 * np.pi * t / sec * 3) ** 2) * 0.02
    L += np.stack([breeze, np.roll(breeze, 1777)], axis=1)
    for k in range(3):     # far traffic passing
        at = rng.uniform(1, sec - 4)
        y = amb_car(k) * 0.25
        m = min(len(y), n - int(at * SR))
        pan_l = rng.uniform(0.3, 1.0)
        L[int(at * SR):int(at * SR) + m, 0] += y[:m] * pan_l
        L[int(at * SR):int(at * SR) + m, 1] += y[:m] * (1.3 - pan_l)
    return L


# ------------------------------------------------------------------ loot, gadgets, echoes

D_PENT = [0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24]


def loot_sparkle(v):
    """A glittery run up the D major pentatonic (Sfx pitches it by the item's value)."""
    r = R("sparkle", v)
    x = buf(0.8)
    base = 1174.66      # D6
    start = int(r.integers(0, 3))
    for i in range(5):
        f = base * 2 ** (D_PENT[start + i] / 12)
        add(x, S.chime(f, 0.4, 0.22 - 0.02 * i, 0.3), int(i * 0.045 * SR))
    n = int(0.35 * SR)
    add(x, bp(noise(n), 6000, 11000) * np.exp(-secs(n) / 0.1) * 0.03, 0)    # a fizz of glitter
    return S._mono_rev(x[: int(0.7 * SR)], 0.12)


def kaching(v):
    """A toy cash register: the key clack, the drawer's roll and thunk, the bell, a few coins."""
    r = R("kaching", v)
    x = buf(1.0)
    k = int(0.03 * SR)
    add(x, bp(noise(k), 1500, 6000) * np.exp(-secs(k) / 0.006) * 0.5, 0)                 # key clack
    m = int(0.12 * SR)
    add(x, bp(noise(m), 300, 2000) * np.linspace(0.1, 0.4, m), int(0.04 * SR))              # drawer rolls out
    add(x, sine(110, int(0.08 * SR)) * np.exp(-secs(int(0.08 * SR)) / 0.03) * 0.5, int(0.16 * SR))   # thunk
    bell = 2093.0 * r.uniform(0.99, 1.01)
    n = int(0.7 * SR)
    t = secs(n)
    b = (sine(bell, n) + 0.45 * sine(bell * 2.76, n) * np.exp(-t / 0.15) + 0.2 * sine(bell * 5.4, n) * np.exp(-t / 0.05))
    add(x, b * np.exp(-t / 0.3) * np.minimum(1, t / 0.001) * 0.35, int(0.17 * SR))           # ding!
    for i in range(4):
        add(x, S.world("coin", int(r.integers(0, 30))) * 0.2, int((0.22 + i * r.uniform(0.04, 0.07)) * SR))
    return S._mono_rev(x[: int(0.95 * SR)], 0.1)


def smoke_hiss(v):
    r = R("smoke", v)
    x = buf(1.6)
    k = int(0.05 * SR)
    add(x, lp(noise(k), 900) * np.exp(-secs(k) / 0.01) * 0.7 + sine(140, k) * np.exp(-secs(k) / 0.015) * 0.4, 0)   # pop
    n = int(1.35 * SR)
    t = secs(n)
    h = dsp.sweep_bp(noise(n), np.geomspace(3500, 1200, n) * r.uniform(0.9, 1.1), 1.2)
    add(x, h * np.minimum(1, t / 0.05) * np.exp(-t / 0.5) * 0.35, int(0.03 * SR))
    return S._mono_rev(lp(x, 7000), 0.1)


def wedge(v):
    r = R("wedge", v)
    x = buf(0.4)
    n = int(0.09 * SR)
    f = np.geomspace(900, 1400, n) * r.uniform(0.9, 1.1)
    add(x, (sine(f, n) + 0.3 * saw(f, n) * 0.3) * np.hanning(n) * 0.18, 0)            # rubber squeak
    k = int(0.1 * SR)
    add(x, (sine(190, k) * 0.5 + bp(noise(k), 300, 2500) * 0.4) * np.exp(-secs(k) / 0.02), int(0.08 * SR))   # thunk
    return S._mono_rev(lp(x, 6000), 0.08)


def cam_stick(v):
    r = R("cam", v)
    x = buf(0.7)
    k = int(0.06 * SR)
    add(x, dsp.sweep_bp(noise(k), np.geomspace(2000, 400, k), 2.0) * np.exp(-secs(k) / 0.02) * 0.6, 0)   # thwop
    n = int(0.22 * SR)
    t = secs(n)
    wh = saw(np.geomspace(300, 520, n), n) * 0.05 * np.hanning(n)
    add(x, bp(wh, 300, 3000), int(0.1 * SR))                                                         # servo
    add(x, blip(1760 * r.uniform(0.99, 1.01), 1760, 0.08, 0.3), int(0.36 * SR))                      # beep
    return S._mono_rev(lp(x, 7000), 0.08)


def decoy_land(v):
    r = R("decoy", v)
    x = buf(0.6)
    k = int(0.05 * SR)
    add(x, (sine(300 * r.uniform(0.9, 1.1), k) * 0.5 + bp(noise(k), 500, 3000) * 0.3) * np.exp(-secs(k) / 0.012), 0)   # bonk
    n = int(0.3 * SR)
    t = secs(n)
    f = 420 * (1 + 0.15 * np.sin(2 * np.pi * 9 * t) * np.exp(-t / 0.15))
    add(x, sine(f, n) * np.exp(-t / 0.1) * 0.2, int(0.04 * SR))                                      # wobble
    return S._mono_rev(x[: int(0.45 * SR)], 0.08)


def echo_whoosh(v):
    """An echo stepping back into the loop: a reversed airy swish with a glassy shimmer."""
    r = R("ewhoosh", v)
    n = int(0.55 * SR)
    t = secs(n)
    sw = dsp.sweep_bp(noise(n), np.geomspace(500, 4000, n), 2.5) * (t / 0.55) ** 2 * 0.4
    x = buf(0.8)
    add(x, sw, 0)
    for i, m in enumerate((0, 7, 12)):
        f = 1174.66 * 2 ** (m / 12) * r.uniform(0.995, 1.005)
        add(x, S.chime(f, 0.25, 0.08), int((0.42 + i * 0.03) * SR))
    return S._mono_rev(x, 0.2)


# ------------------------------------------------------------------ the bank

BANK = {}
for _k in ("idle", "sus", "hey", "search", "giveup", "gotcha", "talk"):
    BANK["bark_" + _k] = (lambda v, k=_k: bark(k, v), {"idle": 4, "talk": 5, "search": 4}.get(_k, 3))
for _k in ("idle", "sus", "hey", "giveup", "gotcha"):
    BANK["dog_" + _k] = (lambda v, k=_k: dog(k, v), 3 if _k == "hey" else 2)
for _k in ("idle", "sus", "hey", "search", "giveup"):
    BANK["bot_" + _k] = (lambda v, k=_k: bot(k, v), 2)
for _k in ("idle", "sus", "hey"):
    BANK["owl_" + _k] = (lambda v, k=_k: owl(k, v), 2)
for _k in ("idle", "sus", "hey"):
    BANK["cat_" + _k] = (lambda v, k=_k: cat(k, v), 2)
BANK["meow"] = (meow, 2)
BANK["purr"] = (purr, 1)
BANK["pointer"] = (pointer_on, 2)
for _s in ("carpet", "marble", "wood", "metal", "concrete"):
    BANK["gstep_" + _s] = (lambda v, s=_s: guard_step(s, v), 4)
BANK["step_paw"] = (paw, 4)
BANK["step_tiptoe"] = (tiptoe, 4)
BANK["step_run"] = (run_patter, 4)
BANK["step_goo"] = (goo_step, 3)
for _k, _f, _n in (("siren", amb_siren, 2), ("dog", amb_dog, 2), ("car", amb_car, 2), ("chime", amb_chime, 1),
                   ("creak", amb_creak, 2), ("pipe", amb_pipe, 2), ("phone", amb_phone, 1), ("slots", amb_slots, 2),
                   ("horn", amb_horn, 1), ("gull", amb_gull, 2), ("buoy", amb_buoy, 1)):
    BANK["amb1_" + _k] = (_f, _n)
BANK["loot_sparkle"] = (loot_sparkle, 3)
BANK["kaching"] = (kaching, 2)
BANK["smoke_hiss"] = (smoke_hiss, 2)
BANK["wedge"] = (wedge, 2)
BANK["cam_stick"] = (cam_stick, 2)
BANK["decoy_land"] = (decoy_land, 2)
BANK["echo_whoosh"] = (echo_whoosh, 2)
LOOPS = {"amb_city": lambda: city_bed(20.0)}


def _xfade_loop(x, n, k):
    k = min(k, n // 4)
    body = x[k:n + k].copy()
    w = np.sin(np.linspace(0, np.pi / 2, k)) ** 2
    if body.ndim == 2:
        w = w[:, None]
    body[-k:] = body[-k:] * np.sqrt(1 - w) + x[:k] * np.sqrt(w)
    return body


def _decode(path, tmp):
    wav = os.path.join(tmp, "dec_" + os.path.basename(path) + ".wav")
    subprocess.run([dsp.FFMPEG, "-y", "-loglevel", "error", "-i", path, "-c:a", "pcm_s16le", wav], check=True)
    with wave.open(wav, "rb") as w:
        ch = w.getnchannels()
        a = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(np.float64) / 32768.0
        sr = w.getframerate()
    os.remove(wav)
    return a.reshape(-1, ch), sr


def main():
    only = None
    if "--only" in sys.argv:
        only = set(sys.argv[sys.argv.index("--only") + 1].split(","))
    tmp = tempfile.mkdtemp(prefix="echoloop_sp2_")
    rep_path = os.path.join(OUT, "sound_pass2_report.json")
    report = json.load(open(rep_path)) if os.path.exists(rep_path) and only else {}
    written = []
    for name, (fn, nv) in BANK.items():
        if only and name not in only:
            continue
        for v in range(nv):
            x = fn(v)
            x = dsp.normalise(x, SFX_TARGET, short=True, ceiling=-1.0)
            p = os.path.join(OUT, "sfx", "%s_%d.ogg" % (name, v + 1) if nv > 1 else name + ".ogg")
            dsp.write_ogg(p, x, tmp, q=Q)
            written.append(p)
    for name, fn in LOOPS.items():
        if only and name not in only:
            continue
        x = fn()
        k = int(0.5 * SR)
        x = _xfade_loop(x, len(x) - k, k)
        x = dsp.normalise(x, LOOP_TARGET, ceiling=-3.0)
        p = os.path.join(OUT, "amb", name + ".ogg")
        dsp.write_ogg(p, x, tmp, q=4)
        written.append(p)
    for p in written:     # the listen proxy: what actually ships, decoded again
        a, sr = _decode(p, tmp)
        m = a.mean(axis=1)
        peak = float(np.max(np.abs(a)))
        rms = float(np.sqrt(np.mean(m ** 2)))
        key = os.path.relpath(p, ROOT).replace("\\", "/")
        report[key] = {"len": round(len(a) / sr, 3), "peak_db": round(20 * np.log10(peak + 1e-9), 2),
                       "rms_db": round(20 * np.log10(rms + 1e-9), 2), "bytes": os.path.getsize(p)}
        print("%-44s %5.2f s  peak %6.1f dBFS  RMS %6.1f dBFS  %5.1f KB" % (key, report[key]["len"], report[key]["peak_db"],
                                                                          report[key]["rms_db"], report[key]["bytes"] / 1024))
    json.dump(dict(sorted(report.items())), open(rep_path, "w"), indent=1)
    tot = sum(r["bytes"] for r in report.values())
    print("%d files, %.1f KB" % (len(report), tot / 1024))


if __name__ == "__main__":
    main()
