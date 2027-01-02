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
  and EOS on desktop, plus WebRTC on desktop for **Room code (browser friends)** (cross-play,
  below). In the browser the Direct IP row is gone (no UDP).
- Demo gating stays: the host picks, and only training heists and Casing are open. Casing jobs
  for crews of 2-4 come from `DemoMode.PINNED_CREW` (proven offline by `tools/demo_seeds.gd
  crew=N`, checked by `tests/demo_test.gd`), so the browser never runs the solver.

## The signalling server (`tools/signal/`)

It finds rooms and relays the WebRTC handshake (SDP offer / answer, ICE candidates) between the
host and each joiner. Game traffic only passes through it for a pair that couldn't connect
directly and opted in to the **relay** (below). Two runners, one protocol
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

Relay messages (see "The relay"): `{"t":"relay"}` (joiner) / `{"t":"relay","to":id}` (host)
opt in; the server forwards `{"t":"relay","from":id}` to the other side, and once both asked
sends `{"t":"relay_on","id":<other end>}` to both, or `{"t":"relay_off","id":..,"code":..,"msg":..}`
(`relay_busy`: the daily free budget is spent; `relay_budget`: the room's hourly bytes;
`relay_id`: peer id over 255). `{"t":"drop","to":id}` (host only) closes a joiner's socket
(`kicked` 4010): Net's kicks reach relayed joiners too.

Public rooms (Find a crew): the host sends `{"t":"pub","on":true,"open":true,"m":"demo"|"full"}`
(host only; anyone else gets `bad_msg`) when it goes public or private, when a heist starts or
ends, and every 30 s. The seat count is the server's own (sockets in the room). `GET /list?v=1&g=<net protocol>` answers
`{"t":"list","rooms":[{"code":"K7Q4MX","n":2,"m":"demo"}]}`: up to 12 open rooms of that
protocol that aren't full, in random order (the game then prefers fuller crews). Entries expire 75 s after the last `pub` (max 400),
and go at once when the host closes, the room fills, the heist starts (`open` false) or the host
turns Public off. Nothing but the code, the seat count and the build ("demo" / "full") is stored.
`/list` counts against the per-IP join limit. The Worker keeps the list in one Durable Object
(`DirectoryDO`, binding `DIR`, migration `v3`): **redeploy the worker** (`npx wrangler deploy`)
for it. The game only sends `pub` after a `/list` succeeded, so an older server (which would close
the socket with `bad_msg`) is never sent one.

Privacy: no IP addresses or message contents are logged. The Node runner keeps per-IP counters
in memory for a minute; the Worker uses Cloudflare's rate-limiting binding (nothing stored).

## The relay (no TURN, no card)

The user's ISP uses CGNAT with endpoint-dependent mapping (STUN servers saw 2 different public
ports from 3 servers): two such players can't punch a direct WebRTC path, and Cloudflare
Realtime TURN needs a card on the account. So the room server itself relays game data for the
pairs that need it, through the WebSocket every player already has open. No new service.

```
 host (peer 1) ─WebRTC─ joiner 2          (direct where it works)
      │ binary frames over the signalling socket
      └──── room server (one Durable Object per room) ──── joiner 3 (relayed)
```

**Fallback order** (`scripts/webrtc_transport.gd`): the joiner tries WebRTC; if the link isn't up
after 8 s (or ICE reports failed) it sends `relay`, the status line says "Connecting through the
relay…", the host agrees (unless that joiner's direct link is up) and both get `relay_on`. The
relay must be up 12 s later, or the join fails with a clear message. It is per joiner: a crew can
mix direct and relayed players (tested: 3 direct + 1 relayed). The lobby shows a small "Relay"
badge on a relayed seat (the host sees it per joiner, a joiner on the host's row) and the
briefing card's eyebrow adds "RELAY".

**`scripts/ws_relay_peer.gd`** is the `MultiplayerPeerExtension` Net gets for every room-code
session. It wraps the `WebRTCMultiplayerPeer` (or nothing, relay-only) and adds relayed links
per peer with the same ids (host 1, joiners 2+), so Net sees one star and none of its checks
change: version handshake, flood limits, seat-from-sender, input windows, staller kicks and
desync checks apply to relayed packets exactly as to direct ones. The WebSocket is ordered and
reliable, so every packet arrives in order; unreliable sends (pings) are dropped instead of
queued when more than 256 KB are waiting on the socket.

**Frames** (binary WebSocket messages; JSON stays text): `[type][peer][...]`

| type | layout | use |
|---|---|---|
| 1 | `[1][peer][ch][payload]` | one packet |
| 2 | `[2][peer]` + (`[ch][len lo][len hi][payload]`)* | a batch |
| 3 | `[3][peer][ch][last 0/1][chunk]` | part of a packet over one frame (snapshots) |

`ch` = channel << 2 | transfer mode. The sender writes the destination (host: a joiner id, or 0
= every relayed joiner; joiner: 1); the server checks it and writes the source id instead.
Joiners can only reach the host, the host only joiners that are relayed (both opted in).

**Batching (the message budget):** packets are queued per destination and sent at most once per
50 ms (a lone packet goes at once). Net sends each tick's bundle to every member with the same
bytes, so when all relayed joiners' batches match the host sends ONE frame to 0 and the server
fans it out (outgoing messages are free). Net's input delay is picked from ping measured through
the relay, so it covers the wait: with a relayed seat the cap is `Net.MAX_DELAY_RELAY` = 16
ticks (267 ms) instead of 10 (local relay runs picked 9-10).

**Server limits** (`protocol.mjs` LIMITS), separate from the signalling ones:

| Limit | Value |
|---|---|
| frame payload | 2 KB (`too_big` + close) |
| relay token bucket per socket | 240 frames burst, 100/s (`rate` + close); the game sends ~20/s |
| relay bytes per room per hour | 64 MB (`relay_off relay_budget`; a 4-player session uses ~30 MB/h) |
| frames before both opted in, to a non-relayed peer, joiner to joiner | dropped |
| daily free budget (account-wide) | 1.5 M relayed frames and 80,000 relay-seconds (below) |

State is hibernation-safe: everything (opt-ins, relayed ids, buckets, byte counters) lives in
the sockets' attachments, so the Durable Object rebuilds the room after a wake-up (the mock-DO
tests wake a fresh `Room` between messages). A relayed room is busy and simply doesn't
hibernate; idle rooms still do.

### Free-tier maths (Cloudflare Workers Free, no card)

With no card on the account nothing can be billed: past a daily limit, requests just fail until
00:00 UTC. The relay stops well before that so rooms and signalling keep working:

- Durable Object requests: 100,000 / day; **incoming** WebSocket messages count 20:1
  (2,000,000 messages / day), outgoing are free. The relay may use 1.5 M (75 %).
- Durable Object duration: 13,000 GB-s / day = 104,000 object-seconds at 128 MB. A relayed
  room never hibernates; the relay may use 80,000 s.
- The `Quota` Durable Object (`worker.js`, one for the account) keeps the day's count: rooms ask
  it before a relay starts (`relay_off relay_busy`: "Relay is busy today, try again later or play
  on the same network") and report every 1000 frames (one request each); running relays are
  ended at +20 %. Any error asking it counts as "busy" (fails closed). Overrides:
  `RELAY_DAY_FRAMES`, `RELAY_DAY_SECONDS` vars.

Measured (local server `--stats`, desktop headless, while playing):

| Crew | relayed | frames in / s (room) | per player / s | relay hours / day (1.5 M frames) |
|---|---|---|---|---|
| 2 | both (desktop + browser) | 28-34 | 14-17 | ~12-15 h |
| 2 | both (two browsers) | 18 | 9 | ~23 h |
| 4 | all four | 70 | 17.6 | ~5.9 h |
| 4 | one joiner of four | 34 | 17 | ~12 h |

So the free plan carries roughly **6 hours a day of fully relayed 4-player play** (12+ hours for
2 players, or a 4-crew with one relayed player), shared by everyone using the server; the
duration budget (80,000 s = 22 room-hours) is not the limit. Direct WebRTC sessions cost nothing
after the handshake. Raising `FLUSH_MS` in `ws_relay_peer.gd` to 100 ms would roughly double the
hours at the cost of more input delay.

### Adding a real TURN later (no code change)

TURN keeps relayed players on WebRTC (lower latency, no Cloudflare message budget). Any provider
with a free tier works through the existing server secrets; the relay stays as the fallback
for when TURN fails too:

- **Metered (metered.ca) / ExpressTURN / your own coturn** with the TURN REST shared secret:
  ```
  npx wrangler secret put TURN_URLS      # e.g. turn:relay.example.com:3478,turns:relay.example.com:5349
  npx wrangler secret put TURN_SECRET
  npx wrangler deploy
  ```
  (Providers that only give a fixed username / password instead of a shared secret need a
  three-line change in `iceServers()`; the game side is unchanged either way.)
- Cloudflare Realtime TURN: `CF_TURN_KEY_ID` + `CF_TURN_API_TOKEN` (needs a card on the account).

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
small: about 4-10 KB/s per player), so it is opt-in on the server. Without TURN, a joiner whose
direct link fails moves to the room server's relay (above) after 8 s.

## Deploy (you, with your own free Cloudflare account; nothing was deployed by the build)

1. Create a free account at dash.cloudflare.com (Workers & Pages; Durable Objects on SQLite are
   on the free plan).
2. From the repo (Node 18+ installed; `npx` fetches wrangler into a local cache, nothing global):
   ```
   cd tools/signal
   npx wrangler login
   npx wrangler deploy
   ```
   It prints the URL, e.g. `https://echoloop-signal.<your-subdomain>.workers.dev`. Run it again
   after updating `tools/signal/` (the relay added the `Quota` object: migration `v2`, still
   free-plan SQLite Durable Objects; nothing else to set up).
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
   `Take It Back signalling, protocol 1`.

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
node tools/signal/test_signal.mjs                         # protocol + relay: both runners (57 checks)
node tools/web/xplay_net_test.mjs desk-desk crew=4 --relay   # 4 desktop processes through the relay (no browser, no webrtc-native needed)
node tools/web/xplay_net_test.mjs desk-desk crew=4 --relay-last   # mixed: 3 direct + 1 relayed
node tools/web/xplay_net_test.mjs desk-web crew=2 --relay http://127.0.0.1:8071/   # desktop <-> browser relayed
node tools/web/net_web_test.mjs crew=4 --relay http://127.0.0.1:8071/   # 4 browsers relayed
python tools/web/serve.py build/web_demo 8071             # the exported demo (other shell)
node tools/web/net_web_test.mjs crew=4 http://127.0.0.1:8071/   # 4 browsers over WebRTC
godot --headless --path . -s res://tests/xplay_boot_test.gd -- --no-save   # start-up state can't leak into the hash check (~15 s)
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

## Cross-play (desktop <-> browser)

Lockstep needs a bit-identical simulation on every PC. Before, the browser (Emscripten musl
libm) and Windows (MSVC CRT) gave different last bits for `cos()`: `?selftest=hash` matched
`world_hash()` everywhere but the exact float state differed at 20 of 1161 checkpoints (the
camera sweep's `cos(TAU * tick / period)` at tick 780 on The Harbour Exchange and tier-3 jobs).
The guards used the same libm functions (`sin`, `Vector2.from_angle`, `Vector2.angle()` =
`atan2f`), and the same risk applies to future Linux / macOS / Steam Deck builds.

**Fix: `scripts/dmath.gd` (DMath).** Everything the sim does with angles uses static functions
built only from `+ - * /`, `sqrt` and `floor`, which IEEE 754 rounds exactly on every platform:

- `sin` / `cos` / `from_angle`: Cody-Waite reduction by pi/2 with fdlibm's exact 33-bit split
  constants (written as integer / 2^k, so the number parser can't change them), then Taylor
  polynomials on |r| <= pi/4 (to r^15 / r^16). Max error vs libm 1.1e-16.
- `atan2`: octant reduction, `atan(t) = pi/4 + atan((t-1)/(t+1))` above tan(pi/8), one
  half-angle step (|u| <= tan(pi/16)) and a 10-term series. Max error 4.4e-16.
- `angle(v)`, `rotated(v, a)`, `angle_difference(a, b)` (floor-based wrap), `atan(x)`.
- Speed: ~0.45 µs (`sin`), ~0.65 µs (`from_angle`), ~0.6 µs (`atan2`) a call in GDScript vs
  ~0.07 µs for libm, but the sim makes few calls per tick: `tests/xplay_hash.gd` (27 scenarios)
  takes the same ~42 s as before and `sim_hash_test` the same time within noise.
- Careful inside `dmath.gd`: an unqualified `atan2()` / `sin()` call there is the engine's, not
  DMath's (GDScript resolves built-ins first), so internal calls are written `DMath.atan2(...)`;
  the test checks it.

Call sites moved to DMath (everything else is presentation and keeps the engine functions):
`level.gd` (guard facing from `face`, camera sweep, guard look-around, `_sees` and the watcher
list, the guard angle in `world_hash`), `guards/guard_types.gd` (drone light pool, Night Owl
sweep and second look, `sees_at`, hound give-up), `gadgets.gd` (sticky cam direction and cone),
`actor.gd` (facing from the quantised yaw; the strafe vector is now the exact 90 degree turn
`(-y, x)` instead of `rotated(PI / 2)`), `levelgen.gd` (posted guards' `face`, solver sight
checks) and `levelgen_solver.gd` (camera sweep, face / throw yaws). No engine physics or
navigation is on the sim path; `fmod` and `snappedf` are exact. `Net.PROTOCOL` is 3 (the sim
changed: older builds are refused) and `tests/sim_hash_golden.txt` was re-recorded; the pinned
demo jobs still prove unchanged (`tools/demo_seeds.gd` crew 1-4 gives the same lists).

Guarding it: `tests/dmath_lint_test.gd` checks accuracy, the split constants' bit patterns and
the NaN / inf paths, prints `DMath.digest()` (a hash of 24,000 outputs' bits), and scans the sim
scripts for raw `sin( cos( atan2( ... .angle( .rotated( .from_angle(` etc. outside presentation
functions. `?selftest=hash` prints the DMath digest as its first line.

**Result:** desktop vs Chrome wasm, **all 1162 lines identical** (the DMath digest + 1161
checkpoints of `world_hash()` and the exact float state of every actor, guard, item, crate and
camera, 27 scenarios).

**Start-up state must not leak into the check (Dec 2026).** After the web start-up split
(`game._web_first_level`, commit f35161d) every `world_hash()` line differed by the same
constant (74553122) while the exact float state still matched. Not a sim difference: the
desktop builds the title's map in `_ready` with `test_mode` off, so `prog.begin_attempt` copied
the saved loadout's kit codes into `prog.synced_kit`; the browser builds it two frames later,
after the self-test has switched `test_mode` on, so its `synced_kit` stayed zero. The self-test
plays in test mode (Gear from the synced loadout), and `Gear.hash_state` hashes the kit codes
(each carries its seat number, so even empty kits differ from 0). Online play was never
affected: the host's `loadout` + `kit` commands set both on every PC before each heist. Fix:
`?selftest=hash` starts from the empty synced loadout, and `?selftest=net`'s offline reference from the loadout the host syncs online (`local_code` / `local_kits`, as `prog.sync_gear`): the browser joiner's reference had the same stale-kit offset and `xplay_net_test desk-web` failed on it although the online run itself matched. Guard: `tests/xplay_boot_test.gd`
(~15 s) plays three scenarios after a desktop-style and a browser-style start-up in one
process and requires identical lines.

**Pre-push routine for anything that touches the sim, start-up or progression:**
`tests/xplay_boot_test.gd` always; before a web deploy also the full check (export the demo,
`tests/xplay_hash.gd`, `tools/web/xplay_check.mjs`: every line must match) and
`xplay_net_test.mjs desk-web crew=2 --relay`.

**Desktop rooms for browser friends.** Desktop Godot has no WebRTC of its own, so the game
ships the official `godotengine/webrtc-native` GDExtension 1.2.2 (MIT, Windows x86_64 DLLs,
~8 MB, committed; docs/ASSETS.md). The desktop **Play online** menu has a fourth row, **Room code
(browser friends)**: Host a room / Join with code over `webrtc_transport.gd` with the same
signalling server and codes as the browser (EOS room codes and Direct IP are unchanged).
Without the DLL (or with no signalling server configured) the rows are greyed out with the reason.

Online tests (local signalling server, scripted lockstep, 2 loops, `tools/web/xplay_net_test.mjs`):

```
node tools/web/xplay_net_test.mjs desk-desk crew=2                         # 2 desktop processes
node tools/web/xplay_net_test.mjs desk-web  crew=2 http://127.0.0.1:8075/  # desktop hosts, browser joins
node tools/web/xplay_net_test.mjs web-desk  crew=2 http://127.0.0.1:8075/  # browser hosts, desktop joins
```

All pass (also `web-desk crew=3`: a browser host + 2 desktops, and `desk-web crew=4`: a desktop
host + 3 browsers): every player ends with its own offline result, identical end hashes, no desync.

Caveats: an Apple Silicon (arm64) build compiled with FMA contraction could still fuse
multiply-adds inside engine C++ (`Vector2.lerp`, `move_toward`); re-run the hash check on
any new platform (`tests/xplay_hash.gd` there vs `build/xplay_desktop.txt` here) before
enabling it. Browser players run the demo build but the host deals the jobs, and nothing
stops a full-game desktop host from dealing a non-demo job to browser friends (tested: the
pinned Casing jobs only). Whether to gate that is a product decision.

## Limitations

- Two players both behind CGNAT / symmetric NAT go through the relay: higher input delay
  (batching + the trip to Cloudflare), and a shared daily budget (~6 h of 4-player play).
- A relayed player's link ends with the room (6 h) or if the host's signalling socket drops;
  direct players keep playing.
- WebRTC notices a vanished peer more slowly than ENet (ICE consent, ~10-30 s); the host's
  staller kick (30 s) covers a frozen seat either way.
- A browser tab in the background is throttled by the browser; the lockstep waits for it.
- Desktop players need the webrtc-native DLL for browser rooms (shipped for Windows x86_64).
