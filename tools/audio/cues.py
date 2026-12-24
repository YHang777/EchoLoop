"""The cues of the score (see music.py for the band and the parts)."""
import numpy as np

import instruments as I
import music as M
from dsp import SR, add, delay, fade, hp, lp, midi_hz, noise, pan, reverb, saw, secs, sine, stereo, sweep_lp

MUSIC_LUFS = -16.0
STING_LUFS = -14.0


def _echo(song, x, wet=0.28):
    """The motif's signature: a dotted-eighth echo."""
    return delay(x, song.beat * 0.75, fb=0.4, mix=wet, tone=3000)


# ------------------------------------------------------------------ menus

_TRI = {"": [0, 4, 7], "m": [0, 3, 7], "7": [0, 4, 7, 10], "maj7": [0, 4, 7, 11], "m7": [0, 3, 7, 10],
        "m6": [0, 3, 7, 9]}


def _chord(name):
    """'F', 'Dm', 'C7', 'Bbmaj7', 'F#m' ... -> (root MIDI in octave 3, intervals)."""
    notes = {"C": 48, "D": 50, "E": 52, "F": 53, "G": 55, "A": 57, "B": 59}
    r = notes[name[0]]
    q = name[1:]
    if q[:1] in ("b", "#"):
        r += -1 if q[0] == "b" else 1
        q = q[1:]
    return r, _TRI[q]


def title():
    """Title and online lobby: a light, cute piano waltz on a real acoustic piano (FreePats
    Upright Piano KW, CC0; tools/audio/sampler.py). 3/4 at 138 bpm, F major, 72 bars (about
    94 s). The user asked that the rhythm not repeat within the loop, so every section has its
    own left hand and melody rhythm:
      A  (16) oom-pah-pah, a singing tune of long and short notes
      B  (16) rolling broken-chord eighths, a flowing tune in D minor
      C  (16) quiet: rolled chords held with the pedal, a tender high tune of long notes
      D  (8)  a bouncy bridge: off-beat chords and a staccato skipping tune
      A' (16) the opening again, the oom-pah split into "pah-pa pah", the tune ornamented, the
              last bar a C7 that leads back round to the top.
    No drums, horns or synths."""
    import sampler
    SECTIONS = [
        ("A", "F F Gm C7 Gm C7 F F F Dm Bb Bb F C7 F F"),
        ("B", "Dm Dm Bb Bb Gm Gm A7 A7 Dm Dm Bb C F Dm Gm C7"),
        ("C", "Bb F Gm C Am Dm Gm7 C7 Bbmaj7 Am7 Gm7 C7 F Dm G7 C7"),
        ("D", "F F7 Bb Bbm F D7 Gm7 C7"),
        ("A2", "F F Gm C7 Gm C7 F F F Dm Bb Bb F C7 F C7"),
    ]
    TUNE = {
        "A": [(72, 0, 2), (69, 2, 1), (77, 3, 3), (74, 6, 1), (72, 7, 1), (70, 8, 1), (72, 9, 2), (67, 11, 1),
              (70, 12, 2), (74, 14, 1), (76, 15, 1.5), (74, 16.5, 0.5), (72, 17, 1), (69, 18, 1), (72, 19, 1),
              (77, 20, 1), (76, 21, 1), (77, 22, 2), (81, 24, 2), (79, 26, 1), (77, 27, 2), (74, 29, 1),
              (74, 30, 1), (77, 31, 1), (74, 32, 1), (70, 33, 3), (72, 36, 2), (69, 38, 1), (70, 39, 1),
              (72, 40, 1), (76, 41, 1), (77, 42, 3), (72, 47.5, 0.5)],
        "B": [(74, 0, 0.5), (76, 0.5, 0.5), (77, 1, 1), (74, 2, 1), (81, 3, 2), (77, 5, 1), (79, 6, 0.5),
              (77, 6.5, 0.5), (74, 7, 1), (70, 8, 1), (74, 9, 3), (70, 12, 0.5), (72, 12.5, 0.5), (74, 13, 1),
              (79, 14, 1), (77, 15, 1), (74, 16, 2), (73, 18, 1), (76, 19, 1), (79, 20, 1), (77, 21, 2),
              (76, 23, 1), (74, 24, 0.5), (76, 24.5, 0.5), (77, 25, 1), (81, 26, 1), (81, 27, 2), (77, 29, 1),
              (79, 30, 1), (77, 31, 1), (74, 32, 1), (76, 33, 1), (79, 34, 2), (77, 36, 1.5), (76, 37.5, 0.5),
              (77, 38, 1), (81, 39, 2), (77, 41, 1), (79, 42, 1), (77, 43, 1), (74, 44, 1), (76, 45, 2),
              (72, 47, 1)],
        "C": [(77, 0, 3), (81, 3, 2), (79, 5, 1), (82, 6, 3), (79, 9, 3), (76, 12, 2), (72, 14, 1), (77, 15, 3),
              (79, 18, 1), (77, 19, 1), (74, 20, 1), (76, 21, 3), (81, 24, 2), (77, 26, 1), (79, 27, 2),
              (76, 29, 1), (77, 30, 1), (74, 31, 1), (70, 32, 1), (72, 33, 3), (69, 36, 1), (72, 37, 1),
              (77, 38, 1), (81, 39, 3), (79, 42, 1), (77, 43, 1), (74, 44, 1), (76, 45, 2), (79, 47, 1)],
        "D": [(72, 0, 0.5), (77, 1, 0.5), (81, 2, 0.5), (75, 3, 0.5), (77, 3.5, 0.5), (81, 4, 0.5), (84, 5, 0.5),
              (82, 6, 1), (77, 7, 0.5), (74, 8, 0.5), (73, 9, 1), (77, 10, 1), (80, 11, 1), (81, 12, 0.5),
              (79, 12.5, 0.5), (77, 13, 1), (72, 14, 1), (78, 15, 1), (81, 16, 1), (84, 17, 1), (82, 18, 1),
              (79, 19, 1), (77, 20, 1), (76, 21, 1), (79, 22, 1), (72, 23, 1)],
    }
    # A': the opening tune, its long notes turned (note, the scale step above, note), its last two
    # bars rewritten to fall to C7
    scale = [65, 67, 69, 70, 72, 74, 76, 77, 79, 81, 82, 84, 86]
    a2 = []
    for m, bt, d in TUNE["A"]:
        if bt >= 42:
            continue
        bar = int(bt // 3)
        if d >= 2 and bar % 2 == 0 and m in scale:
            up = scale[scale.index(m) + 1]
            a2 += [(m, bt, 1), (up, bt + 1, 0.5), (m, bt + 1.5, d - 1.5)]
        else:
            a2.append((m, bt, d))
    a2 += [(77, 42, 2), (76, 44, 1), (74, 45, 1), (70, 46, 1), (67, 47, 1)]
    TUNE["A2"] = a2

    bars = sum(len(c.split()) for _, c in SECTIONS)             # 72
    s = M.Song(138, bars * 3 // 4, [(53, "maj7")], key=65)
    M.rooms()
    lh, rh = M.Track(s), M.Track(s)

    def play(tr, m, beat, dur, vel, release=0.35, human=0.006):
        jit = np.random.default_rng(int(beat * 1000 + m * 7)).normal(0, human)
        x = sampler.piano(m, dur * s.beat, vel, release=release)
        add(tr.buf, x, int(max(0.0, s.t(beat) + jit) * SR))

    def voice(root, iv, low=55, high=67):
        out = []
        for i in iv[1:]:
            m = root + i
            while m < low:
                m += 12
            while m > high:
                m -= 12
            out.append(m)
        return sorted(set(out))

    bar0 = 0
    for sec, chords in SECTIONS:
        names = chords.split()
        quiet = sec == "C"
        for i, nm in enumerate(names):
            r, iv = _chord(nm)
            b = (bar0 + i) * 3                           # this bar's first beat
            bass = r - 12 if r - 12 >= 41 else r
            v = voice(r, iv)
            lean = 1.0 + 0.06 * ((i % 4) == 0)           # the phrase's first bar leans in
            if sec == "A":                               # oom - pah - pah
                play(lh, bass, b, 1.6, 0.42 * lean)
                for bt in (1, 2):
                    for m in v:
                        play(lh, m, b + bt, 0.55, 0.24, release=0.2)
            elif sec == "B":                             # rolling broken chord, six eighths
                seq = [bass, bass + 7, v[-1], bass + 12, v[0], bass + 7]
                for k, m in enumerate(seq):
                    play(lh, m, b + k * 0.5, 1.4 if k == 0 else 0.9, (0.38 if k == 0 else 0.25) * lean)
            elif sec == "C":                             # rolled, held chord (the pedal down)
                play(lh, bass, b, 3.0, 0.3)
                for k, m in enumerate(v):
                    play(lh, m, b + 0.12 * (k + 1), 2.7 - 0.12 * k, 0.18)
                if i % 2 == 1:
                    play(lh, v[-1] + 12 if v[-1] + 12 < 72 else v[-1], b + 2, 0.9, 0.16)    # a soft pickup
            elif sec == "D":                             # bouncy: bass, a rest, chords on 2& and 3
                play(lh, bass, b, 0.9, 0.42 * lean, release=0.2)
                for bt in (1.5, 2):
                    for m in v:
                        play(lh, m, b + bt, 0.4, 0.26, release=0.15)
            else:                                        # A': oom - pah-pa - pah
                play(lh, bass, b, 1.6, 0.42 * lean)
                for bt, d, vv in ((1, 0.45, 0.24), (1.5, 0.4, 0.18), (2, 0.55, 0.24)):
                    for m in v:
                        play(lh, m, b + bt, d, vv, release=0.2)
        for m, bt, d in TUNE[sec]:
            beat = bar0 * 3 + bt
            downbeat = abs(bt % 3) < 1e-6
            vel = (0.36 if quiet else 0.5) + (0.05 if downbeat else 0.0)
            if sec == "D":
                play(rh, m, beat, d * 0.8, vel, release=0.18)       # staccato skip
            else:
                play(rh, m, beat, d * 1.15, vel)                    # a little legato overlap
        bar0 += len(names)
    mix = lh.loop(M.ROOM_HALL, 0.26) * 0.85 + rh.loop(M.ROOM_HALL, 0.3)
    return M.master(lp(mix, 9000), MUSIC_LUFS - 1.0), s


def title_swing():
    """The first title cue (busy swing, 116 bpm, 16 bars): kept for reference."""
    s = M.Song(116, 16, [(50, "mM7"), (50, "m7"), (46, "maj7"), (45, "7alt")] * 2
               + [(43, "m9"), (48, "7"), (41, "maj7"), (40, "m7b5"), (43, "m9"), (45, "7b9"), (50, "m9"), (45, "7alt")],
               key=62, swing=0.3)
    M.rooms()
    drums, bass, keys, lead, horn = (M.Track(s) for _ in range(5))
    M.swing_ride(drums, s, range(16), 0.65)
    for bar in range(16):
        drums.hit(I.kick, bar * 4, 0.35, tight=True)
    for bar in (7, 15):
        drums.hit(I.snare, bar * 4 + 3.5, 0.6)
        drums.hit(I.crash, (bar + 1) * 4 % 64, 0.5, p=0.4)
    M.walking(bass, s, range(16))
    M.comp(keys, s, range(16), I.piano, ((0, 1.2), (1.5, 0.35)), 0.55, p=0.3)
    for bar in (0, 2, 4, 6):
        M.motif(lead, s, bar, I.vibes, 0, 0.75, p=0.25)
    for bar in (8, 10):
        M.motif(lead, s, bar, I.harmon, 0, 0.8, p=-0.2)
    for bar in (12, 13, 14, 15):
        M.stabs(horn, s, [bar], ((0, 0.35), (1.5, 0.3), (3.5, 0.5)), 0.8)
    M.pads(keys, s, range(8, 16), 0.25, bright=1200)
    mix = (drums.loop(M.ROOM_CLUB, 0.15) + bass.loop(M.ROOM_CLUB, 0.1) * 1.1 + keys.loop(M.ROOM_CLUB, 0.25)
           + _echo(s, lead.loop(M.ROOM_HALL, 0.3)) * 1.1 + horn.loop(M.ROOM_HALL, 0.25) * 0.9)
    return M.master(mix, MUSIC_LUFS), s


def lounge():
    s = M.Song(92, 16, [(53, "maj7"), (53, "maj7"), (55, "m7"), (48, "7"), (57, "m7"), (50, "7"), (55, "m7"), (48, "7"),
                        (46, "maj7"), (46, "m6"), (57, "m7"), (50, "7b9"), (55, "m9"), (48, "7"), (53, "maj9"), (48, "sus")],
               key=65, swing=0.0)
    M.rooms()
    drums, bass, gtr, keys, lead = (M.Track(s) for _ in range(5))
    M.bossa_kit(drums, s, range(16), 0.55)
    M.bossa_bass(bass, s, range(16))
    rhythm = ((0, 0.45), (0.75, 0.4), (1.5, 0.45), (2.5, 0.45), (3.25, 0.5))
    M.comp(gtr, s, range(16), I.nylon, rhythm, 0.6, low=55, high=69, p=-0.3)
    M.comp(keys, s, range(16), I.epiano, ((0, 3.5),), 0.4, low=60, high=74, p=0.35, gain=0.8)
    mel = [(9, 0, 1.5), (7, 1.5, 0.5), (4, 2, 2), (2, 4.5, 0.5), (4, 5, 0.5), (7, 5.5, 2.5)]
    for bar in (8, 12):
        for iv, b, d in mel:
            lead.note(I.harmon, s.key + iv, bar * 4 + b, d, 0.75, p=0.15)
    for bar in (2, 6, 14):
        M.motif(lead, s, bar, I.vibes, 0, 0.5, p=0.3, invert=True)
    mix = (drums.loop(M.ROOM_CLUB, 0.18) + bass.loop(M.ROOM_CLUB, 0.1) + gtr.loop(M.ROOM_CLUB, 0.22)
           + keys.loop(M.ROOM_CLUB, 0.25) + _echo(s, lead.loop(M.ROOM_HALL, 0.3)))
    return M.master(mix, MUSIC_LUFS - 1.0), s


def briefing():
    s = M.Song(100, 8, [(50, "m9"), (50, "m9"), (46, "maj7"), (45, "sus")] * 2, key=62)
    M.rooms()
    perc, bass, pad, lead = (M.Track(s) for _ in range(4))
    M.tick(perc, s, range(8), 0.3)
    perc.hit(lambda vel: I.timpani(38, vel), 0, 0.6)
    perc.hit(lambda vel: I.timpani(38, vel), 16, 0.4)
    for bar in range(8):
        r, _ = s.chord(bar)
        for b in (0, 1.5, 2.5):
            bass.note(I.sub_bass, 26 + (r - 26) % 12 + 12, bar * 4 + b, 0.6, 0.8)
    M.pads(pad, s, range(8), 0.35, bright=900)
    M.motif(lead, s, 2, I.celesta, 1, 0.45, p=0.3)
    M.motif(lead, s, 6, I.celesta, 1, 0.4, p=-0.3, invert=True)
    mix = (perc.loop(M.ROOM_CLUB, 0.2) + bass.loop(M.ROOM_CLUB, 0.05) + pad.loop(M.ROOM_HALL, 0.35)
           + _echo(s, lead.loop(M.ROOM_HALL, 0.35)))
    return M.master(mix, MUSIC_LUFS - 2.0), s


# ------------------------------------------------------------------ heists (three stems each)

HEISTS = {
    "museum": dict(bpm=96, key=62, swing=0.22,
                   prog=[(50, "m9"), (50, "m9"), (43, "m9"), (45, "7b9"), (50, "m9"), (46, "maj7"), (40, "m7b5"), (45, "7alt")]),
    "bank": dict(bpm=104, key=64, swing=0.0,
                 prog=[(52, "m9"), (52, "m9"), (45, "7"), (45, "7"), (48, "maj7"), (47, "7alt"), (52, "m9"), (47, "7b9")]),
    "casino": dict(bpm=112, key=67, swing=0.3,
                   prog=[(55, "m7"), (48, "7"), (55, "m7"), (48, "7"), (51, "maj7"), (50, "7b9"), (55, "m6"), (50, "7alt")]),
    "docks": dict(bpm=100, key=57, swing=0.0,
                  prog=[(57, "m7"), (57, "m7"), (53, "maj7"), (52, "7b9"), (57, "m7"), (50, "m7"), (53, "maj7"), (52, "7alt")]),
}


def heist(theme):
    h = HEISTS[theme]
    s = M.Song(h["bpm"], 16, h["prog"] * 2, key=h["key"], swing=h["swing"])
    M.rooms()
    room = M.ROOM_HALL if theme == "museum" else M.ROOM_CLUB
    B = range(16)
    calm = [M.Track(s) for _ in range(4)]
    tens = [M.Track(s) for _ in range(4)]
    chase = [M.Track(s) for _ in range(4)]
    if theme == "museum":
        M.half_bass(calm[0], s, B)
        M.brush_kit(calm[1], s, B, 0.55)
        for bar in (2, 6, 10, 14):
            M.motif(calm[2], s, bar, I.vibes, 0, 0.6, p=0.3, invert=bar in (6, 14))
        M.pads(calm[3], s, B, 0.22, bright=900)
        M.pads(tens[0], s, B, 0.4, low=55, high=72, trem=8 * s.bpm / 60 / 4, bright=2200)
        for bar in B:
            for k in range(8):
                r, q = s.chord(bar)
                tens[1].note(I.pizz, r + 12 + q[[0, 2, 1, 2, 3, 2, 1, 2][k] % len(q)], bar * 4 + k * 0.5, 0.4, 0.55, p=-0.4)
        M.swing_ride(tens[2], s, B, 0.5, hats=False)
        M.tension_perc(tens[3], s, B, 0.35, timp=38)
        M.walking(chase[0], s, B, which=(1, 3))
        M.swing_ride(chase[1], s, B, 0.75)
        for bar in B:
            chase[1].hit(I.kick, bar * 4, 0.7, tight=True)
            chase[1].hit(I.snare, bar * 4 + 3.5, 0.55)
            chase[1].hit(I.snare, bar * 4 + 1.5, 0.35, ghost=True)
        M.stabs(chase[2], s, B, ((0, 0.4), (2.5, 0.35), (3.5, 0.25)), 0.85)
        for bar in (0, 4, 8, 12):
            M.motif(chase[3], s, bar, I.brass, 0, 0.8, p=0.2, gain=0.6)
    elif theme == "bank":
        M.funk_line(calm[0], s, B, 0.8, sparse=True)
        for bar in B:
            for k in (1, 3):
                calm[1].hit(I.rim, bar * 4 + k, 0.55, p=0.1)
            for h in range(8):
                calm[1].hit(I.hat, bar * 4 + h * 0.5, 0.35 if h % 2 else 0.5, p=-0.3)
            calm[1].hit(I.kick, bar * 4, 0.55, tight=True)
        M.comp(calm[2], s, B, I.epiano, ((0, 0.4), (1.75, 0.25), (2.5, 1.0)), 0.5, low=55, high=70, p=0.3)
        for bar in (3, 11):
            M.motif(calm[3], s, bar, I.vibes, 0, 0.55, p=-0.3)
        M.funk_line(tens[0], s, B, 0.6)                    # fills in the busy 16ths of the line
        for bar in B:
            r, q = s.chord(bar)
            for k in range(16):
                if k % 4 in (1, 3) or k % 8 == 6:
                    tens[1].note(I.clav, r + 12 + q[(k // 2) % len(q)], bar * 4 + k * 0.25, 0.2, 0.6, p=0.4)
        M.pads(tens[2], s, B, 0.35, low=60, high=76, bright=2500)
        M.tension_perc(tens[3], s, B, 0.4)
        M.funk_kit(chase[0], s, B, 0.85)
        M.stabs(chase[1], s, B, ((0.75, 0.25), (2.5, 0.25)), 0.9)
        for bar in (0, 4, 8, 12):
            M.motif(chase[2], s, bar, I.twang, -1, 0.8, p=-0.25)
        for bar in B:
            r, _ = s.chord(bar)
            for b in (0, 2):
                chase[3].note(I.sub_bass, 28 + (r - 28) % 12, bar * 4 + b, 1.5, 0.5)
    elif theme == "casino":
        M.half_bass(calm[0], s, B)
        M.brush_kit(calm[1], s, B, 0.6)
        M.comp(calm[2], s, B, I.organ, ((0, 1.4), (2.5, 1.2)), 0.5, low=55, high=70, p=-0.3)
        for bar in (4, 12):
            M.motif(calm[3], s, bar, I.vibes, 0, 0.55, p=0.3)
        for bar in (0, 8):
            for iv, b, d in [(7, 0.5, 0.5), (10, 1, 1.5), (12, 3, 1), (10, 4.5, 0.5), (7, 5, 1), (5, 6.5, 1.5)]:
                tens[0].note(I.harmon, s.key + iv, bar * 4 + b, d, 0.75, p=0.2)
        M.swing_ride(tens[1], s, B, 0.55)
        M.comp(tens[2], s, B, I.vibes, ((1.5, 0.4), (3.5, 0.4)), 0.4, low=62, high=76, p=0.4, gain=0.7)
        M.pads(tens[3], s, B, 0.3, bright=1800, trem=0)
        M.walking(chase[0], s, B, which=(1, 3))
        for bar in B:
            chase[1].hit(I.kick, bar * 4, 0.75, tight=True)
            chase[1].hit(I.kick, bar * 4 + 2, 0.6, tight=True)
            chase[1].hit(I.snare, bar * 4 + 3.5, 0.6)
            for h in (1, 3):
                chase[1].hit(I.hat, bar * 4 + h, 0.8, p=-0.3)
            if bar % 4 == 0:
                chase[1].hit(I.crash, bar * 4, 0.6, p=0.4)
        M.stabs(chase[2], s, B, ((0, 0.3), (1.5, 0.3), (3.0, 0.6)), 0.95, low=57, high=74)
        for bar in (2, 6, 10, 14):
            M.motif(chase[3], s, bar, I.brass, 0, 0.85, p=-0.1, gain=0.55)
    else:  # docks
        for bar in B:
            r, _ = s.chord(bar)
            for b in (0, 0.75, 2, 2.75):
                calm[0].note(I.upright, 33 + (r - 33) % 12, bar * 4 + b, 0.6, 0.85)
            calm[1].hit(I.kick, bar * 4, 0.5, tight=True)
            calm[1].hit(I.kick, bar * 4 + 2, 0.4, tight=True)
            calm[1].hit(I.rim, bar * 4 + 3, 0.4)
            q = s.chord(bar)[1]
            for k in range(8):
                calm[2].note(I.twang, r + q[[0, 1, 2, 3, 2, 1, 2, 3][k] % len(q)], bar * 4 + k * 0.5, 0.45, 0.45, p=-0.3)
        for bar in (4, 12):
            M.motif(calm[3], s, bar, I.vibes, 0, 0.5, p=0.35)
        M.pads(tens[0], s, B, 0.45, low=45, high=60, bright=800)
        M.tension_perc(tens[1], s, B, 0.4, timp=33)
        for bar in B:
            for k in (0.5, 1.5, 2.5, 3.25):
                tens[2].hit(lambda vel, m=60 + (k > 2) * 5: I.conga(m, vel), bar * 4 + k, 0.5, p=0.4)
        for bar in (8, 9, 10, 11):
            M.stabs(tens[3], s, [bar], ((0, 1.8),), 0.5, low=48, high=62, mute=True)
        M.drive_kit(chase[0], s, B, 0.85)
        M.stabs(chase[1], s, B, ((0, 0.3), (0.75, 0.3), (2.5, 0.6)), 0.9, low=52, high=67)
        for bar in (0, 4, 8, 12):
            M.motif(chase[2], s, bar, I.twang, 0, 0.85, p=0.25)
        for bar in B:
            r, _ = s.chord(bar)
            for k in range(8):
                chase[3].note(I.sub_bass, 33 + (r - 33) % 12, bar * 4 + k * 0.5, 0.4, 0.45)
    wet = {"museum": 0.32, "bank": 0.18, "casino": 0.2, "docks": 0.22}[theme]

    def bus(tracks, delay_lead=None):
        out = 0
        for i, t in enumerate(tracks):
            y = t.loop(room, wet * (0.5 if i == 0 else 1.0))
            if delay_lead == i:
                y = _echo(s, y, 0.25)
            out = out + y
        return out

    stems = [bus(calm, 3 if theme != "bank" else 3), bus(tens), bus(chase, 3 if theme == "museum" else 2)]
    stems = M.master_group(stems, MUSIC_LUFS)
    return stems, s


# ------------------------------------------------------------------ stingers

def _render(events, length, room=None, wet=0.3, bpm=120, key=62):
    s = M.Song(bpm, max(1, int(np.ceil(length / (240 / bpm)))), [(50, "m9")], key=key)
    tr = M.Track(s)
    for e in events:
        e(tr, s)
    x = tr.buf[:int((length + 1.5) * SR)]
    M.rooms()
    x = reverb(x, room if room is not None else M.ROOM_HALL, wet)[:int((length + 1.5) * SR)]
    return x


def sting(name):
    M.rooms()
    if name == "win":
        def ev(tr, s):
            for i, m in enumerate((62, 65, 69, 72, 76)):
                tr.note(I.vibes, m + 12, i * 0.25, 1.0, 0.7, p=0.3, human=0)
            for b, ch in ((1.5, (62, 66, 69, 73)), (2.0, (62, 66, 69, 73)), (3.0, (64, 67, 71, 74)), (4.0, (62, 66, 69, 73, 76))):
                for i, m in enumerate(ch):
                    tr.note(I.brass, m, b, 0.35 if b < 4 else 2.5, 0.95, p=-0.3 + i * 0.15, gain=0.6, human=0)
            for k, m in enumerate((38, 45, 50)):
                tr.note(I.upright, m, 4.0 + k * 0.02, 2.5, 0.9, human=0)
            tr.hit(I.crash, 4.0, 0.8, p=0.4, human=0)
            tr.hit(I.kick, 4.0, 1.0, tight=True, human=0)
            for k in (1.5, 2.0, 3.0):
                tr.hit(I.snare, k, 0.8, human=0)
            for i, m in enumerate((74, 78, 81, 85, 88)):
                tr.note(I.celesta, m, 4.25 + i * 0.125, 1.0, 0.5, p=0.4, human=0)
        x = _render([ev], 4.8, wet=0.25)
    elif name == "fail":
        def ev(tr, s):
            for i, m in enumerate((55, 54, 53)):
                tr.note(I.brass, m, i * 0.75, 0.6, 0.8, p=0.0, mute=True, human=0)
            tr.note(I.brass, 52, 2.25, 2.2, 0.8, p=0.0, mute=True, human=0)
            for i, m in enumerate((43, 42, 41, 40)):
                tr.note(I.upright, m, i * 0.75, 0.6 if i < 3 else 2.0, 0.85, human=0)
            tr.hit(lambda vel: I.timpani(40, vel), 2.25, 0.7, human=0)
            tr.hit(I.brush_tap, 2.25, 0.6, human=0)
        x = _render([ev], 3.8, bpm=110, wet=0.25)
    elif name == "spotted":
        def ev(tr, s):
            for i, m in enumerate((50, 56, 62, 65, 68)):
                tr.note(I.brass, m, 0, 0.6, 1.0, p=-0.3 + i * 0.15, gain=0.6, human=0)
            tr.hit(I.crash, 0, 0.8, p=0.3, human=0)
            tr.hit(lambda vel: I.timpani(38, vel), 0, 1.0, human=0)
            tr.hit(I.kick, 0, 1.0, human=0)
            tr.note(I.pad, 74, 0, 1.5, 0.5, trem=12, bright=3000, human=0)
        x = _render([ev], 1.9, wet=0.3)
    elif name == "rewind":
        # tape spins backwards: a swell, the motif played in reverse, falling pitch
        n = int(2.2 * SR)
        t = secs(n)
        sw = hp(noise(n), 2000) * (t / 2.2) ** 3 * 0.5
        f = 1400 * np.exp(-t * 1.4) + 90
        whirr = sweep_lp(saw(f, n) * 0.25 + saw(f * 1.5, n) * 0.12, 600 + 3000 * (t / 2.2), order=2) * np.sin(np.pi * t / 2.2)
        tr_song = M.Song(160, 2, [(50, "m9")], key=74)
        tr = M.Track(tr_song)
        M.motif(tr, tr_song, 0, I.vibes, 0, 0.7, p=0.0)
        mot = stereo(tr.buf[:n])[::-1]                               # reversed motif
        x = stereo(sw + whirr) + mot * 0.8
        ch = M.Track(M.Song(120, 1, [(50, "m9")], 62))
        for i, m in enumerate((50, 57, 62, 65, 69)):
            ch.note(I.vibes, m, 0, 1.2, 0.6, p=-0.4 + 0.2 * i, human=0)
        ch.hit(I.ride, 0, 0.6, bell=True, human=0)
        hit = ch.buf[:int(1.6 * SR)]
        x = np.concatenate([x, np.zeros((int(1.6 * SR), 2))])
        add(x, hit, n - int(0.05 * SR))
        x = reverb(x, M.ROOM_HALL, 0.3)[:len(x)]
    elif name == "rank_up":
        def ev(tr, s):
            for i, m in enumerate((62, 66, 69, 73, 74, 78, 81, 86)):
                tr.note(I.vibes, m, i * 0.125, 1.5, 0.65, p=-0.4 + i * 0.1, human=0)
            for i, m in enumerate((62, 66, 69, 73)):
                tr.note(I.brass, m, 1.0, 1.5, 0.8, p=-0.2 + i * 0.12, gain=0.5, human=0)
            tr.hit(I.ride, 1.0, 0.6, bell=True, human=0)
        x = _render([ev], 2.6, wet=0.3)
    elif name == "purchase":
        def ev(tr, s):
            for i, m in enumerate((74, 79, 83)):
                tr.note(I.vibes, m, i * 0.12, 0.8, 0.6, p=-0.2 + i * 0.2, human=0)
            tr.note(I.celesta, 91, 0.36, 0.6, 0.4, human=0)
        x = _render([ev], 1.4, wet=0.25)
        n = len(x)
        c = np.zeros(n)
        for k in range(5):        # coins
            at = int((0.02 + k * 0.045) * SR)
            fk = 3200 + 400 * k
            seg = (sine(fk, int(0.25 * SR)) + 0.5 * sine(fk * 2.76, int(0.25 * SR))) * np.exp(-secs(int(0.25 * SR)) / 0.06)
            add(c, seg * 0.12, at)
        x = x + stereo(c)
    elif name == "go":
        def ev(tr, s):
            for i, m in enumerate((50, 45, 41)):
                tr.hit(lambda vel, m=m: I.tom(m, vel), i * 0.25, 0.8, p=0.4 - i * 0.4, human=0)
            for i, m in enumerate((57, 62, 65, 69)):
                tr.note(I.brass, m, 1.0, 0.3, 0.9, p=-0.2 + 0.13 * i, gain=0.55, human=0)
            tr.hit(I.kick, 1.0, 1.0, human=0)
            tr.hit(I.crash, 1.0, 0.5, p=0.3, human=0)
        x = _render([ev], 1.8, bpm=130, wet=0.2)
    else:
        raise KeyError(name)
    x = fade(x, 0.0, 0.25)
    from dsp import normalise
    return normalise(x, STING_LUFS, ceiling=-1.0)


STINGS = ["win", "fail", "spotted", "rewind", "rank_up", "purchase", "go"]
