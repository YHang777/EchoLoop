"""The recorded band: helpers for writing the score on sampled (CC0) instruments.

    Part(song)                    one stem being built, like music.Track but for sampler instruments
      .play(inst, m, beat, beats, vel, ...)
      .hit(inst, key, beat, vel, ...)
    tune("D5/1 F5/.5 r/.5 ...")   a melody written as note/beats tokens -> [(midi, beat, beats, accent)]
    chord("Gm7")                  -> (root MIDI 48..59, intervals)
    voice(root, iv, low, high)    a close voicing between low and high

Every part is written note by note in cues.py / interactive.py; nothing here generates music.
"""
import os

import numpy as np

import music as M
import sampler
from dsp import SR, add

_PC = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def nm(s):
    """'F#4' / 'Bb3' / 'C5' -> MIDI (C4 = 60)."""
    pc = _PC[s[0]]
    i = 1
    while i < len(s) and s[i] in "#b":
        pc += 1 if s[i] == "#" else -1
        i += 1
    return pc + 12 * (int(s[i:]) + 1)


def tune(text, start=0.0):
    """'D5/1 F5/.5 r/.5 A5/2!' -> [(midi, beat, beats, accent)]; r is a rest, ! an accent,
    a chord of notes joins them with '+' (D5+F5/1)."""
    out, b = [], start
    for tok in text.split():
        acc = tok.endswith("!")
        tok = tok.rstrip("!")
        n, d = tok.split("/")
        d = float(d)
        if n != "r":
            for one in n.split("+"):
                out.append((nm(one), b, d, acc))
        b += d
    return out


def tune_len(text):
    return sum(float(t.rstrip("!").split("/")[1]) for t in text.split())


_Q = dict(M.Q)
_Q.update({"": [0, 4, 7], "m": [0, 3, 7], "sus4": [0, 5, 7], "add9": [0, 4, 7, 14], "m(add9)": [0, 3, 7, 14],
           "6/9": [0, 4, 7, 9, 14], "dim7": [0, 3, 6, 9], "aug": [0, 4, 8]})


def chord(sym):
    """'F', 'Dm7', 'C7b9', 'Bbmaj7', 'F#m7b5' ... -> (root MIDI in 48..59, intervals)."""
    r = 48 + _PC[sym[0]]
    q = sym[1:]
    if q[:1] in ("b", "#"):
        r += -1 if q[0] == "b" else 1
        q = q[1:]
    if r < 48:
        r += 12
    if r > 59:
        r -= 12
    return r, _Q[q]


def voice(root, iv, low=55, high=67, skip_root=True):
    out = []
    for i in (iv[1:] if skip_root and len(iv) > 3 else iv):
        m = root + i
        while m < low:
            m += 12
        while m > high:
            m -= 12
        out.append(m)
    return sorted(set(out))


def bass_note(root, low=36):
    """The chord root in the octave from `low`."""
    return low + (root - low) % 12


def _pan(x, p):
    a = (p + 1) * np.pi / 4
    return x * np.array([np.cos(a), np.sin(a)]) * np.sqrt(2)


_pn = []


def _piano_norm():
    """The upright piano level-matched like the sampler's band (-18 dBFS RMS, a mid note at 0.7)."""
    if not _pn:
        ref = sampler.piano(60, 1.0, 0.7)
        _pn.append(10 ** (-18 / 20) / (np.sqrt(np.mean(ref[:int(0.3 * SR)] ** 2)) + 1e-9))
    return _pn[0]


class Part:
    """One stem: sampled notes placed on the song's (swung) beat grid, folded into a seamless loop."""

    def __init__(self, song):
        self.song = song
        self.buf = np.zeros((song.n + 8 * SR, 2))
        self.count = 0

    def at(self, beat, human, seed):
        jit = np.random.default_rng(int(beat * 1000 + seed * 7) & 0x7FFFFFFF).normal(0, human) if human else 0.0
        return int(max(0.0, self.song.t(beat) + jit) * SR)

    def play(self, inst, m, beat, beats, vel=0.6, p=0.0, gain=1.0, release=0.3, human=0.006, ring=False, cap=8.0):
        """A note of `beats` beats (ring=True: let it ring out, for plucks and mallets)."""
        dur = None if ring else beats * self.song.beat
        self.count += 1
        x = sampler.note(inst, m, dur, vel, release, pick=self.count, cap=cap)
        add(self.buf, _pan(x, p) * gain, self.at(beat, human, m))

    def hit(self, inst, key, beat, vel=0.6, p=0.0, gain=1.0, human=0.004, cap=4.0):
        self.count += 1
        x = sampler.hit(inst, key, vel, pick=self.count, cap=cap)
        add(self.buf, _pan(x, p) * gain, self.at(beat, human, 3))

    def piano(self, m, beat, beats, vel=0.5, p=0.0, gain=1.0, release=0.35, human=0.006):
        x = sampler.piano(m, beats * self.song.beat, vel, release=release)
        add(self.buf, _pan(x, p) * gain * _piano_norm(), self.at(beat, human, m))

    def line(self, inst, notes, beat0=0.0, vel=0.55, legato=1.0, p=0.0, gain=1.0, accent=0.12, **kw):
        for m, b, d, acc in notes:
            self.play(inst, m, beat0 + b, d * legato, vel + (accent if acc else 0.0), p=p, gain=gain, **kw)

    def loop(self, room, wet):
        body = M.fold(self.buf, self.song.n)
        return M.loop_reverb(body, room, wet)


class Moved(Part):
    """A Part played `shift` semitones away (pitched notes only; percussion hits stay put)."""

    def __init__(self, song, shift):
        super().__init__(song)
        self.shift = shift

    def play(self, inst, m, *a, **kw):
        super().play(inst, m + self.shift, *a, **kw)

    def piano(self, m, *a, **kw):
        super().piano(m + self.shift, *a, **kw)


def mix(parts, room, wet):
    """Sum of (part, level[, wet scale]) through the room. A level below zero is the part's own
    loudness in LUFS (the balance is set by ear-agnostic numbers: tune, then accompaniment,
    then colour); zero or above is a plain gain."""
    out = 0
    for i, e in enumerate(parts):
        pt, g = e[0], e[1]
        w = wet * (e[2] if len(e) > 2 else 1.0)
        y = pt.loop(room, w)
        if g < 0:
            from dsp import lufs
            y = y * 10 ** ((g - lufs(y)) / 20) if np.abs(y).max() > 0 else y
        else:
            y = y * g
        if os.environ.get("ECHOLOOP_MIXLOG"):             # the balance, for checking a mix by numbers
            from dsp import lufs
            print("  part %d: %.1f LUFS, peak %.2f" % (i, lufs(y), np.abs(y).max()))
        out = out + y
    return out


# ------------------------------------------------------------------ written patterns
#
# Rhythms are written as step strings, one character a step (8 steps = eighths, 16 = sixteenths
# of a 4/4 bar; 6 / 12 = triplets). '.' is a rest; the other characters say what plays.

def _kit(piece):
    if piece in sampler.PERC:
        return "perc"
    return {"h": "hat", "s": "shaker", "b": "block"}.get(piece[0], "bongo") if piece in sampler.KIT else None


def drums(part, b, rows, vel=1.0, p=None, human=0.004):
    """rows: {piece: "X.x.o..."}: X accent (0.62), x normal (0.42), o ghost (0.22)."""
    pans = {"hat": -0.3, "shaker": 0.35, "block": 0.4, "bongo": -0.25}
    for piece, row in rows.items():
        inst = _kit(piece)
        step = 4.0 / len(row)
        for k, c in enumerate(row):
            if c == ".":
                continue
            v = {"X": 0.62, "x": 0.42, "o": 0.22}[c] * vel
            pp = p if p is not None else pans.get(inst, 0.1 if piece.startswith(("snare", "kick")) else 0.3)
            part.hit(inst, piece, b + k * step, v, p=pp, human=human)


def bassline(part, inst, b, row, root, iv, nxt=None, vel=0.55, low=36, p=-0.05, ring=True, legato=0.95, cap=3.0, **kw):
    """row characters: R root, 3 third, 5 fifth, 6 sixth, 7 seventh, 8 octave, 9 ninth, L the fifth
    below, a / A a half step below / above the next chord's root, '-' holds; capitals of R/L
    (and every note on a step 0) are accented."""
    lo = bass_note(root, low)
    nlo = bass_note(nxt, low) if nxt is not None else lo
    third = iv[1]
    seventh = iv[3] if len(iv) > 3 and iv[3] < 12 else 10
    sixth = 9 if third == 4 else 9
    step = 4.0 / len(row)
    k = 0
    while k < len(row):
        c = row[k]
        if c in ".-":
            k += 1
            continue
        n = 1
        while k + n < len(row) and row[k + n] == "-":
            n += 1
        m = {"R": lo, "r": lo, "3": lo + third, "5": lo + 7, "6": lo + sixth, "7": lo + seventh, "8": lo + 12,
             "9": lo + 14, "L": lo - 5, "l": lo - 5, "a": nlo - 1, "A": nlo + 1}[c]
        acc = c in "RL" or k == 0
        part.play(inst, m, b + k * step, n * step * legato, vel * (1.0 if acc else 0.82), p=p, ring=ring, cap=cap, **kw)
        k += n


def osti(part, inst, b, tones, row, vel=0.4, p=0.0, legato=0.9, ring=False, cap=3.0, spread=0.0, **kw):
    """A written ostinato over chord tones: digits index `tones` (low to high; 0-9, past the end
    continues an octave up), '-' holds, '.' rests, a capital-free row; '+' after a digit accents."""
    ext = [t + 12 * o for o in range(5) for t in tones]
    steps = [c for c in row if c != "+"]
    step = 4.0 / len(steps)
    acc = set()
    j = -1
    for c in row:
        if c == "+":
            acc.add(j)
        else:
            j += 1
    for k, c in enumerate(steps):
        if not c.isdigit():
            continue
        n = 1
        while k + n < len(steps) and steps[k + n] == "-":
            n += 1
        m = ext[int(c)]
        pp = p + spread * (int(c) / 4.0 - 0.5)
        part.play(inst, m, b + k * step, n * step * legato, vel * (1.25 if k in acc else 1.0), p=pp, ring=ring, cap=cap, **kw)


def comp(part, inst, b, notes, hits, vel=0.35, p=0.1, ring=False, roll=0.0, cap=6.0, **kw):
    """Chords: hits = [(beat, beats[, vel scale])], every note of `notes` together (or rolled)."""
    for h in hits:
        bt, d = h[0], h[1]
        sc = h[2] if len(h) > 2 else 1.0
        for i, m in enumerate(notes):
            part.play(inst, m, b + bt + roll * i, d, vel * sc / np.sqrt(max(1, len(notes)) / 2.0),
                      p=p + 0.12 * (i - len(notes) / 2), ring=ring, cap=cap, **kw)


def motif(key, octave=0, invert=False, major=False):
    """The score's echo motif (music.MOTIF) as tune() notes from the tonic `key`."""
    out = []
    for iv, bt, d in M.MOTIF:
        if major:
            iv = {12: 12, 10: 11, 7: 7, 3: 4, 5: 5, 2: 2}[iv]
        m = key + 12 * octave + ((12 - iv) if invert else iv)
        out.append((m, bt, d, bt == 0.0))
    return out
