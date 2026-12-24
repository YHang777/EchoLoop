"""The four heist themes, on recorded CC0 instruments (tools/audio/sampler.py, docs/ASSETS.md).

Each theme is one 24-bar song in three 8-bar sections (A, B, C) rendered as six synchronised
stems of identical length and tempo, which the game layers on the beat (scripts/sfx.gd):

    calm     the theme itself: bass, light kit, chords and the tune
    tension  textures that sit under calm: tremolo / pizzicato strings, timpani, ostinati
    chase    the drive: spiccato strings, a full kit, horns (the echo motif)
    stalk    percussion only: sneaking near a guard
    groove   a bass-and-hats groove: carrying loot
    lift     bright strings, glock climbs, horn swells: the escape

Every part is written by hand, bar by bar, and every section has its own rhythm in every stem
(bass, kit and accompaniment patterns change at A, B and C; the tunes are through-composed), so
a 50-60 s loop never sounds like one bar going round. All of it shares one chord sequence, so
any stack of stems is in harmony.
"""
import numpy as np

import band as B
import music as M
from dsp import limit, lp, lufs

LAYERS = ("calm", "tension", "chase", "stalk", "groove", "lift")

THEMES = {
    # cool chamber jazz in a stone gallery: vibes, clarinet, flute, harp, pizzicato bass, brushes
    "museum": dict(bpm=96, key=62, swing=0.22, hall=True, wet=0.3, sections=[
        ("A", "Dm9 Dm9 Gm9 A7b9 Dm9 Bbmaj7 Em7b5 A7alt"),
        ("B", "Gm9 C7 Fmaj7 Bbmaj7 Em7b5 A7b9 Dm9 Dm9"),
        ("C", "Bbmaj7 Bbmaj7 Am7 Am7 Gm9 Gm9 Em7b5 A7alt")], tunes={
        "A": "r/1 A4/.5 C5/.5 E5/1 D5/1  F5/1.5 E5/.5 C5/2  r/.5 Bb4/.5 D5/.5 F5/.5 A5/2  G5/1 F5/.5 E5/.5 C#5/2 "
             "r/1 D5/.5 E5/.5 F5/1 A5/1  D6/2 A5/1 F5/1  G5/1.5 Bb4/.5 E5/1 D5/1  C#5/3 r/1",
        "B": "D5/2 Bb4/1 A4/1  G4/1.5 Bb4/.5 E5/2  F5/1 E5/1 C5/1 A4/1  D5/3 r/1 "
             "r/.5 Bb4/.5 D5/.5 E5/.5 G5/2  F5/1 E5/.5 C#5/.5 Bb4/2  A4/4  r/2 F4/.5 A4/.5 C5/.5 E5/.5",
        "C": "F5/3 A5/1  D6/2 C6/1 A5/1  G5/4  E5/2 r/1 C5/1  D5/3 F5/1  A5/2 Bb5/1 A5/1  G5/2 E5/1 D5/1  C#5/2 Bb4/1 r/1",
    }),
    # a clockwork caper in a marble bank: marimba, xylophone, bassoon, clarinet, woodblock, pizzicato
    "bank": dict(bpm=104, key=64, swing=0.0, hall=False, wet=0.2, sections=[
        ("A", "Em9 Em9 A7 A7 Cmaj7 B7alt Em9 B7b9"),
        ("B", "Am7 D7 Gmaj7 Cmaj7 F#m7b5 B7 Em9 E7"),
        ("C", "Cmaj7 Cmaj7 Am7 B7 Em9 Em9 F#m7b5 B7alt")], tunes={
        "A": "E3/.5 r/.5 G3/.5 B3/.5 r/.5 D4/.5 C4/.5 B3/.5  F#4/1 E4/.5 r/.5 B3/1 r/1 "
             "A3/.5 r/.5 C#4/.5 E4/.5 r/.5 G4/.5 F#4/.5 E4/.5  C#4/1 r/1 A3/.5 B3/.5 C#4/.5 D4/.5 "
             "E4/.5 r/.5 G4/.5 B4/.5 r/.5 G4/.5 E4/.5 B3/.5  D#4/1 C4/.5 r/.5 A3/1 r/1 "
             "E3/.5 r/.5 B3/.5 E4/.5 G4/.5 F#4/.5 E4/.5 D4/.5  D#4/1.5 r/.5 F#3/1 r/1",
        "B": "C5/1.5 B4/.5 A4/1 E5/1  F#5/2 C5/1 A4/1  B4/1 D5/1 F#5/1 A5/1  G5/3 E5/1 "
             "A5/1.5 F#5/.5 C5/1 E5/1  D#5/2 F#5/1 A5/1  G5/2 F#5/1 E5/1  G#4/2 B4/1 D5/1",
        "C": "G5/.5 B5/.5 E6/1 D6/.5 B5/.5 G5/1  E5/.5 G5/.5 B5/1 r/2  A5/.5 C6/.5 E6/1 D6/1 C6/1 "
             "B5/1 A5/.5 F#5/.5 D#5/2  E5/.5 F#5/.5 G5/.5 B5/.5 D6/1 B5/1  F#6/2 E6/1 r/1 "
             "E6/.5 C6/.5 A5/.5 F#5/.5 E5/1 C5/1  D#5/1 F#5/.5 A5/.5 C6/1 r/1",
    }),
    # lounge swing on the gaming floor: piano, walking bass, ride, vibes, flute, clarinet, horns
    "casino": dict(bpm=112, key=67, swing=0.3, hall=False, wet=0.2, sections=[
        ("A", "Gm7 C7 Gm7 C7 Ebmaj7 D7b9 Gm6 D7alt"),
        ("B", "Cm7 F7 Bbmaj7 Ebmaj7 Am7b5 D7 Gm7 G7"),
        ("C", "Ebmaj7 Ebmaj7 Dm7 Gm7 Cm7 F7 Am7b5 D7alt")], tunes={
        "A": "D5/.5 F5/.5 G5/1 Bb5/1 A5/1  G5/1.5 E5/.5 Bb4/2  r/.5 D5/.5 F5/.5 A5/.5 G5/1 D5/1  E5/1 G5/.5 Bb5/.5 A5/2 "
             "G5/1.5 Bb5/.5 D6/1 C6/1  A5/1 F#5/.5 Eb5/.5 C5/2  Bb4/1 D5/.5 E5/.5 G5/2  F#5/2 Eb5/1 r/1",
        "B": "G5/2 Eb5/1 C5/1  A5/1.5 F5/.5 Eb5/2  D5/1 F5/1 A5/1 C6/1  Bb5/3 G5/1 "
             "C6/1.5 A5/.5 Eb5/1 G5/1  F#5/2 A5/1 C6/1  Bb5/2 A5/1 F5/1  B4/2 D5/1 F5/1",
        "C": "G4/1.5 Bb4/.5 D5/2  C5/1 Bb4/1 G4/2  F4/.5 A4/.5 C5/.5 E5/.5 D5/2  Bb4/3 r/1 "
             "Eb5/1.5 D5/.5 C5/1 G4/1  A4/2 C5/1 Eb5/1  Eb5/1 C5/.5 A4/.5 G4/2  F#4/2 A4/1 r/1",
    }),
    # a harbour shanty-spy in a tin warehouse: harp, tuba, oboe, flute, clarinet, congas, bongos
    "docks": dict(bpm=100, key=57, swing=0.0, hall=False, wet=0.24, sections=[
        ("A", "Am7 Am7 Fmaj7 E7b9 Am7 Dm7 Fmaj7 E7alt"),
        ("B", "Dm7 G7 Cmaj7 Fmaj7 Bm7b5 E7 Am7 Am7"),
        ("C", "Fmaj7 G Em7 Am7 Dm7 G7 Fmaj7 E7b9")], tunes={
        "A": "E5/1.5 C5/.5 A4/1 B4/1  C5/2 r/1 E5/1  F5/1.5 E5/.5 C5/1 A4/1  G#4/3 r/1 "
             "A4/.5 C5/.5 E5/.5 G5/.5 A5/2  F5/1.5 D5/.5 A4/1 C5/1  E5/2 C5/1 A4/1  B4/1 G#4/1 F4/1 r/1",
        "B": "F5/1 A5/1 D6/2  B5/1.5 G5/.5 F5/2  E5/1 G5/1 B5/2  A5/3 r/1 "
             "D5/1 F5/1 A5/1 B5/1  G#5/2 E5/1 D5/1  C5/4  r/2 A4/.5 B4/.5 C5/.5 E5/.5",
        "C": "A4/2 C5/1 E5/1  D5/3 B4/1  G4/1.5 B4/.5 D5/2  C5/2 E5/1 r/1 "
             "F4/1 A4/1 C5/1 D5/1  B4/2 F4/1 G4/1  A4/1.5 C5/.5 E5/2  G#4/2 B4/1 r/1",
    }),
}

for _t in THEMES.values():                       # every tune fills its 8 bars exactly
    for _k, _v in _t["tunes"].items():
        assert abs(B.tune_len(_v) - 32) < 1e-6, (_k, B.tune_len(_v))


class Ctx:
    """The song, its bars and the stems being written."""

    def __init__(self, theme):
        h = THEMES[theme]
        self.theme, self.h = theme, h
        self.chords = [c for _, cs in h["sections"] for c in cs.split()]
        self.secs = [sec for sec, cs in h["sections"] for _ in cs.split()]
        self.s = M.Song(h["bpm"], len(self.chords), [(48, "m7")], key=h["key"], swing=h["swing"])
        self.parts = {}

    def p(self, name):
        if name not in self.parts:
            self.parts[name] = B.Part(self.s)
        return self.parts[name]

    def bars(self):
        """(bar, section, bar in section, beat, root, intervals, next root)"""
        n = len(self.chords)
        for bar in range(n):
            r, iv = B.chord(self.chords[bar])
            nr, _ = B.chord(self.chords[(bar + 1) % n])
            yield bar, self.secs[bar], bar % 8, bar * 4, r, iv, nr

    def tune(self, sec):
        k = [s for s, _ in self.h["sections"]].index(sec)
        return B.tune(self.h["tunes"][sec], k * 32)


# ------------------------------------------------------------------ museum

def museum(c):
    for bar, sec, i, b, r, iv, nr in c.bars():
        last = i == 7
        v = B.voice(r, iv, 60, 72)
        hi = B.voice(r, iv, 67, 81)
        # calm ------------------------------------------------------------
        if sec == "A":       # a two-feel, brushed snare on 2 and 4, vibes comping on 1 and 2&
            B.bassline(c.p("calm.bass"), "bass", b, "R...5..a" if i % 4 == 3 else "R...5...", r, iv, nr, 0.58)
            B.drums(c.p("calm.kit"), b, {"snare_tap": "..x...x.", "shake": "o.o.o.o." if i % 2 else "o.oxo.o."})
            B.comp(c.p("calm.keys"), "vibes", b, v, [(0, 1.2), (1.5, 0.8, 0.8)], 0.44, ring=True, cap=2.0)
        elif sec == "B":     # walking quarters, a soft ride, the harp breaks the chord in eighths
            B.bassline(c.p("calm.bass"), "bass", b, "R35a" if i % 2 else "R53a", r, iv, nr, 0.54)
            B.drums(c.p("calm.kit"), b, {"ride": "x.xox.xo", "hat_foot": "..x...x.", "snare_tap": "......." + ("x" if last else ".")})
            B.osti(c.p("calm.keys"), "harp", b, v, "0123" + ("2.1." if i % 2 else "3210"), 0.3, p=-0.3, ring=True, cap=2.5,
                   spread=0.4)
        else:                # whole notes, a triangle every other bar, held quiet strings
            B.bassline(c.p("calm.bass"), "bass", b, "R------5" if i % 2 else "R-------", r, iv, nr, 0.5)
            B.drums(c.p("calm.kit"), b, {"triangle_m": "x......." if i % 2 == 0 else "........", "shake": "....o..."})
            B.comp(c.p("calm.keys"), "celli", b, [B.bass_note(r, 48)], [(0, 4.0)], 0.32, release=0.6)
            B.comp(c.p("calm.keys"), "violas", b, v[:2], [(0, 4.0)], 0.26, release=0.6)
        # tension ---------------------------------------------------------
        if sec == "A":       # tremolo violins, a pizzicato ostinato, timpani every 2 bars
            if i % 2 == 0:
                B.comp(c.p("ten.str"), "violin_trem", b, hi[:3], [(0, 8.0)], 0.3, release=0.8, cap=7.0)
            B.osti(c.p("ten.osti"), "violin_pizz", b, v, "01210213" if i % 4 != 3 else "0123.3.2", 0.4, p=0.35, ring=True, cap=1.0)
            if i % 2 == 0:
                c.p("ten.perc").play("timpani", B.bass_note(r, 41) if B.bass_note(r, 41) <= 54 else B.bass_note(r, 41) - 12,
                                     b, 1.0, 0.42, ring=True, cap=3.0)
            B.drums(c.p("ten.perc"), b, {"shake": "oooxooooooox" + "oooo"})
        elif sec == "B":     # celli on the beat, violas off it, the bassoon creeping
            B.bassline(c.p("ten.osti"), "cello_pizz", b, "R.5.R.8." if i % 2 == 0 else "R.5.3.5.", r, iv, nr, 0.46, low=38, cap=1.2)
            B.osti(c.p("ten.str"), "viola_pizz", b, v, ".0.1.0.2", 0.36, p=0.3, ring=True, cap=1.0)
            c.p("ten.perc").play("timpani", 45 if r % 12 in (9, 2, 4) else 43, b + (2 if i % 2 else 0), 1.0, 0.32, ring=True, cap=2.5)
            B.drums(c.p("ten.perc"), b, {"snare_tap": "..............o" + "x"})
        else:                # high tremolo over a low tremolo; the harp ticks the fifth
            if i % 2 == 0:
                B.comp(c.p("ten.str"), "violin_trem", b, [m + 12 for m in v[1:]], [(0, 8.0)], 0.28, release=0.8, cap=7.0)
                B.comp(c.p("ten.str"), "cello_trem", b, [B.bass_note(r, 41)], [(0, 8.0)], 0.34, release=0.8, cap=7.0)
            B.bassline(c.p("ten.osti"), "harp", b, "5.5.5.55" if i % 2 else "5.5.5.5.", r, iv, nr, 0.3, low=60, cap=1.5)
            if i == 6:
                c.p("ten.perc").play("timp_roll", 45, b, 8.0, 0.32, release=0.4)
            if i == 7:
                c.p("ten.perc").play("timpani", 45, b + 3.5, 1.0, 0.5, ring=True, cap=2.0)
        # chase -----------------------------------------------------------
        if sec == "A":       # spiccato celli in eighths, arco bass on 1 and 3, a driving kit
            B.bassline(c.p("ch.str"), "cello_spic", b, "RR8R5R85", r, iv, nr, 0.55, low=38, cap=1.0)
            B.bassline(c.p("ch.low"), "bass_arco", b, "R...R...", r, iv, nr, 0.55, low=28, cap=1.5)
            B.drums(c.p("ch.kit"), b, {"kick": "X.......X..x....", "snare": "....X.......X...",
                                       "hat": "x.x.x.x.x.x.x.xx" if last else "x.x.x.x.x.x.x.x."})
            if i in (3, 7):
                B.comp(c.p("ch.horn"), "horn_stac", b, B.voice(r, iv, 53, 67), [(2.5, 0.5), (3.5, 0.5, 1.1)], 0.6)
        elif sec == "B":     # violins in 3+3+2, celli on the beats, horns holding the chords
            B.osti(c.p("ch.str"), "violin_spic", b, B.voice(r, iv, 62, 76), "0+..1..2." if i % 2 else "2+..1..0.", 0.5, p=0.3, cap=0.8)
            B.bassline(c.p("ch.low"), "cello_spic", b, "R.R.5.R." if i % 2 == 0 else "R.8.5.3.", r, iv, nr, 0.5, low=38, cap=0.8)
            B.drums(c.p("ch.kit"), b, {"kick": "X.....x.X.......", "snare": "....X.......X..o",
                                       "hat": "..x...x...x...x."})
            if last:
                c.p("ch.kit").hit("perc", "snare_roll", b + 2, 0.4, p=0.1)
            B.comp(c.p("ch.horn"), "horn", b, B.voice(r, iv, 53, 67)[:2], [(0, 3.8)], 0.42, release=0.4)
        else:                # pushing on the and of 2 and 3; crashes at the phrase heads
            B.bassline(c.p("ch.str"), "cello_spic", b, "R..R..R.R.5.R.8.", r, iv, nr, 0.55, low=38, cap=0.8)
            B.bassline(c.p("ch.low"), "bass_arco", b, "R.....R.R.......", r, iv, nr, 0.55, low=28, cap=1.0)
            B.drums(c.p("ch.kit"), b, {"kick": "X.....x.X.......", "snare": "....X..o....X.oo" if last else "....X..o....X...",
                                       "hat": "xxx.xxx.xxx.xxx.", "crash": "X..............." if i in (0, 4) else "."})
        # stalk -----------------------------------------------------------
        if sec == "A":
            B.drums(c.p("stalk"), b, {"kick": "x..o....x..o....", "triangle_m": "x......." if i % 2 == 0 else "."})
        elif sec == "B":
            B.drums(c.p("stalk"), b, {"kick": "x.......", "snare_tap": "..o...o.", "shake": ".o.o.o.o"})
        else:
            B.drums(c.p("stalk"), b, {"kick": "x..o....x..o....", "claves": "......x."})
        # groove ----------------------------------------------------------
        if sec == "A":
            B.bassline(c.p("gr.bass"), "bass", b, "R.3.5.a." if i % 2 else "R.5.8.a.", r, iv, nr, 0.58)
            B.drums(c.p("gr.kit"), b, {"hat": "..x...x...x...x.", "hat_foot": "....x.......x..."})
        elif sec == "B":
            B.bassline(c.p("gr.bass"), "bass", b, "R..5..8.R..5..a.", r, iv, nr, 0.56)
            B.drums(c.p("gr.kit"), b, {"shake": "xoxoxoxo", "hat_foot": "..x...x."})
        else:
            B.bassline(c.p("gr.bass"), "bass", b, "R.5.8.5.", r, iv, nr, 0.64)
            B.drums(c.p("gr.kit"), b, {"hat": ".x.x.x.x", "snare_tap": "......x."})
        # lift ------------------------------------------------------------
        if sec == "A":
            B.comp(c.p("lift.str"), "violins", b, hi[-3:], [(0, 4.0)], 0.32, release=0.5)
            B.osti(c.p("lift.glock"), "glock", b, [m + 12 for m in v], "0.1.2.3." if i % 2 == 0 else "3.2.1.0.", 0.26, p=0.4,
                   ring=True, cap=1.5)
        elif sec == "B":
            if i % 2 == 0:
                B.comp(c.p("lift.str"), "horn", b, B.voice(r, iv, 55, 70), [(0, 7.5)], 0.46, release=0.8)
                B.osti(c.p("lift.glock"), "harp", b + 2, B.voice(r, iv, 64, 76), "0123456789" + "." * 10, 0.3, p=0.3, ring=True, cap=2.5)
        else:
            B.comp(c.p("lift.str"), "violins", b, [hi[-1] + 12 if hi[-1] + 12 <= 88 else hi[-1]], [(0, 4.0)], 0.3, release=0.5)
            c.p("lift.str").play("flute", hi[-2] if len(hi) > 1 else hi[0], b, 3.9, 0.36, p=-0.3, release=0.4)
            if i % 2 == 1:
                B.osti(c.p("lift.glock"), "glock", b + 2, [m + 12 for m in v], "01230123", 0.22, p=0.4, ring=True, cap=1.2)
            if i == 7:
                c.p("lift.glock").hit("perc", "cym_swell_m", b, 0.4, p=0.3)
    # tunes and lines
    c.p("calm.lead").line("vibes", c.tune("A"), vel=0.64, p=-0.15, ring=True, cap=3.0)
    c.p("calm.lead").line("clarinet", c.tune("B"), vel=0.34, legato=1.04, p=-0.15, release=0.25)
    c.p("calm.lead").line("flute", c.tune("C"), vel=0.38, legato=1.0, p=-0.15, release=0.3)
    k = c.h["key"]
    for bar in (8 + 1, 8 + 5):                     # B: the bassoon creeps the echo motif
        c.p("ten.lead").line("bassoon_stac", B.motif(k - 24), bar * 4, vel=0.45, ring=True, cap=1.0)
    for bar, inv in ((0, False), (4, True), (16, False), (20, True)):
        c.p("ch.horn").line("horn", B.motif(k, invert=inv), bar * 4, vel=0.55, legato=0.9, release=0.2)
    return {"calm": [("calm.bass", -20.0, 0.5), ("calm.kit", -27.0), ("calm.keys", -23.0), ("calm.lead", -18.0, 1.2)],
            "tension": [("ten.str", -21.0, 1.1), ("ten.osti", -22.0), ("ten.perc", -25.0), ("ten.lead", -24.0)],
            "chase": [("ch.str", -20.0), ("ch.low", -22.0, 0.6), ("ch.kit", -20.0, 0.7), ("ch.horn", -21.0, 1.1)],
            "stalk": [("stalk", -20.0)],
            "groove": [("gr.bass", -19.0, 0.5), ("gr.kit", -24.0)],
            "lift": [("lift.str", -19.0, 1.2), ("lift.glock", -23.0, 1.3)]}


# ------------------------------------------------------------------ bank

def bank(c):
    for bar, sec, i, b, r, iv, nr in c.bars():
        last = i == 7
        v = B.voice(r, iv, 60, 72)
        hi = B.voice(r, iv, 67, 81)
        # calm ------------------------------------------------------------
        if sec == "A":       # the clock: marimba tick-tock eighths, a woodblock, a plucked bass
            B.osti(c.p("calm.keys"), "marimba", b, v, "02130213" if i % 4 != 3 else "0213.3.1", 0.34, p=0.3, ring=True, cap=1.2)
            B.bassline(c.p("calm.bass"), "bass", b, "R...5.R.R...5..." if i % 2 == 0 else "R...5.R.8...5.a.", r, iv, nr, 0.56, low=40)
            B.drums(c.p("calm.kit"), b, {"block": "x...x...x...x...", "block_lo": "..o...o...o...o.", "hat_foot": "....x.......x..."})
        elif sec == "B":     # pizzicato violins off the beat, a walking bass, bongos
            B.comp(c.p("calm.keys"), "violin_pizz", b, v, [(0.5, 0.3), (2.5, 0.3), (3.5, 0.3, 0.8)], 0.34, ring=True, cap=1.0)
            B.bassline(c.p("calm.bass"), "bass", b, "R35a" if i % 2 else "R53a", r, iv, nr, 0.54, low=40)
            B.drums(c.p("calm.kit"), b, {"bongo_hi_m": "..x..o.x", "bongo_lo_m": "x.....o.", "hat_foot": "..x...x."})
        else:                # a harp ostinato, half notes, a sixteenth shaker
            B.osti(c.p("calm.keys"), "harp", b, v, "0.12.32." if i % 2 == 0 else "0.21.3.2", 0.3, p=-0.3, ring=True, cap=2.0)
            B.bassline(c.p("calm.bass"), "bass", b, "R---5---", r, iv, nr, 0.54, low=40)
            B.drums(c.p("calm.kit"), b, {"shake": "xoooxooooxooxooo" if i % 2 else "xoooxoooxoooxooo"})
        # tension ---------------------------------------------------------
        if sec == "A":       # pizzicato violins chattering over a low tremolo
            B.osti(c.p("ten.osti"), "violin_pizz", b, hi, "01020103" if i % 2 == 0 else "01020132", 0.5, p=0.35, ring=True, cap=1.0)
            if i % 2 == 0:
                B.comp(c.p("ten.str"), "cello_trem", b, [B.bass_note(r, 40)], [(0, 8.0)], 0.44, release=0.8, cap=7.0)
            B.drums(c.p("ten.perc"), b, {"hat": "oooooooooooooooo" if i % 2 else "o.ooo.ooo.ooo.oo"})
        elif sec == "B":     # a bassoon running bass, snare taps, timpani on the downbeat
            B.bassline(c.p("ten.osti"), "bassoon_stac", b, "R.5.8.5." if i % 2 == 0 else "R.3.5.a.", r, iv, nr, 0.38, low=40, cap=0.8)
            c.p("ten.perc").play("timpani", 52 if r % 12 == 4 else 47, b, 1.0, 0.36, ring=True, cap=2.5)
            B.drums(c.p("ten.perc"), b, {"snare_tap": "..o...o...o..o.o"})
            if i % 2 == 0:
                B.comp(c.p("ten.str"), "violas", b, v[:2], [(0, 8.0)], 0.2, release=0.6)
        else:                # held tremolo, ticking clarinets, timpani on 1 and the and of 3
            if i % 2 == 0:
                B.comp(c.p("ten.str"), "violin_trem", b, hi[:3], [(0, 8.0)], 0.28, release=0.8, cap=7.0)
            B.osti(c.p("ten.osti"), "clarinet_stac", b, v, "2.2.2.22" if i % 2 else "2.2.2.2.", 0.36, p=-0.2, ring=True, cap=0.6)
            c.p("ten.perc").play("timpani", 52 if r % 12 == 4 else 47, b, 1.0, 0.36, ring=True, cap=2.5)
            c.p("ten.perc").play("timpani", 52 if r % 12 == 4 else 47, b + 2.5, 1.0, 0.26, ring=True, cap=2.0)
        # chase -----------------------------------------------------------
        if sec == "A":       # a four-on-the-floor gallop under spiccato violins, horn stabs
            B.osti(c.p("ch.str"), "violin_spic", b, B.voice(r, iv, 64, 76), "01231232", 0.5, p=0.3, cap=0.6)
            B.bassline(c.p("ch.low"), "cello_spic", b, "RRRRRRR8" if last else "RRRRRRRR", r, iv, nr, 0.5, low=40, cap=0.6)
            B.drums(c.p("ch.kit"), b, {"kick": "X...X...X...X...", "snare": "....X.......X...", "hat": "..x...x...x...x."})
            B.comp(c.p("ch.horn"), "horn_stac", b, B.voice(r, iv, 55, 67), [(0.5, 0.4), (3, 0.5, 1.1)], 0.55)
        elif sec == "B":     # a galloping cello sixteenth, tambourine, the horns' echo motif
            B.bassline(c.p("ch.low"), "cello_spic", b, "R.RR.RR.R.RR.R8.", r, iv, nr, 0.52, low=40, cap=0.5)
            B.comp(c.p("ch.str"), "violin_spic", b, B.voice(r, iv, 64, 76), [(0, 0.4), (1.5, 0.4, 0.8)], 0.5, cap=0.6)
            B.drums(c.p("ch.kit"), b, {"kick": "X..x..X...x.....", "snare": "....X.......X...", "tamb": "x.x.x.x."})
        else:                # tutti hits in 3+3+4+2+4, crashes at the phrase heads
            hits = [(0, 0.5, 1.1), (0.75, 0.5), (1.5, 0.5), (2.5, 0.4), (3.0, 0.5, 1.1)]
            B.comp(c.p("ch.horn"), "horn_stac", b, B.voice(r, iv, 55, 67), hits, 0.55)
            B.comp(c.p("ch.str"), "violin_spic", b, B.voice(r, iv, 64, 76), hits, 0.46, cap=0.6)
            B.bassline(c.p("ch.low"), "bass_arco", b, "R..R..R...R.R...", r, iv, nr, 0.55, low=28, cap=0.8)
            B.drums(c.p("ch.kit"), b, {"kick": "X..x..X...x.X...", "snare": "....X.......X.XX" if last else "....X.......X...",
                                       "crash": "X" if i in (0, 4) else "."})
        # stalk -----------------------------------------------------------
        if sec == "A":
            B.drums(c.p("stalk"), b, {"kick": "x..o....x..o....", "hat_foot": "....x.......x..."})
        elif sec == "B":
            B.drums(c.p("stalk"), b, {"kick": "x...............", "block": "o...o...o...o...", "block_lo": "........o.o....."})
        else:
            B.drums(c.p("stalk"), b, {"kick": "x..o....x..o....", "hat": "o.oo" * 4})
        # groove ----------------------------------------------------------
        if sec == "A":
            B.bassline(c.p("gr.bass"), "bass", b, "R..R..5.8..5..a.", r, iv, nr, 0.58, low=40)
            B.drums(c.p("gr.kit"), b, {"hat": "x.x.x.x.x.x.x.x.", "hat_open": "..............x."})
        elif sec == "B":
            B.bassline(c.p("gr.bass"), "bass", b, "R.R5.8R.", r, iv, nr, 0.58, low=40)
            B.drums(c.p("gr.kit"), b, {"snare_tap": "..x...x.", "hat": "xxxxxxxx"})
        else:
            B.bassline(c.p("gr.bass"), "bass", b, "R...5.8.R.5.8.a.", r, iv, nr, 0.6, low=40)
            B.drums(c.p("gr.kit"), b, {"shake": "xoxoxoxoxoxoxoxo", "hat_foot": "..x...x."})
        # lift ------------------------------------------------------------
        if sec == "A":
            B.comp(c.p("lift.str"), "violins", b, hi[-3:], [(0, 4.0)], 0.32, release=0.5)
            B.osti(c.p("lift.glock"), "glock", b, [m + 12 for m in v], "0.1.2.3." if i % 2 == 0 else "1.2.3.4.", 0.26, p=0.4,
                   ring=True, cap=1.5)
        elif sec == "B":
            if i % 2 == 0:
                B.comp(c.p("lift.str"), "horn", b, B.voice(r, iv, 55, 70), [(0, 7.5)], 0.46, release=0.8)
            B.osti(c.p("lift.glock"), "xylo", b + 2, [m + 12 for m in v], "0123456." + "." * 8, 0.3, p=0.3, ring=True, cap=1.2)
        else:
            B.comp(c.p("lift.str"), "violins", b, [hi[-1] + 12 if hi[-1] + 12 <= 88 else hi[-1]], [(0, 4.0)], 0.3, release=0.5)
            c.p("lift.str").play("flute", hi[-2] if len(hi) > 1 else hi[0], b, 3.9, 0.36, p=-0.3, release=0.4)
            if i % 2 == 1:
                B.osti(c.p("lift.glock"), "glock", b + 2, [m + 12 for m in v], "01230123", 0.22, p=0.4, ring=True, cap=1.2)
            if i == 7:
                c.p("lift.glock").hit("perc", "cym_swell_m", b, 0.4, p=0.3)
    c.p("calm.lead").line("bassoon_stac", c.tune("A"), vel=0.6, p=-0.15, ring=True, cap=1.0)
    c.p("calm.lead").line("clarinet", c.tune("B"), vel=0.36, legato=1.04, p=-0.15, release=0.25)
    c.p("calm.lead").line("xylo", c.tune("C"), vel=0.5, p=-0.15, ring=True, cap=1.5)
    k = c.h["key"]
    for bar, inv in ((8, False), (12, True)):
        c.p("ch.horn").line("horn", B.motif(k, invert=inv), bar * 4, vel=0.55, legato=0.9, release=0.2)
    for bar in (17, 21):
        c.p("ten.lead").line("bassoon_stac", B.motif(k - 24), bar * 4, vel=0.45, ring=True, cap=1.0)
    return {"calm": [("calm.bass", -20.0, 0.5), ("calm.kit", -26.0), ("calm.keys", -22.0), ("calm.lead", -18.0, 1.1)],
            "tension": [("ten.str", -22.0, 1.1), ("ten.osti", -21.0), ("ten.perc", -24.0), ("ten.lead", -24.0)],
            "chase": [("ch.str", -20.5), ("ch.low", -21.0, 0.6), ("ch.kit", -20.0, 0.7), ("ch.horn", -20.5, 1.1)],
            "stalk": [("stalk", -20.0)],
            "groove": [("gr.bass", -19.0, 0.5), ("gr.kit", -24.0)],
            "lift": [("lift.str", -19.0, 1.2), ("lift.glock", -23.0, 1.3)]}


# ------------------------------------------------------------------ casino

def casino(c):
    for bar, sec, i, b, r, iv, nr in c.bars():
        last = i == 7
        v = B.voice(r, iv, 55, 67)
        hi = B.voice(r, iv, 67, 81)
        keys = c.p("calm.keys")
        # calm ------------------------------------------------------------
        if sec == "A":       # piano Charleston, a two-feel, ride and foot hat
            for bt, d, vv in ((0, 0.9, 0.36), (1.5, 0.5, 0.3)):
                for m in v:
                    keys.piano(m, b + bt, d, vv, p=0.2)
            B.bassline(c.p("calm.bass"), "bass", b, "R...5..a" if i % 4 == 3 else "R...5...", r, iv, nr, 0.58, low=38)
            B.drums(c.p("calm.kit"), b, {"ride": "x.xox.xo", "hat_foot": "..x...x."})
        elif sec == "B":     # piano off the beat, a walking bass, foot hat and ghosted snare
            for bt in ((1.5, 3.5) if i % 2 == 0 else (0.5, 2.5, 3.5)):
                for m in v:
                    keys.piano(m, b + bt, 0.45, 0.3, p=0.2)
            B.bassline(c.p("calm.bass"), "bass", b, "R35a" if i % 2 else "R53a", r, iv, nr, 0.55, low=38)
            B.drums(c.p("calm.kit"), b, {"hat_foot": "..x...x.", "snare_tap": "o..o..o." if i % 2 else ".o...o.o"})
        else:                # rolled piano chords held, a slow bass, a shaker and one ride stroke
            for k, m in enumerate([B.bass_note(r, 43)] + v + [v[-1] + 12]):
                keys.piano(m, b + 0.06 * k, 3.4, 0.3, p=0.2)
            if i % 2 == 1:
                for m in v:
                    keys.piano(m + 12, b + 3, 0.5, 0.22, p=0.25)
            B.bassline(c.p("calm.bass"), "bass", b, "R-------" if i % 2 == 0 else "R---5--a", r, iv, nr, 0.52, low=38)
            B.drums(c.p("calm.kit"), b, {"shake": "x.o.x.o.", "ride": "x......." if i % 2 == 0 else "."})
        # tension ---------------------------------------------------------
        if sec == "A":       # violin pizzicato off the beat, bongos
            B.osti(c.p("ten.osti"), "violin_pizz", b, hi, ".0.1.2.1" if i % 2 == 0 else ".2.1.0.1", 0.54, p=0.35, ring=True, cap=1.0)
            B.drums(c.p("ten.perc"), b, {"bongo_hi": "X.x..X.x", "bongo_lo": "...X...X"})
        elif sec == "B":     # celli and violas tick-tock, a high tremolo
            B.bassline(c.p("ten.osti"), "cello_pizz", b, "R.5.R.5." if i % 2 == 0 else "R.5.8.5.", r, iv, nr, 0.44, low=38, cap=1.2)
            B.osti(c.p("ten.osti"), "viola_pizz", b, v, ".1.2.1.2", 0.3, p=0.3, ring=True, cap=1.0)
            if i % 2 == 0:
                B.comp(c.p("ten.str"), "violin_trem", b, hi[-2:], [(0, 8.0)], 0.26, release=0.8, cap=7.0)
            B.drums(c.p("ten.perc"), b, {"bongo_hi_m": "o.o.x.o.", "bongo_lo_m": "x.....x."})
        else:                # tremolo strings and timpani, the marimba tapping the fifth
            if i % 2 == 0:
                B.comp(c.p("ten.str"), "violin_trem", b, hi[:3], [(0, 8.0)], 0.28, release=0.8, cap=7.0)
                B.comp(c.p("ten.str"), "cello_trem", b, [B.bass_note(r, 38)], [(0, 8.0)], 0.32, release=0.8, cap=7.0)
            B.bassline(c.p("ten.osti"), "marimba", b, "5.5.5.55" if i % 2 else "5.5.5.5.", r, iv, nr, 0.32, low=62, cap=1.0)
            c.p("ten.perc").play("timpani", 50 if r % 12 in (7, 2) else 46, b, 1.0, 0.34, ring=True, cap=2.5)
        # chase -----------------------------------------------------------
        if sec == "A":       # walking spiccato celli, a swinging kit, shout stabs
            B.bassline(c.p("ch.low"), "cello_spic", b, "R35a" if i % 2 else "R53a", r, iv, nr, 0.55, low=38, cap=0.8)
            B.bassline(c.p("ch.low"), "bass_arco", b, "R...5...", r, iv, nr, 0.45, low=31, cap=0.8)
            B.drums(c.p("ch.kit"), b, {"kick": "X.......X.......", "snare": "....x..o....X..o", "ride": "x.xox.xo",
                                       "hat_foot": "..x...x.", "crash": "X" if i in (0, 4) else "."})
            B.comp(c.p("ch.horn"), "horn_stac", b, B.voice(r, iv, 55, 67), [(1.5, 0.4), (3, 0.6, 1.1)], 0.55)
        elif sec == "B":     # pumping eighths, a backbeat, the horns' echo motif
            B.bassline(c.p("ch.low"), "cello_spic", b, "R5R5R5Ra", r, iv, nr, 0.52, low=38, cap=0.6)
            B.drums(c.p("ch.kit"), b, {"kick": "X..x..X.........", "snare": "....X..x....X...", "hat": "x.x.x.x.x.x.x.x."})
            B.comp(c.p("ch.str"), "violin_spic", b, B.voice(r, iv, 62, 74), [(0.5, 0.3), (2.5, 0.3)], 0.42, cap=0.5)
        else:                # the shout chorus: horns and strings together, a fill into the top
            hits = [(0, 0.6, 1.1), (1.5, 0.4), (2.5, 0.4), (3.5, 0.4, 0.9)] if i % 2 == 0 else [(0.5, 0.4), (2, 0.8, 1.1)]
            B.comp(c.p("ch.horn"), "horn_stac", b, B.voice(r, iv, 55, 67), hits, 0.56)
            B.comp(c.p("ch.str"), "violin_spic", b, B.voice(r, iv, 62, 74), hits, 0.44, cap=0.6)
            B.bassline(c.p("ch.low"), "bass_arco", b, "R...R...", r, iv, nr, 0.5, low=31, cap=1.0)
            B.drums(c.p("ch.kit"), b, {"kick": "X.....x.X.......", "snare": "....X.......XXXX" if last else "....X..o....X...",
                                       "ride": "x.xox.xo", "crash": "X" if i in (0, 4) else "."})
        # stalk -----------------------------------------------------------
        if sec == "A":
            B.drums(c.p("stalk"), b, {"kick": "x..o....x..o....", "hat_foot": "....x.......x..."})
        elif sec == "B":
            B.drums(c.p("stalk"), b, {"kick": "x.......", "bongo_hi_m": ".o..o.o.", "bongo_lo_m": "...o...."})
        else:
            B.drums(c.p("stalk"), b, {"kick": "x..o....x..o....", "claves": "......x........."})
        # groove ----------------------------------------------------------
        if sec == "A":
            B.bassline(c.p("gr.bass"), "bass", b, "R.3.5.a.", r, iv, nr, 0.58, low=38)
            B.drums(c.p("gr.kit"), b, {"hat": "..x...x.", "hat_foot": "x...x..."})
        elif sec == "B":
            B.bassline(c.p("gr.bass"), "bass", b, "R.R5.8.a", r, iv, nr, 0.58, low=38)
            B.drums(c.p("gr.kit"), b, {"claves": "..x...x.", "hat": "x.xxx.xx"})
        else:
            B.bassline(c.p("gr.bass"), "bass", b, "R-5-8-5a", r, iv, nr, 0.6, low=38)
            B.drums(c.p("gr.kit"), b, {"shake": "xoxoxoxo", "hat_foot": "..x...x."})
        # lift ------------------------------------------------------------
        if sec == "A":
            B.comp(c.p("lift.str"), "violins", b, hi[-3:], [(0, 4.0)], 0.32, release=0.5)
            B.osti(c.p("lift.glock"), "glock", b, [m + 12 for m in B.voice(r, iv, 67, 79)], "0.1.2.3." if i % 2 == 0 else "3.2.1.2.",
                   0.26, p=0.4, ring=True, cap=1.5)
        elif sec == "B":
            if i % 2 == 0:
                B.comp(c.p("lift.str"), "horn", b, B.voice(r, iv, 55, 70), [(0, 7.5)], 0.46, release=0.8)
                B.osti(c.p("lift.glock"), "harp", b + 2, B.voice(r, iv, 64, 76), "0123456789" + "." * 10, 0.3, p=0.3, ring=True,
                       cap=2.5)
        else:
            B.comp(c.p("lift.str"), "violins", b, [hi[-1] + 12 if hi[-1] + 12 <= 88 else hi[-1]], [(0, 4.0)], 0.3, release=0.5)
            B.comp(c.p("lift.glock"), "vibes", b, B.voice(r, iv, 72, 84), [(0, 2.0), (2.5, 1.0, 0.8)], 0.36, ring=True, cap=2.5)
            if i == 7:
                c.p("lift.glock").hit("perc", "cym_swell_m", b, 0.4, p=0.3)
    c.p("calm.lead").line("vibes", c.tune("A"), vel=0.64, p=-0.15, ring=True, cap=2.5)
    c.p("calm.lead").line("flute", c.tune("B"), vel=0.36, legato=1.0, p=-0.15, release=0.25)
    c.p("calm.lead").line("clarinet", c.tune("C"), vel=0.36, legato=1.04, p=-0.15, release=0.25)
    k = c.h["key"]
    for bar, inv in ((8, False), (12, True)):
        c.p("ch.horn").line("horn", B.motif(k - 12, invert=inv), bar * 4, vel=0.58, legato=0.9, release=0.2)
    return {"calm": [("calm.bass", -20.0, 0.5), ("calm.kit", -26.0), ("calm.keys", -21.5), ("calm.lead", -18.0, 1.1)],
            "tension": [("ten.str", -22.0, 1.1), ("ten.osti", -21.0), ("ten.perc", -24.0)],
            "chase": [("ch.str", -21.5), ("ch.low", -21.0, 0.6), ("ch.kit", -19.5, 0.7), ("ch.horn", -20.0, 1.1)],
            "stalk": [("stalk", -20.0)],
            "groove": [("gr.bass", -19.0, 0.5), ("gr.kit", -24.0)],
            "lift": [("lift.str", -19.0, 1.2), ("lift.glock", -23.0, 1.3)]}


# ------------------------------------------------------------------ docks

def docks(c):
    for bar, sec, i, b, r, iv, nr in c.bars():
        last = i == 7
        v = B.voice(r, iv, 57, 69)
        hi = B.voice(r, iv, 67, 81)
        # calm ------------------------------------------------------------
        if sec == "A":       # a rocking harp, the tuba's oom, a soft conga
            B.osti(c.p("calm.keys"), "harp", b, v, "01232123" if i % 2 == 0 else "01232101", 0.3, p=-0.3, ring=True, cap=2.0)
            B.bassline(c.p("calm.bass"), "tuba_stac", b, "R...5..." if i % 4 != 3 else "R...5.a.", r, iv, nr, 0.5, low=33, p=0.0)
            B.drums(c.p("calm.kit"), b, {"conga_tap": "o...o...", "conga": "..x...x.", "tumba": "x......."})
        elif sec == "B":     # a walking tuba, marimba chords off the beat, bongos
            B.bassline(c.p("calm.bass"), "tuba_stac", b, "R.3.5.a." if i % 2 else "R.5.8.a.", r, iv, nr, 0.48, low=33, p=0.0)
            B.comp(c.p("calm.keys"), "marimba", b, v, [(0.5, 0.4), (2.5, 0.4)], 0.34, ring=True, cap=1.2)
            B.drums(c.p("calm.kit"), b, {"bongo_hi": "x.o.x..o", "bongo_lo": "...x..x."})
        else:                # held celli, harp spreads on 1, a pizzicato bass, a shaker
            B.comp(c.p("calm.keys"), "celli", b, [B.bass_note(r, 45)], [(0, 4.0)], 0.3, release=0.6)
            B.osti(c.p("calm.keys"), "harp", b, v + [v[0] + 12], "0123----------------" if i % 2 == 0 else "3210----------------",
                   0.3, p=-0.3, ring=True, cap=3.0)
            B.bassline(c.p("calm.bass"), "bass", b, "R---5---", r, iv, nr, 0.54, low=33)
            B.drums(c.p("calm.kit"), b, {"shake": "x.o.x.o."})
        # tension ---------------------------------------------------------
        if sec == "A":       # a low cello tremolo, timpani every two bars, a deep tumba
            if i % 2 == 0:
                B.comp(c.p("ten.str"), "cello_trem", b, [B.bass_note(r, 40), B.bass_note(r, 40) + 7], [(0, 8.0)], 0.44, release=0.8,
                       cap=7.0)
                c.p("ten.perc").play("timpani", 45 if r % 12 == 9 else 52, b, 1.0, 0.44, ring=True, cap=3.0)
            B.drums(c.p("ten.perc"), b, {"tumba": "x.....x.", "quinto_tap": "..o...o."})
        elif sec == "B":     # a creeping bassoon, congas in a 3-3-2
            B.bassline(c.p("ten.osti"), "bassoon_stac", b, "R..R..5." if i % 2 == 0 else "R..R..a.", r, iv, nr, 0.5, low=40, cap=0.8)
            B.drums(c.p("ten.perc"), b, {"conga": "x..x..x.", "quinto": "..o..o.x", "tumba": "x......."})
        else:                # tremolo violins and the harp ticking one note
            if i % 2 == 0:
                B.comp(c.p("ten.str"), "violin_trem", b, hi[:3], [(0, 8.0)], 0.28, release=0.8, cap=7.0)
            B.bassline(c.p("ten.osti"), "harp", b, "5.5.5.55" if i % 2 else "5.5.5.5.", r, iv, nr, 0.32, low=62, cap=1.5)
            if i == 7:
                c.p("ten.perc").play("timp_roll", 45, b, 4.0, 0.36, release=0.4)
        # chase -----------------------------------------------------------
        if sec == "A":       # spiccato celli and bass on a 3-3-2, tambourine, horn stabs
            B.bassline(c.p("ch.str"), "cello_spic", b, "R..R..R.R..R..8." if i % 2 else "R..R..R.R..R..R.", r, iv, nr, 0.55, low=40,
                       cap=0.8)
            B.bassline(c.p("ch.low"), "bass_arco", b, "R..R..R.", r, iv, nr, 0.52, low=28, cap=0.8)
            B.drums(c.p("ch.kit"), b, {"kick": "X..x..X...X.....", "snare": "....X.......X...", "tamb": "x.x.x.x."})
            if i in (3, 7):
                B.comp(c.p("ch.horn"), "horn_stac", b, B.voice(r, iv, 55, 67), [(2.5, 0.5), (3.5, 0.5, 1.1)], 0.6)
        elif sec == "B":     # violins in eighths over a straight four, the horns' echo motif
            B.osti(c.p("ch.str"), "violin_spic", b, B.voice(r, iv, 62, 76), "0.1.2.1." if i % 2 == 0 else "2.1.0.1.", 0.5, p=0.3, cap=0.6)
            B.bassline(c.p("ch.low"), "cello_spic", b, "R.R.R.R.", r, iv, nr, 0.5, low=40, cap=0.6)
            B.drums(c.p("ch.kit"), b, {"kick": "X...X...X...X...", "snare": "....X.......X.oo" if last else "....X.......X...",
                                       "tamb": "..x...x."})
        else:                # tutti pushes, timpani with the kick, crashes
            hits = [(0, 0.5, 1.1), (1.5, 0.4), (2.5, 0.4), (3.0, 0.6)]
            B.comp(c.p("ch.horn"), "horn_stac", b, B.voice(r, iv, 55, 67), hits, 0.55)
            B.bassline(c.p("ch.str"), "cello_spic", b, "R.RR.RR.R.RR.R8.", r, iv, nr, 0.52, low=40, cap=0.5)
            B.bassline(c.p("ch.low"), "bass_arco", b, "R.....R.R.......", r, iv, nr, 0.55, low=28, cap=1.0)
            c.p("ch.kit").play("timpani", 45 if r % 12 == 9 else 52, b, 1.0, 0.5, ring=True, cap=2.0)
            B.drums(c.p("ch.kit"), b, {"kick": "X.....X.X.......", "snare": "....X.......X...", "crash": "X" if i in (0, 4) else "."})
        # stalk -----------------------------------------------------------
        if sec == "A":
            B.drums(c.p("stalk"), b, {"kick": "x..o....x..o....", "shake": "o.o.o.o."})
        elif sec == "B":
            B.drums(c.p("stalk"), b, {"kick": "x.......", "conga_tap": ".o..o.o.", "tumba_tap": "...o...o"})
        else:
            B.drums(c.p("stalk"), b, {"kick": "x..o....x..o....", "log_lo": "....x.......x...", "log_hi": "...........o...."})
        # groove ----------------------------------------------------------
        if sec == "A":
            B.bassline(c.p("gr.bass"), "tuba_stac", b, "R.5.8.5.", r, iv, nr, 0.52, low=33, p=0.0)
            B.drums(c.p("gr.kit"), b, {"hat": "..x...x...x...x.", "hat_foot": "x...x...x...x..."})
        elif sec == "B":
            B.bassline(c.p("gr.bass"), "bass", b, "R..5..8.R..5..a.", r, iv, nr, 0.58, low=33)
            B.drums(c.p("gr.kit"), b, {"tamb": "..x...x.", "hat": "x.x.x.x."})
        else:
            B.bassline(c.p("gr.bass"), "tuba_stac", b, "R.R.5.5.", r, iv, nr, 0.52, low=33, p=0.0)
            B.drums(c.p("gr.kit"), b, {"shake": "xoxoxoxoxoxoxoxo"})
        # lift ------------------------------------------------------------
        if sec == "A":
            B.comp(c.p("lift.str"), "violins", b, hi[-3:], [(0, 4.0)], 0.32, release=0.5)
            B.osti(c.p("lift.glock"), "glock", b, [m + 12 for m in B.voice(r, iv, 67, 79)], "0.1.2.3." if i % 2 == 0 else "2.3.4.3.",
                   0.26, p=0.4, ring=True, cap=1.5)
        elif sec == "B":
            if i % 2 == 0:
                B.comp(c.p("lift.str"), "horn", b, B.voice(r, iv, 55, 70), [(0, 7.5)], 0.46, release=0.8)
                B.osti(c.p("lift.glock"), "harp", b + 2, B.voice(r, iv, 64, 76), "0123456789" + "." * 10, 0.3, p=0.3, ring=True,
                       cap=2.5)
        else:
            B.comp(c.p("lift.str"), "violins", b, [hi[-1] + 12 if hi[-1] + 12 <= 88 else hi[-1]], [(0, 4.0)], 0.3, release=0.5)
            c.p("lift.str").play("flute", hi[-2] if len(hi) > 1 else hi[0], b, 3.9, 0.36, p=-0.3, release=0.4)
            if i % 2 == 1:
                B.osti(c.p("lift.glock"), "glock", b + 2, [m + 12 for m in B.voice(r, iv, 67, 79)], "01230123", 0.22, p=0.4, ring=True,
                       cap=1.2)
            if i == 7:
                c.p("lift.glock").hit("perc", "cym_swell_m", b, 0.4, p=0.3)
    c.p("calm.lead").line("oboe", c.tune("A"), vel=0.36, legato=1.02, p=-0.15, release=0.25)
    c.p("calm.lead").line("flute", c.tune("B"), vel=0.38, legato=1.0, p=-0.15, release=0.25)
    c.p("calm.lead").line("clarinet", c.tune("C"), vel=0.38, legato=1.04, p=-0.15, release=0.25)
    k = c.h["key"]
    for bar, inv in ((8, False), (12, True)):
        c.p("ch.horn").line("horn", B.motif(k, invert=inv), bar * 4, vel=0.58, legato=0.9, release=0.2)
    for bar in (1, 5):
        c.p("ten.lead").line("bassoon_stac", B.motif(k - 12), bar * 4, vel=0.45, ring=True, cap=1.0)
    return {"calm": [("calm.bass", -20.0, 0.5), ("calm.kit", -26.0), ("calm.keys", -22.0), ("calm.lead", -18.0, 1.1)],
            "tension": [("ten.str", -21.5, 1.1), ("ten.osti", -22.0), ("ten.perc", -23.0), ("ten.lead", -24.0)],
            "chase": [("ch.str", -20.5), ("ch.low", -21.0, 0.6), ("ch.kit", -19.5, 0.7), ("ch.horn", -20.5, 1.1)],
            "stalk": [("stalk", -20.0)],
            "groove": [("gr.bass", -19.0, 0.5), ("gr.kit", -24.0)],
            "lift": [("lift.str", -19.0, 1.2), ("lift.glock", -23.0, 1.3)]}


WRITERS = {"museum": museum, "bank": bank, "casino": casino, "docks": docks}


def render(theme):
    """[calm, tension, chase, stalk, groove, lift] (equal length, in sync) and the song."""
    c = Ctx(theme)
    plan = WRITERS[theme](c)
    M.rooms()
    room = M.ROOM_HALL if c.h["hall"] else M.ROOM_CLUB
    stems = []
    for layer in LAYERS:
        x = B.mix([(c.parts[e[0]],) + tuple(e[1:]) for e in plan[layer]], room, c.h["wet"])
        stems.append(lp(x, 12000))
    main = M.master_group(stems[:3], M_LUFS)
    calm_l = lufs(main[0])
    out = list(main)
    for x, rel in zip(stems[3:], (-5.0, -2.0, -1.5)):
        y = x * 10 ** ((calm_l + rel - lufs(x)) / 20)
        if np.max(np.abs(y)) > 0.89:
            y = limit(y, -1.0)
        out.append(y)
    assert len(set(len(x) for x in out)) == 1
    return out, c.s


M_LUFS = -16.0
