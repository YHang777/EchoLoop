"""The interactive audio, heard in ~90 s -> shots/audio_interactive_demo.ogg

    python tools/audio/interactive_demo.py

Mixes the shipped files the way scripts/sfx.gd reacts to play: six heist stems whose gains
follow the game's signals (section changes on bar lines, stems on the beat), the near-miss,
vault and triumph stingers, a clock on the beat in the last 10 s, the rewind's tape dip, the
echoes' ghost sounds (the Ghost bus: thin, slap delay, long tail), muffling through walls (the
Occ buses), hold tones, lockpick tension clicks and the interface. Prints its loudness.
"""
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))

from demo import Mix, db, load  # noqa: E402
from dsp import SR, hp, ir, limit, lp, lufs, reverb, sweep_lp, write_ogg  # noqa: E402

THEME, BPM = "bank", 104.0
BEAT = 60.0 / BPM
BAR = BEAT * 4
STEMS = ("calm", "tension", "chase", "stalk", "groove", "lift")


def stems_mix(start, length, plan, dip_at=None):
    """plan: [(t, {stem: gain}, bar?)] from `start`. A change waits for the next bar line (or beat)
    like the game; stems rise over a beat and fall over two bars (one for the extra stems)."""
    n = int(length * SR)
    st = {k: np.resize(load("music/%s_%s" % (THEME, k)), (n, 2)) for k in STEMS}
    g = {k: np.zeros(n) for k in STEMS}
    cur = {k: (1.0 if k == "calm" else 0.0) for k in STEMS}
    tgt = dict(cur)
    ev = sorted(plan, key=lambda e: e[0])
    ei = 0
    blk = 64
    for i in range(0, n, blk):
        t = i / SR
        while ei < len(ev):
            q = BAR if ev[ei][2] else BEAT
            if t >= np.ceil(ev[ei][0] / q - 1e-9) * q:
                tgt.update(ev[ei][1])
                ei += 1
            else:
                break
        for k in STEMS:
            up = tgt[k] > cur[k]
            rate = 1.0 / (BEAT * (1.0 if up else (8.0 if k in ("calm", "tension", "chase") else 4.0)))
            cur[k] += np.clip(tgt[k] - cur[k], -rate * blk / SR, rate * blk / SR)
            g[k][i:i + blk] = cur[k]
    out = sum(st[k] * g[k][:, None] for k in STEMS)
    if dip_at is not None:            # the rewind: the tape slows (pitch and speed dip) as it fades
        a = int(dip_at * SR)
        m = int(1.3 * SR)
        k = np.clip(np.arange(m) / (1.1 * SR), 0, 1)
        rate = 1.0 - 0.58 * k ** 2
        pos = a + np.cumsum(rate)
        seg = np.stack([np.interp(pos, np.arange(n), out[:, c]) for c in range(2)], axis=1)
        seg *= np.linspace(1, 0, m)[:, None] ** 1.5
        out[a:a + m] = seg
        out[a + m:] = 0
    return out


def ghost(x, pan=0.0):
    """The Ghost bus: high-pass 280, low-pass 5200, slap taps at 190 / 380 ms, a long airy room."""
    m = x.mean(axis=1)
    m = lp(hp(m, 280), 5200)
    y = np.concatenate([m, np.zeros(int(0.4 * SR))])
    for d, lvl in ((0.19, db(-9)), (0.38, db(-15))):
        k = int(d * SR)
        y[k:k + len(m)] += m * lvl
    a = (pan + 1) * np.pi / 4
    st = np.stack([y * np.cos(a), y * np.sin(a)], axis=1) * np.sqrt(2)
    wet = reverb(st, ir(2.2, 0.04, 5000, seed_=91), 0.45)[:len(st) + int(1.5 * SR)]
    return wet


def occluded(x, walls):
    m = x.mean(axis=1)
    m = lp(m, 1900 if walls == 1 else 750) * db(-4 * walls)
    return np.stack([m, m], axis=1)


def main():
    M = Mix(92)

    def sfx(name, at, g=0.0, pan=0.0, v=1, pitch=1.0):
        p = "sfx/%s_%d" % (name, v)
        if not os.path.exists(os.path.join(ROOT, "assets", "audio", p + ".ogg")):
            p = "sfx/" + name
        x = load(p)
        if pitch != 1.0:
            idx = np.arange(0, len(x) - 1, pitch)
            x = np.stack([np.interp(idx, np.arange(len(x)), x[:, c]) for c in range(2)], axis=1)
        M.put(x, at, g, pan)

    def music(name, at, g=0.0, length=None, fade_in=0.0, fade_out=0.0):
        M.put(load("music/" + name), at, g, length=length, fade_in=fade_in, fade_out=fade_out)

    # ---- 0: the interface (hideout lounge): hover, slider, toggles, tabs, a locked buzz
    music("lounge", 0.0, -8, length=9.0, fade_in=0.5, fade_out=1.2)
    for i in range(5):
        sfx("ui_hover", 0.5 + i * 0.16, -16, v=1 + i % 3)
    sfx("ui_swipe", 1.5, -10, v=1)
    for i in range(8):
        sfx("ui_slider", 2.2 + i * 0.09, -13, pitch=0.75 + 0.75 * i / 7)
    sfx("ui_on", 3.4, -8)
    sfx("ui_off", 4.0, -8)
    sfx("ui_on", 4.5, -8)
    sfx("ui_swipe", 5.1, -10, v=2)
    sfx("ui_buzz", 5.8, -10)
    sfx("ui_select", 6.5, -6)
    # ---- 9: loop 1 in the bank. GO, sneaking, a guard comes close, the drums take over
    t0 = 9.0
    plan = [
        (0.0, {"calm": 1.0}, True),
        (4.0, {"stalk": 0.5, "calm": 0.7}, False),        # a guard two rooms away (behind walls)
        (7.0, {"stalk": 1.0, "calm": 0.4}, False),        # he's close: just the heartbeat
        (9.0, {"tension": 0.35}, False),                  # half-seen (suspicion climbs)
        (12.5, {"tension": 0.0}, False),                  # ... and it fades: near miss
        (14.0, {"stalk": 0.0, "calm": 1.0}, False),
        (22.0, {"groove": 1.0}, False),                   # the money bag in hand
        (27.0, {"tension": 0.6}, False),                  # 10 s left
        (32.0, {"tension": 1.0, "chase": 1.0, "calm": 0.8, "groove": 0.75}, False),   # the alarm (chase: next beat)
    ]
    rw = 40.5                                             # time's up: the rewind
    mus = stems_mix(t0, rw - t0 + 1.4, plan, dip_at=rw - t0)
    # the tablet: a short low-pass sweep on the score
    a, b = int(2.0 * SR), int(4.2 * SR)
    cut = np.concatenate([np.geomspace(20000, 1500, int(0.5 * SR)), np.full(b - a - SR, 1500.0), np.geomspace(1500, 20000, int(0.5 * SR))])
    mus[a:a + len(cut)] = np.stack([sweep_lp(mus[a:a + len(cut), c], cut) for c in range(2)], axis=1)
    duck = np.ones(len(mus))
    for at, depth, ln in ((12.5, -4, 2.0), (17.0, -7, 5.0), (32.0, -10, 2.0)):
        duck[int(at * SR):int((at + ln) * SR)] = db(depth)
    from scipy.signal import lfilter
    duck = lfilter([0.0006], [1, -0.9994], duck, zi=[0.9994])[0]
    M.put(mus * duck[:, None] * db(-5), t0)
    M.put(load("amb/amb_bank"), t0, 0, length=rw - t0 + 1.0, fade_in=1.0, fade_out=1.0)
    music("sting_go", t0, -8)
    for k in range(8):
        sfx("step_marble", t0 + 0.4 + k * 0.42, -14, v=1 + k % 6)
    for k in range(10):                                   # boots: through two walls, one, then clear
        w = 2 if k < 3 else (1 if k < 6 else 0)
        x = load("sfx/step_guard_%d" % (1 + k % 5))
        M.put(occluded(x, w) if w else x, t0 + 4.0 + k * 0.5, -13 + k * 0.8, pan=-0.5 + k * 0.04)
    M.put(load("sfx/loop_servo"), t0 + 5.0, -18, pan=0.5, length=4.0, fade_in=0.5, fade_out=0.5)
    sfx("huh", t0 + 9.2, -3, pan=-0.3, v=2)
    music("sting_near_miss", t0 + 12.4, -9)
    # hold-to-use: the tape hack (a rising tone, then it resolves)
    hold = load("sfx/loop_hold")
    n = int(2.4 * SR)
    pr = 0.75 + 0.8 * np.linspace(0, 1, n)
    pos = np.cumsum(pr)
    h = np.stack([np.interp(pos % (len(hold) - 1), np.arange(len(hold)), hold[:, c]) for c in range(2)], axis=1)
    h *= np.linspace(db(-15), db(-10), n)[:, None]
    M.put(h, t0 + 14.6, 0, fade_in=0.05, fade_out=0.05)
    sfx("hold_done", t0 + 17.0, -7)
    # lockpick: tension clicks, quicker as the needle nears the sweet spot, then the vault
    tt = t0 + 18.0
    for i in range(14):
        prox = abs(np.sin(i / 13 * np.pi))
        sfx("pick_tick", tt, -13 + 4 * prox, v=1 + i % 3, pitch=0.9 + 0.35 * prox)
        tt += 0.24 - 0.19 * prox ** 2
        if i in (5, 9):
            sfx("pick_hit", tt, -6, v=1 + i % 4)
    sfx("unlock", t0 + 21.5, -5)
    music("sting_vault", t0 + 17.0, -6)
    sfx("door", t0 + 20.0, -6, pan=0.2)
    sfx("creak", t0 + 20.1, -7, pan=0.2)
    sfx("grab", t0 + 22.0, -4, v=2)
    sfx("crew_high5", t0 + 22.15, -6, v=1)
    sfx("crew_high5", t0 + 22.25, -8, pan=0.5, v=3)
    for k in range(9):                                    # heavy steps with the bag
        sfx("step_marble", t0 + 23.0 + k * 0.47, -12, v=1 + k % 6, pitch=0.93)
        sfx("step_heavy", t0 + 23.0 + k * 0.47, -15, v=1 + k % 3)
        if k % 2 == 0:
            sfx("carry", t0 + 23.1 + k * 0.47, -16, v=1 + k % 4)
    # the last 10 s: a clock on the beat (louder in the last 3)
    for k in range(int(10 / BEAT)):
        at = np.ceil(27.0 / BEAT) * BEAT + k * BEAT
        if at > 31.8:
            break
        sfx("clock_tick" if k % 2 == 0 else "clock_tock", t0 + at, -10)
    sfx("windup", t0 + 30.0, -12)
    sfx("whoosh", t0 + 30.09, -9, v=1)
    sfx("land_hard", t0 + 30.7, -6, pan=0.4, v=1)
    # the alarm: spotted, the crew gasps, the chase, the siren from the exit (right)
    sfx("guard_hey", t0 + 31.6, -2, pan=-0.3)
    sfx("alarm", t0 + 32.0, -4)
    music("sting_spotted", t0 + 32.0, -6)
    sfx("crew_gasp", t0 + 32.2, -6)
    sfx("siren", t0 + 33.3, -6)
    M.put(load("sfx/loop_siren_far"), t0 + 34.0, -20, pan=0.6, length=6.5, fade_in=2.0, fade_out=0.5)
    for k in range(10):
        sfx("step_marble", t0 + 33.5 + k * 0.3, -9, v=1 + k % 6)
    sfx("shove", t0 + 36.0, -5, pan=-0.3)
    sfx("stumble", t0 + 36.1, -8)
    music("sting_rewind", rw, -6)
    # ---- 44: loop 2. The echoes: your past selves as ghosts. Then the vault, the escape, triumph
    t1 = 44.5
    plan2 = [
        (0.0, {"calm": 1.0}, True),
        (9.0, {"groove": 1.0}, False),
        (12.5, {"chase": 1.0, "tension": 1.0, "calm": 0.8, "groove": 0.75}, False),
        (14.0, {"lift": 1.0}, False),
    ]
    end = 83.0
    mus2 = stems_mix(t1, end - t1 + 0.5, plan2)
    duck = np.ones(len(mus2))
    for at, depth, ln in ((7.0, -7, 5.0),):
        duck[int(at * SR):int((at + ln) * SR)] = db(depth)
    duck = lfilter([0.0006], [1, -0.9994], duck, zi=[0.9994])[0]
    M.put(mus2 * duck[:, None] * db(-5), t1, fade_out=0.6)
    M.put(load("amb/amb_bank"), t1, 0, length=end - t1, fade_in=1.0, fade_out=1.0)
    music("sting_go", t1, -8)
    sfx("echo_spawn", t1 + 0.3, -9)
    for k in range(12):                                   # the echo of loop 1 walks beside you (left)
        M.put(ghost(load("sfx/step_marble_%d" % (1 + k % 6)), -0.6), t1 + 0.8 + k * 0.42, -20)
        M.put(load("sfx/step_marble_%d" % (1 + (k + 3) % 6)), t1 + 1.0 + k * 0.44, -14)
        if k % 3 == 0:
            M.put(load("sfx/ghost_swell_%d" % (1 + k % 2)), t1 + 0.8 + k * 0.42 - 0.3, -14, pan=-0.6)
    M.put(ghost(load("sfx/door_2"), 0.5), t1 + 3.2, -9)
    M.put(load("sfx/ghost_swell_1"), t1 + 2.8, -14, pan=0.5)
    M.put(ghost(load("sfx/key_4"), 0.4), t1 + 4.5, -11)
    M.put(ghost(load("sfx/key_7"), 0.4), t1 + 4.8, -11)
    M.put(ghost(load("sfx/code_ok"), 0.4), t1 + 5.3, -7)
    M.put(ghost(load("sfx/grab_3"), -0.4), t1 + 6.2, -7)
    # the vault, for real this time
    sfx("wheel_open", t1 + 6.0, -10)
    sfx("wheel_tick", t1 + 6.3, -12, v=2)
    sfx("ping", t1 + 6.6, -6, v=1)
    sfx("crew_hey", t1 + 6.6, -8, v=1)
    music("sting_vault", t1 + 7.0, -6)
    sfx("clunk", t1 + 10.0, -4)
    sfx("grab", t1 + 9.2, -4, v=1)
    sfx("crew_high5", t1 + 9.35, -6, v=2)
    for k in range(6):
        sfx("step_marble", t1 + 10.0 + k * 0.47, -12, v=1 + k % 6, pitch=0.93)
        sfx("step_heavy", t1 + 10.0 + k * 0.47, -15, v=1 + k % 3)
    sfx("gadget_charge", t1 + 11.5, -12)
    sfx("emp", t1 + 11.6, -5, pan=0.3)
    sfx("gadget_ready", t1 + 12.1, -10)
    sfx("alarm", t1 + 12.5, -6)
    sfx("crew_gasp", t1 + 12.7, -6, pan=0.4)
    M.put(load("sfx/loop_siren_far"), t1 + 13.0, -22, pan=0.7, length=12.0, fade_in=2.0, fade_out=1.0)
    M.put(load("sfx/loop_siren_near"), t1 + 20.0, -18, pan=0.7, length=6.0, fade_in=4.0, fade_out=0.5)
    for k in range(34):                                   # running for the exit with the bag
        sfx("step_marble", t1 + 13.5 + k * 0.33, -9, v=1 + k % 6, pitch=0.93)
        if k % 2 == 0:
            sfx("step_heavy", t1 + 13.5 + k * 0.33, -15, v=1 + k % 3)
    sfx("door", t1 + 24.0, -5, pan=0.3)
    sfx("crew_ready", t1 + 25.5, -8, pan=-0.4, v=2)
    music("sting_triumph", end - 0.5, -5)
    sfx("crew_cheer", end + 0.4, -5, v=1)
    sfx("crew_cheer", end + 0.6, -7, pan=0.4, v=3)
    # ---- the receipt: the payout counter rolls and lands
    for i in range(24):
        sfx("ui_count", end + 3.0 + i * (1.0 / 24) * 1.1 * (1 - 0.4 * i / 24), -15, v=1 + i % 3, pitch=0.9 + 0.5 * i / 24)
    sfx("ui_count_end", end + 4.2, -8)
    sfx("ui_stamp", end + 4.6, -3)
    out = limit(M.buf * db(3.0), -1.6)
    lo = lufs(out)
    from scipy.signal import resample_poly
    tp = 20 * np.log10(np.max(np.abs(resample_poly(out, 4, 1, axis=0))) + 1e-12)
    os.makedirs(os.path.join(ROOT, "shots"), exist_ok=True)
    tmp = os.path.join(os.environ.get("TEMP", "."), "echoloop_demo")
    os.makedirs(tmp, exist_ok=True)
    write_ogg(os.path.join(ROOT, "shots", "audio_interactive_demo.ogg"), out, tmp)
    print("wrote shots/audio_interactive_demo.ogg  %.1f s  %.1f LUFS integrated  %.1f dBTP" % (len(out) / SR, lo, tp))


if __name__ == "__main__":
    main()
