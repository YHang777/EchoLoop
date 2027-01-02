# Web demo (free browser demo)

A free "try before you buy" build that runs in a desktop or phone browser: the four training heists
plus Casing jobs, solo or online co-op with friends in their browsers (room codes over WebRTC,
docs/WEB_ONLINE.md), with a "Get updates / wishlist soon" call to action. Nothing here is
published automatically: hosting it (itch.io, GitHub Pages) needs the owner's go-ahead.

## The call to action: STORE_URL and CTA_LABEL

Until a store page exists, every call-to-action button opens the GitHub repo page
(`https://github.com/YHang777/TakeItBack`) and says **"Get updates / wishlist soon"** (no dead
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
only; a phone downloads 36.6 MB instead of 56.3 MB. (Since 2026-12-29 the heist music is a separate
pack loaded after the title: 25.2 MB phone / 40.7 MB desktop; see "First load and smooth mode".)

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
  sounds stay samples. Streamed audio is mixed on the main thread, so a long frame could gap
  it: see "Phone music without gaps" below.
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
use, not only its size: `ECHO_HEAP=1 node tools/web/phone_check.mjs ...` prints it at every shot.
The size alone misleads: the same build peaked at 199 MB in one run and 239 MB in the next
(2026-12-30), with ~117-120 MB in use in a heist.

#### Phone and PC frame rate (2026-12-25, second pass)

Root causes found (CDP CPU profile of the page, `ECHO_CPUPROFILE=1 node tools/web/phone_check.mjs`; ECHO_PROFILE is the Chrome profile folder in cdp.mjs):

- **The emulated back buffer** (all browsers, desktop and phone): Godot asks Emscripten for
  explicit swap control; on a page that makes Emscripten draw each frame into an extra
  framebuffer and copy it to the canvas on commit, after reading GL state back with
  `getParameter`, which waits for the GPU process to finish the frame. It was 14 % of all
  main-thread time in a heist (~5 ms a frame on the GTX 1660 Ti, a third of the busy time).
  The shell (`packaging/web/shell.html`) loads the engine script itself and turns the
  emulation off (`renderViaOffscreenBackBuffer=false`); the browser shows each drawn frame
  as on any WebGL page. Logged as `[boot] engine: direct canvas`.
- **A 30 fps cap on every phone** (`WEB_TOUCH.fps_limit`): now Unlimited, so a phone follows
  its screen (60 / 90 / 120 Hz); the desktop page no longer paces either (see the PC Chrome section below). Older phone settings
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

#### PC Chrome: the hang after "Click to start", and frame rate on Intel and NVIDIA (2026-12-25)

Measured in **headed** Chrome (a real window; the earlier headless runs hid both problems) on
the laptop's two GPUs, proven by `WEBGL_debug_renderer_info`: **"ANGLE (Intel, Intel(R) UHD
Graphics (0x00009BC4) Direct3D11)"** (`ECHO_GPU=intel`: `--use-angle=d3d11 --force_low_power_gpu`)
and **"ANGLE (NVIDIA, NVIDIA GeForce GTX 1660 Ti with Max-Q Design) Direct3D11"**. Desktop pack
("Web Demo"), 1920 x 1080 window, sound muted. Before: main at cf79891. Other agents' tests were
running on the same CPU during some runs, so treat ±15 % as noise.

**The hang after Click to start** (`tools/web/boot_check.mjs`, Long Tasks API from the click):
Chrome compiles every shader program on the page's thread (ANGLE turns GLSL into HLSL and the
D3D compiler runs on the CPU: 50-250 ms for each lit program). Godot compiles a material's
programs the first time something draws with it, so the title map, the intro and the first
heist each compiled hundreds of programs inside **one** frame: 479 program links and ~27 s of
compiling on a first visit, in single tasks of 13-17 s. That is what Chrome reports as "Page
unresponsive", and it was in old versions too.

- `scripts/shader_warm.gd` (web only): after a scene is built its meshes are hidden and handed
  back a few at a time (a budget that adapts so a frame stays near 120-350 ms), so the compiles
  spread over many short frames. The loading curtain / page loading bar stays up and moving
  until it's done. Used by the title map, the hideout room, the heist and the intro (each shot).
- The browser starts on the title, not on the story film (the film is on the Story row and
  warms up the same way when chosen). The title map is built two frames after the engine starts,
  so the page can show "Preparing the graphics…".
- The idle title no longer takes a `get_image()` snapshot (a GPU readback plus 10 MB); the root
  viewport simply stops drawing and the browser keeps showing the last frame.

| From the click (first visit, empty Chrome profile) | Intel before | Intel after | NVIDIA before | NVIDIA after |
|---|---|---|---|---|
| Longest task | 16.1 s | 4.7 s | 14.8 s | 4.2 s |
| Long tasks, total | 41.4 s | 25.3 s | 39.0 s | 22.7 s |
| Long tasks after the first frame +2 s | 28 (up to 16 s) | 0 | 10 (up to 15 s) | 0 |
| Title ready | ~47 s (after the film) | 26 s | ~45 s | 23 s |

The two tasks left above 2 s: the engine's own start (4.2-4.7 s, before any game script runs:
wasm start-up, the pack, compiling every GDScript) and the title map's build (3.1-3.3 s: Godot
compiled the floor's and the plinth's new shaders in the map's first frame; see below).
Splitting those needs a small boot scene that loads the game in parts (done next, below). A second
visit is faster (Chrome keeps compiled programs: 246 links instead of 479).

**No block over 2 s (second pass).** What the 4-5 s engine task really was (a verbose engine
timeline, `--verbose` in a scratch copy of the page): 1.5 s engine start (0.55 s of it the
engine's default scene shader), then **1.8 s loading `settings.gd`** (the Settings autoload)
and 0.5 s `game.gd`: GDScript compiles a script together with everything it reaches, and 56
scripts formed one cycle (settings -> palette -> art_kit -> heist3d -> hud -> ... -> settings),
so the first script loaded compiled ~65 000 lines at once.

- **A boot scene on the web** (`run/main_scene.web` = `scenes/web_boot.tscn`,
  `scripts/web_loader.gd`; the desktop still starts on `scenes/main.tscn`): the engine's first
  frame shows nothing new, then each frame compiles one group of scripts (the simulation;
  figures and kit; props; gadget models; the 3D view; progression and menus; HUD + game),
  then the game's scene opens. The page's bar keeps moving between them.
- **The cycle is cut in 15 files** by calling across layers by path (`load("res://...")`)
  instead of by class name, same calls and values: palette -> ArtKit (only once loaded),
  settings -> DemoMode, level -> GadgetIcons, modes -> Progression / Results / Cosmetics,
  art_kit / cute -> Heist3D, echo_marks / ping / label_layout / gear_hud / results /
  twists_hud -> Hud, heist3d / stealth_fx / payout_ui -> HudFx. Settings now compiles 9
  scripts at engine start instead of 68. A class-name reference across those layers puts
  the groups back together (boot_check shows it as one long "scripts" task).
- The price: compiling in groups costs ~4.5 s in all instead of ~2.3 s (each group parses its
  dependencies' interfaces again: GDScript drops a script's parse tree once it is compiled).
- **Shaders compile when first drawn**, not when the material is made (tested: a material
  on an instance no camera sees compiles nothing). The title's floor (`ArtKit.FLOOR`, its five
  base programs ~1.6 s on the Intel UHD) was drawn in the map's first frame on top of the
  build, so the boot scene draws it once on a tiny quad behind the page's loading screen
  (`Heist3D.web_warm_steps`). The plinth and its table were built hidden, so the warm-up
  (`shader_warm.gd`) skipped them and they all compiled the frame they were shown: hidden
  meshes are now held too and go back once shown. A mesh with a material not drawn yet goes
  back alone in its frame, and a frame over ~1 s cuts the next frame's share to a quarter.

| From the click (first visit, empty profile) | Intel before | Intel after | NVIDIA before | NVIDIA after |
|---|---|---|---|---|
| Longest task, quieter CPU | 4.99 s | 1.92 s | 4.12 s | 1.65 s |
| Long tasks (count, total), quieter | 27, 27.0 s | 46, 27.9 s | 27, 21.8 s | 45, 25.6 s |
| Title ready, quieter | 28.0 s | 29.7 s | 22.2 s | 26.5 s |
| Longest task, busy CPU | 5.60 s | 2.82 s (engine start) | 5.12 s | 1.61 s |
| Long tasks (count, total), busy | 26, 29.6 s | 43, 34.6 s | 27, 27.9 s | 41, 25.2 s |
| Title ready, busy | 30.7 s | 36.2 s | 28.5 s | 25.9 s |

Before = main at f18da66 (the first pass above), after = this pass; each pair run back to back.
Other agents' Godot tests were running on the CPU (Intel program links of 500-800 ms that take
50-250 ms on a quiet machine; "busy" rows with three or four other test runs), so treat ±20 %
as noise. What is left near 2 s: the engine's own start (1.6-1.9 s, 2.8 s on the busy CPU:
wasm start, the engine's default shaders, the Settings autoload; before any game script) and
single shaders that compile in one go (the floor's warm-up; the title's walls during the
warm-up: a shader's base programs and its first lit variant can't be split from GDScript).
The title can be ready a few seconds later than before on the Intel GPU: the extra compiling
(~2 s) and the frames the warm-up now spreads over. Idle (held) title checked in headed Chrome
on the Intel GPU after 20 s without input: the menu and the map show, not black.

**Frame rate** (`tools/web/fps_check.mjs`; frames that drew; "1 % low" = the mean of the slowest
1 % of frame intervals; `ECHO_CPU_SLOW=2` = Chrome's 2x CPU throttling):

| Scene | Intel before | Intel after | NVIDIA before | NVIDIA after | NVIDIA 2x CPU before | NVIDIA 2x CPU after |
|---|---|---|---|---|---|---|
| Title, live (mouse moving) | 53.8 / 24.9 | 54.7 / 8.8 * | 83.8 / 39.8 | 147.7 / 12.9 * | 71.4 / 32.0 | 101 / 11.6 * |
| Title, changing job cards | 34.4 / 19.3 | 39.5 / 21.7 | 76.9 / 40.7 | 136.2 / 71.8 | 54.9 / 28.1 | 81.7 / 38.8 |
| Hideout (job board) | 30.4 / 18.2 | 74.0 / 13.5 | 61.2 / 29.6 | 125.2 / 46.0 | 46.3 / 20.6 | 87.1 / 48.4 |
| Training briefing | 55.2 / 31.0 | 67.1 / 20.3 | 75.9 / 38.4 | 138.2 / 80.7 | 54.5 / 29.4 | 65.9 / 36.1 |
| Training heist, walking | 44.0 / 26.9 | 54.5 / 30.8 | 72.1 / 43.4 | 148.5 / 66.1 | 53.7 / 28.5 | 63.5 / 29.7 |
| Game's own time a frame (heist) | 21.3 ms | 6.5 ms | 11.1 ms | 4.9 ms | 14.6 ms | 13.5 ms |

avg fps / 1 % low. After = this branch with main's direct-canvas change merged (NVIDIA 2x CPU
column: before that merge). Intel 2x CPU after: heist 42.8 / 24.0, hideout 65.6 / 36.0.
\* The live title's low is the still-title hold ending (the first frame after a held, idle
title counts as one long interval), not a stutter while it moves.

What changed for the frame rate:

- **A GPU round trip at the end of every frame** (all browsers): Emscripten's copy of its
  offscreen back buffer to the canvas asked `gl.getParameter(SCISSOR_TEST)` first, and Chrome
  answers that by waiting for its GPU process to finish the frame, so the CPU and GPU never
  overlapped (15-35 ms a frame on the Intel UHD, 60-80 % of the page's thread). The shell keeps
  the scissor state itself; main's change (engine draws straight into the canvas) removes the
  copy altogether, and the shadow stays as the fallback.
- **No 60 fps cap on high-refresh screens**: the web default frame limit is Unlimited (one
  frame per refresh) and the page no longer paces the game to every Nth refresh, so a 144 or
  180 Hz screen gets that rate when the frame fits (the NVIDIA runs above, on a 180 Hz panel).
  Saved Settings choices are kept.
- **The hideout room on a built-in GPU** (`Ui.lite`): every other omni light off, the four fill
  lights brighter and wider.

Not at 60 fps at the 1 % low yet, and why (left for the steady-state agent):

- **Intel heist ~55 avg / ~30 low, title ~40-55**: Chrome's GPU process is the limit (a trace
  shows its main thread busy the whole frame running WebGL commands, `ECHO_TRACE_SCENES`). The
  title draws ~9 000 WebGL calls a frame for ~160 draws, mostly vertex attribute setup for the
  2D HUD's batches (`ECHO_GLCOUNT=1`); with the HUD's menu layers hidden (`?stats&hide=layers`)
  the title runs at 114 fps. The fix is fewer 2D batches (rounded boxes are separate polygon
  draws, each rebuilt on a redraw) or the title HUD cached into a texture between changes.
- **1 % lows on first show** (briefing, hideout): 100-200 ms frames when something new is drawn
  for the first time (more shader compiles), and the still-title hold ending.
- **2x CPU throttling**: the game's own frame time (sim catch-up, HUD, 3D update) is the limit.

#### Phone music without gaps (2026-12-25)

The no-threads web build mixes the engine's audio on the game's thread: an AudioWorklet plays a
ring buffer and asks the page for more after every 128-frame chunk. A frame longer than the
ring empties it and the worklet plays nothing: a hard cut in the music. With the score and the
ambience streamed on a phone (above) that happened at every level build, the first frames of
play, the first rewind, and at any slow frame during play (the ring was 43 ms). Three layers
(`Sfx.hush` in scripts/sfx.gd, `window.echoDuck` in packaging/web/shell.html):

1. **A bigger ring on a phone**: `audio/driver/output_latency.phone=340` (the web default is
   50 ms; the "phone" feature is only in the phone pack). 32768 samples = 341 ms stereo at
   48 kHz, 128 KB. Ordinary slow frames no longer empty it. Only streamed audio waits on it
   (short sounds are Web Audio samples): the music starts / changes 0.34 s later.
2. **Fade out before known long steps**: the page routes the engine's worklet through one
   GainNode, and the game fades it to silence (0.15 s) right before a level build
   (`LoadCurtain.cover`, held until the briefing is up), the intro, the title after it, the start
   of play and the rewind (the music cue changes at those anyway). The fade is Web Audio
   automation, run on the audio thread: it stays smooth while the game's thread is stalled, and
   the stall's underrun then lands in silence.
3. **Bursts**: a frame over 280 ms hushes too (shader compiles come in bursts). The mix fades
   back in (0.8 s) after 0.7 s of frames under 100 ms (1.5 s after a build), 6 s at most.

Desktop (native and the desktop browser) runs none of it. Measured with
`tools/web/phone_check.mjs` (it taps the worklet: every underrun, the level playing into it and
the fade gain at that moment; "audible" = above -54 dBFS after the fade), headless Chrome on
the dev laptop, CPU throttle 1:

| Run | Ring | Underruns | Audible gaps | Wasm heap peak |
|---|---|---|---|---|
| Before (training run) | 43 ms | 36 (12.8 s) | 35 (10.2 s, the longest 3.6 s) | 199 MB |
| After (training run) | 341 ms | 14 | 2 (2.5 s: one intro stall) | 199 MB |
| After (guide run) | 341 ms | 20 | 6 (3.2 s: the intro stall + two short ones) | - |

Left: the intro's own mid-cinematic stall (~2-3 s, ten seconds into it) isn't at a point the
game knows, so it still cuts once. Calling `Sfx.hush()` before a known heavy step is all it
takes. The real fix for every stall is the threaded web build (the worklet reads a ring the
engine's audio thread fills), which needs cross-origin isolation (COOP/COEP headers).

#### Heist draw calls, cached HUD layers, solo catch-up (2026-12-25, steady-state pass)

Render only; `tests/sim_hash_test.gd` digest unchanged. All of it is web only (`web_lite` /
`OS.has_feature("web")`); desktop builds draw exactly as before.

- **Static merge** (`scripts/static_merge.gd`, `scripts/static_watch.gd`): ~20 frames after the
  heist is built (and after `ShaderWarm` has put every mesh back on its layers) the meshes that
  held still are baked into one mesh per material per 18 m chunk (one mesh for the whole map
  when a material has under 12 k vertices; chunks always for meshes with a fade distance). Only
  opaque materials with nothing per object (no `vertex()` code, no local triplanar, billboard,
  instance uniforms) and uniform scales; a node goes in only if all its surfaces do. Originals
  stay in the tree, hidden in the RenderingServer, and come back for good the moment they or a
  parent move, show / hide or leave the tree, or their mesh changes (watch script, same frame),
  or their material / layers / transparency change (checked 24 a frame). Guards, door slabs,
  loot, safes, camera heads and the crew carry the meta `no_merge`. Training heist: ~100 nodes
  into ~21 meshes, the view's 3D draws 237 -> ~190 (phone) and 246 -> ~199 (desktop).
  `?stats&hide=merge` turns it off to compare.
- **Cached HUD slow layers** (`hud.gd` `_cache_layer`): the slow and slow2 layers (top bars,
  timeline, feed, the title menu) draw into their own transparent SubViewport only on the frames
  they are re-recorded, and the HUD draws that texture (premultiplied alpha): one quad a frame
  otherwise. Canvas draws in a heist 143 -> 92 (phone), 54 -> 25 (desktop). The browser records
  them at 12 Hz (20 on desktop); the title's glides re-record at half the frame rate while the
  layers are cached. `?stats&hide=hudcache` turns it off.
- **Solo catch-up cap** (`game.gd` `_web_catch_up_cap`): offline in the browser at most 2 sim
  ticks a frame (was up to 8): below 30 fps the solo game runs slower than real time instead of
  spiralling (a slow frame ran 3-4 ticks and made the next one slow too). Never online (lockstep
  needs 60 ticks a second on every machine) nor in the web self-test (240 Hz).
- **Decorative labels**: wall signs stop drawing beyond 16 m, loot's "$" marks beyond ~10 m.
- **Probes**: the `[stats] draws:` line (3D / shadow / canvas draws per viewport, the merge's
  counts), heist3d's per-part times (`h3d_*` in `cpu ms/frame`), the build step that made each
  top-level node in the `[geo]` lines.

Measured (phone: `phone_check.mjs`, 844 x 390 at 2x, ANGLE / D3D11 on the GTX 1660 Ti; avg fps
/ 1 % low). "Off" = this build with `?stats&hide=hudcache,merge` (main plus the catch-up cap),
same session:

| Heist (training, touch) | Off | On |
|---|---|---|
| 1x CPU: avg / 1 % low (p99) | 145.5 / 20.5 (11.3 ms) | 159.7 / 22.4 (11.1 ms) |
| 1x CPU: median of the 2 s reports | 154 | 173 |
| 4x CPU: avg / 1 % low (p99) | 23.4 / 3.1 (146 ms) | 20.8 / 3.7 (172 ms) |
| Draws (3D view + canvas) | 237 + 143 | 191 + 92 |

Intel UHD (PC Chrome, `fps_check.mjs`, `ECHO_GPU=intel`, before the 12 Hz change; avg / 1 % low;
WebGL calls a drawn frame from `ECHO_GLCOUNT=1`):

| Screen | Off | On |
|---|---|---|
| Title, live (mouse moving) | 50.5 / 9.2 | 56.3 / 18.0 (5 231 calls) |
| Title, changing job cards | 36.7 / 15.8 | 34.7 / 19.3 |
| Training briefing | 54.5 / 28.2 (16 136 calls) | 64.5 / 22.1 (13 127) |
| Training heist, walking | 47.8 / 23.7 (16 107 calls) | 49.9 / 19.7 (13 284) |

Not there yet, and why:

- **4x CPU (mid-range phone) is GDScript-bound**, not draw-bound: in a heist frame the game's
  update ~5-6 ms (heist3d ~3-4: crew animation ~1.2, vision cones ~1, devices / items ~1), the
  sim ~3 ms, the HUD ~3-5 ms when its layers are re-recorded, sound ~0.7, then the render's
  own CPU 7-16 ms. The run-to-run spread at 4x (+-15 %) is bigger than this pass's change. The
  engine's `process` time (38-80 ms at 4x) is far above the sum of the probed steps (~20 ms):
  the rest (other nodes' `_process`, transform / canvas updates) wasn't broken down yet; that is
  the next thing to profile.
- **Intel heist**: the WebGL call count fell ~18 % (16.1 k -> 13.3 k a frame) but the frame rate
  barely moved; ~180 3D draws remain (labels, floor / wall chunks, guards and crew, singletons
  with their own materials, shader materials the merge can't take). A heist redraws the HUD's
  slow layers 12-20 times a second, so their batches still land on those frames.
- **Title with the mouse moving** re-records every other frame; the cache only helps between.
- A garbled "FREE DEMO · GET UPDATES" chip on the phone title (a block of solid glyph cells)
  shows with the cache off too: it came with main's title changes, not from here. (Fixed in
  the frame-time pass below.)

#### Where a heist frame's time goes, and the audio fix (2026-12-25, frame-time pass)

**The "missing" process time was partly a misreading.** `Performance.TIME_PROCESS` (the
`process N ms` in the `[stats] fps` line) is the *slowest* frame of the last second, and it
includes the render (Godot times `process` from the scene tree's process through
`RenderingServer.draw`). So the 38-80 ms at 4x was a worst frame, render included, set beside
average per-step probes. The real gap was outside the engine's frame altogether.

**The probe** (`scripts/frame_probe.gd`, on with `?stats`): marks every phase of a frame and
adds them to the `[stats] cpu ms/frame` line: `f_ph_cb` (all `_physics_process`, the sim
included), `f_ph_srv` (the physics server between steps), `f_pr_cb` (all `_process`), `f_tree`
(after them: canvas `_draw` callbacks such as the HUD's, tweens, timers, transform and message
flushes, `RenderingServer.sync`), `f_draw` (`RenderingServer.draw`: every viewport's render and
its GL calls) and `f_out` (from the end of the draw to the next frame: everything the page's
thread does outside the engine's frame, and idle). `?stats&hide=split` times every processing
node on its own (`n_<script>`; it reorders process priorities, measurement only). The first
heist `[stats]` also prints a census (`[stats] census:`): nodes processing by script, physics
objects (none: the sim is its own grid code), Label3D, sounds playing. `phone_check.mjs` also
times every animation-frame callback (busy ms a frame against the frame interval) and, with
`ECHO_CPUPROFILE=1`, sums the CPU profile by kind (engine wasm, GL glue, other JS, browser).
The stock web templates carry no wasm function names (no name section, debug included), so the
profile shows `wasm-function[N]`; the callers (JS) still say what called them.

Training heist, phone pack, 4x CPU throttle, median per frame over ~45 `[stats]` lines (other
agents' jobs were running: +-15 %):

| Phase (ms a frame, 4x) | Before (main + probe) | After |
|---|---|---|
| Physics callbacks (sim) | 1.7 | 2.4 (more frames a second, so more ticks) |
| Physics server | 0.2 | 0.2 |
| `_process` callbacks | 9.9 (game 5.7: heist3d 3.8; hud 0.7, sfx 0.7, ~25 others ~2.5) | 10.0 |
| Tree flush (HUD `_draw` ~3.2, rest ~2) | 5.3 | 5.5 |
| Render (`RenderingServer.draw`) | 14.2 | 14.0 |
| **Outside the engine's frame** | **12.1** | **4.1** |
| Sum (≈ frame interval) | 43.4 | 36.2 |

Thread time by kind (CPU profile of 8 s of play, 4x): the audio callbacks
(`node.port.onmessage -> RingBuffer.consumed`) **19.6 % before, 6.1 % after**; browser
(`(program)`) ~8-10 %; idle under 1 % (the thread is saturated at 4x).

What the outside time was: the no-threads build mixes the engine's audio on the page's thread.
The audio worklet posted a message after every 128-frame block it played (375 a second); each
one ran the engine's mixer for 128 frames, copied them and posted them back. Fixes:

- **Worklet batching** (`html/head_include` in both web presets, `export_presets.cfg`; the shell
  is untouched): the worklet's source is patched as it loads to report every quarter of its ring
  (sooner if the ring runs low); the same samples are mixed, in bigger blocks. Phone: 4096
  frames a message (85 ms) instead of 128; the desktop page a quarter of its smaller ring. `window.echoAudioBatch` is 1 when
  it applied; if the template's worklet ever changes, the patch is skipped.
- **Bus effects off in the browser** (`AudioBuses._web_trim`): short sounds are Web Audio
  samples and bus effects don't apply to samples, so the reverbs and the delay ran on silence
  (a reverb processes silence to ring out a tail): ~7 % of the thread at 4x. Master's
  compressor and limiter, which only shaped the score there: ~5 %. Only the director's
  low-pass on Music / Ambience stays. Desktop builds keep every effect.
- **Phone score: three stems, not six** (`Sfx.PHONE_STEMS`): every stem of an
  `AudioStreamSynchronized` is decoded and mixed all the time, silent or not. The phone played
  calm / tension / chase; the stalk, groove and lift ornaments were left out there. Replaced
  the next day by split stems: see "Phone score: six stems, only the heard ones decoded".

Smaller: the touch controls looked up seven settings and formatted them into a string every
frame (now 4 times a second, every frame while editing); the static merge copied its node list
every frame. The rest of the ~25 processing nodes cost 0.02-0.3 ms each at 4x.

What is left, at 4x: the render ~14 ms (~190 3D draws + ~90 canvas draws; each GL call goes
through JS glue and Chrome's command buffer), the game update ~6 (heist3d ~4), the HUD's
`_draw` ~3, the sim ~2.

**Garbled text on the phone** (the title's "FREE DEMO · GET UPDATES" chip as solid blocks):
`Gfx._file` set up a font file each time it was asked for one, and a face loaded again as a
fallback (`heading()` loads Inter SemiBold behind Barlow) toggled `generate_mipmaps` on the
phone. Any FontFile property change drops its glyph cache and frees the glyph textures; text
recorded before then and not redrawn since (the chip is re-recorded only on hover) drew from
freed textures. A font file is now set up once. Checked on the phone title, settings tabs,
hideout, briefing / loading card, heist HUD and pause menu: no garbled text. (The results
screen wasn't shot.)

#### Touch look and the Back button (2026-12-26)

**Touch look** (scripts/touch_controls.gd). A player on a flagship phone said the turn "isn't
controllable" with the stick and the look finger both down. The engine's web layer gives each
drag's `relative` from the slot the finger had in the browser's `changedTouches`, not from the
same finger, so with two fingers down a look drag could carry the stick finger's motion. Since
0d33f85 the look turns by each finger's own step (its position minus its last position).
Measured with `tools/web/touch_feel_check.mjs` (two CDP fingers in the training heist, the yaw
read from `window.__echoLook` under `?stats`):

| Build | Alone | Stick still | Stick moving | Stick lifted | Look first | Long steps (8x slow CPU) | Stick alone |
|---|---|---|---|---|---|---|---|
| before 0d33f85 (event `relative`) | 5.49 | 5.49 | **24.8** | 5.49 | **0** | 3.84 | 0 |
| 0d33f85 (K 0.0055, step cap 80 px) | 5.49 | 5.49 | 5.49 | 5.49 | 5.49 | 4.40 | 0 |
| now (K 0.0043, step cap 400 px) | 4.29 | 4.29 | 4.29 | 4.29 | 4.29 | 4.29 | 0 |

(mrad of yaw per CSS px of the look finger, 844 x 390 at dpr 2; 915 x 412 at dpr 2 gives the
same 4.30: the drag arrives in UI px and the phone's UI px is a CSS px, whatever the canvas's
dpr cap.) Changes: the step guard is 400 px (80 px dropped turn when the browser sent fewer,
longer steps through dropped frames: 20 % lost above), and the default speed is 0.0043 rad
per px: a swipe across the right half of a phone held sideways turns ~104 degrees on an
844 px wide screen, ~113 on 915 px (it was 133 / 144: the swipe overshot). No smoothing or
acceleration anywhere. The page's body has `touch-action: none` (so the canvas too) and
`overflow: hidden`, and the engine cancels every touch event: no pull-to-refresh, overscroll or
zoom takes a drag (phone_check.mjs checks the view never zooms or moves). The walkable hideout takes the same touch look
(below), but phones still open the hideout as the menu by default.

**Back on touch** (scripts/touch_back.gd). A phone has no Esc. The old corner chip sat on the
touch controls' layer (4), under Settings (60), Play online (55) and the hideout menu (5): a
tap there worked, but over a menu nobody could see it. Settings' footer "Back" pill drew but did
nothing (the footer's hit rects were thrown away), so from the title only the X closed it.
Now:
- One "‹ Back" button, bottom-left of the safe area (44 px tall), drawn over every menu (layer
  89, under the load curtain), for every screen that Esc closes: Settings, Play online and its
  pages, the online guide, the hideout (menu and walkable), the payout receipt, the pause menu,
  confirms, the kit editor, the deal curtain, IP typing, the loop replay, the demo's end screen
  and the online lobby. A tap sends Esc, so each screen does what its Esc does (from the title
  or a heist alike). On a result / briefing card (not a phone's briefing) it says "Menu". Never
  on the bare title or in play (the heist has its own Menu), never when Touch is off.
- Footer hints are tappable / clickable in Settings, Play online, the online guide and the
  hideout (Esc "Back" on a PC too). On touch a footer leaves its own "Back" / "Close" out while
  the corner button is up.
- The browser's back (Android's back gesture): while anything but the bare title is up (a
  screen, a briefing, a heist) the page holds one history entry; back pops it and the game gets
  Esc (in play that opens the pause menu). On the bare title there's no entry, so back leaves
  the site as usual. All in JavaScriptBridge (no shell.html change).
- Checked by `tools/web/touch_back_check.mjs` (8 phone sizes and a tablet: title, Settings,
  Play online, hideout, browser back; with `heist`: the pause menu, browser back in play) and
  tests/touch_test.gd.
- **Never over content** (2026-12-26). The compact hideout menu scrolled its cards under the
  corner button: on every phone size "‹ Back" sat on the first modifier tile ("Lights out")
  until you scrolled. The menu now keeps a solid strip at the bottom when Touch is on
  (`HideoutUi._foot_h()`: the safe area's bottom inset + 8 + 44 + 8 px), with a hairline and a
  fade above it while more content waits below; the scroll range ends above the strip, a tap
  inside it never reaches a card, and the toast sits on the strip beside the button. Settings,
  Play online and the 2D lobby already had a footer row the button sits in. touch_back_check
  now walks every hideout tab and fails if the button's rect meets any card or tile the menu
  drew (the game reports them, clipped to the scrolled view: `window.__echoUi.hideout.hits`),
  and in the walkable hideout if it meets a touch button. Also found on a phone: the title's
  "Free demo · Get updates" chip (demo_end.gd) stayed up over the walkable hideout, on top of
  its crew fund and rank; it now hides there on a phone (a PC's walkable hideout still shows it
  mid-right, unchanged here). And at 568 x 320 the hideout's tab row ran off the right edge
  (Fence half, Jobs entirely: no way to reach them by touch); a phone's row now tightens the
  space between labels until all nine fit (`HideoutUi._tab_gap`, 32 px where it fits, as
  before), and touch_back_check fails if any tab is off screen.

#### Touch in the walkable hideout, and the online ready on a phone (2026-12-26)

The walkable Print Shop (and the online waiting lobby, the same room) now plays on touch like a
heist: the floating move stick on the left, drag-to-look on the right with the heist's own code
and speed (`TouchControls.LOOK_K` x Touch sensitivity, 4.29 mrad per CSS px; the room's yaw turns
the other way round, as its mouse look does), and five buttons from the heist layout: Use
(station / door, lit when one is in reach), Run, Menu (the hideout's tabs, as Tab), Emote (hold
and drag to aim the wheel) and View. The touch buttons send the same actions as the keys
(`hideout_world.gd` now takes `InputEventAction`); a station's tab, Settings or any menu over the
room hands the screen back to the menu taps.

**Online ready on a phone.** Three ways, all checked between two real processes
(tests/hideout_net.ps1: the client readies with Touch on and the host sees each change): the
2D lobby's footer "Ready" (a phone whose hideout is the menu gets that lobby), the Ready pill in
the walkable lobby (now top right of the safe area, clear of the Use arc), and walking onto the
ready mat with the stick. Before this change a phone set to the walkable lobby could tap the
Ready pill but had no way to move or look.

**Phones keep the menu hideout by default** (`WEB_TOUCH["hideout_mode"] = 1`; Settings >
Gameplay > Hideout: Walkable turns the room on; the menu stays one tap away from the room, its
Menu button). Measured with `tools/web/hideout_touch_check.mjs` (844 x 390, dpr 2, ECHO_GPU=1,
`?hideout=walk`):

| CPU throttle | Title | Room, first 8 s | First walk | Room, warm |
|---|---|---|---|---|
| 1x | 180 avg / 134 1 % low | 76 / 1.2 | 98 / 3.8 | 167 / 76 |
| 4x | 37 / 14 | 4.4 / 0.1 | 15 / 3.9 | 22 / 9.4 |

The first entry compiles the room's own shaders (the title's warm-up covers the heist's), so on
a phone-class CPU the room opens at a few fps for several seconds, and warm it runs at about
60 % of the title. Worth switching once the shader warm-up covers the hideout's materials.

#### Solo right after Skip, and taps the checks aim through the game (2026-12-26)

**"Tap Solo right after skipping the guide does nothing" was a real bug.** Reproduced with CDP
touch taps at human timing (`tools/web/solo_skip_repro.mjs`: Skip on the first-launch question,
then the Training card D ms after the finger lifts, 844 x 390 at dpr 2). Before: 250 ms did
nothing, 500 ms worked, 800 ms did nothing (the toast "Pro, Mastermind and Legend jobs are in
the full game"), 1500 ms worked. Two faults in tutorial.gd's `_answer`, which swallowed input
for 0.6 s of game time after the answer:
- the Skip button sits over the locked Pro job card. The title's first frames are long, so the
  0.6 s ran out before the Skip finger's mouse copy (the engine's emulated click) arrived; it
  landed on the Pro card and selected it, and the Solo tap then started nothing;
- a tap inside the window was simply eaten.
Now the swallow follows the answering event, not a clock: that finger's touch and drag events
until it lifts, and mouse events until one button release (a 3 s cap as a safety net); every
other finger and the next tap go straight through. After: 150, 250, 500 and 800 ms all start
the heist. tests/touch_test.gd covers it ("guide: ...").

**Taps aim at what the game reports.** Under `?stats` scripts/touch_controls.gd publishes
`window.__echoUi` five times a second, in canvas px: the state and title selection, the title's
rows and job cards (`title`, `jobs`: level, locked), the briefing / result card's footer keys
(`card`, `ENTER` = Start loop), the guide question's buttons (`ask`), the touch buttons
(`touch`: id -> centre and radius) and the stick, the corner Back (`back`), the hideout menu's
tabs and every card / tile it drew (`hideout`), and the walkable hideout's egg (`walk`: pos,
yaw, mode, focused station, the Ready pill). `tools/web/phone_boot.mjs` turns those into CSS
points (`ui`, `where`, `tapUi`, `training`); phone_check, touch_back_check, touch_feel_check and
hideout_touch_check tap through them instead of fixed coordinates, so a layout change no longer
silently moves a tap off its button. phone_check fails on a dead tap (a tap that changed
nothing) and retries the title's Solo up to three times.

#### Phone score: six stems, only the heard ones decoded (2026-12-26)

The phone plays the whole adaptive score again (calm, tension, chase, stalk, groove, lift) for
less audio work than the three-stem score cost. Desktop builds and the desktop browser are
unchanged (`AudioStreamSynchronized`, as before).

- **Split stems** (`Sfx.split_stems`, on when `Sfx.phone_web()`): a synchronized stream decodes
  and mixes every stem all the time, silent or not. On a phone the heist cue plays its stems on
  separate players: the calm stem on the slot's own player (it is the clock, and never silent),
  each other stem on a stem player that runs only while that stem is heard. A stem player
  starts at the calm player's position when the stem's level starts to rise (from -80 dB: no
  click) and stops once it has been under -50 dB for a second (`STEM_QUIET`, `STEM_REST`). The
  start position is the calm player's position less half a resampler block (`STEM_LEAD`, 64
  frames): a playback's position counts what its decoder has made, 0-128 frames ahead of what
  the mixer has used. Checked offline by mixing a stem started that way against the running one
  (24 random states, `AudioStreamPlayback.mix_audio`): within +-55 samples (1.25 ms) of each
  other; without the lead 14-119 samples late. Same files, same notes, same gains (the stem
  gains are the ones the synchronized stream gets elsewhere); nothing was re-rendered.
- **At most four at once** (`STEM_MAX`): only a chase with the loot by the exit wants five
  (calm, tension, chase, groove, lift); the quietest extra (the groove, at 75 % there) fades
  out over a beat. Usually only the calm stem decodes: the training run never started another
  (`?stats` shows `stems N.NN`, the average number of extra stem players decoding).
- **A bigger ring** (`audio/driver/output_latency.phone` 340 -> 600: 32768 frames, 683 ms at
  48 kHz, 256 KB): at 4x the heist's stalls of 270-600 ms emptied the 341 ms ring (each one
  an audible cut); they now play through. `Sfx.HUSH_HITCH` 280 -> 500 ms to match. Music cues
  start / change ~0.68 s after they are asked for (they fade in anyway; short sounds are Web
  Audio samples and don't wait on it).
- **The last-10-s clock on the heard beat** (`Sfx.ring_s`): the engine's
  `get_output_latency()` leaves the ring out on the web, so the score's beat grid is the
  mixer's. That is right for the stems' gains (they apply in the mix) but put the clock tick
  (a sample, heard at once) a ring early: 0.34 s before the beat on a phone until now. The
  tick now follows the mixer grid less the ring.

Measured with `phone_check.mjs`, `ECHO_GPU=1` (the GTX 1660 Ti: the throttle stands for the
phone's CPU, the render is not on SwiftShader), `ECHO_CPUPROFILE=1`; "audio" is the inclusive
time under the worklet's `node.port.onmessage` (the mix) in the 8 s heist profile. Other
agents' jobs loaded the laptop the whole time (fps varied +-40 % between identical runs; the
audio share is steadier).

| Build | Throttle | Audio (of the main thread) | PLAYING avg / 1 % low fps | Audible gaps in PLAYING |
|---|---|---|---|---|
| Before (3 stems, 341 ms ring) | 2x | 5.1 % | 44.2 / 2.8 | 0 |
| Split stems, 341 ms ring | 2x | 2.3 % | 32.0 / 3.3 (a loaded run) | 2 (179, 224 ms) |
| Before | 4x | 6.4 %, 8.1 % | 9.4 / 0.9, 17.8 / 2.5 | 32, 10 (after 270-600 ms frames) |
| Split stems, 341 ms ring | 4x | 4.1 % | 14.1 / 1.3 | not counted |
| Split stems, 683 ms ring | 4x | 5.4 %, 3.6 % | 19.0 / 1.9, 20.0 / 1.5 | 3, 3 (each after a 700-860 ms frame) |

**The stems in a browser run** (`?stats&chase`, on in phone_check unless `guide` / `story` /
`nochase`): the training run never starts a stem on its own, so the page asks the score for a
pretend chase (`Sfx._test_chase_tick`, score only: the simulation never sees it). 8 s after the
first heist cue it sets the chase section (spotted, police, carry: the chase and groove stems),
from 18 s the escape lift too, and ends at 30 s. phone_check reports the `stems` values and the
audio gaps inside that window, and fails if the stems never rise above 0. 844 x 390, dpr 2,
ECHO_GPU=1, 2026-12-26 (build with this change):

| Throttle | stems (max / mean over the run) | Gaps in the 22 s chase window | PLAYING gaps (audible) | PLAYING avg / 1 % low fps |
|---|---|---|---|---|
| 1x | 3.29 / 1.56 (3.00 through the chase) | 0 | 1 (0) | 106 / 13 |
| 2x | 3.30 / 1.52 | 0 | 1 (0) | 74 / 9 |

Every audible gap came before play: 2 on the title at 1x (its shader warm-up's 1-4 s frames), 5
during the boot at 2x.

Natively (headless, `mix_audio`, one core of the dev laptop) one phone-quality Vorbis stem
mixes in ~3.3 ms per second of audio; a synchronized stream of 3 stems ~12-16 ms, of 6 ~40 ms.
Left: frames longer than the ring (shader compiles, the title's warm-up, stalls under load)
still cut the music; the cure is the threaded web build (see "Phone music without gaps").

#### Shader first use: never-drawn stubs and the prelink list (2026-12-26)

The bad 1 % lows were single 0.5-3 s frames: a shader program linked the first time something
drew with it (Chrome compiles and links on the page's thread; ANGLE -> Direct3D, 50-250 ms a lit
program on the GTX 1660 Ti, 200-1000 ms on the Intel UHD). Counted with `tools/web/glprog.mjs`
(now in `phone_check.mjs` and `fps_check.mjs`: every `linkProgram`, the ms the page waited on
its compile / link status, its frame, its shader body and its `#define`s; `program links by
scene` in the summary, `links.json` in the out dir).

**What the programs were** (training run on the phone pack, 246 links): only **34 distinct shader
bodies** (StandardMaterial3D feature sets, Label3D MSDF, the kit's ShaderMaterials, sky, canvas,
copy), each linked in 5-12 variants. And **136 of the 246 could never be drawn**: the first time a
material's shader is bound, Godot's Compatibility renderer compiles each of its variants (colour,
colour + instancing, depth, depth + instancing) with the *default* specialization, then the one the
draw needs. Every scene draw carries `DISABLE_LIGHTMAP` (or a lightmap define, and the game has no
lightmaps), and the default set has none, so those 4 programs per shader are dead weight. The
runtime variants left: instancing (MultiMesh) x which light types reach the mesh
(`DISABLE_LIGHT_OMNI` / `DISABLE_LIGHT_SPOT`) x fog x the depth prepass; no shadow variants on the
web (no shadowed lights there).

1. **Never-drawn programs get a stub** (`packaging/web/shell.html`, the prelink block): a scene
   program source without `DISABLE_LIGHTMAP` / a lightmap define is swapped for a two-line shader
   (links in ~1-2 ms). A draw with a stub bound is counted (`echoPrelink.stubDrawn`, a console
   warning; none in any run). `?nostub` turns it off.
2. **The prelink list** (`tools/web/shader_manifest.mjs` -> `packaging/web/shaders_desktop.txt`,
   `shaders_phone.txt`; the export plugin copies each next to its pack as `index.shaders.txt` /
   `index-phone.shaders.txt`): every program a captured run linked, with the scene it was first
   needed in (`boot`, `title`, `hideout`, `heist`, `intro`: `WebBoot.scene()` names it), its
   sources stored as copies of earlier text plus new lines (~20 MB of GLSL -> ~250 KB). Chrome
   keeps linked programs in its GPU process's program cache, shared by every WebGL context of the
   page, and with `KHR_parallel_shader_compile` a link runs on its worker threads without the page
   waiting. From the splash screen on the page links the list in a context of its own, 3 at a
   time, polling `COMPLETION_STATUS_KHR` (never a blocking query); the engine's own link of the
   same program is then a cache hit, **~10-20 ms instead of 100-1000**. The cache key includes the
   context's enabled extensions (measured: a program linked in a context without the engine's
   extensions misses), so the page's context enables the engine's set (Emscripten enables its
   whole list) and re-links everything if the engine's context turns out different. A list that
   matches nothing (another engine build, other GPU limits: 12 misses, no hit) stops itself.
   `?noprelink` turns it off. The console says `[prelink] ...` (ready / still linking / not
   reached / not in the list / stubbed).
   **Longer lists than the cache** (2027-01-02, the raccoon's materials: 277 on the desktop): Chrome
   kept only about 200 of these programs, so the heist's pushed out the hideout's and the game compiled
   35 of them again, 6.2-6.6 s in one frame. The page counts its links; a scene whose group is more
   than `CACHE_MAX` links old is linked once more before it is drawn (`want` -> `again`), and the
   later groups it pushes out follow behind it, each group once. First visit to the hideout, dev
   laptop: longest frame 6.7 -> 2.1 s, no link over 100 ms left behind its curtain except the 17
   linked before the page's turn (1.7 s, one frame); the heist after it waits 15 ms. Cost: while
   the heist's group follows, the hideout runs at 118 fps, 1% low 37 (142 / 66 without). One run.
3. **The warm-ups wait for it** (`scripts/shader_warm.gd`): the title map, the hideout room and a
   heist's build hold every mesh behind the loading screen / curtain until the page has linked
   their group (`echoPrelink.left`, at most 20 s), then hand meshes back several new materials a
   frame (cache hits) with a 110 ms frame budget instead of one new material a frame at 350 ms.
4. **Heists warm their mid-heist effects too**: `heist3d.gd` skipped `_build_warmup` (mittens,
   smoke, rings, gadget effects drawn tiny behind the briefing) for every web heist, because a
   heist is built while the state is still TITLE; the title map is now told apart by
   `game.title_map_build`.

Capture a new list after changing materials, lights or the engine (programs not in the list
compile as before; nothing breaks, it is only slower):

```
ECHO_GLSRC=1 ECHO_RESULTS=1 ECHO_GPU=1 node tools/web/phone_check.mjs out_p 1 <url>
ECHO_GLSRC=1 ECHO_CASING=1 ECHO_GPU=1 node tools/web/fps_check.mjs out_d <url> 12
node tools/web/shader_manifest.mjs packaging/web/shaders_phone.txt out_p/shader_src.json
node tools/web/shader_manifest.mjs packaging/web/shaders_desktop.txt out_d/shader_src.json
```

(`ECHO_RESULTS=1`: phone_check also plays loops until the end screen.) To add to a list instead
of replacing it, give the list itself as the first input:
`node tools/web/shader_manifest.mjs packaging/web/shaders_phone.txt packaging/web/shaders_phone.txt out_p/shader_src.json`. Desktop native is
untouched (Forward+; none of this runs outside the browser); the web draws the same.

Measured 2026-12-26 on the dev laptop (other test agents shared the machine part of the time, so
single numbers are noisy; the link counts are not). Before = the same commit without these
changes, after = with them, same tools, back to back:

| | program links: page waited | worst frame | 1 % low |
|---|---|---|---|
| phone pack 1x (1660 Ti), title | 15.9 s -> 1.0 s | 1860 -> 1271 ms | 1.7 -> 7.8 fps |
| phone 1x, briefing | 2.6 s -> 0.26 s | 1286 -> 126 ms | 3.3 -> 13.7 fps |
| phone 1x, playing / rewind | 1.0 s -> 0.07 s | 665 -> 161 ms | 25.4 -> 39.6 fps (rewind 7.5) |
| phone 2x, title / briefing / playing | 20 s -> 1.3 s | 1895 -> 1451 / 1457 -> 63 / 761 -> 256 ms | 1.4 -> 5.9 / 2.0 -> 18.8 / 10.8 -> 10.7 |
| phone 4x, title / briefing / playing | 22 s -> 1.4 s | 2470 -> 690 / 1459 -> 463 / 443 -> 442 ms | 0.8 -> 4.1 / 0.7 -> 2.5 / 4.7 -> 5.0 |
| desktop, Intel UHD, title..walk | 32 s -> 3.8 s | (link frames: 3100 -> 236 ms) | see the report; noise > effect |
| desktop, GTX 1660 Ti | 34 s -> 2.4 s | title_keys link frame 7864 -> 430 ms | hideout 56.8 -> 65.8, walk 88 -> 103 |

Start-up (boot_check, Intel): click -> first frame 29.1 s -> 13.4 s; no task over 2 s after
the click (longest 1.4 s, script compilation, unchanged). The prelink itself costs the page
~150-250 ms of its thread spread over 15-25 s. What is left in the title's 1 % low is not
shader links (no frame there waits > 75 ms on links on the phone pack): the title map's first
frames, texture uploads and the title camera; and the Intel GPU's fill rate.

#### The hideout's first visit: a tour behind the curtain (2026-12-28)

A phone whose Chrome has no `KHR_parallel_shader_compile` (measured: a Snapdragon Black Shark,
Android 11, Chrome 158) gets no prelink, and linking the list synchronously on the splash did not
help either (85 / 85 hideout programs were hits, the stalls stayed): the driver's cost there is
at the first *draw* in the game's context, not at link time. ShaderWarm's spin from the room's
centre drew every material once, but not every light setup: which lights a mesh gets depends on
where the camera looks from (a light out of view is culled) and, for your egg, where it stands;
meshes still hidden (stations' floor rings, emote props) were never drawn; the wardrobe mirror's
warm-up frame ran while every mesh was held on layer 0; the arrival puff came after the curtain.
So the first walk across the room froze for 1-3 s at a time.

Now, in the browser, the first build of the room (`hideout_world.gd` `_tour_views`) keeps the
curtain up ("Setting up the print shop… 40%": the warm-up's meshes, then the tour) while, once
ShaderWarm has every mesh back, it draws ~94 views one a frame: your egg with a third-person
camera at ~18 spots on a grid, four ways round at each; three live mirror views; stand-ins for
every hidden mesh (sharing its mesh and materials, at its place); one puff. `ShaderWarm.hold()`
keeps the curtain up meanwhile (at most 30 s; leaving the hideout ends it). Desktop native has
no tour (Forward+ compiles its pipelines itself).

Measured on the phone above (frames over 50 ms after the curtain lifted, first walk fps avg / 1 % low):

| | curtain (tap -> lifted) | long frames after it | first walk |
|---|---|---|---|
| before, first visit (site data cleared) | 11.2 s | 260, 70, 178, 246, 1402 ms | 44.5 / 1.6, max 1403 ms |
| before, second visit | 10.8 s | 243, 202, 244, 54, 1463, 52, 64 ms | 47.4 / 1.9, max 1464 ms |
| after, first visit (site data cleared) | 15.2 s | 53, 53 ms | 59.2 / 20.4, max 55 ms |
| after, second visit | 15.2 s | 66, 52, 53, 55 ms | 59.7 / 22.4, max 68 ms |

#### A heist's tour behind the curtain (2026-12-29)

Same cause as the hideout's, in a heist: the curtain's warm-up (ShaderWarm) draws what the
briefing overview shows, and much of a heist isn't in it: guards, cameras and loot under the
unscouted fog are hidden, wall signs (Label3D) are out of their visibility range, the guards'
flashlights and the cameras' cones are off, the first-person mittens and belly (lit by their own
fill light, `game.gd` `_update_fp_arms`) aren't built until play, the echoes' hologram shells
not until the first rewind. Each compiled the frame it first showed: on a phone without
`KHR_parallel_shader_compile` 227-700 ms frames as play starts, in the second loop's briefing
and mid-heist (counted on a PC with `?nokhr&noprelink`: 8 links / 1.5 s in the briefing and
10 / 0.7 s in play once the curtain was down).

`heist3d.gd` `_tour_step` (the browser, real heists, not the title's map): once ShaderWarm has
every mesh back, still behind the curtain (`ShaderWarm.hold("heist_tour")`), 7 frames:
stand-ins (`duplicate(0)`, sharing mesh and materials) for every hidden or range-limited mesh at
its place; the warm cluster (`_build_warmup`, now with the mittens, the belly and both hologram
materials) under a faint fill omni like the mittens' own; then a faint spot from above the map
reaching every mesh, as a flashlight or a camera cone does. The warm cluster has a render layer
of its own (bit 17, the mittens bit 18) so the tour's lights reach only what they are for: lit
once by both, the gadgets' 38 extra variants made a 10 s tour with 1.4-4.7 s frames. Render
only; the sim never sees it. ~2.3-4.6 s at 4x CPU throttle.

`ShaderWarm.hold` now times out (45 s) so no owner can leave a curtain up for good, and the
curtain tells the page when it covers the screen (`window.__echoCurtain`): glprog's summary
gives the links made with nothing covering the screen as `<scene> in view`, the ones a player sees.

Measured with `phone_check.mjs` at 4x throttle (avg fps / 1 % low / frames over 100 ms), phone-like
(no KHR: `?noprelink` before, `?nokhr` / `?nokhr&noprelink` after), two to three runs each:

| state | before (2 runs) | after (3 runs) |
|---|---|---|
| BRIEFING (curtain down) | 19.5 / 1.9 / 7; 27.0 / 1.9 / 3 | 22.5 / 6.6 / 3; 29.7 / 10.6 / 0; 33.0 / 10.2 / 0 |
| PLAYING | 16.2 / 5.3 / 40; 22.3 / 6.7 / 10 | 16.1 / 4.9 / 58; 20.5 / 8.3 / 7; 22.7 / 9.3 / 8 |
| REWIND | 10.5 / 1.4 / 22; (none) | 21.1 / 6.2 / 2; 21.9 / 4.5 / 2; 24.8 / 4.6 / 1 |
| TITLE | 39.3 / 1.8 / 5; 46.1 / 2.2 / 5 | 54.1 / 1.6 / 12; 46.3 / 2.2 / 5; 34.8 / 1.3 / 5 |
| LOADING (boot + curtains) | 14.4 / 0.8 / 56; 18.3 / 1.5 / 58 | 9.9 / 0.5 / 89; 14.5 / 0.9 / 70; 11.9 / 0.5 / 73 |
| heist curtain | 13.6 s; 12.5 s | 22.0 s; 17.7 s; 16.9 s (tour 3.2-4.6 s) |

and with the page's prelink (desktop Chrome default):

| state | before | after (2 runs) |
|---|---|---|
| BRIEFING | 28.2 / 4.7 / 4 | 30.5 / 10.3 / 0; 30.7 / 9.6 / 1 |
| PLAYING | 23.1 / 6.9 / 19 | 23.6 / 8.7 / 9; 18.6 / 6.3 / 48 (a slow run: busy 54 ms a frame against 37) |
| REWIND | 22.8 / 3.8 / 2 | (none); 19.4 / 6.2 / 3 |
| LOADING | 20.8 / 4.1 / 47 | 14.7 / 0.7 / 67; 21.7 / 2.1 / 56 |
| heist curtain | 11.8 s | 13.5 s; 13.4 s (tour 2.3-2.4 s) |

Links after the curtain (briefing, play, rewind; phone-like): 13-18 links / 1.3-2.3 s before; after: the pause
blur's canvas shader (5-35 ms, on first pause) and one rewind variant (10-90 ms) remain. The
heist curtain is ~2-5 s longer (the tour, whose new variants are 0.3-1.4 s frames behind it at
4x: the LOADING row's extra long frames). Run-to-run spread at 4x is large (PLAYING avg 16-23).

Opt-in `?serial` (`shell.html`): without the extension the page links its list one program
after another, polling a fence, only while a curtain or the start screen covers the screen and
only the group the game waits for. On the PC (`?nokhr&serial`) it linked 165-207 of the 208
programs ahead and the title's warm-up waited 3.8 s for it, but it stays off by default: on the
phone measured for the hideout the stall was at the first draw, not the link.

Heist frame rate itself: CPU-bound, not capped. On the phone `fps_limit` is 6 ("Unlimited") and
the heist was busy 16.4 ms of a 17.4 ms frame (f_draw ~7 ms for ~258 draws, `_process` ~6 ms,
tweens / HUD 1.7 ms); `?stats&hide=split` (`frame_probe.gd`) gives `_process` per node:
`game.gd` ~6.7 ms at 4x (heist3d 4.4, its characters 1.5), touch controls 1.1, sfx 1.0, HUD
0.8: no single big item left. The long frames left in play are the `?stats` dump itself
(`g_web`), a sound's first decode (`s_music`, `s_interact`) and a few sim ticks of ~80 ms at 4x.

#### Hitches: long-frame probe, baked phone fonts, read-ahead audio (2026-12-26)

**The long-frame probe** (`frame_probe.gd`, with `?stats`): a frame over 50 ms prints
`[stats] long frame N ms (<state>, frame F):` and its biggest phases and probes. Sub-step
probes (`WebProf.mark()` / `lap(key)`, one bool test when off): `g_web`, `g_mouse`, `g_turn`,
`g_pre`, `g_layout`, `g_cams`, `g_bob`, `g_minimap` in `game.gd`, `s_pre` .. `s_interact` in
the sound director. `[stats]` lines say `LOADING` while the load curtain or the page's start
screen is up (the frames behind it no longer count as TITLE / BRIEFING). A heist with the
static merge on prints `[stats] unmerged surfaces:` once: what still draws on its own, and why
(`static_merge.gd report()`; on the phone training heist mostly `no_merge` objects, one-material
prop MultiMeshes and the lamp pools).

What the long frames were, and the fixes:

- **Phone text: glyphs generated while drawing.** The phone's fonts are MSDF (see "Phone
  memory"); the engine renders a distance-field glyph the first time it is drawn, **~45 ms a
  glyph** in the browser at 1x (the full UI charset: ~14.5 s over 4 faces). Every new screen
  (title, briefing, first play frame, pause, results) drew 10-30 new glyphs in one frame: 0.4-1.2
  s at 1x, several seconds at 4x. Now **baked**: `tools/bake_phone_fonts.gd` renders the glyphs
  the UI uses (ASCII for Inter, capitals / digits / punctuation for Barlow, plus every glyph a
  phone run used: `tools/phone_glyphs.txt`, dumped with `--web-hide=glyphs`) with the phone's
  font settings and packs each face onto **one atlas page** (glyphs spread over 512 px pages
  broke the 2D batches: 91 -> ~150 canvas draws). `assets/fonts/msdf/*.res` (4.1 MB, phone pack
  only: 37.9 -> 42.2 MB; the desktop pack excludes them); `Gfx._file` loads them on a phone.
  A glyph not in the bake is still generated at run time as before. Re-run the bake after
  changing a font or adding UI text in a new script:
  `godot --headless --path . -s res://tools/bake_phone_fonts.gd -- --no-save`.
- **Heist audio read on first play**: a stream's first `load()` reads and parses the file
  (~2 ms natively a file, a variation set of 6-12 files at once): the hideout's / briefing's
  music and bed started with 80-190 ms frames on the Intel laptop, the first footstep or door
  mid-heist 25-40 ms. A new heist now loads its briefing cue, its theme's stems and beds while
  the curtain is up (`Sfx._preload_level`), and in the browser its effect files are read one a
  frame through the briefing (not during play; held, so the later `load()` is a cache hit;
  ~4 MB of compressed audio).
- **Text shaping in the HUD**: a `Font` keeps its last 64 shaped strings; the HUD's layers and
  the menus draw well over 64 strings a face between them, so each re-record shaped every string
  again (natively 0.6 us a cache hit, 60-90 us a miss). `Gfx.font_context(key)` gives each HUD
  layer and menu Control its own `FontVariation` copies of the faces (the same font files and
  glyphs: no visual change), each with its own cache. Desktop too.
- **Shader warm-up on slow CPUs** (`shader_warm.gd`): the frame budget is now on top of the
  warm-up's own shortest frame; at 4x the absolute budget left one mesh a frame and the heist
  warm-up ran 26 s into play.
- Smaller: the held title shot skips `heist3d.update` (nothing moves); the briefing camera fit
  is reused while its inputs are unchanged; the vision-cone fans append whole arrays.
- Tried and dropped: the depth prepass off on the web at run time (no change: the renderer reads
  the setting once at start-up; done for real on 2026-12-29 in `project.godot`, see "Firefox's
  stalls, the tour's long frames, the depth prepass"); a run-time glyph warm-up (single tasks over 2 s).

Measured back to back on the dev laptop (main a411520 = before, this branch = after; idle
machine except one headless test process). Phone: a copy of `phone_check.mjs` without its
screenshots (a CDP screenshot stalls the page 100-900 ms and lands in the 1 % low), training
heist played through to the end, GTX 1660 Ti. avg / 1 % low fps (worst frame ms). Before has
no LOADING state: its TITLE includes the frames behind the start screen.

| Phone pack | TITLE | BRIEFING | PLAYING | REWIND |
|---|---|---|---|---|
| 1x before (2 runs) | 134 / 7.0 (761), 160 / 16.2 (128) | 128 / 16.5 (193), 143 / 22.8 (107) | 121 / 29.6 (160), 167 / 58.5 (109) | 100 / 20.9, 163 / 26.0 |
| 1x after (2 runs) | 180 / 145 (13), 180 / 143 (12) | 169 / 61.9 (49), 167 / 45.8 (58) | 173 / 78.6 (156), 174 / 85.4 (37) | 166 / 36.7, 169 / 47.9 |
| 2x before | 125 / 7.3 (1143) | 86 / 35.0 (39) | 78 / 13.9 (265, 11 > 100 ms) | 80 / 13.5 |
| 2x after | 165 / 26.5 (283) | 86 / 21.9 (147) | 78 / 30.8 (102, 1 > 100 ms) | 82 / 24.7 |
| 4x before | 42 / 2.2 (2634) | 30 / 3.3 (602) | 28 / 5.5 (392, 29 > 100 ms) | 23 / 1.5 |
| 4x after | 82 / 7.0 (629) | 31 / 8.6 (137) | 27 / 11.0 (199, 7 > 100 ms) | 29 / 4.6 |

Steady-state cost a frame barely moved (1x PLAYING median: `_process` 1.84 -> 1.89 ms, tree
0.51 -> 0.41, render 2.06 -> 1.94; 4x BRIEFING tree flush 11.7 -> 8.7 ms, `hud_draw_slow2`
5.6 -> 3.7). Draws, phone heist: 191 + 91 canvas -> 185 + 74; briefing canvas 33 -> 21. The
gain is the hitches: the 1x title and briefing no longer have a frame over 60 ms. The 2x
briefing's 1 % low was lower in the after run (one run each; its warm-up frames vary).

Desktop page (`fps_check.mjs`, headed, default window), avg / 1 % low (worst ms), two runs each on the
Intel UHD:

| | title_live | title_keys | hideout | training_briefing | training_walk |
|---|---|---|---|---|---|
| Intel before | 85.7 / 16.0, 90.0 / 13.7 | 71.1 / 36.0, 62.6 / 24.5 | 61.2 / 12.8 (173), 62.8 / 12.3 (173) | 86.3 / 17.4 (79), 84.7 / 17.0 (77) | 67.9 / 32.6, 67.3 / 32.8 |
| Intel after | 93.6 / 15.4, 83.9 / 15.6 | 64.1 / 24.5, 69.2 / 34.6 | 63.7 / 12.3 (169), 60.3 / 11.6 (201) | 90.6 / 44.1 (26), 90.2 / 44.5 (24) | 67.3 / 31.4, 67.0 / 31.9 |
| GTX 1660 Ti before | 166.5 / 27.9 | 168.4 / 79.5 | 135.3 / 66.5 | 180.0 / 131.6 | 178.9 / 94.3 |
| GTX 1660 Ti after | 164.4 / 25.9 | 166.5 / 69.8 | 135.0 / 69.7 | 179.8 / 118.3 | 178.9 / 98.3 |

The Intel briefing regression is gone (17 -> 44 fps 1 % low: its music and bed were read on the
first briefing frame). Start-up (boot_check, Intel): click -> first frame 11.3 s before, 11.5 s
after; the longest task after the click is the engine's start (2159 / 2244 ms, both; it is on
main too); no new long task.

**Not met:** the 60 fps 1 % low on average hardware. Left, by size: the Intel hideout (1 %
low ~12: frames of 50-150 ms spent outside the engine, the GPU process presenting; the room
already renders at 60 % without MSAA there); the Intel title (1 % low ~15, the same kind);
the Intel heist itself (~67 avg, fill-bound); the phone at 4x is CPU-bound in every phase
(render ~13 ms, `_process` ~10, HUD flush ~4, sim ~3); the heist's shader warm-up still hands
meshes back in 50-80 ms frames during the first seconds of a briefing.

#### Safari / WebKit, Firefox and the Intel re-check (2026-12-29)

Until now the demo had only been played in Chrome (desktop and Android). This pass ran it in
WebKit (Safari's engine) and Firefox through Playwright (`tools/web/browsers_check.mjs`; Playwright
lives in a scratch folder, not in the repo), on a desktop window and on an emulated phone
(iPhone 13 landscape: touch, an iOS user agent, 3x), with real input: Start, the guide question,
title, training heist 1, walking, the Use button. WebKit here is Playwright's Windows build: the
same JavaScriptCore and WebCore as Safari, but not Apple's graphics, audio or input layers, so
its frame rates say nothing about a Mac or an iPhone.

| | Chrome (desktop, Android) | Firefox desktop (Playwright 162) | Firefox, touch emulation | WebKit desktop (Playwright, Windows) | WebKit, iPhone 13 emulation |
|---|---|---|---|---|---|
| Boots to the title | yes | yes (23 s) | yes (17 s) | yes after the fix below (19 s) | yes after the fix (27 s) |
| WebGL 2 | yes | yes | yes | yes | yes |
| KHR_parallel_shader_compile (prelink) | yes, prelink runs | no: prelink off | no | yes, but the list doesn't match (turns itself off) | same |
| Sound | yes | yes (AudioContext running) | yes | **no Web Audio in this build**: plays silent | same |
| Tap / Click to start, iOS tip | yes | "Click to start" | "Tap to start" | "Click to start" | "Tap to start" + the Add to Home Screen tip |
| Rotate to landscape cover (portrait) | yes | - | shown / hidden in landscape | - | shown / hidden in landscape |
| Full screen | button / Android tap | button works | API present | button works | no API on iPhone: the bar's button hides, the start tap skips it |
| Mouse look (pointer lock) | yes | yes (locked on click) | - | refused headless: the drag-to-look fallback and its hint work | - |
| Copy (room code, link, bug report) a frame after the press | yes | yes (execCommand) | yes | yes | yes |
| Clipboard read (Join auto-paste) | yes, with the permission | read allowed, but no `clipboard-read` permission: skipped (see below) | skipped | NotAllowedError: skipped | skipped |
| navigator.share with files (Share picture) | Android yes | no: Download picture | no | no in this build (Safari has it) | no in this build |
| Online, 2-player self-test against a Chrome host | yes (net_web_test) | **pass over WebRTC** | - | **pass over the relay** (no RTCPeerConnection in this build; fixed below) | - |

Frame rates (avg / 1 % low, the page's own frame times; desktop window 1600 x 900 unless noted):

| Screen | Firefox desktop (GTX 1660 Ti) | Firefox touch emulation | WebKit desktop | WebKit iPhone emulation | Chrome, Intel UHD, 1920 x 1080 |
|---|---|---|---|---|---|
| Title (mouse moving) | 114 / 36 | 35 / 11 | 38 / 27 | 10 / 9 | 57 / 12.5 |
| Briefing | 97 / 32 | 107 / 39 | 37 / 27 | 20 / 13 | 57 / 28 |
| Heist, walking (first loop) | 42 / 1 (two shader stalls, 6.4 s and 3.3 s) | 99 / 56 | 27 / 1 (first-use stalls) | 20 / 15 | 63 / 21 |
| Hideout, walking (first visit) | 74 / 4.1 | - | not measured | - | 44 / 6.9 (fps_check.mjs) |

WebKit's numbers are this Windows build's (no GPU compositing of Apple's kind, the phone pack's
ETC2 textures converted to RGBA8 because Direct3D has no ETC2); a real iPhone decodes ETC2 natively.

**Fixed:**

- **No Web Audio = no game** (`scripts/audio_buses.gd`). Without Web Audio the engine falls back to
  its silent driver, whose mix rate is 0; the Master bus's limiter, sized from that rate, asked for
  the whole 2 GB heap, and the page died with "Out of memory" before the first scene (every run in
  WebKit on Windows; a minimal Godot 4.8 project booted, bisected to `AudioBuses.setup` with a probe
  scene). With a mix rate of 0 the buses are made but get no effects (`set_room` / `set_cutoff` skip
  buses without effects already). The start screen then says "This browser has no sound: the demo
  plays silent." instead of "Sound on?". Real Safari has Web Audio; this covers locked-down or
  stripped browsers.
- **Join auto-paste only where it is quiet** (`scripts/online_rooms.gd` `_auto_paste`). Firefox
  (125+) and Safari have no `clipboard-read` permission and show a "Paste" bubble at every
  `readText()`; opening Join would have popped one unasked (Firefox's 5 s user activation still
  covered the engine's read a frame later). The page now asks
  `navigator.permissions.query({ name: 'clipboard-read' })` first: Chrome / Edge read as before
  (not when denied), the others skip it and the player pastes or types the code.
- **No WebRTC = relay** (`scripts/webrtc_transport.gd` `force_relay`). The transport assumed every
  browser has WebRTC; this WebKit build has no `RTCPeerConnection` (nor do browsers with WebRTC
  switched off), so joining failed. The page is asked once; without it the player goes through
  the room server's relay from the start, as `?force_relay` does (a host without it gets its
  joiners on the relay after `RELAY_AFTER`).
- **Full screen in older Safari and on the iPhone** (`shell.html`): the bar's button and the phone's
  start tap use the standard API or WebKit's prefixed one (Safari before 16.4), the button hides
  where there is neither (iPhone), and `fit()` / `echoSafe` read either full-screen element. A
  refused full screen or orientation lock (iPadOS has the API but refuses the lock), even one that
  throws, can no longer keep the engine from starting (the start chain never rejects).

**Checked, no change needed:** the AudioContext wrapper and the 'interrupted' resume (Safari's
state after a call or Siri), the touch detection (iPadOS's "Macintosh" user agent with touch
points), the safe-area padding probe (`env(safe-area-inset-*)`, 0 in the emulators), the
portrait cover, `window.prompt` for the room code and name on a phone, the download fallback for
the share card (no `navigator.share` with files on desktop Firefox / WebKit), `echoGpu()`
("Apple GPU" in WebKit: not counted as integrated, so a Mac keeps the normal defaults; Firefox
reports a rounded name like "GTX 980, or similar"), and the prelink turning itself off when the
list doesn't match (WebKit) or the extension is missing (Firefox).

**Firefox's first loop stalls**: fixed in the next pass (below: "Firefox's stalls, the tour's long
frames, the depth prepass").

**Intel UHD re-check** (Chrome, `--force_low_power_gpu`, 1920 x 1080, headless; the browsers_check
flow for title / briefing / heist and `fps_check.mjs` for the hideout): title 57 / 12.5, briefing
57 / 28, heist walk 63 / 21, hideout 44 / 6.9. The earlier pass measured hideout 63 / 12.6,
briefing 92 / 40.5, heist walk 68 / 33: lower now everywhere except the title, with the 1 % lows
still far from 60. Part of it is method (a different driver for the flow, the hideout now the
walkable room with its tour), but the heist's 1 % low dropped clearly. Worth a profiling pass.
`fps_check.mjs` no longer reached the briefing in this build: Esc in the walkable hideout opens its
menu instead of going back to the title, so its "training" rows were the hideout again (fixed in the
next pass; re-measured there with one method: no regression since 912fa80).

#### Firefox's stalls, the tour's long frames, the depth prepass (2026-12-29, second pass)

**Firefox: what compiled in view.** `browsers_check.mjs` with `ECHO_DRAWSYNC=1` (new,
`tools/web/glprog.mjs` `DRAWSYNC_SRC`, plus the program-link counter) times every program link and
every first draw of a program x vertex array x framebuffer (a `getError()` round trip after it),
in view or behind the curtain. The stalls were **program links in view**, 350-600 ms each in
Firefox (no `KHR_parallel_shader_compile`, so no prelink): 33 links / 8.6 s once play began, 22 of
them in one frame. Nearly all were **shadow variants**: on a graphics card (not an integrated
GPU, not a phone) shadows are on by default, the key lamps and the flashlights cast them in play,
but the briefing overview switches them off (`set_overhead`), so the heist's tour drew every
material without a shadowed light: each material's shadow-map pass (`RENDER_SHADOWS`
`MODE_RENDER_DEPTH`) and its shadowed-spot variant (`ADDITIVE_SPOT SHADOW_MODE_PCF_5`) first
compiled in play. Chrome hid it (its prelink list has them, linked ahead in workers).

Now the tour's probe spot sweeps the map a second time casting a shadow when shadows are on
(`heist3d.gd` `_tour_shadow_probe`). Firefox desktop (GTX 1660 Ti, 1600 x 900), heist walk avg /
1 % low (worst frame): before 42 / 1 (6404 ms), 102 / 9.4 (6279 ms); after 114 / 29.5 (140 ms),
107 / 32 (105 ms). Links in view 33 / 8.6 s -> 23 / 1.4 s (the largest left: one shadowed-spot
variant, 450 ms, and a few unshaded ones of 70-140 ms). The cost moved behind the curtain: the
Firefox heist curtain is 20-27 s instead of ~9-10 s (the tour is ~70 frames of one new program
each, 350+ ms a link); Chrome's is unchanged (prelinked: the tour 1.8-2.5 s).

**The briefing's audio gap** (Chrome phone emulation, 2x CPU, `phone_check.mjs`): the 459 ms
audible gap while the heist's curtain was up was the tour itself: all 83 stand-ins appeared in one
frame (357 ms) and the probe lit the whole map in one frame (1030 ms), stalling the page past the
audio worklet's buffer. The tour now goes a few new materials a frame (`TOUR_CAP` 6, halved after
a long frame, one more after a short one, as `ShaderWarm` does): the stand-ins appear in groups,
then the probe reaches one group at a time (render layer bit 20, `TOUR_PROBE_BIT`, on that group
only; its shadow casters limited the same way). Two runs after: 0 audible gaps (before: 1, 459
ms); the tour 26 frames, 1.9-2.5 s (before 7 frames, 1.6 s); its longest frame ~430 ms.

**Intel UHD, one method** (`fps_check.mjs`, fixed: the walkable hideout is walked with W / S and
the mouse, then left through its Esc menu; headless Chrome `--use-angle=d3d11
--force_low_power_gpu`, 1920 x 1080). Back to back, the current main and **912fa80** built the
same way: 912fa80 hideout 46.3 / 7.5, briefing 62.5 / 28.1, walk 47.1 / 22.9; current 47.9 / 8.8,
77.4 / 36.8, 61.8 / 26.9. **No regression since 912fa80**: the lower numbers of the first pass were
the other method (browsers_check's flow) and the machine (other agents' Godot processes and an
emulator shared the CPU; run-to-run spread is +-15 %). The earlier 63 / 12.6 hideout was the menu
hideout, not the walkable room.

Where an Intel frame goes (Chrome trace, `ECHO_TRACE_SCENES`): Chrome's GPU process main thread
is busy ~100 % of the time in the hideout and the heist (`CommandBufferService:PutChanged`: ANGLE
turning WebGL calls into Direct3D 11 ones), while the game's own callback is 6-9 ms. So it is the
number of WebGL calls, not pixels: `ECHO_GLCOUNT=1` counted 14,500 calls a frame in the hideout,
15,400 in the briefing, 14,900 walking (mostly vertex attribute set-up, texture binds and uniforms
per draw). **The depth prepass off on the web** (`project.godot`
`rendering/driver/depth_prepass/enable.web=false`; Godot already turns it off for Mali, Adreno,
PowerVR and Apple, but the browser's renderer string never matched): every opaque mesh was drawn
twice (depth, then colour). Calls a frame: hideout 14.5k -> 11.5k, briefing 15.4k -> 11.2k,
walking 14.9k -> 10.1k. Same picture (screenshots compared; the opaque pass is sorted front to
back). Intel, avg / 1 % low, before (3 runs) -> after (3 runs):

| | before | after |
|---|---|---|
| hideout (walking) | 47.9 / 8.8, 36.8 / 5.4, 46.3 / 7.5 | 51.7 / 11.4, 48.3 / 10.0, 53.8 / 12.7 |
| training briefing | 77.4 / 36.8, 69.1 / 31.3, 89.6 / 39.0 | 92.1 / 44.6, 88.8 / 40.2, 97.2 / 42.9 |
| training heist walk | 61.8 / 26.9, 69.6 / 31.0, 60.5 / 25.8 | 70.7 / 29.9, 65.4 / 21.6 (one run 42 / 13 with the CPU busy elsewhere) |

The briefing is back above the earlier pass (92 / 40.5) and the hideout's 1 % low up by a third;
the heist walk is unchanged within the noise (it is closer to the GPU's fill limit, where the
prepass saved shading). **Not met:** 60 fps 1 % low on the Intel hideout and heist: the hideout's
long frames (100-200 ms) are the GPU process catching up (`f_out`), still ~11k WebGL calls a frame.
The prelink lists still hold the prepass programs (`MODE_RENDER_DEPTH` without `RENDER_SHADOWS`);
the page links them ahead for nothing (worker time only) until a list is captured again.

**Online across browsers** (`?selftest=net`, the scripted 3-loop lockstep, Chrome hosting, the
local room server): Chrome <-> Firefox passed over WebRTC (identical end hashes, no desync);
Chrome <-> WebKit passed over the room server's relay after the fix above (before it, the WebKit
joiner failed at once with "Couldn't start a browser connection").

**Needs a real device** (not possible here): an iPhone / iPad (Safari's memory limit with the
~42 MB phone pack and ~200 MB heap, ETC2 upload, the Add to Home Screen full screen, the notch's
safe-area insets, audio after a call or the silent switch: Safari mutes Web Audio with the ring
switch off unless the page asks for the playback audio session, which it doesn't), desktop Safari
on a Mac (pointer lock, Metal frame rates), and Firefox on Android.

#### Short phone screens and lost graphics (2026-12-26, Android Chrome findings)

From an Android Chrome run at 944 x 340 CSS px (3x); checked at 944 x 340, 844 x 390 and
568 x 320 in desktop Chrome's phone emulation:

- **Lost WebGL context.** An emulator lost the context on the full-screen switch after "Tap to
  start" and showed a black screen with the music still playing; no `webglcontextlost` reached the
  page. `shell.html` now remembers the game's context (`window.__echoGL`), listens for
  `webglcontextlost` / `webglcontextrestored` on the canvas (capture phase, ahead of the engine's own
  handler, which would block the page with an `alert()`), and also asks `isContextLost()` once a
  second. Either way the page shows "The graphics stopped. Tap to reload" and a tap reloads it. On a
  phone the engine now starts only once the full-screen request has settled (two frames after it,
  900 ms at most), so its framebuffers are made at their final size. A desktop starts at once, as
  before. To check it: `WEBGL_lose_context.loseContext()` on `window.__echoGL`, with and without the
  event reaching the page.
- **Heist touch buttons** (`touch_layout.gd`). At 340 px tall the whole set used to shrink to 55 %
  (30 px circles) because the Note button and the rare corner's third column could never clear the
  HUD. View, Emote and Done touched, and the Ping and Tablet labels spilled. Now every button keeps
  `min_r`: 44 px across, and wide enough for its label at 12 px caps (Tablet and Emote come out
  bigger). A short screen also gets a lower thumb cluster (Use just above the timeline). The rare
  corner's rows and columns are as big as their largest button, Note stays above the carried-item
  card (and below the crew vote), and the layout with the fewest problems wins. Results are cached
  per size. `touch_test` now covers 944 x 340, 844 x 390 and 568 x 320. 844 x 390 is unchanged.
- **Hideout Jobs tab** (`modes_ui.gd`). On a phone each mode card is as tall as its wrapped text
  needs: the line ("Mastermind · Glass cannon, Greedy"), the whole blurb and the sub line, with no
  "…" and no cut-off "Full game". Below 760 px wide the cards go two by two. The modifier tiles span
  the panel (two per row on a narrow phone), so names like "Double patrols" fit. The focused
  modifier's text, the daily / weekly board and the spree rules wrap and stack, and the panel grows
  to fit (its height is measured on the previous frame). The page scrolls. The desktop layout is
  unchanged.
- **Hideout Intel tab** (`hideout_lounge.gd`). Below 760 px wide the list runs full width and the
  tablet preview sits under it, so names and prices no longer overlap at 568 px. On a phone, a panel
  subtitle that doesn't fit keeps only its first part (or is left out) rather than being cut off.
- **Settings Back pill** (`settings_ui.gd`). Under touch the list now ends above the corner Back
  button's strip (`TouchBack.foot_h`, which the hideout's `_foot_h` uses too), and the footer pills
  share that strip. The pill no longer sits on the "Quality" heading.
- **Gesture bar.** The heist timeline sits above the bottom safe-area inset. Out of full screen,
  `window.echoSafe` reports at least 14 px at the bottom on Android Chrome, because the gesture bar
  can overlap the page while `env(safe-area-inset-bottom)` still says 0. The timeline, touch buttons,
  Back pill and hideout strip all keep clear of it.

Still open: at 568 x 320 with that 14 px Android strip (out of full screen only), Ping sits
closer than 12 px to Emote (the circles don't overlap, and the
labels stay inside them). The guide's tip card at 568 px is wider than the gap between Note and Run
(this was already the case before).

### First load and smooth mode (2026-12-29)

The user's phone (Android Chrome, Wi-Fi) took ~17 s from "Tap to start" to the title
(`[boot] first_frame +12410 ms (total 16902 ms)`: 12.4 s of it the title's shader warm-up, a
phone without `KHR_parallel_shader_compile`), after the download. Measured here with
`tools/web/load_check.mjs` (new): a fresh Chrome profile every run (no HTTP cache, no GPU program
cache, no save), the phone emulation of `phone_check.mjs` with an Android user agent, ANGLE /
D3D11 on the GTX 1660 Ti, CDP network and CPU throttling, served by `serve.py --gzip` (new: gzip
like GitHub Pages).

**GitHub Pages compression** (checked with `curl -I`): every file is sent gzip-compressed,
`.pck` and `.wasm` included (`index-phone.pck` 42.4 MB -> 37.0 MB on the wire, `index.wasm` 32.0
-> 9.7 MB); no Brotli. Pre-compressing the packs gains nothing (their content is Vorbis, ETC2 /
S3TC and baked fonts), and Brotli for the wasm (~2.5 MB less) would need a JS decoder: browsers'
`DecompressionStream` has gzip / deflate only. Not done.

**Where the time went** (main 3381ff9, Fast 4G 9 Mbps / 170 ms, 4x CPU, tap at once):

| Piece | Time |
|---|---|
| Download: `index-phone.pck` 35.3 MB + `index.wasm` 9.1 MB on the wire, in parallel | 3 -> 47 s (the wasm waited ~1.7 s for the phone-pack check) |
| Engine start-up after the tap (`callMain`: engine set-up, default shaders, the Settings autoload) | ~12 s (2x CPU profile: ~8 s in the engine's wasm, 1.5 s making 3 throw-away WebGL contexts) |
| Scripts (`game.gd`'s group, `web_loader.gd`) | 6-7 s |
| The game's set-up, hideout, the title map | 4 s |
| The title's shader warm-up (prelink done, cache hits) | 9-11 s |
| **Tap -> title** | **35 s** (button at 47 s, title at 82 s) |

**What changed:**

- **The heist music pack** (`addons/echo_web_export`): the heist themes' 24 score stems and 9
  ambience beds (q2, 17.2 MB) leave the main packs for `index.music.pck` beside them (one file for
  the desktop and phone packs: the same audio). Phone pack 42.4 -> 25.2 MB (19.5 MB on the wire),
  desktop pack 57.9 -> 40.7 MB. The page downloads it after the main files, while the game starts
  (`fetch` priority low), and holds it; the game mounts it (`WebBoot.poll_music`,
  `ProjectSettings.load_resource_pack`) behind the start screen or a load curtain (copying it in
  is a 0.1-0.4 s frame), or at once if a heist is playing without it. Until then `Sfx._load`
  doesn't remember a missing heist file as missing, and `Sfx.music_pack_loaded()` starts the
  score / beds that wanted one. A heist's load curtain waits for it at most 20 s with "Downloading
  the heist music… 63%" (`game.gd _web_first_load`); past that the heist starts and its music joins
  when it arrives. A build without ffmpeg (no q2 re-encode) has no music pack: the page sees a 404
  and everything is in the main pack as before. The Pages workflow checks the file is there.
- **The engine starts behind the start screen** (`shell.html`, "first load" block): as soon as
  the files are in, the engine starts (after the button is painted); its start-up, the scripts,
  the title map and its warm-up run while the player reads the screen. The tap then only starts
  the sound (the suspended AudioContext resumes on that touch), goes full screen and shows the
  title; a tap before it is ready keeps the bar up ("Almost ready… setting up the title"). A page
  that later loses the WebGL context remembers it (`localStorage echo.tapstart`) and starts on the
  tap from then on, as before (framebuffers made after the full-screen switch); `?tapstart` does
  the same for a test.
- **The wasm downloads at once** (it waited for the phone pack's `HEAD`), and the page makes one
  test WebGL context instead of three (`echoGpu()` keeps its answer; the engine's own feature check,
  which makes another, runs only if WebGL 2 or fetch is missing): 1.5 s -> 41 ms of the page's
  thread at 2x CPU.
- **An honest bar**: the download in MB (a gzip-sent phone pack's size is estimated, never past
  100 %), then the start-up steps at the share each took in the measured run (`STEP_AT`), the
  title's warm-up by its real progress (`WebBoot.progress`, `ShaderWarm.progress()`); between two
  steps it creeps on the compositor (a `transform` transition keeps moving while a step blocks
  the page).

**Before / after** (phone emulation; seconds from opening the page; avg / 1 % low fps of the
title's first 10 s on screen; main 3381ff9 vs this change, final build, runs interleaved. Another
agent's browser tests shared the CPU during some runs: one main run at Fast 4G took 191 s and is
left out, and single runs vary by +-20 %):

| Network, CPU | Build, tap | Start button | Title on screen | Title, first 10 s |
|---|---|---|---|---|
| Wi-Fi 40 Mbps, 2x | main, at once | 12.5, 12.3 s | 28.4, 27.6 s | 145 / 44, 158 / 54 |
| Wi-Fi 40 Mbps, 2x | this, at once | 9.5, 7.9 s | 37.0 (a loaded run), 23.8 s | 99 / 17, 155 / 56 |
| Wi-Fi 40 Mbps, 2x | this, 8 s after the button | 11.3, 8.1 s | 28.4, 24.0 s (7.5 and 2.4 s after the tap; main: 15 s) | 163 / 56, 158 / 58 |
| Fast 4G 9 Mbps, 4x | main, at once | 44.9 s (47.0, 49.0 in earlier runs) | 79.6 s (81.7, 90.0) | 51 / 14 |
| Fast 4G 9 Mbps, 4x | this, at once | 36.1, 29.1 s (30-32 in 5 earlier runs) | 69.7, 66.3 s (64-74 earlier) | 52 / 11, 42 / 11 |

Earlier runs of this change before the WebGL-context fix, on a busier machine (2x, Wi-Fi):
`?nokhr` (no parallel shader compile, like the Black Shark) main 40.9 / 42.5 s to the title, this
change with the tap 15 s after the button 39.2 / 39.2 s. The music pack arrived 21-35 s after the
page opened on Wi-Fi and 65-82 s on Fast 4G, long before a first heist in practice.

Left: in the emulation the start-up itself (~20 s at 2x CPU, ~35 s at 4x: the engine's own
start-up ~8 s / ~12 s, `game.gd`'s script group, the warm-up) is longer than a player waits on the
start screen, so starting early saves the seconds the player spends before tapping, not the whole
start-up; the title still appears when the start-up is done. The page is unresponsive during the
engine's own start-up (one task of several seconds right after the button shows; a tap made then is
handled when it ends). Splitting it needs engine changes. On the real phone (a ~17 s start-up after
a short Wi-Fi download) a player who taps after 5-10 s gets the title that much sooner, and the
title's first-use shader frames now fall behind the start screen when the player waits.
No service worker: Pages sends `Cache-Control: max-age=600`; the music pack's file names inside
are stable (path hash + quality), so an old cached music pack still works with a new main pack.

#### Smooth mode (automatic low-end mode)

`scripts/settings.gd` ("smooth mode"), browser only. **Graphics > Smooth mode: Auto / Off**
(Auto by default). A slower device gets a lighter graphics level by itself, once, with the notice
"Smooth mode on · Settings > Graphics > Smooth mode" (`window.echoToast` in `shell.html`; one asked for behind the
start screen waits for it). How it decides:

1. **The device** at start-up (`device_tier`: the WebGL renderer, `navigator.hardwareConcurrency`,
   `navigator.deviceMemory`): **high** = never stepped down: Adreno 640-690 and 720+ (the
   Black Shark's Adreno 650), Mali-G610 / G710+ / Immortalis, Apple M, any NVIDIA, AMD Radeon RX /
   Pro or Intel Arc; **low** = on at once: software renderers, Adreno < 620 and 70x, Mali-G31..G68,
   Mali-T / 4xx, PowerVR, Intel HD Graphics (not UHD / Iris), or an unknown GPU with <= 4 cores or
   <= 3 GB; **mid** (the rest: Adreno 620-630, Mali-G7x, Apple GPU, Intel UHD / Iris Xe, AMD APUs)
   = measured.
2. **Measured** (mid only): 8 s of real play (a heist being played or walking the hideout; never
   behind a curtain, menu or shader warm-up; the first 2.5 s skipped, frames over 250 ms dropped);
   on when the median frame rate is under 2/3 of the target (40 fps for 60; never when the player
   capped the frame rate at 30 themselves).

What it changes is an overlay in `get_v()`, only for a setting still at its default (a player's
own choice always wins; the saved values never change): render scale -10 points on a phone (50 ->
40 %), x0.8 on a computer (60 -> 50, 100 -> 80); film grain, glow, shadows, AA and particles off;
props fade a quarter nearer in first person (`Heist3D._web_decor_range`, fewer draws); and, only
when the frame rate was measured too low on a phone, an even 30 fps cap. Off removes it at once and
it never comes back by itself; the decision is saved (`smooth_on`: 1 device, 2 measured). The
console says `[lowend] device: <tier> (...)` and `[lowend] smooth mode on (...)`. Desktop builds
never use it. `?stats&tier=low|mid|high` forces the device class for a test run, and
`?stats&musicdelay=N` delays the music pack (a heist that starts before it). Tests:
`tests/smooth_mode_test.gd` (the device table, the rule, the overlay, Off, the file).

### Sizes (4.8 stable, no-threads release template)

| File | Raw | gzip -9 |
|---|---|---|
| `index.pck` | 40.7 MB (57.9 before the music pack) | ~29 MB |
| `index-phone.pck` (a phone loads it instead of `index.pck`) | 25.2 MB (42.4) | 19.5 MB |
| `index.music.pck` (after the title: the heist music, both packs) | 17.2 MB | 15.8 MB |
| `index.wasm` | 32.0 MB | 9.6 MB |
| `index.js` + worklets + html + icons + shader lists | 1.0 MB | 0.2 MB |
| **Before the start button, desktop / phone** | **73.7 / 58.2 MB** | **~39 / ~29 MB** |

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

- Audio needs a user gesture: the page downloads the engine and the main pack, shows **Click to
  start** (egg icon, splash colour, branded loading bar) and starts the engine behind it (see
  "First load"); the click starts the music and shows the title.
- Mouse look uses pointer lock: click the game to capture the mouse. Esc gives the pointer back
  to the page; mid-heist that pauses the game (the browser only grants the lock on a click).
  The page itself asks for the lock inside the click (`window.echoLook` in
  `packaging/web/shell.html`), whenever the game says a click should take it (`game.gd`
  `_web_look`: a heist with no menu up, or walking the hideout / the online lobby). Before
  this the walkable hideout never asked at all, so its view could not turn on a desktop
  browser. While the view wants the pointer and hasn't got it, a **Click to look around**
  hint shows; if the browser refuses the lock (`pointerlockerror`), dragging with a mouse
  button held turns the view instead and the hint says so. Checked by
  `tools/web/mouse_look_check.mjs`.
- Gamepads work (the browser's Gamepad API; press a button once so the browser exposes it).
- Fullscreen: the **Fullscreen** button in the bar (or F11). The canvas follows window resizes.
- Unsupported: without WebGL 2 the page says so and links the store page.
- Phones and tablets: touch controls (Settings > Touch: layout presets, size, opacity and a
  drag-to-edit layout), the lighter phone pack (below) and a "Turn your phone sideways"
  prompt in portrait.

## Test locally

```
python tools/web/serve.py                    # http://127.0.0.1:8060/ (build/web_demo); --gzip: compressed like GitHub Pages
ECHO_GPU=1 node tools/web/load_check.mjs build/lc 4 http://localhost:8060/ fast4g phone 0     # first-visit load timing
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
- Safari and Firefox: checked in WebKit and Firefox through Playwright (tools/web/browsers_check.mjs,
  "Safari / WebKit, Firefox and the Intel re-check" above); not yet on a real iPhone, iPad or Mac.
  Firefox's first heist loop has multi-second shader stalls. Phones are checked with
  tools/web/phone_check.mjs (an emulated phone in Chromium) and one real Android phone.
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
