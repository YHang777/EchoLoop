"""Cuts the trailer from the recorded scenes and lays the game's own music under it.
    (for N = 1 and 2, side by side)
    godot --path . --fixed-fps 60 --write-movie <abs>/build/trailer/rush_N.avi --script res://tools/trailer/rush_trailer.gd -- --no-save part=N
    python tools/trailer/rush_trailer.py      ->  docs/media/Trailer.mp4, docs/media/Teaser.gif, build/trailer/sheet.png
"""
import json, subprocess

B = "build/trailer/"
cuts = [(k, *c) for k in (0, 1) for c in json.load(open(B + f"cuts_{k + 1}.json"))]
OFF = 1          # movie frame = process frame - OFF


def ff(*a):
    subprocess.run(["ffmpeg", "-y", "-v", "error", *a], check=True)


f, names, t, at = "", "", 0.0, {}
for i, (k, name, a, b) in enumerate(cuts):
    a, b = (int(a) - OFF + 1) / 60, (int(b) - OFF - 1) / 60
    at[name] = t
    t += b - a
    f += f"[{k}:v]trim={a}:{b},setpts=PTS-STARTPTS[v{i}];[{k}:a]atrim={a}:{b},asetpts=PTS-STARTPTS,afade=t=in:d=0.02[a{i}];"
    names += f"[v{i}][a{i}]"
f += f"{names}concat=n={len(cuts)}:v=1:a=1[v][s];"
# the music: calm to start, the chase from the dark museum on
d = at["dark"]
f += (f"[2:a]atrim=0:{d + 0.5},volume=0.8[m1];[3:a]atrim=0:{t - d},volume=0.8[m2];[m1][m2]acrossfade=d=0.5[m];"
      f"[s]volume=0.9,aresample=48000[s2];[m]aresample=48000[mm];[mm][s2]amix=inputs=2:normalize=0,loudnorm=I=-16:TP=-1.5,afade=t=out:st={t - 1.5}:d=1.5[a];"
      f"[v]fps=30,fade=t=in:d=0.4,fade=t=out:st={t - 0.6}:d=0.6,scale=out_range=tv:out_color_matrix=bt709,format=yuv420p[o]")
M = "assets/audio/music/"
ff("-i", B + "rush_1.avi", "-i", B + "rush_2.avi", "-stream_loop", "2", "-i", M + "museum_groove.ogg", "-stream_loop", "2", "-i", M + "bank_chase.ogg",
   "-filter_complex", f, "-map", "[o]", "-map", "[a]", "-t", str(t), "-c:v", "libx264", "-profile:v", "high", "-preset", "slow", "-crf", "23",
   "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-g", "60", "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart", "docs/media/Trailer.mp4")
parts = [("grab", 2.2), ("shove", 1.7), ("statue", 2.0), ("dark", 1.6)]
g = "".join(f"[0:v]trim={at[n] + 0.1}:{at[n] + 0.1 + k},setpts=PTS-STARTPTS[g{i}];" for i, (n, k) in enumerate(parts))
g += "".join(f"[g{i}]" for i in range(len(parts))) + f"concat=n={len(parts)}:v=1:a=0,fps=10,scale=560:-1:flags=lanczos,split[x][y];[x]palettegen=max_colors=96:stats_mode=diff[p];[y][p]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle"
ff("-i", "docs/media/Trailer.mp4", "-filter_complex", g, "-loop", "0", "docs/media/Teaser.gif")
ff("-i", "docs/media/Trailer.mp4", "-vf", f"fps={20 / t},scale=480:-1,tile=4x5", "-frames:v", "1", B + "sheet.png")
print("trailer %.1f s" % t, {k: round(v, 1) for k, v in at.items()})
