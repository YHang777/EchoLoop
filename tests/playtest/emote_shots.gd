extends "res://tests/playtest/playtest.gd"
## Emote wheel review (docs/ART_BIBLE.md "Emotes"): the wheel open on two picks, a live Party
## (confetti) and Faint in third person, then the next loop with the echo replaying both
## from its recording. Emotes go in as input bits (Actor.emote_bits), the way the wheel sends
## them. Needs a GPU; never writes the save:
##   godot --path . --resolution 1920x1080 --script res://tests/playtest/emote_shots.gd -- --no-save [tag=a]
## Writes shots/art_emote_<tag>_<view>.png.

var tag := "a"
const PARTY_AT := 150
const FAINT_AT := 215


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/art_emote_%s_%s.png" % [tag, name])
	print("shot ", name)


## Tick to `until`, adding the loop-1 emotes on their ticks when `record` (loop 2: the echo has them).
func _tick_to(plans: Array, sts: Array, until: int, record: bool) -> void:
	while game.is_playing() and game.tick < until:
		var ins: Array = bot_inputs(plans, sts)
		if record and game.tick == PARTY_AT:
			ins[0] = int(ins[0]) | Actor.emote_bits(0)
		elif record and game.tick == FAINT_AT:
			ins[0] = int(ins[0]) | Actor.emote_bits(4)
		game.sim_tick(ins)
		await process_frame


func _main() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("tag="):
			tag = a.substr(4)
	await _wait(5)
	game.prog.persist = false
	begin(0, 1)
	game.third_person = true
	# loop 1: stand at the spawn, Party, then Faint (recorded)
	var sts := start()
	var plans := [[{"wait": 400}]]
	look(0.0, -0.25)
	await _tick_to(plans, sts, PARTY_AT + 14, true)
	await _shot("live_party")
	await _tick_to(plans, sts, FAINT_AT + 75, true)
	await _shot("live_faint")
	# the wheel itself (hold T): aimed at Party, then at Smug slide
	game.emote_wheel = true
	game.ping_aim = Vector2(0, -80)
	await _wait(14)
	await _shot("wheel_party")
	game.ping_aim = Vector2(57, 57)
	await _wait(14)
	await _shot("wheel_slide")
	game.emote_wheel = false
	await _wait(12)
	var f0: int = game.cur[0]["frames"][PARTY_AT]
	print("recorded: party=%d faint=%d" % [Actor.emote_of(f0), Actor.emote_of(game.cur[0]["frames"][FAINT_AT])])
	sts = [{"step": 0}]
	run([[{"end": 1}]], sts)
	run([[]], sts, game.tick + 5)
	print("after loop 1: ", game.state_name())
	finish_loop()
	await _wait(5)
	# loop 2: you walk off a few steps, turn round and watch your echo replay them
	sts = start()
	game.third_person = false
	var away := [[V(5, 3), {"wait": 600}]]
	await _tick_to(away, sts, PARTY_AT - 30, false)
	var g: Actor = game.ghosts[0]
	var d: Vector2 = g.position - game.lives[0].position
	print("echo %s at %s, you at %s" % [g.tag, g.position, game.lives[0].position])
	look(d.angle(), -0.22)
	await _tick_to(away, sts, PARTY_AT + 16, false)
	await _shot("echo_party")
	await _tick_to(away, sts, FAINT_AT + 75, false)
	await _shot("echo_faint")
	quit()
