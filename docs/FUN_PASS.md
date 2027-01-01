# Fun pass: the Rush (started 2027-01-01)

The user asked for rule changes that make the game more fun. A first plan (hurry up, echo jump,
one more bag) was turned down as too small, and rightly: it smoothed a slow game, it didn't make
an exciting one.

## What is wrong today

- Only the last loop earns anything. Every loop before it is a chore: stand on a plate, press G.
- A loop is 1:05 to 2:30, most of it walking dark corridors and waiting for a door.
- The echoes are door holders. The one thing no other game has, a crew made of yourself, mostly
  stands still.
- Being seen ends the fun instead of starting it.

## The Rush

**Rob the place again and again, with one more of you every time.**

1. **Every loop earns.** The goal is a total, not one bag. Whatever you carry to the van, your echo
   carries out again in every later loop. Loop 1: one of you, $800. Loop 5: five of you stripping
   the building at the same time. Reach the target in a single loop and you win.
2. **Short and dense.** Five loops of 45 s. A small building, everything within ten seconds of the
   van, loot in every room.
3. **Pick a power before every loop**, one of three cards. Your echo keeps it for good, so you draft
   a crew out of yourself:
   - Bruiser: runs guards over, smashes display glass and weak walls
   - Sprinter: always fast, also with loot
   - Safecracker: safes open at a touch
   - Sneak: guards don't see it unless it carries loot
   - Magnet: pulls in all the loot around it
   - Bomber: one big bang, opens the vault from any side
4. **Caught is not over.** A guard knocks you down: you drop everything, lie there for three seconds,
   and get up running. Your echo gets knocked down there too, unless a later you stops that guard.
5. **Loud is allowed.** The first theft sets off the alarm, guards chase, and it gets wilder until
   the clock runs out. Smash, shove, throw bags to each other across the room.
6. **The big finish.** After the winning loop: the whole heist once more from above, every one of
   you at work, the money counting up.

The puzzle that stays: loot is taken once per loop. What echo 1 takes, you can't, so each loop asks
"what can one more of me do now?": clear the guard from echo 2's way, catch the bag echo 3 throws,
open the vault for everybody.

## How it goes in

- A new mode next to the classic heists, which stay as they are. If playtests like it better, it
  becomes the first thing a new player sees.
- Same simulation (Level, echoes, throwing, guards), with rules switched on by the heist's own data.
- Steps: (1) one hand-made building, solo, plain looks: is it fun? (2) powers and the draft,
  (3) finish, looks, sound, (4) two more buildings, then dealt ones, (5) online (protocol 17).
- After step 1 and step 2: blind players play both modes and say which one they would play again,
  and why. Nothing after that step is built before the answer is yes.

Kept from the first plan, for the classic heists: "hurry up" (hold a key, time runs 4x, solo).

## What two blind players said (2027-01-01)

Player 1 played both modes: Rush 7/10, classic 5/10 ("something happens every few seconds").
Player 2 played the Rush only: 6/10 ("the planning is an 8, being flattened a 3"). So it goes on.
Learned, and built in:

- The plan is the heart of it. Before each loop the card screen shows the building: loot, safes,
  cracked doors, vault and plate, guards' rounds, every echo's route, when an echo holds the vault.
- Echoes must be dependable. They keep their speed and deliver exactly what they delivered
  (recorded, not simulated again); only delivered loot is theirs, the rest is free again.
- Losing time must feel fair: 1.5 s on the floor, 3 s safe after, safe at the van, a warning for
  guards out of view, a shove or thrown loot for everybody, one loop per run to play again,
  the vault opens from the inside.
- `tests/rush_bot.gd` plays greedily and should win in loop 4 or 5: retune the goal with it.

Online (protocol 18): every seat drafts its own card ("pick"), the host starts when all have one
(a dropped player's seat doesn't hold anyone up). More loot and a higher goal per extra player
(`Rush.MORE`, `Rush.GOALS`). Tests: net4.ps1 -Rush [-Late | -Drop], rush_lobby_net.ps1. Phones: the
cards, redo and result take taps, Throw always shows (shove, bomb).

Three buildings, each with its own question (W / S on the first card screen; a win leads to the next):
Jewel Box (one plate, one vault), Night Museum (a back door near the far rooms, held open from a
plate by the van), Lucky Casino (a plate that opens the room with the plate that opens the vault).
The building sits in the high bits of the run's seed (`Rush.SEED_BITS`). After a win the whole loop
runs once more on the plan, everybody at once, the money adding up (`RushUi._draw_finale`).

Not done: pay, dealt buildings, sound of its own.
