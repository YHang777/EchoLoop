# Third-party assets

Everything here is **CC0 1.0** (public domain dedication): free for commercial use, no
attribution required (credited anyway). Only image data was copied into the repo (1K JPG
albedo / OpenGL normal / roughness maps); nothing else from the downloads ships.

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
