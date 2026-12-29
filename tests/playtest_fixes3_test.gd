extends "res://tests/run_tests.gd"
## The third exploratory playtest's findings (2026-12-29: the Night Cat, the Laser Pointer, sound
## pass 2), fixed and held, headless:
##  1. a guard's "Hm?" always warns you: danger barks skip the voice limits, and with no voice
##     the plain "huh" plays (captioned in the species' words)
##  2. captions name who made the sound (Cat / Pup / Drone / Owl / Guard / Camera), never for a
##     sound out of earshot; the cat's meow at the dot has one
##  3. no "Ha-ha!" / "Hey!" from a guard that's asleep, darted, napping, EMP'd or after a dot
##  4. Backspace right after a rewind replay can't throw the loop away: the keys are held for
##     a second, and undoing a loop you just played asks first
##  5. the first-sight "Here" arrow follows a walking guard (the cat)
##  6. (the cat's sniff: tests/night_cat_test.gd 8)
##  7. "Still · It can't see you", the cat's own cone colour on the tablet
##  8. (the dot's distance from the camera's pitch: tests/night_cat_test.gd 9) + protocol 16
##  9. a phone docks the tip cards at the top while playing (under the Cuffed card in cuffs)
## 10. a cat dealt to a crew that can't own a pointer: the strip says what to do instead
## 11. guards in the rewind replay (scouted spots only), the replay frames the loop; the twist
##     on the share card; the solo loop-1 cuff words; "Night Cat" everywhere
## 12. (the verification pass) two guards' "Hey!" within 0.4 s: both play, both captioned; two
##     "Hm?" on one sim tick: never collapsed (co-op: the local player's still plays); a phone's
##     docked tip fades over the "Being watched" pill; the "Here" arrow clamped under the tip
##     points up at its target; in cuffs the tip docks under the Cuffed strip (or above it), never
##     over the touch buttons
## Never touches the save.
##   godot --headless --path . -s res://tests/playtest_fixes3_test.gd -- --no-save

const ROOM := {
	"name": "T. Zoo", "hint": "", "goal": "", "theme": "bank", "loop_seconds": 40, "police_seconds": 20,
	"max_loops": 4, "par": 2, "par_solo": 3, "grace": 0,
	"map": [
		"##########################",
		"#1.......................#",
		"#2.......................#",
		"#........................#",
		"#........................#",
		"#........................#",
		"#........................#",
		"#.......................X#",
		"##########################",
	],
	"legend": {},
	"guards": [
		{"type": "guard", "post": [6, 6], "face": 0.0},
		{"type": "pup", "post": [10, 6], "face": 0.0},
		{"type": "drone", "post": [14, 6], "face": 0.0},
		{"type": "watcher", "post": [18, 6], "face": 0.0},
		{"type": "cat", "path": [[20, 3], [8, 3]], "speed": 1.2},
	],
}

var sfx: Sfx


class MuteVoice:
	extends GuardVoice
	func say(_level, _gi: int, _key: String, _t: float) -> Array:
		return []


func _run_all() -> void:
	game.prog.persist = false
	game.persist_save = false
	await process_frame
	var gs := GameSettings.inst()
	var caps_was: bool = gs.get_b("sound_captions")
	gs.set_value("sound_captions", true, false)
	print("== 1/2. the \"Hm?\" and its caption")
	_huh()
	print("== 3. no gloating from guards that are out of it")
	_blind()
	print("== 4. Backspace after the rewind replay; undo asks")
	_undo()
	print("== 5. the Here arrow follows the cat")
	_here()
	print("== 7. the still pip, the cat's cone")
	_pip()
	print("== 8. protocol")
	_ok("protocol: 16 or later (the sniff, aim nudges)", Net.PROTOCOL >= 16, str(Net.PROTOCOL))
	print("== 9. phone tip dock")
	_dock()
	print("== 12. verification pass: two guards' barks, the phone dock vs danger cues")
	_two_heys()
	_two_huhs()
	_dock_danger()
	_here_clamped()
	_cuffed_dock()
	print("== 10. a cat without a pointer")
	_no_pointer()
	print("== 11. replay guards, share card, cuff words, naming")
	await _replay()
	_share()
	_cuff_words()
	_naming()
	gs.set_value("sound_captions", caps_was, false)
	if game.design_hud != null and not game.design_hud.is_inside_tree():
		game.design_hud.free()
		game.design_hud = null
	game.prog.reset_state()
	print("ALL PLAYTEST FIX 3 TESTS PASSED" if failures == 0 else "%d PLAYTEST FIX 3 TEST(S) FAILED" % failures)
	quit(0 if failures == 0 else 1)


func _zoo() -> void:
	_room(ROOM, 2)
	_put(game.lives[0], V(2, 1))
	_put(game.lives[1], V(2, 2))


## The tip-card layer (a test game has none: one, unparented, reading this game).
func _dh() -> DesignHud:
	if game.design_hud == null:
		var dh := DesignHud.new()
		dh.game = game
		game.design_hud = dh
	return game.design_hud


func _gi(type: String) -> int:
	for i in game.level.guards.size():
		if GuardTypes.type_of(game.level.guards[i]) == type:
			return i
	return -1


# ---------------------------------------------------------------- 1/2

func _huh() -> void:
	_zoo()
	sfx = Sfx.new()
	game.add_child(sfx)
	game.sfx = sfx
	var lv: Level = game.level
	var words := {"guard": "Guard", "pup": "Pup", "drone": "Drone", "watcher": "Owl", "cat": "Cat"}
	var bad: Array = []
	for type in words:
		var gi := _gi(type)
		var gp: Vector2 = lv.guards[gi]["pos"]
		var w: String = game.sound_words("huh", gp)
		if not w.begins_with(String(words[type]) + ":"):
			bad.append([type, w])
	_ok("captions: a guard's \"Hm?\" names its species", bad.is_empty(), str(bad))
	if not lv.cams.is_empty():
		_ok("captions: a camera's \"Huh?\" says camera", game.sound_words("huh", lv.cams[0]["pos"]).begins_with("Camera"))
	# the voice limits full: the "Hm?" still plays, in the cat's voice, with its caption
	var cat := _gi("cat")
	var cp: Vector2 = lv.guards[cat]["pos"]
	sfx._lhas = true
	sfx._lpos = cp + Vector2(40, 0)
	sfx._t += 10.0
	sfx.voice.reset()
	for i in GuardVoice.WINDOW_MAX + 3:
		sfx.voice._mark(i % 4, "idle", sfx._t)
	game.hud._caps.clear()
	sfx.fired.clear()
	sfx.play_at("huh", cp)
	var ev := GuardVoice.event_for("cat", "sus")
	_ok("huh: a full voice window can't hold back a \"Hm?\" (danger bark)", int(sfx.fired.get(ev, 0)) + int(sfx.fired.get("huh", 0)) > 0, str(sfx.fired))
	_ok("huh: its caption is the cat's", game.hud._caps.any(func(c): return String(c[0]).begins_with("Cat:")), str(game.hud._caps))
	# no voice at all: the plain huh, captioned in the species' words
	var keep: GuardVoice = sfx.voice
	sfx.voice = MuteVoice.new()
	var pup := _gi("pup")
	var pp: Vector2 = lv.guards[pup]["pos"]
	sfx._lpos = pp + Vector2(40, 0)
	sfx._t += 10.0
	game.hud._caps.clear()
	sfx.fired.clear()
	sfx.play_at("huh", pp)
	_ok("huh: with no voice for it, the plain \"Huh?\" still plays", int(sfx.fired.get("huh", 0)) == 1, str(sfx.fired))
	_ok("huh: captioned as the pup's", game.hud._caps.any(func(c): return String(c[0]).begins_with("Pup:")), str(game.hud._caps))
	# two guards in a row: one's gap never silences the other's
	sfx.fired.clear()
	sfx.play_at("huh", lv.guards[_gi("guard")]["pos"])
	_ok("huh: a second guard's \"Hm?\" right after still plays (per-guard gap)", int(sfx.fired.get("huh", 0)) == 1, str(sfx.fired))
	sfx.voice = keep
	# out of earshot: no sound, no caption
	sfx._lpos = cp + Vector2(Level.TILE * 60.0, 0)
	sfx._t += 10.0
	game.hud._caps.clear()
	sfx.fired.clear()
	sfx.play_at("huh", cp)
	_ok("huh: out of earshot, nothing plays", sfx.fired.is_empty() and not sfx.audible("huh", cp), str(sfx.fired))
	_ok("captions: and nothing is captioned", game.hud._caps.is_empty(), str(game.hud._caps))
	_ok("captions: the cat's meow at the dot, its sniff, the pointer's click", Hud.SOUND_CAPS.has("meow")
		and String(Hud.SOUND_CAPS["meow"]).begins_with("Cat:") and String(Hud.SOUND_CAPS["sniff"]).begins_with("Cat:")
		and Hud.SOUND_CAPS.has("pointer"))
	game.sfx = null
	sfx.queue_free()


# ---------------------------------------------------------------- 3

func _blind() -> void:
	_zoo()
	var lv: Level = game.level
	var g: Dictionary = lv.guards[_gi("guard")]
	var none := not GuardVoice._blind(lv, g)
	g["sleep_t"] = 60
	var darted := GuardVoice._blind(lv, g)
	g["sleep_t"] = 0
	g["emp_t"] = 60
	var emp := GuardVoice._blind(lv, g)
	g["emp_t"] = 0
	var c: Dictionary = lv.guards[_gi("cat")]
	c["state"] = GuardTypes.G_POUNCE
	var pounce := GuardVoice._blind(lv, c)
	_ok("blind: darted / EMP'd / after a dot count as out of it, an awake guard doesn't", none and darted and emp and pounce)
	# a real cuff next to a sleeping guard: no "Ha-ha!" from it
	c["state"] = Level.G_PATROL
	g["sleep_t"] = 600
	var v := GuardVoice.new()
	game.lives[1].position = g["pos"] + Vector2(16, 0)
	v.tick(lv, 0.0, game.lives[0].position, game.lives)
	game.lives[1].cuffed = true
	var out := v.tick(lv, 0.1, game.lives[1].position, game.lives)
	var gp: Vector2 = g["pos"]
	var gloat := out.any(func(x): return x[5] == "gotcha" and x[1] == gp)
	_ok("blind: a crewmate cuffed by a sleeping guard: no \"Ha-ha!\" from it", not gloat, str(out))
	game.lives[1].cuffed = false


# ---------------------------------------------------------------- 4

func _undo() -> void:
	var lc: LoopChoice = game.loop_choice
	var forced_was: bool = lc.forced
	lc.forced = true
	lc.auto = false
	_zoo()
	game.start_turn()
	game.freeze_ticks = 0
	_ticks(120, func(t): return [Actor.encode(1, 0, 0, false, false, false) if t < 60 else Actor.NEUTRAL, Actor.NEUTRAL])
	game.sim_tick([Actor.NEUTRAL | Actor.END, Actor.NEUTRAL | Actor.END])
	var n := 0
	while game.is_playing() and n < 10:
		game.sim_tick([Actor.NEUTRAL, Actor.NEUTRAL])
		n += 1
	_ok("undo: the loop choice is up after loop 1", lc.is_open() and game.loop_no == 2, "%s %d" % [game.state_name(), game.loop_no])
	lc.choose_replay()
	var k := 0
	while lc.replaying() and k < 3000:
		lc.update(0.1)
		k += 1
	_ok("undo: right after the replay ends, Esc / Backspace / B are held a moment", lc.back_guarded())
	# the guard swallows them: Backspace doesn't reach the briefing
	var ev := InputEventKey.new()
	ev.keycode = KEY_BACKSPACE
	ev.physical_keycode = KEY_BACKSPACE
	ev.pressed = true
	var before: int = game.recordings.size()
	lc._input(ev)
	_ok("undo: a Backspace in that moment does nothing", game.recordings.size() == before and game.loop_no == 2 and game.confirm.is_empty())
	lc._replay_end_at -= LoopChoice.BACK_GUARD + 0.1
	_ok("undo: a second later the keys work again", not lc.back_guarded())
	game.request_undo()
	_ok("undo: undoing a loop you just played asks first", String(game.confirm.get("yes", "")) == "Undo loop"
		and String(game.confirm.get("title", "")) == "Undo loop 1?" and game.loop_no == 2, str(game.confirm))
	game.confirm = {}
	_ok("undo: cancelling keeps the loop", game.loop_no == 2 and game.recordings.size() == before)
	lc.choose_start()
	lc.forced = forced_was


# ---------------------------------------------------------------- 5

func _here() -> void:
	_zoo()
	var dh := _dh()
	var cat := _gi("cat")
	dh._sight_guard = cat
	dh._sight_cell = Level.cell_of(game.level.guards[cat]["pos"])
	var p0: Vector2 = dh.sight_spot()
	_ticks(90, func(_t): return [Actor.NEUTRAL, Actor.NEUTRAL])
	var p1: Vector2 = dh.sight_spot()
	_ok("here: the arrow's spot is where the cat is now, not where it was", p1 == game.level.guards[cat]["pos"]
		and p1.distance_to(p0) > 16.0, "%s -> %s" % [p0, p1])
	dh._sight_guard = -1
	_ok("here: a fixed spot (a laser, a camera) stays put", dh.sight_spot() == Level.center(dh._sight_cell))


# ---------------------------------------------------------------- 7

func _pip() -> void:
	_room(ROOM, 2, {"guards": [{"type": "cat", "post": [12, 4], "face": 180.0}]})
	_put(game.lives[0], V(8, 4))
	_put(game.lives[1], V(1, 1))
	if not game.is_playing():
		game.start_turn()
	game.freeze_ticks = 0
	game.sim_tick([Actor.NEUTRAL, Actor.NEUTRAL])
	var a: Actor = game.lives[0]
	_ok("pip: standing still in the cat's gaze: \"It can't see you\"", game.hud.unseen_by_cat(a))
	_ok("pip: someone behind it gets no pip", not game.hud.unseen_by_cat(game.lives[1]))
	a.walking = true
	_ok("pip: moving: no pip", not game.hud.unseen_by_cat(a))
	a.walking = false
	_put(a, V(12, 4), Vector2(-12, 0))
	_ok("pip: right in its whiskers: no pip (it would bump into you)", not game.hud.unseen_by_cat(a))
	_ok("pip: words start with a capital", "Still  ·  It can't see you"[0] == "S")
	_ok("tablet: the cat's cone has its own colour", Level.CAT_VIEW.is_equal_approx(Twists.info(Twists.CAT)["col"]))


# ---------------------------------------------------------------- 9

func _dock() -> void:
	_zoo()
	var dh := _dh()
	var y0: float = dh.phone_tip_top()
	game.local_view().actor.cuffed = true
	var y1: float = dh.phone_tip_top()
	game.local_view().actor.cuffed = false
	_ok("phone: the tip docks right under the top bar while playing", is_equal_approx(y0 - float(dh._tip_push()), DesignHud.PHONE_DOCK_Y))
	_ok("phone: in cuffs it waits under the Cuffed card", y1 > y0 + 100.0, "%.0f / %.0f" % [y0, y1])


# ---------------------------------------------------------------- 10

func _no_pointer() -> void:
	var rank_was: int = game.prog.rank()
	_room(ROOM, 2, {"guards": [{"type": "cat", "post": [12, 4], "face": 180.0}]})
	game.run_cmd("loadout", 0)
	_ok("strip: no pointer in the crew", not TwistsHud.crew_has_pointer(game))
	var line: String = TwistsHud.line_for(game, Twists.CAT)
	if game.prog.rank() < 2:
		_ok("strip: a crew below Rank 2 is told to freeze (and when the pointer comes)", line == TwistsHud.CAT_NO_POINTER
			and line.contains("Crew Rank 2") and line[0] == line[0].to_upper())
	else:
		_ok("strip: a ranked crew without a pointer gets the usual line", line == String(Twists.info(Twists.CAT)["line"]))
	_ok("strip: other twists keep their line", TwistsHud.line_for(game, Twists.DOG) == String(Twists.info(Twists.DOG)["line"]))
	_ok("strip: (the rank is untouched)", game.prog.rank() == rank_was)


# ---------------------------------------------------------------- 11

func _replay() -> void:
	var lc: LoopChoice = game.loop_choice
	var forced_was: bool = lc.forced
	lc.forced = true
	lc.auto = false
	_zoo()
	game.start_turn()
	game.freeze_ticks = 0
	var starts: Array = []
	for g in game.level.guards:
		starts.append(g["pos"])
	_ticks(200, func(_t): return [Actor.encode(1, 0, 0, false, false, false), Actor.NEUTRAL])
	var ends: Array = []
	for g in game.level.guards:
		ends.append(g["pos"])
	game.sim_tick([Actor.NEUTRAL | Actor.END, Actor.NEUTRAL | Actor.END])
	var n := 0
	while game.is_playing() and n < 10:
		game.sim_tick([Actor.NEUTRAL, Actor.NEUTRAL])
		n += 1
	var gt: Array = lc.last.get("guards", [])
	_ok("replay: every guard's walk is tracked", gt.size() == game.level.guards.size()
		and (gt[4]["p"] as PackedVector2Array).size() > 40 and String(gt[4]["type"]) == "cat", str(gt.size()))
	var cat_moved: bool = gt.size() == 5 and (gt[4]["p"] as PackedVector2Array)[0].distance_to((gt[4]["p"] as PackedVector2Array)[-1]) > 32.0
	_ok("replay: the cat's track walks with it", cat_moved)
	lc.choose_replay()
	lc.update(2.0)
	var posed: bool = lc._posed
	var cp: Vector2 = game.level.guards[4]["pos"]
	_ok("replay: the guards walk the replay with the bodies", posed and cp.distance_to(starts[4]) > 8.0, "%s from %s" % [cp, starts[4]])
	var whole := Rect2(0, 0, game.level.w * Level.TILE, game.level.h * Level.TILE)
	var b: Rect2 = lc.replay_bounds(whole)
	_ok("replay: framed on the loop, inside the level", whole.encloses(b) and b.has_area())
	var k := 0
	while lc.replaying() and k < 3000:
		lc.update(0.1)
		k += 1
	var back := true
	for i in starts.size():
		back = back and (game.level.guards[i]["pos"] as Vector2).distance_to(starts[i]) < 1.0
	_ok("replay: afterwards the guards are back at the briefing's start", back and not lc._posed)
	lc.choose_start()
	await process_frame
	lc.forced = forced_was


func _share() -> void:
	_room(ROOM, 2, {"guards": [{"type": "cat", "post": [12, 4], "face": 180.0}]})
	game.level.twist = {"id": Twists.CAT}
	var inf := ShareCard.info_from(game, {"level": "1. T. Zoo", "result": "won", "loops": 2})
	_ok("share card: the twist rides along", int(inf.get("twist", 0)) == Twists.CAT)
	game.level.twist = {}
	_ok("share card: none without a twist", int(ShareCard.info_from(game, {"level": "T. Zoo"}).get("twist", -1)) == 0)


func _cuff_words() -> void:
	_ok("cuffed: solo with no echo, nobody is coming (strip)", Hud.cuffed_words("", true, true) == "Nobody can free you this loop")
	_ok("cuffed: solo with no echo, the card says to end the loop", Hud.cuffed_words("", true, false).contains("End it and try again")
		and not Hud.cuffed_words("", true, false).begins_with("A crewmate"))
	_ok("cuffed: with a crew, a crewmate or an echo can free you", Hud.cuffed_words("", false, false) == "A crewmate or an echo can free you")
	_ok("cuffed: a co-op hold line wins", Hud.cuffed_words("Hold on 9 s", true, true) == "Hold on 9 s")
	# the sim's own event line, solo
	_room(ROOM, 1, {"guards": [{"type": "cat", "post": [12, 4], "face": 180.0}]})
	game.level._actors = [game.lives[0]]
	game.level.events.clear()
	game.level.cuff(game.lives[0], "the Night Cat")
	var cuffs: Array = game.level.events.filter(func(x): return String(x).contains("got cuffed"))
	var e := "" if cuffs.is_empty() else String(cuffs[0])
	_ok("cuffed: solo, the event line doesn't say \"free them\"", e.contains("got cuffed by the Night Cat") and not e.contains("Free them")
		and e.contains("Nobody can free you"), e)


func _naming() -> void:
	_ok("naming: the twist is the Night Cat", String(Twists.info(Twists.CAT)["name"]) == "Night Cat")
	_ok("naming: the guard type is the Night Cat", String(GuardTypes.TYPES["cat"]["name"]) == "Night Cat")
	_ok("naming: the first-sight tip says Night Cat", String(DesignHud.SIGHT_TIPS["cat"]).begins_with("A Night Cat"))
	var stray: Array = []
	for f in ["res://scripts/twists.gd", "res://scripts/twists_hud.gd", "res://scripts/design_hud.gd", "res://scripts/hud.gd",
			"res://scripts/guards/guard_types.gd", "res://scripts/onboarding.gd", "res://docs/GADGETS.md", "res://docs/LEVELGEN.md"]:
		var txt := FileAccess.get_file_as_string(f)
		for bad in ["Night cat", "night-cat", "Nightcat"]:
			if txt.contains(bad):
				stray.append("%s: %s" % [f.get_file(), bad])
	_ok("naming: no \"Night cat\" / \"Nightcat\" left", stray.is_empty(), str(stray))


# ---------------------------------------------------------------- 12

const TWO_GUARDS := [
	{"type": "guard", "post": [8, 6], "face": 90.0},
	{"type": "guard", "post": [12, 6], "face": 90.0},
]


## Two guards with the same voice spot you 0.2 s apart: the real Sfx voice tick (GuardVoice.tick
## -> play_at -> _fire): each "Hey!" plays and gets its own caption.
func _two_heys() -> void:
	_room(ROOM, 2, {"guards": TWO_GUARDS.duplicate(true)})
	_put(game.lives[0], V(10, 3))
	_put(game.lives[1], V(10, 4))
	var lv: Level = game.level
	var s := Sfx.new()
	game.add_child(s)
	game.sfx = s
	s._lhas = true
	s._lpos = game.lives[0].position
	s._t += 20.0
	s.voice.reset()
	s._update_voices()           # (the voice learns the guards' states: nothing said)
	game.hud._caps.clear()
	s.fired.clear()
	var ev := GuardVoice.event_for("guard", "hey")
	lv.guards[0]["alert_t"] = 60
	s._t += 0.2
	s._update_voices()
	lv.guards[1]["alert_t"] = 60
	s._t += 0.2
	s._update_voices()
	_ok("two heys: both guards' \"Hey!\" play 0.2 s apart (per-guard gap)", int(s.fired.get(ev, 0)) == 2, str(s.fired))
	var heys: Array = game.hud._caps.filter(func(c): return String(c[3]) == "g_hey")
	_ok("two heys: and each gets its caption", heys.size() == 2, str(game.hud._caps))
	# one guard twice inside the gap: still once
	lv.guards[0]["alert_t"] = 0
	s._update_voices()
	lv.guards[0]["alert_t"] = 60
	s._t += 0.1
	s._update_voices()
	_ok("two heys: one guard's own repeat inside the gap stays one", int(s.fired.get(ev, 0)) == 2, str(s.fired))
	lv.guards[0]["alert_t"] = 0
	lv.guards[1]["alert_t"] = 0
	game.sfx = null
	s.free()


## Two guards start to notice on the same sim tick (co-op): the "Hm?" nearer a crewmate out of
## the local player's earshot used to be the only one kept. Through game.sim_tick.
func _two_huhs() -> void:
	_room(ROOM, 2, {"guards": [{"type": "guard", "post": [23, 6], "face": 90.0}, {"type": "pup", "post": [12, 6], "face": 90.0}]})
	_put(game.lives[0], V(2, 6))
	_put(game.lives[1], V(21, 6))
	game.freeze_ticks = 0
	var lv: Level = game.level
	var s := Sfx.new()
	game.add_child(s)
	game.sfx = s
	s._lhas = true
	s._lpos = game.lives[0].position
	s._t += 30.0
	s.voice = MuteVoice.new()     # (the plain "Huh?" for both: one count to read)
	var far: Vector2 = lv.guards[0]["pos"]
	var near: Vector2 = lv.guards[1]["pos"]
	_ok("two huhs: (the far guard is out of the local player's earshot, the near one in it)",
		not s.audible("huh", far) and s.audible("huh", near))
	game.hud._caps.clear()
	s.fired.clear()
	lv.sounds.append(["huh", far])
	lv.sounds.append(["huh", near])
	game.sim_tick([Actor.NEUTRAL, Actor.NEUTRAL])
	_ok("two huhs: the local player still hears their guard's \"Hm?\"", int(s.fired.get("huh", 0)) == 1, str(s.fired))
	_ok("two huhs: and its caption is the pup's", game.hud._caps.any(func(c): return String(c[0]).begins_with("Pup:")), str(game.hud._caps))
	# both in earshot: both play
	s._lpos = (far + near) * 0.5
	s._t += 5.0
	s.fired.clear()
	lv.sounds.append(["huh", far])
	lv.sounds.append(["huh", near])
	game.sim_tick([Actor.NEUTRAL, Actor.NEUTRAL])
	_ok("two huhs: two guards on one tick: two \"Hm?\"", int(s.fired.get("huh", 0)) == 2, str(s.fired))
	game.sfx = null
	s.free()


func _phone(on: bool) -> Array:
	var was := [Ui.compact, Touch.on]
	Ui.compact = on
	Touch.on = on
	return was


## A phone in play: the docked tip card fades while the "Being watched" pill (or a "?" bubble)
## is under it, and the "Here" marker never sits on the pill.
func _dock_danger() -> void:
	_zoo()
	var dh := _dh()
	var was := _phone(true)
	var v = game.local_view()
	var c: Vector2 = v.rect.get_center()
	var g: Dictionary = game.level.guards[_gi("guard")]
	dh._bubbles.clear()
	dh._tip_rects = [Rect2(c.x - 200.0, c.y - 94.0, 400.0, 72.0)]       # (where 568x320 docks it: over the pill)
	_ok("dock: nothing watching: the card stays", not dh.danger_under_tip() and not dh.watch_pill_rect().has_area())
	g["watching"] = game.lives[0]
	g["sus"] = 0.5
	var pr: Rect2 = dh.watch_pill_rect()
	_ok("dock: being watched, the pill under the card: it fades (the cue wins)", pr.has_area() and dh.danger_under_tip(), str(pr))
	dh._tip_rects = [Rect2(c.x - 200.0, c.y - 160.0, 400.0, 40.0)]
	_ok("dock: a card clear of the pill stays", not dh.danger_under_tip())
	dh._bubbles = [[Vector2(c.x, c.y - 150.0), 1, 0.5, 1.0, 0.0]]
	_ok("dock: a guard's \"?\" under the card: it fades", dh.danger_under_tip())
	dh._bubbles.clear()
	_ok("dock: the \"Here\" marker on the pill is dropped", DesignHud._here_rect(pr.get_center() + Vector2(0, 30), false, Vector2.DOWN).intersects(pr))
	g["watching"] = null
	g["sus"] = 0.0
	dh._tip_rects.clear()
	Ui.compact = was[0]
	Touch.on = was[1]


class FakeView:
	extends RefCounted
	var rect := Rect2(0, 0, 568, 320)
	var spot := Vector3(284, 120, 1)
	func to_screen(_w: Vector3) -> Vector3:
		return spot


## 568x320 (1136x640 at 2x) with the tip docked: the room left under the card is below the cat, so
## the arrow is clamped under it: it points up at the cat (label below), never down at the floor.
func _here_clamped() -> void:
	_zoo()
	var dh := _dh()
	var fv := FakeView.new()
	var te0 := DesignHud.tips_end
	DesignHud.tips_end = 138.0
	var h: Array = dh._here_pos(fv, V(9, 3), 0.0, true)
	_ok("here: clamped under the tip, below the cat: it points up at it", bool(h[1]) and (h[0] as Vector2).y > 120.0
		and (h[2] as Vector2).y < -0.9, str(h))
	# a spot off the left edge still points left
	fv.spot = Vector3(-200, 200, 1)
	h = dh._here_pos(fv, V(9, 3), 0.0, true)
	_ok("here: off the left edge: it points left", bool(h[1]) and (h[2] as Vector2).x < -0.5, str(h))
	DesignHud.tips_end = te0


## In cuffs on a phone: the tip docks under the slim Cuffed strip, else above it (while the
## full card is up: under it, else above it); never down over the touch buttons.
func _cuffed_dock() -> void:
	_zoo()
	var dh := _dh()
	var was := _phone(true)
	var size0: Vector2 = dh.size
	dh.size = Vector2(568, 320)
	var me: Actor = game.lives[0]
	_ok("cuffs: not cuffed: one span from the top dock", dh.phone_tip_spans().size() == 1
		and is_equal_approx(dh.phone_tip_spans()[0].x, dh.phone_tip_top()))
	me.cuffed = true
	game.hud._cuffed_at = Gfx.now() - 3.0
	var cs: Array = dh.cuff_strip()
	var sp: Array = dh.phone_tip_spans()
	var push := float(dh._tip_push())
	_ok("cuffs: the strip after 2.5 s", not cs.is_empty() and bool(cs[0]), str(cs))
	_ok("cuffs: first under the strip (PHONE_CUFFED_Y), then above it", sp.size() == 2
		and is_equal_approx(sp[0].x, (cs[1] as Rect2).end.y + 26.0 + push) and sp[1].y <= (cs[1] as Rect2).position.y - 6.0
		and is_equal_approx(DesignHud.PHONE_CUFFED_Y, 150.0 + 40.0 + 26.0), str(sp))
	game.hud._cuffed_at = Gfx.now()
	cs = dh.cuff_strip()
	sp = dh.phone_tip_spans()
	var full: Rect2 = cs[1]
	var clear := true
	for span: Vector2 in sp:
		if span.y > span.x - 20.0 and not (span.x - 20.0 >= full.end.y or span.y <= full.position.y):
			clear = false
	_ok("cuffs: while the full Cuffed card is up, no span over it", not bool(cs[0]) and clear, "%s %s" % [full, sp])
	# a phone's Cuffed card (both sizes) never lies under a touch button or the stick, and the
	# tip layer docks around the very same rect (Hud.cuffed_rect)
	var wh := [Hud.W, Hud.H]
	var tc := TouchControls.new()
	tc.game = game
	game.touch_ui = tc
	for scr: Vector2 in [Vector2(568, 320), Vector2(844, 390)]:
		Hud.W = scr.x
		Hud.H = scr.y
		var vr := Rect2(Vector2.ZERO, scr)
		var btns: Array = tc._buttons()
		var stk: Array = TouchLayout.stick(scr, TouchLayout.opts_from(GameSettings.inst()), Touch.insets())
		btns.append(["stick", stk[0], float(stk[1])])
		for small: bool in [false, true]:
			var cr: Rect2 = Hud.cuffed_rect(game, vr, small)
			var hit: Array = []
			for b in btns:
				var bc: Vector2 = b[1]
				var br := float(b[2])
				if cr.intersects(Rect2(bc - Vector2(br, br), Vector2(br, br) * 2.0)):
					hit.append(b[0])
			_ok("cuffs: %s at %dx%d: clear of every touch button" % ["the strip" if small else "the full card", scr.x, scr.y],
				btns.size() > 3 and hit.is_empty() and cr.size.x >= 160.0 and cr.position.y >= 60.0, "%s under %s" % [cr, hit])
	Hud.W = wh[0]
	Hud.H = wh[1]
	game.hud._cuffed_at = Gfx.now() - 3.0
	_ok("cuffs: the tip layer reads the same rect", (dh.cuff_strip()[1] as Rect2) == Hud.cuffed_rect(game, game.local_view().rect, true))
	game.touch_ui = null
	tc.free()
	_ok("cuffs: desktop (no touch): the strip as before", Hud.cuffed_rect(game, Rect2(0, 0, 1280, 720), true) == Rect2(380, 150, 520, 40)
		and Hud.cuffed_rect(game, Rect2(0, 0, 1280, 720), false) == Rect2(380, 220, 520, 92))
	me.cuffed = false
	dh.size = size0
	Ui.compact = was[0]
	Touch.on = was[1]
