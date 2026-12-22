"""Echo Loop audio toolkit: small DSP building blocks (numpy / scipy only).

Everything the game hears is rendered offline from these: see build.py.
"""
import os
import subprocess
import wave

import numpy as np
from scipy import signal

SR = 44100
RNG = np.random.default_rng(1977)


def seed(s):
    global RNG
    RNG = np.random.default_rng(s)


def secs(n):
    return np.arange(int(n)) / SR


def midi_hz(m):
    return 440.0 * 2.0 ** ((np.asarray(m, dtype=float) - 69.0) / 12.0)


# ------------------------------------------------------------------ oscillators

def phase(freq, n):
    """Cumulative phase (cycles) for a constant or per-sample frequency."""
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,))
    return np.cumsum(f) / SR


def _blep(t, dt):
    out = np.zeros_like(t)
    m = t < dt
    x = t[m] / dt[m]
    out[m] = x + x - x * x - 1.0
    m = t > 1.0 - dt
    x = (t[m] - 1.0) / dt[m]
    out[m] = x * x + x + x + 1.0
    return out


def saw(freq, n, ph0=0.0):
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,))
    p = (phase(f, n) + ph0) % 1.0
    dt = np.clip(f / SR, 1e-6, 0.5)
    return 2.0 * p - 1.0 - _blep(p, dt)


def square(freq, n, pw=0.5, ph0=0.0):
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,))
    p = (phase(f, n) + ph0) % 1.0
    dt = np.clip(f / SR, 1e-6, 0.5)
    s = np.where(p < pw, 1.0, -1.0)
    s += _blep(p, dt)
    s -= _blep((p - pw) % 1.0, dt)
    return s


def sine(freq, n, ph0=0.0):
    return np.sin(2 * np.pi * (phase(freq, n) + ph0))


def tri(freq, n):
    p = phase(freq, n) % 1.0
    return 4.0 * np.abs(p - 0.5) - 1.0


def noise(n):
    return RNG.uniform(-1.0, 1.0, int(n))


def pink(n):
    w = np.fft.rfft(RNG.standard_normal(int(n)))
    f = np.arange(len(w)) + 1.0
    p = np.fft.irfft(w / np.sqrt(f), int(n))
    return p / (np.max(np.abs(p)) + 1e-9)


def brown(n):
    b = np.cumsum(RNG.standard_normal(int(n)))
    b = hp(b, 20.0)
    return b / (np.max(np.abs(b)) + 1e-9)


# ------------------------------------------------------------------ envelopes

def adsr(n, a=0.005, d=0.1, s=0.7, r=0.1, gate=None):
    """gate = seconds held (defaults to the whole length minus release)."""
    n = int(n)
    t = secs(n)
    g = (n / SR - r) if gate is None else gate
    e = np.where(t < a, t / max(a, 1e-5), s + (1 - s) * np.exp(-(t - a) / max(d, 1e-5)))
    rel = t > g
    if np.any(rel):
        eg = e[np.argmax(rel) - 1] if np.argmax(rel) > 0 else e[0]
        e = np.where(rel, eg * np.exp(-(t - g) / max(r / 4.0, 1e-5)), e)
    return e


def perc(n, a=0.002, decay=0.2):
    t = secs(n)
    return np.minimum(1.0, t / max(a, 1e-5)) * np.exp(-t / max(decay, 1e-5))


def fade(x, fin=0.003, fout=0.01):
    x = x.copy()
    a, b = int(fin * SR), int(fout * SR)
    if a > 0:
        x[:a] *= np.linspace(0, 1, a) if x.ndim == 1 else np.linspace(0, 1, a)[:, None]
    if b > 0:
        x[-b:] *= np.linspace(1, 0, b) if x.ndim == 1 else np.linspace(1, 0, b)[:, None]
    return x


# ------------------------------------------------------------------ filters

def _sos(kind, f, order=2, q=None):
    f = np.clip(f, 10.0, SR * 0.49)
    return signal.butter(order, f, btype=kind, fs=SR, output="sos")


def lp(x, f, order=2):
    return signal.sosfilt(_sos("lowpass", f, order), x, axis=0)


def hp(x, f, order=2):
    return signal.sosfilt(_sos("highpass", f, order), x, axis=0)


def bp(x, lo, hi, order=2):
    return signal.sosfilt(signal.butter(order, [max(lo, 10), min(hi, SR * 0.49)], btype="bandpass",
                                        fs=SR, output="sos"), x, axis=0)


def peak(x, f, q, gain_db):
    a = 10 ** (gain_db / 40.0)
    w = 2 * np.pi * f / SR
    al = np.sin(w) / (2 * q)
    b = [1 + al * a, -2 * np.cos(w), 1 - al * a]
    aa = [1 + al / a, -2 * np.cos(w), 1 - al / a]
    return signal.lfilter(b, aa, x, axis=0)


def reson(x, f, q):
    """Narrow resonant band-pass (formants, body modes)."""
    w = 2 * np.pi * f / SR
    al = np.sin(w) / (2 * q)
    b = [al, 0, -al]
    a = [1 + al, -2 * np.cos(w), 1 - al]
    return signal.lfilter(b, a, x, axis=0)


def sweep_lp(x, cutoff, block=128, order=2):
    """Time-varying low-pass: cutoff is a per-sample array (filter envelopes)."""
    y = np.zeros_like(x)
    zi = np.zeros((order // 2 if order > 1 else 1, 2))
    for i in range(0, len(x), block):
        c = float(np.mean(cutoff[i:i + block]))
        sos = _sos("lowpass", c, order)
        y[i:i + block], zi = signal.sosfilt(sos, x[i:i + block], zi=zi)
    return y


def sweep_bp(x, centre, q=4.0, block=128):
    y = np.zeros_like(x)
    zi = np.zeros(2)
    for i in range(0, len(x), block):
        f = float(np.clip(np.mean(centre[i:i + block]), 40, SR * 0.45))
        w = 2 * np.pi * f / SR
        al = np.sin(w) / (2 * q)
        b = np.array([al, 0, -al]) / (1 + al)
        a = np.array([1, -2 * np.cos(w) / (1 + al), (1 - al) / (1 + al)])
        y[i:i + block], zi = signal.lfilter(b, a, x[i:i + block], zi=zi)
    return y


# ------------------------------------------------------------------ effects

def sat(x, drive=1.0):
    return np.tanh(x * drive) / np.tanh(drive)


def pan(x, p=0.0):
    """Mono to stereo, constant power. p in -1 .. 1."""
    a = (p + 1) * np.pi / 4
    return np.stack([x * np.cos(a), x * np.sin(a)], axis=1) * np.sqrt(2)


def stereo(x):
    return x if x.ndim == 2 else np.stack([x, x], axis=1)


def delay(x, sec, fb=0.35, mix=0.3, tone=3500.0):
    d = int(sec * SR)
    y = np.zeros_like(x)
    w = np.zeros_like(x)
    for i in range(0, len(x), d):
        src = x[i:i + d]
        prev = w[i - d:i - d + len(src)] if i >= d else 0.0
        w[i:i + len(src)] = src + fb * prev
    w = lp(w, tone)
    y[d:] = w[:-d]
    return x + mix * y


def ir(seconds=1.6, predelay=0.012, bright=6000.0, er=True, seed_=5):
    """A stereo reverb impulse: band-split noise with frequency-dependent decay."""
    rng = np.random.default_rng(seed_)
    n = int(seconds * SR)
    t = secs(n)
    out = np.zeros((n, 2))
    for ch in range(2):
        w = rng.standard_normal(n)
        lo = lp(w, 500) * np.exp(-t * 6.9 / seconds)
        mid = bp(w, 500, 3000) * np.exp(-t * 6.9 / (seconds * 0.8))
        hi = hp(w, 3000) * np.exp(-t * 6.9 / (seconds * 0.45))
        out[:, ch] = lp(lo + mid + 0.6 * hi, bright)
    out *= np.minimum(1.0, t / 0.008)[:, None]
    if er:
        for k in range(10):
            at = int((0.004 + rng.uniform(0, 0.04)) * SR)
            out[at, k % 2] += rng.uniform(0.2, 0.5) * (1 - k / 12)
    pd = int(predelay * SR)
    out = np.concatenate([np.zeros((pd, 2)), out])
    return out / np.sqrt(np.sum(out ** 2) / 2)


def reverb(x, impulse, wet=0.25):
    x2 = stereo(x)
    out = np.zeros((len(x2) + len(impulse) - 1, 2))
    for c in range(2):
        out[:, c] = signal.fftconvolve(x2[:, c], impulse[:, c])
    res = np.zeros_like(out)
    res[:len(x2)] = x2
    return res + wet * out


def loop_reverb(x, impulse, wet=0.25):
    """Reverb that wraps its tail round to the start, so a loop stays seamless."""
    n = len(x)
    y = reverb(np.concatenate([stereo(x), stereo(x)]), impulse, wet)
    tail = y[2 * n:]
    body = y[n:2 * n].copy()
    k = min(len(tail), n)
    body[:k] += tail[:k]
    return body


def fold(buf, n):
    """Fold anything past sample n back to the start (seamless loop)."""
    out = buf[:n].copy()
    rest = buf[n:]
    while len(rest):
        k = min(len(rest), n)
        out[:k] += rest[:k]
        rest = rest[k:]
    return out


def add(buf, x, at):
    """Mix x into buf at sample offset at (grows nothing; clips to buf)."""
    at = int(at)
    if at >= len(buf):
        return
    k = min(len(x), len(buf) - at)
    buf[at:at + k] += x[:k]


def compress(x, thr_db=-18.0, ratio=3.0, att=0.005, rel=0.12, makeup=0.0):
    m = np.abs(x).max(axis=1) if x.ndim == 2 else np.abs(x)
    env = signal.lfilter([1 - np.exp(-1 / (rel * SR))], [1, -np.exp(-1 / (rel * SR))], m)
    env = np.maximum(env, signal.lfilter([1 - np.exp(-1 / (att * SR))], [1, -np.exp(-1 / (att * SR))], m))
    db = 20 * np.log10(env + 1e-9)
    gr = np.minimum(0.0, (thr_db - db) * (1 - 1 / ratio))
    g = 10 ** ((gr + makeup) / 20)
    return x * (g[:, None] if x.ndim == 2 else g)


def limit(x, ceiling_db=-1.0):
    c = 10 ** (ceiling_db / 20)
    m = np.abs(x).max(axis=1) if x.ndim == 2 else np.abs(x)
    # look-ahead peak hold (2 ms) then smooth release
    la = int(0.002 * SR)
    hold = signal.order_filter(np.concatenate([m, np.zeros(la)]), np.ones(2 * la + 1), 2 * la)[la:]
    need = np.minimum(1.0, c / (hold + 1e-9))
    a = np.exp(-1 / (0.06 * SR))
    g = need.copy()
    # release smoothing (attack instant)
    g = np.minimum(need, signal.lfilter([1 - a], [1, -a], need, zi=[need[0] * a])[0])
    y = x * (g[:, None] if x.ndim == 2 else g)
    return np.clip(y, -c, c)


# ------------------------------------------------------------------ loudness (ITU-R BS.1770)

def _kweight(x):
    def shelf(x):
        g, fc, q = 3.99984385397, 1681.9744509555319, 0.7071752369554193
        a = 10 ** (g / 40)
        w = 2 * np.pi * fc / SR
        al = np.sin(w) / (2 * q)
        cw = np.cos(w)
        b = [a * ((a + 1) + (a - 1) * cw + 2 * np.sqrt(a) * al), -2 * a * ((a - 1) + (a + 1) * cw),
             a * ((a + 1) + (a - 1) * cw - 2 * np.sqrt(a) * al)]
        aa = [(a + 1) - (a - 1) * cw + 2 * np.sqrt(a) * al, 2 * ((a - 1) - (a + 1) * cw),
              (a + 1) - (a - 1) * cw - 2 * np.sqrt(a) * al]
        return signal.lfilter(b, aa, x, axis=0)

    def hpf(x):
        fc, q = 38.13547087613982, 0.5003270373253953
        w = 2 * np.pi * fc / SR
        al = np.sin(w) / (2 * q)
        cw = np.cos(w)
        b = [(1 + cw) / 2, -(1 + cw), (1 + cw) / 2]
        aa = [1 + al, -2 * cw, 1 - al]
        return signal.lfilter(b, aa, x, axis=0)

    return hpf(shelf(x))


def lufs(x):
    x2 = stereo(x)
    y = _kweight(x2)
    blk, hop = int(0.4 * SR), int(0.1 * SR)
    if len(y) < blk:
        y = np.concatenate([y, np.zeros((blk - len(y), 2))])
    ms = np.array([np.sum(np.mean(y[i:i + blk] ** 2, axis=0)) for i in range(0, len(y) - blk + 1, hop)])
    l = -0.691 + 10 * np.log10(ms + 1e-12)
    ms = ms[l > -70]
    if len(ms) == 0:
        return -70.0
    rel = -0.691 + 10 * np.log10(np.mean(ms)) - 10
    ms2 = ms[(-0.691 + 10 * np.log10(ms)) > rel]
    return float(-0.691 + 10 * np.log10(np.mean(ms2 if len(ms2) else ms)))


def short_peak_lufs(x):
    """Loudest 400 ms window (for one-shots, where integrated loudness means little)."""
    x2 = stereo(x)
    y = _kweight(x2)
    blk, hop = int(0.4 * SR), int(0.05 * SR)
    if len(y) < blk:
        y = np.concatenate([y, np.zeros((blk - len(y), 2))])
    best = max(np.sum(np.mean(y[i:i + blk] ** 2, axis=0)) for i in range(0, len(y) - blk + 1, hop))
    return float(-0.691 + 10 * np.log10(best + 1e-12))


def normalise(x, target, short=False, ceiling=-1.0):
    cur = short_peak_lufs(x) if short else lufs(x)
    y = x * 10 ** ((target - cur) / 20)
    if np.max(np.abs(y)) > 10 ** (ceiling / 20):
        y = limit(y, ceiling)
    return y


# ------------------------------------------------------------------ output

FFMPEG = os.environ.get("FFMPEG", "ffmpeg")


def write_wav(path, x):
    x = np.clip(x, -1.0, 1.0)
    ch = 1 if x.ndim == 1 else x.shape[1]
    with wave.open(path, "wb") as w:
        w.setnchannels(ch)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


def write_ogg(path, x, tmpdir, q=6):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    wav = os.path.join(tmpdir, os.path.basename(path)[:-4] + ".wav")
    write_wav(wav, x)
    subprocess.run([FFMPEG, "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", str(q), path],
                   check=True)
    return wav
