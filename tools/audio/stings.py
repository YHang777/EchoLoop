"""The stingers, on the same recorded CC0 band as the score (tools/audio/sampler.py).

Short, written note by note, mostly in D (the score's home key; the echo motif is quoted where
it fits). Each renders dry onto a beat grid and then through the hall, like the cues.

    go         loop start: a pizzicato pickup into a horn and string "Go!" chord
    spotted    the alarm: a horn diminished stab over tremolo violins, timpani and a cymbal
    fail       caught: a bassoon and tuba sigh down by half steps, a harp falls away
    win        the job is done: a marimba run into a horn and string D major, timpani, glock
    rewind     the loop resets: the echo motif on vibes and harp, reversed, into a vibes chord
    rank_up    a glock and vibes climb, a horn chord, a triangle
    purchase   two glock notes and a jingle of sleigh bells and tambourine
    near_miss  held breath: a cymbal swell into a quiet vibes and harmonics chord
    vault      the payoff: a timpani roll and string swell, then the door: horns, crash, glock
    triumph    the escape fanfare: the echo motif in major on horns over a snare march
"""
import numpy as np

import band as B
import music as M
from dsp import SR, fade, normalise, reverb

STING_LUFS = -14.0


class _S:
    """A one-shot song: parts on a beat grid, summed dry, then the hall (its tail kept)."""

    def __init__(self, bpm, length):
        bars = max(1, int(np.ceil((length + 2.0) / (240.0 / bpm))))
        self.s = M.Song(bpm, bars, [(50, "m")], key=62)
        self.length = length
        self.parts = []

    def part(self):
        p = B.Part(self.s)
        self.parts.append(p)
        return p

    def out(self, wet=0.28, levels=None):
        n = int((self.length + 1.5) * SR)
        x = np.zeros((n, 2))
        for i, p in enumerate(self.parts):
            y = p.buf[:n]
            if levels:
                y = y * levels[i]
            x[:len(y)] += y
        M.rooms()
        return reverb(x, M.ROOM_HALL, wet)[:n]


def _chord(p, inst, notes, beat, beats, vel, **kw):
    for i, m in enumerate(notes):
        p.play(inst, m, beat, beats, vel, p=-0.3 + 0.6 * i / max(1, len(notes) - 1), human=0.0, **kw)


def sting(name):
    if name == "go":
        g = _S(130, 1.8)
        pz, hn, pc = g.part(), g.part(), g.part()
        for k, m in enumerate((50, 57, 62)):                              # D A D, pizzicato pickup
            pz.play("cello_pizz", m, k * 0.25, 0.3, 0.6, p=-0.2, ring=True, cap=1.0, human=0)
            pz.play("violin_pizz", m + 12, k * 0.25, 0.3, 0.5, p=0.3, ring=True, cap=1.0, human=0)
        _chord(hn, "horn_stac", [50, 57, 62, 66], 1.0, 0.6, 0.7, cap=1.2)
        _chord(hn, "violin_spic", [69, 74, 78], 1.0, 0.4, 0.62, cap=0.8)
        pz.play("bass", 38, 1.0, 1.0, 0.7, ring=True, cap=2.0, human=0)
        pc.hit("perc", "kick", 1.0, 0.6, human=0)
        pc.hit("perc", "snare", 0.75, 0.35, human=0)
        pc.hit("perc", "crash", 1.0, 0.35, p=0.3, human=0)
        pc.play("glock", 86, 1.0, 1.0, 0.4, p=0.4, ring=True, cap=1.5, human=0)
        x = g.out(0.22, levels=[1.0, 1.1, 0.8])
    elif name == "spotted":
        g = _S(120, 1.9)
        hn, st, pc = g.part(), g.part(), g.part()
        _chord(hn, "horn", [50, 53, 56, 59], 0, 1.2, 0.85, release=0.4)       # D F Ab B: "Hey!"
        _chord(st, "violin_trem", [74, 77, 80], 0, 2.6, 0.5, release=0.4)
        st.play("cello_spic", 38, 0, 0.5, 0.7, ring=True, cap=1.0, human=0)
        pc.play("timpani", 45, 0, 1.0, 0.8, ring=True, cap=3.0, human=0)
        pc.hit("perc", "crash", 0, 0.5, p=0.3, human=0)
        pc.hit("perc", "kick", 0, 0.6, human=0)
        x = g.out(0.28, levels=[1.0, 0.8, 0.9])
    elif name == "fail":
        g = _S(110, 3.8)
        ww, hp, pc = g.part(), g.part(), g.part()
        for k, m in enumerate((55, 54, 53)):                              # G, F#, F ... E: a sigh
            ww.play("bassoon", m, k * 0.75, 0.62, 0.5, p=-0.1, release=0.12, human=0)
            ww.play("tuba", m - 12, k * 0.75, 0.62, 0.38, p=0.1, release=0.12, human=0)
        ww.play("bassoon", 52, 2.25, 2.0, 0.48, p=-0.1, release=0.5, human=0)
        ww.play("tuba", 40, 2.25, 2.0, 0.36, p=0.1, release=0.5, human=0)
        for k, m in enumerate((76, 72, 69, 64, 60, 57, 52)):
            hp.play("harp", m, 2.25 + k * 0.12, 1.0, 0.32 - 0.02 * k, p=0.4 - 0.1 * k, ring=True, cap=2.0, human=0)
        pc.play("timpani", 45, 2.25, 1.0, 0.45, ring=True, cap=2.0, human=0)
        pc.play("cello_pizz", 40, 2.25, 1.0, 0.5, ring=True, cap=1.5, human=0)
        x = g.out(0.25, levels=[1.0, 0.8, 0.7])
    elif name == "win":
        g = _S(120, 4.8)
        run, hn, st, pc, gl = g.part(), g.part(), g.part(), g.part(), g.part()
        for k, m in enumerate((62, 64, 66, 67, 69, 71, 73, 74)):          # a D major run up
            run.play("marimba", m + 12, k * 0.125, 0.5, 0.5 + 0.03 * k, p=-0.2 + 0.05 * k, ring=True, cap=1.0, human=0)
        for b, ch, d in ((1.5, (62, 66, 69), 0.35), (2.0, (62, 66, 69), 0.35), (3.0, (64, 67, 71), 0.6),
                         (4.0, (62, 66, 69, 74), 2.6)):
            _chord(hn, "horn_stac" if d < 1 else "horn", [m - 12 for m in ch], b, d, 0.7, release=0.5, cap=1.5 if d < 1 else 6.0)
        _chord(st, "violins", [74, 78, 81, 86], 4.0, 2.6, 0.5, release=0.6)
        st.play("celli", 50, 4.0, 2.6, 0.45, release=0.6, human=0)
        st.play("bass", 38, 4.0, 2.0, 0.7, ring=True, cap=3.0, human=0)
        pc.play("timpani", 45, 4.0, 1.0, 0.7, ring=True, cap=3.0, human=0)
        pc.play("timpani", 45, 3.0, 1.0, 0.45, ring=True, cap=1.0, human=0)
        for k in (1.5, 2.0, 3.0):
            pc.hit("perc", "snare", k, 0.4, human=0)
        pc.hit("perc", "crash", 4.0, 0.5, p=0.3, human=0)
        pc.hit("perc", "kick", 4.0, 0.6, human=0)
        for k, m in enumerate((86, 90, 93, 98)):
            gl.play("glock", m, 4.25 + k * 0.125, 1.0, 0.36, p=0.4, ring=True, cap=2.0, human=0)
        x = g.out(0.25, levels=[0.9, 1.0, 0.8, 0.8, 0.7])
    elif name == "rewind":
        g = _S(150, 3.8)
        back, land = g.part(), g.part()
        for m, bt, d, a in B.motif(74):                                   # the motif, then turned round
            back.play("vibes", m, bt, d, 0.6, p=0.0, ring=True, cap=2.0, human=0)
            back.play("harp", m - 12, bt, d, 0.4, p=-0.3, ring=True, cap=2.0, human=0)
        n = int(2.2 * SR)
        rev = back.buf[:n][::-1] * np.linspace(0.3, 1.0, n)[:, None]       # recorded notes, played backwards
        for i, m in enumerate((50, 57, 62, 65, 69)):
            land.play("vibes", m + 12, 0, 1.5, 0.55, p=-0.4 + 0.2 * i, ring=True, cap=2.5, human=0)
        land.play("harp", 50, 0, 1.0, 0.45, ring=True, cap=2.0, human=0)
        land.hit("perc", "triangle", 0, 0.3, p=0.4, human=0)
        x = np.zeros((int((3.8 + 1.5) * SR), 2))
        x[:n] += rev
        import sampler
        sw = sampler.hit("perc", "cym_swell_s", 0.32)                    # a cymbal swell into the landing
        sw = sw[:n]
        x[n - len(sw):n] += sw
        y = land.buf[:len(x) - n + int(0.05 * SR)]
        x[n - int(0.05 * SR):n - int(0.05 * SR) + len(y)] += y
        M.rooms()
        x = reverb(x, M.ROOM_HALL, 0.3)[:len(x)]
    elif name == "rank_up":
        g = _S(120, 2.6)
        up, hn = g.part(), g.part()
        for k, m in enumerate((62, 66, 69, 73, 74, 78, 81, 86)):
            up.play("glock" if k >= 4 else "vibes", m + 12, k * 0.125, 1.2, 0.5, p=-0.4 + 0.1 * k,
                    ring=True, cap=2.0, human=0)
        _chord(hn, "horn", [50, 57, 62, 66], 1.0, 1.4, 0.6, release=0.6)
        hn.hit("perc", "triangle", 1.0, 0.35, p=0.4, human=0)
        hn.play("harp", 38, 1.0, 1.0, 0.5, ring=True, cap=2.0, human=0)
        x = g.out(0.3, levels=[1.0, 0.85])
    elif name == "purchase":
        g = _S(120, 1.4)
        gl, jn = g.part(), g.part()
        gl.play("glock", 83, 0, 0.5, 0.5, p=-0.2, ring=True, cap=1.2, human=0)       # B .. E: "ka-ching"
        gl.play("glock", 88, 0.25, 1.0, 0.55, p=0.2, ring=True, cap=1.4, human=0)
        gl.play("marimba", 76, 0.25, 0.5, 0.4, p=0.0, ring=True, cap=1.0, human=0)
        jn.hit("perc", "sleigh", 0.02, 0.35, p=0.3, human=0)
        jn.hit("perc", "tamb_shake", 0.25, 0.35, p=-0.3, human=0)
        x = g.out(0.22, levels=[1.0, 0.6])
    elif name == "near_miss":
        g = _S(120, 2.7)
        sw, ch = g.part(), g.part()
        sw.hit("perc", "cym_swell_s", 0.0, 0.4, p=0.2, human=0)
        for i, m in enumerate((62, 67, 69, 74)):                          # a held, suspended chord
            ch.play("vibes", m, 2.2, 1.6, 0.42, p=-0.3 + 0.2 * i, ring=True, cap=2.5, human=0)
        ch.play("violins", 81, 2.2, 2.4, 0.28, p=0.3, release=0.8, human=0)
        ch.play("cello_pizz", 38, 2.2, 0.6, 0.45, ring=True, cap=1.5, human=0)
        x = g.out(0.35, levels=[0.8, 1.0])
    elif name == "vault":
        g = _S(100, 6.0)
        sw, hn, pc, gl = g.part(), g.part(), g.part(), g.part()
        pc.play("timp_roll", 45, 0, 3.0, 0.45, release=0.2, human=0)        # the roll and the swell
        pc.hit("perc", "cym_swell_m", 0.2, 0.4, p=0.3, human=0)
        _chord(sw, "violins", [62, 69, 74], 0, 3.0, 0.4, release=0.3)
        sw.play("celli", 50, 0, 3.0, 0.42, release=0.3, human=0)
        _chord(hn, "horn", [50, 54, 57, 62, 66], 3.0, 2.4, 0.75, release=0.8)  # the door gives: D major
        _chord(sw, "violins", [74, 78, 81, 86], 3.0, 2.4, 0.5, release=0.8)
        sw.play("bass", 38, 3.0, 2.0, 0.7, ring=True, cap=3.0, human=0)
        pc.play("timpani", 45, 3.0, 1.0, 0.8, ring=True, cap=3.0, human=0)
        pc.hit("perc", "crash", 3.0, 0.5, p=0.3, human=0)
        pc.hit("perc", "kick", 3.0, 0.6, human=0)
        for k, m in enumerate((86, 90, 93, 98, 102)):
            gl.play("glock", m, 3.25 + k * 0.125, 1.2, 0.36, p=0.4 - k * 0.12, ring=True, cap=2.0, human=0)
        for k, m in enumerate((62, 66, 69, 74, 78, 81, 86, 90)):
            gl.play("harp", m, 3.0 + k * 0.06, 1.0, 0.3, p=-0.3 + 0.08 * k, ring=True, cap=2.5, human=0)
        x = g.out(0.3, levels=[0.8, 1.0, 0.85, 0.7])
    elif name == "triumph":
        g = _S(120, 8.0)
        hn, st, pc, gl = g.part(), g.part(), g.part(), g.part()
        for k, m in enumerate((62, 66, 69, 74, 78)):                      # a glock and vibes curtain-up
            gl.play("vibes", m + 12, k * 0.2, 1.0, 0.5, p=0.3, ring=True, cap=1.5, human=0)
        for m, bt, d, a in B.motif(62, major=True):                       # the echo motif, in major
            hn.play("horn", m, 1.0 + bt, d * 0.92, 0.7 + 0.08 * a, p=-0.1, release=0.15, human=0)
            st.play("violins", m + 12, 1.0 + bt, d * 0.92, 0.42, p=0.2, release=0.15, human=0)
        for bt in range(1, 6):
            st.play("bass", 38 if bt % 2 else 45, bt, 1.0, 0.6, ring=True, cap=1.5, human=0)
        for bar in range(2):                                                # a snare march under it
            base = 1.0 + bar * 4
            B.drums(pc, base, {"kick": "X...x...X...x...", "snare_tap": "..o...o...o...o.", "snare": "....x.......x..."})
        _chord(hn, "horn", [50, 54, 57, 62, 66], 6.0, 3.0, 0.8, release=0.8)
        _chord(st, "violins", [74, 78, 81, 86], 6.0, 3.0, 0.5, release=0.8)
        st.play("celli", 50, 6.0, 3.0, 0.5, release=0.8, human=0)
        pc.play("timpani", 45, 6.0, 1.0, 0.8, ring=True, cap=3.0, human=0)
        pc.hit("perc", "crash", 6.0, 0.55, p=0.3, human=0)
        for k, m in enumerate((86, 90, 93, 98, 102)):
            gl.play("glock", m, 6.25 + k * 0.125, 1.2, 0.36, p=0.4, ring=True, cap=2.0, human=0)
        x = g.out(0.25, levels=[1.0, 0.75, 0.75, 0.6])
    else:
        raise KeyError(name)
    x = fade(x, 0.0, 0.25)
    return normalise(x, STING_LUFS, ceiling=-1.0)


STINGS = ["win", "fail", "spotted", "rewind", "rank_up", "purchase", "go", "near_miss", "vault", "triumph"]
