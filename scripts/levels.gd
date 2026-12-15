class_name Levels
extends RefCounted
## Level data. Maps can be any size (the first three are 32 x 17, heist 4 is 52 x 30).
##
## Design rule: the busiest moment of every heist needs one more body than the crew
## has live (solo: three). Crews of 2-4 can't do it in one loop; with last loop's
## ghosts holding plates for you, you can. Solo players need one loop per body.
## Crew-tagged parts ("crew", "crew_ch", per-crew "hands") add one holder per extra
## live player, so this holds for 1-4 players (tests/run_tests.gd ref_plans()).
## Timing target (reference bot plans, tests/playtest/balance.gd): 6-9 s of slack for
## cracking the safe and 3-6 s of police time left at the escape.
##
## Fixed characters:
##   #  wall          .  floor        ~  chasm (blocks people, items fly over it)
##   1  spawn A       2  spawn B      3  spawn C      4  spawn D      X  exit
##   K  key           $  loot         L  locked door (opened with a key)
##   c  coin (collected by touch, for score)
##   G  gold bar (bonus $400, very heavy)   J  diamond (bonus $250, light)
##   C  security terminal: while someone else stands here, the safe cracker can
##      see the sweet spots (otherwise they crack blind)
## The $ loot sits in a safe: crack it with the lock-picking puzzle. Taking any
## valuable sets off the alarm: the police arrive "police_seconds" later.
## Every other character is looked up in the level's "legend":
##   plate  - channel is on while someone (live or ghost) stands on it
##   button - channel is on for N seconds after being pressed
##   lever  - toggles the channel on/off
##   door   - open while its channel is on (invert: closed while on)
##   laser  - triggers the alarm on touch; switched off while its channel is on
##   (co-op mechanisms, docs/COOP_DESIGN.md section B)
##   dualkey   - key console slot: when every slot of a channel is turned within
##               "window" seconds of each other, the channel latches on
##   keypad    - "code" digits typed in (input bits): right code latches the channel,
##               "strikes" wrong codes call the police
##   monitor / note - show digits "digits" of a code, readable only up close
##   wheel_hub - vault wheel: spins while "hands" (per crew size) hold E on its
##               wheel_spoke cells; after "spin_s" seconds the channel latches
##   vent      - leg-up vent in a wall: a crewmate braces (hold E facing it), you
##               press E and climb through to "to" (crawl cells: slow, unseen)
##   deadman   - pressure plate that keeps its channel on while occupied; once
##               stepped on, leaving it empty for "grace" s trips the alarm and
##               locks the channel off for the loop
## Options on any entry:
##   "latch": true       the channel stays on once it has been on
##   "ch": [1, 2]        (doors, lasers) open / off only while ALL channels are on
##   "crew_ch": {"3": [1, 3], "4": [1, 3, 4]}   (doors, lasers) channels for bigger crews
##   "hold": true        (levers) spring lever: on only while someone holds E at it
##   "crew": [min, max]  only exists for that crew size (live players, 1-4)
##   "secret": true, "tell": "seam" | "scratch" | "draft"   looks like scenery until found
##   "variant": [[x, y], ...]   seeded: sits at one of these cells for the attempt
##   talk      - Small Talk spot (a hatch in a wall or a desk): hold E there facing guard
##               "guard" (index) and he turns to chat, ignoring the talker, for up to
##               "patience" seconds per loop
##   crate     - heavy crate: two crew holding E on opposite sides lift it; it blocks
##               sight and never presses plates; "value" $ when carried onto an exit
## Level-wide "variants" (seeded per attempt, Level._apply_variants): "vault": [[x, y], ...]
## moves the $ safe; "guards" / "cameras": [[...], [...]] pick one list. Every variant
## has a bot test (tests/run_tests.gd _variant_tests).
## Guards: "path" (patrol) or "post" + "face" (posted, degrees); "smart": true (default for
## posted ones) makes him investigate noises within "hear" tiles and half-seen intruders.
## Wall-mounted parts (keys, keypads, vents, buttons) set into a wall line become
## part of the wall and are used from the open side.## Guards walk back and forth along "path" (tile coords) on a fixed timetable.
## Cameras sweep between "from" and "to" degrees (0 = east, 90 = south) and
## switch off while channel "ch" is on.


static func all() -> Array:
	return [
		{
			"name": "1. Hold the Doors",
			"hint": "Intel: the vault's inner doors are wired straight into the floor of the old building. Follow the wiring.\nThe safe's tumblers are a lot easier with someone in Security reading them out.\nThe silent alarm goes the moment anything valuable leaves its spot.",
			"goal": "Get the $ LOOT out through the green EXIT",
			"theme": "bank",
			"signs": ["TELLERS: CLOSED", "VAULT HOURS: NEVER", "PLEASE WAIT HERE", "SMILE! :)", "NO LOITERING", "FREE PENS (NOT REALLY)"],
			"loop_seconds": 37,
			"police_seconds": 17,
			"max_loops": 6,
			"par": 2,
			"par_solo": 3,
			"map": [
				"################################",
				"#.......#.r........c..........s#",
				"#.1.....#......................#",
				"#.......#.....#########........#",
				"#.2.....#.....#.c..$.J#.....C..#",
				"#.......#.....#.G.....#........#",
				"#.......#.....####e####........#",
				"#.......#.....#.......#........#",
				"#.......#.....####d####........#",
				"#..............................#",
				"#..............................#",
				"#.......#......................#",
				"#.......####################.###",
				"#.p.....#..........X.....q.....#",
				"#.......#.....................c#",
				"#.......#.c....................#",
				"################################",
			],
			"legend": {
				"p": {"type": "plate", "ch": 1},
				"d": {"type": "door", "ch": 1, "crew_ch": {"3": [1, 3]}},
				"q": {"type": "plate", "ch": 2},
				"e": {"type": "door", "ch": 2, "crew_ch": {"4": [2, 4]}},
				"r": {"type": "plate", "ch": 3, "crew": [3, 4]},
				"s": {"type": "plate", "ch": 4, "crew": [4, 4]},
			},
			"guards": [],
			"cameras": [
				{"cell": [21, 7], "from": 140.0, "to": 260.0, "period": 6.0, "range": 5.0, "fov": 50.0},
			],
			"variants": {
				"vault": [[19, 4], [17, 4], [20, 5]],
				"cameras": [
					[{"cell": [21, 7], "from": 140.0, "to": 260.0, "period": 6.0, "range": 5.0, "fov": 50.0}],
					[{"cell": [15, 7], "from": -80.0, "to": 40.0, "period": 5.0, "range": 5.0, "fov": 50.0}],
				],
			},
		},
		{
			"name": "2. Over the Gap",
			"hint": "Intel: the dock foreman bricked up the old service passage, but he hates walking. Listen for the gate motor.\nThe vault key was left on the wrong side of the water. Dockers throw everything.\nThe security desk is a long way from the strongroom.",
			"goal": "Get the $ LOOT out through the green EXIT",
			"theme": "docks",
			"signs": ["MIND THE GAP", "DO NOT THROW KEYS", "FRAGILE", "THIS SIDE UP", "CAUTION: VERY DEEP HOLE", "DOCK 7"],
			"loop_seconds": 48,
			"police_seconds": 22,
			"max_loops": 6,
			"par": 2,
			"par_solo": 3,
			"map": [
				"################################",
				"#......s......................c#",
				"#.1..........K.................#",
				"#................r....C........#",
				"#.2............................#",
				"#..........................b...#",
				"#...................c..........#",
				"##T#~~~~~~~~~~~~~~~~~~~~~~~~~~~#",
				"##.#~~~~~~~~~~~~~~~~~~~~~~~~~~~#",
				"##.#~~~~~~~~~~~~~~~~~~~~~~~~~~~#",
				"#..............................#",
				"#..............................#",
				"#.................######L#######",
				"#.................#.......#..c.#",
				"#..X......q.......#...J...=.$..#",
				"#....c............#.......#...G#",
				"################################",
			],
			"legend": {
				"b": {"type": "button", "ch": 1, "seconds": 2.5},
				"T": {"type": "door", "ch": 1, "crew_ch": {"3": [1, 3], "4": [1, 3, 4]}, "secret": true, "tell": "seam"},
				"q": {"type": "plate", "ch": 2},
				"=": {"type": "laser", "ch": 2},
				"r": {"type": "plate", "ch": 3, "crew": [3, 4]},
				"s": {"type": "plate", "ch": 4, "crew": [4, 4]},
			},
			"guards": [
				{"path": [[16, 10], [16, 15]], "speed": 1.2, "range": 4.0, "fov": 70.0},
			],
			"cameras": [],
			"variants": {
				"vault": [[28, 14], [27, 13], [29, 15]],
				"guards": [
					[{"path": [[16, 10], [16, 15]], "speed": 1.2, "range": 4.0, "fov": 70.0}],
					[{"path": [[16, 10], [16, 15]], "speed": 1.2, "range": 4.0, "fov": 70.0, "offset": 5.0}],
				],
			},
		},
		{
			"name": "3. Eyes Everywhere",
			"hint": "Intel: the curator wired every gadget to its own switch, and he likes them colour-matched.\nThe night guard walks the same line every night, and he comes running at footsteps. He catches echoes too.\nStay out of the light.",
			"goal": "Get the $ LOOT out through the green EXIT",
			"theme": "museum",
			"signs": ["PLEASE DO NOT TOUCH", "MODERN ART (?)", "GIFT SHOP ->", "NO FLASH PHOTOGRAPHY", "PRICELESS. PROBABLY.", "QUIET PLEASE"],
			"loop_seconds": 45,
			"police_seconds": 21.5,
			"max_loops": 8,
			"par": 2,
			"par_solo": 3,
			"map": [
				"################################",
				"#.....#.c........#...........u.#",
				"#.1...#....s.....#...#######...#",
				"#.....#..........#...#c.$.J#...#",
				"#.2...#..........#...###=###...#",
				"#.....####..######...#G...c#...#",
				"#.....#..............###d###...#",
				"#.....#........................#",
				"#..............................#",
				"#.....#........................#",
				"#.....#.............c..........#",
				"#.....#####.##########.#########",
				"#..X..#..............#.........#",
				"#.....#.......q...........r....#",
				"#.....#..............#........C#",
				"#.....#.t..........c.#.........#",
				"################################",
			],
			"legend": {
				"s": {"type": "lever", "ch": 2},
				"q": {"type": "plate", "ch": 3},
				"=": {"type": "laser", "ch": 3, "crew_ch": {"4": [3, 6]}},
				"r": {"type": "plate", "ch": 4},
				"d": {"type": "door", "ch": 4, "crew_ch": {"3": [4, 5]}},
				"t": {"type": "plate", "ch": 5, "crew": [3, 4]},
				"u": {"type": "plate", "ch": 6, "crew": [4, 4]},
			},
			# the night guard is a smart one: he hears running within 3 tiles and walks over to look
			"guards": [
				{"path": [[16, 7], [16, 10]], "speed": 1.2, "range": 4.0, "fov": 70.0, "smart": true, "hear": 3.0},
			],
			"cameras": [
				{"cell": [30, 7], "from": 150.0, "to": 210.0, "period": 5.0, "range": 7.0, "fov": 40.0, "ch": 2},
			],
			"variants": {
				"vault": [[24, 3], [23, 3], [25, 3]],
				"guards": [[{"path": [[16, 7], [16, 10]], "speed": 1.2, "range": 4.0, "fov": 70.0, "smart": true, "hear": 3.0}], [{"path": [[16, 7], [16, 10]], "speed": 1.2, "range": 4.0, "fov": 70.0, "smart": true, "hear": 3.0, "offset": 2.0}]],
				"cameras": [
					[{"cell": [30, 7], "from": 150.0, "to": 210.0, "period": 5.0, "range": 7.0, "fov": 40.0, "ch": 2}],
					[{"cell": [30, 9], "from": 170.0, "to": 230.0, "period": 4.0, "range": 7.0, "fov": 40.0, "ch": 2}],
				],
			},
		},
		{
			"name": "4. The Harbour Exchange",
			"hint": "Intel: the vault is on a two-man rule, and the wheel is heavier than it looks.\nSecurity never remembers the codes: half is on a screen, half on a note somewhere upstairs.\nThe loading-bay crew used to slip in and out of the vault. Nobody ever saw how.",
			"goal": "Get the $ LOOT out through an EXIT",
			"theme": "bank",
			"signs": ["TWO-PERSON RULE", "HARBOUR EXCHANGE EST. 1891", "NO BOATS IN THE LOBBY", "LOADING BAY ->",
				"WET FLOOR (ALWAYS)", "QUEUE HERE", "BACK IN 5 MIN", "ROPE IS NOT A TOY"],
			"loop_seconds": 60,
			"police_seconds": 11,
			"max_loops": 6,
			"par": 2,
			"par_solo": 3,
			"peak": {"1": 3, "2": 3, "3": 4, "4": 5},
			"map": [
				"####################################################",
				"#...........##.............##......................#",
				"#...........##...M.........##..N...................#",
				"#..1.2......V_.............##......................#",
				"#...........##.....................................#",
				"#..3.4......##.............##......................#",
				"#...........##.c.........q.##..c...................#",
				"#...........##.............##......................#",
				"#...........########.###############################",
				"#...........##.....................#################",
				"#...........##.....................#...............#",
				"#..................................#...............#",
				"#...........##.....................k...............#",
				"#...........##.....................#...............#",
				"#X..........##.....................d...............#",
				"#...........##......c..............#...............#",
				"#...........##.....................#...............#",
				"#...........##.....................###y####e##n#y###",
				"#..................................#..............C#",
				"#...........##.....................#...............#",
				"######.#######.....................#...............#",
				"#...........############.#############v######.######",
				"#...........##.....................#.....#.........#",
				"#...........##.....................#...P.#...w.....#",
				"#...........##.....................#.....#..wOw....#",
				"#.............................c....#.....#...w.....#",
				"#...........##.....................s..$..###########",
				"#........c..##.....................#.....D......G.J#",
				"#...........##...................X.#....!#........c#",
				"#####################################h##############",
			],
			"legend": {
				"V": {"type": "vent", "to": [13, 3], "secret": true, "tell": "draft"},
				"_": {"type": "crawl"},
				"M": {"type": "monitor", "code": "vault", "digits": [0, 1]},
				"N": {"type": "note", "code": "vault", "digits": [2, 3]},
				"k": {"type": "keypad", "code": "vault", "ch": 1, "len": 4, "strikes": 2},
				"d": {"type": "door", "ch": 1, "latch": true},
				"y": {"type": "dualkey", "ch": 2, "window": 0.5},
				"e": {"type": "door", "ch": 2, "latch": true},
				"n": {"type": "talk", "guard": 1, "patience": 16},
				"P": {"type": "crate", "value": 800},
				"O": {"type": "wheel_hub", "ch": 3, "spin_s": 5.0, "hands": {"1": 2, "2": 2, "3": 3, "4": 4}},
				"w": {"type": "wheel_spoke"},
				"v": {"type": "door", "ch": 3, "latch": true},
				"q": {"type": "plate", "ch": 5, "crew": [3, 4]},
				"!": {"type": "deadman", "ch": 7, "grace": 0.2},
				"D": {"type": "door", "ch": 7},
				"s": {"type": "door", "ch": 6, "latch": true, "secret": true, "tell": "seam"},
				"h": {"type": "button", "ch": 6, "seconds": 1.0, "secret": true, "tell": "scratch", "variant": [[37, 29], [39, 29]]},
			},
			"guards": [
				{"path": [[16, 15], [31, 15]], "speed": 1.4, "range": 4.0, "fov": 70.0},
				# the wheel-room guard: posted in front of its doorway. Chat him up through the hatch above him.
				{"post": [46, 19], "face": 90.0, "range": 8.0, "fov": 80.0, "smart": false},
			],
			"cameras": [
				{"cell": [14, 9], "from": -10.0, "to": 80.0, "period": 5.0, "range": 7.0, "fov": 40.0},
				{"cell": [50, 20], "from": 225.0, "to": 285.0, "period": 6.0, "range": 8.0, "fov": 45.0, "ch": 5, "crew": [3, 4]},
			],
			"variants": {
				"vault": [[39, 26], [38, 24], [40, 27]],
				"guards": [
					[{"path": [[16, 15], [31, 15]], "speed": 1.4, "range": 4.0, "fov": 70.0},
						{"post": [46, 19], "face": 90.0, "range": 8.0, "fov": 80.0, "smart": false}],
					[{"path": [[16, 13], [31, 13]], "speed": 1.4, "range": 4.0, "fov": 70.0, "offset": 7.0},
						{"post": [46, 19], "face": 90.0, "range": 8.0, "fov": 80.0, "smart": false}],
				],
				"cameras": [
					[{"cell": [14, 9], "from": -10.0, "to": 80.0, "period": 5.0, "range": 7.0, "fov": 40.0},
						{"cell": [50, 20], "from": 225.0, "to": 285.0, "period": 6.0, "range": 8.0, "fov": 45.0, "ch": 5, "crew": [3, 4]}],
					[{"cell": [50, 4], "from": 150.0, "to": 210.0, "period": 5.0, "range": 7.0, "fov": 40.0},
						{"cell": [50, 20], "from": 225.0, "to": 285.0, "period": 6.0, "range": 8.0, "fov": 45.0, "ch": 5, "crew": [3, 4]}],
				],
			},
		},
	]
