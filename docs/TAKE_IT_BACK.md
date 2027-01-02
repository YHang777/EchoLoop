# Take It Back: the new base of the game

Decided with the user on 2027-01-01. The loop goes: no more echoes, no replayed rounds, no time
limit. Thieves get a rewind instead. Maps, items, gadgets stay; the crew are loaf raccoons now (ART_BIBLE section 7).

## Decided by the user

| Question | Answer |
|---|---|
| What rewinds | Only you. Everyone else carries on |
| How far, how often | 4 s back, then 15 s until the next one |
| Loot you carry when you rewind | Drops where you were |
| Who guards | Chosen before the start: PvE (computer guards) or PvP (guards picked at random among the players) |
| How a match ends | Thieves reach a loot goal in the van. Guards win when every thief is in jail at once |
| Time limit | None. The guards get tougher with each theft and sighting |
| Caught | You drop your loot and go to jail; a teammate can free you |
| Guard player's power | Freeze: an aimed shot, 1.5 s, the thief can't move or rewind; then about 20 s wait |
| PvP size | Up to 6: 4 thieves, 2 guards |
| Sides | Swap every round; best total score wins |
| Heist and Rush | Heist: big, slow, exploring, keys and a vault. Rush: small, fast, powers, lots of loot |
| Powers | Rush only, pick one |
| Rounds in a PvP match | Until everyone has been a guard once (2 players: 2 rounds, 6 players: 3) |
| What a guard scores for | Each thief put in jail, and a share of the loot still in the building at the end |
| Computer guards in PvP | One or two slow helpers beside the guard players |
| What a guard player knows | Clues only: where loot was just taken, and a glowing trail where a thief rewound. Never the exact place |
| Name | Take It Back |
| Old modes | Both lose the loops; maps and items may stay |
| Doors in heists | No more plates somebody has to stand on: that idea is gone, alone and in a crew |
| How long a heist is | As long as its loot goal takes. No time limit |
| Everybody caught in a heist | The heist ends and the guards win |
| Who guards in heists | The mode decides: PvP, players can be guards; PvE, only the computer |
| Live site | The new version replaces the loop game once the full check passes (said yes on 2027-01-02) |
| Build order | 1. Rush against computer guards. 2. Guard players. 3. Heists |

## The first heist without loops (scripts/rush_heist.gd)

First National, the fourth building beside the Rush's three. The Rush's rules (rewind, cell, alarm, guard
players), twice the size, no powers and no plates. Three keys lie in other rooms every time; any key
opens any of three locked rooms. The vault takes a drill: hold Use to set it up, 20 to 30 s of drilling by crew size, it
sticks once on the way (not when you are alone), and the noise brings a guard who switches it off.

The vault holds five money bags of $2,000, open at once; everywhere else there is less to take. A
bag takes six jewels. Thirteen rubbish bins stand around: a thief with free hands climbs in and no
computer guard sees them (unless he was on their heels), but the tail sticks out, and a guard player
can look inside.

My assumptions here: alone you may be caught five times; the cell's lock takes 2 s; guard players
start 15 s after the thieves; one or two thieves face one computer guard fewer; guards stay down for
8 s; the loot goal is $6,000 to $15,000 by crew size, $3,000 to $7,000 against guard players.

## My assumptions (the user hasn't decided these; ask when they can try it)

- In every mode you pick the cell's lock yourself by holding Use: 10 s in a round with others
  (decided 2027-01-02), shorter when playing alone. A friend at the cell makes it four times as
  quick. A guard player who stays and looks at the cell makes it four times as slow, so guards
  choose: hunt the others, or keep the one they have. Against computer guards you crawl out where you
  started, by the van; against guard players, out of whichever vent is furthest from every guard.
  Alone, the third time you are caught the round is lost (the fifth in a heist); a crew loses when
  everybody is in the cell at once. (From a newcomer's playtest: 90 s in the cell with nothing to do,
  and caught again right outside it.)
- For the first 10 s the guards see only half as far.
- Everybody is paid for a round: $25 for a minute of it, $25 for winning, and 2% of what they made
  themselves, as a thief or as a guard.
- "Tougher" is an alarm level from 1 to 5: faster guards that see further, and one more guard at
  levels 3 and 5.
- A guard grabs you for 0.75 s before it is the cell. A ready rewind, or a friend's shove on that
  guard, gets you out. (From a newcomer's playtest: catches felt instant.)
- A shove needs 4 s before the next one; a Bruiser flattens a guard only at a sprint, every 6 s.
- Giving up asks twice.
- Guard players wait 8 s (a head start), have keys to the locked doors, can't come within 4 tiles of
  the van, and lie down for 2.5 s when shoved. The freeze shot flies 10 tiles, half a second
  after the key; its aim settles a quarter of a second before, so a sidestep gets out of it.
- A catch is worth $400 (a gold bar), and the guards split 15% of what is left in the building. 1 guard for 2 or 3
  players, 2 guards from 4 on. Neither side sees the other's name tags or pings through walls.
- Guards win a round with 3 catches per thief and 2 per guard player (5 with two players, 10 with four, 16
  with six), not when the cell is full once: that
  ended rounds in 15-40 s. Guards may stand at
  the cell: nobody comes out there. Thieves need 40% of the usual goal, 32% against two
  guards (bots then win 5, 7 and 4 of 8 rounds with two, four and six players): watch this with real players.
- Something to hunt: a thief who sprints leaves paw prints only guards see, from 1 s after the step and for
  8 s (walking leaves none, and neither does a Sneak). After 10 s without any clue a guard hears in which part of the building
  somebody is. Still never the exact place. (From a newcomer's playtest: with nobody in sight there was
  nothing to do, and standing by the van won the round.)
- The van fills up with sacks and gold bars as loot comes in. H on the result page opens the wardrobe.
- "Clues only" holds for everything on a guard's screen: no name tags, sprint rings or footstep dust
  of thieves who are out of sight.
- Tab (held) is a map of the building: your own side, the loot that is left (a guard sees where it
  started), and for guards the clues. The other side is never on it.
- Freezing a thief a mate then catches is worth $200 to the one who froze them.
- No standoff at the van: a thief around it for more than 10 s is fair game there, and a guard who
  waits within 6 tiles of it for more than 8 s can't catch until they have been away. A thief in sight
  stops that clock (a chase isn't waiting), and a guard may cross the line for a thief who was frozen near it. The line guards
  can't cross is drawn on the floor. (From a newcomer's playtest: a round stood still for 4 minutes.)
- A thief is warned of a guard player behind them or about to shoot, if nothing stands between them.
- After a rewind no guard can grab you for 1.5 s; a thawed thief can't be frozen again for 3 s.
  While a thief is safe they can't shove or charge a guard player either, and a freeze shot wasted on
  one costs the guard 3 s, not 20. (From a newcomer's playtest: guards were flattened by thieves they
  couldn't touch.)
- Three silly things in the wardrobe are free from the start: the traffic cone, the cardboard box
  and the disguise. (From the same playtest: a new player could only change colour.)
- Rooms hold six (the Rush only, two guard); a heist still takes four.
- The live site keeps the loop game until the user has tried the new Rush and likes it.

## Still to ask

How a freeze looks on the thief's screen, what
happens when a player leaves, hats and money in the new modes, whether the intro story changes.

## Decided on 2 January 2027

- The game is called Take It Back everywhere, and the repository moves to YHang777/TakeItBack.
  The save folder keeps its old name ("Echo Loop") so nobody loses anything.
- Second heist: the museum at night, with a huge statue that two raccoons carry together. Alone you
  drag it slowly.
