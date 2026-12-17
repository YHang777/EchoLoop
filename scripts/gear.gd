class_name Gear
extends RefCounted
## The crew's loadout inside the deterministic simulation (progression MVP).
##
## One Gear per Level. It is built from a single int (`code`), the loadout the host
## sends with the "loadout" command before a heist, so every PC simulates the same
## tools, gadgets, echo-tech and Heat. Everything here is a pure function of
## (code, tick, actor inputs): no randomness, no clocks.
##
## Gadgets are input bits (SMOKE, WEDGE). A ghost replays the bit, so a gadget used
## in loop 1 is used again in every later loop ("used once, used forever"). A charge
## is spent once per recording: the live player's charges at the start of a loop are
## what they brought minus what their kept recordings already used.

# ---- input bits (actor.gd frames; clear of bits 0-28: GONE 22, USE_HELD 23, keypad 24-27, TABLET 28)
const SMOKE := 1 << 29        # throw a Smoke Charge ahead of you
const WEDGE := 1 << 30        # wedge the open door next to you
const BITS := SMOKE | WEDGE

# ---- per-seat tool bits
const T_WRENCH := 1
const T_MIC := 2
const T_HARNESS := 4
const T_SCANNER := 8
const TOOL_IDS := {T_WRENCH: "tension_wrench", T_MIC: "contact_mic", T_HARNESS: "carry_harness", T_SCANNER: "police_scanner"}
const ECHO_IDS := ["", "echo_trim", "delay_line", "paradox_damper"]

# ---- per-seat crew perk bits (Crew Board; 4 bits per seat from bit PERK_SHIFT of the code)
const P_FINGERS := 1          # Quick Fingers: lock-pick sweet spot +15%
const P_SOFT := 2             # Soft Step: guards hear your sprint from half as far
const P_MULE := 4             # Packmule: loot slows you 30% less
const P_COOL := 8             # Cool Head: guards and cameras fill suspicion 20% slower on you
const PERK_IDS := {P_FINGERS: "quick_fingers", P_SOFT: "soft_step", P_MULE: "packmule", P_COOL: "cool_head"}
const PERK_SHIFT := 46
const FINGERS_WIDTH := 1.15
const SOFT_RANGE := 0.5
const MULE_CUT := 0.3
const COOL_FILL := 0.8

# ---- tuning
const SMOKE_RADIUS := 1.5 * 32.0
const SMOKE_TICKS := 4 * 60
const SMOKE_REACH := 2.5 * 32.0   # lands up to 2.5 tiles ahead (stops at walls / closed doors)
const WEDGE_RANGE := 1.4 * 32.0
const SCANNER_SECONDS := 4.0
const HARNESS_CUT := 0.4          # weight penalty x0.6
const LOCKDOWN_TICKS := 10 * 60
const SEAT_BITS := 10             # per seat: 4 tool bits, 3 bits smoke count, 3 bits wedge count (perks: PERK_SHIFT)

var code := 0
var tools: Array = [0, 0, 0, 0]  # per seat (A-D)
var smoke: Array = [0, 0, 0, 0]  # charges brought per seat
var wedge: Array = [0, 0, 0, 0]
var echo := 0                    # index into ECHO_IDS (one crew echo slot)
var cell := false                # Extra Loop Cell brought
var heat := 0                    # 0-5
var perks: Array = [0, 0, 0, 0]  # crew perk bits per seat
var mode_bits := 0               # game modes (modes.gd): contract modifiers | spree boons << 8. Set before the level loads.
var bust_now := false            # Glass Cannon / Ghost: a cuff this tick is a bust (game.sim_tick calls the police)

# ---- loop state (reset with the level)
var clouds: Array = []           # {pos, until}
var charges := {}                # live actor tag -> [smoke, wedge] left this loop
var damper_used := false
var max_sus := 0.0               # highest suspicion any watcher reached this loop (Ghost Job)
var cuffs := 0                   # cuffs this loop


static func encode(seats: Array, echo_i: int, has_cell: bool, heat_lv: int) -> int:
	var c := 0
	for s in mini(seats.size(), 4):
		var d: Dictionary = seats[s]
		var v: int = int(d.get("tools", 0)) & 15
		v |= clampi(int(d.get("smoke", 0)), 0, 7) << 4
		v |= clampi(int(d.get("wedge", 0)), 0, 7) << 7
		c |= v << (s * SEAT_BITS)
	c |= (clampi(echo_i, 0, 3)) << 40
	c |= (1 << 42) if has_cell else 0
	c |= clampi(heat_lv, 0, 5) << 43
	for s in mini(seats.size(), 4):
		c |= (int(seats[s].get("perks", 0)) & 15) << (PERK_SHIFT + s * 4)
	return c


func _init(c := 0) -> void:
	code = c
	for s in 4:
		var v := (c >> (s * SEAT_BITS)) & 1023
		tools[s] = v & 15
		smoke[s] = (v >> 4) & 7
		wedge[s] = (v >> 7) & 7
	echo = (c >> 40) & 3
	cell = ((c >> 42) & 1) == 1
	heat = mini((c >> 43) & 7, 5)
	for s in 4:
		perks[s] = (c >> (PERK_SHIFT + s * 4)) & 15


func echo_id() -> String:
	return ECHO_IDS[echo]


static func seat_of(player: String) -> int:
	return maxi(Gfx.SEATS.find(player), 0)


func has_tool(player: String, bit: int) -> bool:
	return (int(tools[seat_of(player)]) & bit) != 0


func has_perk(player: String, bit: int) -> bool:
	return (int(perks[seat_of(player)]) & bit) != 0


func any_tool(bit: int) -> bool:
	for t in tools:
		if int(t) & bit:
			return true
	return false


# ---------------------------------------------------------------- level hooks

## Heat modifiers that change the level's layout/timing. Called once per load, before reset().
func apply_heat(level: Level) -> void:
	if heat >= 2:
		for c in level.cams:
			c["period"] = float(c["period"]) / 1.2           # cameras sweep 20% faster
	if has_boon(Modes.H_HACKER):
		for c in level.cams:
			c["period"] = float(c["period"]) * Modes.HACKER_SLOW    # spree hire: the Hacker
	if has_mod(Modes.M_PATROLS):
		# Double Patrols: every patrolling guard gets a twin half a lap behind (posted guards stay single)
		for i in level.guards.size():
			var g0: Dictionary = level.guards[i]
			if float(g0.get("total", 0.0)) > 0.0 and not g0.get("extra", false):
				var tw: Dictionary = g0.duplicate(true)
				tw["offset"] = float(tw["offset"]) + float(tw["total"]) * 0.5
				tw["extra"] = true
				level.guards.append(tw)
	var walker := -1
	for i in level.guards.size():
		if float(level.guards[i].get("total", 0.0)) > 0.0:
			walker = i      # (a posted guard - a strongroom minder - is never doubled)
			break
	if heat >= 3 and walker >= 0:
		# one extra guard: walks the first patrolling guard's route half a cycle out of step
		var g: Dictionary = level.guards[walker].duplicate(true)
		g["offset"] = float(g["offset"]) + float(g["total"])
		g["extra"] = true
		level.guards.append(g)


func reset(level: Level) -> void:
	clouds.clear()
	bust_now = false
	damper_used = false
	max_sus = 0.0
	cuffs = 0
	for dr in level.doors:
		dr["wedged"] = false


## Police delay in seconds: Heat 1+ brings them 2 s sooner, a Police Scanner 4 s later.
func police_seconds(base: float) -> float:
	var s := base
	if heat >= 1:
		s -= 2.0
	if any_tool(T_SCANNER):
		s += SCANNER_SECONDS
	if has_boon(Modes.B_BENT_COP):
		s += Modes.BENT_COP_S
	if has_boon(Modes.H_DRIVER):
		s += Modes.DRIVER_S
	return s


## Carry Harness: loot weight penalties cut by 40%. Packmule (perk): 30% less again.
func weight(a: Actor, w: float) -> float:
	if w < 1.0 and has_tool(a.player, T_HARNESS):
		w = 1.0 - (1.0 - w) * (1.0 - HARNESS_CUT)
	if w < 1.0 and has_perk(a.player, P_MULE):
		w = 1.0 - (1.0 - w) * (1.0 - MULE_CUT)
	if w < 1.0 and has_mod(Modes.M_GREEDY):
		w = maxf(1.0 - (1.0 - w) * Modes.GREEDY_WEIGHT, 0.3)    # Greedy: everything you carry is heavier
	return w


## How fast suspicion fills: Heat 4 x1.25; on a Cool Head (perk) x0.8.
func sus_mult(a: Actor = null) -> float:
	var k := 1.25 if heat >= 4 else 1.0
	if a != null and has_perk(a.player, P_COOL):
		k *= COOL_FILL
	if has_mod(Modes.M_GLASS):
		k *= 2.0                 # Glass Cannon
	if has_boon(Modes.H_LOOKOUT):
		k *= Modes.LOOKOUT_FILL  # spree hire: the Lookout
	return k


## How far guards hear this actor sprint (Soft Step perk: half as far).
func noise_range(a: Actor, r: float) -> float:
	return r * SOFT_RANGE if has_perk(a.player, P_SOFT) else r


## Heat 5 "Lockdown": the security terminal is offline for the first 10 s.
func lockdown(level: Level) -> bool:
	return heat >= 5 and level.tick < LOCKDOWN_TICKS


## Paradox Damper: the first time a ghost is cuffed each loop, the police aren't called.
## Returns true if the call is damped.
func damp(a: Actor) -> bool:
	cuffs += 1
	if has_mod(Modes.M_GLASS) or has_mod(Modes.M_GHOST):
		bust_now = true          # one cuff and it's over (game.sim_tick calls the police)
	if echo_id() == "paradox_damper" and a.is_ghost and not damper_used:
		damper_used = true
		return true
	return false


## Smoke blocks a line of sight that passes through (or starts inside) a cloud.
func smoked(eye: Vector2, p: Vector2) -> bool:
	for cl in clouds:
		var c: Vector2 = cl["pos"]
		if Geometry2D.get_closest_point_to_segment(c, eye, p).distance_to(c) < SMOKE_RADIUS:
			return true
	return false


func step(level: Level) -> void:
	for g in level.guards:
		max_sus = maxf(max_sus, float(g["sus"]))
	for c in level.cams:
		max_sus = maxf(max_sus, float(c["sus"]))
	if not clouds.is_empty():
		clouds = clouds.filter(func(cl): return int(cl["until"]) > level.tick)


## Gadget input bits. Returns {"did": verb, "fail": bits that did nothing} (live
## players' failed bits are removed from the recording, so ghosts never replay a
## gadget that wasn't really used).
func use(level: Level, a: Actor, f: int) -> Dictionary:
	var out := {"did": "", "fail": 0}
	if a.cuffed:
		out["fail"] = f & BITS
		return out
	if f & WEDGE:
		if _charge(a, 1) and _wedge(level, a):
			_spend(a, 1)
			out["did"] = "wedge"
		else:
			out["fail"] |= WEDGE
	if f & SMOKE:
		if _charge(a, 0):
			_smoke(level, a)
			_spend(a, 0)
			out["did"] = "smoke"
		else:
			out["fail"] |= SMOKE
	return out


func _charge(a: Actor, k: int) -> bool:
	if a.is_ghost:
		return true          # a ghost only replays uses that really happened
	return charges.has(a.tag) and int(charges[a.tag][k]) > 0


func _spend(a: Actor, k: int) -> void:
	if not a.is_ghost and charges.has(a.tag):
		charges[a.tag][k] = int(charges[a.tag][k]) - 1


func _smoke(level: Level, a: Actor) -> void:
	var dir := a.facing.normalized() if a.facing.length() > 0.0 else Vector2.RIGHT
	var p := a.position
	var d := 0.0
	while d < SMOKE_REACH:
		var np := a.position + dir * (d + 4.0)
		if level.blocks_item(Level.cell_of(np)):
			break
		p = np
		d += 4.0
	clouds.append({"pos": p, "until": level.tick + SMOKE_TICKS})
	# anyone looking into the cloud loses track of what they saw
	for g in level.guards:
		if (g["pos"] as Vector2).distance_to(p) < 8.0 * 32.0:
			g["sus"] = 0.0
	for c in level.cams:
		if (c["pos"] as Vector2).distance_to(p) < 8.0 * 32.0:
			c["sus"] = 0.0
	level.events.append("%s threw a smoke charge" % a.tag)
	level.sounds.append(["throw", a.position])


func _wedge(level: Level, a: Actor) -> bool:
	var best = null
	var best_d := WEDGE_RANGE
	for dr in level.doors:
		if not dr["open"] or dr.get("wedged", false):
			continue
		var dd := a.position.distance_to(Level.center(dr["cell"]))
		if dd <= best_d:
			best_d = dd
			best = dr
	if best == null:
		return false
	best["wedged"] = true
	level.events.append("%s wedged the door open" % a.tag)
	level.sounds.append(["lever", a.position])
	return true


## Can this live actor use the gadget right now? (HUD prompt; mirrors use()).
func can_wedge(level: Level, a: Actor) -> bool:
	if a.cuffed or not _charge(a, 1):
		return false
	for dr in level.doors:
		if dr["open"] and not dr.get("wedged", false) and a.position.distance_to(Level.center(dr["cell"])) <= WEDGE_RANGE:
			return true
	return false


func left(a: Actor, k: int) -> int:
	return int(charges[a.tag][k]) if charges.has(a.tag) else 0


## Checksum of the gear state (folded into Game.world_hash()).
func hash_state(level: Level) -> int:
	var h := (code % 1000000007 + 1000000007) % 1000000007
	for cl in clouds:
		h = (h * 31 + int((cl["pos"] as Vector2).x) * 7 + int((cl["pos"] as Vector2).y) + int(cl["until"])) % 1000000007
	for dr in level.doors:
		h = (h * 31 + (1 if dr.get("wedged", false) else 0)) % 1000000007
	var tags := charges.keys()
	tags.sort()
	for t in tags:
		h = (h * 31 + int(charges[t][0]) * 8 + int(charges[t][1])) % 1000000007
	h = (h * 31 + int(damper_used) + cuffs * 2) % 1000000007
	h = (h * 31 + mode_bits + int(bust_now) * 4096) % 1000000007
	return h


func has_mod(bit: int) -> bool:
	return (mode_bits & bit) != 0


func has_boon(bit: int) -> bool:
	return ((mode_bits >> 8) & bit) != 0
