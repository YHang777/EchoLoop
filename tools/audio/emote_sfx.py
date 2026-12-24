"""The emote wheel's little piano gestures, on the score's recorded piano (tools/audio/sampler.py,
FreePats "Upright Piano KW", CC0). One short phrase per emote, mostly in D like the score, soft
and dry with a touch of the room, so they sit with the music instead of over it.

    python tools/audio/emote_sfx.py         (needs the piano samples, numpy, scipy, ffmpeg)

Writes assets/audio/sfx/emote_<kind>.ogg; Sfx.EVENTS plays them over the bank's crew sounds.
"""
import os
import sys
import tempfile

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import dsp  # noqa: E402
from dsp import SR  # noqa: E402
import sampler  # noqa: E402

OUT = os.path.abspath(os.path.join(HERE, "..", "..", "assets", "audio", "sfx"))
TARGET = -20.0           # as build.py SFX_TARGET: the mix table in sfx.gd sets the real level

# [start (s), midi, held (s), velocity]: D major around the middle of the keyboard
PHRASES = {
    # a bright little run up and a sparkling top chord: hooray
    "party": [(0.0, 62, 0.1, 0.45), (0.07, 66, 0.1, 0.45), (0.14, 69, 0.1, 0.5), (0.21, 74, 0.5, 0.55),
              (0.21, 78, 0.5, 0.45), (0.21, 81, 0.5, 0.4)],
    # a quick swirl up and down: round and round
    "twirl": [(i * 0.045, m, 0.08, 0.38) for i, m in enumerate([74, 76, 78, 79, 81, 79, 78, 76, 74])],
    # two proud low chords, the second bigger: ta-DAH
    "flex": [(0.0, 38, 0.18, 0.5), (0.0, 45, 0.18, 0.45), (0.0, 50, 0.18, 0.45),
             (0.26, 38, 0.6, 0.62), (0.26, 45, 0.6, 0.55), (0.26, 50, 0.6, 0.55), (0.26, 54, 0.6, 0.5)],
    # a cool, sly walk down with a blue note: smooth
    "slide": [(0.0, 69, 0.14, 0.4), (0.12, 68, 0.14, 0.36), (0.24, 66, 0.14, 0.36), (0.36, 62, 0.5, 0.42),
              (0.36, 57, 0.5, 0.32)],
    # a sigh falling away and a soft low thud: down they go
    "faint": [(0.0, 76, 0.18, 0.42), (0.16, 72, 0.18, 0.38), (0.32, 69, 0.18, 0.34), (0.48, 65, 0.35, 0.3),
              (0.72, 38, 0.7, 0.42), (0.72, 45, 0.7, 0.32)],
    # a rolling arpeggio over the top and back: tumble
    "roll": [(i * 0.055, m, 0.1, 0.4) for i, m in enumerate([62, 66, 69, 74, 69, 66, 62])],
    # two sneaky staccato notes, a semitone apart, and a low question: hmm
    "sideeye": [(0.0, 57, 0.07, 0.36), (0.22, 58, 0.07, 0.36), (0.5, 50, 0.3, 0.3), (0.5, 56, 0.3, 0.28)],
    # a cheeky high cluster plink: bonk
    "bonk": [(0.0, 86, 0.06, 0.55), (0.0, 87, 0.06, 0.5), (0.0, 91, 0.06, 0.45), (0.09, 74, 0.25, 0.35)],
}


def render(kind):
    notes = PHRASES[kind]
    end = max(s + d for s, _, d, _ in notes) + 0.9
    x = np.zeros((int(end * SR) + 1, 2))
    for s, m, d, v in notes:
        y = sampler.piano(m, d, v, release=0.3)
        i = int(s * SR)
        n = min(len(y), len(x) - i)
        x[i:i + n] += y[:n]
    x = dsp.reverb(x, dsp.ir(0.9, bright=5000.0), 0.14)[:len(x)]
    return dsp.fade(x, 0.002, 0.25)


def main():
    tmp = tempfile.mkdtemp(prefix="echoloop_emote_")
    for kind in PHRASES:
        x = dsp.normalise(render(kind), TARGET, short=True, ceiling=-1.0)
        p = os.path.join(OUT, "emote_%s.ogg" % kind)
        dsp.write_ogg(p, x, tmp, q=5)
        print("wrote", p, "%.2f s" % (len(x) / SR))


if __name__ == "__main__":
    main()
