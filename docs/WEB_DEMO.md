# Web demo (free browser demo)

A free "try before you buy" build that runs in a desktop or phone browser: the four training heists
plus Casing jobs, solo or online co-op with friends in their browsers (room codes over WebRTC,
docs/WEB_ONLINE.md), with a "Get updates / wishlist soon" call to action. Nothing here is
published automatically: hosting it (itch.io, GitHub Pages) needs the owner's go-ahead.

## The call to action: STORE_URL and CTA_LABEL

Until a store page exists, every call-to-action button opens the GitHub repo page
(`https://github.com/YHang777/EchoLoop`) and says **"Get updates / wishlist soon"** (no dead
store link). When the Steam page is up, change both values in **both** places:

| Where | What |
|---|---|
| `scripts/demo_mode.gd` | `const STORE_URL` / `const CTA_LABEL` (the in-game buttons; fallback) |
| `packaging/web/shell.html` | `window.STORE_URL` / `window.CTA_LABEL` near the top (the page's links; the game reads STORE_URL from here first on the web) |

`tests/demo_test.gd` fails if the two differ.

## Build

```
godot_console --headless --path . --import
powershell -File tools/eos_guard.ps1
godot_console --headless --path . --export-release "Web Demo" build/web_demo/index.html
powershell -File tools/eos_guard.ps1      # the export re-lists the EOS extension; put the guard back
godot_console --headless --path . --export-pack "Web Demo Phone" build/web_demo/index-phone.pck
powershell -File tools/eos_guard.ps1
```

The "Web Demo" preset (`export_presets.cfg`, preset.1):

- feature tags `demo` and `web` (the game checks `OS.has_feature("demo")`, via `DemoMode.active()`);
- **no-threads** template (`variant/thread_support=false`): no SharedArrayBuffer, so no COOP/COEP
  headers and it works on any static host, itch.io included. The game doesn't need threads in
  the demo: Casing jobs are pre-proven (below), and the background pre-deal is off on the web;
- Compatibility renderer: `rendering/renderer/rendering_method.web="gl_compatibility"` in
  `project.godot` (desktop keeps Forward+; only the `.web` override is added). Occlusion
  culling is off for the web (`use_occlusion_culling.web=false`, the web build doesn't have it);
- the custom HTML shell `packaging/web/shell.html`, canvas resize policy None (the page sizes
  the canvas: it fills the space above the bar, sharp on HiDPI);
- export plugin `addons/echo_web_export` (editor only, `demo` exports only): every mipmapped
  3D texture over 512 px ships at 512 px, still S3TC / RGTC compressed (a
  PortableCompressedTexture2D behind the same `res://` path); music and ambience loops are
  re-encoded at Vorbis q2 (~96 kbps, from ~166) if `ffmpeg` is on the PATH (without it they
  ship at full quality). UI textures and SFX are untouched. Cache: `.godot/web_demo_cache`.
  The desktop export is not affected.

### The phone pack (`index-phone.pck`, preset "Web Demo Phone")

The same game with feature tags `demo,web,phone`. The export plugin puts every mipmapped
texture in at 256 px at most, as ETC2 (phone GPUs have ETC2; most have no S3TC, and a
browser unpacks a format it lacks to plain RGBA, 4 to 8 times the memory). Set
`ECHO_PHONE_TEX=s3tc` to build it with S3TC instead, for comparison. The page fetches
`index-phone.pck` on a touch device and falls back to `index.pck` if it isn't there. The
desktop pack and the wasm are shared, so the phone pack is an extra 36.6 MB on the host
only; a phone downloads 36.6 MB instead of 56.3 MB.

Measured with `tools/web/phone_check.mjs` (emulated iPhone 844x390 at 2x, touch-only heist,
`ECHO_GPU=1`: Chrome on ANGLE / D3D11, GTX 1660 Ti), each cut on its own:

| Pack | Download | Wasm heap (peak) | JS heap (peak) | Video memory (Godot) |
|---|---|---|---|---|
| Desktop pack (512 px, S3TC) | 56.3 MB | 239 MB | 151 MB | 215 MB (textures 123) |
| Phone pack, 256 px, S3TC | 36.6 MB | 239 MB | 106 MB | 208 MB (textures 116) |
| Phone pack, 256 px, ETC2 | 36.6 MB | 239 MB | 113 MB | 208 MB (textures 116) |

This desktop browser has no ETC2 ("ETC2_RGB8 not supported by hardware, converting to
RGBA8" in the log), so the ETC2 row is the unpacked case, the worst a phone without ETC2
would see. Godot's texture figure didn't change. It wasn't measured on a real phone. Phones
with WebGL 2 normally have ETC2 and no S3TC; the S3TC pack would be unpacked there instead. The JS heap drops because the page holds the pack in
memory. The wasm heap starts at 32 MB (512 pages, fixed in the export template) and grows
as the game loads. Lowering that start would need a custom template, and it wouldn't cut
the peak. The 3D textures are now about 6 MB of the 116 MB of textures. The rest (render targets,
UI textures, fonts) wasn't broken down.

#### Phone memory (2026-12-25)

Three cuts for the phone (web + touch), measured with phone_check.mjs as above (main before,
this change after; the wasm heap only grows, in 20 % steps: 166, 199, 239, 286 MB):

| | Before | After |
|---|---|---|
| Wasm heap (peak, the buffer) | 239 MB | 199 MB |
| Wasm heap in use (title / heist) | ~146 / ~154 MB | ~128 / ~131 MB |
| GPU buffers (Godot) | 122-147 MB | 20-23 MB |
| GPU textures (Godot, heist) | 86 MB | 59 MB |
| JS heap (peak) | 121 MB | 118-121 MB |

- **Long audio loops stream** (`Sfx.long_loop`): a Web Audio sample is the whole file decoded
  to float PCM inside the wasm heap, then copied into the browser (~20 MB a minute of music,
  kept while the stream is cached). The first title cue after the intro pushed the heap from
  199 to 239 MB. The score, ambience beds and the intro's music now stream on a phone; short
  sounds stay samples. Needs a listen on a real phone (streamed audio is mixed on the main
  thread: a long hitch can gap it).
- **Fonts are MSDF on a phone** (`Gfx._file`): one distance-field glyph set per face instead
  of a glyph cache per size and outline (~40 of them, mipmapped: 37 MB of glyph images in the
  wasm heap, the same again on the GPU), now ~19 MB. Pixel range 32 so outlines up to 16 px
  stay whole. Desktop keeps hinted glyphs. More 2D draw calls (~350 -> ~410 in a heist).
- **`rendering/gl_compatibility/item_buffer_size.web=2048`** (default 16384): the 2D renderer
  keeps ~60 instance buffers on WebGL (its fences never signal inside a frame), each
  `item_buffer_size` x 128 bytes: 128 MB -> 16 MB. Draws and frame rate unchanged. Desktop
  web gets this too; native builds don't.

Left: the boot peak is the GDScript compile (all scripts are one dependency graph, compiled
when `Settings` loads: in use ~46 -> ~86 MB, peak 166-199 MB); the idle title's still shot
(`get_image()`, +10 MB kept) is what takes the heap from 166 to 199 now. Measure the heap in
use, not only its size: tap `WebAssembly.Memory`, block `grow` and `malloc` until it fails.

#### Phone and PC frame rate (2026-12-25, second pass)

Root causes found (CDP CPU profile of the page, `ECHO_PROFILE=1 node tools/web/phone_check.mjs`):

- **The emulated back buffer** (all browsers, desktop and phone): Godot asks Emscripten for
  explicit swap control; on a page that makes Emscripten draw each frame into an extra
  framebuffer and copy it to the canvas on commit, after reading GL state back with
  `getParameter`, which waits for the GPU process to finish the frame. It was 14 % of all
  main-thread time in a heist (~5 ms a frame on the GTX 1660 Ti, a third of the busy time).
  The shell (`packaging/web/shell.html`) loads the engine script itself and turns the
  emulation off (`renderViaOffscreenBackBuffer=false`); the browser shows each drawn frame
  as on any WebGL page. Logged as `[boot] engine: direct canvas`.
- **A 30 fps cap on every phone** (`WEB_TOUCH.fps_limit`): now Unlimited, so a phone follows
  its screen (60 / 90 / 120 Hz); the page's 72 Hz pacing is desktop only. Older phone settings
  files are moved to the new phone tier once (`PHONE_V`).
- **Canvas size**: a phone's canvas keeps 2x but its long side stays within 1600 px, and
  it uses the visible viewport (`visualViewport`, the browser bars come and go) clear of the
  notch insets; only the bottom inset (home bar) is passed to the game.
- **The intro on a phone** (`Cinematic.lite`): no MSAA, glow, shadow maps or depth of field,
  the film at half the screen's pixels, the TV at half size. It is scaled to the phone's
  canvas (it was drawn at 1152 x 648 and centred, so its captions fell off the bottom), the
  captions keep to the visible part at 16+ CSS px, and it waits while the phone is upright.

Measured with `phone_check.mjs` (844 x 390 at dpr 2, touch only, ANGLE / D3D11 on a GTX
1660 Ti; frame times from the page's animation frames; "1 % low" is the mean of the slowest
1 % of frames). Before: main at cf79891 (30 fps cap). After: this change.

| Scene | Before, 1x CPU | After, 1x CPU | After, 4x CPU throttle |
|---|---|---|---|
| Intro | 19 avg / 0.5 low (p99 328 ms) | 44 avg (p50 5.6 ms, p99 15 ms) / 0.6 low | 5 avg (p50 51 ms) |
| Title | 17 avg / 0.5 low | 161 avg (p99 8.6 ms) / 13.5 low | 31 avg (p50 19 ms) / 1.2 low |
| Briefing | 25 avg / 0.7 low | 122 avg (p99 25 ms) / 4 low | 15 avg |
| Heist | 30 avg / 7.5 low (p99 50 ms) | 141 avg (p99 11.9 ms) / 32.6 low | 14 avg (p50 67 ms) / 3.8 low |

Before at 4x the run could not get past the intro (the hold-to-skip didn't land); one run that
did gave a heist median of 15 fps (30 cap). What still costs frame time:

- **1 % lows are one-off hitches**, not steady cost: shader compiles and loads (the intro's
  first frame took 17-19 s at 1x, mostly compiling its materials; a few 100-600 ms frames
  when the heist, the rewind and the briefing first show things). p99 is under 16 ms
  everywhere but the briefing at 1x.
- **At 4x the CPU is the limit**, a heist frame at ~67 ms: the sim's catch-up (60 Hz ticks, 3-4
  a frame once the frame rate falls: 10-17 ms), the game's per-frame update ~10 ms, the 3D
  update (`heist3d`) ~6 ms, HUD drawing ~5 ms, sound ~1.5 ms, then the render's own CPU
  (GL calls from wasm and JS) 16-19 ms for the view plus 6-9 ms for the canvas. Draws ~410,
  ~200 k triangles. 60 fps at the 1 % low with 4x throttling needs the frame's CPU under
  ~4 ms unthrottled; it is ~6.6 ms (p50) now. Next: fewer draw calls (the heist's static props
  merged per material), a cheaper per-frame game/HUD update, and the shaders compiled
  behind the loading screen.

Try the demo gating on desktop without a web build: `godot --path . -- --demo --no-save`.

### Sizes (4.8 stable, no-threads release template)

| File | Raw | gzip -9 |
|---|---|---|
| `index.pck` | 56.3 MB | 43.7 MB |
| `index.wasm` | 32.0 MB | 9.6 MB |
| `index.js` + worklets + html + icons | 0.5 MB | 0.1 MB |
| **Total** | **88.8 MB** | **~53 MB** |

Textures went from 82.4 MB to 20.6 MB (94 downsized) and the music / ambience loops from
38.3 MB to 19.3 MB (47 re-encoded at q2; the score on recorded instruments has 50 % longer heist
loops, about 5.7 MB more music than before at q2). The raw total is over 60 MB; the transfer is about 53 MB
where the host compresses (GitHub Pages compresses the `.wasm`, itch.io serves files as
uploaded). Next steps if it needs to be smaller: textures to 256 px for small props, SFX at
q3, or a custom web template built without unused engine modules (the stock `.wasm` is
30 MB raw / 9 MB gzip).

### What's excluded from the web pack

- the EOS addon (`addons/epic-online-services-godot/*`) and `scripts/eos_transport.gd`: no
  EOS, no ENet (the web has no UDP; Direct IP is hidden). Online rooms use WebRTC instead
  (docs/WEB_ONLINE.md). `eos_credentials*.cfg` is excluded from every preset; tests/demo_test.gd
  scans the exported pck for it and for the EOS client id;
- `addons/echo_web_export/*`, tests, docs, tools, packaging, build output, `icon.ico`;
- debug symbols: the release template carries none.
- Pro / Mastermind / Legend content is not cut from the pack: the dealt heists share their
  devices, props and music with Casing (the tiers are data in `levelgen.gd`), so there is no
  cleanly separable set of files. They are locked in the menus instead.

## Demo gating (`scripts/demo_mode.gd`, `scripts/demo_end.gd`)

- Title: a "FREE DEMO" badge by the wordmark, a "Get updates / wishlist soon" chip bottom right;
  PLAY ONLINE stays in the browser (WebRTC room codes, same content gating: the host picks,
  Casing deals `DemoMode.PINNED_CREW` jobs for crews of 2-4); DIRECT IP is hidden (and QUIT on
  the web: a tab can't quit). The desktop `--demo` hides both online rows.
- Content: the training heists and Casing. Pro / Mastermind / Legend show a locked card
  ("Full game", "Get the full game"); choosing one says so (Job Board: Enter opens the store
  page). The Daily Job, Weekly Heist and Crime Spree say they're in the full game.
- Casing jobs come from `DemoMode.PINNED`: eight solo Casing jobs proven offline by
  `tools/demo_seeds.gd`, so the browser never runs the solver bot (the no-threads build would
  run it on the main thread). After a level-generator change, `tests/demo_test.gd` fails if a
  pinned job no longer proves to the same seed: re-run
  `godot --headless --path . -s res://tools/demo_seeds.gd -- --no-save` and paste the array.
- Demo end: after the four training heists and `CASING_JOBS` (3) Casing wins, once the
  receipt is closed, the end screen lists what the full game adds, with the store button
  (Enter) and "Keep playing Casing" (Esc). Shown once (`demo_end_seen` in the save). The page's
  `?demo_end` URL previews it without marking it seen.
- Saving: `user://` is IndexedDB in the browser (`/userfs`); the same atomic save path as on
  desktop (temp file + rename + backup) works there. Progress survives a reload; clearing the
  site data resets it. The crash-safe launch check (`Gfx.boot`) is skipped on the web (a closed
  tab never exits cleanly, it would wrongly drop to safe mode).
- Settings: hidden on the web: display mode, monitor, resolution, VSync, upscaler, output
  device, UPnP; under Compatibility also SSAO, volumetric fog, SSR and GI (Forward+ only).
  Audio, controls, the quality preset, shadows, glow, FOV and accessibility stay.
- None of this touches the simulation (`tests/sim_hash_test.gd`).

## Browser behaviour

- Audio needs a user gesture: the page downloads everything first, then shows **Click to
  start** (egg icon, splash colour, branded loading bar); the click starts the engine and the
  music.
- Mouse look uses pointer lock: click the game to capture the mouse. Esc gives the pointer back
  to the page; mid-heist that pauses the game (the browser only grants the lock on a click).
- Gamepads work (the browser's Gamepad API; press a button once so the browser exposes it).
- Fullscreen: the **Fullscreen** button in the bar (or F11). The canvas follows window resizes.
- Unsupported: without WebGL 2 the page says so and links the store page.
- Phones and tablets: touch controls (Settings > Touch: layout presets, size, opacity and a
  drag-to-edit layout), the lighter phone pack (below) and a "Turn your phone sideways"
  prompt in portrait.

## Test locally

```
python tools/web/serve.py                    # http://127.0.0.1:8060/ (build/web_demo)
node tools/web/browser_check.mjs build/web_shots main     # headless Chrome / Edge: screenshots + console
node tools/web/browser_check.mjs build/web_shots end      # the demo-end screen (?demo_end)
godot --headless --path . -s res://tests/demo_test.gd -- --no-save
```

`browser_check.mjs` uses only Node's built-in fetch / WebSocket and the DevTools protocol
(software WebGL via SwiftShader, so it's slow: tens of seconds to boot). `serve.py --coi` adds
COOP/COEP headers, only needed if a threaded export is ever tried.

## Hosting (needs the owner's approval; nothing is uploaded by the build)

### itch.io

1. Zip the *contents* of `build/web_demo/` (index.html at the zip root).
2. New project, Kind of project: **HTML**; upload the zip, tick "This file will be played in
   the browser".
3. Embed options: viewport 1280 x 760 (the game is 16:9 plus a 44 px bar) or "Click to launch
   in fullscreen"; tick **Fullscreen button**. Leave **SharedArrayBuffer support** off: the demo
   uses the no-threads template and doesn't need it.
4. Check the call-to-action link (STORE_URL above) before zipping.

### GitHub Pages

1. `.github/workflows/pages.yml` builds and deploys it on every push to main (official Godot
   4.8 Linux binary + web templates, SHA-512 checked; docs/WEB_ONLINE.md). One-time: Settings >
   Pages > Source = **GitHub Actions**. Files over 100 MB are refused by GitHub; `index.pck` is
   ~52 MB, fine.
2. No headers are needed for the no-threads build. (A threaded build would need COOP/COEP,
   which Pages can't set; the usual workaround is the MIT-licensed `coi-serviceworker` script
   (github.com/gzuidhof/coi-serviceworker). It is **not** included; only add it with its
   licence noted in docs/ASSETS.md, and only if threads are ever turned on.)

## Known limitations

- First load is ~46 MB compressed (~80 MB raw); later loads come from the browser cache.
- Software-rendered or old GPUs will be slow; the quality preset in Settings helps.
- Online co-op is browser <-> browser only (WebRTC; see docs/WEB_ONLINE.md for why desktop
  can't join browser rooms yet, and for the room server you deploy).
- Compatibility renderer: no SSAO, volumetric fog, SSR or SDFGI; the heists keep their lights,
  shadows, glow and materials (see screenshots in build/web_shots after a local run).
- Safari: WebGL 2 works on recent versions; desktop Safari isn't tested. Phones are checked with
  tools/web/phone_check.mjs (an emulated phone in Chromium), not yet on every real device.
- Saves are per browser and per site (IndexedDB); private windows lose them on close.
- Console on a clean run: the engine banner, one engine warning "Occlusion culling is disabled
  at build-time" (harmless: the web template has no occlusion culling) and one
  `blob:` ERR_FILE_NOT_FOUND from the engine's loader (harmless). No script or shader errors.
- Under Compatibility the heists were much darker (luma 0.06 vs 0.21 on Forward+). Two fixes,
  Compatibility only: `rendering/limits/opengl/max_lights_per_object=32` and
  `max_renderable_lights=128` (the default 8 per mesh dropped most lamps on big floors and
  walls), and heist3d.gd lifts the ambient x1.9 and the exposure x1.35
  (`COMPAT_AMBIENT` / `COMPAT_EXPOSURE`): now 0.19 vs 0.21. Forward+ is unchanged.

## Verified in a browser (headless Chrome 4.8 build, SwiftShader WebGL 2)

`node tools/web/browser_check.mjs` screenshots in `build/web_shots/`: the click-to-start
splash, the intro film, the title with the locked "Full game" cards and the store chip, the
first training heist's briefing and first-person play, and the demo-end screen. A second run
with the same browser profile skipped the intro (the save in IndexedDB survived the reload).
