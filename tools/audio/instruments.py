"""Echo Loop instruments: each returns a mono note (numpy float array) at SR.

The palette is a small jazz / spy-funk band: upright and funk bass, a brush and stick kit,
vibraphone, electric piano, piano, organ, strings, brass, a harmon-muted trumpet and a
twangy surf guitar. Synthesised (additive, FM, subtractive, Karplus-Strong).
"""
import numpy as np

from dsp import (SR, RNG, adsr, bp, hp, lp, midi_hz, noise, perc, phase, reson, saw, secs, sine,
                 square, sweep_lp, sat)


def _n(dur):
    return max(16, int(dur * SR))


# ------------------------------------------------------------------ drums

def kick(vel=1.0, tight=False):
    n = _n(0.45)
    t = secs(n)
    f = 46 + 110 * np.exp(-t / 0.035)
    body = sine(f, n) * np.exp(-t / (0.16 if tight else 0.28))
    click = lp(noise(n), 3000) * np.exp(-t / 0.004) * 0.35
    return sat((body + click) * vel * 1.2, 1.3) * 0.9


def snare(vel=1.0, ghost=False):
    n = _n(0.35)
    t = secs(n)
    tone = (sine(185 * (1 + 0.15 * np.exp(-t / 0.01)), n) * 0.6 + sine(330, n) * 0.25) * np.exp(-t / 0.05)
    nz = bp(noise(n), 1200, 9000) * np.exp(-t / (0.06 if ghost else 0.13))
    return (tone + nz * 1.1) * vel * (0.35 if ghost else 0.8)


def rim(vel=1.0):
    n = _n(0.08)
    t = secs(n)
    x = reson(noise(n), 1750, 6) * np.exp(-t / 0.012) * 3 + sine(820, n) * np.exp(-t / 0.01) * 0.5
    return x * vel * 0.7


def brush_tap(vel=1.0):
    n = _n(0.18)
    t = secs(n)
    return bp(noise(n), 1800, 9000) * np.exp(-t / 0.045) * vel * 0.55


def brush_sweep(dur, vel=1.0):
    n = _n(dur)
    t = secs(n)
    e = np.sin(np.pi * np.clip(t / dur, 0, 1)) ** 1.5
    return bp(noise(n), 2500, 8000) * e * vel * 0.18


_HAT_F = [205.3, 304.4, 369.6, 522.7, 540.0, 800.0]


def hat(vel=1.0, open_=False):
    n = _n(0.5 if open_ else 0.09)
    t = secs(n)
    m = sum(square(f * 2.3, n) for f in _HAT_F) / 6.0
    m = hp(bp(m, 6000, 16000), 7000) + hp(noise(n), 8000) * 0.4
    return m * np.exp(-t / (0.16 if open_ else 0.022)) * vel * 0.55


def ride(vel=1.0, bell=False):
    n = _n(1.4)
    t = secs(n)
    fs = RNG.uniform(1.0, 1.04) * np.array(_HAT_F) * 1.71
    m = sum(square(f, n) for f in fs) / 6.0
    m = m * square(fs[2] * 2.13, n)                          # ring-modulated: dense and inharmonic
    m = bp(m, 2500, 11000) * np.exp(-t / 0.7) * 0.35
    m += hp(noise(n), 5000) * np.exp(-t / 0.3) * 0.18
    if bell:
        m += (sine(2950, n) * 0.4 + sine(4420, n) * 0.2) * np.exp(-t / 0.6)
    m += hp(noise(n), 3000) * np.exp(-t / 0.005) * 0.45     # stick
    return m * vel * 0.45


def crash(vel=1.0):
    n = _n(2.6)
    t = secs(n)
    m = sum(square(f * 3.1 * (1 + RNG.uniform(-0.01, 0.01)), n) for f in _HAT_F) / 6
    m = hp(m, 4000) * 0.5 + hp(noise(n), 3500)
    return m * np.exp(-t / 0.9) * np.minimum(1, t / 0.002) * vel * 0.32


def shaker(vel=1.0):
    n = _n(0.12)
    t = secs(n)
    e = np.minimum(1, t / 0.02) * np.exp(-t / 0.04)
    return bp(noise(n), 4000, 12000) * e * vel * 0.4


def snap(vel=1.0):
    n = _n(0.1)
    t = secs(n)
    return (reson(noise(n), 2400, 3) * 3 + bp(noise(n), 1500, 6000)) * np.exp(-t / 0.014) * vel * 0.5


def tom(m=45, vel=1.0):
    n = _n(0.6)
    t = secs(n)
    f = midi_hz(m) * (1 + 0.3 * np.exp(-t / 0.03))
    return (sine(f, n) * np.exp(-t / 0.22) + bp(noise(n), 300, 3000) * np.exp(-t / 0.03) * 0.3) * vel * 0.8


def timpani(m=38, vel=1.0):
    n = _n(2.0)
    t = secs(n)
    f = midi_hz(m) * (1 + 0.04 * np.exp(-t / 0.06))
    x = sine(f, n) * np.exp(-t / 0.8) + sine(f * 1.5, n) * np.exp(-t / 0.5) * 0.35 + sine(f * 1.98, n) * 0.2 * np.exp(-t / 0.4)
    x += lp(noise(n), 900) * np.exp(-t / 0.05) * 0.5
    return x * vel * 0.8


def conga(m=62, vel=1.0):
    n = _n(0.35)
    t = secs(n)
    f = midi_hz(m) * (1 + 0.12 * np.exp(-t / 0.01))
    return (sine(f, n) * np.exp(-t / 0.12) + bp(noise(n), 600, 4000) * np.exp(-t / 0.01) * 0.4) * vel * 0.6


# ------------------------------------------------------------------ bass

def upright(m, dur, vel=1.0):
    n = _n(dur + 0.25)
    t = secs(n)
    f0 = midi_hz(m)
    f = f0 * (1 + 0.012 * np.exp(-t / 0.03))
    ph = phase(f, n)
    x = np.zeros(n)
    for k in range(1, 12):
        if f0 * k > 5000:
            break
        a = 1.0 / k ** 1.25 * (1.0 if k != 1 else 0.85)
        x += a * np.sin(2 * np.pi * k * ph) * np.exp(-t / (0.9 / k ** 0.6))
    x += lp(noise(n), 700) * np.exp(-t / 0.012) * 0.5           # finger thump
    gate = np.where(t < dur, 1.0, np.exp(-(t - dur) / 0.05))
    return lp(sat(x * 0.9, 1.4), 2200) * gate * vel * 0.55


def funk_bass(m, dur, vel=1.0):
    n = _n(dur + 0.1)
    t = secs(n)
    f = midi_hz(m)
    x = saw(f, n) * 0.6 + sine(f, n) * 0.8
    cut = 250 + 1600 * vel * np.exp(-t / 0.07)
    x = sweep_lp(x, cut, order=2)
    e = adsr(n, 0.003, 0.25, 0.55, 0.04, gate=dur)
    return sat(x * e * vel, 1.6) * 0.5


def sub_bass(m, dur, vel=1.0):
    n = _n(dur + 0.1)
    e = adsr(n, 0.01, 0.4, 0.8, 0.08, gate=dur)
    return sine(midi_hz(m), n) * e * vel * 0.6


# ------------------------------------------------------------------ keys and mallets

def vibes(m, dur, vel=1.0, motor=5.2):
    n = _n(max(dur, 0.6) + 1.6)
    t = secs(n)
    f = midi_hz(m)
    x = sine(f, n) * np.exp(-t / 1.6) + 0.22 * sine(f * 3.98, n) * np.exp(-t / 0.35) \
        + 0.06 * sine(f * 9.9, n) * np.exp(-t / 0.09)
    x += hp(noise(n), 2000) * np.exp(-t / 0.004) * 0.12                 # mallet
    trem = 1.0 - 0.28 * (0.5 + 0.5 * np.sin(2 * np.pi * motor * t))
    damp = np.where(t < dur + 0.2, 1.0, np.exp(-(t - dur - 0.2) / 0.12))
    return x * trem * damp * vel * 0.45


def celesta(m, dur, vel=1.0):
    n = _n(1.4)
    t = secs(n)
    f = midi_hz(m)
    x = sine(f, n) * np.exp(-t / 0.7) + 0.3 * sine(f * 4.0, n) * np.exp(-t / 0.12) + 0.1 * sine(f * 2.0, n) * np.exp(-t / 0.4)
    return x * vel * 0.4


def epiano(m, dur, vel=1.0):
    n = _n(dur + 0.6)
    t = secs(n)
    f = midi_hz(m)
    idx = (0.8 + 2.4 * vel) * np.exp(-t / 0.35)
    mod = np.sin(2 * np.pi * phase(f, n)) * idx
    x = np.sin(2 * np.pi * phase(f, n) + mod)
    x += 0.25 * sine(f * 7.1, n) * np.exp(-t / 0.03)                    # tine
    e = np.exp(-t / 1.8) * np.where(t < dur, 1.0, np.exp(-(t - dur) / 0.12))
    e *= np.minimum(1, t / 0.002)
    trem = 1 - 0.12 * (0.5 + 0.5 * np.sin(2 * np.pi * 4.5 * t))
    return lp(x, 5000) * e * trem * vel * 0.32


def piano(m, dur, vel=1.0):
    n = _n(dur + 0.8)
    t = secs(n)
    f0 = midi_hz(m)
    x = np.zeros(n)
    B = 0.0004
    for k in range(1, 14):
        fk = f0 * k * np.sqrt(1 + B * k * k)
        if fk > 9000:
            break
        a = (1.0 / k) * (1 + 0.6 * vel * (k > 3))
        for det in (0.9993, 1.0007):
            x += 0.5 * a * sine(fk * det, n) * np.exp(-t / (2.6 / k ** 0.8))
    x += bp(noise(n), 1000, 6000) * np.exp(-t / 0.006) * 0.15 * vel
    e = np.minimum(1, t / 0.002) * np.where(t < dur, 1.0, np.exp(-(t - dur) / 0.1))
    return lp(x, 2500 + 4000 * vel) * e * vel * 0.22


def organ(m, dur, vel=1.0):
    n = _n(dur + 0.15)
    t = secs(n)
    f = midi_hz(m)
    x = sine(f, n) + 0.7 * sine(f * 2, n) + 0.45 * sine(f * 3, n) + 0.25 * sine(f * 4, n) + 0.12 * sine(f * 6, n)
    x += 0.15 * sine(f * 3, n) * np.exp(-t / 0.05)                     # percussion
    lesl = 1 - 0.18 * (0.5 + 0.5 * np.sin(2 * np.pi * 6.1 * t))
    e = adsr(n, 0.008, 0.1, 1.0, 0.06, gate=dur)
    return x * lesl * e * vel * 0.15


def clav(m, dur, vel=1.0):
    n = _n(dur + 0.05)
    t = secs(n)
    f = midi_hz(m)
    x = square(f, n, 0.18)
    x = sweep_lp(x, 900 + 3500 * np.exp(-t / 0.06), order=2)
    e = adsr(n, 0.001, 0.12, 0.3, 0.02, gate=dur)
    return x * e * vel * 0.22


# ------------------------------------------------------------------ strings, pads, brass

def pad(m, dur, vel=1.0, bright=1600.0, att=0.5, rel=0.8, trem=0.0):
    n = _n(dur + rel)
    t = secs(n)
    f = midi_hz(m)
    x = sum(saw(f * d, n, ph0=RNG.uniform()) for d in (0.9962, 1.0, 1.0041)) / 3
    vib = 1 + 0.003 * np.sin(2 * np.pi * 5.0 * t + RNG.uniform(0, 6))
    x = lp(x * vib, bright, order=2)
    e = adsr(n, att, 0.4, 0.9, rel, gate=dur)
    if trem:
        e = e * (1 - 0.6 * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * trem * t))) * 0.8)
        e = lp(e, 60)
    return x * e * vel * 0.3


def pizz(m, dur=0.3, vel=1.0):
    n = _n(0.5)
    t = secs(n)
    f = midi_hz(m)
    x = lp(saw(f, n), 1800) * np.exp(-t / 0.12) + sine(f, n) * np.exp(-t / 0.18) * 0.5
    return x * np.minimum(1, t / 0.003) * vel * 0.35


def brass(m, dur, vel=1.0, mute=False):
    n = _n(dur + 0.15)
    t = secs(n)
    f = midi_hz(m) * (1 - 0.025 * np.exp(-t / 0.035))                  # lip scoop
    vib = 1 + 0.004 * np.sin(2 * np.pi * 5.5 * t) * np.clip((t - 0.25) / 0.3, 0, 1)
    x = saw(f * vib * 0.998, n) + saw(f * vib * 1.003, n, 0.3) * 0.8
    e = adsr(n, 0.025, 0.15, 0.8, 0.08, gate=dur)
    cut = 300 + (900 + 3200 * vel) * e
    x = sweep_lp(x, cut, order=2)
    if mute:
        x = reson(x, 1500, 2.5) * 4 + bp(x, 900, 3200) * 0.3
    return sat(x * e * 1.2, 1.2) * vel * 0.28


def harmon(m, dur, vel=1.0):
    """Harmon-muted trumpet: thin, nasal, cool."""
    n = _n(dur + 0.12)
    t = secs(n)
    f = midi_hz(m) * (1 - 0.02 * np.exp(-t / 0.04))
    vib = 1 + 0.005 * np.sin(2 * np.pi * 5.2 * t) * np.clip((t - 0.2) / 0.3, 0, 1)
    x = square(f * vib, n, 0.3) * 0.6 + saw(f * vib, n) * 0.4
    x = reson(x, 1800, 3) * 3 + reson(x, 3200, 5) * 1.5 + hp(noise(n), 3000) * 0.02
    e = adsr(n, 0.03, 0.2, 0.75, 0.07, gate=dur)
    return lp(x, 4500) * e * vel * 0.25


def _ks(f, n, damp=0.996, bright=0.5, seed=None):
    """Karplus-Strong plucked string, computed a delay line at a time."""
    d = max(2, int(SR / f))
    rng = np.random.default_rng(seed)
    exc = rng.uniform(-1, 1, d)
    exc = lp(exc, 800 + 6000 * bright) if d > 16 else exc
    out = np.zeros(n + d)
    out[:d] = exc
    i = d
    while i < n + d:
        k = min(d, n + d - i)
        prev = out[i - d:i - d + k + 1] if i - d + k + 1 <= len(out) else np.append(out[i - d:i - d + k], 0)
        out[i:i + k] = damp * 0.5 * (prev[:k] + prev[1:k + 1])
        i += k
    return out[:n]


def twang(m, dur, vel=1.0, trem=6.0):
    """Surf / spy guitar: plucked steel, tremolo, a touch of spring."""
    n = _n(dur + 0.8)
    t = secs(n)
    x = _ks(midi_hz(m), n, damp=0.998, bright=0.75)
    tr = 1 - 0.35 * (0.5 + 0.5 * np.sin(2 * np.pi * trem * t)) if trem else 1.0
    gate = np.where(t < dur, 1.0, np.exp(-(t - dur) / 0.08))
    return sat(x * 1.5, 1.5) * tr * gate * vel * 0.35


def nylon(m, dur, vel=1.0):
    n = _n(dur + 0.6)
    t = secs(n)
    x = _ks(midi_hz(m), n, damp=0.995, bright=0.3)
    gate = np.where(t < dur, 1.0, np.exp(-(t - dur) / 0.1))
    return lp(x, 3000) * gate * vel * 0.45


INSTR = {
    "upright": upright, "funk_bass": funk_bass, "sub": sub_bass, "vibes": vibes, "celesta": celesta,
    "epiano": epiano, "piano": piano, "organ": organ, "clav": clav, "pad": pad, "pizz": pizz,
    "brass": brass, "harmon": harmon, "twang": twang, "nylon": nylon,
}
