"""The trailer's score on recorded CC0 instruments (tools/audio/sampler.py): an original caper in
D minor at 112.5 bpm, written note by note (in D minor, sounding a minor third lower in B minor) against the cue sheet (tools/trailer/sheet.gd), so
every section change and hit lands on the picture's cuts (one beat = 32 frames at 60 fps).

    python tools/audio/trailer_score.py      (needs the sample sets, numpy, scipy)

Writes packaging/trailer/work/score_music.f32 (48 kHz stereo float32, interleaved, exactly 164
beats) for tools/trailer/music.gd, which lays the game's sounds on top, mixes and writes the WAV.

Sections (bars of 4 beats), each with its own rhythm:
  intro   0-4   the story's cold open: held strings, a lone piano tune, harp, a timpani roll in
  title   5-6   the title hit: timpani, bass drum, low strings and a horn chord; glock sparkle
  verse   7-9   tiptoe: pizzicato bass on 1 and 2&, a marimba ostinato, hat and shaker
  rewind  10    the music runs backwards: a reversed piano swell into the drop
  drop1   11-14 the groove: bass drum and snare, walking pizz bass, piano comping; clarinet and
                xylophone play the hook
  montage 15-22 one device a bar: spiccato violins, bongos and tambourine; flute takes the answer
  break   23-24 cuffed: the band drops out to tremolo celli and a few piano notes
  build   25-26 the alarm: a snare roll and timpani roll swell, horns stab, the strings climb
  drop2   27-30 the escape: sixteenth shaker, spiccato strings, running bass, horn stabs, the hook
                up an octave; a crash on ESCAPED
  hideout 31-33 the payout: a soft bossa on piano, vibes and brushes
  players 34-35 the crew: the groove lifts again, glock on top
  end     36-40 the end card: the hook slowly on piano over warm strings, a held D minor
"""
import os
import sys

import numpy as np
from scipy.signal import resample_poly

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import band as B  # noqa: E402
import dsp  # noqa: E402
import music as M  # noqa: E402
import sampler  # noqa: E402
from dsp import SR, lp  # noqa: E402

BPM = 112.5
SHIFT = -3               # the whole score sounds a minor third below where it is written
BARS = 41
OUT = os.path.abspath(os.path.join(HERE, "..", "..", "packaging", "trailer", "work", "score_music.f32"))
TARGET = -14.5           # the score alone; music.gd adds the game's sounds and limits to -1.6 dBFS

V = {   # root (bass) and a close voicing
    "Dm9": (38, [53, 57, 60, 64]), "Bbmaj9": (34, [50, 53, 57, 60]), "Gm9": (31, [50, 53, 57, 58]),
    "A7": (33, [52, 55, 61, 64]), "A7sus": (33, [50, 55, 57, 64]), "Dadd9": (38, [53, 57, 62, 64]),
    "Bbmaj7": (34, [50, 53, 57, 62]), "Gm": (31, [50, 55, 58, 62]),
}
CHORDS = (["Dm9", "Bbmaj9", "Gm9", "A7", "A7sus"] + ["Dadd9", "Bbmaj9"] + ["Dm9", "Gm9", "A7"] + ["A7"] +
          ["Dm9", "Bbmaj9", "Gm9", "A7"] * 2 + ["Dm9", "Bbmaj9", "Gm9", "A7"] + ["Bbmaj7", "Gm"] + ["A7sus", "A7"] +
          ["Dm9", "Bbmaj9", "Gm9", "A7"] + ["Dm9", "Bbmaj9", "A7sus"] + ["Gm9", "A7"] +
          ["Dadd9", "Bbmaj9", "Gm9", "A7", "Dadd9"])
assert len(CHORDS) == BARS

INTRO_TUNE = "r/4 A4/2 D5/1 E5/1  F5/3 E5/1  D5/2 Bb4/2  A4/4"
VERSE_TUNE = "D5/1.5 E5/.5 F5/2  D5/1 Bb4/1 G4/2  A4/1 C#5/1 E5/2"
HOOK = ("A4/.5 D5/.5 r/.5 F5/.5 E5/.5 D5/.5 r/.5 A4/.5  Bb4/.5 D5/.5 r/.5 F5/.5 G5/1 F5/.5 E5/.5 "
        "D5/.5 G5/.5 r/.5 Bb5/.5 A5/.5 G5/.5 F5/.5 E5/.5  E5/1 C#5/.5 A4/.5 E5/1.5 r/.5")
ANSWER = ("D6/1 C6/.5 A5/.5 Bb5/1 A5/.5 F5/.5  D5/.5 F5/.5 Bb5/1 A5/1 G5/1 "
          "G5/.5 Bb5/.5 D6/1 C6/.5 Bb5/.5 A5/1  A5/1.5 G5/.5 E5/1 C#5/1")
END_TUNE = "A4/1 D5/1 F5/1 E5/1  D5/2 A4/2  Bb4/1 D5/1 G5/2  E5/3 r/1  D5/4"


def compose():
    s = M.Song(BPM, BARS, [(50, "m9")], key=62)
    M.rooms()
    # written in D minor, played a minor third lower (B minor), with no octave-up doublings
    bass, keys, lead, color, strings, drums, perc = (B.Moved(s, SHIFT) for _ in range(7))
    for bar, nm in enumerate(CHORDS):
        lo, v = V[nm]
        b = bar * 4
        if bar <= 4:                                         # intro: held strings, harp spread
            for m in v[:3]:
                strings.play("violas" if m >= 55 else "celli", m, b, 4.0, 0.28 + 0.04 * bar, p=-0.2, release=0.8)
            strings.play("celli", lo + 12, b, 4.0, 0.3 + 0.04 * bar, p=-0.3, release=0.8)
            if bar >= 1:
                for k, m in enumerate([lo + 12] + v):
                    color.play("harp", m, b + k * 0.25 + (2 if bar % 2 else 0), 2.0, 0.3, p=-0.3 + 0.12 * k,
                               ring=True, cap=3.0)
            if bar == 4:
                perc.play("timp_roll", 45, b, 4.0, 0.55, p=0.0, release=0.2)
                perc.hit("perc", "cym_swell_m", b, 0.5, p=0.1, cap=4.2)
        elif bar <= 6:                                       # title hit and ring
            if bar == 5:
                perc.play("timpani", 38, b, 0, 0.8, ring=True, cap=4.0)
                drums.hit("perc", "kick", b, 0.75, cap=3.0)
                perc.hit("perc", "crash", b, 0.55, p=0.2, cap=5.0)
                bass.play("bass_arco", lo, b, 6.0, 0.6, release=1.0)
                for m in (50, 57, 62, 65):
                    strings.play("horn", m, b, 3.5, 0.5, p=0.1 * (m % 3), release=0.8)
                for m in v:
                    strings.play("celli" if m < 55 else "violas", m, b, 7.5, 0.42, p=-0.15, release=1.0)
            for k, m in enumerate((74, 77, 81, 86)):
                color.play("glock", m, b + 1 + k * 0.5 + (bar - 5) * 0.25, 1.0, 0.2, p=0.35, ring=True, cap=2.0)
            if bar == 6:
                for k, m in enumerate((v[0] + 12, v[1] + 12, v[2] + 12)):
                    strings.play("violins", m, b, 4.0, 0.28, p=0.25, release=0.6)
                bass.play("cello_pizz", 45, b + 3, 0.5, 0.5, ring=True, cap=1.0)
                bass.play("cello_pizz", 37, b + 3.5, 0.5, 0.5, ring=True, cap=1.0)
        elif bar <= 9:                                       # verse: tiptoe
            for bt, m, vv in ((0, lo, 0.6), (1.5, lo + 7, 0.45), (2.5, lo + 12, 0.4), (3.5, lo + 7, 0.38)):
                bass.play("bass", m, b + bt, 0.6, vv, p=-0.05, ring=True, cap=1.2)
            ost = [v[0] + 12, v[2] + 12, v[1] + 12, v[3] + 12, v[2] + 12, v[1] + 12, v[3] + 12, v[2] + 12]
            for k, m in enumerate(ost):
                if (bar, k) in ((8, 3), (9, 6)):
                    continue
                color.play("marimba", m, b + k * 0.5, 0.5, 0.36 if k % 2 == 0 else 0.28, p=0.3, ring=True, cap=1.0)
            B.drums(drums, b, {"hat": "x.o.x.oxx.o.x.o." if bar != 9 else "x.o.x.o.x.oox.xo",
                               "shake": "..x...x...x...x."})
            for m in v:
                keys.piano(m, b + 1.5, 0.4, 0.22, p=0.2)
        elif bar == 10:                                      # rewind: a reversed piano swell into 44
            pass
        elif bar <= 22 or 27 <= bar <= 30 or 34 <= bar <= 35:   # the grooves
            sec = "drop1" if bar <= 14 else "montage" if bar <= 22 else "drop2" if bar <= 30 else "players"
            k4 = (bar - 11) % 4
            nlo = V[CHORDS[bar + 1]][0] if bar + 1 < BARS else lo
            if sec == "drop1":
                walk = [(0, lo, 0.62), (1, lo + 12, 0.42), (1.5, lo + 7, 0.48), (2.5, lo + 10, 0.45),
                        (3, lo + 7, 0.45), (3.5, nlo + 1 if k4 != 3 else nlo - 1, 0.4)]
                rows = {"kick": "x.......x.x.....", "snare": "....x.......x...", "hat": "x.x.x.x.x.x.x.xo"}
                if k4 == 3:
                    rows["snare"] = "....x.......x.oo"
                for bt, d, vv in ((0.5, 0.4, 0.28), (2, 0.9, 0.3), (3.5, 0.4, 0.24)):
                    for m in v:
                        keys.piano(m, b + bt, d, vv, p=0.2)
            elif sec == "montage":
                walk = [(0, lo, 0.62), (0.75, lo, 0.38), (1.5, lo + 7, 0.48), (2, lo + 12, 0.45),
                        (3, lo + 10, 0.42), (3.5, lo + 7, 0.4)]
                ph = (bar - 15) // 4
                rows = {"kick": "x.....x...x.....", "snare": "....x..o....x...",
                        "hat": "x.xxx.x.x.xxx.x." if ph == 0 else "x.x.x.x.x.x.x.x.",
                        "bongo_hi": "" if ph == 0 else "..x...x...x..x.x", "tamb": "" if ph == 0 else "....x.......x..."}
                for k in range(8):
                    m = v[[0, 2, 1, 3][k % 4]] + 12
                    strings.play("violin_spic", m, b + k * 0.5, 0.4, 0.34 if k % 2 == 0 else 0.26, p=0.3,
                                 release=0.1)
                for bt in (0, 1.5, 3) if ph == 0 else (0.5, 2, 2.75):
                    for m in v:
                        keys.piano(m, b + bt, 0.5, 0.26, p=0.2)
            elif sec == "drop2":
                walk = [(k * 0.5, [lo, lo + 12, lo + 7, lo + 12, lo + 3 if nm in ("Dm9", "Gm9", "Gm") else lo + 4,
                                   lo + 12, lo + 7, nlo + 1][k], 0.55 if k % 2 == 0 else 0.42) for k in range(8)]
                rows = {"kick": "x...x...x...x...", "snare": "....X.......X..o", "shake": "xoxoxoxoxoxoxoxo",
                        "hat": "..x...x...x...x."}
                if bar == 30:
                    rows["snare"] = "....X...X.X.XXXX"
                for k in range(16):
                    m = v[[0, 2, 1, 3, 2, 1, 0, 2][k % 8]] + 12
                    strings.play("violin_spic", m, b + k * 0.25, 0.22, 0.36 if k % 4 == 0 else 0.26, p=0.3,
                                 release=0.08)
                strings.play("cello_spic", lo + 12, b, 0.25, 0.45, p=-0.3, release=0.1)
                strings.play("cello_spic", lo + 12, b + 2, 0.25, 0.42, p=-0.3, release=0.1)
                for bt in (0, 1.5) if k4 % 2 == 0 else (0.5, 3):
                    for m in v[1:]:
                        strings.play("horn_stac", m, b + bt, 0.4, 0.45, p=0.1, release=0.1)
            else:                                            # players: lighter, glock on top
                walk = [(0, lo, 0.6), (1.5, lo + 7, 0.46), (2, lo + 12, 0.42), (3.5, nlo - 1, 0.4)]
                rows = {"kick": "x.......x.......", "snare": "....x.......x...", "hat": "x.x.x.x.x.x.x.x.",
                        "shake": "..x...x...x...x."}
                for k, m in enumerate(v + [v[1] + 12]):
                    color.play("glock", m + 12, b + k * 0.5, 0.5, 0.18, p=0.35, ring=True, cap=1.5)
                for m in v:
                    strings.play("violins", m + 12, b, 4.0, 0.3, p=0.25, release=0.6)
                    keys.piano(m, b + 0.5, 1.0, 0.26, p=0.2)
                    keys.piano(m, b + 2.5, 1.0, 0.22, p=0.2)
            for bt, m, vv in walk:
                bass.play("bass", m, b + bt, 0.45, vv, p=-0.05, ring=True, cap=0.9)
            B.drums(drums, b, {k: r for k, r in rows.items() if r})
            if bar in (11, 15, 19, 27, 34):
                drums.hit("perc", "crash", b, 0.45, p=0.25, cap=3.0)
        elif bar <= 24:                                      # breakdown: cuffed
            for m in (lo + 12, v[0]):
                strings.play("cello_trem", m, b, 4.0, 0.32, p=-0.25, release=0.5)
            for bt, m in ((0, v[2] + 12), (1.5, v[1] + 12), (3, v[3])):
                keys.piano(m, b + bt, 1.2, 0.28, p=0.15)
            bass.play("bass", lo, b, 3.5, 0.45, ring=True, cap=3.0)
        elif bar <= 26:                                      # build: the alarm
            if bar == 25:
                perc.hit("perc", "snare_roll", b, 0.6, cap=8.2)
                perc.play("timp_roll", 45, b, 8.0, 0.62, release=0.1)
                perc.hit("perc", "cym_swell_l", b + 2, 0.5, p=0.15, cap=6.2)
            for k in range(8):
                strings.play("violin_trem", v[k % 4] + 12 + (k // 4) * 2, b + k * 0.5, 0.5, 0.3 + 0.03 * k + 0.1 * (bar - 25),
                             p=0.25, release=0.1)
            for bt in (0, 1.5, 3) if bar == 25 else (0, 1, 2, 2.5, 3, 3.5):
                for m in v[1:]:
                    strings.play("horn_stac", m, b + bt, 0.4, 0.55 + 0.12 * (bar - 25), p=0.1, release=0.1)
                bass.play("bass", lo, b + bt, 0.4, 0.5, ring=True, cap=0.8)
            drums.hit("perc", "kick", b, 0.55, cap=1.5)
            drums.hit("perc", "kick", b + 2, 0.5, cap=1.5)
        elif bar <= 33:                                      # hideout: bossa
            for bt, m, vv in ((0, lo, 0.58), (1.5, lo + 7, 0.44), (2, lo + 7, 0.5), (3.5, lo, 0.4)):
                bass.play("bass", m, b + bt, 1.0, vv, p=-0.05, ring=True, cap=1.6)
            for bt, d, vv in ((0, 1.3, 0.3), (1.5, 0.8, 0.26), (3, 0.6, 0.24)):
                for m in v:
                    keys.piano(m, b + bt, d, vv, p=0.2)
            B.drums(perc, b, {"shake": "x.xxx.xxx.xxx.xx", "block": "..x....x..x....."})
        else:                                                # end card
            for m in v[:3]:
                strings.play("violas" if m >= 55 else "celli", m, b, 4.0 if bar < 40 else 8.0, 0.36, p=-0.2, release=1.2)
            strings.play("violins", v[3] + 12, b, 4.0 if bar < 40 else 8.0, 0.26, p=0.25, release=1.2)
            bass.play("bass_arco", lo, b, 4.0 if bar < 40 else 8.0, 0.42, release=1.2)
            for k, m in enumerate([lo + 12] + v):
                color.play("harp", m, b + k * 0.33, 3.0, 0.28, p=-0.3 + 0.12 * k, ring=True, cap=3.5)
            if bar == 36:
                drums.hit("perc", "crash", b, 0.4, p=0.25, cap=4.0)
                perc.play("timpani", 38, b, 0, 0.6, ring=True, cap=4.0)
            if bar == 40:
                perc.play("timpani", 38, b, 0, 0.45, ring=True, cap=4.0)
                for k, m in enumerate((86, 89, 93)):
                    color.play("glock", m, b + 1 + k * 0.75, 1.0, 0.18, p=0.35, ring=True, cap=3.0)
    # the tunes
    for m, bt, d, acc in B.tune(INTRO_TUNE, 0):
        lead.piano(m, bt, d, 0.36, p=0.1)
    for m, bt, d, acc in B.tune(VERSE_TUNE, 28):
        lead.piano(m, bt, d, 0.38, p=0.1)
    for m, bt, d, acc in B.tune(HOOK, 44):                  # drop 1: clarinet and xylophone
        lead.play("clarinet_stac" if d <= 0.5 else "clarinet", m, bt, d * 0.9, 0.5, p=-0.1, release=0.12)
        lead.play("xylo", m, bt, d, 0.28, p=0.3, ring=True, cap=0.8)
    for m, bt, d, acc in B.tune(HOOK, 60):                  # montage: marimba hook, then the flute answers
        lead.play("marimba", m, bt, d, 0.48, p=-0.1, ring=True, cap=1.0)
    for m, bt, d, acc in B.tune(ANSWER, 76):
        lead.play("flute_stac" if d <= 0.5 else "flute", m, bt, d * 0.9, 0.5, p=-0.1, release=0.15)
        lead.play("marimba", m, bt, d, 0.26, p=0.3, ring=True, cap=0.8)
    for m, bt, d, acc in B.tune(HOOK, 108):                 # escape: the hook up high
        lead.play("flute_stac" if d <= 0.5 else "flute", m + 12, bt, d * 0.9, 0.46, p=-0.1, release=0.1)
        lead.play("xylo", m, bt, d, 0.36, p=0.3, ring=True, cap=0.8)
        lead.play("clarinet_stac" if d <= 0.5 else "clarinet", m, bt, d * 0.9, 0.38, p=-0.25, release=0.1)
    hide = "F5/1.5 E5/.5 D5/1 A4/1  Bb4/.5 D5/.5 F5/1 A5/2  G5/1 E5/1 C#5/1 r/1"
    for m, bt, d, acc in B.tune(hide, 124):                 # hideout: vibes
        lead.play("vibes", m, bt, d, 0.48, p=-0.1, ring=True, cap=2.5)
    for m, bt, d, acc in B.tune("D5/.5 F5/.5 A5/1 G5/1 F5/1  E5/.5 G5/.5 A5/1 C#6/1 E6/1", 136):   # players
        lead.play("clarinet", m, bt, d * 0.95, 0.46, p=-0.1, release=0.15)
    for m, bt, d, acc in B.tune(END_TUNE, 144):
        lead.piano(m, bt, d, 0.38, p=0.1)
    # the rewind: a piano phrase played, reverbed and turned backwards, ending on beat 44
    n = len(lead.buf)
    rw = np.zeros((int(4 * s.beat * SR) + SR, 2))
    for k, m in enumerate((74, 69, 65, 62, 57, 53, 50, 38)):
        x = sampler.piano(m + SHIFT, 0.35, 0.5, release=0.8) * B._piano_norm()
        dsp.add(rw, x, int(k * 0.22 * SR))
    rw = dsp.reverb(rw, M.ROOM_HALL, 0.8)[:len(rw)][::-1]
    rw *= np.linspace(0.15, 1.0, len(rw))[:, None] ** 1.5
    end = int(s.t(44) * SR)
    dsp.add(color.buf, rw * 0.35, end - len(rw))
    parts = [(bass, -21.5, 0.4), (keys, -23.0, 0.8), (lead, -19.0, 0.9), (color, -24.5, 1.1),
             (strings, -22.0, 1.0), (drums, -21.0, 0.35), (perc, -23.0, 0.6)]
    return s, parts


def mixdown(s, parts):
    n = s.n
    out = np.zeros((n, 2))
    for pt, g, w in parts:
        y = pt.buf[:n]
        y = y * 10 ** ((g - dsp.lufs(y)) / 20) if np.abs(y).max() > 0 else y
        y = dsp.reverb(y, M.ROOM_HALL, 0.22 * w)[:n]
        if os.environ.get("ECHOLOOP_MIXLOG"):
            print("  part: %.1f LUFS" % dsp.lufs(y))
        out += y
    out = lp(out, 12000)
    out = M.compress(out, -14, 2.0, 0.01, 0.2)
    out = dsp.normalise(out, TARGET, ceiling=-1.5)
    return out


def main():
    s, parts = compose()
    x = mixdown(s, parts)
    y = resample_poly(x, 160, 147, axis=0)
    want = int(round(164 * 60.0 / BPM * 48000))
    y = np.pad(y, ((0, max(0, want - len(y))), (0, 0)))[:want]
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    y.astype("<f4").tofile(OUT)
    print("trailer score: %.3f s, %.1f LUFS, peak %.2f -> %s" % (len(y) / 48000, dsp.lufs(x), np.abs(y).max(), OUT))


if __name__ == "__main__":
    main()
