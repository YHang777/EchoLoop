class_name GuardVoice
extends RefCounted
## Guard voice barks and boots (docs/AUDIO.md "Sound pass 2"). Presentation only: it reads
## level.guards (state, alert_t, sleep_t) and the crew's cuffs, and never writes anything; its
## own RNG and clock. Sfx asks it ten times a second what to say (tick) and plays the answer.
##
## A guard type speaks with a VOICE SET: a small table "bark key -> Sfx event". Keys:
##   idle    humming / whistling to himself on his beat (now and then, only near you)
##   sus     "Hm?" (a "?" starting; the sim's own "huh" is routed here, with this guard's voice)
##   hey     "Hey!" (a "!": he spotted someone, or the alarm went)
##   search  a mutter while he looks around (investigate / look / sweep)
##   giveup  a sigh as he gives up and heads back
##   gotcha  "Ha-ha!" standing over a cuffed crewmate
##   talk    nattering to a colleague, or calling one in for a team search
##   sleep   a snore while napping (darted, a Snoozer's nap)
##   steps   footsteps: an event prefix + the floor ("gstep_" -> gstep_wood), a single event
##           (paws), or "" (a drone flies: no steps)
## A set may leave keys out: they fall back to the "guard" set; "" means silent.
##
## Adding a guard type: one line in TYPES (its set and base pitch). For its own sounds, add a
## set to SETS (events in Sfx.EVENTS, files from tools/audio/sound_pass2.py) and its caption
## words to WORDS; anything left out speaks with the night guard's voice.

const SETS := {
	"guard": {"idle": "bark_idle", "sus": "bark_sus", "hey": "bark_hey", "search": "bark_search", "giveup": "bark_giveup",
		"gotcha": "bark_gotcha", "talk": "bark_talk", "sleep": "snore", "steps": "gstep_"},
	"dog": {"idle": "dog_idle", "sus": "dog_sus", "hey": "dog_hey", "search": "sniff", "giveup": "dog_giveup",
		"gotcha": "dog_gotcha", "talk": "", "steps": "step_paw"},
	"bot": {"idle": "bot_idle", "sus": "bot_sus", "hey": "bot_hey", "search": "bot_search", "giveup": "bot_giveup",
		"gotcha": "bot_hey", "talk": "", "sleep": "", "steps": ""},
	"owl": {"idle": "owl_idle", "sus": "owl_sus", "hey": "owl_hey"},
	"cat": {"idle": "cat_idle", "sus": "cat_sus", "hey": "cat_hey", "search": "cat_sus", "giveup": "cat_idle",
		"gotcha": "cat_hey", "talk": "", "sleep": "purr", "steps": "step_paw"},
}
## Guard type (GuardTypes.TYPES) -> [voice set, base pitch]. Unknown types: the night guard.
const TYPES := {
	"guard": ["guard", 1.0], "sleepy": ["guard", 0.9], "chief": ["guard", 0.84], "hound": ["dog", 0.86],
	"pup": ["dog", 1.18], "drone": ["bot", 1.0], "watcher": ["owl", 1.0],
	"cat": ["cat", 1.0],
}
## Sound captions (Settings > Comfort > Sound captions): Hud.SOUND_CAPS key per bark ...
const CAP_KEY := {"sus": "huh", "hey": "g_hey", "search": "g_search", "giveup": "g_giveup", "gotcha": "g_gotcha",
	"talk": "g_talk", "idle": "g_idle", "sleep": "g_sleep"}
## ... and its words per set (the guard set's when a set has none).
const WORDS := {
	"guard": {"sus": "Guard: \"Hm?\"", "hey": "Guard: \"Hey!\"", "search": "Guard mutters", "giveup": "Guard sighs",
		"gotcha": "Guard: \"Ha-ha!\"", "talk": "Guards chatter", "idle": "Guard whistles", "sleep": "Guard snores"},
	"dog": {"sus": "Pup: \"Wuf?\"", "hey": "Pup: \"Arf! Arf!\"", "search": "Pup sniffs", "giveup": "Pup whines",
		"gotcha": "Pup: \"Yip yip!\"", "idle": "Pup pants"},
	"bot": {"sus": "Drone: \"Bwee?\"", "hey": "Drone: beep-beep-BEEP!", "search": "Drone scans", "giveup": "Drone: \"Bwoo\"",
		"gotcha": "Drone: beep-beep-BEEP!", "idle": "Drone beeps"},
	"owl": {"sus": "Owl: \"Hoo?\"", "hey": "Owl: \"HOO!\"", "idle": "Owl hoots"},
	"cat": {"sus": "Cat: \"Mrrp?\"", "hey": "Cat: \"MREOW!\"", "search": "Cat: \"Mrrp?\"", "giveup": "Cat purrs",
		"gotcha": "Cat: \"MREOW!\"", "idle": "Cat purrs", "sleep": "Cat purrs"},
}

# guard states (Level.G_*, GuardTypes.G_TRACK, GuardSmarts.G_*)
const PATROL := 0
const SUSPICIOUS := 1
const INVESTIGATE := 2
const LOOK := 3
const RETURN := 4
const TALK := 5
const TRACK := 6
const HOLD := 7
const SWEEP := 8
const WARD := 9

const HEAR_T := 18.0         # tiles: guards further than this from the listener say nothing
const IDLE_T := 11.0         # tiles: idle humming only this close
const GUARD_GAP := 1.8       # s between two barks of one guard (a DANGER bark may cut in)
const GLOBAL_GAP := 0.3      # s between any two barks (a crowd takes turns)
const WINDOW := 1.5          # s ...
const WINDOW_MAX := 3        # ... at most this many barks in any such window (DANGER barks always play, and count)
const IDLE_GLOBAL := 6.0     # s between two idle hums anywhere
const IDLE_MIN := 9.0        # s between one guard's idle hums (random up to IDLE_MAX)
const IDLE_MAX := 18.0
const TALK_EVERY := 2.6      # s between lines of a chat (the two take turns)
const SLEEP_EVERY := 3.4     # s between snores
const SLEEP_T := 8.0         # tiles: snores only this close
const GOTCHA_T := 4.0 * 32.0  # px: the guard nearest a crewmate who just got cuffed, if this close

var rng := RandomNumberGenerator.new()
var _prev: Array = []        # per guard: last state
var _alert: Array = []       # per guard: last alert_t > 0
var _last: Array = []        # per guard: time of its last bark
var _idle_at: Array = []     # per guard: earliest next idle hum
var _talk_at: Array = []     # per guard: next chat line
var _sleep_at: Array = []
var _recent: Array = []      # times of the last barks (any guard)
var _idle_last := -99.0
var _cuffed: Dictionary = {}     # crew index -> cuffed last tick
var _alarm := false
var _n := -1
var said := {}               # bark key -> count (tests)


func _init() -> void:
	rng.seed = 4242


## Forget everything (a new level or a new loop).
func reset() -> void:
	_n = -1
	_cuffed.clear()
	_alarm = false
	_recent.clear()


func _ensure(n: int, t: float) -> void:
	if n == _n:
		return
	_n = n
	_prev.resize(n)
	_alert.resize(n)
	_last.resize(n)
	_idle_at.resize(n)
	_talk_at.resize(n)
	_sleep_at.resize(n)
	for i in n:
		_prev[i] = -1
		_alert[i] = false
		_last[i] = -99.0
		_idle_at[i] = t + rng.randf_range(2.0, IDLE_MAX)
		_talk_at[i] = 0.0
		_sleep_at[i] = 0.0


## A guard type's [voice set, base pitch].
static func type_voice(type: String) -> Array:
	return TYPES.get(type, TYPES["guard"])


## The Sfx event for bark `key` in a guard type's voice ("" = it stays quiet).
static func event_for(type: String, key: String) -> String:
	var s: Dictionary = SETS.get(String(type_voice(type)[0]), SETS["guard"])
	if s.has(key):
		return String(s[key])
	return String(SETS["guard"].get(key, ""))


## The caption words for bark `key` in a guard type's voice.
static func words_for(type: String, key: String) -> String:
	var w: Dictionary = WORDS.get(String(type_voice(type)[0]), WORDS["guard"])
	return String(w.get(key, WORDS["guard"].get(key, "")))


## Each guard's own voice: its type's base pitch times a deterministic spread (0.9 .. 1.12)
## from its index and type. Presentation only (never the sim's RNG).
static func pitch_of(gi: int, type: String) -> float:
	var k := fposmod(float(gi) * 0.618034 + float(absi(type.hash()) % 1000) / 1000.0, 1.0)    # (golden ratio: neighbours differ)
	return float(type_voice(type)[1]) * (0.9 + 0.22 * k)


## A guard's footstep event on `floor` (StealthFx.floor_kind: carpet, metal, tile, wood,
## concrete), "" for none (a drone hovers).
static func step_event(type: String, floor: String) -> String:
	var st := event_for(type, "steps")
	if st.ends_with("_"):
		return st + ("marble" if floor == "tile" else floor)
	return st


## The bark a state change asks for ("" none). The "!" (alert_t) and the alarm are handled
## apart (key "hey"), and so are the periodic ones (idle, talk, sleep).
static func key_for(prev: int, now: int) -> String:
	if now == prev:
		return ""
	match now:
		SUSPICIOUS:
			return "sus"
		INVESTIGATE, LOOK, SWEEP, TRACK:
			return "" if prev in [INVESTIGATE, LOOK, SWEEP, TRACK] else "search"
		RETURN:
			return "giveup"
		TALK, HOLD:
			return "talk"
		WARD:
			return "gotcha"
	return ""


## The guard standing at `pos` (within half a tile), or -1: where the sim's "huh" came from.
static func guard_at(level, pos: Vector2) -> int:
	for i in level.guards.size():
		if (level.guards[i]["pos"] as Vector2).distance_squared_to(pos) < 16.0 * 16.0:
			return i
	return -1


## Danger cues: the "Hm?" of a guard starting to notice you and the "Hey!" of a spot always
## play (they're the warning you act on); only the chatter takes turns.
const DANGER := ["sus", "hey"]


## Rate limit: may guard `gi` bark `key` at time `t`? (DANGER barks are never held back.)
func allowed(gi: int, key: String, t: float) -> bool:
	_recent = _recent.filter(func(x): return t - float(x) < WINDOW)
	if key in DANGER:
		return true
	if _recent.size() >= WINDOW_MAX:
		return false
	if not _recent.is_empty() and t - float(_recent.back()) < GLOBAL_GAP:
		return false
	if gi >= 0 and gi < _last.size() and t - float(_last[gi]) < GUARD_GAP:
		return false
	return true


func _mark(gi: int, key: String, t: float) -> void:
	_recent.append(t)
	if gi >= 0 and gi < _last.size():
		_last[gi] = t
	said[key] = int(said.get(key, 0)) + 1


## Guard `gi` says `key` now if the limits allow: [event, pitch, caption key, words] or [].
func say(level, gi: int, key: String, t: float) -> Array:
	if gi < 0 or gi >= level.guards.size():
		return []
	_ensure(level.guards.size(), t)
	var type := GuardTypes.type_of(level.guards[gi])
	var ev := event_for(type, key)
	if ev == "" or not allowed(gi, key, t):
		return []
	_mark(gi, key, t)
	return [ev, pitch_of(gi, type), String(CAP_KEY.get(key, "")), words_for(type, key)]


## Ten times a second: what the guards near the listener say. Returns [[event, pos, pitch,
## caption key, words, bark key], ...]. `lives`: the live crew (cuffs); `lpos`: the listener.
func tick(level, t: float, lpos: Vector2, lives: Array) -> Array:
	var out: Array = []
	var gs: Array = level.guards
	_ensure(gs.size(), t)
	var hear := HEAR_T * 32.0
	# the alarm: the nearest guard shouts
	var alarm: bool = level.alarm
	if alarm and not _alarm:
		var best := -1
		var bd := hear * hear
		for i in gs.size():
			var d: float = (gs[i]["pos"] as Vector2).distance_squared_to(lpos)
			if d < bd and not _blind(level, gs[i]):
				bd = d
				best = i
		_push(out, level, best, "hey", t)
	_alarm = alarm
	# a crewmate just cuffed: the nearest guard is pleased with himself
	for ci in lives.size():
		var c: bool = lives[ci].cuffed
		if c and not bool(_cuffed.get(ci, false)):
			var best := -1
			var bd := GOTCHA_T * GOTCHA_T
			for i in gs.size():
				var d: float = (gs[i]["pos"] as Vector2).distance_squared_to(lives[ci].position)
				if d < bd and not _blind(level, gs[i]):      # (asleep, darted, EMP'd, a cat after a dot: no gloating)
					bd = d
					best = i
			if best >= 0 and (gs[best]["pos"] as Vector2).distance_to(lpos) < hear:
				_push(out, level, best, "gotcha", t)
		_cuffed[ci] = c
	for i in gs.size():
		var g: Dictionary = gs[i]
		var st := int(g.get("state", 0))
		var al := int(g.get("alert_t", 0)) > 0
		var was: int = _prev[i]
		var was_al: bool = _alert[i]
		_prev[i] = st
		_alert[i] = al
		var d: float = (g["pos"] as Vector2).distance_to(lpos)
		if d > hear or was == -1:
			continue
		if _asleep(level, g):
			if d < SLEEP_T * 32.0 and t >= float(_sleep_at[i]):
				_sleep_at[i] = t + SLEEP_EVERY * rng.randf_range(0.85, 1.2)
				_push(out, level, i, "sleep", t)
			continue
		if _blind(level, g):
			continue      # an EMP'd drone, a cat busy with a dot: nothing to say about the crew
		if al and not was_al and not alarm:
			_push(out, level, i, "hey", t)
			continue
		var key := key_for(was, st)
		if key == "sus":
			continue      # (the sim's own "huh" says it: Sfx routes it through say())
		if key != "":
			_push(out, level, i, key, t)
			if key == "talk":
				_talk_at[i] = t + TALK_EVERY * rng.randf_range(0.8, 1.3)
			continue
		if st == TALK and t >= float(_talk_at[i]):
			_talk_at[i] = t + TALK_EVERY * rng.randf_range(0.8, 1.3)
			_push(out, level, i, "talk", t)
		elif st == PATROL and d < IDLE_T * 32.0 and t >= float(_idle_at[i]) and t - _idle_last >= IDLE_GLOBAL \
				and float(g.get("sus", 0.0)) <= 0.0:
			_idle_at[i] = t + rng.randf_range(IDLE_MIN, IDLE_MAX)
			if _push(out, level, i, "idle", t):
				_idle_last = t
	return out


func _push(out: Array, level, gi: int, key: String, t: float) -> bool:
	var r := say(level, gi, key, t)
	if r.is_empty():
		return false
	out.append([r[0], level.guards[gi]["pos"], r[1], r[2], r[3], key, gi])
	return true


static func _asleep(level, g: Dictionary) -> bool:
	if int(g.get("sleep_t", 0)) > 0:
		return true
	return GuardTypes.type_of(g) == "sleepy" and GuardTypes.napping(level, g)


## Out of it for barking at the crew: asleep (darted, napping), EMP'd, or a Night Cat chasing a
## laser dot (or grooming after it): it can't have seen anyone, so no "Hey!" and no "Ha-ha!".
static func _blind(level, g: Dictionary) -> bool:
	return _asleep(level, g) or int(g.get("emp_t", 0)) > 0 or int(g.get("state", 0)) == GuardTypes.G_POUNCE
