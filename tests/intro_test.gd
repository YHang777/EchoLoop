extends SceneTree
## Headless check of the story intro: it never auto-plays in tests, runs start to end when
## fast-forwarded, sets the `intro_seen` flag, hands back to the title, and can be skipped.
## Run:  godot --headless --path . --script res://tests/intro_test.gd

const CREW_R := 0.5          # crew footprint radius (mesh AABB: 1.07 m across mittens, 0.84 m deep)
const GHOST_R := 0.52        # ghost hologram shell
const PROPS := [Rect2(0.35, -1.795, 1.9, 0.65), Rect2(-2.05, -1.85, 1.2, 0.7)]   # bench, press (x, z)
const BODY_R := 0.4          # body radius at prop height

var game
var failures := 0
var overlaps: Array = []
var ended := false
var was_skipped := false
var cin_now: Cinematic
var left_playing: Array = []


func _on_finished(skipped: bool) -> void:
	ended = true
	was_skipped = skipped
	left_playing = cin_now.audio_playing() if cin_now != null and is_instance_valid(cin_now) else []


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	root.add_child(game)
	_intro_main.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


## Every frame of the shop: visible characters keep their footprints apart and stay out of
## the bench / press / walls. The echo peeling out of A at the start of "echo" is deliberate.
func _audit(cin: Cinematic) -> void:
	var sh: Dictionary = Cinematic.SHOTS[cin.shot_index_at(cin.t)]
	if sh["set"] != "shop":
		return
	var lt: float = cin.t - cin.shot_mid(cin.shot_index_at(cin.t)) + float(sh["dur"]) * 0.5
	var cast := {"A": cin.crew_a, "B": cin.crew_b, "courier": cin.courier, "echoA": cin.ghost_a, "echoA2": cin.ghost_a2, "echoB": cin.ghost_b}
	var names: Array = []
	for n in cast:
		if (cast[n]["root"] as Node3D).visible:
			names.append(n)
	for i in names.size():
		var a: Dictionary = cast[names[i]]
		var pa: Vector3 = a["root"].position
		if pa.y > 0.4:
			continue      # airborne (the courier dropping in / leaping out)
		for j in range(i + 1, names.size()):
			var b: Dictionary = cast[names[j]]
			var pb: Vector3 = b["root"].position
			if pb.y > 0.4:
				continue
			if sh["id"] == "echo" and lt < 0.75 and "A" in [names[i], names[j]] and "echoA" in [names[i], names[j]]:
				continue
			var need := (GHOST_R if a["ghost"] else CREW_R) + (GHOST_R if b["ghost"] else CREW_R)
			var d := Vector2(pa.x - pb.x, pa.z - pb.z).length()
			if d < need:
				_hit("%s/%s %s@%.2f d=%.2f" % [names[i], names[j], sh["id"], lt, d])
		for r in PROPS:
			var q := Vector2(clampf(pa.x, r.position.x, r.end.x), clampf(pa.z, r.position.y, r.end.y))
			if q.distance_to(Vector2(pa.x, pa.z)) < BODY_R:
				_hit("%s/prop %s@%.2f" % [names[i], sh["id"], lt])
		if absf(pa.x) > 3.1 - CREW_R or pa.z < -2.2 + BODY_R or pa.z > 2.2 - BODY_R:
			_hit("%s/wall %s@%.2f" % [names[i], sh["id"], lt])


func _hit(s: String) -> void:
	var key := s.get_slice("@", 0)
	for o in overlaps:
		if String(o).get_slice("@", 0) == key:
			return
	overlaps.append(s)


func _intro_main() -> void:
	await process_frame
	game.state = game.State.TITLE
	_check(game.intro == null, "intro does not auto-play in test mode")
	_check(not bool(game._save.get_value("progress", "intro_seen", false)), "flag starts unset (tests never load the save)")

	# full run, fast-forwarded at 30 fps of film time
	if game.sfx == null:            # (test mode has no audio: the film's sounds, so its cues really fire here)
		game.sfx = Sfx.new()
		game.add_child(game.sfx)
		await process_frame
	game.sfx.build_intro(true)
	game.sfx.muted = false
	game.play_intro()
	var cin: Cinematic = game.intro
	cin_now = cin
	_check(cin != null, "play_intro() starts the cinematic")
	_check(cin.total > 80.0 and cin.total < 100.0, "film is ~90 s (%.1f s)" % cin.total)
	cin.finished.connect(_on_finished)
	var seen_shots := {}
	var steps := 0
	while game.intro != null and steps < 5000:
		cin.advance(1.0 / 30.0)
		seen_shots[cin.shot_index_at(cin.t)] = true
		_audit(cin)
		steps += 1
		if steps % 120 == 0:
			await process_frame
	_check(overlaps.is_empty(), "no characters interpenetrate each other or the furniture (%d hits%s)" % [overlaps.size(),
		"" if overlaps.is_empty() else ": " + ", ".join(overlaps.slice(0, 6))])
	_check(ended and not was_skipped, "cinematic reaches the end (not skipped)")
	_check(seen_shots.size() == Cinematic.SHOTS.size(), "every shot played (%d/%d)" % [seen_shots.size(), Cinematic.SHOTS.size()])
	_check(game.intro == null, "control returns to the game")
	_check(game.state_name() == "TITLE", "back on the title screen (%s)" % game.state_name())
	_check(bool(game._save.get_value("progress", "intro_seen", false)), "intro_seen flag is set")
	_check(left_playing.is_empty(), "no film sound plays on past the end (%s)" % [left_playing])
	await process_frame
	_check(game.sfx.intro_voices().is_empty(), "back on the title: no siren or other film cue still playing (%s)" % [game.sfx.intro_voices()])

	# skipped while the rooftop sirens wail: they stop with it, and none of the film's beds is left on
	game.play_intro()
	cin = game.intro
	cin_now = cin
	ended = false
	cin.finished.connect(_on_finished)
	var roof := 0
	for i in Cinematic.SHOTS.size():
		if Cinematic.SHOTS[i]["id"] == "rooftops":
			roof = i
	cin.seek(cin.shot_mid(roof) - float(Cinematic.SHOTS[roof]["dur"]) * 0.5 - 0.05)
	for i in 30:
		cin.advance(1.0 / 30.0)
		cin._update_audio(1.0 / 30.0)
		await process_frame
	_check("sirens" in game.sfx.intro_voices(), "the rooftop siren cue fires (%s)" % [game.sfx.intro_voices()])
	cin.skip()
	_check(ended and was_skipped and left_playing.is_empty(), "skipped mid-siren: every film sound stops (%s)" % [left_playing])
	await process_frame
	await process_frame
	_check(game.sfx.intro_voices().is_empty() and game.intro == null, "skipped: nothing of the film plays on the title")

	# the siren cue is a one-shot: its looping bed is not looped when fired as a cue
	var st: AudioStream = game.sfx._oneshot("sirens")
	_check(st is AudioStreamWAV and (st as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_DISABLED,
		"the siren cue plays once (the film's ambience player keeps the loop)")

	# seeking (used for screenshots) works anywhere without errors
	game.play_intro()
	cin = game.intro
	for i in Cinematic.SHOTS.size():
		cin.seek(cin.shot_mid(i))
	_check(true, "seek to every shot")
	# skip
	ended = false
	cin.finished.connect(_on_finished)
	cin.seek(10.0)
	cin.advance(0.5)
	cin.skip()
	await process_frame
	_check(ended and was_skipped and game.intro == null and game.state_name() == "TITLE", "skip ends it early and returns to the title")

	print("intro test: %s" % ("ALL PASSED" if failures == 0 else "%d FAILED" % failures))
	quit(failures)
