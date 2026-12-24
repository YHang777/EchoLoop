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
    """Hideout lounge: a warm, unhurried jazz-ballad bossa for the crew's den, on recorded
    instruments (upright piano, pizzicato double bass, soft-mallet vibraphone, clarinet, harp,
    glockenspiel, shaker and woodblock; tools/audio/sampler.py). F major, 92 bpm, 32 bars
    (about 83 s). Each 8-bar section has its own accompaniment and tune rhythm:
      A  a gentle bossa: bass on 1 and the "and" of 2, piano comping, shaker; vibes tune
      B  the bass walks in quarters, the piano rolls straight eighths; a long clarinet tune
      C  quiet: harp spreads, the bass in half notes, piano chords on 1; vibes and glock answer
      D  a "Charleston" lilt (1 and the and of 2), woodblock and shaker; clarinet and vibes
         together, the last bar a C7 back to the top."""
    import band as B
    SEC = [
        ("A", "Fmaj7 Dm7 Gm7 C7 Am7 Dm7 Gm7 C7"),
        ("B", "Bbmaj7 Bbm6 Am7 D7 Gm7 C7 Fmaj7 F7"),
        ("C", "Bbmaj7 Am7 Gm7 Fmaj7 Ebmaj7 Dm7 Gm7 Csus"),
        ("D", "Fmaj7 Dm7 Gm7 C7 Am7 D7 Gm7 C7"),
    ]
    TUNE = {
        "A": "A4/1.5 C5/.5 E5/2  D5/1 C5/.5 A4/.5 F4/2  r/.5 Bb4/.5 D5/.5 F5/.5 E5/1 D5/1  C5/3 r/1 "
             "E5/1.5 G5/.5 E5/1 C5/1  F5/1.5 E5/.5 D5/1 A4/1  Bb4/.5 C5/.5 D5/.5 F5/.5 A5/1.5 G5/.5  G5/2 E5/1 r/1",
        "B": "D5/2 F5/1 A5/1  G5/3 Db5/1  C5/2 E5/1 G5/1  F#5/3 r/1  F5/1.5 D5/.5 Bb4/2  E5/1 G5/1 Bb5/1 A5/1 "
             "A5/4  r/1 A5/.5 G5/.5 Eb5/1 C5/1",
        "C": "F5/2 E5/1 D5/1  C5/3 r/1  r/.5 D5/.5 F5/1 A5/2  G5/1 F5/1 E5/2  G5/3 Bb5/1  A5/2 F5/2 "
             "D5/1 F5/1 Bb5/1 A5/1  G5/4",
        "D": "C5/.5 D5/.5 F5/1 A5/1.5 G5/.5  F5/1 D5/1 r/.5 A4/.5 C5/1  D5/1.5 F5/.5 Bb5/1 A5/.5 G5/.5  E5/2 C5/1 r/1 "
             "E5/.5 G5/.5 C6/1 B5/.5 A5/.5 G5/1  F#5/1.5 A5/.5 C6/1 A5/1  G5/1 F5/.5 D5/.5 Bb4/1 D5/1  E5/1 G5/1 C5/1 r/1",
    }
    bars = sum(len(c.split()) for _, c in SEC)
    s = M.Song(92, bars, [(53, "maj7")], key=65)
    M.rooms()
    bass, keys, lead, color, perc = (B.Part(s) for _ in range(5))
    bar0 = 0
    for sec, chords in SEC:
        names = chords.split()
        for i, nm in enumerate(names):
            r, iv = B.chord(nm)
            b = (bar0 + i) * 4
            lo = B.bass_note(r, 36)
            nr, _ = B.chord(names[(i + 1) % len(names)] if i + 1 < len(names) else SEC[(SEC.index((sec, chords)) + 1) % len(SEC)][1].split()[0])
            nlo = B.bass_note(nr, 36)
            v = B.voice(r, iv, 57, 70)
            fifth = lo + 7
            if sec == "A":                                   # bossa: 1 . . 2& | 3 . . 4&
                for bt, m, vv in ((0, lo, 0.62), (1.5, fifth, 0.45), (2, fifth, 0.55), (3.5, lo, 0.42)):
                    bass.play("bass", m, b + bt, 1.0, vv, p=-0.05, ring=True)
                for bt, d, vv in ((0, 1.3, 0.34), (1.5, 0.8, 0.28), (3, 0.6, 0.26)):
                    for m in v:
                        keys.piano(m, b + bt, d, vv, p=0.2)
                for h in range(8):
                    perc.hit("shaker", "shake" if h % 2 == 0 else "shake_up", b + h * 0.5, 0.42 if h % 2 else 0.3, p=0.35)
            elif sec == "B":                                 # walking quarters, rolling eighths
                walk = [lo, lo + iv[1] if iv[1] < 5 else lo + 4, fifth, nlo + (1 if (i % 2) else -1)]
                for k, m in enumerate(walk):
                    bass.play("bass", m, b + k, 1.0, 0.55 if k == 0 else 0.45, p=-0.05, ring=True)
                arp = [v[0], v[1 % len(v)], v[-1], v[1 % len(v)] + 12 if v[1 % len(v)] + 12 < 79 else v[-1],
                       v[-1], v[1 % len(v)], v[0], v[-1]]
                for k, m in enumerate(arp):
                    keys.piano(m, b + k * 0.5, 0.9, 0.24 + 0.05 * (k == 0), p=0.25)
            elif sec == "C":                                 # half notes, harp spreads, chord on 1
                bass.play("bass", lo, b, 2.0, 0.56, p=-0.05, ring=True)
                bass.play("bass", fifth if i % 2 == 0 else lo + 12, b + 2, 2.0, 0.4, p=-0.05, ring=True)
                spread = [lo + 12] + v + [v[0] + 12, v[-1] + 12]
                for k, m in enumerate(spread):
                    color.play("harp", m, b + k * 0.25, 3.0, 0.38 - 0.015 * k, p=-0.35 + 0.1 * k, ring=True, cap=4.0)
                for m in v:
                    keys.piano(m + 12, b + (0 if i % 2 == 0 else 2), 1.8, 0.27, p=0.3)
            else:                                            # D: Charleston, woodblock and shaker
                for bt, m, vv in ((0, lo, 0.6), (1.5, fifth, 0.5), (2.5, lo + 12, 0.38), (3, fifth, 0.5), (3.75, nlo - 1 if i % 2 else nlo + 2, 0.36)):
                    bass.play("bass", m, b + bt, 0.8, vv, p=-0.05, ring=True)
                for bt, d, vv in ((0, 0.9, 0.32), (1.5, 0.5, 0.3)):
                    for m in v:
                        keys.piano(m, b + bt, d, vv, p=0.2)
                if i % 2 == 1:
                    for m in v:
                        keys.piano(m, b + 3.5, 0.4, 0.22, p=0.2)
                perc.hit("block", "block", b + 1, 0.3, p=-0.3)
                perc.hit("block", "block", b + 3, 0.26, p=-0.3)
                for h in (0, 1, 1.5, 2, 3, 3.5):
                    perc.hit("shaker", "shake" if (h * 2) % 2 == 0 else "shake_up", b + h, 0.34, p=0.35)
        b0 = bar0 * 4
        notes = B.tune(TUNE[sec], b0)
        if sec == "A":
            lead.line("vibes", notes, vel=0.5, legato=1.0, p=-0.1, ring=True, cap=3.0)
        elif sec == "B":
            lead.line("clarinet", notes, vel=0.42, legato=1.05, p=-0.1, release=0.25)
        elif sec == "C":
            lead.line("vibes", notes, vel=0.52, p=-0.15, ring=True, cap=4.0)
            for m, bt, d, a in notes[::3]:
                color.play("glock", m + 12, bt, d, 0.18, p=0.4, ring=True, cap=2.5)
        else:
            lead.line("clarinet", notes, vel=0.44, legato=1.0, p=-0.1, release=0.22)
            for m, bt, d, a in notes:                        # vibes a third below on the long notes
                if d >= 1:
                    lead.play("vibes", m - (4 if (m % 12) in (2, 4, 6, 9, 11) else 3), bt, d, 0.3, p=0.25, ring=True, cap=2.5)
        # section tags: a glock sparkle into B and D, a harp glide into C
        if sec in ("A", "C"):
            for k, m in enumerate((84, 88, 91, 96)):
                color.play("glock", m, b0 + 30 + k * 0.5, 0.5, 0.16, p=0.4, ring=True, cap=2.0)
        if sec == "B":
            for k, m in enumerate((65, 69, 72, 74, 77, 81, 84, 86)):
                color.play("harp", m, b0 + 31 + k * 0.125, 1.0, 0.22, p=0.2, ring=True, cap=3.0)
        bar0 += len(names)
    room = M.ROOM_CLUB
    mix = B.mix([(bass, -20.0, 0.5), (keys, -20.5), (lead, -17.5, 1.2), (color, -25.0, 1.3), (perc, -31.0)], room, 0.24)
    return M.master(lp(mix, 11000), MUSIC_LUFS - 1.0), s


INTRO_SHIFT = -5


def intro():
    """The story intro (scripts/cinematic.gd): a quiet, moody night-time theme on recorded
    instruments (upright piano, soft held strings, harp, soft-mallet vibraphone, pizzicato double
    bass; CC0, tools/audio/sampler.py). It keeps the old synth loop's shape so the film's mix
    is unchanged: written in A minor and played a fourth lower (E minor), 76 bpm, 8 bars (25.26 s), Am9 - Fmaj7 - Cmaj7 - Em7, two bars each,
    looping seamlessly under the shots. Every two bars have their own rhythm:
      Am9    low piano in 3+3+2, the bass on 1 and the "and" of 2; the tune enters
      Fmaj7  harp rolling eighths up and down, the bass in half notes
      Cmaj7  piano chords on 1 and the "and" of 2, a walking pizzicato bass; vibes echo the tune
      Em7    the strings swell, piano triplets thin out; the bass hangs on, back round to A"""
    import band as B
    s = M.Song(76, 8, [(57, "m7")], key=57)
    M.rooms()
    # written in A minor, played a fourth lower (E minor): warm and mid-low like the title waltz
    bass, keys, lead, color, pad = (B.Moved(s, INTRO_SHIFT) for _ in range(5))
    CH = [("Am9", [57, 60, 64, 67, 71], 33), ("Fmaj7", [53, 57, 60, 64], 41), ("Cmaj7", [48, 55, 59, 64], 36),
          ("Em7", [52, 55, 59, 62], 40)]
    TUNE = ("E5/1.5 D5/.5 C5/1 B4/1  C5/3 r/1  A4/1 C5/1 E5/1.5 G5/.5  F5/2 E5/1 C5/1 "
            "D5/.5 E5/.5 G5/1 B5/2  A5/1.5 G5/.5 E5/2  D5/1 B4/1 G4/1 A4/1  B4/4")
    for ci, (nm, v, lo) in enumerate(CH):
        b = ci * 8
        # the held strings: violas and celli, softly, under every chord
        for m in v[:3]:
            pad.play("violas" if m >= 55 else "celli", m, b, 8.0, 0.32 if ci < 3 else 0.42, p=-0.2 + 0.1 * (m % 3),
                     release=1.2)
        pad.play("celli", lo + 12, b, 8.0, 0.3, p=-0.3, release=1.2)
        if ci == 0:                                          # 3+3+2, low piano and the bass
            for bb in (0, 4):
                for bt, k in ((0, 0), (1.5, 1), (3, 2)):
                    keys.piano(v[k] - 12 if k == 0 else v[k], b + bb + bt, 1.4, 0.3 - 0.03 * k, p=0.15)
                bass.play("bass", lo, b + bb, 1.4, 0.55, p=-0.05, ring=True, cap=3.0)
                bass.play("bass", lo + 7, b + bb + 1.5, 1.0, 0.42, p=-0.05, ring=True, cap=2.0)
        elif ci == 1:                                        # harp rolling eighths, bass in halves
            roll = [v[0] - 12, v[1] - 12, v[0], v[1], v[2], v[3], v[2], v[1]]
            for k in range(16):
                color.play("harp", roll[k % 8] + (12 if k >= 8 and k % 8 in (4, 5) else 0), b + k * 0.5, 1.5,
                           0.36 if k % 4 == 0 else 0.28, p=-0.3 + 0.08 * (k % 8), ring=True, cap=2.5)
            for bt, m in ((0, lo), (2, lo + 7), (4, lo), (6, lo + 12)):
                bass.play("bass", m, b + bt, 2.0, 0.5, p=-0.05, ring=True, cap=3.0)
        elif ci == 2:                                        # chords on 1 and 2&, walking bass
            for bb in (0, 4):
                for bt, d, vv in ((0, 1.4, 0.3), (1.5, 2.2, 0.25)):
                    for m in v[1:]:
                        keys.piano(m, b + bb + bt, d, vv, p=0.2)
            for k, m in enumerate((lo, lo + 4, lo + 7, lo + 9, lo + 11, lo + 7, lo + 4, 41)):
                bass.play("bass", m, b + k, 1.0, 0.5 if k % 4 == 0 else 0.4, p=-0.05, ring=True, cap=1.6)
        else:                                                # strings swell, piano triplets thin out
            trip = [v[0], v[2], v[3], v[1] + 12, v[3], v[2]]
            for k in range(12):
                if k in (5, 8, 10, 11):
                    continue
                keys.piano(trip[k % 6], b + k * (2 / 3.0), 1.0, 0.26 - 0.012 * k, p=0.25)
            bass.play("bass", lo, b, 4.0, 0.5, p=-0.05, ring=True, cap=5.0)
            bass.play("bass", lo + 5, b + 4, 2.0, 0.42, p=-0.05, ring=True, cap=3.0)
            bass.play("bass", lo + 7, b + 6, 2.0, 0.42, p=-0.05, ring=True, cap=3.0)
            for m in (v[1] + 12, v[3] + 12):
                pad.play("violins", m, b + 2, 6.0, 0.3, p=0.25, release=1.0)
    notes = B.tune(TUNE)
    for m, bt, d, acc in notes:
        lead.piano(m, bt, d, 0.4 if d >= 1.5 else 0.34, p=0.1)
        if 16 <= bt < 24:                                    # vibes echo the tune a dotted eighth later
            lead.play("vibes", m, bt + 0.75, d, 0.26, p=-0.35, ring=True, cap=2.0)
    for k, m in enumerate((88, 83, 79, 76)):                 # a vibes glint into the turnaround
        color.play("vibes", m, 30 + k * 0.5, 1.0, 0.22, p=0.35, ring=True, cap=2.0)
    mix = B.mix([(bass, -24.0, 0.5), (keys, -24.0), (lead, -21.0, 1.1), (color, -27.0, 1.2), (pad, -26.0, 1.4)],
                M.ROOM_HALL, 0.3)
    return M.master(lp(mix, 10000), -19.4), s


def briefing():
    """Briefing: planning the job. A curious, tiptoeing D minor on pizzicato strings, bassoon,
    clarinet, marimba, harp, glockenspiel and timpani (recorded, CC0). 100 bpm, 16 bars
    (38.4 s); four 4-bar sections, each its own rhythm:
      A  celli pizz on 1, 2& and 3, violin pizz chords on 2 and 4, a woodblock clock; staccato
         bassoon (the echo motif, low)
      B  marimba in rolling eighths, the bass in half notes; a legato clarinet line
      C  held quiet strings, harp climbing sixteenths, the glock high; a soft timpani roll
      D  pizzicato walking eighths, bassoon and clarinet in octaves, marimba off-beat stabs,
         an A7 back round."""
    import band as B
    SEC = [("A", "Dm Dm Bb A7"), ("B", "Gm Dm Ebmaj7 A7"), ("C", "Bbmaj7 Gm7 Em7b5 A7"), ("D", "Dm Bb Gm6 A7")]
    TUNE = {
        "A": "D4/.5 r/.5 C4/.5 A3/.5 r/.5 F3/.5 G3/.5 E3/.5  D3/1 r/.5 A3/.5 D4/.5 E4/.5 F4/1 "
             "D4/.5 r/.5 Bb3/.5 F3/.5 r/.5 D4/.5 C4/.5 Bb3/.5  A3/1 C#4/.5 E4/.5 G4/1 r/1",
        "B": "Bb4/1.5 A4/.5 G4/1 D5/1  F5/2 E5/1 D5/1  Eb5/1.5 D5/.5 G4/1 Bb4/1  A4/3 r/1",
        "C": "D6/1 F6/1 A6/2  G6/1.5 F6/.5 D6/2  E6/1 G6/1 Bb6/1 A6/1  C#6/2 E6/1 r/1",
        "D": "A4/.5 D5/.5 F5/.5 E5/.5 D5/1 A4/1  Bb4/.5 D5/.5 F5/.5 G5/.5 F5/1 D5/1 "
             "E5/.5 G5/.5 Bb5/.5 A5/.5 G5/1 E5/1  C#5/1 E5/.5 G5/.5 A5/1 r/1",
    }
    s = M.Song(100, 16, [(50, "m")], key=62)
    M.rooms()
    low, high, lead, color, perc = (B.Part(s) for _ in range(5))
    bar0 = 0
    for si, (sec, chords) in enumerate(SEC):
        names = chords.split()
        for i, nm in enumerate(names):
            r, iv = B.chord(nm)
            b = (bar0 + i) * 4
            lo = B.bass_note(r, 38)
            v = B.voice(r, iv, 62, 74, skip_root=False)
            if sec == "A":
                for bt, m, vv in ((0, lo, 0.6), (1.5, lo + 7, 0.45), (2, lo + 12, 0.5)):
                    low.play("cello_pizz", m, b + bt, 1.0, vv, p=-0.2, ring=True, cap=2.0)
                for bt in (1, 3):
                    for m in v:
                        high.play("violin_pizz", m, b + bt, 0.5, 0.36, p=0.3, ring=True, cap=1.5)
                for q in range(4):
                    perc.hit("block", "block" if q % 2 == 0 else "block_lo", b + q, 0.24 if q % 2 else 0.3, p=0.4)
            elif sec == "B":
                low.play("bass", lo, b, 2.0, 0.55, ring=True)
                low.play("bass", lo + 7, b + 2, 2.0, 0.45, ring=True)
                seq = [v[0], v[1], v[2], v[1] + 12, v[2], v[1], v[0] + 12, v[2]]
                for k, m in enumerate(seq):
                    high.play("marimba", m, b + k * 0.5, 0.5, 0.34 + 0.06 * (k % 4 == 0), p=0.25, ring=True, cap=1.5)
            elif sec == "C":
                low.play("celli", lo + 12, b, 4.0, 0.34, p=-0.3, release=0.8)
                for m in v[:2]:
                    high.play("violas", m - 12 if m > 66 else m, b, 4.0, 0.28, p=0.2, release=0.8)
                for k, m in enumerate([v[0], v[1], v[2], v[0] + 12]):
                    color.play("harp", m + 12 * (i % 2), b + 2 + k * 0.25, 1.0, 0.3, p=0.3 - 0.15 * k, ring=True, cap=3.0)
                if i == 3:
                    perc.play("timp_roll", 45, b, 4.0, 0.3, release=0.6)
            else:
                walk = [lo, lo + 7, lo + 12, lo + 7, lo + iv[1], lo + 7, lo + 12, lo + 10 if i == 3 else lo + 7]
                for k, m in enumerate(walk):
                    low.play("cello_pizz", m, b + k * 0.5, 0.5, 0.5 if k % 2 == 0 else 0.4, p=-0.2, ring=True, cap=1.5)
                for bt in (0.5, 2.5):
                    for m in v:
                        high.play("marimba", m, b + bt, 0.5, 0.3, p=0.3, ring=True, cap=1.5)
                if i == 3:
                    perc.play("timpani", 45, b + 3, 1.0, 0.45, ring=True, cap=3.0)
        notes = B.tune(TUNE[sec], bar0 * 4)
        if sec == "A":
            lead.line("bassoon_stac", notes, vel=0.55, p=-0.1, ring=True, cap=1.5)
        elif sec == "B":
            lead.line("clarinet", notes, vel=0.42, legato=1.05, p=-0.1, release=0.3)
        elif sec == "C":
            lead.line("glock", notes, vel=0.3, p=0.2, ring=True, cap=3.0)
        else:
            lead.line("clarinet", notes, vel=0.4, legato=0.95, p=0.1, release=0.2)
            lead.line("bassoon", [(m - 12, bt, d, a) for m, bt, d, a in notes], vel=0.36, legato=0.95, p=-0.2, release=0.2)
        bar0 += len(names)
    perc.play("timpani", 50, 0, 1.0, 0.4, ring=True, cap=3.0)
    mix = B.mix([(low, -20.0, 0.6), (high, -21.0), (lead, -17.5, 1.1), (color, -25.0, 1.3), (perc, -27.0)], M.ROOM_HALL, 0.22)
    return M.master(lp(mix, 11000), MUSIC_LUFS - 2.0), s


# ------------------------------------------------------------------ heists (six stems each)

import heists as _heists  # noqa: E402

HEISTS = _heists.THEMES


def heist(theme):
    """[calm, tension, chase] of a theme (heists.py writes all six stems; see heist_all)."""
    stems, s = _heists.render(theme)
    return stems[:3], s


def heist_all(theme):
    """[calm, tension, chase, stalk, groove, lift]: identical length and tempo, in sync."""
    return _heists.render(theme)


# ------------------------------------------------------------------ stingers

def sting(name):
    """The stingers: written on the recorded band in stings.py."""
    import stings
    return stings.sting(name)


STINGS = ["win", "fail", "spotted", "rewind", "rank_up", "purchase", "go"]
