class_name PlayerView
extends RefCounted
## One player's screen: its own 3D viewport and camera (split screen), first-person
## arms, the item held in view, and the look angles that player controls.

var index := 0
var player := "A"
var vp: SubViewport
var cam: Camera3D
var arms: Node3D
var held: Node3D
var held_kind := ""
var arms_built := false
var actor: Actor
var yaw := 0.0
var pitch := -0.08
var bob := 0.0          # walk cycle phase (radians; one footstep per PI), driven by distance walked
var bob_amp := 0.0      # 0 standing .. 1 walking (eases over 0.15 s)
var tp_dist := 2.2      # third-person camera distance (smoothed)
var duct := 0.0         # 0 .. 1: eases the third-person camera into its low crawl-duct framing
var use_at := -10.0     # visual only: when this player last pressed use / throw / a lock pin (hand reach)
var throw_at := -10.0   # visual only: when this player last threw (wind-up and toss)
var throw_kind := ""    # what was thrown (kept in view for the wind-up)
var cam_xform := Transform3D()
var rect := Rect2(0, 0, 1152, 648)   # where it is drawn, in HUD coordinates
var active := false


## Converts a world point to HUD coordinates. z < 0 means it is behind the camera.
func to_screen(world: Vector3) -> Vector3:
	var behind := cam.is_position_behind(world)
	var p := cam.unproject_position(world)
	var k := rect.size / Vector2(vp.size)
	var s := rect.position + p * k
	return Vector3(s.x, s.y, -1.0 if behind else 1.0)
