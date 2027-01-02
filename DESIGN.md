# Take It Back: design and long-term plan

## Core hook
Relay heist. Players take turns. Each turn, everyone's earlier runs replay as ghosts.
You plan *with* your partner's past self, protect them because they can't dodge,
and fix their mistakes because you can't change them.

## The lifespan problem
Puzzle games die when the handmade levels run out. Take It Back needs four sources
of play that keep it going:

1. **Handmade content**: a campaign (gets people in, gives 8–12 hours)
2. **Generated content**: daily heists (a reason to come back every day)
3. **Player-made content**: an editor and Steam Workshop (keeps going for years, costs us nothing)
4. **Social/competitive modes**: the same mechanics, played a different way

The level format is plain ASCII data, so 2–4 are cheap to build on top of what exists.

---

## 1. Campaign: "Contracts" (launch)
5 districts × 8 heists = 40 levels. Each district adds **one** new mechanic, then mixes it with the earlier ones.

| District | New mechanic | Twist |
|---|---|---|
| The Bank | plates, doors, buttons | learn to plan with ghosts |
| The Docks | chasms, throwing, catching | ghost-to-live handoffs |
| The Museum | guards, cameras, lasers | protect your partner's ghost |
| The Casino | moving platforms, time-locked vaults, conveyor belts | precise timing |
| The Lab | **echo-tech**: freeze a ghost, swap places with a ghost, "loud" ghosts that guards can hear | breaks the rules you've learned |

Each heist has **optional objectives** that make it worth replaying:
- par turns
- no alarms at all
- grab every bonus loot bag (placed in risky spots)
- speed (total loop time used)

## 2. Crew progression (launch)
Between heists you return to a **hideout** hub.
- **Cash** from loot (more for bonus bags and optional objectives).
- **Gadgets** bought with cash. You pick 1–2 per heist, and each one changes the puzzle:
  - Smoke bomb: blinds a guard or camera for 4 s
  - Decoy: a fake ghost that walks in a straight line and draws attention
  - Door wedge: holds one door open for the rest of the loop
  - Grapple: cross one chasm tile
  - Echo anchor: pauses one ghost for 3 s, letting you "edit" a partner's timing a little
- **Cosmetics**: outfits, hats, trails. Your ghost wears them too, so your partner sees them.
  Cosmetics are good motivation, and they can be paid DLC later without being pay-to-win.

## 3. Daily and weekly heists (launch or first update)
- Built from a set of handmade **room chunks** (e.g. 60 chunks) stitched together with a seed.
- Everyone gets the same seed each day, with a **Steam leaderboard** for fewest turns and fastest time.
- Weekly heists are bigger, with a fixed set of modifiers.
- Cheap: Steam leaderboards are free, and generation is just choosing which chunks go where in the ASCII grid.

## 4. Heat modifiers: endless mode (first update)
After the campaign, stack modifiers for more stars and cash:
- Shorter loops
- One turn each
- No ghost paths shown
- Guards hear running
- Ghost lag (ghosts replay 0.2 s late)
- Fragile loot (it breaks if thrown)

## 5. Level editor + Steam Workshop (post-launch, biggest long-term value)
- The editor paints the same characters used in `levels.gd`.
- A level can only be published after its creator has beaten it, so every Workshop level is solvable.
- Workshop levels show the creator's turn count as the score to beat.

## 6. Social and competitive modes (post-launch)
- **3–4 player crews**: same rotation (A → B → C → D → A). More ghosts, more chaos.
- **Rival Crews (versus)**: two crews take alternating turns in the *same* bank.
  Your ghosts are real obstacles to them: you can stand on their plate, take their key, or set off a
  guard in their path. The crew that gets out with the most loot wins.
- **Ghost Mail (async with strangers)**: play turn 1 and your recording (about 2 KB) is uploaded.
  A random player plays turn 2 alongside your ghost, and you get their replay back.
  This needs no server: recordings can go in Steam leaderboard file attachments.

## 7. Built-in shareable moments
- End-of-heist replay showing every ghost at once, exportable as a GIF or short clip.
- "Blame cam": automatically replays the moment of a paradox from the ghost's point of view.
- Later feature: recorded voice. Your ghost plays back what you said during your turn.

---

## Release plan
| Phase | Content |
|---|---|
| Prototype (done) | relay turns, ghosts, plates/doors/buttons/levers/keys/throwing/lasers/guards/cameras, 3 levels, bot tests |
| Vertical slice | Steam online for 2 players (send recordings at the end of each turn), 8 polished levels, art direction, hideout |
| Steam page + demo | first district free as a demo; collect wishlists, join Steam Next Fest |
| Launch (Early Access or 1.0) | 40-level campaign, gadgets, cosmetics, dailies + leaderboards |
| Updates | heat modifiers → editor/Workshop → Rival Crews → Ghost Mail → 4-player crews |

## Online multiplayer notes
- Only one player is live per turn. Peers just watch a stream of that player's
  inputs (about 1 byte per tick) and receive the finished recording at the end of the turn.
- The simulation is deterministic and tick-based, and ghosts run the same code as players,
  so every machine replays ghosts locally. A ghost costs no bandwidth.
- Host-authoritative: the host checks turn results, which keeps clients in sync.
- Plugin: GodotSteam (lobbies, invites, P2P, leaderboards, Workshop).
