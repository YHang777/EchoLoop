"""Echo Loop score: a small spy-jazz band, composed in code.

Every cue shares the "echo motif" (a falling minor phrase answered by its own delay), the
same band and the same rooms, so the menus, the hideout and all four heists sound like one
score. Heist cues are three synchronised stems (calm, tension, chase) of equal length that
the game layers on the beat.
"""
import numpy as np

import instruments as I
from dsp import (SR, add, compress, delay, fold, ir, limit, loop_reverb, lp, hp, midi_hz, normalise,
                 pan, reverb, seed, stereo, secs, noise, sine, saw, fade, sweep_lp)

Q = {
    "m7": [0, 3, 7, 10], "m9": [0, 3, 7, 10, 14], "mM7": [0, 3, 7, 11], "m6": [0, 3, 7, 9],
    "maj7": [0, 4, 7, 11], "maj9": [0, 4, 7, 11, 14], "6": [0, 4, 7, 9], "7": [0, 4, 7, 10],
    "7b9": [0, 4, 7, 10, 13], "7alt": [0, 4, 10, 13, 15], "m7b5": [0, 3, 6, 10], "sus": [0, 5, 7, 10],
    "dim": [0, 3, 6, 9],
}

# The echo motif: (semitones above the tonic, beat, length in beats)
MOTIF = [(12, 0.0, 0.5), (10, 0.5, 0.5), (7, 1.0, 1.0), (3, 2.5, 0.5), (5, 3.0, 0.75), (2, 3.75, 1.25)]


class Song:
    def __init__(self, bpm, bars, prog, key, swing=0.0):
        self.bpm, self.bars, self.prog, self.key, self.swing = bpm, bars, prog, key, swing
        self.beat = 60.0 / bpm
        self.n = int(round(bars * 4 * self.beat * SR))

    def chord(self, bar):
        r, q = self.prog[bar % len(self.prog)]
        return r, Q[q]

    def t(self, b):
        """Beat -> seconds, with swing on the off-beat eighths."""
        whole = np.floor(b)
        fr = b - whole
        if abs(fr - 0.5) < 1e-6:
            fr = 0.5 + self.swing * 0.5
        return (whole + fr) * self.beat


class Track:
    """One stem being built: notes go in as (instrument, args), rendered at once."""

    def __init__(self, song):
        self.song = song
        self.buf = np.zeros((song.n + 6 * SR, 2))

    def note(self, fn, m, beat, dur_beats, vel=1.0, p=0.0, gain=1.0, human=0.006, **kw):
        s = self.song
        jitter = np.random.default_rng(int(beat * 1000 + m * 7)).normal(0, human)
        t0 = max(0.0, s.t(beat) + jitter)
        x = fn(m, dur_beats * s.beat, vel, **kw) * gain
        add(self.buf, pan(x, p), int(t0 * SR))

    def hit(self, fn, beat, vel=1.0, p=0.0, gain=1.0, human=0.004, **kw):
        s = self.song
        jitter = np.random.default_rng(int(beat * 977)).normal(0, human)
        x = fn(vel=vel, **kw) * gain
        add(self.buf, pan(x, p), int(max(0.0, s.t(beat) + jitter) * SR))

    def loop(self, room, wet):
        body = fold(self.buf, self.song.n)
        return loop_reverb(body, room, wet)


ROOM_CLUB = None
ROOM_HALL = None


def rooms():
    global ROOM_CLUB, ROOM_HALL
    if ROOM_CLUB is None:
        ROOM_CLUB = ir(1.3, 0.012, 7000, seed_=11)
        ROOM_HALL = ir(2.4, 0.02, 6000, seed_=12)


# ------------------------------------------------------------------ parts

def voicing(root, q, low=52, high=67):
    """Rootless-ish close voicing between low and high."""
    notes = []
    for iv in q[1:] if len(q) > 3 else q:
        m = root + iv
        while m < low:
            m += 12
        while m > high:
            m -= 12
        notes.append(m)
    return sorted(set(notes))


def walking(tr, song, bars, fn=I.upright, which=(0, 1, 2, 3), vel=0.9, low=36):
    """Walking quarter notes. `which` picks the beats this stem plays (others come from a sibling stem)."""
    for bar in bars:
        r, q = song.chord(bar)
        nr, _ = song.chord(bar + 1)
        r = low + (r - low) % 12
        nr = low + (nr - low) % 12
        line = [r, r + q[2] if q[2] < 12 else r + 7, r + q[1] + (12 if bar % 2 else 0), nr + (1 if (bar % 3) else -1)]
        line[2] = r + q[1] if line[2] - r > 14 else line[2]
        for b in which:
            tr.note(fn, line[b], bar * 4 + b, 0.95, vel * (1.0 if b == 0 else 0.85), p=-0.05)


def half_bass(tr, song, bars, fn=I.upright, vel=0.9, low=36):
    for bar in bars:
        r, q = song.chord(bar)
        r = low + (r - low) % 12
        tr.note(fn, r, bar * 4, 1.9, vel, p=-0.05)
        tr.note(fn, r + 7, bar * 4 + 2, 1.9, vel * 0.85, p=-0.05)


def funk_line(tr, song, bars, vel=0.9, low=40, sparse=False):
    pat = [(0, 0, 0.5), (0.75, 12, 0.25), (1.5, 0, 0.25), (2.0, 7, 0.5), (2.75, 10, 0.25), (3.25, 12, 0.25), (3.5, 0, 0.4)]
    for bar in bars:
        r, q = song.chord(bar)
        r = low + (r - low) % 12
        for b, iv, d in pat:
            if sparse and b not in (0, 2.0, 3.5):
                continue
            tr.note(I.funk_bass, r + (q[2] if iv == 7 else iv), bar * 4 + b, d, vel * (1.0 if b == 0 else 0.8))


def bossa_bass(tr, song, bars, vel=0.85, low=36):
    for bar in bars:
        r, q = song.chord(bar)
        r = low + (r - low) % 12
        tr.note(I.upright, r, bar * 4, 1.4, vel)
        tr.note(I.upright, r + 7, bar * 4 + 1.5, 0.5, vel * 0.8)
        tr.note(I.upright, r + 7, bar * 4 + 2, 1.4, vel * 0.85)
        tr.note(I.upright, r, bar * 4 + 3.5, 0.5, vel * 0.8)


def comp(tr, song, bars, fn=I.piano, rhythm=((0, 1.4), (1.5, 0.4)), vel=0.6, low=52, high=67, p=0.25, gain=1.0):
    for bar in bars:
        r, q = song.chord(bar)
        v = voicing(r, q, low, high)
        for b, d in rhythm:
            for i, m in enumerate(v):
                tr.note(fn, m, bar * 4 + b, d, vel * (0.9 + 0.1 * (i == len(v) - 1)), p=p, gain=gain / np.sqrt(len(v)))


def pads(tr, song, bars, vel=0.5, low=50, high=66, trem=0.0, bright=1500, p=0.0):
    for bar in bars:
        r, q = song.chord(bar)
        for i, m in enumerate(voicing(r, q, low, high)):
            tr.note(I.pad, m, bar * 4, 4.0, vel, p=(-0.5 + i * 0.33) * 0.8 + p, human=0, trem=trem, bright=bright, att=0.35,
                    rel=0.5)


def motif(tr, song, bar, fn=I.vibes, octave=0, vel=0.7, p=0.35, invert=False, gain=1.0):
    for iv, b, d in MOTIF:
        m = song.key + iv + 12 * octave
        if invert:
            m = song.key + 12 * octave + (12 - iv)
        tr.note(fn, m, bar * 4 + b, d, vel, p=p, gain=gain)


def stabs(tr, song, bars, hits=((0, 0.4), (2.5, 0.35)), vel=0.85, low=55, high=72, p=-0.2, mute=False, gain=1.0):
    for bar in bars:
        r, q = song.chord(bar)
        v = voicing(r, q, low, high)
        for b, d in hits:
            for i, m in enumerate(v):
                tr.note(I.brass, m, bar * 4 + b, d, vel, p=p + (i - 1) * 0.15, gain=gain / np.sqrt(len(v)), mute=mute)


# drum patterns

def swing_ride(tr, song, bars, vel=0.7, hats=True, brushes=False):
    for bar in bars:
        for b in range(4):
            tr.hit(I.ride, bar * 4 + b, vel * (0.85 if b % 2 == 0 else 1.0), p=0.35)
            if b in (1, 3):
                tr.hit(I.ride, bar * 4 + b + 0.5, vel * 0.6, p=0.35)
                if hats:
                    tr.hit(I.hat, bar * 4 + b, vel * 0.7, p=-0.3)
            if brushes:
                tr.hit(I.brush_tap, bar * 4 + b + 0.5, vel * 0.5, p=0.1)


def brush_kit(tr, song, bars, vel=0.7, kick=True):
    for bar in bars:
        for b in range(4):
            tr.note(lambda m, d, v: I.brush_sweep(d, v), 0, bar * 4 + b, 0.9, vel, p=0.15, human=0)
            if b in (1, 3):
                tr.hit(I.brush_tap, bar * 4 + b, vel * 0.9, p=0.05)
            tr.hit(I.brush_tap, bar * 4 + b + 0.5, vel * 0.45, p=0.2)
        if kick:
            tr.hit(I.kick, bar * 4, vel * 0.45, tight=True)
            tr.hit(I.kick, bar * 4 + 2.5, vel * 0.3, tight=True)


def funk_kit(tr, song, bars, vel=0.85, fill_every=4):
    for bar in bars:
        base = bar * 4
        for k in (0, 1.75, 2.5):
            tr.hit(I.kick, base + k, vel * (1.0 if k == 0 else 0.8), tight=True)
        for k in (1, 3):
            tr.hit(I.snare, base + k, vel)
        for k in (0.75, 2.25, 3.75):
            tr.hit(I.snare, base + k, vel * 0.5, ghost=True)
        for h in range(8):
            tr.hit(I.hat, base + h * 0.5, vel * (0.8 if h % 2 == 0 else 0.5), p=-0.3, open_=(h == 7))
        if fill_every and bar % fill_every == fill_every - 1:
            for i, m in enumerate((52, 48, 45, 41)):
                tr.hit(lambda vel, m=m: I.tom(m, vel), base + 3 + i * 0.25, vel * 0.8, p=0.4 - i * 0.25)


def drive_kit(tr, song, bars, vel=0.9, crash_first=True):
    """Chase: a driving two-beat with 8th-note hats and tom pickups."""
    for bar in bars:
        base = bar * 4
        for k in (0, 2, 2.5):
            tr.hit(I.kick, base + k, vel, tight=True)
        for k in (1, 3):
            tr.hit(I.snare, base + k, vel)
        for h in range(8):
            tr.hit(I.hat, base + h * 0.5, vel * (0.85 if h % 2 else 0.6), p=-0.3)
        if bar % 4 == 0 and crash_first:
            tr.hit(I.crash, base, vel * 0.8, p=0.4)
        if bar % 2 == 1:
            for i, m in enumerate((50, 45)):
                tr.hit(lambda vel, m=m: I.tom(m, vel), base + 3.5 + i * 0.25, vel * 0.7, p=-0.3 + i * 0.6)


def bossa_kit(tr, song, bars, vel=0.6):
    clave = [0, 0.75, 1.5, 2.5, 3.0]
    for bar in bars:
        base = bar * 4
        for k in clave if bar % 2 == 0 else [0.5, 1.5, 2.25, 3.0]:
            tr.hit(I.rim, base + k, vel * 0.7, p=0.2)
        for h in range(8):
            tr.hit(I.shaker, base + h * 0.5, vel * (0.8 if h % 2 else 0.5), p=-0.35)
        tr.hit(I.kick, base, vel * 0.5, tight=True)
        tr.hit(I.kick, base + 1.5, vel * 0.35, tight=True)
        tr.hit(I.kick, base + 2, vel * 0.5, tight=True)
        tr.hit(I.kick, base + 3.5, vel * 0.35, tight=True)


def tension_perc(tr, song, bars, vel=0.6, timp=None):
    for bar in bars:
        base = bar * 4
        for h in range(16):
            tr.hit(I.shaker, base + h * 0.25, vel * (0.7 if h % 4 == 0 else 0.35), p=0.4)
        tr.hit(I.rim, base + 1.5, vel * 0.6, p=-0.2)
        tr.hit(I.rim, base + 3, vel * 0.5, p=-0.2)
        if timp is not None:
            tr.hit(lambda vel: I.timpani(timp, vel), base, vel * 0.8)
            if bar % 2:
                tr.hit(lambda vel: I.timpani(timp, vel), base + 3.5, vel * 0.5)


def tick(tr, song, bars, vel=0.35):
    for bar in bars:
        for h in range(8):
            tr.hit(I.rim, bar * 4 + h * 0.5, vel * (1.0 if h % 2 == 0 else 0.55), p=0.3 if h % 2 else -0.3)


# ------------------------------------------------------------------ mastering

def master(x, target, loop=True):
    x = compress(x, -14, 2.0, 0.01, 0.2)
    x = normalise(x, target, ceiling=-1.0)
    return x if loop else fade(x, 0.0, 0.05)


def master_group(stems, target):
    """Normalise a set of synchronised stems together: their full sum hits target."""
    from dsp import lufs
    # balance first: each layer must be clearly audible on its own (calm, then tension, then chase)
    balance = [-20.0, -21.0, -19.5][:len(stems)]
    stems = [s * 10 ** ((bt - lufs(s)) / 20) for s, bt in zip(stems, balance)]
    total = sum(stems)
    g = 10 ** ((target - lufs(total)) / 20)
    out = []
    for s in stems:
        y = s * g
        if np.max(np.abs(y)) > 0.89:
            y = limit(y, -1.0)
        out.append(y)
    peak = np.max(np.abs(sum(out)))
    if peak > 0.97:                                    # keep the full mix from clipping too
        out = [o * 0.97 / peak for o in out]
    return out
