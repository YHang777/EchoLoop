class_name Levels
extends RefCounted
## Level data. Each map is 32 x 17 tiles.
##
## Design rule: every heist needs MORE people at the same moment than you have
## (usually 3). Two players can't do it in one loop; with last loop's ghosts
## holding plates for you, you can. Solo players need one loop per person.
##
## Fixed characters:
##   #  wall          .  floor        ~  chasm (blocks people, items fly over it)
##   1  spawn A       2  spawn B      X  exit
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
## Guards walk back and forth along "path" (tile coords) on a fixed timetable.
## Cameras sweep between "from" and "to" degrees (0 = east, 90 = south) and
## switch off while channel "ch" is on.


static func all() -> Array:
	return [
		{
			"name": "1. Hold the Doors",
			"hint": "Two vault doors stay open only while someone stands on their plates, and you're only 2.\nThe safe is easier with a SPOTTER at the green TERMINAL guiding the cracker.\nTaking anything valuable calls the police (20 s). F with empty hands shoves; E snatches loot from anyone.",
			"goal": "Get the $ LOOT out through the green EXIT",
			"theme": "bank",
			"signs": ["TELLERS: CLOSED", "VAULT HOURS: NEVER", "PLEASE WAIT HERE", "SMILE! :)", "NO LOITERING", "FREE PENS (NOT REALLY)"],
			"loop_seconds": 45,
			"police_seconds": 20,
			"max_loops": 6,
			"par": 2,
			"par_solo": 3,
			"map": [
				"################################",
				"#.......#..........c...........#",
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
				"d": {"type": "door", "ch": 1},
				"q": {"type": "plate", "ch": 2},
				"e": {"type": "door", "ch": 2},
			},
			"guards": [],
			"cameras": [],
		},
		{
			"name": "2. Over the Gap",
			"hint": "The button opens the gap door for only 2.5 s. The vault laser is off only while someone holds the plate.\nThe key starts on the wrong side of the chasm (you can throw things over it).\nThe TERMINAL is far from the safe: who spots, who cracks, who holds?",
			"goal": "Get the $ LOOT out through the green EXIT",
			"theme": "docks",
			"signs": ["MIND THE GAP", "DO NOT THROW KEYS", "FRAGILE", "THIS SIDE UP", "CAUTION: VERY DEEP HOLE", "DOCK 7"],
			"loop_seconds": 50,
			"police_seconds": 20,
			"max_loops": 6,
			"par": 2,
			"par_solo": 3,
			"map": [
				"################################",
				"#.............................c#",
				"#.1..........K.................#",
				"#.....................C........#",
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
				"T": {"type": "door", "ch": 1},
				"q": {"type": "plate", "ch": 2},
				"=": {"type": "laser", "ch": 2},
			},
			"guards": [],
			"cameras": [],
		},
		{
			"name": "3. Eyes Everywhere",
			"hint": "A lever, two plates, a guard and a camera. Work out what each one does.\nGuards and cameras catch ghosts too: a caught crewmate is CUFFED until someone frees them (E), and the police are called.\nThe ? fills while you're watched. Stay out of the light.",
			"goal": "Get the $ LOOT out through the green EXIT",
			"theme": "museum",
			"signs": ["PLEASE DO NOT TOUCH", "MODERN ART (?)", "GIFT SHOP ->", "NO FLASH PHOTOGRAPHY", "PRICELESS. PROBABLY.", "QUIET PLEASE"],
			"loop_seconds": 55,
			"police_seconds": 20,
			"max_loops": 8,
			"par": 2,
			"par_solo": 3,
			"map": [
				"################################",
				"#.....#.c........#.............#",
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
				"#.....#............c.#.........#",
				"################################",
			],
			"legend": {
				"s": {"type": "lever", "ch": 2},
				"q": {"type": "plate", "ch": 3},
				"=": {"type": "laser", "ch": 3},
				"r": {"type": "plate", "ch": 4},
				"d": {"type": "door", "ch": 4},
			},
			"guards": [
				{"path": [[16, 7], [16, 10]], "speed": 1.2, "range": 4.0, "fov": 70.0},
			],
			"cameras": [
				{"cell": [30, 7], "from": 150.0, "to": 210.0, "period": 5.0, "range": 7.0, "fov": 40.0, "ch": 2},
			],
		},
	]
