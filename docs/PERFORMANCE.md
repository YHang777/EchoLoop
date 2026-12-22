# Performance and GPU compatibility

Measured on the dev laptop: **NVIDIA GeForce GTX 1660 Ti with Max-Q Design** (driver
621.14 / 32.0.16.2114, Optimus with Intel UHD), **Intel i7-10750H** (6C/12T), 16 GB, a
1920x1080 panel at 180 Hz. Godot 4.8 stable, Vulkan 1.4, Forward+.

## Benchmark

`tests/playtest/bench.gd` (windowed 1920x1080, vsync off, no fps cap, the GPU really draws):

```
godot --path . --resolution 1920x1080 --script res://tests/playtest/bench.gd -- --no-save tag=after
```

Per heist (1-4): a crew of **4 players with the maximum echoes** (loop 4 of 4, 12 ghosts,
16 bodies), recorded by the reference bots. Then, measured: the briefing overview, a scripted
camera flythrough along the floor plan (spawn -> vault -> exit), the live loop in first and
third person (inputs pre-recorded, so bot path-finding is not counted as game cost), the
planning tablet, first smoke, police lights, alarm, and the rewind. Plus the hideout
(wardrobe 3D preview). It writes `tests/playtest/bench_<tag>.txt` with:

- average FPS, **1% low / 0.1% low** (mean frame time of the slowest 1% / 0.1% of frames,
  as FPS), frame-time p50 / p95 / p99 / max
- per segment: 3D-viewport GPU time, render-thread CPU time, draw calls
- the 12 worst frames with what happened on them (phase, sim events, pipeline compiles, nodes)

Other probes: `perf_breakdown.gd` (ablates HUD / sim / game process / 3D to see where a frame
goes), `perf_gpu.gd` (GPU cost of each render feature), `renderer_shots.gd` (the same scenes
under Vulkan / D3D12 / OpenGL for comparison), `safe_mode_test.gd` (crash-safe launch logic).

### Before / after (High, as shipped)

| scene (4 players, 12 echoes) | avg FPS before -> after | 1% low before -> after | p99 frame time before -> after |
|---|---|---|---|
| H1 Hold the Doors | 230.7 -> 233.4 | 136.6 -> 141.4 | 6.57 -> 6.19 ms |
| H2 Over the Gap | 193.4 -> 206.8 | 102.3 -> 98.7 | 8.32 -> 7.86 ms |
| H3 Eyes Everywhere | 203.1 -> 214.3 | 94.9 -> 105.2 | 8.46 -> 7.75 ms |
| H4 The Harbour Exchange (biggest map) | 189.0 -> 209.4 | 88.9 -> 124.9 | 10.35 -> 7.29 ms |
| Hideout (wardrobe) | 293.2 -> 293.3 | 185.4 -> 187.8 | 4.67 -> 4.18 ms |

H4 is the mean of two interleaved before/after/before/after runs (`bench_h4b1/h4a1/h4b2/h4a2.txt`,
very consistent: 189.5 / 209.1 / 188.5 / 209.6 fps). H1-H3 and the hideout are the better of two
full runs per build. 0.1% lows on H2/H3 (50-65 fps) are single 15-23 ms frames right after a level
load (GPU clocks ramping up after the offline echo recording); they are not in the play segments.

Noise: the laptop also runs Wallpaper Engine, browsers and (during this work) other Godot
instances on the same GPU; single runs vary by 10-20% and the worst frames include
60-110 ms GPU stalls caused by other processes. Hence the run selection described under the table.

### Where the frame went (H4, 16 bodies, live, before)

| piece | cost |
|---|---|
| guard / camera vision cones (`_update_fans`), rebuilt every sim tick | **~3 ms per tick** (1.1 ms/frame avg): the main hitch, every 2-3 frames |
| character animation (16 bodies) | 0.7 ms/frame |
| `game.sim_tick` (60 Hz) | 0.4-0.5 ms per tick |
| HUD (slow layer 20 Hz + fast layer) | ~0.3 ms/frame |
| 3D viewport GPU (1080p, 4x MSAA, SSAO, vol. fog, glow, 5 shadowed lamps) | 3.5-4 ms |

GPU cost of each feature at 1080p on the 1660 Ti (H3/H4, from `perf_gpu.gd`):
MSAA 4x ~0.5-0.8 ms, SSAO ~0.5-0.9 ms, glow ~0.6-1.0 ms, volumetric fog ~0.3-0.6 ms,
point-light shadows ~0.15 ms. FSR 1.0 at 75% saves ~0.9 ms. **FSR 2.2 costs more than it saves
on this GPU** at 1080p (67% scale: +0.3-0.6 ms; native AA mode: +1.7-2.8 ms): it is an
anti-aliasing quality option, not a speed-up, below ~1440p.

## What changed

- **Vision cones**: same rays as `Level._ray_len`, but against a per-tick cache of
  `blocks_sight` (packed byte grid) and written into packed arrays + one `ArrayMesh` surface
  instead of ~2000 `ImmediateMesh` calls. ~4x cheaper per tick. Visual result identical.
- **Off-screen characters** skip the bounce/blink animation (~30 node writes each) and catch
  up when a camera sees them again (frustum test with a 1.2 m margin).
- **Shared shaders**: one `Shader` per distinct source, kept across level loads (a new Shader
  object per material per load meant new pipelines to compile on every heist load).
- **Shader warm-up**: materials that first appear mid-heist (first-person mittens, smoke puffs,
  cuffs, hold rings, pings) are drawn once, a few pixels big, in front of the camera right after
  a level loads (behind the briefing card). Removed a 40 ms hitch on the first smoke (Vulkan)
  and a 50 ms hitch on the first first-person frame (OpenGL).
- **Shader baker** enabled in `export_presets.cfg`: the exe ships with the Vulkan shaders
  precompiled, so the very first launch does not compile them. It needs a GPU at export time,
  so the packaging scripts no longer pass `--headless`.
- **Sim-tick interpolation** for the last things that stepped at 60 Hz: thrown items in flight
  and security-camera heads now interpolate between ticks like the actors and guards already
  did (`Engine.get_physics_interpolation_fraction()`), so 144/165/180/240 Hz displays see smooth
  motion. Godot's own physics interpolation stays off: nothing moves in `_physics_process`; the
  sim is deterministic lockstep and only the render side interpolates.
- **Compatibility renderer fixes**: the shadowed ceiling lamps used dual-paraboloid omni
  shadows, which OpenGL cannot draw (an error every frame for every lamp: ~4700 errors per
  run and 50-70 fps); they use cube shadows there now. Volumetric fog is only requested on
  Forward+.

Already in place and kept: Godot 4.4+ ubershaders + background pipeline compilation, the
on-disk pipeline cache (`rendering_device/pipeline_cache/enable`) and shader cache (both on by
default), MultiMesh floors / carpets / walls / ceiling panels, a staggered minimap / HUD.

## Dealt jobs (scripts/levelgen.gd)

The generated maps are much bigger than the hand-made heists (Legend ~90x34 tiles, ~3000 render
instances, ~150 lights counting the small prop lights, 5-6 guards, 3-4 cameras). Bench them with

```
godot --path . --resolution 1920x1080 --script res://tests/playtest/bench.gd -- --no-save gen=0,1,2,3 [crew=1..4] [seed=777] [quality=2]
```

(`crew=` sets the crew size, default 4, each with the max echoes it gets). Every row now also
reports **script**: the CPU time of the frame's `_process` work (game, heist, HUD, minimap)
between two probe nodes, which is far less sensitive to other programs on the machine than the
frame-time lows. `perf_gen.gd gen=N` ablates systems on a dealt job (HUD, sim, shadows, fog,
lights) and times the pieces of `Heist3D.update`.

### Where the frame went (Legend, crew of 4, 12 echoes, before)

GPU was not the problem (3D viewport 2.4-3.5 ms at High). The main thread was:

| piece | cost before |
|---|---|
| 3D vision cones (`_update_fans`): ~10 cones x 25 rays, 6 px ray steps over the whole range | **1.5-2.5 ms on every sim tick** (every 3rd frame at 180 Hz: the 1% lows) |
| the tablet's 2D cones (`Level._draw_cone`), same ray march, uncached `blocks_sight` | ~1-2 ms on every tablet refresh (6 Hz) |
| `game.sim_tick` (sim, not touched) | 0.8-1.3 ms per tick |
| characters (16 bodies: bounce/blink animation, labels) | 0.55-0.75 ms/frame |
| items / guards / co-op props / briefing fog-of-war | 0.15-0.2 / 0.15-0.27 / 0.12 / 0.12 ms |
| level load: the first frame after `Heist3D.build` | **100-150 ms** (Casing 40-70 ms), even with the level hidden: deferred engine work (primitive meshes, material shaders, ~3000 instances, freeing the old level) |

### What changed (render side only: the sim, world_hash and determinism are untouched)

- **Vision cones**: each cone is rebuilt at most once per sim tick and **only while a camera can
  see it** (sphere of its range vs the view frustums); off-screen cones are left out of the mesh
  and rebuilt from the current tick the moment they come into view. The rays walk the grid cell
  by cell (DDA) and return the same 6 px sample `Level._ray_len` would (checked on 80 000 random
  rays over all tiers: 4 differ by one 6 px step, on exact cell-boundary hits). Typical tick cost
  on Legend: ~1.5-2.5 ms -> ~0.1-0.4 ms.
- **Tablet cones**: `Level.ray_override` = `Heist3D.sight_ray` (the same cached DDA). Also covers
  the bought-intel cones (`fog.gd`).
- **Animation level of detail**: bodies (and guards) more than 14 m / 26 m from every camera are
  animated every 2nd / 3rd frame (still >= 60 Hz at 180 fps, staggered, catching up on the
  skipped time, so the motion is the same); guards are not animated at all while neither they nor
  their flashlight's reach can be on screen. The briefing overview (everything far away) gains most.
- **No per-frame churn**: a crew member's visibility, alert label and name tag are only written
  when they change (a visibility write walks ~30 child meshes); item nodes cached; the briefing
  fog-of-war pass is skipped once everything is restored.
- **Level-load hitch: hidden.** `scripts/load_curtain.gd`: `game.load_level` puts a dark
  "CASING THE JOINT..." curtain on screen *before* the build (`RenderingServer.force_draw`), keeps
  it opaque for the build and the 4 frames after it (the 100-150 ms deferred-work frame and the
  first draws), then fades it out over 0.3 s onto the briefing overview. Before: a frozen menu /
  briefing frame, then a 95-150 ms stutter in the animated overview. After: a static curtain
  while it loads, then a smooth fade. Not in tests / headless (`test_mode`).

### Light and shadow budget (what the frame budget above relies on)

Keep to these when changing the look (`scripts/heist3d.gd`):

| what | budget |
|---|---|
| ceiling lamps (`MAX_LAMPS`) | <= 56 omni, unshadowed, range 6.5 m; big maps space the grid out to stay under it |
| shadowed ceiling lamps (`KEY_SHADOWS`) | 5 (dual-paraboloid; cube on Compatibility), atlas 2048, `SOFT_LOW` |
| guard flashlights | 1 shadowed spot per guard (Legend: up to 6). They move every frame, so each re-renders its shadow every frame: **the most expensive lights; do not add more shadowed movers** |
| security cameras | 1 unshadowed spot each |
| small prop / device lights (sconces <= 10, plinths, exits, screens, lasers, buttons) | unshadowed, range <= 4 m, volumetric-fog energy low or 0; Legend has ~90 of them |
| vision-cone mesh | 1 draw, rebuilt per tick only for on-screen cones |
| level geometry | floors / carpets / walls / ceiling panels are one MultiMesh each (one draw, no per-cell nodes) |

Volumetric fog cost grows with the number of lights inside the fog volume that have
`light_volumetric_fog_energy > 0`: give new small lights 0.

### Before / after (dealt jobs, High preset, crew of 4 + 12 echoes, seed 777)

Main before vs this branch, same bench script, run back to back (`bench_fb` / `bench_fa`). 1% low =
mean of the slowest 1% of frames as FPS; script = frame `_process` CPU (avg / p99).

| tier (map) | avg FPS | 1% low | p99 frame | script avg / p99 |
|---|---|---|---|---|
| Casing (Lumen Institute) | 198.9 -> 186.7 | 99.7 -> 93.4 | 8.66 -> 9.09 ms | 1.38 / 2.49 -> 1.38 / 2.47 ms |
| Pro (Crimson Queen Resort) | 158.6 -> 159.2 | 82.7 -> 85.2 | 10.52 -> 10.54 ms | 1.64 / 3.25 -> 1.42 / 2.78 ms |
| Mastermind (Northbank Freight Yard) | 105.5 -> 133.6 | 58.1 -> 72.6 | 16.08 -> 12.31 ms | 2.73 / 5.52 -> 1.95 / 3.34 ms |
| Legend (Old Mint Reserve) | 120.2 -> 144.0 | 46.7 -> 83.9 | 15.00 -> 11.06 ms | 2.02 / 3.90 -> 1.57 / 2.78 ms |
| all | 145.8 -> 155.9 | 59.9 -> 80.4 | 14.08 -> 11.11 ms | 1.82 / 4.77 -> 1.56 / 2.90 ms |

Crew sizes 1-3 after (`crew=N quick`, all four tiers): 1% lows of 75-95 (solo), 93-120 (duo) and 93-126 (trio) fps,
script p99 1.9-3.6 ms. Earlier interleaved pairs agree on the direction (Legend script 3.11 / 6.12 -> 2.33 / 4.19 ms,
3.38 / 6.49 -> 1.81 / 3.30 ms). `game.sim_tick` is unchanged (0.83-0.85 ms avg).

**Caveat, and the 120 fps target.** All of this was measured while up to ~10 other Godot instances (other
agents' tests and benches) shared the CPU and GPU: the same scenes measured 3D-viewport GPU times of 2.4 ms on a
quiet machine and 8-22 ms during these runs, and single runs varied 2x. The render-side CPU cost that set the
lows on a quiet machine (cone rebuilds every tick, ~3 ms of script spikes) is gone. But the >= 120 fps 1% low
target could not be confirmed under this load: on a quiet machine, re-run
`bench.gd gen=0,1,2,3` and `crew=1..4` to confirm it. What is left per frame is mostly the GPU (3D viewport) and
`game.sim_tick` (the sim, not touched here: determinism).

## Game logic: the sim tick and frame pacing

Goal: 1% lows >= 120 fps at High, 1080p, crew of 4 + 12 echoes. The 60 Hz sim tick lands on
every 2nd-3rd frame at 150-180 fps, so its cost (and whatever else lands on that frame) sets
the tail.

### Where the tick went (headless `perf_sim.gd`, Legend, crew 4 + 12 echoes, before)

`tests/playtest/perf_sim.gd` replays one recorded live loop through `game.sim_tick` and times
each tick (`Level.PROF` takes optional per-section timings). Legend, 1.47 ms per tick:

| piece | ms / tick |
|---|---|
| `Level._detect` (guards + cameras x 16 bodies: gadget checks and 4 px line-of-sight marches for everyone, lasers x bodies) | 0.52 |
| moving the 12 echoes + 4 live bodies (`Actor.apply_move`: 1 px collision sub-steps, 14-candidate corner nudges per blocked step) | 0.39 + 0.14 |
| `Level._update_world` (guards 0.10, devices 0.08, items 0.07, settling props 0.05, plates...) | 0.34 |
| fog reveal (every 6th tick), events, sounds | 0.03 |

In the game (windowed) the same tick measured 1.2 ms avg, 1.5-2.9 ms at the tail. On the
frame with the tick, the vision cones were rebuilt, every body animated, and the HUD's slow
layer (20 Hz, 1-4 ms to record) also landed there now and then: those stacked frames made the
1% lows.

### What changed

The sim (bit-identical, proven below):
- **Per-cell blocking flags** (`Level._bk`, a PackedByteArray built at the end of
  `load_level`: wall / not floor / solid / door / lock). `blocks_actor`, `blocks_item`,
  `blocks_sight` and `_closed` read them instead of the nested grid plus three Dictionaries;
  door and lock open state is still read live.
- **Line of sight** (`_clear_line`): the same 4 px samples, but a sample in the cell that was
  just checked is skipped (same answer).
- **Detection**: a body beyond a watcher's reach (range, + `ahead` for drones, + 2 px) is
  skipped before the gadget / vision checks, which could only say no; the sprint-hearing
  check likewise; lasers are only tested against bodies in the neighbouring cells.
- **Movement**: `Level.sweep_clear` checks the whole move's box once; when it is free the same
  1 px steps run without a check each (and the node position is written once).
  `Level.nudge_hopeless`: flat against a wall, no corner-slide candidate can be free, so the
  14 candidate checks are skipped. `Level.blocks_box` = `blocks_actor(rect_at(p))` without the
  Rect2.
- Devices: the mirror-beam loop key is a Vector4i, not a formatted string.

Frame pacing (render only; nothing is deferred below 100 fps, where every frame ticks):
- `Gfx.busy_frame()`: this frame ran a sim tick. On it, body / guard animation waits a frame
  (it catches up on the time; the stagger counts calm frames), vision cones rebuild on the next
  frame, the HUD fast layer and the gadget HUD skip it (never twice in a row) and the tablet
  waits a frame.
- Cone rebuilds are capped at 3 already-visible cones per frame (the rest keep the previous
  tick's shape a frame or two; a cone that comes into view is always built).
- The HUD slow layer is recorded in two halves (`_slow`, `_slow2`) on different frames, neither
  on a tick frame.

### Before / after

Sim tick, headless (`perf_sim.gd reps=2`, crew 4 + 12 echoes, same inputs; base and this branch
run back to back twice while other agents shared the machine: the better run of each):

| scene | avg ms before -> after | p99 ms before -> after |
|---|---|---|
| H1 Hold the Doors | 0.42 -> 0.33 | 0.70 -> 0.64 |
| H2 Over the Gap | 0.62 -> 0.33 | 1.42 -> 0.62 |
| H3 Eyes Everywhere | 0.50 -> 0.39 | 1.11 -> 0.83 |
| H4 The Harbour Exchange | 0.57 -> 0.42 | 1.04 -> 0.80 |
| Casing (Lumen Gallery) | 0.44 -> 0.35 | 0.76 -> 0.69 |
| Pro (Moonlit Jack Card Club) | 0.47 -> 0.38 | 0.93 -> 0.71 |
| Mastermind (Gull Point Freight Yard) | 1.29 -> 0.63 | 2.36 -> 1.02 |
| Legend (Ironvale Reserve) | 1.48 -> 0.74 | 2.65 -> 1.24 |

In the game (`bench.gd`, `game.sim_tick` avg over ~6500 ticks): hand-made heists 0.68 -> 0.60 ms,
dealt jobs 1.22 -> 0.80 ms.

Bench, High, 1080p, crew 4 + 12 echoes (`bench_eb_before_h/g.txt` from the base commit,
`bench_eb_after_h/g.txt` from this branch, run one after the other):

| scene | avg FPS | 1% low | 0.1% low | p99 frame |
|---|---|---|---|---|
| H1 | 159.4 -> 151.2 | 100.8 -> 106.0 | 53.7 -> 93.0 | 8.52 -> 9.05 ms |
| H2 | 153.6 -> 146.4 | 102.6 -> 99.9 | 78.5 -> 87.6 | 8.90 -> 9.21 ms |
| H3 | 138.2 -> 132.7 | 97.7 -> 97.3 | 66.7 -> 85.9 | 9.20 -> 9.69 ms |
| H4 | 134.5 -> 129.4 | 80.5 -> 91.5 | 40.0 -> 82.2 | 9.81 -> 10.26 ms |
| Hideout (code unchanged: the control) | 181.2 -> 171.1 | 120.1 -> 105.2 | | |
| Casing | 152.9 -> 154.0 | 101.9 -> 100.7 | 89.7 -> 82.4 | 8.96 -> 8.91 ms |
| Pro | 127.9 -> 128.9 | 83.6 -> 84.0 | 70.2 -> 72.2 | 11.01 -> 10.94 ms |
| Mastermind | 118.6 -> 120.6 | 74.9 -> 79.0 | 56.0 -> 63.7 | 11.97 -> 11.35 ms |
| Legend | 113.9 -> 117.8 | 70.8 -> 66.6 * | 60.7 -> 31.1 * | 13.24 -> 12.23 ms |

\* two external 31 / 80 ms stalls in the after run (GPU 5.8 ms, script 1.4 ms on those frames).
The hideout, which this work does not touch, dropped 6% between the runs: the machine was
slower for the second (heat, and other agents' Godot instances started during the runs), so
read the FPS columns with that in mind. The 0.1% lows show the stacked-frame spikes going.
Legend's live first-person segment in a separate pair of quick runs: 1% low 77 -> 104.

**The 120 fps target is not reached, and game logic can't reach it on this GPU.** In live play
the 3D viewport alone takes 6-7.8 ms of GPU time at High (Legend third person 7.8 ms), and the
median frame is 6.5-8.4 ms. Any frame at the GPU's tail is already past 8.33 ms. What is left
on the CPU per frame is ~1.2-1.8 ms of script (`Heist3D.update` ~1.25 ms: characters 0.45,
items 0.16, guards 0.15, co-op props 0.15, devices 0.15, cones 0.1; HUD 0.1-0.3) plus the
engine's render submission (1-3 ms), and on a tick frame the ~0.6-0.8 ms tick. Getting to
120 fps 1% lows needs a GPU budget cut at High (e.g. SSAO / glow / MSAA, see the GPU feature
costs above) or a lower preset.

### Equivalence proof

`tests/sim_hash_test.gd` plays 28 scenarios through the real game: every hand-made heist's
reference plans for crews 1-4, and a dealt job of every tier for crews 1, 2 and 4 with
wandering echoes over all loops. Each tick it hashes `world_hash()` (what peers compare
online) together with the exact float state of every body, guard, item, crate and camera; a
rolling digest is checked every second against `tests/sim_hash_golden.txt`, recorded on the
code before these changes (commit 2b4f741, on top of 38a1350). After the changes: identical
at all 3347 checkpoints. Also unchanged: `run_tests.gd`, the fuzzers, `slack.gd` (its log is
identical), and `net4.ps1` (plain, -Gen, -Gen -Drop, -Late) and `net_exploit.ps1` pass.

```
godot_console --headless --path . -s res://tests/sim_hash_test.gd -- --no-save        # check (~3 min)
godot_console --headless --path . -s res://tests/sim_hash_test.gd -- --no-save write  # re-record: only for an intended sim change
```

## Frame pacing

- Default: **vsync on**, no cap (the display paces; 180 Hz here). Sim at 60 ticks/s, every
  moving thing is interpolated between ticks, so any refresh rate is smooth, including ones
  that are not a multiple of 60.
- Vsync off: a cap at a **whole multiple of the refresh rate** gives even frame pacing and,
  because the GPU queue never fills, lower input latency than running flat out (Reflex's main
  effect, without the SDK). `Gfx.suggested_fps_cap(vsync_on)` returns `2 x refresh` (360 on
  180 Hz) when vsync is off. The settings menu's own FPS cap list sets `Engine.max_fps`.
- Lowest latency without tearing: vsync "Mailbox" where the driver supports it.
- Also possible (project settings, restart): `rendering_device/vsync/frame_queue_size=1`
  trades a little throughput for one frame less latency. Not changed by default.

## Renderer fallback chain (Windows)

1. **Vulkan, Forward+** (default; `rendering_device/driver.windows="vulkan"`).
2. If Vulkan can't initialise: **Direct3D 12, Forward+** (`fallback_to_d3d12=true`). D3D12
   uses the OS runtime (no Agility SDK DLLs next to the exe, so the release stays one file).
3. If neither works: **OpenGL 3.3, Compatibility** (`fallback_to_opengl3=true`), then ANGLE /
   GLES (`gl_compatibility/fallback_to_angle`, `fallback_to_gles`).

Checked here with `--rendering-driver d3d12` and `--rendering-method gl_compatibility`
(`renderer_shots.gd`): both run and look right. D3D12 is within a few % of Vulkan.
Compatibility: no SSAO / volumetric fog / FSR (Godot limits), slightly darker walls, otherwise
the same; 170-290 fps here after the fixes above.

Godot picks the renderer before any script runs, so a choice applies on the next launch.
`project.godot` sets `application/config/project_settings_override="user://engine_override.cfg"`;
`Gfx.set_renderer()` writes only the `[rendering]` method / driver keys into that file (verified
to switch Vulkan -> D3D12 -> OpenGL). The command line (`--rendering-driver`,
`--rendering-method`) still wins over it.

### Crash-safe launch (safe mode)

`Gfx.boot()` runs first thing in `game._ready()` (not in tests, bots, headless or
`--no-save` runs; `--no-safe-mode` skips it too). It keeps a tiny `user://launch_state.cfg`:
`running` is set at start and cleared on a normal quit (`game._exit_tree`); `stable` is set
after 90 s. If the last launch never quit normally **and** crashed in its first 90 s (or crashed
twice in a row later), the game turns on **safe mode**: the Compatibility (OpenGL) renderer via
the override file, plus the LOW preset through the settings autoload (`Gfx.SAFE_SETTINGS` ->
`Settings.set_value`, so it is saved in `user://settings.cfg` and shown in the menu), and it
restarts itself once into OpenGL. The flag lives in its own file because `settings.gd` rewrites
`settings.cfg` whole from its own values (a crash marker there would be dropped or resurrected).
A crash *inside* driver initialisation never reaches script: that case is Godot's own fallback
chain above.

## Upscaling and "frame generation": what is real

Built into Godot 4.8 (`Viewport.Scaling3DMode`): **bilinear, FSR 1.0, FSR 2.2** (Forward+ only),
and **MetalFX spatial / temporal** (macOS / iOS only). The settings menu exposes render scale
(50-100%) + Bilinear / FSR 1.0 / FSR 2.2; `Gfx.upscalers_available()` says which work on the
current renderer (only bilinear on Compatibility). On a GTX 1660 Ti at 1080p, FSR 1.0 at 75% is
the useful speed-up; FSR 2.2 is a quality AA mode (see the costs above).

Not built in, and not faked here:

- **DLSS (Super Resolution / Frame Generation / Ray Reconstruction)**: needs NVIDIA's
  Streamline SDK integrated into the engine's frame loop and swapchain (motion vectors, depth,
  per-frame markers, present hooks). Godot has no such integration and its RenderingDevice
  does not expose the swapchain to a GDExtension, so it would mean maintaining a fork of the
  engine. DLSS needs an RTX GPU (Tensor cores); **frame generation needs RTX 40/50**. This
  laptop's GTX 1660 Ti supports neither. The SDK licence is free for commercial use with
  attribution, but the engineering cost is a custom engine build. Not realistic for this project.
- **AMD FSR 3 / 4 frame generation** (FidelityFX SDK, MIT): runs on any modern GPU, but
  replaces the swapchain (frame interpolation + its own pacing) and needs UI to be rendered
  separately: again an engine fork, not a GDExtension. Community attempts exist but are not
  production-ready on Godot 4.8. Frame generation also adds latency and looks worst at low
  base frame rates, where it would be needed.
- **Intel XeSS**: same story (SDK + engine integration, no Godot support).
- **NVIDIA Reflex**: needs the Reflex SDK markers in the engine loop (via Streamline); not
  available. The practical low-latency options are in *Frame pacing* above: vsync off with a
  cap at a multiple of the refresh rate, or Mailbox vsync, and `frame_queue_size=1`.

If Godot adds any of these upstream, `Gfx.upscalers_available()` is the place to expose them.

## API for the settings menu (`scripts/gfx.gd`, all static)

The graphics settings themselves (AA, render scale + FSR, shadows, SSAO, glow, volumetric fog,
vsync, FPS cap) are applied by `scripts/settings.gd`. Gfx adds what needs engine-start or crash
knowledge:

| call | what |
|---|---|
| `Gfx.current_renderer() -> String` | `"vulkan"`, `"d3d12"`, `"metal"` or `"opengl"` (this session) |
| `Gfx.is_compatibility() -> bool` | OpenGL renderer (no FSR, SSAO, volumetric fog) |
| `Gfx.renderer_choice() -> String` | what the next launch uses: `"auto"`, `"vulkan"`, `"d3d12"`, `"opengl"` |
| `Gfx.set_renderer(name) -> bool` | pick it (`Gfx.RENDERERS`); true = restart needed |
| `Gfx.upscalers_available() -> Array` | settings `upscaler` indices that work: `[0, 1, 2]` or `[0]` |
| `Gfx.suggested_fps_cap(vsync_on) -> int` | 0 with vsync, `2 x refresh` without |
| `Gfx.refresh_rate() -> float` | current monitor refresh rate |
| `Gfx.adapter_info() -> Dictionary` | gpu, vendor, api, driver, renderer, method, cpu, threads, refresh |
| `Gfx.safe_mode_active() -> bool` / `Gfx.safe_mode_reason() -> String` | show a notice in the menu |
| `Gfx.clear_safe_mode() -> bool` | player turns safe mode off; true = restart needed |
| `Gfx.SAFE_SETTINGS` | the settings.gd keys safe mode applies (`preset` 0, `aa` 1 FXAA, `render_scale` 100, `upscaler` 0) |
| `Gfx.boot(tree)` / `Gfx.mark_clean_exit()` | called by game.gd; nothing else needs them |

Recommendation for `settings.gd`'s presets: the shipped look is SubViewport shadow atlas
**2048** with `SOFT_LOW` filtering and SSAO **LOW, half size**. Its HIGH preset maps shadows 3
-> atlas 4096 / `SOFT_MEDIUM` and SSAO 2 -> MEDIUM, which costs more than the original HIGH
look; mapping HIGH to atlas 2048 / `SOFT_LOW` / SSAO LOW keeps HIGH identical to what shipped.

## The heist look (render only)

`scripts/look.gd` + `heist3d.gd` + `cute.gd`. None of it is read by the simulation.

- **Lighting**: ceiling lamps are warm downward SpotLight3Ds (pools of light, a dark coffered
  ceiling between them; 5 cast soft shadows). Moonlight comes in through up to 6 windows on the
  outer walls (cool spot + a procedural blinds projector, light shafts in the volumetric fog).
  Alarm: the lamps stutter, drop to a red-tinted emergency glow and 2-6 ceiling beacons spin
  (two red spots each, hidden when calm). Police on the way: red / blue through the blinds.
  "Reduce flashing" turns the stutter into a fade and slows the beacons.
- **Materials**: procedural PBR with derivative bump mapping (no textures): veined polished
  marble, worn planks, lacquered parquet, wool carpet; raised wood panelling, damask paper, brass
  rail; industrial block + sheet metal for the docks; grime / roughness variation. Characters:
  knitted sweater / beanie relief, felt mittens with fabric sheen, wrap ("subsurface") diffuse.
  Lasers: additive core + halo with flicker and drifting motes.
- **Post**: AgX, a 17^3 colour-grading LUT per building theme and per state (calm / police /
  alarm), cheap depth fog everywhere, soft bloom, a vignette + optional film grain layer
  (Settings > Camera > Film grain).
- **Presets** (`settings.gd`): new keys `reflections` (Off / reflection probes / + SSR:
  Low 0, Medium 1, High 1, Ultra 2) and `gi` (Off / SSIL / SSIL + SDFGI: Ultra only).
  Forward+ only; disabled in Compatibility / safe mode.
- **GPU cost** at 1080p (`tests/playtest/gfx_ablate.gd`, alternating on/off, H4 / dealt
  Mastermind job): procedural surfaces ~0.4 ms, post layer ~0.2 ms, windows ~0.1-0.2 ms,
  probes ~0, PCSS soft lamp shadows ~0. Review shots: `tests/playtest/gfx_shots.gd`.

## Look + density pass (High, 1080p, crew of 4 + 12 echoes)

Measured on a quiet machine (no other Godot instance), base = `38a1350`'s scripts checked out in
the same worktree and benched back to back (`bench_final_base_h` / `bench_final_after_h`;
dealt jobs `bench_base_gen` / `bench_final_after_gen`, seed 777). GPU = 3D viewport, live first person.

| scene | avg FPS before -> after | 1% low before -> after | GPU live FP before -> after |
|---|---|---|---|
| H1 Hold the Doors | 156.9 -> 204.8 | 105.9 -> 129.2 | 6.07 -> 4.35 ms |
| H2 Over the Gap | 152.3 -> 197.6 | 94.3 -> 116.0 | 5.83 -> 4.26 ms |
| H3 Eyes Everywhere | 136.5 -> 170.9 | 87.7 -> 89.7 | 5.87 -> 4.25 ms |
| H4 The Harbour Exchange | 133.4 -> 160.2 | 93.9 -> 97.6 | 5.77 -> 4.29 ms |
| Casing (dealt) | 158.5 -> 203.8 | 102.5 -> 121.4 | 5.87 -> 4.40 ms |
| Pro (dealt) | 132.8 -> 152.3 | 90.9 -> 82.0 | 5.78 -> 4.37 ms |
| Mastermind (dealt) | 123.2 -> 141.4 | 80.7 -> 83.2 | 6.48 -> 5.01 ms |
| Legend (dealt) | 115.4 -> 134.6 | 63.0 -> 76.9 | 5.97 -> 4.08 ms |

The dealt jobs now carry ~70% more set dressing (wall props) than before and are still faster.
Single runs still vary by ~10-15% in the lows (an interleaved H4-only A/B, `bench_ab_*`, agrees on the
direction: GPU 5.8 -> 4.3 ms, lows 102 -> 126).

What changed (render only; sim, solver and determinism untouched):

- **SSAO moved to Ultra** (High preset `ssao` 1 -> 0). With MSAA it costs ~1.5 ms at 1080p (normal
  buffer + resolves); a quality-tier switch (Very Low) saved nothing. Its contact shading is replaced
  by a **floor contact-shadow map**: one texel per map cell (1 = wall / furniture), bilinear-filtered
  in the floor shader, darkening the floor at every wall and furniture foot (1 texture fetch).
- **Defaults = the High preset**: the schema defaults were shadows 3 / SSAO 2 (4096 atlas, SSAO
  Medium) while the menu said "High"; a fresh install and every bench ran that. A config that names a
  preset now gets that preset's current values on load, so re-tuned presets reach existing players.
- **Bicubic glow upscale** only with the High+ shadow tier (Ultra): ~0.3 ms.
- **Procedural shader LOD**: marble veins, carpet fibres and wood fine grain are skipped (not just
  faded) once a pixel covers more than ~3-5 cm; a few fbm calls became single noise octaves.
- **Ceiling lamps**: spot range 8 -> 7 m (light-culling cost), energy 8 -> 9.
- **Wall props cast no shadows** (own batch): every shadowed lamp and moving flashlight re-drew them.
- **Briefing overview**: no shadow maps while looking down at the whole map.

Not reached: the >= 120 fps 1% low on every tier. What is left on the slow frames is CPU, not GPU
(GPU is 4-5 ms everywhere): `perf_gen.gd gen=3` shows lows of ~92 live, ~110 with the sim paused and
~175 with the sim paused and `game._process` off. The 60 Hz `game.sim_tick` (1.2-1.4 ms, up to
2-3 ms) lands on every 3rd frame at 180 fps; `heist.update` is ~1 ms/frame. "physics" in the bench
is that sim tick (the per-second max): there are no Godot physics bodies in a heist. Next levers:
the sim (deterministic, needs care) and spreading `heist.update` / HUD work.

### Brightness (render only)

Ambient 0.42 -> 0.72, exposure 1.15 -> 1.3, ceiling albedo x1.5, depth fog fades to blue-grey
haze instead of black, grade contrast 1.06-1.08 -> 1.02-1.04, casino walls / floor / ceiling lifted.
Alarm / police still drop the lamps and add the red / blue beacons. Review shots:
`gfx_shots.gd only=themes` (one dealt job per building theme).

## Graphics pass 2: scanned surfaces, cheaper lighting (High, H4, `gpu_cost.gd`, 1080p)

3D-viewport GPU time over the six fly-path spots: **4.34 ms before -> 3.67 ms after** (other
Godot instances were sharing the GPU; single runs vary +-0.3 ms, a contended run hit 6.1 ms).

| piece | before | after | change |
|---|---|---|---|
| ceiling lamps (46 spots) | 0.69 | 0.25 | range 7 -> 5.2 m (the pool edge), wider cone, stronger |
| omni lights | 0.26 | 0.06 | the 60 m alarm / police omni became an ambient-colour wash; 16 -> 10 decor lights |
| volumetric fog (High) | 0.25 | 0.15 | 64^3 -> 48^3 froxels at High (Ultra keeps 128^3) |
| glow | 0.72 | 0.75 | level 5 dropped (level 4 at 0.3), threshold 0.95 -> 1.15 (emissives only) |
| surface shaders | 0.31 | 0.32 | now CC0 PBR scans (docs/ASSETS.md) instead of fbm noise: same cost, far richer |
| window projector lights | 0.15 | ~0 | range 8.5 -> 6.5 m |

`gpu_cost.gd` now skips features the preset has off (its toggles used to leave SSAO switched
on for every later measurement) and takes `reps=N`. Still the largest High items: glow
(~0.75 ms), MSAA 4x (~0.3 ms; 2x would save ~0.13), the post layer (~0.15 ms).
