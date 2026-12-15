# Microsoft Store assets: Echo Loop

All PNG, sRGB, opaque, rendered natively at the listed size by Godot (no upscaling).
Regenerate from the project folder (needs a GPU, not `--headless`):

```
godot --path . --script res://tools/store_art/screens.gd -- --no-save   # screenshots/
godot --path . --script res://tools/store_art/key_art.gd -- --no-save   # logos/, hero/, xbox/
godot --path . --script res://tools/store_art/tiles.gd   -- --no-save   # tiles/
```

`key_art.gd` takes asset names (e.g. `hero/superhero_3840x2160`) and `--out DIR`; `screens.gd` takes
shot names (`crew tablet wheel lockpick guard chase wardrobe payout`) and `--out DIR`.

## Partner Center → Store listing → Store logos / images

| File | Size | Partner Center field |
|---|---|---|
| `logos/poster_720x1080.png` | 720x1080 | 9:16 Poster art (required for Xbox; shown on Windows too) |
| `logos/poster_1440x2160.png` | 1440x2160 | 9:16 Poster art (recommended size) |
| `logos/boxart_1080x1080.png` | 1080x1080 | 1:1 Box art |
| `logos/boxart_2160x2160.png` | 2160x2160 | 1:1 Box art (recommended size) |
| `tiles/app_tile_300x300.png` | 300x300 | 1:1 App tile icon (300x300) |
| `tiles/app_tile_150x150.png` | 150x150 | 1:1 App tile icon (150x150) |
| `tiles/app_tile_71x71.png` | 71x71 | 1:1 App tile icon (71x71) |
| `hero/superhero_1920x1080.png` | 1920x1080 | 16:9 Super hero art (no title or text; quiet left/bottom for the Store overlay) |
| `hero/superhero_3840x2160.png` | 3840x2160 | 16:9 Super hero art (recommended size) |

## Partner Center → Store listing → Screenshots (Desktop)

1920x1080, in this order (captions are optional; suggestions given):

| File | Suggested caption |
|---|---|
| `screenshots/01_crew.png` | Every loop, your last run plays back as an echo. |
| `screenshots/02_tablet.png` | Scout once: the tablet keeps the map between loops. |
| `screenshots/03_wheel.png` | Two spokes, one wheel: team up with your own echo. |
| `screenshots/04_lockpick.png` | Crack the safe while a crewmate spots from the terminal. |
| `screenshots/05_guard.png` | Smart guards hear a noise and come to look. |
| `screenshots/06_chase.png` | Grab the loot, then beat the police to the exit. |
| `screenshots/07_wardrobe.png` | Dress the crew in the hideout. Your echoes wear it too. |
| `screenshots/08_payout.png` | Split the take, build Rep, keep the Heat down. |

## Xbox (optional; used if the product is offered on Xbox / Game Pass surfaces)

| File | Size | Partner Center field |
|---|---|---|
| `xbox/branded_keyart_584x800.png` | 584x800 | Xbox Branded key art (title within the top 3/4) |
| `xbox/titled_hero_1920x1080.png` | 1920x1080 | Xbox Titled hero art (title within the top 3/4) |
| `xbox/promo_square_1080x1080.png` | 1080x1080 | Xbox Featured promotional square art (no title) |

## Notes

- No lobby screen is included, so no IP address appears in any image.
- The key art uses the intro's night city (Port Veyra, Aurum's tower) with all 3D lettering hidden;
  the only text is the 2D title "ECHO LOOP" and the line "CO-OP HEISTS WITH YOUR PAST SELF".
- Screenshots show the real HUD; the first-loop controls bar and the event feed are hidden.
