class_name Actor
extends Node2D
## A crew member. The live player and every ghost run the SAME code: a ghost is
## just an actor fed recorded input instead of the keyboard. Because the world is
## deterministic, a ghost repeats its run exactly, unless the world is different
## this time (a door closed, the key is gone...). That difference is the game.

const SPEED := 1.6     # pixels per tick (60 ticks/s). 32 px = 1 tile = 2 m -> 6 m/s
const HALF := 9.0      # half size of the collision box
const RADIUS := 11.0
const YAW_STEPS := 1024

# One frame of input packed into an int:
#   bits 0-9   yaw (where you look, 1024 steps)
#   bits 10-11 forward/back + 1      bits 12-13 strafe + 1
#   bit 14 interact   bit 15 throw   bit 16 ping
const INTERACT := 1 << 14
const THROW := 1 << 15
const PING := 1 << 16
const CRACK := 1 << 17     # lock-picking puzzle solved this frame
const END := 1 << 18       # "end the loop now" vote (never replayed by ghosts)
const NEUTRAL := (1 << 10) | (1 << 12)   # standing still, looking east (0 would mean "walk back-left")

var player := "A"
var tag := "A"
var color := Color.WHITE
var is_ghost := false
var facing := Vector2.RIGHT
var held = null                     # item Dictionary or null
var frames := PackedInt32Array()    # recorded input (ghosts only)
var level: Level
var prev_position := Vector2.ZERO   # position at the previous tick (for smooth 3D)
var walking := false
var cuffed := false                 # caught: can't move or act until a crewmate frees you
var push := Vector2.ZERO            # shove impulse (px per tick), fades out
var frame_i := 0                    # ghosts: next recorded frame to replay
var shove_cd := 0                   # ticks until you can shove again

# --- visual only (never affects the simulation)
var alert := false
var trail: Array = []
var _walk_phase := 0.0
var _walk_until := 0.0
var _born := 0.0
var _seed := 0.0
var _move_count := 0


static func yaw_to_q(yaw: float) -> int:
	return posmod(roundi(yaw / TAU * YAW_STEPS), YAW_STEPS)


static func q_to_yaw(q: int) -> float:
	return q * TAU / YAW_STEPS


static func encode(fwd: int, strafe: int, yaw_q: int, interact: bool, throw: bool, ping: bool) -> int:
	return (yaw_q & 1023) | ((fwd + 1) << 10) | ((strafe + 1) << 12) | (INTERACT if interact else 0) \
		| (THROW if throw else 0) | (PING if ping else 0)


## Apply the movement part of an input frame (yaw + WASD relative to yaw).
func apply_move(f: int) -> void:
	prev_position = position
	if shove_cd > 0:
		shove_cd -= 1
	if push.length() > 0.05:
		var p := push
		push *= 0.84
		_move_axis(Vector2(p.x, 0))
		_move_axis(Vector2(0, p.y))
		walking = true
		return
	push = Vector2.ZERO
	if cuffed:
		walking = false
		return
	facing = Vector2.from_angle(q_to_yaw(f & 1023))
	var fwd := ((f >> 10) & 3) - 1
	var strafe := ((f >> 12) & 3) - 1
	walking = fwd != 0 or strafe != 0
	if not walking:
		return
	var right := facing.rotated(PI / 2.0)
	move_world((facing * fwd + right * strafe).normalized())


func _ready() -> void:
	_born = Gfx.now()
	_seed = float(hash(tag) % 100)


func cell() -> Vector2i:
	return Vector2i(floori(position.x / Level.TILE), floori(position.y / Level.TILE))


func rect_at(p: Vector2) -> Rect2:
	return Rect2(p - Vector2(HALF, HALF), Vector2(HALF * 2, HALF * 2))


func overlaps_cell(c: Vector2i) -> bool:
	return rect_at(position).intersects(Rect2(Vector2(c) * Level.TILE, Vector2(Level.TILE, Level.TILE)))


func move_world(dir: Vector2) -> void:
	var v := dir * SPEED * level.speed_mult(self)
	_move_axis(Vector2(v.x, 0))
	_move_axis(Vector2(0, v.y))
	mark_walking()


func mark_walking() -> void:
	_walk_until = Gfx.now() + 0.09
	_move_count += 1
	if is_ghost and _move_count % 6 == 0:
		trail.append(position)
		if trail.size() > 7:
			trail.pop_front()


func _move_axis(d: Vector2) -> void:
	var dist := d.length()
	if dist == 0.0:
		return
	var step := d / dist
	var moved := 0.0
	while moved < dist:
		var s := minf(1.0, dist - moved)
		var np := position + step * s
		if level.blocks_actor(rect_at(np)):
			return
		position = np
		moved += s


# ---------------------------------------------------------------- drawing

func _process(delta: float) -> void:
	if Gfx.now() < _walk_until:
		_walk_phase += delta * 16.0
	elif trail.size() > 0 and Engine.get_process_frames() % 6 == 0:
		trail.pop_front()
	queue_redraw()


func _draw() -> void:
	var t := Gfx.now()
	var walking := t < _walk_until
	var pop := clampf((t - _born) * 5.0, 0.0, 1.0)
	var s := 1.0 + 0.25 * sin(pop * PI) if pop < 1.0 else 1.0
	var base := color
	var a := 1.0
	if is_ghost:
		base = color.lerp(Gfx.GHOST_TINT, 0.3)
		a = 0.52 + 0.08 * sin(t * 7.0 + _seed)

	# afterimage trail (ghosts)
	if is_ghost:
		for i in trail.size():
			var k := float(i + 1) / (trail.size() + 1)
			draw_circle((trail[i] as Vector2) - position + Vector2(0, -2), 4.0 + 5.0 * k, Color(base, 0.10 * k))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2(s, s))
	var bob := absf(sin(_walk_phase)) * 1.6 if walking else 0.0
	var stride := sin(_walk_phase) * 2.8 if walking else 0.0

	# shadow
	Gfx.ellipse(self, Vector2(0, 10), Vector2(10, 3.6), Color(0, 0, 0, 0.38 * (0.5 if is_ghost else 1.0)))
	# feet
	var foot := base.darkened(0.6)
	var side := Vector2(-facing.y, facing.x) if facing.length() > 0 else Vector2.RIGHT
	draw_circle(Vector2(0, 8) + side * 4.0 + facing * stride, 2.8, Color(foot, a))
	draw_circle(Vector2(0, 8) - side * 4.0 - facing * stride, 2.8, Color(foot, a))
	# body / cloak
	draw_circle(Vector2(0, 2 - bob), 9.0, Color(base.darkened(0.25), a))
	draw_circle(Vector2(0, 1 - bob), 8.0, Color(base.darkened(0.1), a))
	# head (hood)
	var head := Vector2(0, -6 - bob)
	draw_circle(head, 8.2, Color(base, a))
	if facing.y > -0.55:
		# mask band + eyes looking where we walk
		var look := Vector2(facing.x * 2.6, maxf(facing.y, 0.0) * 1.2)
		var band := Rect2(head + Vector2(-7.2 + look.x * 0.4, -3.2), Vector2(14.4, 5.4))
		draw_rect(band, Color(0.07, 0.07, 0.11, a))
		var blink := fmod(t + _seed * 0.37, 3.7) < 0.12
		var eye_h := 0.5 if blink else 1.8
		for ex in [-3.0, 3.0]:
			Gfx.ellipse(self, head + look + Vector2(ex, -0.5), Vector2(1.7, eye_h), Color(1, 1, 1, a), 10)
	else:
		draw_circle(head + Vector2(0, 2.5), 2.2, Color(base.darkened(0.35), a))
	draw_circle(head + Vector2(-3, -3.5), 2.4, Color(1, 1, 1, 0.28 * a))

	# ghost scanlines
	if is_ghost:
		var off := fmod(t * 14.0, 6.0)
		for i in 4:
			var yy := -14.0 + i * 6.0 + off
			draw_line(Vector2(-8, yy), Vector2(8, yy), Color(1, 1, 1, 0.12), 1.0)

	# held item above the head
	if held != null:
		Gfx.draw_item(self, Vector2(0, -25 - bob), held["kind"], t)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# name tag
	var tag_y := -40.0 if held != null else -28.0
	if is_ghost:
		Gfx.pill(self, Vector2(0, tag_y), tag, 11, Color(0, 0, 0, 0.45), Color(base, 0.9), 5)
	else:
		Gfx.pill(self, Vector2(0, tag_y), "YOU  " + player, 11, Color(color, 0.95), Color(0.06, 0.06, 0.1), 6)
		var y := tag_y - 13.0 - absf(sin(t * 4.0)) * 3.0
		draw_colored_polygon(PackedVector2Array([Vector2(-5, y - 5), Vector2(5, y - 5), Vector2(0, y + 1)]), color)

	if alert:
		var p := Vector2(0, tag_y - 24)
		var pulse := 1.0 + 0.15 * sin(t * 20.0)
		draw_circle(p, 11 * pulse, Gfx.DANGER)
		Gfx.text_c(self, Gfx.bold(), p + Vector2(0, 1), "!", 18, Color.WHITE)
