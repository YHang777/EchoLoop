# Security and exploit testing

This page covers what we protect, what we don't, every exploit we tried, what happened and
how it was fixed. All testing was local only: 127.0.0.1 and our own processes.

## Threat model

Take It Back is a casual co-op game. It runs offline, or in online lockstep with 1 to 4 friends,
with direct IP and the host as the hub. There are no servers, leaderboards or real-money items.
We protect, in this order:

1. **Other players' sessions.** A malicious or broken client must not be able to:
   - crash the host or the other clients;
   - desync them;
   - freeze them forever;
   - give the crew things the host didn't choose, such as gear, Heat or the payout multiplier;
   - pass itself off as another player.
2. **Save integrity.** A crash, Alt-F4 or a damaged file must never lose or corrupt progress.
   A hand-edited save must never crash the game or create impossible states, such as negative
   money, unknown items or more perks than points.
3. **The rules of a heist.** It must not be possible to:
   - duplicate loot;
   - win without the loot;
   - move through walls or doors;
   - reuse a gadget that is used up;
   - stall the guards or the police for good.

Out of scope, on purpose. We don't over-engineer DRM.

- **Cheating on your own PC, offline.** The save is yours. An edited save is clamped to sane
  values and noted, but never punished.
- **A malicious host.** The host is the authority by design. You choose who you play with. A host
  can change the bundles it relays, the loadout code or the snapshot. Clients only check that
  this data is well formed (sizes and types), so that it can't crash them.
- **Client-side puzzle results.** The lock-pick mini-game and keypad typing run on your own PC, and
  only the result goes into the sim, as the CRACK bit and digit bits. A modified client could
  skip the lock-pick, but that only makes the heist easier for its own crew. This is co-op, with
  no competitive state to protect.
- **Perks and cosmetics a peer claims to own.** These can't be verified without a server. Perks
  are masked to the 4 real perk bits and only help the cheater's own crew. Cosmetics are visual
  only and are cleaned to known item ids.
- **ConfigFile object syntax in a downloaded save.** Anyone who can write your save can already
  run code as you.

## How it is tested

| Test | What it does | Time |
|---|---|---|
| `tests/exploit_test.gd -- --no-save` | The gameplay, economy, save and robustness exploits below, plus a fuzzer. The fuzzer feeds random and invalid input bits to 4 heists × crews 1-4 × 3 loops. It runs each attempt twice and compares the world hash on every tick. It exits 1 on any failure. Tamper tests use a temp folder under the OS temp dir, never the real save. | ~30 s |
| `tests/net_exploit.ps1` | 5 local processes: a host, a flood process, an honest client, a malicious client and a staller. Details below. | ~70 s |

The flood process sends:

- a wrong-version client;
- a client that never does the handshake;
- 5 silent raw ENet connections;
- UDP garbage.

The malicious client sends everything listed in the network table below, then floods until it
is kicked. The staller goes silent mid-loop. To pass, all of these must hold:

- No process crashes.
- The junk is dropped.
- The flooder and the staller are kicked.
- The wrong version is refused with a clear message.
- The honest client ends with no desync flag and recordings identical to the host's.

## Gameplay exploits

| Exploit tried | Result | Fix / why it holds |
|---|---|---|
| Two players grab the same gold on the same tick | One holder | First actor in a fixed order wins. A snatch is refused on the tick the item was grabbed. |
| An echo replays a grab of loot the live player already took | No dupe | `_item_near` skips carried items. The carrier links are checked after every fuzz tick. |
| Gold banked twice, or at the escape tick with the loot | Banked once | The item goes `gone` when banked. The payout takes the loot plus the haul once. |
| Second payout: `won` twice, settle after a win, undo then replay the winning loop | Pays once | The attempt closes on the first win. |
| **Cuffed crewmate in the exit catches thrown loot, so the heist is won** | **EXPLOIT (high)** | Fixed: cuffed and climbing actors can't catch (`Level._update_item`). There is a regression test. |
| **Someone mid-climb into a vent catches a thrown item** | **BUG (low)** | Fixed in the same change. |
| Carry loot out while cuffed | Blocked | Cuffs drop what you carry, and you can't move. |
| Throw loot or gold over the exit line | Not banked | Only carried valuables are banked. A pick-up in the exit banks once. |
| Throw items through walls, shut doors or diagonal corner gaps (every edge cell × 16 angles × 2 offsets, all heists) | Holds | 7 px flight steps against 32 px cells. Never a diagonal squeeze, never leaves the region. |
| Crate banked twice or re-lifted after banking | Holds | `gone` crate. |
| Dual-key console turned solo | Impossible | For every heist, crew size and seed, the keys are further apart than one sprint in the time window. |
| Be your own leg-up (brace, then climb on yourself) | Blocked | `brace_by != a`. |
| Vent with no leg-up, spamming E | Blocked | |
| Item or crate left on the dead-man plate | Alarm | Plates only count bodies. |
| Take, throw or crack the locked safe; cracked bit while cuffed or from across the room | Blocked | |
| Sprint into a shut door at 16 angles | Holds | Collision checks every 1 px. |
| Leave without the loot | No win | |
| Small Talk forever (one talker, or two taking turns) | Guard gets bored | Patience is per guard per loop, whoever talks. |
| Smoke or Wedge spammed with 1 charge; reused next loop; forged bits with no kit; used in cuffs | Once only | Failed gadget bits are stripped from recordings. The live player's charges are brought minus used by kept echoes. |
| Diagonal, analog or sprint input stronger than a straight sprint | Never | The speed is clamped to `RUN`. |
| Chained shoves as a speed boost | No gain | A shove cancels walking. Cooldown is 45 ticks. |
| Pause or alt-tab online to stall the police | Not possible | Online the menu only sends "stand still". Offline it pauses your own sim. |
| Police paused by Small Talk or by standing still | Not possible | The timer always runs. |
| **The wrong-code and dead-man alarms ignored Heat and the Police Scanner** | **BUG (low)** | Fixed: every alarm uses `police_seconds()`. There is a regression test. |
| Fuzz: all bits set, `0x7FFFFFFF`, `INT_MIN`, keypad codes 11-14, ping kinds 13-14, GONE, TABLET with E, gadget and perk bits without the kit | Clean | No NaN, nobody out of bounds or in a wall, no speed or carry bugs. The unstuck safety net never fires. END and GONE never stay in recordings. The world hash is identical between two independent runs. |
| Spawns inside walls (every heist, crew size and seed) | None | |

## Economy exploits

| Exploit tried | Result | Fix / why it holds |
|---|---|---|
| Negative or zero prices; sell-back at or above the price; buy-then-sell loops | None | Sell-back is 50%. Prices are checked by the test. |
| Buy with too little money; sell what you don't own; Cleaner into debt | Refused | |
| **Sell kit already packed for a running heist (refund, then use it anyway)** | **EXPLOIT (medium)** | Fixed: `Progression.sell()` and the Fence refuse while the loadout is locked mid-heist. There is a regression test. |
| 70/30 split rounding (every take 0-20000, crews 1-4) | Never creates money | `fund + cut × crew ≤ net`, never negative. |
| Money from quitting or reconnecting at the payout screen | None | The payout is applied once, when the attempt closes, and saved straight away. |
| Heat farming | Bounded | Heat stays 0-5. A higher payout means harder security, and a bust loses the kit. This is by design. |
| Rep or Crew Rank overflow | None | Rank caps at 50. Rep is clamped on load. |
| Perks without points; looks not owned; junk outfits | Refused or default | |
| **Client sends the host-only `loadout` command (free tools and kit, Heat 5 payout multiplier for everyone)** | **EXPLOIT (high)** | Fixed: clients may only send `start`, `undo`, `level`, `briefing`, `trim` and `delay`. There is a network test. |
| Out-of-range perks, tools, kit or Heat in the loadout code | Masked and clamped | `Gear.encode`/`_init`. |
| Client forces a dealt job's seed (a known easy layout, or clocks it tuned itself) | Refused | A client's `level` request only names a job. The host re-deals it (`game.host_level`): it picks the seed, proves the job with the solver and tunes the clocks. A restart of the loaded job with the same seed and crew is the only arg that passes through. See docs/LEVELGEN.md. |
| Client asks for Legend below Crew Rank 6, or a job id out of range | Dropped | `game.host_level_arg` checks the host's rank. Job ids above 7 are dropped. |
| A PC builds a different dealt heist (other code version, tampered generator) | Desync | The level's content hash is folded into every world hash (`Level.hash_into`), so the first hash check flags it. |

## Save tampering policy

Code: `scripts/save_io.gd`, `Progression.load_from`, `GameSettings.load_file`.

- **Garbage or unreadable save:** no crash. The file is copied to `<save>.corrupt-<time>`, a fresh
  save is started, and the title screen says so.
- **Out-of-range or wrong-type values:** clamped or dropped, never a script error:
  - money and Rep 0 to 999,999,999 / 10,000,000;
  - Heat 0-5; workshop 1-3; stock 0-99;
  - only known, buyable items;
  - stars 0-3;
  - settings sliders clamped, unknown choices reset.
- **Checksum:** a SHA-256 signature over `[progression]` and `[stars]`. A mismatch only sets
  `save_edited` and logs a warning. The values are clamped as above, never reset or punished.
- **Atomic writes:** every save, the settings included, goes to `<file>.tmp`, is read back, then
  renamed over the real file. If the main file is missing or truncated and a valid `.tmp`
  exists, the `.tmp` is loaded. The test covers Alt-F4 before the rename and a truncated main
  file.

## Network exploits

| Exploit tried | Result | Fix |
|---|---|---|
| Wrong-version client | Refused with "different version ... protocol" | New: a SceneMultiplayer auth handshake (magic, `Net.PROTOCOL`, version) before any RPC is delivered. |
| Client that never does the handshake; silent raw ENet connections | Dropped after 5 s; never seated; legit joins still work | Auth timeout. |
| Join flooding (more than 4) | Refused | `MAX_CLIENTS` 3. "Crew is full" kick. |
| Malformed, truncated or oversized packets; raw packets that bypass the RPC layer; UDP junk | Dropped by Godot, no crash | |
| Wrong argument types or counts; 100 kB name; junk profile | Dropped | Typed RPCs. `clean_name`. `Cosmetics.sanitize`. |
| Input for another seat (spoofed seat) | Impossible | The seat always comes from the sender id. |
| Replayed or duplicated input for a tick | First one wins | New. |
| Inputs for past, far-future or negative ticks, or other epochs | Dropped | New: a 240-tick window. Early-message queue capped. |
| Forged world hash or desync claim | Only the sender is flagged | New: the host's sim is the reference. A mismatch only tells that seat. One hash per seat per check. Old checks pruned. Before this, one forged hash flagged the whole crew. |
| Client calls the host's own RPCs (`_cmd`, `_down`, `_welcome`, `_seats`, `_desync`, `_kick`) | Rejected | Authority-only RPCs. |
| Forged mid-heist state | Impossible | Snapshots only go host → client. Clients validate them (`Game.parse_snapshot`). |
| Message flood | Kicked | New: more than 2400 messages/s or 20 commands/s per client. |
| A client stops sending input (lag-switch, frozen PC) and freezes the lockstep | Kicked after 30 s | New: `Net.STALL_KICK_MS`. The seat stands still from then on, like a disconnect. The host's own hitches (a gap of over `Net.HITCH_MS` between physics frames) don't count toward it: the catch-up physics steps run before the network is read, so a long host freeze used to kick every client whose input was still unread. |
| Host relays altered or wrong-size bundles or junk seats info | No crash | New: clients check the bundle size and the seats types. A malicious host is otherwise out of scope. |
| Names: control, invisible and RTL-override characters; huge; BBCode; "Host" or another player's name | Cleaned and made unique | New: `Net.clean_name` (16 chars), and `_seat_name_for` adds the seat letter. Names are drawn with `draw_string`, never parsed as BBCode. There is no chat. |

## Robustness

| Abuse | Result |
|---|---|
| All 4 players hold every input bit for a whole loop, rewind tick included | Clean |
| Everyone presses "I'm done" on the same tick | The loop ends once, and each lane is recorded once |
| Un-vote; GONE on every seat at once | No crash, no false win |
| Junk arguments to every game-flow command | No crash |
| 200 random, truncated and forged snapshots | All rejected |

## Remaining risks

- The lock-pick and keypad are client-side (see the threat model).
- A malicious host controls its own session.
- Silent raw ENet connections are ignored rather than closed. ENet's peer table bounds them,
  and real joins still work.
- Window resize, renderer or display-mode changes mid-loop are visual only and never touch the
  sim. They are covered by `tests/playtest/qa_shots.gd`, which needs a GPU, not by these
  headless suites.
- Room codes (Epic Online Services, [EOS_PLAN.md](EOS_PLAN.md)) only change the transport:
  the EOS peer goes through the same SceneMultiplayer handshake, rate limits, seat checks and
  staller kicks. The room code isn't a secret: anyone with it can try to join, as with an IP.
  The lobby caps a room at 4 members. The EOS client secret ships in the game, as for every EOS
  game client. The portal's client policy limits it to Connect, Lobbies and P2P. Kicks on EOS
  use `disconnect_peer` after the kick message, because there is no ENet `peer_disconnect_later`.
  `net_exploit.ps1` covers ENet only; the EOS path is not abuse-tested yet (it needs credentials).
