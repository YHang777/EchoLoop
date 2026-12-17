extends Node
## Test helper: pins a PlayerView camera to a fixed transform after the game has moved it
## (runs late in the frame: high process_priority), hides the crew / guards / hint labels,
## and optionally the ceiling. Used by props_shots.gd.

var cam: Camera3D
var heist: Heist3D
var xf := Transform3D()
var fov := 62.0
var ceiling := true


func _ready() -> void:
	process_priority = 100000


func _process(_delta: float) -> void:
	if cam:
		cam.global_transform = xf
		cam.fov = fov
		cam.cull_mask = 0xFFFFF & ~(8 | 16 | 128 | 256)
	if heist and is_instance_valid(heist):
		heist._ceiling_root.visible = ceiling
		for c in heist._chars.values():
			c["root"].visible = false
		for g in heist._guards:
			g["root"].visible = false
		for h in heist._hints:
			h[0].visible = false
