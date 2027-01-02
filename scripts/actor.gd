class_name Actor
extends Node2D
## A crew member. The live player and every ghost run the SAME code: a ghost is
## just an actor fed recorded input instead of the keyboard. Because the world is
## deterministic, a ghost repeats its run exactly, unless the world is different
## this time (a door closed, the key is gone...). That difference is the game.

# Movement is integrated in fixed 1/60 s ticks with velocities quantised to 1/256 px,
# so it stays bit-identical on every PC (lockstep) and when a ghost replays it.
const WALK := 16.0 / 15.0  # pixels per tick: 64 px/s, 32 px = 1 tile = 2 m -> 4.0 m/s
const RUN := 1.6           # sprint: 6.0 m/s, but it is loud (Level.SPRINT_NOISE) and needs stamina
# Stamina (design rule change, docs/CHANGELOG_DESIGN.md): 3 s of sprint, refills in 6 s while
# not sprinting. Run dry and you are winded: no sprint until it is back to a third.
# Integer half-ticks so it stays bit-identical on every PC and in every echo replay.
const STAMINA_MAX := 360   # 3 s of sprint (2 per sprint tick)
const STAMINA_DRAIN := 2
const STAMINA_REGEN := 1   # 6 s from empty to full
const STAMINA_RECOVER := 120   # winded until this much is back (1 s of sprint)
const ACCEL_TICKS := 6.0   # standstill -> full speed in 0.10 s
const STOP_TICKS := 4.0    # full sprint -> standstill in ~0.07 s
const VEL_Q := 256.0       # velocity quantum (1/256 px per tick)
const HALF := 5.6          # half size of the collision box: 11.2 px = 0.7 m
const NUDGE := 7           # corner forgiveness: slide around corners clipped by up to 7 px
const RADIUS := 11.0
const YAW_STEPS := 1024
const AXIS := 3            # analog stick: each axis is quantised to -3..3 (0, 1/3, 2/3, full)

# One frame of input packed into an int:
#   bits 0-9   yaw (where you look, 1024 steps)
#   bits 10-12 forward/back + 3      bits 13-15 strafe + 3   (each -3..3)
#   bit 16 interact   bit 17 throw   bit 18 ping   bit 19 crack   bit 20 end   bit 21 sprint
#   bit 22 gone (set by the host for a disconnected seat; never recorded)
#   bit 23 use held (E is down this tick; INTERACT stays the press edge)
#   bits 24-27 keypad digit this tick (0 none, 1-10 = digits 0-9, 15 = clear); on a PING
#              frame the same field holds the ping kind (0 "go here", 11 "danger", 12 "wait");
#              on any other frame codes 11-14 nudge the aim distance (aim: +1, -1, +4, -4)
#   bit 28 tablet raised (walk at half speed, can't use things)
#   bits 29-30 gadget field: 0 none, 1-3 the kit slot used (Gear.G_MASK; gadgets.gd)
#   bit 31 emote (render only: the sim never reads it): on an EMOTE frame the digit field
#              holds the emote-wheel kind + 1 (1-8, Cute.WHEEL), never a digit or a ping
#              (an emote waits a tick for a queued digit; it is never sent with a PING)
const INTERACT := 1 << 16
const THROW := 1 << 17
const PING := 1 << 18
const CRACK := 1 << 19     # lock-picking puzzle solved this frame
const END := 1 << 20       # toggles "I'm done" for the end-loop vote (never replayed by ghosts)
const SPRINT := 1 << 21    # hold to run
const GONE := 1 << 22      # this seat disconnected: stands still, doesn't count in the vote
const USE_HELD := 1 << 23  # E held down: bracing, holding a wheel spoke or a spring lever
const DIGIT_SHIFT := 24
const DIGIT_MASK := 15 << 24
const DIGIT_CLEAR := 15
const TABLET := 1 << 28    # planning tablet up: slow walk, hands busy
const EMOTE := 1 << 31     # an emote-wheel pick this tick (render and sound only); kind in the digit field
const EMOTE_KINDS := 8
const TABLET_SPEED := 0.5
enum { PING_GO, PING_DANGER, PING_WAIT }
const PING_NAMES := ["go here", "danger", "wait"]
const NEUTRAL := (AXIS << 10) | (AXIS << 13)   # standing still, looking east (0 would mean "walk back-left")
## Aim distance (the Laser Pointer's dot, gadgets.gd dot_point): how far ahead you look along
## the floor, from the camera's pitch. 0: level or up (as far as the dot reaches); 1..AIM_N:
## (AIM_N + 1 - aim) half-tiles ahead. It rides in the input as nudges (aim_bits), so every
## peer and every echo replays the same value; a fresh body each loop starts at 0.
const AIM_N := 18
const AIM_STEP := 16.0     # px per aim step (half a tile)
const AIM_CODES := {11: 1, 12: -1, 13: 4, 14: -4}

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
var vel := Vector2.ZERO             # current walking velocity (px per tick, quantised)
var sprinting := false              # running this tick: louder, guards nearby hear it
var stamina := STAMINA_MAX          # sprint left (half-ticks); a fresh body each loop starts full
var winded := false                 # ran dry: can't sprint until STAMINA_RECOVER is back
var drill_t := 0                    # Thermal Drill: ticks of drilling the safe in front of you
var frame_i := 0                    # ghosts: next recorded frame to replay
var shove_cd := 0                   # ticks until you can shove again
var use_held := false               # E held this tick (and hands free to use it)
var tablet := false                 # planning tablet raised this tick
var climb := 0                      # ticks left climbing into a vent (frozen meanwhile)
var climb_from := Vector2.ZERO
var climb_to := Vector2.ZERO
var climb_len := 0                  # ticks of this climb when it isn't a vent leg-up (grapple line)
var aim := 0                        # aim distance step (AIM_N), from the input's aim nudges

# --- the Rush (rush.gd): the power this body was drafted with, and being knocked down
var power := ""
var down := 0                       # ticks left on the floor (its recording waits meanwhile)
var safe := 0                       # ticks nobody can knock it down again
var pocket: Array = []              # jewels carried besides `held` (item dictionaries)
var took: Array = []                # loot ids it picked up: its echo's alone in later loops
var rec_n := 0                     # the living: frames recorded so far (an echo counts with frame_i)
# Take It Back (the Rush, docs/TAKE_IT_BACK.md)
var hist := PackedVector2Array()    # where it stood in the last Rush.BACK ticks
var back_cd := 0                    # ticks until it can rewind again
var grab_t := 0                     # a guard has hold of it: ticks until it goes to the cell
var grab_by := -1                   # (which guard)
var back_yaw := 0.0                 # where it looked 4 s before the last rewind (for the camera)
var looks := PackedFloat32Array()   # where it looked in the last Rush.BACK ticks
var rewinds := 0                    # (for the result page)
var floored := 0                    # guards it flattened
var jailed := false                 # in the cell: waits for a friend, or picks the lock alone
var jail_t := 0                     # ticks the cell's lock was worked on
var bin := -1                       # hides in this bin of a heist (rush_heist.gd; -1: none)
var bin_seen := false               # ...and a computer guard saw it climb in
var caught := 0                     # times it was caught this round
# guard players (rush_pvp.gd)
var cop := false                    # this body guards
var ice := 0                        # ticks it can't move: a frozen thief, or a guard holding somebody
var ice_cd := 0                     # a guard: ticks until the next freeze shot; a thief: until the cold can take hold again
var wind := 0                       # a guard: ticks until the shot goes off
var shot := Vector2.RIGHT           # a guard: where the shot goes, settled RushPvp.LOCK ticks before it does
var grab_cop := -1                  # which body holds it (-1: a computer guard, grab_by)
var iced_by := -1                   # a thief: the guard whose shot froze them last (while ice_cd runs)
var van_t := 0                      # guard rounds: ticks spent around the van lately (RushPvp.linger)
var assists := 0                    # a guard: thieves they froze that a mate then caught
var nabbed := 0                     # a guard: thieves put in the cell
var hits := 0                       # a guard: thieves frozen
var bomb_cd := 0                    # ticks until a Bomber has a new bomb
var banked: Array = []              # [frame, loot ids]: what it delivered when; its echo delivers the same
var loads: Array = []               # [frame, speed]: how fast it went, so its echo keeps pace without the loot
var spilled := false                # it had loot when it was knocked down (the card says so)
var knocks: Array = []              # recorded frames played when it was knocked down (an echo falls there again)
var bombed := false                 # its one bomb is gone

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


static func encode(fwd: int, strafe: int, yaw_q: int, interact: bool, throw: bool, ping: bool, sprint := false) -> int:
	return encode_axes(fwd * AXIS, strafe * AXIS, yaw_q, interact, throw, ping, sprint)


## Like encode() but with analog axes already quantised to -AXIS..AXIS.
static func encode_axes(fwd_q: int, strafe_q: int, yaw_q: int, interact: bool, throw: bool, ping: bool, sprint := false) -> int:
	return (yaw_q & 1023) | ((clampi(fwd_q, -AXIS, AXIS) + AXIS) << 10) | ((clampi(strafe_q, -AXIS, AXIS) + AXIS) << 13) \
		| (INTERACT if interact else 0) | (THROW if throw else 0) | (PING if ping else 0) | (SPRINT if sprint else 0)


## Keypad digit bits for one frame: d = 0..9, or DIGIT_CLEAR.
static func digit_bits(d: int) -> int:
	var code := DIGIT_CLEAR if d == DIGIT_CLEAR else clampi(d, 0, 9) + 1
	return code << DIGIT_SHIFT


## The keypad digit in a frame: -1 none, 0..9, or DIGIT_CLEAR.
static func digit_of(f: int) -> int:
	if f & EMOTE:
		return -1                # the field holds an emote kind
	var code := (f & DIGIT_MASK) >> DIGIT_SHIFT
	if code == 0 or (code >= 11 and code <= 14):
		return -1
	return DIGIT_CLEAR if code == DIGIT_CLEAR else code - 1


## A ping of this kind (PING_GO / PING_DANGER / PING_WAIT) as input bits. The kind rides
## in the keypad-digit field (codes 11-12, never digits), so ghosts replay it exactly.
static func ping_bits(kind: int) -> int:
	return PING | ((10 + kind) << DIGIT_SHIFT if kind > 0 else 0)


## An emote-wheel pick (0..EMOTE_KINDS-1) as input bits. Recorded like any input, so the
## other peers get it through the lockstep and echoes replay it in later loops.
static func emote_bits(kind: int) -> int:
	return EMOTE | ((clampi(kind, 0, EMOTE_KINDS - 1) + 1) << DIGIT_SHIFT)


## The emote kind of a frame, or -1. Frames come back from PackedInt32Array with bit 31
## sign-extended, so this masks rather than compares.
static func emote_of(f: int) -> int:
	if not (f & EMOTE) or f & PING:
		return -1
	var code := (f & DIGIT_MASK) >> DIGIT_SHIFT
	return code - 1 if code >= 1 and code <= EMOTE_KINDS else -1


## The aim nudge a frame carries (-4..4; 0 none): codes 11-14 in the digit field of a frame
## that is neither a ping nor an emote (digit_of reads those codes as "no digit").
static func aim_step(f: int) -> int:
	if f & (PING | EMOTE):
		return 0
	return int(AIM_CODES.get((f & DIGIT_MASK) >> DIGIT_SHIFT, 0))


## The input bits of an aim nudge (+1, -1, +4 or -4; anything else: none).
static func aim_bits(step: int) -> int:
	for code in AIM_CODES:
		if int(AIM_CODES[code]) == step:
			return int(code) << DIGIT_SHIFT
	return 0


## How far ahead (px) an aim step looks, at most `reach` (0: all of it).
static func aim_dist(step: int, reach: float) -> float:
	if step <= 0:
		return reach
	return minf(reach, float(AIM_N + 1 - mini(step, AIM_N)) * AIM_STEP)


## The aim step for a floor point `dist` px ahead (inverse of aim_dist; INF or far: 0).
static func aim_for(dist: float) -> int:
	if dist >= float(AIM_N) * AIM_STEP + AIM_STEP * 0.5:
		return 0
	return clampi(AIM_N + 1 - roundi(dist / AIM_STEP), 1, AIM_N)


## The ping kind of a frame (meaningful only when PING is set).
static func ping_kind(f: int) -> int:
	var code := (f & DIGIT_MASK) >> DIGIT_SHIFT
	return code - 10 if code == 11 or code == 12 else PING_GO


static func _q(v: Vector2) -> Vector2:
	return Vector2(roundf(v.x * VEL_Q), roundf(v.y * VEL_Q)) / VEL_Q


## Apply the movement part of an input frame (yaw + stick/WASD relative to yaw).
## Accelerates towards the wished velocity, so starts and stops are quick but not instant.
func apply_move(f: int) -> void:
	_unstick()
	var st := aim_step(f)
	if st != 0:
		aim = clampi(aim + st, 0, AIM_N)
	prev_position = position
	sprinting = false
	if shove_cd > 0:
		shove_cd -= 1
	if push.length() > 0.05:
		var p := push
		push *= 0.84
		use_held = false        # shoved: you let go of whatever you were holding
		vel = Vector2.ZERO
		_move_axis(Vector2(p.x, 0), false)
		_move_axis(Vector2(0, p.y), false)
		walking = true
		return
	push = Vector2.ZERO
	tablet = (f & TABLET) != 0 and not cuffed
	use_held = (f & USE_HELD) != 0 and not cuffed and not tablet and climb == 0
	if cuffed:
		climb = 0
		vel = Vector2.ZERO
		walking = false
		return
	if climb > 0:
		# hauled up into a vent by a crewmate: frozen until you pop out on the far side
		climb -= 1
		vel = Vector2.ZERO
		walking = false
		if climb == 0:
			position = climb_to
			prev_position = position
			climb_len = 0
		return
	facing = DMath.from_angle(q_to_yaw(f & 1023))
	var fwd := ((f >> 10) & 7) - AXIS
	var strafe := ((f >> 13) & 7) - AXIS
	var right := Vector2(-facing.y, facing.x)     # facing turned 90 degrees (exact)
	var wish := facing * fwd + right * strafe
	var target := Vector2.ZERO
	var top := WALK
	if fwd != 0 or strafe != 0:
		var mag := minf(wish.length() / AXIS, 1.0)
		if (f & SPRINT) and mag > 0.9 and not winded and level.can_sprint(self):
			top = RUN
		target = wish.normalized() * mag * top * level.speed_mult(self)
		if tablet:
			target *= TABLET_SPEED
	var slowing := target.length_squared() < vel.length_squared() - 0.0001 or target.dot(vel) < 0.0
	var step := RUN / STOP_TICKS if slowing else top / ACCEL_TICKS
	vel = _q(vel.move_toward(target, step))
	walking = vel.length_squared() > 0.0025
	if not walking:
		vel = Vector2.ZERO
		_breathe(false)
		return
	sprinting = vel.length() > WALK * 1.05
	_breathe(sprinting)
	if not _move_axis(Vector2(vel.x, 0), absf(vel.y) < 0.2):
		vel.x = 0.0
	if not _move_axis(Vector2(0, vel.y), absf(vel.x) < 0.2):
		vel.y = 0.0
	mark_walking()


## Stamina: drains while sprinting, refills otherwise (walking or standing).
func _breathe(running: bool) -> void:
	if running and power != "sprinter":
		stamina = maxi(0, stamina - STAMINA_DRAIN)
		if stamina == 0:
			winded = true
	else:
		stamina = mini(STAMINA_MAX, stamina + STAMINA_REGEN)
		if winded and stamina >= STAMINA_RECOVER:
			winded = false


## 0..1 sprint left (HUD stamina bar).
func stamina_k() -> float:
	return float(stamina) / float(STAMINA_MAX)


func _ready() -> void:
	_born = Gfx.now()
	_seed = float(hash(tag) % 100)


func cell() -> Vector2i:
	return Vector2i(floori(position.x / Level.TILE), floori(position.y / Level.TILE))


func rect_at(p: Vector2) -> Rect2:
	return Rect2(p - Vector2(HALF, HALF), Vector2(HALF * 2, HALF * 2))


func overlaps_cell(c: Vector2i) -> bool:
	return rect_at(position).intersects(Rect2(Vector2(c) * Level.TILE, Vector2(Level.TILE, Level.TILE)))


func mark_walking() -> void:
	_walk_until = Gfx.now() + 0.09
	_move_count += 1
	if is_ghost and _move_count % 6 == 0:
		trail.append(position)
		if trail.size() > 7:
			trail.pop_front()


## Last-resort safety net. Nothing in the sim should ever leave a body inside something
## solid (tests/fuzz_collision.gd checks that after every tick), but if it ever does, the
## body steps out to the nearest free spot: rings of 1..TILE px, 8 directions in a fixed
## order, so every PC and every echo replay picks the same spot. Logged, and counted.
static var unstuck_count := 0
const UNSTICK_DIRS := [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1),
	Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]


func _unstick() -> void:
	if level == null or not level.blocks_box(position):
		return
	for r in range(1, Level.TILE + 1):
		for d in UNSTICK_DIRS:
			var np: Vector2 = position + d * float(r)
			if not level.blocks_box(np):
				unstuck_count += 1
				print("UNSTUCK %s at %s -> %s (tick %d)" % [tag, position, np, level.tick])
				position = np
				vel = Vector2.ZERO
				push = Vector2.ZERO
				return


## Moves along one axis in 1 px sub-steps. Returns false if a wall stopped it.
## With nudge on, clipping a corner by a few pixels slides you around it instead.
func _move_axis(d: Vector2, nudge := true) -> bool:
	var dist := d.length()
	if dist == 0.0:
		return true
	var step := d / dist
	var moved := 0.0
	if level.sweep_clear(position, d):
		# nothing in the way of the whole move: the same 1 px steps, without a check per step
		# (and one write of the node's position, not one per step)
		var pos := position
		while moved < dist:
			var s := minf(1.0, dist - moved)
			pos = pos + step * s
			moved += s
		position = pos
		return true
	while moved < dist:
		var s := minf(1.0, dist - moved)
		var np := position + step * s
		if level.blocks_box(np):
			if not nudge or not _nudge(step):
				return false
		else:
			position = np
		moved += s
	return true


## Blocked moving along `step`: if a gap opens within NUDGE px to either side,
## slide 1 px towards it (nearest gap first, then the lower sign: deterministic).
func _nudge(step: Vector2) -> bool:
	var perp := Vector2(absf(step.y), absf(step.x))
	if level.nudge_hopeless(position, step, perp):
		return false      # (flat against a wall: no candidate below could be free)
	for o in range(1, level.nudge_px() + 1):
		for sg in [-1.0, 1.0]:
			if not level.blocks_box(position + perp * (o * sg) + step):
				var np: Vector2 = position + perp * sg
				if level.blocks_box(np):
					continue
				position = np
				return true
	return false


# ---------------------------------------------------------------- drawing
# Minimap marker only. Redrawn by the game at the minimap rate (~20 Hz), not every frame.

func _process(delta: float) -> void:
	if not WebProf.on:
		_process_body(delta)
		return
	var t0 := Time.get_ticks_usec()
	_process_body(delta)
	WebProf.add("actors", Time.get_ticks_usec() - t0)


func _process_body(delta: float) -> void:
	if Gfx.now() < _walk_until:
		_walk_phase += delta * 16.0
	elif trail.size() > 0 and Engine.get_process_frames() % 6 == 0:
		trail.pop_front()


func _draw() -> void:
	var base := color
	if is_ghost:
		base = color.lerp(Gfx.GHOST_TINT, 0.35)
		for i in trail.size():
			var k := float(i + 1) / (trail.size() + 1)
			draw_circle((trail[i] as Vector2) - position, 2.0 + 3.0 * k, Color(base, 0.12 * k))
	var dir := facing if facing.length() > 0.0 else Vector2.RIGHT
	var side := dir.orthogonal()
	# heading wedge + body dot (ghosts: hollow ring)
	draw_colored_polygon(PackedVector2Array([dir * 15.0, side * 6.0 + dir * 3.0, -side * 6.0 + dir * 3.0]),
		Color(base, 0.55 if is_ghost else 0.9))
	if is_ghost:
		Gfx.player_shape(self, player, Vector2.ZERO, 7.0, Color(base, 0.85), 2.5)
	else:
		Gfx.player_shape(self, player, Vector2.ZERO, 8.5, Color(0.02, 0.02, 0.03, 0.8))
		Gfx.player_shape(self, player, Vector2.ZERO, 6.5, base)
	if held != null:
		draw_circle(Vector2(8, -8), 3.5, Gfx.GOLD)
	if alert or cuffed:
		draw_arc(Vector2.ZERO, 12.0, 0, TAU, 24, Gfx.DANGER, 2.5)
	if is_ghost:
		Gfx.text_c(self, Gfx.bold(), Vector2(0, -18), tag, 14, Color(base, 0.9))
