extends "res://tests/playtest/playtest.gd"
## In-game proof of the crew emotes (docs/ART_BIBLE.md section 7) at gameplay camera
## distance: a crewmate's ping wave in first and third person, the victory hops / thumbs-up
## behind the real WON card, the "busted" slump behind the FAILED card. Needs a GPU; never
## writes the save:
##   godot --path . --resolution 1920x1080 --script res://tests/playtest/emote_ingame.gd -- --no-save [tag=a]
## Writes shots/art_emo_<tag>_<view>.png.

var tag := "a"


func _shot(name: String, frames: int) -> void:
	await _wait(frames)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/art_emo_%s_%s.png" % [tag, name])
	print("shot ", name)


func _face(b: Actor) -> void:
	var a: Actor = game.lives[0]
	look((b.position - a.position).angle(), -0.12)


## Spread the crew out in a fan in front of the local player (a shot set-up only).
func _fan() -> void:
	var a: Actor = game.lives[0]
	var b1: Actor = game.lives[1]
	var d: Vector2 = (b1.position - a.position).normalized()
	if d == Vector2.ZERO:
		d = Vector2.RIGHT
	var side := Vector2(-d.y, d.x)
	for i in range(1, game.lives.size()):
		var p: Vector2 = a.position + d * 92.0 + side * (i - 2) * 44.0
		game.lives[i].position = p
		game.lives[i].prev_position = p
		game.lives[i].facing = -d


func _ping(b: Actor) -> void:
	game.pings.append({"pos": b.position, "tag": b.tag, "until": game.tick + 600, "color": b.color, "kind": 0,
		"ghost": false})


func _main() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("tag="):
			tag = a.substr(4)
	await _wait(5)
	game.prog.persist = false
	begin(0, 4)
	start()
	await _wait(30)
	_fan()
	# ---- a ping wave, first person: look at crewmate 2 and have them ping
	var b: Actor = game.lives[1]
	game.third_person = false
	_face(b)
	await _wait(20)
	_ping(b)
	await _shot("ping_fp", 22)
	# ---- third person
	game.third_person = true
	game.pings.clear()
	await _wait(90)
	_face(game.lives[2])
	await _wait(10)
	_ping(game.lives[2])
	await _shot("ping_tp", 22)
	# ---- the FAILED card (the police arrive): the busted slump
	game.pings.clear()
	game._fail({"actor": null, "by": null})
	await _shot("failed_0", 26)
	await _shot("failed_1", 40)
	await _shot("failed_2", 120)
	# ---- the WON card: victory hops and thumbs-up behind it
	begin(0, 4)
	start()
	game.third_person = true
	await _wait(30)
	_fan()
	_face(game.lives[2])
	await _wait(20)
	game._win()
	await _shot("won_0", 8)
	await _shot("won_1", 42)
	await _shot("won_2", 45)
	quit()
