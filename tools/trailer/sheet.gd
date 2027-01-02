extends RefCounted
## The trailer's cue sheet: the one source of truth for the picture (trailer.gd), the score
## (music.gd) and the subtitles. Everything is in BEATS at 112.5 BPM, so one beat is exactly
## 32 frames at 60 fps and every cut lands on a frame boundary of the beat grid.
##
## SHOTS: "id", "b" start beat, "n" length in beats, "act" what plays (trailer.gd _s_<act> sets
## it up, _f_<act> runs per frame), "hud" none | fast | all, "in" transition at the cut
## (cut | flash | whip | punch | rewind | fade), "caps" on-screen text [beat, len, text, style],
## "sfx" game / score sounds laid under the music [beat, name, dB].
## Caption styles: kinetic (lower-left, word by word), big (centre statement), echo (cyan, with
## trailing echoes), tag (small chip, top-left), stamp (huge centre slam), title, end.

const BPM := 112.5
const FPS := 60
const BEAT_F := 32                      # frames per beat (60 * 60 / 112.5)
const SR := 48000
const END_BEAT := 164                   # the film (and the score) end here: 87.47 s

## Score sections in bars (4 beats): [name, first bar, bars]
const SECTIONS := [
	["intro", 0, 5], ["title", 5, 2], ["verse", 7, 3], ["rewind", 10, 1], ["drop1", 11, 4],
	["montage", 15, 8], ["breakdown", 23, 2], ["build", 25, 2], ["drop2", 27, 4], ["hideout", 31, 3],
	["players", 34, 2], ["end", 36, 5],
]

const SHOTS := [
	# ---- cold open: the story intro (letterboxed, its own captions)
	{"id": "st_harbour", "b": 0, "n": 5, "act": "story", "film": ["harbour", 1.25, 1.0], "in": "fade"},
	{"id": "st_tv", "b": 5, "n": 5, "act": "story", "film": ["tv_badge", 0.55, 1.0], "in": "cut"},
	{"id": "st_echo", "b": 10, "n": 5, "act": "story", "film": ["echo", 0.75, 1.0], "in": "cut",
		"sfx": [[0.0, "shimmer", -10.0]]},
	{"id": "st_crew", "b": 15, "n": 5, "act": "story", "film": ["crew", 0.7, 1.0], "in": "cut",
		"sfx": [[0.95, "shimmer", -12.0], [2.45, "shimmer", -14.0]]},
	# ---- title sting
	{"id": "title", "b": 20, "n": 8, "act": "title", "in": "flash",
		"caps": [[2.0, 5.6, "A co-op time-loop heist", "subtitle"]]},
	# ---- the problem: one body short
	{"id": "short_wheel", "b": 28, "n": 6, "act": "short_wheel", "in": "cut",
		"caps": [[0.0, 5.8, "Every heist needs|*more hands*|than you have.", "big"]]},
	{"id": "short_talk", "b": 34, "n": 4, "act": "short_talk", "in": "cut",
		"caps": [[0.5, 3.4, "Always one body *short.*", "kinetic"]], "sfx": [[0.6, "chat", -12.0]]},
	{"id": "short_clock", "b": 38, "n": 2, "act": "short_clock", "hud": "all", "in": "whip"},
	# ---- the rewind and the echoes
	{"id": "rewind", "b": 40, "n": 4, "act": "rewind", "in": "rewind",
		"caps": [[0.6, 3.3, "...so bring your past selves.", "echo"]], "sfx": [[0.0, "rewind", -4.0]]},
	{"id": "wheel_win", "b": 44, "n": 8, "act": "wheel_win", "in": "flash",
		"caps": [[0.0, 7.8, "LOOP 2  ·  2 LIVE + 2 ECHOES", "tag"], [0.5, 7.3, "Your echoes|repeat *every move.*", "kinetic"]],
		"sfx": [[5.0, "creak", -8.0], [7.2, "clunk", -6.0]]},
	{"id": "notes", "b": 52, "n": 4, "act": "notes", "in": "cut",
		"caps": [[0.25, 3.6, "Plan with *pings*|and *echo notes.*", "kinetic"]],
		"sfx": [[0.5, "note_bounce", -10.0], [1.5, "ping_guard", -8.0]]},
	{"id": "tablet_top", "b": 56, "n": 2, "act": "tablet_top", "in": "punch",
		"caps": [[0.25, 3.6, "Scout the *map.*", "kinetic"]]},
	{"id": "tablet_ui", "b": 58, "n": 2, "act": "tablet_ui", "hud": "all", "in": "whip"},
	# ---- montage: one co-op device every two beats
	{"id": "code_pad", "b": 60, "n": 2, "act": "code_pad", "hud": "fast", "in": "punch",
		"caps": [[0.1, 1.85, "Split the *code.*", "kinetic"]],
		"sfx": [[0.0, "beep", -10.0], [0.5, "beep", -10.0], [1.0, "beep", -10.0], [1.5, "beep", -10.0], [1.75, "code_ok", -8.0]]},
	{"id": "legup", "b": 62, "n": 2, "act": "legup", "in": "whip",
		"caps": [[0.1, 1.85, "Give a *leg-up.*", "kinetic"]], "sfx": [[0.5, "climb", -6.0]]},
	{"id": "talk", "b": 64, "n": 2, "act": "talk", "in": "whip",
		"caps": [[0.1, 1.85, "Distract the *guard.*", "kinetic"]], "sfx": [[0.1, "chat", -10.0]]},
	{"id": "dualkey_b", "b": 66, "n": 2, "act": "dualkey_b", "in": "whip",
		"caps": [[0.1, 1.85, "Turn both *keys.*", "kinetic"]], "sfx": [[0.0, "keyturn", -4.0], [0.05, "keyturn", -6.0], [0.3, "door", -8.0]]},
	{"id": "plate", "b": 68, "n": 2, "act": "plate", "in": "whip",
		"caps": [[0.1, 1.85, "Hold the *door.*", "kinetic"]], "sfx": [[0.1, "hum", -14.0]]},
	{"id": "lockpick", "b": 70, "n": 2, "act": "lockpick", "hud": "all", "in": "punch",
		"caps": [[0.1, 1.85, "Crack the *safe.*", "kinetic"]],
		"sfx": [[0.5, "click", -4.0], [1.0, "click", -4.0], [1.5, "click", -4.0], [1.75, "unlock", -6.0]]},
	# ---- heist twists: one rule on top of a dealt job
	{"id": "tw_pup", "b": 72, "n": 4, "act": "tw_pup", "hud": "all", "in": "flash",
		"caps": [[0.0, 3.9, "HEIST TWIST  ·  GUARD PUP", "tag"], [0.25, 3.6, "A *guard pup*|sniffs out your trail.", "kinetic"]],
		"sfx": [[1.0, "sniff", -8.0], [2.5, "sniff", -10.0]]},
	{"id": "tw_power", "b": 76, "n": 4, "act": "tw_power", "hud": "all", "in": "whip",
		"caps": [[0.0, 3.9, "HEIST TWIST  ·  POWER CUT", "tag"], [0.25, 3.6, "The *lights* go out.", "kinetic"]],
		"sfx": [[1.0, "power_off", -4.0]]},
	{"id": "tw_move", "b": 80, "n": 4, "act": "tw_move", "hud": "all", "in": "whip",
		"caps": [[0.0, 3.9, "HEIST TWIST  ·  MOVING SAFE", "tag"], [0.25, 3.6, "The *safe* moves.", "kinetic"]],
		"sfx": [[1.0, "carry", -8.0], [2.0, "clunk", -8.0]]},
	{"id": "tw_bonus", "b": 84, "n": 4, "act": "tw_bonus", "hud": "all", "in": "whip",
		"caps": [[0.0, 3.9, "HEIST TWIST  ·  BONUS ROOM", "tag"], [0.25, 3.6, "A *bonus room* opens.", "kinetic"]],
		"sfx": [[1.0, "door", -6.0]]},
	{"id": "guard", "b": 88, "n": 4, "act": "guard", "in": "punch",
		"caps": [[0.25, 3.6, "Don't get *seen.*", "kinetic"]], "sfx": [[0.4, "huh", -8.0]]},
	# ---- breakdown: cuffed, rescued, and the recap of what went wrong
	{"id": "cuffed", "b": 92, "n": 2, "act": "cuffed", "in": "cut",
		"caps": [[0.5, 1.45, "Get *cuffed?*", "kinetic"]], "sfx": [[0.5, "alarm", -12.0]]},
	{"id": "rescue", "b": 94, "n": 2, "act": "rescue", "in": "cut",
		"caps": [[0.25, 1.7, "Get *rescued.*", "kinetic"]], "sfx": [[1.0, "unlock", -8.0]]},
	{"id": "recap", "b": 96, "n": 4, "act": "recap", "hud": "all", "in": "cut",
		"caps": [[0.5, 3.4, "Busted? See *what went wrong.*", "kinetic_hi"]], "sfx": [[0.0, "catch", -8.0]]},
	# ---- build: the grab and the alarm
	{"id": "grab", "b": 100, "n": 4, "act": "grab", "in": "cut",
		"caps": [[0.25, 1.75, "Grab the *loot.*", "kinetic"], [2.0, 2.0, "ALARM", "stamp_red"]],
		"sfx": [[2.0, "grab", -6.0], [2.0, "alarm", -6.0]]},
	{"id": "police", "b": 104, "n": 4, "act": "police", "hud": "all", "in": "cut",
		"sfx": [[0.0, "siren", -10.0], [2.0, "siren", -12.0]]},
	# ---- drop: the escape
	{"id": "run1", "b": 108, "n": 4, "act": "run1", "in": "flash", "caps": [[0.0, 3.0, "RUN.", "stamp"]]},
	{"id": "run2", "b": 112, "n": 4, "act": "run2", "in": "whip"},
	{"id": "run3", "b": 116, "n": 4, "act": "run3", "in": "punch"},
	{"id": "escaped", "b": 120, "n": 4, "act": "escaped", "in": "flash",
		"caps": [[0.0, 3.9, "ESCAPED", "stamp_good"]], "sfx": [[0.0, "win", -6.0]]},
	# ---- results, the Daily Job, the hideout
	{"id": "results", "b": 124, "n": 3, "act": "results", "hud": "all", "in": "whip",
		"caps": [[0.1, 2.85, "Earn *stars.*|Beat your *record.*", "kinetic_mid"]],
		"sfx": [[0.5, "star_lo", -8.0], [0.85, "star_mid", -8.0], [1.2, "star_hi", -8.0], [2.1, "record_new", -8.0]]},
	{"id": "daily", "b": 127, "n": 3, "act": "daily", "in": "whip",
		"caps": [[0.1, 2.85, "A new *Daily Job* every day.", "kinetic"]], "sfx": [[0.2, "ui_tab", -12.0]]},
	{"id": "lobby", "b": 130, "n": 6, "act": "lobby", "in": "whip",
		"caps": [[0.1, 2.8, "Win *trophies* and *hats.*", "kinetic"], [3.0, 2.95, "Hang out. *Ready up.*", "kinetic"]],
		"sfx": [[0.4, "trophy_card", -10.0], [1.6, "emote_party", -10.0], [3.4, "ready_on", -10.0], [3.9, "ready_on", -11.0],
			[4.4, "ready_on", -11.0], [4.5, "count_beep", -10.0]]},
	# ---- the crew, and the browser
	{"id": "players4", "b": 136, "n": 4, "act": "players4", "in": "flash",
		"caps": [[0.25, 3.7, "*1–4* players, online *or* solo", "kinetic"]]},
	{"id": "phone", "b": 140, "n": 4, "act": "phone", "hud": "all", "in": "punch",
		"caps": [[0.25, 3.7, "Play free in your *browser.*", "kinetic"]]},
	# ---- end card
	{"id": "endcard", "b": 144, "n": 20, "act": "endcard", "in": "flash"},
]


static func beat_s(b: float) -> float:
	return b * 60.0 / BPM


static func beat_frame(b: float) -> int:
	return int(round(b * BEAT_F))


static func total_frames() -> int:
	return END_BEAT * BEAT_F


static func shot_at_frame(f: int) -> int:
	for i in range(SHOTS.size() - 1, -1, -1):
		if f >= int(SHOTS[i]["b"]) * BEAT_F:
			return i
	return 0


## Every on-screen line as [start s, end s, text] (for the .srt).
static func subtitle_lines() -> Array:
	var out: Array = []
	for sh in SHOTS:
		for c in sh.get("caps", []):
			var st: String = c[3]
			if st == "tag" or float(c[0]) < 0.0:
				continue
			var txt := String(c[2]).replace("*", "").replace("|", " ")
			out.append([beat_s(float(sh["b"]) + float(c[0])), beat_s(float(sh["b"]) + float(c[0]) + float(c[1])), txt])
	# the story intro's own captions (cinematic.gd), and the end card
	out.append([beat_s(0) + 0.15, beat_s(5) - 0.05, "In Port Veyra, Aurum Bank never loses."])
	out.append([beat_s(6.5), beat_s(10) - 0.05, "They've been cheating time."])
	out.append([beat_s(11), beat_s(15) - 0.05, "...wait. I've done this before."])
	out.append([beat_s(15.3), beat_s(20) - 0.05, "Then we cheat back. Every loop, one more of us."])
	out.append([beat_s(20.2), beat_s(27.6), "ECHO LOOP"])
	out.append([beat_s(145), beat_s(END_BEAT) - 0.3, "ECHO LOOP. Play free in your browser: yhang777.github.io/TakeItBack"])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out
