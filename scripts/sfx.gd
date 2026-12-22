class_name Sfx
extends Node
## Echo Loop's audio director. Presentation only: it reads the game and the sim (level.sounds,
## guards, echoes, the police countdown) and never writes to them, so world_hash and the
## netcode cannot hear it (tests/audio_test.gd checks).
##  - One-shot events (EVENTS) from the sim, the HUD and the menus, each 1-6 recorded variations
##    (assets/audio/sfx, rendered by tools/audio/build.py) with pitch / volume randomisation,
##    a per-event voice cap and cooldown, and a priority voice pool: 4 players plus 12 echoes
##    hitting the same plates never stack up (the Master limiter catches the rest).
##  - Positional voices panned against the local player's camera, with distance roll-off.
##  - The score: title, hideout lounge, briefing, and per-theme heist stems (calm / tension /
##    chase) that the guards' and police state layer in on the beat; stingers duck the music.
##  - Ambience per theme (tight vent air in crawl spaces), the police siren closing in, laser
##    hum, camera servos, guard and echo footsteps.

const RATE := 22050      # the story intro is still synthesised at runtime (see the bottom)
const DIR := "res://assets/audio/"
const POOL := 24         # positional voices
const FLAT := 8          # non-positional voices (menus, the local crew voice, stingers' tails)

## name: [file (sfx/ unless "music/..."), bus, dB, priority 0-10, max voices, cooldown s,
##        pitch variation, dB variation, audible range in tiles (0: not positional)]
const EVENTS := {
	# interface
	"ui_move": ["ui_move", "UI", -9.0, 2, 2, 0.03, 0.03, 1.0, 0],
	"ui_select": ["ui_select", "UI", -6.0, 4, 2, 0.05, 0.02, 1.0, 0],
	"ui_back": ["ui_back", "UI", -7.0, 4, 2, 0.05, 0.02, 1.0, 0],
	"ui_tab": ["ui_tab", "UI", -6.0, 4, 2, 0.05, 0.03, 1.0, 0],
	"ui_error": ["ui_error", "UI", -6.0, 5, 1, 0.08, 0.02, 0.5, 0],
	"ui_confirm": ["ui_confirm", "UI", -6.0, 5, 1, 0.05, 0.0, 0.5, 0],
	"ui_toggle": ["ui_toggle", "UI", -7.0, 3, 2, 0.03, 0.03, 1.0, 0],
	"ui_locked": ["ui_locked", "UI", -7.0, 4, 1, 0.1, 0.03, 1.0, 0],
	"ui_toast": ["ui_toast", "UI", -7.0, 5, 1, 0.1, 0.0, 0.5, 0],
	"ui_stamp": ["ui_stamp", "UI", -3.0, 6, 1, 0.2, 0.02, 0.5, 0],
	"ui_tick": ["ui_tick", "UI", -12.0, 1, 2, 0.04, 0.05, 1.0, 0],
	"ui_type": ["ui_type", "UI", -12.0, 1, 2, 0.02, 0.06, 1.5, 0],
	"ui_open": ["ui_open", "UI", -6.0, 4, 1, 0.1, 0.02, 0.5, 0],
	"purchase": ["music/sting_purchase", "UI", -8.0, 7, 1, 0.2, 0.0, 0.0, 0],
	"rank_up": ["music/sting_rank_up", "Sting", -6.0, 8, 1, 1.0, 0.0, 0.0, 0],
	# score stingers (Music bus, duck the score)
	"go": ["music/sting_go", "Sting", -8.0, 8, 1, 0.5, 0.0, 0.0, 0],
	"win": ["music/sting_win", "Sting", -5.0, 9, 1, 1.0, 0.0, 0.0, 0],
	"fail": ["music/sting_fail", "Sting", -6.0, 9, 1, 1.0, 0.0, 0.0, 0],
	"spotted": ["music/sting_spotted", "Sting", -6.0, 9, 1, 1.5, 0.0, 0.0, 0],
	"rewind": ["music/sting_rewind", "Sting", -6.0, 9, 1, 1.0, 0.0, 0.0, 0],
	# footsteps (the "step" event resolves to the floor under the local player)
	"step_wood": ["step_wood", "World", -14.0, 1, 3, 0.06, 0.07, 2.0, 0],
	"step_marble": ["step_marble", "World", -14.0, 1, 3, 0.06, 0.07, 2.0, 0],
	"step_carpet": ["step_carpet", "World", -11.0, 1, 3, 0.06, 0.07, 2.0, 0],
	"step_concrete": ["step_concrete", "World", -14.0, 1, 3, 0.06, 0.07, 2.0, 0],
	"step_metal": ["step_metal", "World", -13.0, 1, 3, 0.06, 0.07, 2.0, 0],
	"step_guard": ["step_guard", "World", -13.0, 1, 4, 0.05, 0.06, 2.0, 9],
	"step_echo": ["step_wood", "World", -22.0, 0, 3, 0.05, 0.06, 2.0, 7],
	"carry": ["carry", "World", -16.0, 1, 1, 0.12, 0.08, 2.0, 0],
	# doors, locks, keypads, devices (sim events, positional)
	"door": ["door", "World", -6.0, 6, 3, 0.1, 0.05, 1.5, 16],
	"unlock": ["unlock", "World", -5.0, 6, 2, 0.08, 0.03, 1.0, 14],
	"lever": ["lever", "World", -5.0, 5, 2, 0.08, 0.05, 1.5, 14],
	"button": ["button", "World", -5.0, 5, 2, 0.06, 0.05, 1.5, 12],
	"keyturn": ["keyturn", "World", -5.0, 5, 2, 0.08, 0.03, 1.0, 12],
	"rattle": ["rattle", "World", -6.0, 4, 1, 0.15, 0.06, 1.5, 12],
	"clunk": ["clunk", "World", -4.0, 6, 2, 0.1, 0.05, 1.5, 18],
	"creak": ["creak", "World", -7.0, 4, 2, 0.2, 0.06, 1.5, 14],
	"click": ["click", "World", -8.0, 3, 2, 0.1, 0.06, 1.5, 6],
	"hum": ["hum", "World", -10.0, 2, 1, 0.5, 0.02, 1.0, 5],
	"grab": ["grab", "World", -4.0, 6, 2, 0.06, 0.03, 1.0, 14],
	"coin": ["coin", "World", -7.0, 4, 2, 0.05, 0.05, 1.0, 10],
	"throw": ["throw", "World", -6.0, 5, 2, 0.06, 0.06, 1.0, 14],
	"catch": ["catch", "World", -6.0, 5, 2, 0.06, 0.04, 1.0, 14],
	"drop": ["drop", "World", -5.0, 5, 3, 0.05, 0.06, 1.5, 14],
	"fall": ["fall", "World", -6.0, 5, 1, 0.2, 0.03, 1.0, 14],
	"give": ["give", "World", -6.0, 5, 2, 0.06, 0.03, 1.0, 12],
	"climb": ["climb", "World", -6.0, 5, 2, 0.1, 0.05, 1.5, 12],
	"beep": ["beep", "World", -9.0, 4, 2, 0.04, 0.0, 1.0, 10],
	"code_ok": ["code_ok", "World", -4.0, 7, 1, 0.2, 0.0, 0.0, 14],
	"code_bad": ["code_bad", "World", -4.0, 7, 1, 0.2, 0.0, 0.0, 14],
	"mirror": ["mirror", "World", -7.0, 4, 2, 0.08, 0.04, 1.0, 12],
	"palm": ["palm", "World", -6.0, 5, 1, 0.2, 0.0, 0.0, 12],
	"swipe": ["swipe", "World", -6.0, 5, 1, 0.1, 0.03, 1.0, 12],
	"tape": ["tape", "World", -6.0, 5, 1, 0.3, 0.0, 0.0, 14],
	"tape_end": ["tape_end", "World", -6.0, 5, 1, 0.3, 0.0, 0.0, 14],
	"fuse": ["fuse", "World", -5.0, 5, 2, 0.08, 0.05, 1.0, 12],
	"power_off": ["power_off", "World", -3.0, 7, 1, 0.5, 0.0, 0.0, 24],
	"power_on": ["power_on", "World", -4.0, 7, 1, 0.5, 0.0, 0.0, 24],
	"relay": ["relay", "World", -7.0, 4, 2, 0.06, 0.05, 1.0, 12],
	"relay_ok": ["relay_ok", "World", -5.0, 6, 1, 0.2, 0.0, 0.0, 14],
	"relay_fail": ["relay_fail", "World", -5.0, 6, 1, 0.2, 0.0, 0.0, 14],
	"radio_on": ["radio_on", "World", -6.0, 6, 1, 0.3, 0.0, 0.0, 16],
	"radio_off": ["radio_off", "World", -7.0, 5, 1, 0.2, 0.03, 1.0, 14],
	"ring": ["ring", "World", -7.0, 4, 2, 0.05, 0.03, 1.0, 12],
	"ring_back": ["ring_back", "World", -7.0, 4, 1, 0.2, 0.0, 0.0, 12],
	"chute": ["chute", "World", -5.0, 6, 1, 0.2, 0.02, 0.5, 14],
	"scale_creak": ["scale_creak", "World", -7.0, 4, 1, 0.3, 0.05, 1.0, 12],
	"scale_tip": ["scale_tip", "World", -4.0, 7, 1, 0.3, 0.0, 0.0, 16],
	"key_0": ["key_0", "World", -8.0, 4, 2, 0.03, 0.0, 0.5, 8],
	"key_1": ["key_1", "World", -8.0, 4, 2, 0.03, 0.0, 0.5, 8],
	"key_2": ["key_2", "World", -8.0, 4, 2, 0.03, 0.0, 0.5, 8],
	"key_3": ["key_3", "World", -8.0, 4, 2, 0.03, 0.0, 0.5, 8],
	"key_4": ["key_4", "World", -8.0, 4, 2, 0.03, 0.0, 0.5, 8],
	"key_5": ["key_5", "World", -8.0, 4, 2, 0.03, 0.0, 0.5, 8],
	"key_6": ["key_6", "World", -8.0, 4, 2, 0.03, 0.0, 0.5, 8],
	"key_7": ["key_7", "World", -8.0, 4, 2, 0.03, 0.0, 0.5, 8],
	"key_8": ["key_8", "World", -8.0, 4, 2, 0.03, 0.0, 0.5, 8],
	"key_9": ["key_9", "World", -8.0, 4, 2, 0.03, 0.0, 0.5, 8],
	"pick_hit": ["pick_hit", "World", -6.0, 6, 2, 0.03, 0.06, 1.0, 0],
	"pick_miss": ["pick_miss", "World", -6.0, 6, 1, 0.1, 0.05, 1.0, 0],
	"cuffs": ["cuffs", "World", -4.0, 7, 2, 0.2, 0.03, 0.5, 18],
	# alarms, police, echoes
	"alarm": ["alarm", "World", -4.0, 9, 1, 1.0, 0.0, 0.0, 40],
	"siren": ["siren", "World", -4.0, 9, 1, 1.0, 0.0, 0.0, 0],
	"ping": ["ping", "UI", -6.0, 7, 3, 0.05, 0.0, 0.0, 0],
	"paradox": ["paradox", "World", -4.0, 8, 1, 0.5, 0.0, 0.0, 0],
	"echo_spawn": ["echo_spawn", "World", -9.0, 5, 1, 1.0, 0.0, 0.0, 0],
	# gadgets
	"emp": ["emp", "World", -4.0, 7, 1, 0.2, 0.03, 0.5, 18],
	"dart": ["dart", "World", -6.0, 6, 2, 0.1, 0.05, 1.0, 14],
	"grapple": ["grapple", "World", -5.0, 6, 2, 0.2, 0.03, 1.0, 16],
	"bang": ["bang", "World", -3.0, 7, 1, 0.15, 0.04, 1.0, 20],
	"skates": ["skates", "World", -6.0, 5, 1, 0.3, 0.03, 1.0, 12],
	"box": ["box", "World", -6.0, 5, 1, 0.2, 0.05, 1.0, 12],
	"anchor": ["anchor", "World", -4.0, 6, 1, 0.3, 0.02, 0.5, 18],
	"veil": ["veil", "World", -6.0, 6, 1, 0.3, 0.0, 0.0, 14],
	"magnet": ["magnet", "World", -6.0, 5, 1, 0.2, 0.03, 1.0, 14],
	"jam": ["jam", "World", -7.0, 5, 1, 0.3, 0.0, 0.0, 14],
	"goo": ["goo", "World", -5.0, 5, 2, 0.15, 0.06, 1.0, 14],
	"chirp": ["chirp", "World", -7.0, 5, 2, 0.2, 0.06, 1.0, 16],
	"drone_beep": ["drone_beep", "World", -8.0, 5, 1, 0.3, 0.03, 1.0, 14],
	# voices (cute non-words)
	"huh": ["huh", "Voice", -3.0, 7, 2, 0.4, 0.05, 1.0, 18],
	"guard_hey": ["guard_hey", "Voice", -2.0, 8, 2, 0.4, 0.04, 1.0, 20],
	"chat": ["chat", "Voice", -6.0, 3, 2, 0.6, 0.06, 1.0, 12],
	"radio": ["radio", "Voice", -5.0, 6, 2, 0.6, 0.0, 1.0, 16],
	"static": ["static", "Voice", -8.0, 4, 1, 0.4, 0.04, 1.0, 12],
	"snore": ["snore", "Voice", -6.0, 4, 2, 1.0, 0.05, 1.0, 12],
	"sniff": ["sniff", "Voice", -6.0, 4, 2, 0.5, 0.05, 1.0, 12],
	"hoot": ["hoot", "Voice", -5.0, 5, 1, 0.8, 0.03, 1.0, 16],
	"crew_yay": ["crew_yay", "Voice", -7.0, 5, 1, 0.8, 0.04, 1.0, 0],
	"crew_eep": ["crew_eep", "Voice", -5.0, 7, 1, 0.5, 0.04, 1.0, 0],
	"crew_hey": ["crew_hey", "Voice", -8.0, 5, 2, 0.3, 0.04, 1.0, 0],
	"crew_hmm": ["crew_hmm", "Voice", -8.0, 4, 1, 0.5, 0.04, 1.0, 0],
	"crew_cheer": ["crew_cheer", "Voice", -5.0, 7, 1, 1.0, 0.03, 1.0, 0],
	"crew_oops": ["crew_oops", "Voice", -5.0, 7, 1, 1.0, 0.03, 1.0, 0],
	"crew_huff": ["crew_huff", "Voice", -10.0, 3, 1, 0.5, 0.04, 1.0, 0],
}

## Extra sounds an event brings along: [event, chance, delay s]
const LAYERS := {
	"grab": [["crew_yay", 0.35, 0.12]],
	"ping": [["crew_hey", 1.0, 0.0]],
	"cuffs": [["crew_eep", 1.0, 0.05]],
	"win": [["crew_cheer", 1.0, 0.5]],
	"fail": [["crew_oops", 1.0, 0.2]],
	"climb": [["crew_huff", 0.5, 0.1]],
	"alarm": [["spotted", 1.0, 0.0]],
	"code_bad": [["crew_hmm", 0.4, 0.3]],
}

## The menus' generic names (game._play_ui) mapped onto the interface set.
const UI_ALIAS := {"lever": "ui_move", "button": "ui_select", "drop": "ui_error", "unlock": "ui_confirm",
	"rattle": "ui_locked"}

const SURFACE := {"museum": "step_wood", "bank": "step_marble", "casino": "step_carpet", "docks": "step_concrete"}
const LOOPS := ["music/title", "music/lounge", "music/briefing", "amb/", "sfx/loop_"]
const THEMES := ["museum", "bank", "casino", "docks"]
const SEAT_PITCH := {"A": 1.0, "B": 1.12, "C": 0.9, "D": 1.22}

# game.State values (scripts/game.gd), mirrored to avoid a cyclic preload
const S_TITLE := 0
const S_LOBBY := 1
const S_BRIEFING := 2
const S_PLAYING := 3
const S_REWIND := 4
const S_FAILED := 5
const S_WON := 6
const S_OUT := 7

var game: Node            # the game (our parent); null in tests
var muted := false
var _music_on := true
var _streams := {}        # synthesised intro sounds (see the bottom)
var _bank := {}           # file -> Array of AudioStream
var _last := {}           # event -> time last played
var _pool: Array = []     # positional voices: {"p": AudioStreamPlayer2D, "ev", "pr", "t", "pos", "db"}
var _flat: Array = []     # non-positional voices: {"p": AudioStreamPlayer, "ev", "pr", "t"}
var _listener: AudioListener2D
var _rng := RandomNumberGenerator.new()
var _delayed: Array = []  # [time, event, pos or null, pitch]
var _t := 0.0

# listener (local player): sim position, right vector, crawling
var _lpos := Vector2.ZERO
var _lright := Vector2.RIGHT
var _lhas := false
var _in_vent := false

# score
var _slots: Array = []    # two music players for crossfades: {"p", "cue", "db", "to", "rate"}
var _cue := ""
var _sting: AudioStreamPlayer
var _duck_db := 0.0
var _duck_until := 0.0
var _duck_depth := 0.0
var _layers := [1.0, 0.0, 0.0]     # heist layer gains (linear)
var _layer_to := [1.0, 0.0, 0.0]
var _intensity := 0
var _pending := -1
var _tension_until := 0.0
var _last_beat := -1
var _pending_at := 0.0
var _prev_state := -1
var _state_at := 0.0

# beds and loops
var _amb: Array = []      # two players: {"p", "name", "to"}
var _amb_name := ""
var _siren_far: AudioStreamPlayer
var _siren_near: AudioStreamPlayer
var _laser: AudioStreamPlayer2D
var _servo: AudioStreamPlayer2D
var _laser_pos := Vector2.ZERO
var _servo_pos := Vector2.ZERO
var _theme := ""
var _gpos := {}           # guard / echo index -> [last position, distance walked since a step]


func _ready() -> void:
	game = get_parent() if get_parent() != null and "level" in get_parent() else null
	_rng.seed = 7
	_listener = AudioListener2D.new()
	add_child(_listener)
	_listener.make_current()
	for i in POOL:
		var p := AudioStreamPlayer2D.new()
		p.max_distance = 1e7
		p.attenuation = 1.0
		p.bus = "World"
		add_child(p)
		_pool.append({"p": p, "ev": "", "pr": -1, "t": 0.0, "pos": null, "db": 0.0})
	for i in FLAT:
		var p := AudioStreamPlayer.new()
		p.bus = "UI"
		add_child(p)
		_flat.append({"p": p, "ev": "", "pr": -1, "t": 0.0})
	for i in 2:
		var m := AudioStreamPlayer.new()
		m.bus = "Music"
		m.volume_db = -80.0
		add_child(m)
		_slots.append({"p": m, "cue": "", "db": -80.0, "to": -80.0, "rate": 40.0})
		var a := AudioStreamPlayer.new()
		a.bus = "Ambience"
		a.volume_db = -80.0
		add_child(a)
		_amb.append({"p": a, "name": "", "db": -80.0, "to": -80.0})
	_sting = AudioStreamPlayer.new()
	_sting.bus = "Music"
	add_child(_sting)
	_siren_far = _loop_player("sfx/loop_siren_far", "World")
	_siren_near = _loop_player("sfx/loop_siren_near", "World")
	_laser = AudioStreamPlayer2D.new()
	_laser.bus = "World"
	_laser.max_distance = 1e7
	_laser.stream = _load("sfx/loop_laser")[0] if not _load("sfx/loop_laser").is_empty() else null
	_laser.volume_db = -80.0
	add_child(_laser)
	_servo = AudioStreamPlayer2D.new()
	_servo.bus = "World"
	_servo.max_distance = 1e7
	_servo.stream = _load("sfx/loop_servo")[0] if not _load("sfx/loop_servo").is_empty() else null
	_servo.volume_db = -80.0
	add_child(_servo)


func _loop_player(file: String, bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	p.volume_db = -80.0
	var s := _load(file)
	p.stream = s[0] if not s.is_empty() else null
	add_child(p)
	return p


# ---------------------------------------------------------------- streams

## The variations of a file stem: "door" -> sfx/door_1.ogg .. door_N.ogg (or sfx/door.ogg).
func _load(file: String) -> Array:
	if _bank.has(file):
		return _bank[file]
	var out: Array = []
	var base := DIR + (file if "/" in file else "sfx/" + file)
	if ResourceLoader.exists(base + ".ogg"):
		out.append(load(base + ".ogg"))
	else:
		for i in range(1, 9):
			if not ResourceLoader.exists("%s_%d.ogg" % [base, i]):
				break
			out.append(load("%s_%d.ogg" % [base, i]))
	for s in out:
		if s is AudioStreamOggVorbis:
			s.loop = is_loop(file)
	_bank[file] = out
	return out


static func is_loop(file: String) -> bool:
	for k in LOOPS:
		if file.begins_with(k):
			return true
	return file.begins_with("music/") and not file.begins_with("music/sting_")


## Every file an event can play (tests).
static func event_files(ev: String) -> Array:
	return [EVENTS[ev][0]]


func streams_of(ev: String) -> Array:
	if ev == "step" or ev == "step_echo":
		return _load(SURFACE.get(_theme, "step_wood"))
	return _load(EVENTS[ev][0]) if EVENTS.has(ev) else []


# ---------------------------------------------------------------- playing

## Non-positional (menus, HUD, the local player). `bus` "UI" maps the menus' generic names.
func play(name: String, vol_db := 0.0, pitch := 1.0, bus := "") -> void:
	if muted:
		return
	if bus == "UI" and UI_ALIAS.has(name):
		name = "ui_back" if name == "button" and pitch < 1.0 else UI_ALIAS[name]
		pitch = 1.0
		vol_db = 0.0
	_fire(name, null, vol_db, pitch)


## From the sim: a sound at a sim position (pixels). Distance and pan come from the listener.
func play_at(name: String, pos: Vector2, vol_db := 0.0, pitch := 1.0) -> void:
	if muted:
		return
	_fire(name, pos, vol_db, pitch)


func _fire(name: String, pos, vol_db: float, pitch: float) -> void:
	if name == "step":
		name = "step_metal" if _in_vent else SURFACE.get(_theme, "step_wood")
	if not EVENTS.has(name):
		_play_synth(name, vol_db, pitch)      # the intro's synthesised sounds
		return
	var e: Array = EVENTS[name]
	if _t - float(_last.get(name, -99.0)) < float(e[5]):
		return
	var range_t: float = e[8]
	if pos != null and range_t > 0.0 and _lhas and (pos as Vector2).distance_to(_lpos) / 32.0 > range_t:
		return     # out of earshot
	var ss := streams_of(name)
	if ss.is_empty():
		return
	_last[name] = _t
	var db: float = e[2] + vol_db + _rng.randf_range(-e[7], e[7])
	var pit: float = pitch * (1.0 + _rng.randf_range(-e[6], e[6]))
	var st: AudioStream = ss[_rng.randi() % ss.size()]
	if e[1] == "Sting":
		_play_sting(st, db)
	elif pos != null and range_t > 0.0:
		_voice(name, e, st, db, pit, pos)
	else:
		_voice_flat(name, e, st, db, pit)
	for l in LAYERS.get(name, []):
		if _rng.randf() < float(l[1]):
			if float(l[2]) <= 0.0:
				_fire(l[0], pos, 0.0, pitch if String(l[0]).begins_with("crew_") else 1.0)
			else:
				_delayed.append([_t + float(l[2]), l[0], pos, pitch if String(l[0]).begins_with("crew_") else 1.0])


## Distance roll-off: inverse distance from 1.5 tiles, then a soft fade to silence at the range.
static func _rolloff(d: float, range_t: float) -> float:
	var db := -20.0 * log(maxf(d, 1.5) / 1.5) / log(10.0) * 0.85
	var edge := clampf((range_t - d) / (range_t * 0.25), 0.0, 1.0)
	return db + linear_to_db(maxf(edge, 0.001))


func _steal(list: Array, ev: String, pr: int, cap: int):
	var same: Array = list.filter(func(v): return v["ev"] == ev and v["p"].playing)
	if same.size() >= cap:
		var oldest = same[0]
		for v in same:
			if v["t"] < oldest["t"]:
				oldest = v
		return oldest
	var best = null
	for v in list:
		if not v["p"].playing:
			return v
		if v["pr"] <= pr and (best == null or v["pr"] < best["pr"] or (v["pr"] == best["pr"] and v["t"] < best["t"])):
			best = v
	return best


func _voice(ev: String, e: Array, st: AudioStream, db: float, pitch: float, pos: Vector2) -> void:
	var v = _steal(_pool, ev, e[3], e[4])
	if v == null:
		return
	var p: AudioStreamPlayer2D = v["p"]
	p.stop()
	p.stream = st
	p.bus = e[1]
	p.pitch_scale = clampf(pitch, 0.25, 4.0)
	v["ev"] = ev
	v["pr"] = e[3]
	v["t"] = _t
	v["pos"] = pos
	v["db"] = db
	v["range"] = e[8]
	_place(v)
	p.play()


func _voice_flat(ev: String, e: Array, st: AudioStream, db: float, pitch: float) -> void:
	var v = _steal(_flat, ev, e[3], e[4])
	if v == null:
		return
	var p: AudioStreamPlayer = v["p"]
	p.stop()
	p.stream = st
	p.bus = e[1]
	p.volume_db = db
	p.pitch_scale = clampf(pitch, 0.25, 4.0)
	v["ev"] = ev
	v["pr"] = e[3]
	v["t"] = _t
	p.play()


## Places a positional voice in listener space: x = pan across the screen, volume by distance.
func _place(v: Dictionary) -> void:
	var p: AudioStreamPlayer2D = v["p"]
	var pos: Vector2 = v["pos"]
	var rel := pos - _lpos
	var d := rel.length()
	var pan := 0.0
	if d > 1.0 and _lhas:
		pan = clampf(rel.dot(_lright) / maxf(d, 40.0), -1.0, 1.0) * 0.8
	var w := get_viewport().get_visible_rect().size.x if is_inside_tree() else 1152.0
	p.global_position = _listener.global_position + Vector2(pan * w * 0.5, 0.0)
	var g := float(_rolloff(d / 32.0, float(v.get("range", 16.0)))) if _lhas else 0.0
	p.volume_db = float(v["db"]) + g + 3.0     # +3: the 2D pan law puts a centred voice at -6 dB a side


func _play_sting(st: AudioStream, db: float) -> void:
	_sting.stop()
	_sting.stream = st
	_sting.volume_db = db
	_sting.play()
	_duck(10.0, st.get_length() * 0.8 if st.get_length() > 0.0 else 2.0)


## Pulls the score down by `depth` dB for `sec` seconds (stingers, alarms).
func _duck(depth: float, sec: float) -> void:
	_duck_depth = maxf(_duck_depth if _t < _duck_until else 0.0, depth)
	_duck_until = maxf(_duck_until, _t + sec)


func _play_synth(name: String, vol_db: float, pitch: float) -> void:
	if not _streams.has(name):
		return
	var e := ["", "SFX", 0.0, 5, 3, 0.0, 0.0, 0.0, 0]
	_voice_flat(name, e, _streams[name], vol_db, pitch)


## Crew voice for a seat (A-D each have their own pitch).
func crew(kind: String, seat := "A") -> void:
	play("crew_" + kind, 0.0, SEAT_PITCH.get(seat, 1.0))


func music(on: bool) -> void:
	_music_on = on
	if not on:
		for s in _slots:
			s["p"].stop()
			s["cue"] = ""
			s["db"] = -80.0
		_cue = ""
		_sting.stop()


func toggle_mute() -> void:
	muted = not muted
	for c in get_children():
		if (c is AudioStreamPlayer or c is AudioStreamPlayer2D) and muted:
			c.stop()
	if muted:
		for s in _slots:
			s["cue"] = ""
		_cue = ""
		for a in _amb:
			a["name"] = ""
		_amb_name = ""


# ---------------------------------------------------------------- every frame

func _process(delta: float) -> void:
	_t += delta
	var due := _delayed.filter(func(d): return d[0] <= _t)
	if not due.is_empty():
		_delayed = _delayed.filter(func(d): return d[0] > _t)
		for d in due:
			_fire(d[1], d[2], 0.0, d[3])
	_update_listener()
	for v in _pool:
		if v["p"].playing and v["pos"] != null:
			_place(v)
	if game == null or muted:
		return
	var st: int = game.state
	if st != _prev_state:
		_on_state(_prev_state, st)
		_prev_state = st
		_state_at = _t
	_update_music(delta, st)
	_update_beds(delta, st)
	if st == S_PLAYING:
		_update_steps()


func _update_listener() -> void:
	_lhas = false
	if game == null or not ("views" in game):
		return
	for v in game.views:
		if v.active and v.actor != null and is_instance_valid(v.actor):
			var b: Basis = v.cam_xform.basis
			var r := Vector2(b.x.x, b.x.z)
			_lright = r.normalized() if r.length() > 0.01 else Vector2.RIGHT
			_lpos = v.actor.position
			_lhas = true
			_in_vent = game.level != null and game.level.crawl.has(v.actor.cell())
			return


func _on_state(from: int, to: int) -> void:
	if game.level != null:
		_theme = String(game.level.def.get("theme", "bank"))
	if to == S_PLAYING and from == S_BRIEFING and not game.ghosts.is_empty():
		play("echo_spawn")
	if to in [S_FAILED, S_OUT] and from == S_PLAYING:
		_delayed.append([_t + (1.2 if to == S_FAILED else 0.2), "fail", null, 1.0])     # after the spotted sting
	_gpos.clear()


# ---------------------------------------------------------------- score

func _want_cue(st: int) -> String:
	if not _music_on or game.intro != null:
		return ""
	var prog = game.prog if "prog" in game else null
	if prog != null and prog.hideout != null and prog.hideout.visible:
		return "lounge"
	match st:
		S_TITLE, S_LOBBY:
			return "title"
		S_BRIEFING:
			return "briefing"
		S_PLAYING:
			return "heist_" + (_theme if _theme in THEMES else "bank")
		S_REWIND:
			return ""
	# won / failed / out of loops: let the stinger ring, then the lounge under the receipt
	return "lounge" if _t - _state_at > 4.5 and not _sting.playing else ""


func _cue_stream(cue: String) -> AudioStream:
	if cue.begins_with("heist_"):
		var th := cue.substr(6)
		var sync := AudioStreamSynchronized.new()
		sync.stream_count = 3
		for i in 3:
			var s := _load("music/%s_%s" % [th, ["calm", "tension", "chase"][i]])
			if s.is_empty():
				return null
			sync.set_sync_stream(i, s[0])
			sync.set_sync_stream_volume(i, 0.0 if i == 0 else -80.0)
		return sync
	var s := _load("music/" + cue)
	return s[0] if not s.is_empty() else null


## Score level under the effects (the files are -16 LUFS); heist stems default to -5 dB.
const CUE_DB := {"title": -3.0, "lounge": -6.0, "briefing": -6.0}


func _update_music(delta: float, st: int) -> void:
	var want := _want_cue(st)
	if want != _cue:
		_cue = want
		for s in _slots:
			if s["cue"] != "":
				s["to"] = -80.0
				s["rate"] = 60.0 if st == S_REWIND else 40.0     # dB per second
		if want != "":
			var free = _slots[0] if _slots[0]["to"] <= -80.0 and (_slots[0]["cue"] == "" or _slots[0]["db"] < _slots[1]["db"]) else _slots[1]
			var stream := _cue_stream(want)
			if stream != null:
				free["p"].stream = stream
				free["p"].volume_db = -40.0
				free["db"] = -40.0 if not want.begins_with("heist_") else -20.0
				free["to"] = CUE_DB.get(want, -5.0)
				free["rate"] = 30.0
				free["cue"] = want
				free["p"].play()
				_layers = [1.0, 0.0, 0.0]
				_layer_to = [1.0, 0.0, 0.0]
				_intensity = 0
				_pending = -1
	# ducking
	var duck_to := -_duck_depth if _t < _duck_until else 0.0
	if _siren_near.playing:
		duck_to = minf(duck_to, -3.0)
	_duck_db = move_toward(_duck_db, duck_to, delta * (40.0 if duck_to < _duck_db else 6.0))
	for s in _slots:
		s["db"] = move_toward(s["db"], s["to"], delta * s["rate"])
		var p: AudioStreamPlayer = s["p"]
		p.volume_db = s["db"] + _duck_db
		if s["to"] <= -80.0 and s["db"] <= -79.0 and p.playing:
			p.stop()
			s["cue"] = ""
		if s["cue"].begins_with("heist_") and p.playing:
			_update_layers(delta, p)


func _update_layers(delta: float, p: AudioStreamPlayer) -> void:
	var want := _heat()
	if want != _intensity and want != _pending:
		_pending = want
		_pending_at = _t
	var bpm := 104.0
	if _cue.begins_with("heist_"):
		bpm = {"museum": 96.0, "bank": 104.0, "casino": 112.0, "docks": 100.0}.get(_cue.substr(6), 104.0)
	var beat := 60.0 / bpm
	var b := int(p.get_playback_position() / beat)
	# on the beat (or at once, if the playback position isn't moving)
	if _pending >= 0 and (b != _last_beat or _t - _pending_at > beat * 1.5):
		_intensity = _pending
		_pending = -1
		_layer_to = [[1.0, 0.0, 0.0], [1.0, 1.0, 0.0], [0.8, 1.0, 1.0]][_intensity]
	_last_beat = b
	var s := p.stream as AudioStreamSynchronized
	if s == null:
		return
	for i in 3:
		var up: bool = _layer_to[i] > _layers[i]
		var rate := 1.0 / (beat * (1.0 if up else 8.0))           # in over a beat, out over two bars
		_layers[i] = move_toward(_layers[i], _layer_to[i], delta * rate)
		s.set_sync_stream_volume(i, linear_to_db(maxf(_layers[i], 0.0001)))


## 0 calm, 1 tension (a guard is suspicious or a crewmate is cuffed), 2 chase (police coming).
func _heat() -> int:
	var lv = game.level
	if lv == null:
		return 0
	if lv.police_ticks >= 0 or lv.alarm:
		return 2
	for g in lv.guards:
		if int(g["state"]) in [1, 2, 6]:           # suspicious, investigating, tracking
			_tension_until = _t + 5.0
	for a in game.lives:
		if a.cuffed:
			_tension_until = _t + 5.0
	return 1 if _t < _tension_until else 0


# ---------------------------------------------------------------- beds, sirens, hums

func _update_beds(delta: float, st: int) -> void:
	var heist := game.level != null and st in [S_BRIEFING, S_PLAYING, S_REWIND, S_FAILED, S_WON, S_OUT]
	var want := ""
	var prog = game.prog if "prog" in game else null
	if prog != null and prog.hideout != null and prog.hideout.visible:
		want = "amb/amb_hideout"
	elif heist and game.intro == null:
		want = "amb/amb_vent" if _in_vent and st == S_PLAYING else "amb/amb_" + (_theme if _theme in THEMES else "bank")
	if want != _amb_name:
		_amb_name = want
		AudioBuses.set_room("vent" if want.ends_with("vent") else (_theme if heist else "menu"))
		for a in _amb:
			if a["name"] != "":
				a["to"] = -80.0
		if want != "":
			var free = _amb[0] if _amb[0]["to"] <= -80.0 else _amb[1]
			var s := _load(want)
			if not s.is_empty():
				free["p"].stream = s[0]
				free["p"].play()
				free["name"] = want
				free["db"] = -50.0
				free["to"] = 0.0
	for a in _amb:
		a["db"] = move_toward(a["db"], a["to"], delta * 30.0)
		a["p"].volume_db = a["db"]
		if a["to"] <= -80.0 and a["db"] <= -79.0 and a["p"].playing:
			a["p"].stop()
			a["name"] = ""
	# the police: a far wail that closes in as the countdown runs out
	var far_db := -80.0
	var near_db := -80.0
	var lv = game.level
	if lv != null and st == S_PLAYING and lv.police_ticks >= 0:
		var total := maxf(1.0, lv.police_seconds() * 60.0)
		var k := clampf(1.0 - float(lv.police_ticks) / total, 0.0, 1.0)
		far_db = lerpf(-26.0, -10.0, k)
		near_db = -80.0 if k < 0.6 else lerpf(-30.0, -6.0, (k - 0.6) / 0.4)
	elif st == S_FAILED and lv != null and lv.police_ticks == 0 and _t - _state_at < 4.0:
		near_db = -6.0
	_set_loop(_siren_far, far_db, delta)
	_set_loop(_siren_near, near_db, delta)
	# laser hum and camera servos: the nearest of each, positional
	var laser_db := -80.0
	var servo_db := -80.0
	if lv != null and st == S_PLAYING and _lhas:
		var best := 5.0 * 32.0
		for lz in lv.lasers:
			if lz["active"]:
				var c: Vector2 = Level.center(lz["cell"])
				var d := c.distance_to(_lpos)
				if d < best:
					best = d
					_laser_pos = c
		if best < 5.0 * 32.0:
			laser_db = -12.0 + _rolloff(best / 32.0, 5.0)
		best = 7.0 * 32.0
		var cam_period := 240.0
		for cm in lv.cams:
			var d: float = (cm["pos"] as Vector2).distance_to(_lpos)
			if d < best:
				best = d
				_servo_pos = cm["pos"]
				cam_period = float(cm.get("period", 240.0))
		if best < 7.0 * 32.0:
			var sweep := absf(sin(TAU * float(game.tick) / maxf(cam_period, 1.0)))     # slows at the ends
			servo_db = -16.0 + _rolloff(best / 32.0, 7.0) + linear_to_db(maxf(0.25 + 0.75 * sweep, 0.01))
	_set_loop2d(_laser, _laser_pos, laser_db, delta)
	_set_loop2d(_servo, _servo_pos, servo_db, delta)


func _set_loop(p: AudioStreamPlayer, db: float, delta: float) -> void:
	if p.stream == null:
		return
	p.volume_db = move_toward(p.volume_db, db, delta * 24.0)
	if db > -79.0 and not p.playing:
		p.volume_db = -50.0
		p.play()
	elif db <= -79.0 and p.volume_db <= -60.0 and p.playing:
		p.stop()


func _set_loop2d(p: AudioStreamPlayer2D, pos: Vector2, db: float, delta: float) -> void:
	if p.stream == null:
		return
	var rel := pos - _lpos
	var pan := clampf(rel.dot(_lright) / maxf(rel.length(), 40.0), -1.0, 1.0) * 0.8
	var w := get_viewport().get_visible_rect().size.x
	p.global_position = _listener.global_position + Vector2(pan * w * 0.5, 0.0)
	p.volume_db = move_toward(p.volume_db, db, delta * 30.0)
	if db > -79.0 and not p.playing:
		p.volume_db = -50.0
		p.play()
	elif db <= -79.0 and p.volume_db <= -60.0 and p.playing:
		p.stop()


## Guards' boots and the echoes' footsteps near the listener (one step per ~0.45 tiles walked).
func _update_steps() -> void:
	if not _lhas:
		return
	var lv = game.level
	for gi in lv.guards.size():
		var g: Dictionary = lv.guards[gi]
		_step_track("g%d" % gi, g["pos"], "step_guard", 0.5)
	for i in game.ghosts.size():
		var a = game.ghosts[i]
		if a.walking:
			_step_track("e%d" % i, a.position, "step_echo", 0.4)


func _step_track(key: String, pos: Vector2, ev: String, stride_tiles: float) -> void:
	var rec: Array = _gpos.get(key, [pos, 0.0])
	var moved: float = (pos - (rec[0] as Vector2)).length() / 32.0
	rec[0] = pos
	if moved > 2.0:          # a teleport (loop reset, vent): no step
		rec[1] = 0.0
	else:
		rec[1] += moved
	if rec[1] >= stride_tiles:
		rec[1] = 0.0
		if pos.distance_to(_lpos) < float(EVENTS[ev][8]) * 32.0:
			play_at(ev, pos, 0.0, 1.0)
	_gpos[key] = rec


# ---------------------------------------------------------------- synthesis (the story intro)

func _wav(s: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i in s.size():
		data.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = s.size()
	return w


static func _osc(wave: String, ph: float) -> float:
	match wave:
		"square": return 1.0 if fmod(ph, 1.0) < 0.5 else -1.0
		"tri": return 4.0 * absf(fmod(ph, 1.0) - 0.5) - 1.0
		"saw": return 2.0 * fmod(ph, 1.0) - 1.0
	return sin(ph * TAU)


## A note with a sliding pitch and a simple attack/decay envelope, mixed into buf.
func _note(buf: PackedFloat32Array, start: float, dur: float, f0: float, f1: float, wave := "sine",
		vol := 0.5, attack := 0.005, decay_pow := 1.5) -> void:
	var n := int(dur * RATE)
	var s0 := int(start * RATE)
	var ph := 0.0
	for i in n:
		var k := float(i) / n
		var env := minf(1.0, i / (attack * RATE + 1.0)) * pow(1.0 - k, decay_pow)
		ph += lerpf(f0, f1, k) / RATE
		var idx := s0 + i
		if idx < buf.size():
			buf[idx] += _osc(wave, ph) * env * vol


func _noise(buf: PackedFloat32Array, start: float, dur: float, vol := 0.4, smooth0 := 0.5, smooth1 := 0.5,
		decay_pow := 2.0) -> void:
	var n := int(dur * RATE)
	var s0 := int(start * RATE)
	var y := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(start * 1000) + n
	for i in n:
		var k := float(i) / n
		var a := lerpf(smooth0, smooth1, k)
		y = lerpf(y, rng.randf_range(-1.0, 1.0), a)
		var idx := s0 + i
		if idx < buf.size():
			buf[idx] += y * vol * pow(1.0 - k, decay_pow) * minf(1.0, i / 40.0)


func _buf(sec: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(sec * RATE))
	return b


# ---------------------------------------------------------------- story intro (built on demand)

var _intro_task := -1
var _intro_built := {}


## Builds the intro's music and sound effects on a worker thread (the game never needs
## them, so they cost nothing at startup). `wait` blocks until they are ready.
func build_intro(wait := false) -> void:
	if _streams.has("intro_music"):
		return
	if _intro_task < 0:
		_intro_task = WorkerThreadPool.add_task(_build_intro)
	if wait:
		_finish_intro()


## Non-blocking: true once the intro's streams are built (merges them on first success).
func intro_ready() -> bool:
	if _streams.has("intro_music"):
		return true
	if _intro_task < 0 or not WorkerThreadPool.is_task_completed(_intro_task):
		return false
	_finish_intro()
	return true


## Joins the worker task exactly once (a task ID is invalid after its first wait, which
## used to log "Invalid Task ID") and publishes what it built.
func _finish_intro() -> void:
	if _intro_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_intro_task)
		_intro_task = -1
	_streams.merge(_intro_built)


func stream(name: String) -> AudioStream:
	return _streams.get(name)


func _build_intro() -> void:
	var d := {}
	var b: PackedFloat32Array
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# rain: soft hiss + scattered droplets (loop)
	b = _buf(3.0)
	_noise(b, 0, 3.0, 0.2, 0.45, 0.45, 0.0)
	_noise(b, 0, 3.0, 0.1, 0.06, 0.06, 0.0)
	for i in 70:
		_noise(b, rng.randf_range(0.0, 2.95), 0.03, rng.randf_range(0.05, 0.16), 0.85, 0.6, 3.0)
	d["rain"] = _wav(b, true)
	# police drone rotor buzz (loop)
	b = _buf(2.0)
	_note(b, 0, 2.0, 118, 118, "saw", 0.08, 0.01, 0.0)
	_note(b, 0, 2.0, 236.5, 236.5, "square", 0.025, 0.01, 0.0)
	_noise(b, 0, 2.0, 0.08, 0.3, 0.3, 0.0)
	d["drone"] = _wav(b, true)
	# far sirens, two-tone wail (loop)
	b = _buf(4.0)
	_note(b, 0, 2.0, 560, 840, "tri", 0.2, 0.25, 0.0)
	_note(b, 2.0, 2.0, 840, 560, "tri", 0.2, 0.25, 0.0)
	_note(b, 0.5, 2.0, 700, 1000, "tri", 0.08, 0.3, 0.0)
	_note(b, 2.5, 1.5, 1000, 760, "tri", 0.08, 0.3, 0.0)
	d["sirens"] = _wav(b, true)
	# skylight crash: glass burst + tinkles
	b = _buf(1.6)
	_noise(b, 0, 0.55, 0.55, 0.95, 0.6, 2.2)
	for i in 22:
		var f := rng.randf_range(2400.0, 6200.0)
		_note(b, rng.randf_range(0.0, 1.0), 0.3, f, f * 0.98, "sine", 0.07, 0.001, 3.0)
	d["glass"] = _wav(b)
	b = _buf(1.0); _note(b, 0, 0.9, 95, 30, "sine", 0.9, 0.002, 1.6); _noise(b, 0, 0.25, 0.55, 0.3, 0.05, 2.0)
	d["impact"] = _wav(b)
	# title boom
	b = _buf(3.2)
	_note(b, 0, 3.2, 58, 27, "sine", 0.85, 0.003, 1.2)
	_note(b, 0, 2.6, 116, 54, "tri", 0.22, 0.003, 2.0)
	_noise(b, 0, 1.4, 0.3, 0.07, 0.01, 1.4)
	for f in [440.0, 554.4, 659.3, 880.0]:
		_note(b, 0.02, 3.0, f, f, "sine", 0.05, 0.01, 1.6)
	d["boom"] = _wav(b)
	# swell (reversed noise) into a hit
	b = _buf(1.2); _noise(b, 0, 1.2, 0.4, 0.04, 0.45, 1.4); b.reverse()
	d["whoosh"] = _wav(b)
	# tape rewind: falling saws + chirps
	b = _buf(2.6)
	_note(b, 0, 2.6, 1700, 120, "saw", 0.12, 0.01, 0.3)
	_note(b, 0, 2.6, 850, 60, "square", 0.05, 0.01, 0.3)
	_noise(b, 0, 2.6, 0.14, 0.3, 0.05, 0.4)
	for i in 10:
		_note(b, i * 0.24, 0.2, 2600, 700, "sine", 0.07, 0.002, 1.5)
	d["rewind_long"] = _wav(b)
	b = _buf(0.7); _noise(b, 0, 0.7, 0.22, 0.4, 0.12, 0.8); d["paper"] = _wav(b)
	b = _buf(0.6)
	_note(b, 0, 0.05, 2600, 2600, "square", 0.1, 0.001, 1.0)
	_noise(b, 0.02, 0.45, 0.2, 0.9, 0.7, 2.0)
	_note(b, 0.05, 0.5, 60, 60, "sine", 0.25, 0.01, 1.0)
	d["tv_on"] = _wav(b)
	# device clamps on: click + rising cyan chime
	b = _buf(1.5)
	_noise(b, 0, 0.03, 0.5, 0.9, 0.9)
	_note(b, 0, 0.08, 1400, 900, "tri", 0.3)
	for i in 3:
		var f: float = [660.0, 990.0, 1320.0][i]
		_note(b, 0.08 + i * 0.08, 1.2, f, f, "sine", 0.2, 0.01, 2.0)
	d["clamp"] = _wav(b)
	b = _buf(0.5); _note(b, 0, 0.4, 2300, 2300, "sine", 0.25, 0.001, 3.0); _note(b, 0, 0.3, 3460, 3460, "sine", 0.12, 0.001, 3.0)
	d["clink"] = _wav(b)
	b = _buf(0.9)
	_noise(b, 0, 0.3, 0.45, 0.9, 0.5, 2.0)
	for i in 9:
		var f := rng.randf_range(1800.0, 4200.0)
		_note(b, rng.randf_range(0.0, 0.4), 0.25, f, f, "sine", 0.08, 0.001, 3.0)
	d["shatter"] = _wav(b)
	# freeze-frame stinger
	b = _buf(1.3)
	_noise(b, 0, 0.08, 0.45, 0.6, 0.2, 2.0)
	for f in [220.0, 261.6, 329.6]:
		_note(b, 0, 1.2, f, f, "saw", 0.07, 0.002, 2.2)
	_note(b, 0, 0.35, 110, 55, "sine", 0.55, 0.002, 2.0)
	d["stinger"] = _wav(b)
	# echo shimmer
	b = _buf(2.4)
	var sh := [880.0, 1108.7, 1318.5, 1760.0]
	for i in sh.size():
		_note(b, i * 0.09, 2.2, sh[i], sh[i] * 1.003, "sine", 0.06, 0.35, 1.3)
	d["shimmer"] = _wav(b)
	d["intro_music"] = _intro_music()
	_intro_built = d


## Moody synth loop: Am9 - Fmaj7 - Cmaj7 - Em7 pads, a soft pulsing bass, a sparse
## echoing bell arpeggio and quiet ticks. 8 bars at 76 bpm (~25 s), loops seamlessly.
func _intro_music() -> AudioStreamWAV:
	var beat := 60.0 / 76.0
	var bar := beat * 4.0
	var n := int(bar * 8.0 * RATE)
	var b := PackedFloat32Array()
	b.resize(n)
	var chords := [[57, 64, 67, 71], [53, 57, 60, 64], [48, 55, 59, 64], [52, 55, 59, 62]]
	var roots := [45, 41, 48, 40]
	var tail := int(0.8 * RATE)
	for ci in 4:
		var s0 := int(ci * 2.0 * bar * RATE)
		var ln := int(2.0 * bar * RATE)
		for midi in chords[ci]:
			var f := 440.0 * pow(2.0, (midi - 69) / 12.0)
			var d1 := f / RATE * 1.004
			var d2 := f / RATE * 0.996
			var p1 := 0.0
			var p2 := 0.37
			for i in ln + tail:
				var env := minf(1.0, i / (1.1 * RATE))
				if i >= ln:
					env *= 1.0 - float(i - ln) / tail
				p1 += d1
				p2 += d2
				var lfo := 0.8 + 0.2 * sin(float(i) / RATE * 1.3)
				b[(s0 + i) % n] += (sin(p1 * TAU) + sin(p2 * TAU) * 0.8) * 0.03 * env * lfo
		# bass pulse on every beat (accent on 1)
		var fr := 440.0 * pow(2.0, (int(roots[ci]) - 69) / 12.0)
		for k in 8:
			_note(b, ci * 2.0 * bar + k * beat, beat * 0.95, fr, fr, "sine", 0.32 if k % 4 == 0 else 0.2, 0.02, 1.8)
			_note(b, ci * 2.0 * bar + k * beat, beat * 0.5, fr * 2.0, fr * 2.0, "tri", 0.04, 0.01, 2.5)
		# bell arpeggio in eighths (sparse), with a dotted-eighth echo
		var notes: Array = chords[ci]
		for k in 16:
			if k % 3 == 2:
				continue
			var m: int = notes[(k * 2 + ci) % 4] + 12
			var f := 440.0 * pow(2.0, (m - 69) / 12.0)
			var st := ci * 2.0 * bar + k * beat / 2.0
			if st + 0.6 + beat * 0.75 < bar * 8.0:
				_note(b, st, 0.6, f, f, "sine", 0.05, 0.003, 3.0)
				_note(b, st + beat * 0.75, 0.6, f, f, "sine", 0.022, 0.003, 3.0)
	for k in 64:
		_noise(b, k * beat / 2.0 + beat / 4.0, 0.03, 0.035 if k % 2 == 1 else 0.02, 0.95, 0.95, 4.0)
	return _wav(b, true)
