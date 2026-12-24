"""Downloads the CC0 sample sets the score is played on (docs/ASSETS.md) into tools/audio/samples/.

    python tools/audio/fetch_samples.py

Only the files the band uses: the .sfz files named in sampler.BAND (VSCO 2 CE, branch SFZ, at the
pinned commit) and every WAV they or tools/audio/sfz/*.sfz (VCSL) name, plus each set's licence.
The piano (FreePats Upright Piano KW) is a 7z archive: see sampler.py. Nothing here runs or
imports anything it downloads; samples are data, read by sampler.py through ffmpeg.
"""
import os
import re
import sys
import urllib.parse
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import sampler  # noqa: E402

SETS = {
    "VSCO2CE": "https://raw.githubusercontent.com/sgossner/VSCO-2-CE/6dd651d55dde97fd4028699be9d4481f26917891/",
    "VCSL": "https://raw.githubusercontent.com/sgossner/VCSL/c1ea7bcc3c7309650ab0da9d15c9cd1fbc4a4c7e/",
}
UA = {"User-Agent": "EchoLoop-build/1.0"}


def get(url, dest):
    if os.path.exists(dest) and os.path.getsize(dest) > 0:
        return
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60) as r:
        data = r.read()
    with open(dest + ".part", "wb") as f:
        f.write(data)
    os.replace(dest + ".part", dest)


def samples_of(sfz):
    base, out = "", []
    for raw in open(sfz, encoding="utf-8", errors="replace"):
        line = raw.split("//")[0]
        m = re.search(r"default_path=(.+?)\s*$", line)
        if m:
            base = m.group(1).replace("\\", "/")
        m = re.search(r"sample=(.+?\.wav)", line)
        if m:
            out.append(base + m.group(1).replace("\\", "/"))
    return out


def main():
    for folder, url in SETS.items():
        root = os.path.join(sampler.SAMPLES, folder)
        get(url + "LICENSE", os.path.join(root, "LICENSE.txt"))
        files = set()
        for name, entry in sampler.BAND.items():
            if entry[0] != folder:
                continue
            sfz = os.path.join(root, entry[1])
            if folder == "VSCO2CE":
                get(url + urllib.parse.quote(entry[1]), sfz)
            else:
                sfz = os.path.join(sampler.OWN_SFZ, entry[1])
            files.update(f for f in samples_of(sfz) if not re.search(r"(?i)gong|alien", f))   # unused, large
        for i, p in enumerate(sorted(files)):
            get(url + urllib.parse.quote(p), os.path.join(root, p))
            if i % 100 == 0:
                print(folder, i, "/", len(files))
        print(folder, "done:", len(files), "samples")


if __name__ == "__main__":
    main()
