class_name PlayerView
extends RefCounted
## One player's screen: its own 3D viewport and camera (split screen), first-person
## arms, the item held in view, and the look angles that player controls.

# third person (heists and the hideout), a wall at your back: no room behind you, so the camera rises and steps out to the side and looks
# past your body (straight in along the shoulder, your own see-through egg filled half the screen)
const TP_TIGHT := Vector2(0.8, 1.7)     # m of room behind: fully tight .. not at all
const TP_TIGHT_LIFT := 0.6
const TP_TIGHT_SHOULDER := 0.85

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
var arms_cop := false    # the arms are a guard player's (sides swap between rounds)
var lie := 0.0          # 1 = flat on the floor (a guard player who was shoved), smoothed
var tight := 0.0        # third person: 1 = a wall at your back, the camera is up and out to the side (smoothed)
var tp_dist := 2.2      # third-person camera distance (smoothed)
var duct := 0.0         # 0 .. 1: eases the third-person camera into its low crawl-duct framing
var use_at := -10.0     # visual only: when this player last pressed use / throw / a lock pin (hand reach)
var throw_at := -10.0   # visual only: when this player last threw (wind-up and toss)
var throw_kind := ""    # what was thrown (kept in view for the wind-up)
var cam_xform := Transform3D()
# first person: the camera blends out to third person while this player emotes or does a held
# action (their own body is out of sight from the eyes), and back after (presentation only)
var auto_raw := 0.0     # 0 first person .. 1 the third-person camera (linear; auto_k eases it)
var auto_k := 0.0       # the blend actually used this frame (smoothstep of auto_raw)
var auto_run := 0.0     # s the current action has lasted (0 when none)
var auto_off := 0.0     # s since it ended (the camera waits a moment before returning)
var auto_veto := false  # the view was toggled during this action: that choice holds until it ends
var emote_left := 0.0   # s left of the emote this player is playing (game._on_emote)
var rect := Rect2(0, 0, 1152, 648)   # where it is drawn, in HUD coordinates
var active := false


## Converts a world point to HUD coordinates. z < 0 means it is behind the camera.
func to_screen(world: Vector3) -> Vector3:
	var behind := cam.is_position_behind(world)
	var p := cam.unproject_position(world)
	var k := rect.size / Vector2(vp.size)
	var s := rect.position + p * k
	return Vector3(s.x, s.y, -1.0 if behind else 1.0)
