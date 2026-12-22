"""Interactive layer of the score and the feedback sounds (the "audio reacts" pass).

    heist extras: three more synchronised stems per heist, same song as cues.heist():
        stalk   percussion only (a heartbeat kick, brushes / rims): sneaking near a guard
        groove  a bass-and-hats groove: carrying loot
        lift    bright strings, celesta climbs, brass swells: the escape / almost done
    stingers: near_miss, vault, triumph
    one-shots: hold / lockpick / clock / gadget / throw / shove / crew emotes / interface
    loops:    the hold tone, room beds (vault hum, office HVAC, gallery hush, casino crowd)

Same band, same keys, same rooms as cues.py and sfx.py, so it all sits in one score.
"""
import numpy as np

import cues as C
import instruments as I
import music as M
import sfx as S
from dsp import SR, add, bp, fade, hp, ir, lp, noise, pink, reverb, saw, secs, sine, stereo, sweep_lp, tri

# ------------------------------------------------------------------ heist extras


def heist_extras(theme):
    """[stalk, groove, lift] for a theme, levelled with the same gain as the main stems."""
    stems, s = C.heist(theme)
    M.rooms()
    room = M.ROOM_HALL if theme == "museum" else M.ROOM_CLUB
    B = range(16)
    stalk = [M.Track(s) for _ in range(2)]
    groove = [M.Track(s) for _ in range(2)]
    lift = [M.Track(s) for _ in range(3)]
    soft = theme in ("museum", "casino")
    for bar in B:
        b0 = bar * 4
        # stalk: a heartbeat (lub-dub) and quiet ticking, nothing tonal
        for k in (0, 2):
            stalk[0].hit(I.kick, b0 + k, 0.55, tight=True)
            stalk[0].hit(I.kick, b0 + k + 0.25, 0.32, tight=True)
        for h in range(8):
            if soft:
                stalk[1].hit(I.brush_tap, b0 + h * 0.5, 0.35 if h % 2 else 0.5, p=0.25)
            elif theme == "docks":
                if h in (1, 3, 6):
                    stalk[1].hit(lambda vel: I.conga(64, vel), b0 + h * 0.5, 0.35, p=0.35)
                stalk[1].hit(I.shaker, b0 + h * 0.5, 0.25, p=-0.35)
            else:
                stalk[1].hit(I.hat, b0 + h * 0.5, 0.22 if h % 2 else 0.32, p=-0.3)
        stalk[1].hit(I.rim, b0 + 3.5, 0.35, p=0.1)
        # groove: the bass gets busy, hats and snaps on 2 and 4
        for k in (1, 3):
            groove[1].hit(I.snap, b0 + k, 0.6, p=0.3)
        for h in range(8):
            groove[1].hit(I.hat, b0 + h * 0.5, 0.42 if h % 2 else 0.3, p=-0.35, open_=(h == 7 and bar % 2 == 1))
    if theme == "bank":
        M.funk_line(groove[0], s, B, 0.75)
    elif theme == "docks":
        for bar in B:
            r, q = s.chord(bar)
            for k, iv in enumerate((0, 12, 7, 12, 0, 10, 7, 5)):
                groove[0].note(I.upright, 33 + (r - 33) % 12 + (q[2] if iv == 7 else iv), bar * 4 + k * 0.5, 0.45, 0.75)
    else:
        M.walking(groove[0], s, B, which=(0, 1, 2, 3), vel=0.75)
    # lift: a bright climb that resolves every two bars
    M.pads(lift[0], s, B, 0.4, low=62, high=79, bright=3200)
    for bar in B:
        r, q = s.chord(bar)
        for k in range(8):
            m = r + 24 + q[k % len(q)] + (12 if k >= 4 else 0)
            lift[1].note(I.celesta, m, bar * 4 + k * 0.5, 0.45, 0.45, p=0.4 - k * 0.1)
    M.stabs(lift[2], s, [b for b in B if b % 2 == 0], ((0, 1.8),), 0.6, low=60, high=76, gain=0.7)
    for bar in (3, 7, 11, 15):
        lift[2].hit(I.crash, bar * 4 + 3.5, 0.3, p=0.4)
    wet = {"museum": 0.32, "bank": 0.18, "casino": 0.2, "docks": 0.22}[theme]

    def bus(tracks):
        return sum(t.loop(room, wet) for t in tracks)

    extras = [bus(stalk), bus(groove), bus(lift)]
    # cues.heist's stems are already levelled: sit each extra relative to the calm stem
    from dsp import lufs, limit
    out = []
    calm_l = lufs(stems[0])
    for x, rel in zip(extras, (-5.0, -2.0, -1.5)):
        y = x * 10 ** ((calm_l + rel - lufs(x)) / 20)
        if np.max(np.abs(y)) > 0.89:
            y = limit(y, -1.0)
        out.append(y)
    return out, s


# ------------------------------------------------------------------ stingers


def sting(name):
    M.rooms()
    if name == "near_miss":
        # held breath: a reversed cymbal swell into a quiet suspended vibes cluster
        n = int(1.1 * SR)
        t = secs(n)
        sw = hp(noise(n), 3000) * (t / 1.1) ** 4 * 0.35
        x = np.concatenate([stereo(sw), np.zeros((int(1.6 * SR), 2))])

        def ev(tr, s):
            for i, m in enumerate((62, 67, 69, 74)):
                tr.note(I.vibes, m, 0, 1.6, 0.5, p=-0.3 + i * 0.2, human=0)
            tr.note(I.pizz, 38, 0, 0.6, 0.6, human=0)
        hit = C._render([ev], 1.6, wet=0.35)
        add(x, hit[:len(x) - n + int(0.05 * SR)], n - int(0.05 * SR))
    elif name == "vault":
        # the payoff swell: strings rise, the door gives, brass and celesta bloom
        def ev(tr, s):
            for i, m in enumerate((50, 57, 62, 65, 69)):
                tr.note(I.pad, m, 0, 3.0, 0.55, p=-0.5 + i * 0.25, att=2.2, rel=1.0, bright=2600, human=0)
            for i, m in enumerate((62, 66, 69, 74, 78)):
                tr.note(I.brass, m, 3.0, 2.4, 0.85, p=-0.3 + i * 0.15, gain=0.55, human=0)
            for k, m in enumerate((38, 45, 50)):
                tr.note(I.upright, m, 3.0 + k * 0.02, 2.4, 0.9, human=0)
            tr.hit(lambda vel: I.timpani(38, vel), 3.0, 1.0, human=0)
            tr.hit(I.crash, 3.0, 0.7, p=0.3, human=0)
            for i, m in enumerate((86, 90, 93, 98, 102, 105)):
                tr.note(I.celesta, m, 3.25 + i * 0.125, 1.2, 0.45, p=0.4 - i * 0.12, human=0)
        x = C._render([ev], 6.0, bpm=100, wet=0.3)
    elif name == "triumph":
        # the escape's fanfare: the echo motif turned major over a brass shout and drums
        def ev(tr, s):
            for i, m in enumerate((62, 66, 69, 74, 78)):
                tr.note(I.vibes, m + 12, i * 0.2, 1.0, 0.7, p=0.3, human=0)
            for iv, b, d in M.MOTIF:
                tr.note(I.brass, 62 + {12: 12, 10: 11, 7: 7, 3: 4, 5: 5, 2: 2}[iv], 1.0 + b, d, 0.95, p=-0.1, gain=0.7, human=0)
            for b, ch in ((6.0, (62, 66, 69, 74, 78)),):
                for i, m in enumerate(ch):
                    tr.note(I.brass, m, b, 3.0, 0.95, p=-0.3 + i * 0.15, gain=0.6, human=0)
            for bar in range(2):
                for k in (0, 1, 2, 3):
                    tr.hit(I.kick, 1.0 + bar * 4 + k, 0.8 if k % 2 == 0 else 0.6, tight=True, human=0)
                    tr.hit(I.snare, 1.0 + bar * 4 + k + 0.5, 0.45, ghost=True, human=0)
                for h in range(8):
                    tr.hit(I.hat, 1.0 + bar * 4 + h * 0.5, 0.5, p=-0.3, human=0)
            tr.hit(I.crash, 6.0, 0.9, p=0.3, human=0)
            tr.hit(lambda vel: I.timpani(38, vel), 6.0, 1.0, human=0)
            for k, m in enumerate((38, 45, 50)):
                tr.note(I.upright, m, 6.0 + k * 0.02, 3.0, 0.9, human=0)
            for i, m in enumerate((86, 90, 93, 98, 102)):
                tr.note(I.celesta, m, 6.25 + i * 0.125, 1.2, 0.45, p=0.4, human=0)
        x = C._render([ev], 8.0, bpm=120, wet=0.25)
    else:
        raise KeyError(name)
    x = fade(x, 0.0, 0.25)
    from dsp import normalise
    return normalise(x, C.STING_LUFS, ceiling=-1.0)


STINGS = ["near_miss", "vault", "triumph"]

# ------------------------------------------------------------------ one-shots

R = S.R
buf, mix, tone, burst, chime, marimba = S.buf, S.mix, S.tone, S.burst, S.chime, S.marimba


def _fin(x, wet=0.08):
    return S._mono_rev(fade(np.asarray(x, dtype=float), 0.0005, 0.02), wet)


def fx(kind, v):
    r = R(v, 5)
    j = lambda a=0.05: 1 + r.uniform(-a, a)
    if kind == "hold_done":          # the hold resolves: two chimes up a fifth and a soft latch
        x = buf(0.7)
        add(x, burst(0.04, 1200, 6000, 0.005, 0.4), 0)
        add(x, chime(880, 0.5, 0.3), 0)
        add(x, chime(1319, 0.6, 0.3), int(0.07 * SR))
    elif kind == "hold_cancel":      # let go early: a soft falling release
        x = mix(tone(620, 0.22, None, "tri", 0.35, f1=380), burst(0.18, 400, 2000, 0.05, 0.12, a=0.02))
        x = lp(x, 2500)
    elif kind == "pick_tick":        # tension wrench clicks
        x = burst(0.03, 2500, 8000, 0.003, 0.5) + tone(3200 * j(0.08), 0.03, 0.004, "sine", 0.15)
    elif kind == "clock_tick":
        x = mix(marimba(1568, 0.08, 0.35), burst(0.03, 3000, 8000, 0.004, 0.3))
    elif kind == "clock_tock":
        x = mix(marimba(1175, 0.1, 0.35), burst(0.03, 2000, 6000, 0.005, 0.25))
    elif kind == "gadget_charge":    # a little capacitor whine up
        n = int(0.55 * SR)
        x = tone(500, 0.55, None, "sine", 0.25, f1=1800, a=0.05) * np.linspace(0.3, 1, n)
        x += tone(1000, 0.55, None, "tri", 0.06, f1=3600, a=0.05) * np.linspace(0.3, 1, n)
    elif kind == "gadget_ready":     # ready: a bright double ping
        x = buf(0.5)
        add(x, chime(1568, 0.35, 0.3), 0)
        add(x, chime(2093, 0.4, 0.28), int(0.08 * SR))
    elif kind == "gadget_empty":     # out of charges: a dry click and a dull puff
        x = buf(0.35)
        add(x, burst(0.03, 1500, 6000, 0.004, 0.5), 0)
        add(x, burst(0.03, 1500, 6000, 0.004, 0.4), int(0.06 * SR))
        add(x, lp(burst(0.2, 200, 1500, 0.05, 0.4, a=0.01), 1200), int(0.1 * SR))
    elif kind == "wheel_open":
        x = buf(0.35)
        add(x, S.sweep_bp(noise(int(0.2 * SR)), np.geomspace(600, 2400, int(0.2 * SR)), 6) * np.hanning(int(0.2 * SR)) * 0.25, 0)
        add(x, marimba(1047, 0.15, 0.3), int(0.12 * SR))
    elif kind == "wheel_tick":
        x = marimba([1175, 1319, 1480, 1568][v % 4], 0.07, 0.28)
    elif kind == "windup":           # a quick cloth swish back
        n = int(0.22 * SR)
        x = S.sweep_bp(noise(n), np.geomspace(500, 1400, n), 4) * np.sin(np.pi * secs(n) / 0.22) ** 2 * 0.35
    elif kind == "whoosh":           # release: air past the ear
        n = int(0.35 * SR)
        t = secs(n)
        x = S.sweep_bp(noise(n), np.geomspace(2200 * j(), 500, n), 3) * np.exp(-((t - 0.08) / 0.07) ** 2) * 0.6
    elif kind == "land_soft":        # carpet, a light item
        x = mix(lp(burst(0.15, 100, 1500, 0.03, 0.8), 1500), tone(140 * j(), 0.12, 0.03, "sine", 0.4))
    elif kind == "land_hard":        # stone / wood: a clack and a bounce
        x = buf(0.4)
        add(x, burst(0.06, 800, 6000, 0.01, 0.7) + tone(900 * j(), 0.06, 0.012, "tri", 0.3), 0)
        add(x, burst(0.04, 1000, 6000, 0.008, 0.35) + tone(1100 * j(), 0.04, 0.01, "tri", 0.15), int(r.uniform(0.11, 0.15) * SR))
    elif kind == "land_metal":       # a tin clang
        x = buf(0.6)
        for f in (620, 1490, 2730):
            add(x, tone(f * j(0.03), 0.5, 0.12, "sine", 0.18), 0)
        add(x, burst(0.05, 1500, 8000, 0.006, 0.5), 0)
    elif kind == "land_heavy":       # a heavy bag: a deep thud
        x = mix(tone(70 * j(), 0.35, 0.08, "sine", 0.9), lp(burst(0.3, 60, 1200, 0.05, 0.9), 900))
    elif kind == "shove":            # a soft body bump
        x = mix(tone(110 * j(), 0.18, 0.05, "sine", 0.8), lp(burst(0.15, 150, 2500, 0.03, 0.7), 2000))
        x = mix(x, S.crew("huff", v) * 0.6)
    elif kind == "stumble":          # feet scrabble for balance
        x = buf(0.5)
        for k in range(3):
            add(x, burst(0.08, 400, 4000, 0.02, 0.4 - k * 0.08, a=0.01), int((k * 0.09 + r.uniform(0, 0.02)) * SR))
        add(x, tone(120, 0.15, 0.05, "sine", 0.4), int(0.27 * SR))
    elif kind == "step_heavy":       # the loot's weight under each step
        x = mix(tone(85 * j(), 0.18, 0.05, "sine", 0.7), lp(burst(0.15, 80, 900, 0.04, 0.6), 700))
    elif kind == "ghost_swell":      # a reversed reverb tail: the echo's sound arriving from the past
        n = int(0.55 * SR)
        y = S.reverb(S.bp(noise(int(0.05 * SR)), 800, 6000) * 0.6, ir(0.9, 0.01, 5000, seed_=61 + v), 1.0).mean(axis=1)[:n]
        y = np.pad(y, (0, max(0, n - len(y))))[:n][::-1]
        y += sine(np.geomspace(1760, 1760 * 1.02, n), n) * 0.02 * np.linspace(0, 1, n) ** 3
        return fade(y, 0.02, 0.01) * 0.9
    # crew emotes
    elif kind in ("gasp", "phew", "ready", "high5"):
        p = 520 * r.uniform(0.92, 1.1)
        if kind == "gasp":
            s = [("a", 0.14, p * 1.4, p * 1.9, "h")]
        elif kind == "phew":
            s = [("u", 0.12, p * 1.2, p * 0.95, "h"), ("u", 0.16, p * 0.95, p * 0.8, "")]
        elif kind == "ready":
            s = [("e", 0.07, p * 1.1, p * 1.2, ""), ("y", 0.08, p * 1.25, p * 1.3, "t"), ("i", 0.14, p * 1.3, p * 1.6, "")]
        else:
            s = [("a", 0.07, p * 1.2, p * 1.3, "h"), ("i", 0.16, p * 1.4, p * 1.8, "")]
        x = S.voice(s, 1.35, breath=0.08, v=v) * 0.8
        if kind == "high5":          # the clap of two mittens
            c = mix(lp(burst(0.08, 600, 5000, 0.01, 1.0), 4500), tone(380, 0.06, 0.015, "sine", 0.3))
            x = mix(np.pad(c, (0, 0)), np.pad(x, (int(0.05 * SR), 0)))
        return x
    # interface
    elif kind == "ui_hover":
        x = marimba(1760 * (1 + 0.03 * v), 0.04, 0.18)
    elif kind == "ui_slider":
        x = mix(burst(0.02, 2500, 8000, 0.003, 0.3), tone(1400, 0.03, 0.006, "sine", 0.15))
    elif kind == "ui_on":
        x = buf(0.18)
        add(x, burst(0.04, 1000, 6000, 0.004, 0.45), 0)
        add(x, marimba(988, 0.08, 0.3), 0)
        add(x, marimba(1319, 0.1, 0.3), int(0.05 * SR))
    elif kind == "ui_off":
        x = buf(0.18)
        add(x, burst(0.04, 800, 5000, 0.004, 0.4), 0)
        add(x, marimba(1319, 0.08, 0.28), 0)
        add(x, marimba(880, 0.1, 0.28), int(0.05 * SR))
    elif kind == "ui_swipe":
        n = int(0.16 * SR)
        x = S.sweep_bp(noise(n), np.geomspace(1500, 5000, n) if v == 0 else np.geomspace(5000, 1500, n), 5) * np.hanning(n) * 0.35
    elif kind == "ui_buzz":          # locked: a short soft buzz
        n = int(0.18 * SR)
        x = lp(S.square(np.full(n, 110.0), n) * 0.25 + saw(np.full(n, 165.0), n) * 0.1, 1600) * np.minimum(1, secs(n) / 0.005) * np.linspace(1, 0, n) ** 0.5
    elif kind == "ui_count":         # the payout counter rolling
        x = mix(marimba(2093 * (1 + 0.02 * v), 0.05, 0.22), burst(0.03, 3000, 8000, 0.003, 0.15))
    elif kind == "ui_count_end":     # it lands: a cash-drawer ding
        x = buf(0.9)
        add(x, burst(0.08, 800, 5000, 0.02, 0.5), 0)
        add(x, chime(2637, 0.8, 0.35, 0.4), int(0.03 * SR))
        add(x, chime(3136, 0.8, 0.25, 0.4), int(0.1 * SR))
    else:
        raise KeyError(kind)
    return _fin(x)


FX = {"hold_done": 1, "hold_cancel": 1, "pick_tick": 3, "clock_tick": 1, "clock_tock": 1, "gadget_charge": 1,
      "gadget_ready": 1, "gadget_empty": 1, "wheel_open": 1, "wheel_tick": 4, "windup": 2, "whoosh": 3,
      "land_soft": 2, "land_hard": 3, "land_metal": 2, "land_heavy": 2, "shove": 2, "stumble": 2, "step_heavy": 3,
      "ghost_swell": 2, "ui_hover": 3, "ui_slider": 1, "ui_on": 1, "ui_off": 1, "ui_swipe": 2, "ui_buzz": 1,
      "ui_count": 3, "ui_count_end": 1}
for _k in ("gasp", "phew", "ready", "high5"):
    FX["crew_" + _k] = 4


def render(name, v):
    return fx(name[5:] if name.startswith("crew_") else name, v)


# ------------------------------------------------------------------ loops


def hold_tone(sec=4.0):
    """A soft steady whirr; the game raises its pitch as the hold fills."""
    n = int(sec * SR)
    t = secs(n)
    x = sine(np.full(n, 440.0), n) * 0.25 + tri(np.full(n, 660.0), n) * 0.06 + sine(np.full(n, 880.0), n) * 0.05
    x *= 0.85 + 0.15 * np.sin(2 * np.pi * 8.0 * t)                     # a little flutter (8 Hz, loops in 4 s)
    x += bp(noise(n), 1500, 5000) * 0.01
    return np.stack([x, x], axis=1)


def room_bed(kind, sec=24.0):
    n = int(sec * SR)
    t = secs(n)
    rng = np.random.default_rng({"vault": 71, "office": 72, "hush": 73, "crowd": 74}[kind])

    def sn(lo, hi, lvl):
        return np.stack([bp(pink(n), lo, hi), bp(pink(n), lo, hi)], axis=1) * lvl

    L = np.zeros((n, 2))
    if kind == "vault":          # a deep steel hum, the safe's electronics, faint ticks
        hum = sine(np.full(n, 50.0), n) * 0.06 + sine(np.full(n, 100.0), n) * 0.03 + sine(np.full(n, 150.5), n) * 0.01
        L += np.stack([hum, hum], axis=1) + sn(30, 250, 0.05)
        tk = np.zeros(n)
        for k in range(int(sec * 2)):
            add(tk, burst(0.02, 2000, 6000, 0.003, 0.03), int((k * 0.5 + 0.25) * SR))
        L += reverb(tk, ir(1.6, 0.02, 4000, seed_=75), 0.8)[:n] * 0.5
    elif kind == "office":       # HVAC, a fluorescent buzz, far keyboard clatter
        L += sn(80, 1200, 0.07)
        bz = bp(saw(np.full(n, 120.0), n), 300, 3000) * 0.003
        L += np.stack([bz, bz * 0.7], axis=1)
        kb = np.zeros(n)
        at = 0.5
        while at < sec - 1.0:
            for i in range(int(rng.integers(4, 12))):
                add(kb, burst(0.03, 1500, 6000, 0.005, rng.uniform(0.01, 0.025)), int((at + i * rng.uniform(0.08, 0.16)) * SR))
            at += rng.uniform(1.5, 4.0)
        L += np.stack([kb * 0.6, kb], axis=1)
    elif kind == "hush":         # a gallery hush: soft air, the odd far whisper and creak
        L += sn(60, 900, 0.03) + sn(2000, 7000, 0.003)
        wh = np.zeros(n)
        for k in range(5):
            add(wh, bp(noise(int(0.6 * SR)), 2500, 6000) * np.hanning(int(0.6 * SR)) * 0.01, int(rng.uniform(0, sec - 1) * SR))
        L += reverb(wh, ir(2.5, 0.03, 5000, seed_=76), 1.0)[:n]
    elif kind == "crowd":        # the gaming floor: thick murmur, slots, chips, a far cheer
        bab = np.zeros(n)
        for k in range(60):
            add(bab, S.guard("chat", int(rng.integers(0, 400))) * 0.25, int(rng.uniform(0, sec - 1.5) * SR))
        bab = lp(bab, 2200)
        L += reverb(bab, ir(1.6, 0.02, 3500, seed_=77), 1.0)[:n] * 0.6 + sn(100, 2000, 0.05)
        jg = np.zeros(n)
        for k in range(10):
            at = rng.uniform(0, sec - 2)
            base = int(rng.integers(76, 86))
            for i in range(8):
                add(jg, I.celesta(base + [0, 4, 7, 12, 7, 4, 0, 12][i], 0.1, 0.5) * 0.22, int((at + i * 0.08) * SR))
        for k in range(24):
            add(jg, S.world("coin", int(rng.integers(0, 40))) * 0.2, int(rng.uniform(0, sec - 0.5) * SR))
        L += reverb(jg, ir(1.4, 0.02, 5000, seed_=78), 0.8)[:n] * 0.6
    return L


LOOPS = {"loop_hold": lambda: hold_tone(4.5)}
for _k in ("vault", "office", "hush", "crowd"):
    LOOPS["amb_room_" + _k] = (lambda k=_k: room_bed(k, 24.5))
