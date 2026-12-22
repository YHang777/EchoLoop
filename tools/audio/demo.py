"""A listening montage of the game's audio -> shots/audio_demo.ogg

    python tools/audio/demo.py

Mixes the shipped .ogg files the way the game does (stems layered on the beat, stingers
ducking the score, positional one-shots panned) so the whole palette can be heard in ~90 s.
"""
import os
import subprocess
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
A = os.path.join(ROOT, "assets", "audio")
SR = 44100

from dsp import limit, write_ogg  # noqa: E402


def load(rel):
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", os.path.join(A, rel + ".ogg"), "-f", "f32le", "-ac", "2",
                          "-ar", str(SR), "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).reshape(-1, 2).astype(float)


def db(x):
    return 10 ** (x / 20)


class Mix:
    def __init__(self, sec):
        self.buf = np.zeros((int(sec * SR), 2))

    def put(self, x, at, gain_db=0.0, pan=0.0, fade_in=0.0, fade_out=0.0, length=None):
        x = x if length is None else np.resize(x, (int(length * SR), 2))
        x = x * db(gain_db)
        if pan:
            a = (pan + 1) * np.pi / 4
            m = x.mean(axis=1)
            x = np.stack([m * np.cos(a), m * np.sin(a)], axis=1) * np.sqrt(2)
        if fade_in:
            k = int(fade_in * SR)
            x[:k] *= np.linspace(0, 1, k)[:, None]
        if fade_out:
            k = int(fade_out * SR)
            x[-k:] *= np.linspace(1, 0, k)[:, None]
        s = int(at * SR)
        n = min(len(x), len(self.buf) - s)
        self.buf[s:s + n] += x[:n]

    def sfx(self, name, at, gain_db=0.0, pan=0.0, v=1):
        p = "sfx/%s_%d" % (name, v)
        if not os.path.exists(os.path.join(A, p + ".ogg")):
            p = "sfx/" + name
        self.put(load(p), at, gain_db, pan)


def layered(theme, start, length, plan, bpm):
    """plan: [(time from start, intensity)]; layers move on the next beat like the game."""
    stems = [load("music/%s_%s" % (theme, k)) for k in ("calm", "tension", "chase")]
    n = int(length * SR)
    stems = [np.resize(s, (n, 2)) for s in stems]
    beat = 60.0 / bpm
    targets = [[1, 0, 0], [1, 1, 0], [0.8, 1, 1]]
    g = np.zeros((3, n))
    cur = np.array([1.0, 0, 0])
    tgt = np.array([1.0, 0, 0])
    events = sorted(plan)
    ei = 0
    step = 1.0 / SR
    for i in range(0, n, 64):
        t = i / SR
        while ei < len(events) and t >= np.ceil(events[ei][0] / beat) * beat:     # on the beat
            tgt = np.array(targets[events[ei][1]], dtype=float)
            ei += 1
        for k in range(3):
            rate = 1.0 / (beat * (1.0 if tgt[k] > cur[k] else 8.0))
            cur[k] += np.clip(tgt[k] - cur[k], -rate * 64 * step, rate * 64 * step)
        g[:, i:i + 64] = cur[:, None]
    out = sum(stems[k] * np.maximum(g[k], 1e-4)[:, None] for k in range(3))
    return out


def main():
    m = Mix(96)
    # 0: title theme
    m.put(load("music/title"), 0.0, -3, length=14, fade_out=2.0)
    # 12: hideout lounge with the interface on top
    m.put(load("music/lounge"), 12.5, -6, length=11, fade_in=1.0, fade_out=1.5)
    for i, (n, t) in enumerate([("ui_move", 14.0), ("ui_move", 14.3), ("ui_move", 14.6), ("ui_select", 15.0),
                                ("ui_tab", 15.8), ("ui_move", 16.3), ("ui_error", 16.8), ("ui_toast", 17.6)]):
        m.sfx(n, t, {"ui_move": -9, "ui_select": -6, "ui_tab": -6, "ui_error": -6, "ui_toast": -7}[n], v=1 + i % 2)
    m.put(load("music/sting_purchase"), 18.6, -8)
    m.put(load("music/sting_rank_up"), 20.4, -6)
    # 23: briefing, then GO
    m.put(load("music/briefing"), 23.5, -6, length=6, fade_in=0.5, fade_out=1.0)
    m.put(load("music/sting_go"), 29.0, -8)
    # 30: museum heist: calm -> a guard hears something -> the alarm -> police on the way
    t0 = 30.5
    mus = layered("museum", t0, 34, [(9.0, 1), (17.0, 2)], 96)
    duck = np.ones(len(mus))
    for at, depth, ln in ((17.0, -10, 2.5),):
        a, b = int(at * SR), int((at + ln) * SR)
        duck[a:b] = db(depth)
    from scipy.signal import lfilter
    duck = lfilter([0.0005], [1, -0.9995], duck, zi=[0.9995])[0]
    m.put(mus * duck[:, None], t0, -5, fade_out=2.0)
    m.put(load("amb/amb_museum"), t0, 0, length=34, fade_in=1.0, fade_out=2.0)
    for k in range(14):                                     # walking on the parquet
        m.sfx("step_wood", t0 + 0.6 + k * 0.42, -12, v=1 + k % 6)
    m.sfx("door", t0 + 2.2, -6, pan=0.4)
    for k, d in enumerate((4, 7, 1, 9)):
        m.sfx("key_%d" % d, t0 + 4.2 + k * 0.28, -8)
    m.sfx("code_ok", t0 + 5.5, -4)
    m.sfx("grab", t0 + 7.0, -4, v=2)
    m.sfx("crew_yay", t0 + 7.15, -7, v=1)
    for k in range(5):
        m.sfx("step_guard", t0 + 8.0 + k * 0.5, -16 + k, pan=-0.5, v=1 + k % 5)
    m.sfx("huh", t0 + 9.0, -3, pan=-0.5, v=2)
    m.sfx("chat", t0 + 12.0, -8, pan=-0.6, v=3)
    m.sfx("click", t0 + 13.0, -8, pan=0.3)
    m.sfx("guard_hey", t0 + 16.6, -2, pan=-0.3, v=1)
    m.sfx("alarm", t0 + 17.0, -4)
    m.put(load("music/sting_spotted"), t0 + 17.0, -6)
    m.sfx("siren", t0 + 18.5, -6)
    far, near = load("sfx/loop_siren_far"), load("sfx/loop_siren_near")
    m.put(far, t0 + 20, -20, length=12, fade_in=3.0, fade_out=1.0)
    m.put(near, t0 + 26, -16, length=6, fade_in=5.0, fade_out=0.5)
    for k in range(10):
        m.sfx("step_wood", t0 + 19.5 + k * 0.3, -8, v=1 + k % 6)
    m.sfx("cuffs", t0 + 31.0, -4)
    m.sfx("crew_eep", t0 + 31.05, -5, v=2)
    m.put(load("music/sting_fail"), t0 + 32.0, -6)
    # 66: the loop rewinds; gadgets in the bank; the win
    m.put(load("music/sting_rewind"), 66.5, -6)
    m.sfx("echo_spawn", 69.5, -9)
    bank = layered("bank", 70, 16, [(6.0, 1), (10.0, 0)], 104)
    m.put(bank, 70, -5, fade_in=0.5, fade_out=2.0)
    m.put(load("amb/amb_bank"), 70, 0, length=16, fade_in=1.0, fade_out=2.0)
    for n, t, p in [("emp", 71.5, 0.3), ("dart", 73.0, -0.2), ("snore", 73.6, -0.4), ("grapple", 75.0, 0.0),
                    ("goo", 76.5, 0.4), ("chirp", 77.5, -0.5), ("radio_on", 78.5, 0.5), ("relay_ok", 80.5, 0.0),
                    ("power_off", 81.5, 0.0)]:
        m.sfx(n, t, -6, pan=p)
    m.put(load("music/sting_win"), 86.0, -5)
    m.sfx("crew_cheer", 86.5, -5, v=1)
    m.sfx("crew_cheer", 86.7, -7, pan=0.4, v=3)
    out = limit(m.buf * db(3.0), -1.0)     # the game's master gain staging, brought up for listening
    os.makedirs(os.path.join(ROOT, "shots"), exist_ok=True)
    tmp = os.path.join(os.environ.get("TEMP", "."), "echoloop_demo")
    os.makedirs(tmp, exist_ok=True)
    write_ogg(os.path.join(ROOT, "shots", "audio_demo.ogg"), out, tmp)
    print("wrote shots/audio_demo.ogg", len(out) / SR, "s")


if __name__ == "__main__":
    main()
