"""Renders every sound of Echo Loop into assets/audio and writes scripts/audio_manifest.gd.

    python tools/audio/build.py [music|sfx|all] [--only name,name]

Needs numpy, scipy and ffmpeg (libvorbis). Output is deterministic (fixed seeds).
Music: -16 LUFS integrated, stingers -14 LUFS, both with a -1 dBFS ceiling, Ogg Vorbis q6.
"""
import json
import os
import sys
import tempfile
from concurrent.futures import ProcessPoolExecutor

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "assets", "audio")
TMP = tempfile.mkdtemp(prefix="echoloop_audio_")

import dsp  # noqa: E402

SFX_TARGET = -20.0       # loudest 400 ms of a one-shot; the mix table in sfx.gd sets the real level
LOOP_TARGET = -24.0      # ambience beds and hums sit far under the music


def _xfade_loop(x, n, k):
    """x has n + k samples; returns n samples that loop without a seam."""
    k = min(k, n // 4)
    body = x[k:n + k].copy()
    w = np.sin(np.linspace(0, np.pi / 2, k)) ** 2
    if body.ndim == 2:
        w = w[:, None]
    body[-k:] = body[-k:] * np.sqrt(1 - w) + x[:k] * np.sqrt(w)
    return body


def job_music(name):
    import cues
    info = {}
    if name in ("title", "lounge", "briefing", "intro"):
        x, s = getattr(cues, name)()
        dsp.write_ogg(os.path.join(OUT, "music", name + ".ogg"), x, TMP)
        info[name] = {"bpm": s.bpm, "bars": s.bars, "len": len(x) / dsp.SR, "lufs": dsp.lufs(x)}
    elif name.startswith(("heist_", "heistx_")):     # one song, six stems: all written together
        th = name.split("_", 1)[1]
        stems, s = cues.heist_all(th)
        for layer, x in zip(("calm", "tension", "chase", "stalk", "groove", "lift"), stems):
            dsp.write_ogg(os.path.join(OUT, "music", "%s_%s.ogg" % (th, layer)), x, TMP)
        info["heist_" + th] = {"bpm": s.bpm, "bars": s.bars, "len": len(stems[0]) / dsp.SR,
                               "lufs_full": dsp.lufs(sum(stems[:3])), "lufs_calm": dsp.lufs(stems[0])}
        info["heistx_" + th] = {"lufs_stalk": dsp.lufs(stems[3]), "lufs_groove": dsp.lufs(stems[4]),
                                "lufs_lift": dsp.lufs(stems[5])}
    else:
        import interactive
        x = interactive.sting(name) if name in interactive.STINGS else cues.sting(name)
        dsp.write_ogg(os.path.join(OUT, "music", "sting_" + name + ".ogg"), x, TMP)
        info["sting_" + name] = {"len": len(x) / dsp.SR, "lufs": dsp.lufs(x)}
    return info


def job_sfx(name):
    import sfx
    import interactive
    import sfx_rec
    fn, nv = sfx.BANK[name] if name in sfx.BANK else ((lambda v, n=name: interactive.render(n, v)), interactive.FX[name])
    if name in sfx_rec.BANK and not os.environ.get("ECHOLOOP_SYNTH_SFX"):   # the recorded-instrument version
        fn = sfx_rec.BANK[name][0]
    files = []
    for v in range(nv):
        x = fn(v)
        x = dsp.normalise(x, SFX_TARGET + sfx_rec.LEVEL.get(name, 0.0), short=True, ceiling=-1.0)
        p = os.path.join(OUT, "sfx", "%s_%d.ogg" % (name, v + 1) if nv > 1 else name + ".ogg")
        dsp.write_ogg(p, x, TMP, q=5)
        files.append(os.path.relpath(p, ROOT).replace("\\", "/"))
    return {name: files}


def job_intro(name):
    """The story intro's musical hits, on recorded instruments (sfx.gd loads them over its own synth)."""
    import sfx_rec
    x = dsp.normalise(sfx_rec.INTRO[name](), sfx_rec.INTRO_LEVEL[name], short=True, ceiling=-1.0)
    p = os.path.join(OUT, "sfx", "intro_%s.ogg" % name)
    dsp.write_ogg(p, x, TMP, q=5)
    return {"intro_" + name: [os.path.relpath(p, ROOT).replace("\\", "/")]}


def job_loop(name):
    import sfx
    import interactive
    x = (sfx.LOOPS.get(name) or interactive.LOOPS[name])()
    k = int(0.5 * dsp.SR)
    x = _xfade_loop(x, len(x) - k, k)
    x = dsp.normalise(x, LOOP_TARGET, ceiling=-3.0)
    p = os.path.join(OUT, "amb" if name.startswith("amb_") else "sfx", name + ".ogg")
    dsp.write_ogg(p, x, TMP, q=5)
    return {name: [os.path.relpath(p, ROOT).replace("\\", "/")]}


def main():
    what = sys.argv[1] if len(sys.argv) > 1 else "all"
    only = None
    if "--only" in sys.argv:
        only = set(sys.argv[sys.argv.index("--only") + 1].split(","))
    import cues
    import interactive
    import sfx
    import sfx_rec
    jobs = []
    if what in ("music", "all"):
        for n in ["title", "lounge", "briefing", "intro"] + ["heist_" + t for t in cues.HEISTS] + cues.STINGS + \
                interactive.STINGS:
            jobs.append((job_music, n))
    if what in ("sfx", "all"):
        jobs += [(job_sfx, n) for n in sfx.BANK] + [(job_loop, n) for n in sfx.LOOPS] + \
            [(job_sfx, n) for n in interactive.FX] + [(job_loop, n) for n in interactive.LOOPS]
        jobs += [(job_intro, n) for n in sfx_rec.INTRO]
    if only:
        only |= {"heist_" + n[7:] for n in only if n.startswith("heistx_")}   # extras come with their theme
        jobs = [j for j in jobs if j[1] in only]
    report = {}
    workers = int(os.environ.get("ECHOLOOP_JOBS") or max(2, (os.cpu_count() or 4) - 1))   # a shared machine: set it low
    with ProcessPoolExecutor(max_workers=workers) as ex:
        futs = [(n, ex.submit(f, n)) for f, n in jobs]
        bad = []
        for n, fu in futs:
            try:
                report.update(fu.result())
            except Exception as e:  # report every broken sound, not just the first
                bad.append(n)
                print("FAILED", n, repr(e))
        if bad:
            print("failed:", bad)
    rp = os.path.join(OUT, "build_report.json")
    old = json.load(open(rp)) if os.path.exists(rp) else {}
    old.update(report)
    json.dump(old, open(rp, "w"), indent=1, sort_keys=True)
    print(json.dumps({k: v for k, v in report.items() if isinstance(v, dict)}, indent=1))
    print("rendered", len(report), "entries")


if __name__ == "__main__":
    main()
