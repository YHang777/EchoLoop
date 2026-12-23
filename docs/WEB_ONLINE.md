# Online co-op in the browser (WebRTC room codes)

The web demo (docs/WEB_DEMO.md) has online co-op for 2-4 players with the same room-code UX as
the desktop game: **Play online > Host a room** shows a 6-character code (`K7Q-4MX`), friends
use **Join with code**. A browser has no UDP sockets (no ENet) and can't load the Epic plugin,
so the browser build connects players with **WebRTC** data channels instead.

```
 browser A (host, peer 1) ──WebRTC data channels──  browser B / C / D (peers 2, 3, 4)
          │  room code + SDP / ICE only                     │
          └──────── signalling server (tools/signal/) ──────┘
```

- `scripts/webrtc_transport.gd` builds a `WebRTCMultiplayerPeer` (host = server, id 1; joiners
  = clients with the id the server assigns) and hands it to `Net.host_with()` /
  `Net.join_with()` with transport `"webrtc"`. Everything in `net.gd` is unchanged: the version
  handshake, flood limits, seat-from-sender checks, input windows, staller kicks, desync checks
  and the lockstep (docs/SECURITY.md) apply exactly as on ENet / EOS.
- Channels: `net.gd` sends everything on channel 0 with a transfer mode (`reliable` for the
  lockstep inputs, bundles, commands and hashes; `unreliable` for pings; the hideout's presence
  is `unreliable_ordered`). `WebRTCMultiplayerPeer` maps channel 0 + transfer mode onto its three
  reserved data channels (reliable ordered / unreliable ordered / unreliable), so nothing in
  `net.gd` needed changing.
- `scripts/online_rooms.gd` uses the WebRTC transport in the browser (`OS.has_feature("web")`)
  and EOS on desktop. In the browser the Direct IP row is gone (no UDP).
- Demo gating stays: the host picks, and only training heists and Casing are open. Casing jobs
  for crews of 2-4 come from `DemoMode.PINNED_CREW` (proven offline by `tools/demo_seeds.gd
  crew=N`, checked by `tests/demo_test.gd`), so the browser never runs the solver.

## The signalling server (`tools/signal/`)

It only finds rooms and relays the WebRTC handshake (SDP offer / answer, ICE candidates)
between the host and each joiner. No game traffic passes through it. Two runners, one protocol
(the room logic is shared: `protocol.mjs`):

| File | What |
|---|---|
| `protocol.mjs` | room logic, limits, ICE / TURN credentials (shared) |
| `worker.js` + `wrangler.toml` | Cloudflare Workers + Durable Objects (one object per room, WebSocket Hibernation) |
| `server.mjs` | local / self-hosted runner, Node 18+, no packages (hand-rolled WebSocket) |
| `test_signal.mjs` | protocol tests (both runners) |

### Protocol (JSON text frames over one WebSocket per player)

Connect: `GET /host?v=1&g=<Net.PROTOCOL>` or `GET /join/<CODE>?v=1&g=<Net.PROTOCOL>` (the code is
normalised like `RoomCode.normalize`: case, dashes and look-alikes are forgiven).

| Direction | Message |
|---|---|
| server -> host | `{"t":"hosted","code":"K7Q4MX","id":1,"ice":[...],"ttl":21600}` |
| server -> joiner | `{"t":"joined","code":"K7Q4MX","id":2,"ice":[...]}` |
| server -> host | `{"t":"peer","id":2}` (the host then sends an offer) / `{"t":"peer_left","id":2}` |
| either -> server | `{"t":"sig","to":<id>,"d":{"k":"offer"\|"answer"\|"ice",...}}` |
| server -> other | `{"t":"sig","from":<id>,"d":{...}}` (joiners may only address the host, the host only its joiners) |
| either | `{"t":"ping"}` -> `{"t":"pong"}` (every 20 s) |
| server -> any | `{"t":"error","code":"...","msg":"..."}`, then close |

Errors (close code): `bad_code` 4001, `full` 4002 (4 seats), `version` 4003 (signalling
protocol or game protocol differs from the host's), `too_big` 4004 (> 16 KB), `rate` 4005 (token
bucket: 80 burst, 20/s), `expired` 4006 (rooms live 6 h), `bad_msg` 4007, `host_left` 4008,
`busy` 4009 (per-IP limits: 10 rooms and 30 joins a minute; 16 sockets).

Joiner ids grow (2, 3, 4, 5, ...) and are never reused within a room. Joiners keep their socket
open during the session (seat count); the host keeps it open so friends can join between loops.
A host whose room expires keeps playing; only new joins stop.

Privacy: no IP addresses or message contents are logged. The Node runner keeps per-IP counters
in memory for a minute; the Worker uses Cloudflare's rate-limiting binding (nothing stored).

## ICE: STUN and TURN

Every reply carries the ICE servers: STUN (`stun.l.google.com:19302`, `stun.cloudflare.com:3478`)
always, and TURN only if configured **on the server** (short-lived credentials generated per room,
nothing secret in the game or the repo):

- `CF_TURN_KEY_ID` + `CF_TURN_API_TOKEN`: Cloudflare Realtime TURN (free tier available);
- `TURN_URLS` + `TURN_SECRET`: any TURN server with the REST-API shared secret (coturn
  `use-auth-secret`): username `expiry:echo`, password `base64(HMAC-SHA1(secret, username))`.

**Why TURN matters here:** STUN only helps when at least one side's NAT allows a direct path.
Your own ISP uses **CGNAT** (carrier-grade NAT, the same thing the Direct IP connection check
reports), and CGNAT is usually a symmetric NAT: a CGNAT player can reach most home routers, but
two CGNAT players (or one behind a strict corporate / university firewall) often can't connect
at all without a relay. TURN is that relay: it costs bandwidth (a 4-player lockstep session is
small: about 4-10 KB/s per player), so it is opt-in on the server. Without TURN, a failed join
says "One of your networks blocks peer-to-peer links" after 25 s.

## Deploy (you, with your own free Cloudflare account; nothing was deployed by the build)

1. Create a free account at dash.cloudflare.com (Workers & Pages; Durable Objects on SQLite are
   on the free plan).
2. From the repo (Node 18+ installed; `npx` fetches wrangler into a local cache, nothing global):
   ```
   cd tools/signal
   npx wrangler login
   npx wrangler deploy
   ```
   It prints the URL, e.g. `https://echoloop-signal.<your-subdomain>.workers.dev`.
3. Optional TURN (recommended, see above), as secrets, never in `wrangler.toml`:
   ```
   npx wrangler secret put CF_TURN_KEY_ID
   npx wrangler secret put CF_TURN_API_TOKEN
   ```
   (Cloudflare dashboard > Realtime > TURN Server > Create: gives the key id and API token.)
4. Point the game at it: either set `SIGNAL_URL` in `scripts/webrtc_transport.gd` to
   `wss://echoloop-signal.<your-subdomain>.workers.dev`, or set a repository variable
   `SIGNAL_URL` (Settings > Secrets and variables > Actions > Variables) and the Pages workflow
   writes it in at build time. Until then the room rows say "Online rooms aren't set up in this
   build yet".
5. Check it: `curl https://echoloop-signal.<your-subdomain>.workers.dev/` answers
   `Echo Loop signalling, protocol 1`.

Self-hosting instead: `node tools/signal/server.mjs --port=8787 --host=0.0.0.0` behind a TLS
proxy (browsers on an https page need `wss://`).

## GitHub Pages

`.github/workflows/pages.yml` exports the Web Demo with the official Godot 4.8 Linux binary and
web export templates (checked against the release's `SHA512-SUMS.txt`) and deploys with
`actions/deploy-pages`. One-time: **Settings > Pages > Source = GitHub Actions**. The site is
~85 MB (largest file `index.pck` ~52 MB; Pages limits: 100 MB a file, 1 GB a site). The build
step fails if any file is over 95 MB or if the pck mentions `eos_credentials`.

## Tests

```
node tools/signal/test_signal.mjs                         # protocol: both runners (30 checks)
python tools/web/serve.py build/web_demo 8071             # the exported demo (other shell)
node tools/web/net_web_test.mjs crew=4 http://127.0.0.1:8071/   # 4 browsers over WebRTC
godot --headless --path . -s res://tests/xplay_hash.gd -- --no-save
node tools/web/xplay_check.mjs build/xplay_desktop.txt http://127.0.0.1:8071/   # cross-play check
```

- `net_web_test.mjs` starts the local signalling server and N headless Chrome instances (own
  profiles), opens `?selftest=net&role=host|join&crew=N&signal=ws://127.0.0.1:PORT`; every tab
  plays the same pinned Casing job offline with seeded inputs (two loops, ended by vote), then
  online over WebRTC, and must end with the offline result, the same end hash and no desync.
  Screenshots: `build/web_net_shots/`. The net self-test refuses any non-localhost signalling
  URL, and the page only forwards `?signal=` values that are `ws://127.0.0.1:` / `ws://localhost:`.
- `tests/demo_test.gd` also checks that every export preset excludes `eos_credentials*.cfg` and
  scans `build/web_demo/index.pck` (when present) for the credentials file name and the EOS
  client id / secret.

## Cross-play (desktop <-> browser): not enabled

Lockstep needs bit-identical simulation. `?selftest=hash` (scripts/web_selftest.gd) plays 27
scenarios (4 hand-made heists and dealt jobs of every tier, crews 1 / 2 / 4, 2 loops of seeded
wandering inputs) and prints `world_hash()` plus the exact float state every 60 ticks.
Result (Godot 4.8, Windows desktop vs Chrome wasm): **1141 of 1161 checkpoints identical,
`world_hash()` identical at all of them, but the exact float state differs at 20**: The Harbour
Exchange (H4) and tier-3 jobs at loop tick 780. The cause is the camera sweep in
`Level._update_world` (scripts/level.gd):

```
var k := 0.5 - 0.5 * cos(TAU * tick / float(c["period"]))
```

At tick 780 / period 300, `cos()` from the Windows C runtime and from Emscripten's musl differ in
the last bit, so `cam["angle"]` is `1.2557943189268934` on desktop and `...932` in the browser.
It is recomputed from `tick` every frame, so it heals on the next tick, but a player standing
exactly on a cone's edge on that tick would be seen on one PC and not the other: a desync. The
guards use the same libm functions (`sin`, `Vector2.from_angle`, `Vector2.angle()` = `atan2`), so
the risk isn't limited to cameras. Making cross-play safe needs deterministic trig in the sim
(e.g. a lookup table or fixed-point sweep for cameras and guard look-around) and a new golden
for `tests/sim_hash_test.gd`; that is a sim change, so it was not done here. **Browser rooms
are web <-> web only**; the desktop game keeps EOS room codes and Direct IP. The webrtc-native
GDExtension was therefore not added (nothing third-party was downloaded).

## Limitations

- Two players both behind CGNAT / symmetric NAT need TURN on the server.
- WebRTC notices a vanished peer more slowly than ENet (ICE consent, ~10-30 s); the host's
  staller kick (30 s) covers a frozen seat either way.
- A browser tab in the background is throttled by the browser; the lockstep waits for it.
- Web <-> web only (see cross-play above).
