# Third-party assets

Every third-party art asset in the game, where it came from and its licence. Only **CC0 /
public-domain** assets are allowed (the game is sold; no attribution-only, non-commercial or
"personal use" licences). CC0 needs no attribution, but we credit the authors anyway: when a
credits screen is added, list the sources below under "Art assets".

## How they are used

* Models live in `assets/models/<source>/<name>/` exactly as downloaded (1k glTF + `.bin` +
  JPG maps); nothing is run from them. `scripts/props/prop_models.gd` loads, flattens,
  simplifies (meshoptimizer via `ImporterMesh.generate_lods`, per-use triangle budget),
  normalises (centred, on the floor, sized in metres) and re-tints them to the palette;
  `PropMesh.model()` merges them into the procedural props so they batch like the rest.
* Surface scans live in `assets/textures/<source>/`. The ambientCG ones were reduced to
  512 px: a greyscale "detail" map (colour removed, mean ~0.8, so the prop's vertex colour
  stays the colour) and the GL normal map. `PropMesh.SCANS` maps them onto the shared
  material slots (wood, rough_wood, fabric, leather, marble, brushed, metal), triplanar.

## Poly Haven (polyhaven.com) — CC0 1.0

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

## ambientCG (ambientcg.com) — CC0 1.0

Licence: https://docs.ambientcg.com/license/ (CC0, no attribution required). 1K-JPG
downloads; only the Color and NormalGL maps were used, converted as described above.

| Material | Files | Slot |
|---|---|---|
| [Wood 094](https://ambientcg.com/view?id=Wood094) | `assets/textures/ambientcg/wood_detail.jpg`, `wood_normal.jpg` | `wood` |
| [Wood 097](https://ambientcg.com/view?id=Wood097) | `.../rough_wood_detail.jpg`, `rough_wood_normal.jpg` | `rough_wood` |
| [Fabric 030](https://ambientcg.com/view?id=Fabric030) | `.../fabric_detail.jpg`, `fabric_normal.jpg` | `fabric` |
| [Leather 037](https://ambientcg.com/view?id=Leather037) | `.../leather_detail.jpg`, `leather_normal.jpg` | `leather` |
| [Marble 012](https://ambientcg.com/view?id=Marble012) | `.../marble_detail.jpg`, `marble_normal.jpg` | `marble` |
| [Metal 009](https://ambientcg.com/view?id=Metal009) | `.../brushed_detail.jpg`, `brushed_normal.jpg` | `brushed` |
| [Metal 051 A](https://ambientcg.com/view?id=Metal051A) | `.../metal_detail.jpg`, `metal_normal.jpg` | `metal` |

## Adding more

Use only Poly Haven, ambientCG, Kenney or Quaternius (all CC0). Prefer Poly Haven for props
so the scanned look stays one family; keep 1k maps; add a row here in the same commit.
