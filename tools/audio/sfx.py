"""Echo Loop sound effects, voices and ambience, synthesised.

Each entry of BANK renders one variation (index v) of a sound; build.py renders 1-6 of each.
Style: soft, rounded, slightly toy-like (the crew are eggs), never harsh: transients are
filtered, nothing sits above ~9 kHz for long, everything gets a little room.
"""
import numpy as np

import instruments as I
from dsp import (SR, add, adsr, bp, brown, delay, fade, hp, ir, lp, midi_hz, noise, perc, phase, pink, reson,
                 reverb, saw, secs, seed, sine, square, sweep_bp, sweep_lp, sat, tri)

_ROOM = None


def room():
    global _ROOM
    if _ROOM is None:
        _ROOM = ir(0.5, 0.004, 7000, seed_=21)
    return _ROOM


def _mono_rev(x, wet=0.12):
    y = reverb(x, room(), wet)
    return y.mean(axis=1)[:len(x) + int(0.3 * SR)]


def mix(*xs):
    """Sum arrays of different lengths (zero-padded)."""
    n = max(len(x) for x in xs)
    out = np.zeros(n)
    for x in xs:
        out[:len(x)] += x
    return out


def buf(sec):
    return np.zeros(int(sec * SR))


def R(v, k=0):
    return np.random.default_rng(1000 + v * 31 + k)


def tone(f, dur, decay=None, wave="sine", vol=1.0, a=0.002, f1=None):
    n = int(dur * SR)
    ff = f if f1 is None else np.geomspace(f, f1, n)
    osc = {"sine": sine, "tri": tri, "saw": saw, "square": square}[wave](ff, n)
    e = np.minimum(1, secs(n) / a) * (np.exp(-secs(n) / decay) if decay else np.linspace(1, 0, n) ** 1.2)
    return osc * e * vol


def burst(dur, lo, hi, decay, vol=1.0, a=0.001):
    n = int(dur * SR)
    t = secs(n)
    return bp(noise(n), lo, hi) * np.minimum(1, t / a) * np.exp(-t / decay) * vol


def chime(f, dur=0.5, vol=0.4, bright=0.25):
    """A soft glassy bell (the game's "good thing happened" colour)."""
    n = int(dur * SR)
    t = secs(n)
    return (sine(f, n) * np.exp(-t / (dur * 0.35)) + bright * sine(f * 2.76, n) * np.exp(-t / (dur * 0.12))
            + 0.1 * sine(f * 5.4, n) * np.exp(-t / 0.03)) * np.minimum(1, t / 0.0015) * vol


def marimba(f, dur=0.25, vol=0.5):
    n = int(dur * SR)
    t = secs(n)
    return (sine(f, n) * np.exp(-t / 0.09) + 0.35 * sine(f * 3.9, n) * np.exp(-t / 0.02)) * np.minimum(1, t / 0.001) * vol


# ------------------------------------------------------------------ voices (cute gibberish)

VOWELS = {"a": (800, 1250, 2600), "e": (480, 1900, 2650), "i": (310, 2300, 3050), "o": (520, 880, 2500),
          "u": (360, 760, 2300), "m": (290, 1300, 2400), "y": (330, 2100, 2900)}


def voice(sylls, scale=1.0, breath=0.05, rough=0.0, v=0):
    """sylls: [(vowel, dur, f0_start, f0_end, onset)], onset in '', 'h', 'p', 't', 'k', 'w'."""
    rng = R(v, 9)
    out = []
    for vow, dur, f0, f1, ons in sylls:
        n = int(dur * SR)
        t = secs(n)
        f = np.geomspace(f0, f1, n) * (1 + 0.012 * np.sin(2 * np.pi * 6.0 * t) * np.clip(t / 0.1, 0, 1))
        f = f * (1 + rng.normal(0, 0.003, n).cumsum() * 0.0)       # (kept smooth)
        src = saw(f, n) * 0.7 + sine(f, n) * 0.3
        if rough:
            src *= 1 + rough * sine(f * 0.5, n)
        src += noise(n) * breath
        F = np.array(VOWELS[vow]) * scale
        x = reson(src, F[0], 6) * 1.0 + reson(src, F[1], 9) * 0.55 + reson(src, F[2], 12) * 0.25
        if vow == "m":
            x = lp(x, 900) * 0.8
        e = adsr(n, 0.015, 0.08, 0.85, min(0.06, dur * 0.4))
        x *= e
        if ons:
            k = int(0.04 * SR)
            c = {"h": bp(noise(k), 600, 3000) * 0.25, "p": lp(noise(k), 1500) * np.exp(-secs(k) / 0.005) * 0.9,
                 "t": hp(noise(k), 3000) * np.exp(-secs(k) / 0.006) * 0.6,
                 "k": bp(noise(k), 1500, 4000) * np.exp(-secs(k) / 0.008) * 0.8,
                 "w": np.zeros(k)}[ons]
            if ons == "w":
                x[:k] *= np.linspace(0.2, 1, k)
            else:
                x = np.concatenate([c * np.linspace(1, 0.3, k), x])
        out.append(x)
        out.append(np.zeros(int(0.025 * SR)))
    y = np.concatenate(out)
    return _mono_rev(fade(y, 0.002, 0.03), 0.1)


def crew(kind, v):
    """The eggs: high, squeaky, cheerful. Seat pitch is set at runtime."""
    r = R(v, 3)
    p = 520 * r.uniform(0.92, 1.1)
    sc = 1.35
    vw = "aeiouy"
    pick = lambda: vw[r.integers(len(vw))]
    if kind == "yay":
        s = [(pick(), 0.07, p, p * 1.1, "w"), ("a", 0.16, p * 1.2, p * 1.6, "y" if False else "")]
    elif kind == "eep":
        s = [("i", 0.16, p * 1.5, p * 2.0, ""), ("i", 0.06, p * 1.9, p * 1.7, "")]
    elif kind == "hey":
        s = [("e", 0.13, p * 1.1, p * 1.45, "h"), (pick(), 0.07, p * 1.2, p * 1.1, "")]
    elif kind == "hmm":
        s = [("m", 0.12, p, p * 0.92, ""), ("m", 0.16, p * 0.95, p * 1.2, "")]
    elif kind == "cheer":
        s = [("u", 0.08, p, p * 1.3, "w"), ("i", 0.08, p * 1.3, p * 1.5, "p"), ("i", 0.22, p * 1.5, p * 2.0, "")]
    elif kind == "oops":
        s = [("u", 0.1, p * 1.1, p * 1.2, "w"), ("o", 0.22, p * 1.1, p * 0.7, "p")]
    elif kind == "huff":
        s = [("a", 0.12, p * 0.9, p * 0.8, "h")]
    else:
        s = [(pick(), r.uniform(0.06, 0.1), p * r.uniform(0.9, 1.3), p * r.uniform(0.9, 1.3), "") for _ in range(3)]
    x = voice(s, sc, breath=0.08, v=v)
    return x * 0.8


def guard(kind, v):
    """Guards: round, dopey, lower; still non-words."""
    r = R(v, 5)
    p = 170 * r.uniform(0.9, 1.12)
    if kind == "huh":
        s = [("m", 0.12, p, p * 0.95, ""), ("u", 0.2, p * 0.95, p * 1.5, "h")]
    elif kind == "hey":
        s = [("e", 0.2, p * 1.4, p * 1.8, "h"), ("y", 0.08, p * 1.7, p * 1.5, "")]
    elif kind == "chat":
        s = [("aeouo"[r.integers(5)], r.uniform(0.08, 0.15), p * r.uniform(0.9, 1.25), p * r.uniform(0.85, 1.2),
              "" if i % 2 else "pmkw"[r.integers(4)].replace("m", "")) for i in range(r.integers(3, 6))]
    else:
        s = [("o", 0.2, p, p, "")]
    return voice(s, 1.0, breath=0.04, rough=0.1, v=v) * 0.9


def radio_voice(v):
    x = guard("chat", v + 7)
    x = bp(x, 400, 3200)
    x = sat(x * 3, 2.0) * 0.35
    n = len(x)
    sq = bp(noise(int(0.12 * SR)), 1000, 6000) * 0.25
    beep = tone(1400, 0.07, 0.03, "sine", 0.25)
    return np.concatenate([sq, x + bp(noise(n), 1500, 5000) * 0.03, beep])


# ------------------------------------------------------------------ footsteps

SURF = {
    #          body freqs (Hz),    body decay, noise band,     noise decay, scuff
    "marble": ([2200, 3100, 900], 0.03, (1500, 9000), 0.012, 0.1),
    "carpet": ([180, 400], 0.03, (200, 2500), 0.03, 0.25),
    "wood": ([240, 520, 1150], 0.05, (400, 5000), 0.015, 0.12),
    "metal": ([620, 1490, 2730, 3800], 0.11, (800, 8000), 0.01, 0.08),
    "concrete": ([300, 700], 0.025, (600, 7000), 0.012, 0.3),
}


def step(surface, v, heavy=False):
    seed(4000 + v * 13 + len(surface) + heavy * 99)
    body, bdec, band, ndec, scuff = SURF[surface]
    r = R(v, 11 + heavy)
    x = buf(0.35)
    for k, (at, lvl) in enumerate(((0.0, 0.7), (r.uniform(0.03, 0.06), 1.0))):    # heel then toe
        tr = burst(0.15, band[0] * (0.6 if heavy else 1), band[1] * (0.7 if heavy else 1), ndec * (1.6 if heavy else 1))
        for f in body:
            ff = f * r.uniform(0.92, 1.08) * (0.6 if heavy else 1.0)
            tr[:int(0.15 * SR)] += tone(ff, 0.15, bdec, "sine", 0.25 / len(body) ** 0.5)[:int(0.15 * SR)]
        add(x, tr * lvl, int(at * SR))
    if scuff:
        add(x, burst(0.12, 800, 5000, 0.04, scuff * 0.5, a=0.03), int(0.05 * SR))
    if heavy:
        x += lp(x, 300) * 1.5
        x = lp(x, 4000)
    else:
        x = lp(x, 7000)
    return _mono_rev(x, 0.08) * (1.0 if heavy else 0.8)


# ------------------------------------------------------------------ UI

def ui(kind, v):
    r = R(v, 1)
    if kind == "move":
        f = [880, 988, 1047, 1175][v % 4]
        x = mix(marimba(f, 0.12, 0.35), burst(0.02, 2000, 7000, 0.003, 0.15))
    elif kind == "select":
        f = [784, 880, 988][v % 3]
        x = buf(0.35)
        add(x, marimba(f, 0.2, 0.4), 0)
        add(x, chime(f * 1.5, 0.3, 0.3), int(0.05 * SR))
        x += burst(0.35, 2000, 7000, 0.004, 0.2)
    elif kind == "back":
        x = buf(0.3)
        add(x, marimba(880 * (1 + v * 0.03), 0.12, 0.35), 0)
        add(x, marimba(660 * (1 + v * 0.03), 0.16, 0.35), int(0.06 * SR))
    elif kind == "tab":
        x = burst(0.12, 1500, 6000, 0.03, 0.25, a=0.02) + np.pad(marimba(1320 * (1 + v * 0.04), 0.1, 0.2), (int(0.04 * SR), 0))[:int(0.12 * SR)]
    elif kind == "error":
        x = buf(0.35)
        for k in range(2):
            add(x, tone(196 * (1 - 0.03 * k) * (1 + v * 0.02), 0.13, 0.05, "tri", 0.45) + burst(0.13, 200, 1500, 0.01, 0.2), int(k * 0.11 * SR))
        x = lp(x, 2000)
    elif kind == "confirm":
        x = buf(0.5)
        for k, f in enumerate((660, 880, 1320)):
            add(x, chime(f * (1 + v * 0.02), 0.35, 0.3), int(k * 0.06 * SR))
    elif kind == "toggle":
        x = burst(0.05, 1000, 6000, 0.004, 0.5) + np.pad(burst(0.03, 600, 3000, 0.005, 0.3), (int(0.02 * SR), 0))[:int(0.05 * SR)]
        x += tone(1600 if v == 0 else 1200, 0.05, 0.01, "sine", 0.15)
    elif kind == "locked":
        x = buf(0.3)
        for k in range(3):
            add(x, burst(0.04, 1500, 6000, 0.006, 0.35) + tone(2200 + k * 150, 0.04, 0.008, "sine", 0.1), int((k * 0.055 + r.uniform(0, 0.01)) * SR))
    elif kind == "toast":
        x = buf(0.7)
        add(x, chime(1319, 0.6, 0.28), 0)
        add(x, chime(1760, 0.6, 0.22), int(0.09 * SR))
    elif kind == "stamp":
        x = lp(burst(0.3, 60, 2500, 0.04, 0.9), 1800) + tone(90, 0.3, 0.07, "sine", 0.6) + burst(0.3, 2000, 6000, 0.01, 0.15)
    elif kind == "tick":
        x = marimba(1760 * (1 + 0.05 * v), 0.06, 0.25)
    elif kind == "type":
        x = burst(0.05, 1500, 7000, 0.006, 0.35) + tone(r.uniform(300, 400), 0.05, 0.01, "sine", 0.2)
    elif kind == "open":
        x = buf(0.4)
        add(x, burst(0.3, 600, 4000, 0.07, 0.15, a=0.05), 0)
        for k, f in enumerate((523, 784)):
            add(x, marimba(f, 0.2, 0.3), int((0.05 + k * 0.05) * SR))
    else:
        raise KeyError(kind)
    return _mono_rev(fade(x, 0.0005, 0.01), 0.1)


# ------------------------------------------------------------------ world: devices, loot, doors

def keytone(d):
    """Keypad keys: soft DTMF-like pairs, one per digit."""
    lo = [941, 697, 697, 697, 770, 770, 770, 852, 852, 852][d]
    hi = [1336, 1209, 1336, 1477, 1209, 1336, 1477, 1209, 1336, 1477][d]
    n = int(0.11 * SR)
    t = secs(n)
    x = (sine(lo, n) + sine(hi, n)) * 0.18 * np.minimum(1, t / 0.003) * np.exp(-t / 0.06)
    x += burst(0.11, 1000, 5000, 0.004, 0.35)                     # button press
    return _mono_rev(x, 0.06)


def world(kind, v):
    r = R(v, 2)
    j = lambda a=0.05: 1 + r.uniform(-a, a)
    seed(7000 + v * 17 + sum(map(ord, kind)))
    if kind == "door":          # a heavy door swings and settles
        x = buf(0.9)
        add(x, burst(0.5, 150, 1500, 0.18, 0.3, a=0.06), 0)
        add(x, sweep_bp(noise(int(0.4 * SR)), np.geomspace(500 * j(), 900 * j(), int(0.4 * SR)), 18) * np.hanning(int(0.4 * SR)) * 0.35, int(0.02 * SR))
        add(x, tone(70 * j(), 0.4, 0.12, "sine", 0.7) + burst(0.4, 80, 1200, 0.05, 0.6), int(0.45 * SR))
        add(x, burst(0.06, 1500, 6000, 0.008, 0.3), int(0.47 * SR))
    elif kind == "unlock":
        x = buf(0.6)
        add(x, burst(0.05, 1500, 7000, 0.006, 0.6) + tone(2400 * j(), 0.05, 0.01, "sine", 0.2), 0)
        add(x, burst(0.06, 800, 5000, 0.01, 0.7) + tone(900 * j(), 0.06, 0.015, "tri", 0.3), int(0.07 * SR))
        add(x, chime(1319 * j(0.01), 0.45, 0.22), int(0.12 * SR))
    elif kind == "lever":
        x = buf(0.4)
        add(x, sweep_bp(noise(int(0.15 * SR)), np.geomspace(700, 1400, int(0.15 * SR)), 10) * 0.25, 0)
        add(x, burst(0.2, 200, 3000, 0.02, 0.8) + tone(160 * j(), 0.2, 0.05, "tri", 0.5), int(0.13 * SR))
    elif kind == "button":
        x = mix(burst(0.08, 1000, 6000, 0.005, 0.5), tone(520 * j(), 0.12, 0.03, "sine", 0.35))
        x = np.concatenate([x, np.zeros(int(0.05 * SR))])
        add(x, burst(0.05, 800, 4000, 0.005, 0.3), int(0.07 * SR))
    elif kind == "keyturn":
        x = buf(0.4)
        add(x, burst(0.06, 2000, 8000, 0.01, 0.4), 0)
        for k in range(3):
            add(x, burst(0.03, 1500, 6000, 0.004, 0.35), int((0.06 + k * 0.035) * SR))
        add(x, burst(0.15, 200, 2500, 0.03, 0.8) + tone(240 * j(), 0.15, 0.04, "tri", 0.4), int(0.18 * SR))
    elif kind == "rattle":
        x = buf(0.4)
        for k in range(4 + v % 2):
            add(x, burst(0.04, 1200, 6000, 0.006, 0.45) + tone(r.uniform(1800, 2600), 0.04, 0.006, "sine", 0.12), int((k * 0.06 + r.uniform(0, 0.012)) * SR))
    elif kind == "clunk":
        x = burst(0.5, 60, 1800, 0.06, 1.0) + tone(80 * j(), 0.5, 0.15, "sine", 0.8) + tone(310 * j(), 0.5, 0.06, "tri", 0.2)
    elif kind == "creak":
        n = int(0.8 * SR)
        f0 = r.uniform(110, 160)
        pulses = np.zeros(n)
        ph = np.cumsum(np.full(n, f0) * (1 + 0.3 * np.sin(2 * np.pi * 1.6 * secs(n)))) / SR
        pulses[np.diff(np.floor(ph), prepend=0) > 0] = 1.0
        x = reson(pulses, 900 * j(), 8) + reson(pulses, 1700 * j(), 10) * 0.5
        x = x / (np.max(np.abs(x)) + 1e-9) * np.sin(np.pi * secs(n) / 0.8) * 0.4
    elif kind == "click":
        x = burst(0.05, 2000, 8000, 0.003, 0.5) + tone(3000 * j(), 0.05, 0.006, "sine", 0.15)
    elif kind == "hum":
        n = int(1.4 * SR)
        t = secs(n)
        x = (sine(60, n) * 0.4 + sine(120, n) * 0.25 + sine(180, n) * 0.1 + lp(noise(n), 300) * 0.05) * np.sin(np.pi * t / 1.4) * 0.6
    elif kind == "grab":       # loot grab: a quick lift and a bright glint
        x = buf(0.5)
        add(x, burst(0.12, 800, 5000, 0.04, 0.3, a=0.02), 0)
        add(x, chime([1568, 1760, 2093, 1976][v % 4], 0.4, 0.25, 0.35), int(0.05 * SR))
        add(x, chime([2093, 2349, 2637, 2637][v % 4], 0.35, 0.15, 0.35), int(0.11 * SR))
    elif kind == "coin":
        x = buf(0.4)
        for k in range(2 + v % 2):
            fk = r.uniform(3000, 4200)
            add(x, (sine(fk, int(0.3 * SR)) + 0.4 * sine(fk * 2.7, int(0.3 * SR))) * np.exp(-secs(int(0.3 * SR)) / 0.05) * 0.2, int(k * 0.05 * SR))
    elif kind == "throw":
        n = int(0.35 * SR)
        x = sweep_bp(noise(n), np.geomspace(500, 2200, n), 3) * np.hanning(n) * 0.6
    elif kind == "catch":
        x = mix(burst(0.1, 200, 2500, 0.02, 0.7), marimba(1047 * j(0.02), 0.15, 0.2))
    elif kind == "drop":
        x = burst(0.25, 100, 2000, 0.03, 0.8) + tone(160 * j(), 0.25, 0.04, "sine", 0.5)
        x = np.concatenate([x, np.zeros(int(0.1 * SR))])
        add(x, burst(0.1, 200, 2500, 0.015, 0.25), int(0.12 * SR))
    elif kind == "fall":
        x = tone(800, 0.6, None, "tri", 0.3, f1=120) + burst(0.6, 200, 2000, 0.3, 0.1, a=0.05)
    elif kind == "give":
        x = buf(0.35)
        add(x, burst(0.1, 600, 4000, 0.03, 0.25, a=0.02), 0)
        add(x, marimba(1047, 0.15, 0.3), int(0.05 * SR))
        add(x, marimba(1568, 0.2, 0.3), int(0.12 * SR))
    elif kind == "climb":      # into the vent: hands on sheet metal
        x = buf(0.7)
        for k in range(3):
            add(x, step("metal", v * 3 + k) * 0.7, int((k * 0.16 + r.uniform(0, 0.02)) * SR))
        add(x, sweep_bp(noise(int(0.5 * SR)), np.full(int(0.5 * SR), 700.0), 4) * np.hanning(int(0.5 * SR)) * 0.15, int(0.1 * SR))
    elif kind == "code_ok":
        x = buf(0.6)
        for k, f in enumerate((1175, 1568, 2093)):
            add(x, chime(f, 0.35, 0.22, 0.15), int(k * 0.08 * SR))
        add(x, burst(0.1, 300, 2000, 0.02, 0.4), int(0.28 * SR))   # the bolt slides
    elif kind == "code_bad":
        x = buf(0.5)
        for k in range(2):
            add(x, lp(square(233, int(0.16 * SR)), 1200) * 0.25 * np.exp(-secs(int(0.16 * SR)) / 0.12), int(k * 0.2 * SR))
    elif kind == "beep":
        x = tone(1760, 0.09, 0.05, "sine", 0.35) + tone(3520, 0.09, 0.02, "sine", 0.05)
    elif kind == "mirror":
        n = int(0.45 * SR)
        x = sweep_bp(noise(n), np.geomspace(1500, 4000, n), 6) * np.hanning(n) * 0.3 + chime(2637, 0.45, 0.1)
    elif kind == "palm":
        n = int(0.6 * SR)
        x = tone(880, 0.5, None, "sine", 0.2, f1=1760)
        x = np.concatenate([x, np.zeros(n - len(x))]) + np.pad(chime(1760, 0.5, 0.25), (int(0.1 * SR), 0))[:n]
    elif kind == "swipe":
        n = int(0.2 * SR)
        x = np.concatenate([sweep_bp(noise(n), np.geomspace(2000, 5000, n), 2) * np.hanning(n) * 0.4, tone(1568, 0.12, 0.05, "sine", 0.3)])
    elif kind == "tape":
        n = int(0.8 * SR)
        x = burst(0.05, 1000, 5000, 0.005, 0.5)
        x = np.concatenate([x, np.zeros(n)])
        w = sweep_bp(noise(n), np.full(n, 2500.0), 3) * 0.08 + tone(60, 0.8, None, "sine", 0.1)[:n]
        add(x, w * np.linspace(0.3, 1, n), int(0.05 * SR))
    elif kind == "tape_end":
        n = int(0.6 * SR)
        x = tone(500, 0.5, None, "tri", 0.2, f1=90) + burst(0.5, 300, 2000, 0.2, 0.15)
        x = np.concatenate([x, np.zeros(int(0.1 * SR))])
        add(x, burst(0.06, 1000, 6000, 0.008, 0.5), int(0.48 * SR))
    elif kind == "fuse":
        x = burst(0.12, 800, 6000, 0.008, 0.7) + tone(300 * j(), 0.12, 0.02, "square", 0.08) + burst(0.12, 3000, 9000, 0.03, 0.08)
    elif kind == "power_off":
        x = tone(140, 1.2, None, "saw", 0.18, f1=25)
        x = lp(x, 900) + burst(1.2, 100, 1500, 0.08, 0.5)
    elif kind == "power_on":
        x = lp(tone(30, 1.0, None, "saw", 0.12, f1=140)[::-1][::-1], 900)
        x = np.concatenate([x * np.linspace(0, 1, len(x)) ** 0.5, np.zeros(int(0.3 * SR))])
        add(x, chime(1760, 0.3, 0.12), int(0.85 * SR))
        add(x, burst(0.05, 1000, 6000, 0.006, 0.5), 0)
    elif kind == "relay":
        x = burst(0.08, 1000, 6000, 0.005, 0.6) + tone(740 * j(), 0.08, 0.02, "tri", 0.2)
    elif kind == "relay_ok":
        x = buf(0.5)
        for k, f in enumerate((784, 988, 1319)):
            add(x, marimba(f, 0.25, 0.35), int(k * 0.08 * SR))
    elif kind == "relay_fail":
        x = tone(330, 0.4, None, "tri", 0.3, f1=150) + burst(0.4, 300, 2000, 0.04, 0.3)
    elif kind == "radio_on":    # a tiny tune from the transistor radio, lo-fi
        x = buf(1.6)
        mel = [74, 77, 81, 79, 77, 74, 72, 74]
        for k, m in enumerate(mel):
            add(x, I.vibes(m, 0.15, 0.6)[:int(0.5 * SR)], int((0.1 + k * 0.16) * SR))
            if k % 2 == 0:
                add(x, I.upright([38, 41, 45, 43][k // 2], 0.15, 0.8)[:int(0.4 * SR)], int((0.1 + k * 0.16) * SR))
        x = sat(bp(x, 300, 3500) * 2, 1.5) * 0.4 + bp(noise(len(x)), 2000, 6000) * 0.02
        add(x, burst(0.1, 1000, 6000, 0.05, 0.25), 0)
    elif kind == "radio_off":
        x = burst(0.12, 1000, 6000, 0.04, 0.3) + np.pad(burst(0.04, 800, 5000, 0.005, 0.5), (int(0.08 * SR), 0))[:int(0.12 * SR)]
    elif kind == "ring":
        x = burst(0.03, 2000, 8000, 0.003, 0.5)
        x = np.concatenate([x, np.zeros(int(0.3 * SR))])
        add(x, chime(1047 * j(0.02), 0.3, 0.2, 0.5), int(0.005 * SR))
    elif kind == "ring_back":
        x = buf(0.5)
        for k in range(6):
            add(x, burst(0.03, 1500, 6000, 0.004, 0.35 - k * 0.04), int(k * 0.06 * SR))
    elif kind == "chute":
        x = buf(0.7)
        add(x, sweep_bp(noise(int(0.25 * SR)), np.geomspace(1500, 400, int(0.25 * SR)), 3) * 0.2, 0)
        add(x, burst(0.2, 100, 1500, 0.03, 0.7) + chime(1568, 0.2, 0.0), int(0.25 * SR))
        add(x, chime(1568, 0.45, 0.25), int(0.27 * SR))
    elif kind == "scale_creak":
        x = world("creak", v) * 0.8
        x = lp(x, 1500)
    elif kind == "scale_tip":
        x = buf(1.0)
        add(x, burst(0.4, 100, 3000, 0.05, 0.8) + tone(110, 0.4, 0.1, "square", 0.08), 0)
        add(x, chime(1397, 0.8, 0.3, 0.4), int(0.08 * SR))
    elif kind == "huh":
        return guard("huh", v)
    elif kind == "chat":
        return guard("chat", v)
    elif kind == "radio":
        return radio_voice(v)
    elif kind == "static":
        n = int(0.45 * SR)
        x = bp(noise(n), 800, 5000) * (0.5 + 0.5 * (R(v, 4).random(n // 400 + 1).repeat(400)[:n] > 0.4)) * np.hanning(n) * 0.3
    elif kind == "alarm":       # a fat old bell ringer (2.4 s)
        n = int(2.4 * SR)
        t = secs(n)
        strikes = np.zeros(n)
        strikes[::int(SR / 22)] = 1.0
        bell = reson(strikes, 1240, 40) + reson(strikes, 2490, 50) * 0.5 + reson(strikes, 3720, 60) * 0.25
        x = bell / (np.max(np.abs(bell)) + 1e-9) * 0.6 * np.minimum(1, t / 0.02) * np.minimum(1, (2.4 - t) / 0.2)
        x += lp(strikes, 2000) * 0.2
    elif kind == "siren":       # police called: a radio blip then a distant whoop
        x = np.concatenate([radio_voice(v + 3) * 0.7, siren(2.0, far=True)[:, 0] * 0.6])
    elif kind == "ping":
        f = [1319, 988, 1568][v % 3]
        x = buf(0.6)
        add(x, chime(f, 0.5, 0.35), 0)
        add(x, chime(f * 1.5, 0.45, 0.15), int(0.07 * SR))
    elif kind == "paradox":    # an echo got caught: the loop wobbles
        n = int(1.1 * SR)
        t = secs(n)
        f = 440 * (1 + 0.06 * np.sin(2 * np.pi * 7 * t)) * np.exp(-t * 0.6)
        x = (sine(f, n) + 0.5 * sine(f * 1.5 * 1.02, n)) * np.exp(-t / 0.5) * 0.3
        x = delay(x, 0.09, 0.5, 0.5, 4000)
    elif kind == "echo_spawn":
        x = buf(1.2)
        for k, f in enumerate((880, 1109, 1319, 1760)):
            add(x, tone(f, 1.0, 0.35, "sine", 0.12, a=0.06), int(k * 0.05 * SR))
        x = delay(x, 0.12, 0.45, 0.5, 5000)
    elif kind == "pick_hit":
        x = burst(0.05, 2500, 9000, 0.004, 0.5) + tone(2200 * j(0.1), 0.05, 0.008, "sine", 0.2)
    elif kind == "pick_miss":
        n = int(0.2 * SR)
        x = sweep_bp(noise(n), np.geomspace(4000, 1500, n), 6) * np.hanning(n) * 0.3
    elif kind == "carry":       # the loot bag jingles as you walk
        x = buf(0.25)
        for k in range(3):
            fk = r.uniform(2500, 4200)
            add(x, mix((sine(fk, int(0.12 * SR)) * np.exp(-secs(int(0.12 * SR)) / 0.03)) * 0.08, burst(0.03, 2000, 7000, 0.004, 0.08)), int((k * 0.03 + r.uniform(0, 0.02)) * SR))
    elif kind == "cuffs":
        x = buf(0.5)
        for k in range(2):
            add(x, mix(burst(0.06, 2000, 8000, 0.006, 0.6), tone(2800 + k * 400, 0.08, 0.02, "sine", 0.15)), int(k * 0.12 * SR))
        add(x, burst(0.2, 1500, 6000, 0.05, 0.15), int(0.25 * SR))
    elif kind == "servo":       # camera motor (short, cut together at runtime)
        n = int(0.5 * SR)
        x = (saw(np.full(n, 190.0), n) * 0.2 + bp(noise(n), 1000, 4000) * 0.1)
        x = bp(x, 300, 3000) * np.sin(np.pi * secs(n) / 0.5) * 0.5
    # gadgets
    elif kind == "emp":
        n = int(0.8 * SR)
        t = secs(n)
        x = lp(saw(np.geomspace(2200, 60, n), n), 3000) * np.exp(-t / 0.3) * 0.3
        x += bp(noise(n), 2000, 8000) * (R(v).random(n // 200 + 1).repeat(200)[:n] > 0.5) * np.exp(-t / 0.25) * 0.25
        x += tone(50, 0.8, 0.3, "sine", 0.5)
    elif kind == "dart":
        x = mix(burst(0.06, 800, 6000, 0.012, 0.7), tone(1700, 0.15, 0.04, "sine", 0.15, f1=900))
    elif kind == "snore":
        x = np.concatenate([lp(burst(0.9, 100, 1500, 0.5, 0.3, a=0.3), 900), np.zeros(int(0.1 * SR))])
        add(x, voice([("u", 0.4, 120, 100, "h")], 0.9, 0.3, v=v) * 0.5, int(0.1 * SR))
        add(x, voice([("o", 0.25, 160, 220, "")], 1.0, 0.1, v=v) * 0.3, int(0.7 * SR))
    elif kind == "grapple":
        x = buf(0.9)
        add(x, burst(0.06, 1000, 7000, 0.008, 0.7), 0)
        n = int(0.6 * SR)
        add(x, sweep_bp(noise(n), np.geomspace(800, 3000, n), 4) * np.hanning(n) * 0.35, int(0.05 * SR))
        add(x, burst(0.08, 600, 5000, 0.01, 0.6), int(0.7 * SR))
    elif kind == "bang":
        x = burst(0.3, 80, 4000, 0.04, 1.0) + tone(140, 0.3, 0.06, "sine", 0.6) + chime(1800, 0.3, 0.08)
    elif kind == "skates":
        x = buf(0.6)
        for k in range(3):
            add(x, burst(0.04, 1500, 7000, 0.005, 0.4), int(k * 0.07 * SR))
        n = int(0.35 * SR)
        add(x, tone(500, 0.35, None, "sine", 0.12, f1=1400) * np.hanning(n), int(0.2 * SR))
    elif kind == "box":
        n = int(0.4 * SR)
        x = lp(noise(n), 1200) * np.exp(-secs(n) / 0.12) * 0.6 + burst(0.4, 80, 600, 0.04, 0.6)
    elif kind == "anchor":
        x = I.vibes(45, 0.8, 0.9)[:int(1.2 * SR)] * 1.2 + burst(1.2, 100, 1000, 0.05, 0.5)
        x = lp(x, 2500)
    elif kind == "veil":
        x = buf(1.0)
        for k, f in enumerate((1047, 1319, 1568, 2093, 2637)):
            add(x, tone(f, 0.6, 0.25, "sine", 0.1, a=0.08), int(k * 0.07 * SR))
        n = int(0.8 * SR)
        add(x, sweep_bp(noise(n), np.geomspace(1000, 6000, n), 5) * np.hanning(n) * 0.12, 0)
    elif kind == "magnet":
        x = lp(tone(60, 0.4, None, "saw", 0.3, f1=240), 1500)
        x = np.concatenate([x, np.zeros(int(0.2 * SR))])
        add(x, chime(1200, 0.3, 0.25), int(0.3 * SR))
    elif kind == "jam":
        n = int(0.8 * SR)
        x = bp(noise(n), 600, 5000) * 0.15 * np.hanning(n)
        for k in range(4):
            add(x, tone(2000, 0.06, 0.02, "square", 0.06), int(k * 0.17 * SR))
    elif kind == "goo":
        n = int(0.5 * SR)
        x = sweep_bp(noise(n), np.geomspace(1200, 200, n), 3) * np.exp(-secs(n) / 0.12) * 0.8 + tone(260, 0.5, 0.08, "sine", 0.4, f1=110)
    elif kind == "chirp":
        x = buf(0.3)
        for k in range(2):
            add(x, tone(2300 + k * 300, 0.08, 0.04, "sine", 0.3, f1=2900 + k * 300), int(k * 0.1 * SR))
    elif kind == "sniff":
        x = buf(0.5)
        for k in range(3 + v % 2):
            add(x, bp(noise(int(0.06 * SR)), 1500, 5000) * np.hanning(int(0.06 * SR)) * 0.4, int(k * 0.09 * SR))
    elif kind == "hoot":
        x = np.concatenate([voice([("u", 0.22, 420, 380, "h")], 0.8, 0.1, v=v), voice([("u", 0.3, 400, 330, "h")], 0.8, 0.1, v=v + 1)])
    elif kind == "drone_beep":
        x = buf(0.35)
        add(x, tone(1200, 0.1, 0.05, "square", 0.08, f1=1500), 0)
        add(x, tone(900, 0.12, 0.05, "square", 0.08), int(0.14 * SR))
        x = lp(x, 4000)
    else:
        raise KeyError(kind)
    return _mono_rev(fade(np.asarray(x, dtype=float), 0.0005, 0.02), 0.08)


# ------------------------------------------------------------------ loops: siren, alarm bell, hums, ambience

def siren(sec=4.0, far=False):
    n = int(sec * SR)
    t = secs(n)
    f = 700 + 280 * np.sin(2 * np.pi * t / 2.0 - np.pi / 2)           # wail, period 2 s
    x = tri(f, n) * 0.5 + square(f, n, 0.5) * 0.08
    x = bp(x, 400, 3500)
    if far:
        x = lp(x, 1400) * 0.7
        x = reverb(x, ir(1.6, 0.03, 3000, seed_=31), 0.8)[:n]
    else:
        x = np.stack([x, x], axis=1)
    return x


def laser_hum(sec=4.0):
    n = int(sec * SR)
    t = secs(n)
    x = sine(120, n) * 0.3 + sine(240, n) * 0.15 + sine(1800, n) * 0.02 * (1 + np.sin(2 * np.pi * 0.5 * t))
    x += bp(noise(n), 2000, 6000) * 0.01
    return x


def ambience(theme, sec=32.0):
    n = int(sec * SR)
    t = secs(n)
    rng = np.random.default_rng({"museum": 1, "bank": 2, "casino": 3, "docks": 4, "vent": 5, "hideout": 6}[theme])
    seed(500 + len(theme))
    L = np.zeros((n, 2))

    def stereo_noise(lo, hi, lvl):
        return np.stack([bp(pink(n), lo, hi), bp(pink(n), lo, hi)], axis=1) * lvl

    if theme == "museum":        # big hall air, a far clock, distant shuffles
        L += stereo_noise(40, 500, 0.06) + stereo_noise(500, 3000, 0.008)
        hall = ir(3.0, 0.03, 4000, seed_=41)
        dry = np.zeros(n)
        for k in range(12):
            at = rng.uniform(0, sec - 1)
            add(dry, step("marble", int(rng.integers(0, 50))) * 0.15, int(at * SR))
        for k in range(int(sec)):
            add(dry, I.rim(0.05) * 0.5, int((k + 0.5) * SR))
        L += reverb(lp(dry, 2500), hall, 1.0)[:n] * 0.7
    elif theme == "bank":        # HVAC and fluorescent tubes
        hum = sine(60, n) * 0.04 + sine(120, n) * 0.03 + sine(180, n) * 0.008
        L += stereo_noise(60, 900, 0.08) + np.stack([hum, hum], axis=1)
        buzz = bp(saw(np.full(n, 120.0), n), 200, 2500) * 0.004 * (1 + 0.5 * np.sin(2 * np.pi * 0.13 * t))
        L += np.stack([buzz * 0.6, buzz], axis=1)
    elif theme == "casino":      # murmur, slot jingles, chips
        bab = np.zeros(n)
        for k in range(30):
            at = rng.uniform(0, sec - 1.5)
            add(bab, guard("chat", int(rng.integers(0, 400))) * 0.25, int(at * SR))
        bab = lp(bab, 1800)
        L += reverb(bab, ir(1.8, 0.02, 3000, seed_=42), 1.2)[:n] * 0.5 + stereo_noise(100, 1500, 0.04)
        jing = np.zeros(n)
        for k in range(6):
            at = rng.uniform(0, sec - 2)
            base = int(rng.integers(76, 84))
            for i in range(6):
                add(jing, I.celesta(base + [0, 4, 7, 12, 7, 4][i], 0.1, 0.5) * 0.25, int((at + i * 0.09) * SR))
        for k in range(14):
            add(jing, world("coin", int(rng.integers(0, 40))) * 0.2, int(rng.uniform(0, sec - 0.5) * SR))
        L += reverb(jing, ir(1.5, 0.02, 5000, seed_=43), 0.8)[:n] * 0.6
    elif theme == "docks":       # water at the pilings, gulls, a far horn, creaking rope
        wv = np.zeros((n, 2))
        for ch in range(2):
            mod = 0.5 + 0.5 * np.sin(2 * np.pi * t / rng.uniform(3.5, 5.5) + rng.uniform(0, 6))
            mod = mod ** 2
            wv[:, ch] = lp(pink(n), 700) * (0.3 + 0.7 * mod) * 0.12 + bp(pink(n), 1500, 5000) * mod * 0.015
        L += wv + stereo_noise(30, 200, 0.05)
        gull = np.zeros(n)
        for k in range(5):
            at = rng.uniform(0, sec - 2)
            for i in range(int(rng.integers(2, 5))):
                m = int(0.25 * SR)
                f = np.concatenate([np.geomspace(1800, 2600, m // 3), np.geomspace(2600, 1400, m - m // 3)])
                g = sine(f, m) + 0.3 * sine(f * 2, m)
                g = bp(g, 1200, 5000) * np.hanning(m) * 0.05
                add(gull, g, int((at + i * 0.3) * SR))
        L += reverb(gull, ir(2.0, 0.03, 5000, seed_=44), 1.0)[:n] * 0.7
        hn = int(3.0 * SR)
        horn = (saw(np.full(hn, 73.4), hn) + saw(np.full(hn, 110.0), hn) * 0.6) * np.sin(np.pi * secs(hn) / 3.0) ** 0.5
        horn = lp(horn, 500) * 0.04
        h2 = np.zeros(n)
        add(h2, horn, int(sec * 0.6 * SR))
        L += reverb(h2, ir(3.0, 0.05, 2000, seed_=45), 1.5)[:n]
        cr = np.zeros(n)
        for k in range(3):
            add(cr, world("creak", int(rng.integers(0, 30))) * 0.12, int(rng.uniform(0, sec - 1) * SR))
        L += np.stack([cr * 0.4, cr], axis=1)
    elif theme == "vent":
        L += stereo_noise(100, 1200, 0.05)
        L[:, 0] = reson(L[:, 0], 420, 4) * 0.5 + L[:, 0]
        L[:, 1] = reson(L[:, 1], 560, 4) * 0.5 + L[:, 1]
    elif theme == "hideout":     # a cosy room: soft rain on the skylight, a warm room hum
        L += stereo_noise(200, 6000, 0.012) + stereo_noise(30, 200, 0.03)
        dr = np.zeros(n)
        for k in range(int(sec * 18)):
            add(dr, burst(0.02, 2000, 7000, 0.004, rng.uniform(0.01, 0.04)), int(rng.uniform(0, sec - 0.05) * SR))
        L += np.stack([dr, np.roll(dr, 997)], axis=1)
    return L


BANK = {}

for _k in ("move", "select", "back", "tab", "error", "confirm", "toggle", "locked", "toast", "stamp", "tick", "type", "open"):
    BANK["ui_" + _k] = (lambda v, k=_k: ui(k, v), {"move": 4, "select": 3, "back": 2, "tab": 3, "error": 2, "confirm": 2,
                                                    "toggle": 2, "locked": 2, "toast": 2, "stamp": 2, "tick": 3,
                                                    "type": 4, "open": 2}[_k])
for _s in SURF:
    BANK["step_" + _s] = (lambda v, s=_s: step(s, v), 6)
BANK["step_guard"] = (lambda v: step("concrete", v, heavy=True), 5)
for _d in range(10):
    BANK["key_%d" % _d] = (lambda v, d=_d: keytone(d), 1)
for _k in ("yay", "eep", "hey", "hmm", "cheer", "oops", "huff"):
    BANK["crew_" + _k] = (lambda v, k=_k: crew(k, v), 4)
BANK["guard_hey"] = (lambda v: guard("hey", v), 4)
WORLD = {"door": 3, "unlock": 3, "lever": 3, "button": 3, "keyturn": 2, "rattle": 3, "clunk": 3, "creak": 3, "click": 3,
         "hum": 1, "grab": 4, "coin": 3, "throw": 3, "catch": 3, "drop": 4, "fall": 1, "give": 2, "climb": 3,
         "code_ok": 1, "code_bad": 1, "beep": 1, "mirror": 2, "palm": 1, "swipe": 2, "tape": 1, "tape_end": 1,
         "fuse": 3, "power_off": 1, "power_on": 1, "relay": 3, "relay_ok": 1, "relay_fail": 1, "radio_on": 1,
         "radio_off": 2, "ring": 3, "ring_back": 1, "chute": 2, "scale_creak": 2, "scale_tip": 1, "huh": 4,
         "chat": 6, "radio": 4, "static": 3, "alarm": 1, "siren": 1, "ping": 3, "paradox": 1, "echo_spawn": 1,
         "pick_hit": 4, "pick_miss": 3, "carry": 4, "cuffs": 2, "emp": 2, "dart": 3, "snore": 2, "grapple": 2,
         "bang": 3, "skates": 2, "box": 3, "anchor": 2, "veil": 1, "magnet": 2, "jam": 1, "goo": 3, "chirp": 3,
         "sniff": 3, "hoot": 2, "drone_beep": 2}
for _k, _nv in WORLD.items():
    BANK[_k] = (lambda v, k=_k: world(k, v), _nv)

LOOPS = {
    "loop_siren_near": lambda: siren(4.5, far=False),
    "loop_siren_far": lambda: siren(4.5, far=True),
    "loop_laser": lambda: np.stack([laser_hum(4.5)] * 2, axis=1),
    "loop_servo": lambda: np.stack([np.tile(world("servo", 0)[:int(0.5 * SR)], 9)] * 2, axis=1),
}
for _th in ("museum", "bank", "casino", "docks", "vent", "hideout"):
    LOOPS["amb_" + _th] = (lambda th=_th: ambience(th, 32.5))
