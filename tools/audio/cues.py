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

def title():
    """Title and online lobby: a warm piano-led lo-fi caper players can sit in for minutes while
    the crew joins. 94 bpm, lightly swung; the piano carries it (soft left-hand chords and a
    singing right-hand melody), under a soft boom-bap kit, warm upright and faint vinyl. Soft
    chords only (no altered or b5 chords), no horns, a 32-bar loop (about 82 s) whose B section
    drops to piano arpeggios and tiptoeing plucks."""
    a = [(50, "m9"), (55, "m9"), (46, "maj9"), (45, "m7")]               # Dm9  Gm9  Bbmaj9  Am7
    b = [(55, "m9"), (48, "sus"), (53, "maj9"), (46, "maj9"),            # Gm9  Csus Fmaj9 Bbmaj9
         (55, "m9"), (45, "sus"), (50, "m9"), (45, "sus")]               # Gm9  Asus Dm9   Asus
    s = M.Song(94, 32, a * 4 + b + a * 2, key=62, swing=0.3)
    M.rooms()
    drums, bass, keys, lead, tex = (M.Track(s) for _ in range(5))
    quiet = set(range(16, 24))                                             # the B section: a softer lift
    for bar in range(32):
        q = 0.7 if bar in quiet else 1.0
        drop = bar in (15, 31)                                             # a breath before the turn
        if not drop:
            drums.hit(I.kick, bar * 4, 0.55 * q, tight=True)
            drums.hit(I.kick, bar * 4 + 2.5, 0.42 * q, tight=True)
            if bar % 4 == 3:
                drums.hit(I.kick, bar * 4 + 1.75, 0.3 * q, tight=True)
        for bt in (1, 3):
            if drop and bt == 3:
                drums.hit(I.rim, bar * 4 + bt, 0.45, p=-0.1)
            else:
                drums.hit(I.snare, bar * 4 + bt, 0.4 * q, p=0.05, human=0.01)
        for h in range(8):                                                 # swung hats
            drums.hit(I.hat, bar * 4 + h * 0.5, (0.3 if h % 2 == 0 else 0.18) * q, p=0.3, human=0.007)
        r, _ = s.chord(bar)
        root = r
        while root > 43:
            root -= 12
        bass.note(I.upright, root, bar * 4, 1.6, 0.75 * q)                 # warm root, then the fifth
        bass.note(I.upright, root + 7, bar * 4 + 2.5, 1.2, 0.55 * q)
    # piano left hand: lazy two-a-bar chords (the B section plays arpeggios instead)
    M.comp(keys, s, [b_ for b_ in range(32) if b_ not in quiet], I.piano, ((0, 1.8), (2.5, 1.4)), 0.42,
           low=50, high=65, p=-0.2)
    for bar in quiet:
        r, q_ = s.chord(bar)
        v = M.voicing(r, q_, 53, 72)
        for i, bt in enumerate((0, 0.5, 1, 1.5, 2, 2.5, 3, 3.5)):
            keys.note(I.piano, v[[0, 1, 2, 3, 2, 1, 2, 3][i] % len(v)], bar * 4 + bt, 0.9, 0.34, p=-0.1)
    # piano right hand: the tune (four-bar phrase, then its answer ending home on D)
    phrase = [(69, 0, 1), (72, 1, 0.5), (69, 1.5, 0.5), (67, 2, 1), (65, 3, 1),
              (67, 4, 1.5), (70, 5.5, 0.5), (69, 6, 1), (65, 7, 1),
              (65, 8, 0.5), (67, 8.5, 0.5), (69, 9, 1.5), (74, 10.5, 1.5),
              (72, 12, 1), (69, 13, 1), (67, 14, 2)]
    answer = phrase[:13] + [(64, 12, 1), (65, 13, 0.5), (62, 13.5, 2.5)]
    for start, ph, vel, octv in ((0, phrase, 0.6, 0), (4, answer, 0.6, 0), (8, phrase, 0.5, 12), (12, answer, 0.5, 0),
                                 (24, phrase, 0.62, 0), (28, answer, 0.62, 0)):
        for m, bt, d in ph:
            lead.note(I.piano, m + octv, start * 4 + bt, d, vel, p=0.15)
    tiptoe = [(0, 0.0), (7, 0.5), (12, 1.5), (10, 2.5), (7, 3.0)]          # the caper: plucks tiptoeing
    for bar in (17, 19, 21):
        r, _ = s.chord(bar)
        for iv, bt in tiptoe:
            lead.note(I.pizz, r + 12 + iv, bar * 4 + bt, 0.3, 0.34, p=-0.35)
    M.motif(lead, s, 23, I.vibes, 0, 0.38, p=0.3)                          # the echo motif leads back in
    # vinyl: sparse soft crackle and a very quiet hiss bed
    rng = np.random.default_rng(80)
    n = s.n
    crackle = np.zeros(n)
    for at in rng.integers(0, n - 200, 700):
        crackle[at:at + 40] += rng.uniform(-1, 1) * np.exp(-np.arange(40) / 6.0) * rng.uniform(0.2, 1.0)
    hiss = hp(rng.uniform(-1, 1, n), 4000) * 0.035
    tex.buf[:n] += stereo(hp(crackle * 0.04 + hiss, 900))
    mix = (lp(drums.loop(M.ROOM_CLUB, 0.12), 6000) * 0.85 + lp(bass.loop(M.ROOM_CLUB, 0.08), 1400)
           + keys.loop(M.ROOM_CLUB, 0.28) * 0.9 + _echo(s, lead.loop(M.ROOM_HALL, 0.3), wet=0.18) * 1.1
           + tex.loop(M.ROOM_CLUB, 0.0) * 0.5)
    return M.master(mix, MUSIC_LUFS - 1.0), s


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
