extends "res://tests/playtest/rush_shots.gd"
## The game's name on the title screen. Writes shots/rush_name_title.png.


func _main() -> void:
	await _wait(150)
	await _snap("name_title")
	quit()
