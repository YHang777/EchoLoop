# Third-party assets

Everything here is **CC0 1.0** (public domain dedication): free for commercial use, no
attribution required (credited anyway). Only image data was copied into the repo (1K JPG
albedo / OpenGL normal / roughness maps); nothing else from the downloads ships.
The one exception is the UI fonts, which are SIL OFL 1.1 (see Fonts below).

## Architecture surfaces (`assets/textures/`, used by `scripts/heist3d.gd` via `Look.TEX_SETS`)

The surface shaders sample these in world space and tint them with each building theme's
palette (bank / museum / casino / docks), so they read as one coherent set.

| Set id | Asset | Source / URL | Author(s) | Licence | Used for |
|---|---|---|---|---|---|
| marble | Marble 021 | https://ambientcg.com/view?id=Marble021 | ambientCG | CC0 | bank / casino marble checker (light + dark tiles from one slab) |
| parquet | Herringbone Parquet | https://polyhaven.com/a/herringbone_parquet | Jenelle van Heerden, Sergej Majboroda | CC0 | museum floors |
| planks | Dark Wooden Planks | https://polyhaven.com/a/dark_wooden_planks | Amal Kumar | CC0 | docks plank floors |
| concrete | Concrete Floor Worn 001 | https://polyhaven.com/a/concrete_floor_worn_001 | Dimitrios Savva, Rico Cilliers | CC0 | docks open floors |
| carpet | Dirty Carpet | https://polyhaven.com/a/dirty_carpet | Rohit Seervi | CC0 | carpet pile (bank / museum / casino) |
| damask | Floral Jacquard | https://polyhaven.com/a/floral_jacquard | colormass, Rico Cilliers | CC0 | damask wallpaper |
| wood | Dark Wood | https://polyhaven.com/a/dark_wood | Dario Barresi, Dimitrios Savva, Rico Cilliers | CC0 | wainscot panelling |
| block | Concrete Block Wall | https://polyhaven.com/a/concrete_block_wall | Charlotte Baglioni | CC0 | docks lower walls |
| corrugated | Corrugated Iron 02 | https://polyhaven.com/a/corrugated_iron_02 | Jenelle van Heerden, Sergej Majboroda | CC0 | docks upper walls and deck ceiling |
| plaster | Plastered Wall 04 | https://polyhaven.com/a/plastered_wall_04 | Rob Tuytel | CC0 | plaster coffered ceilings |
| plate | Metal Plate | https://polyhaven.com/a/metal_plate | Rob Tuytel | CC0 | strongroom (vault) tread-plate floor |

Licences: https://polyhaven.com/license , https://docs.ambientcg.com/license/ (both CC0).
Imported as VRAM-compressed with mipmaps (normal maps as BC5); about 23 MB on disk.

## Props and items (`assets/models/`, `assets/textures/props/`)

### How they are used

* Models live in `assets/models/<source>/<name>/` exactly as downloaded (1k glTF + `.bin` +
  JPG maps); nothing is run from them. `scripts/props/prop_models.gd` loads, flattens,
  simplifies (meshoptimizer via `ImporterMesh.generate_lods`, per-use triangle budget),
  normalises (centred, on the floor, sized in metres) and re-tints them to the palette;
  `PropMesh.model()` merges them into the procedural props so they batch like the rest.
* Prop surface maps live in `assets/textures/props/`, derived from the scans below. They were reduced to
  512 px: a greyscale "detail" map (colour removed, mean ~0.8, so the prop's vertex colour
  stays the colour) and the GL normal map. `PropMesh.SCANS` maps them onto the shared
  material slots (wood, rough_wood, fabric, leather, marble, brushed, metal, concrete, paint), triplanar.

### Poly Haven (polyhaven.com) — CC0 1.0

Licence: https://polyhaven.com/license (CC0, no attribution required). 1k glTF downloads.

| Asset | Author(s) | Files | Used for |
|---|---|---|---|
| [Marble Bust 01](https://polyhaven.com/a/marble_bust_01) | Rico Cilliers | `assets/models/polyhaven/marble_bust_01/` | museum vitrine + plinth exhibit |
| [Antique Ceramic Vase 01](https://polyhaven.com/a/antique_ceramic_vase_01) | James Ray Cock | `.../antique_ceramic_vase_01/` | museum vitrine, curio cabinet |
| [Brass Vase 03](https://polyhaven.com/a/brass_vase_03) | Rico Cilliers | `.../brass_vase_03/` | curio cabinet |
| [Carved Wooden Elephant](https://polyhaven.com/a/carved_wooden_elephant) | Greg Zaal | `.../carved_wooden_elephant/` | plinth exhibit, curio cabinet |
| [Bronze Whale Statue](https://polyhaven.com/a/bronze_whale_statue) | Tina | `.../bronze_whale_statue/` | plinth exhibit |
| [Fancy Picture Frame 01](https://polyhaven.com/a/fancy_picture_frame_01) | Rob Tuytel, Rico Cilliers | `.../fancy_picture_frame_01/` | museum paintings |
| [Wall Clock](https://polyhaven.com/a/wall_clock) | PierreB3D | `.../wall_clock/` | wall clock |
| [Fire Alarm](https://polyhaven.com/a/fire_alarm) | Slinc | `.../fire_alarm/` | call point by the extinguishers |
| [Wet Floor Sign 01](https://polyhaven.com/a/WetFloorSign_01) | Fran Calvente | `.../WetFloorSign_01/` | by the water coolers |
| [Potted Plant 04](https://polyhaven.com/a/potted_plant_04) | James Ray Cock | `.../potted_plant_04/` | desk plants |
| [Sofa 01](https://polyhaven.com/a/Sofa_01) | Kirill Sannikov | `.../Sofa_01/` | museum gallery settee |
| [Barrel 01](https://polyhaven.com/a/Barrel_01) | Jorge Camacho | `.../Barrel_01/` | docks drums |
| [Barrel 02](https://polyhaven.com/a/Barrel_02) | Jorge Camacho | `.../Barrel_02/` | docks plastic barrels |
| [Barrel 03](https://polyhaven.com/a/barrel_03) | Serhii Khromov | `.../barrel_03/` | docks drums |
| [Wooden Crate 01](https://polyhaven.com/a/wooden_crate_01) | James Ray Cock | `.../wooden_crate_01/` | crate stacks |
| [Wooden Crate 02](https://polyhaven.com/a/wooden_crate_02) | James Ray Cock, Jurita Burger | `.../wooden_crate_02/` | crate stacks |
| [Plastic Crate 02](https://polyhaven.com/a/plastic_crate_02) | Fabi_G | `.../plastic_crate_02/` | crate stacks |
| [Cement Bag](https://polyhaven.com/a/cement_bag) | PierreB3D | `.../cement_bag/` | pallet loads |
| [Propane Tank](https://polyhaven.com/a/propane_tank) | Slinc | `.../propane_tank/` | gas cylinder racks |

### ambientCG (ambientcg.com) — CC0 1.0

Licence: https://docs.ambientcg.com/license/ (CC0, no attribution required). 1K-JPG
downloads; only the Color and NormalGL maps were used, converted as described above.

| Material | Files | Slot |
|---|---|---|
| [Wood 094](https://ambientcg.com/view?id=Wood094) | `assets/textures/props/wood_detail.jpg`, `wood_normal.jpg` | `wood` |
| [Wood 097](https://ambientcg.com/view?id=Wood097) | `.../rough_wood_detail.jpg`, `rough_wood_normal.jpg` | `rough_wood` |
| [Fabric 030](https://ambientcg.com/view?id=Fabric030) | `.../fabric_detail.jpg`, `fabric_normal.jpg` | `fabric` |
| [Leather 037](https://ambientcg.com/view?id=Leather037) | `.../leather_detail.jpg`, `leather_normal.jpg` | `leather` |
| [Marble 012](https://ambientcg.com/view?id=Marble012) | `.../marble_detail.jpg`, `marble_normal.jpg` | `marble` |
| [Metal 009](https://ambientcg.com/view?id=Metal009) | `.../brushed_detail.jpg`, `brushed_normal.jpg` | `brushed` |
| [Metal 051 A](https://ambientcg.com/view?id=Metal051A) | `.../metal_detail.jpg`, `metal_normal.jpg` | `metal` |

Two more slots reuse architecture scans listed above (Poly Haven, CC0): `concrete` from
Concrete Floor Worn 001 (`assets/textures/props/concrete_*.jpg`) and `paint` from Plastered
Wall 04 (`assets/textures/props/paint_*.jpg`), so props and rooms share the same surfaces.

## Audio (`assets/audio/`)

**No third-party audio ships as-is.** Every sound effect and ambience bed is original, rendered
offline from code in `tools/audio/` (numpy / scipy synthesis, Ogg Vorbis via ffmpeg) and owned
by the project; see docs/AUDIO.md. Rebuild with `python tools/audio/build.py`. The music is the
project's own composition, written note by note in `tools/audio/cues.py`, `interactive.py` and
`trailer_score.py` (the story intro and the trailer included), and played on recorded CC0
instrument samples (below) through `tools/audio/sampler.py`; the musical effects (interface,
keypads, alarm, the intro's hits; `tools/audio/sfx_rec.py`) use the same samples. Only the
rendered mixes ship. The samples are not committed: `python tools/audio/fetch_samples.py` fetches
the two Versilian sets (only the files the band uses, at the pinned commits) into the git-ignored
`tools/audio/samples/`; the piano archive is extracted by hand (row below).

Sound pass 2 (2026-12-29: guard voice barks, guard / paw / crew-gait footsteps, the far-off
ambience one-shots and the city-night bed, loot sparkle and ka-ching, gadget and echo sounds;
`tools/audio/sound_pass2.py`, 120 files in `sfx/` and `amb/amb_city.ogg`) is synthesised from
code too, reusing `tools/audio/sfx.py`'s voice and footstep models. **Nothing was downloaded for
it**, so it adds no rows below. The Night Cat's voice and the Laser Pointer's click (11 more files, 2026-12) are
synthesised the same way: no downloads, no rows.

| Source considered | Licence | Outcome |
|---|---|---|
| FreePats "Upright Piano KW" (Kawai upright, recorded 2017 by Gonzalo and Roberto, version 2022-02-21), https://freepats.zenvoid.org/Piano/acoustic-grand-piano.html#UprightKW, archive `UprightPianoKW-SFZ+FLAC-20220221.7z` (downloaded 2026-12-24) | CC0 1.0 (cc0.txt in the archive) | Used to render `music/title.ogg`, the piano parts of the other cues the emote wheel's `sfx/emote_*.ogg` (`tools/audio/emote_sfx.py`) and the newer features' small sounds (`tools/audio/feature_sfx.py`: trophies, hats, pings, the ready mat, results, the loop choice, the guide) via `tools/audio/sampler.py`. The samples are not committed: extract the archive to `tools/audio/samples/UprightPianoKW/` (git-ignored) to rebuild. The YDP and Salamander grands on the same page are CC BY 3.0 and were not used. |
| Versilian Studios Chamber Orchestra 2, Community Edition ("VSCO 2 CE"), recorded by Sam Gossner and Simon Dalzell, sample cutting by Elan Hickler / Soundemote, https://github.com/sgossner/VSCO-2-CE (branch `SFZ`, commit `6dd651d55dde97fd4028699be9d4481f26917891`). Not an archive: 30 of its .sfz files and the 1,082 WAVs they name, fetched one by one from raw.githubusercontent.com (downloaded 2026-12-24) | CC0 1.0 (LICENSE in the repository; GitHub reports `CC0-1.0`) | Used for every cue but the title: solo double bass (pizzicato, spiccato), violin / viola / cello sections (pizzicato, quiet vibrato sustain, tremolo, spiccato), bassoon, clarinet, flute (sustain and staccato), oboe, French horn (sustain, staccato), tuba, harp, glockenspiel, marimba, xylophone, timpani (hits, rolls) and its orchestral percussion kit (`GM-StylePerc.sfz`: concert bass drum, snare, cymbals, tambourine, congas, claves, triangle, sleigh bells). Copied to `tools/audio/samples/VSCO2CE/` (git-ignored). Its trumpets and trombones were not used. |
| Versilian Community Sample Library ("VCSL"), Versilian Studios / Sam Gossner, https://github.com/sgossner/VCSL (commit `c1ea7bcc3c7309650ab0da9d15c9cd1fbc4a4c7e`). Not an archive: 79 WAVs fetched one by one (downloaded 2026-12-24); VCSL ships no .sfz in its tree, so `tools/audio/sfz/VCSL-*.sfz` (written for this project) map them | CC0 1.0 (LICENSE in the repository: "This collection is under a Creative Commons 0 license") | Used for the soft-mallet vibraphone, hi-hat, small shaker, woodblock and bongos. Copied to `tools/audio/samples/VCSL/` (git-ignored). |
| Kenney.nl audio packs (Impact Sounds, Interface Sounds, Casino Audio), https://kenney.nl/assets/category:Audio | CC0 | Not used: the download sits behind a JavaScript donation dialog that refuses scripted requests (2026-12), so per policy it was skipped. Nothing was downloaded. |

## Fonts (`assets/fonts/`, used by `scripts/gfx.gd`)

The UI fonts ship with the game (no system fonts), so the type looks the same on Windows,
Linux and Steam Deck. Both are **SIL Open Font License 1.1**: free for commercial use,
bundling and embedding; the licence travels with the files (`*-OFL.txt`). Only the weights
listed were copied from the downloads; nothing else from them ships.

| Font | Files | Source / URL | Licence | Used for |
|---|---|---|---|---|
| Inter 4.1 (Rasmus Andersson, The Inter Project Authors) | `Inter-Regular.ttf`, `Inter-SemiBold.ttf`, `Inter-Bold.ttf`, `Inter-OFL.txt` | https://github.com/rsms/inter/releases/tag/v4.1 (`Inter-4.1.zip`, `extras/ttf/`) | SIL OFL 1.1 | body text, UI labels, keycaps, small caps eyebrows (`Gfx.font()`, `bold()`, `caps()`) |
| Barlow Condensed 1.4 (Jeremy Tribby, The Barlow Project Authors) | `BarlowCondensed-SemiBold.ttf`, `BarlowCondensed-Bold.ttf`, `BarlowCondensed-OFL.txt` | https://github.com/google/fonts/tree/main/ofl/barlowcondensed | SIL OFL 1.1 | headings, display titles, the wordmark and big figures (`Gfx.heading()`, `display()`) |

Tabular figures (`tnum`) are switched on for every face, so clocks, money and counters
don't change width as they count.

The three Inter files are changed in one place (2026-12-26, with fontTools): Inter's `tnum`
lookup also swaps the hyphen for a figure-wide one (`hyphen.tf`), so with `tnum` on, every
word hyphen showed as a spaced dash ("Anti - aliasing", "Hand - built"). The `hyphen` entry
is removed from that one substitution (GSUB single substitution used only by `tnum`);
nothing else in the files changed. (The OFL allows changed versions; Inter has no Reserved
Font Name.) Redo this if the files are ever replaced by a newer Inter.

## Adding more

Use only Poly Haven, ambientCG, Kenney or Quaternius (all CC0). Prefer Poly Haven for props
so the scanned look stays one family; keep 1k maps; add a row here in the same commit.

## Online in the browser (docs/WEB_ONLINE.md)

No third-party code was added. WebRTC is the Godot engine's own (built into the web export
templates, MIT, same licence as the engine). The signalling server (`tools/signal/`) is written
for this project and uses no packages; `npx wrangler` (Cloudflare's CLI, MIT / Apache-2.0) is
only run by the owner to deploy it and is not part of the repo.

### webrtc-native GDExtension (desktop WebRTC, `addons/webrtc_native/`)

Desktop Godot has no built-in WebRTC; this official Godot extension adds it, so the desktop
game can join the browser's room codes (cross-play, docs/WEB_ONLINE.md).

| What | Files | Source / URL | Licence |
|---|---|---|---|
| godotengine/webrtc-native 1.2.2-stable (Godot Engine contributors) | `lib/libwebrtc_native.windows.template_{debug,release}.x86_64.dll` (4.05 MB + 4.06 MB), `webrtc_native.gdextension` (trimmed to Windows x86_64), `LICENSE.*` | https://github.com/godotengine/webrtc-native/releases/tag/1.2.2-stable (`godot-extension-webrtc_native.zip`, SHA-256 `98e94469…f56e5`, matches the release's digest) | MIT |
| bundled inside the DLLs: libdatachannel, libjuice | | (statically linked by the release) | MPL 2.0 (source: https://github.com/paullouisageneau/libdatachannel , https://github.com/paullouisageneau/libjuice ) |
| usrsctp, libsrtp | | | BSD 3-clause |
| Mbed TLS | | | Apache 2.0 (dual-licensed, Apache chosen) |
| plog | | | MIT |

All allow redistribution in a commercial game; the licence files travel with the DLLs (keep
them in `addons/webrtc_native/` and ship them with the build). MPL 2.0 only asks that the
unmodified libraries' source stays available (the links above). The two Windows DLLs total
about 8 MB, so they are committed (unlike the EOS SDK). Other desktop platforms (Linux /
Steam Deck, macOS): copy their files from the same release zip into `lib/` and add the lines
back to `webrtc_native.gdextension` (the release has them all). `exclude_tags = ["web"]` keeps
it out of the browser export (the browser has WebRTC built in).
