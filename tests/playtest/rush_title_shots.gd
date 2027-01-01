extends "res://tests/playtest/rush_shots.gd"
## The title with the Rush in its menu, and how the Rush's tags look in play. GPU.
## Writes shots/rush_title.png and shots/rush_title_phone.png.


func _main() -> void:
	await _wait(60)
	game.prog.persist = false
	game.menu_sel = 8
	await _wait(40)
	await _snap("title")
	Touch.on = true
	Touch.last = true
	Ui.compact = true
	root.size = Vector2i(1688, 780)
	await _wait(40)
	await _snap("title_phone")
	quit()
