class_name Gear
extends RefCounted
## The crew's loadout inside the deterministic simulation (progression MVP).
##
## One Gear per Level. It is built from a single int (`code`), the loadout the host
## sends with the "loadout" command before a heist, so every PC simulates the same
## tools, gadgets, echo-tech and Heat. Everything here is a pure function of
## (code, tick, actor inputs): no randomness, no clocks.
##
## Gadgets (gadgets.gd) sit in three kit SLOTS per crew member. The frame's gadget field
## (G_MASK: 0 none, 1-3 = slot) says which slot was used; a ghost replays it, so a gadget
## used in loop 1 is used again in every later loop ("used once, used forever"). A charge
## is spent once per recording: the live player's charges at the start of a loop are
## what they brought minus what their kept recordings already used.
## The kits travel in the "kit" net command (one per seat, encode_kit), after "loadout".
## A seat with no kit falls back to the legacy smoke / wedge counts in the loadout code
## (slot 1 smoke, slot 2 wedge), so old codes and recordings keep working.

# ---- input bits (actor.gd frames; clear of bits 0-28: GONE 22, USE_HELD 23, keypad 24-27, TABLET 28)
const G_SHIFT := 29
const G_MASK := 3 << 29       # gadget field: 0 none, 1-3 = kit slot used this tick
const SMOKE := 1 << 29        # legacy name: slot 1 (the smoke charge in a legacy kit)
const WEDGE := 2 << 29        # legacy name: slot 2 (the door wedge in a legacy kit)
const BITS := G_MASK
const SLOTS := 3
const SLOT_MAX := 3           # charges per slot

# ---- per-seat tool bits
const T_WRENCH := 1
const T_MIC := 2
const T_HARNESS := 4
const T_SCANNER := 8
const TOOL_IDS := {T_WRENCH: "tension_wrench", T_MIC: "contact_mic", T_HARNESS: "carry_harness", T_SCANNER: "police_scanner"}
const ECHO_IDS := ["", "echo_trim", "delay_line", "paradox_damper", "phase_coat", "residual_copy"]

# ---- rank 10-30 unlocks (design pass 2): per-seat bits and crew-wide bits, carried in bits
# X_SHIFT.. of each seat's "kit" command (kit codes have room; the loadout code is full).
const X_SHIFT := 50
const X_SOLES := 1            # Soft Soles: suspicion fills 25% slower on you
const X_PADS := 2             # Shoulder Pads: shove cooldown -40%, impulse +30%
const X_EAR := 4              # Spotter Earpiece: you spot the safe from twice as far from a terminal
const X_DRILL := 8            # Thermal Drill: hold E at a safe 12 s to open it, loudly
const X_BRACE := 16           # Pitching Arm Brace: throws carry 35% further
const X_LIGHT := 32           # Light Feet (perk): +5% speed with empty hands
const X_QUICK := 64           # Quick Hands (perk): snatch and rescue reach +50%
const X_WHISPER := 128        # Ghost Whisperer (perk): your echoes' sprints make no noise
const C_STRETCH := 256        # Loop Stretcher (consumable): +5 s of loop time this heist
const C_BENT := 512           # Bent Cop (intel): police +8 s this contract
const C_TIP := 1024           # Hot Tip (intel): one extra diamond by the safe
const C_INSIDE := 2048        # Inside Man (intel): the door nearest the crew's spawn starts wedged
const C_PARTIAL := 4096       # Partial Combination (intel): the safe's first pin is set
const X_IDS := {X_SOLES: "soft_soles", X_PADS: "shoulder_pads", X_EAR: "spotter_earpiece", X_DRILL: "thermal_drill",
	X_BRACE: "pitching_brace"}
const XPERK_IDS := {X_LIGHT: "light_feet", X_QUICK: "quick_hands", X_WHISPER: "ghost_whisperer"}
const C_IDS := {C_STRETCH: "loop_stretcher", C_BENT: "bent_cop", C_TIP: "hot_tip", C_INSIDE: "inside_man",
	C_PARTIAL: "partial_combination"}
const C_MASK := C_STRETCH | C_BENT | C_TIP | C_INSIDE | C_PARTIAL
const SOLES_FILL := 0.75
const STRETCH_S := 5.0
const BENT_COP_S := 8.0
const DRILL_TICKS := 12 * 60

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
var tools: Array = [0, 0, 0, 0, 0, 0]  # per seat (A-D)
var smoke: Array = [0, 0, 0, 0, 0, 0]  # legacy: smoke charges in the loadout code per seat
var wedge: Array = [0, 0, 0, 0, 0, 0]
var kit: Array = []              # per seat: SLOTS x [gadget index (Gadgets.IDS), charges]
var kits: Array = [0, 0, 0, 0, 0, 0]   # the "kit" codes this Gear was built from
var upg := 0                     # Workshop Mk II bits (bit = gadget index; Gadgets.KIT_BAG_BIT)
var echo := 0                    # index into ECHO_IDS (one crew echo slot)
var cell := false                # Extra Loop Cell brought
var heat := 0                    # 0-5
var perks: Array = [0, 0, 0, 0, 0, 0]  # crew perk bits per seat
var xbits: Array = [0, 0, 0, 0, 0, 0]  # rank 10-30 per-seat bits (X_*), from the kit codes
var crew_x := 0                  # crew-wide bits (C_*): OR of every seat's kit code
var mode_bits := 0               # game modes (modes.gd): contract modifiers | spree boons << 8. Set before the level loads.
var bust_now := false            # Glass Cannon / Ghost: a cuff this tick is a bust (game.sim_tick calls the police)

# ---- loop state (reset with the level)
var clouds: Array = []           # {pos, until, r, t0}
var fx: Array = []               # placed gadget effects: {k, pos, t0, until, ...} (gadgets.gd)
var buffs := {}                  # actor tag -> {"skate": until, "box": until}
var holds := {}                  # ghost tag -> [until, frame]: an Echo Anchor holding it
var charges := {}                # live actor tag -> [slot 1, slot 2, slot 3] charges left this loop
var damper_used := false
var max_sus := 0.0               # highest suspicion any watcher reached this loop (the Unseen bonus)
var cuffs := 0                   # cuffs this loop


static func encode(seats: Array, echo_i: int, has_cell: bool, heat_lv: int) -> int:
	var c := 0
	for s in mini(seats.size(), 4):
		var d: Dictionary = seats[s]
		var v: int = int(d.get("tools", 0)) & 15
		v |= clampi(int(d.get("smoke", 0)), 0, 7) << 4
		v |= clampi(int(d.get("wedge", 0)), 0, 7) << 7
		c |= v << (s * SEAT_BITS)
	c |= (clampi(echo_i, 0, 7) & 3) << 40
	c |= ((clampi(echo_i, 0, 7) >> 2) & 1) << 62     # (echo-tech 4+ use the spare top bit)
	c |= (1 << 42) if has_cell else 0
	c |= clampi(heat_lv, 0, 5) << 43
	for s in mini(seats.size(), 4):
		c |= (int(seats[s].get("perks", 0)) & 15) << (PERK_SHIFT + s * 4)
	return c


## One seat's kit as the "kit" command argument: seat, 3 slots x (5-bit gadget, 3-bit charges), Mk II bits.
static func encode_kit(seat: int, slots: Array, up_bits: int, x_bits := 0) -> int:
	var c := (clampi(seat, 0, 3)) << 48
	c |= (x_bits & 8191) << X_SHIFT
	for k in mini(slots.size(), SLOTS):
		var sl: Array = slots[k]
		var g := clampi(int(sl[0]), 0, Gadgets.IDS.size() - 1)
		var n := clampi(int(sl[1]), 0, 7) if g > 0 else 0
		c |= (g | (n << 5)) << (k * 8)
	c |= (up_bits & 0xFFFFFF) << 24
	return c


static func kit_seat(c: int) -> int:
	return (c >> 48) & 3


static func decode_kit(c: int) -> Array:
	var out: Array = []
	for k in SLOTS:
		var v := (c >> (k * 8)) & 255
		var g := v & 31
		if g >= Gadgets.IDS.size():
			g = 0
		out.append([g, mini((v >> 5) & 7, SLOT_MAX) if g > 0 else 0])
	return out


func _init(c := 0, kit_codes: Array = []) -> void:
	code = c
	for s in 4:
		var v := (c >> (s * SEAT_BITS)) & 1023
		tools[s] = v & 15
		smoke[s] = (v >> 4) & 7
		wedge[s] = (v >> 7) & 7
	echo = mini(((c >> 40) & 3) | (((c >> 62) & 1) << 2), ECHO_IDS.size() - 1)
	cell = ((c >> 42) & 1) == 1
	heat = mini((c >> 43) & 7, 5)
	for s in 4:
		perks[s] = (c >> (PERK_SHIFT + s * 4)) & 15
	kit = []
	for s in kits.size():      # (seats E and F bring nothing: the Rush has no gear)
		var kc: int = int(kit_codes[s]) if s < kit_codes.size() else 0
		kits[s] = kc
		if kc & 0xFFFFFF:
			kit.append(decode_kit(kc))
		else:
			kit.append([[1, smoke[s]], [2, wedge[s]], [0, 0]])   # legacy code: smoke, wedge
		if kc != 0:
			upg |= (kc >> 24) & 0xFFFFFF
		xbits[s] = (kc >> X_SHIFT) & 255
		crew_x |= (kc >> X_SHIFT) & C_MASK


## Gadget id in a seat's slot ("" empty).
func slot_id(s: int, k: int) -> String:
	if s < 0 or s >= kit.size() or k < 0 or k >= SLOTS:
		return ""
	return Gadgets.id_of(int(kit[s][k][0])) if int(kit[s][k][1]) > 0 else ""


## Charges a seat brought in a slot.
func slot_n(s: int, k: int) -> int:
	return int(kit[s][k][1]) if s >= 0 and s < kit.size() and k >= 0 and k < SLOTS else 0


func has_mk2(id: String) -> bool:
	return (upg >> Gadgets.gid(id)) & 1 == 1


func buff(a: Actor) -> Dictionary:
	if not buffs.has(a.tag):
		buffs[a.tag] = {}
	return buffs[a.tag]


## Echo Anchor: is this ghost holding still? (game.sim_tick then feeds it hold_frame)
func holding(a: Actor) -> bool:
	return holds.has(a.tag)


func hold_frame(a: Actor) -> int:
	return int(holds[a.tag][1])


## The gadget field of a frame: 0 none, 1-3 the slot.
static func slot_of(f: int) -> int:
	return (f & G_MASK) >> G_SHIFT


static func slot_bits(k: int) -> int:
	return (clampi(k, 0, 2) + 1) << G_SHIFT


func echo_id() -> String:
	return ECHO_IDS[echo]


static func seat_of(player: String) -> int:
	return maxi(Gfx.SEATS.find(player), 0)


func has_tool(player: String, bit: int) -> bool:
	return (int(tools[seat_of(player)]) & bit) != 0


func has_perk(player: String, bit: int) -> bool:
	return (int(perks[seat_of(player)]) & bit) != 0


func has_x(player: String, bit: int) -> bool:
	return (int(xbits[seat_of(player)]) & bit) != 0


func crew_has(bit: int) -> bool:
	return (crew_x & bit) != 0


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
	fx.clear()
	buffs.clear()
	holds.clear()
	bust_now = false
	damper_used = false
	max_sus = 0.0
	cuffs = 0
	for dr in level.doors:
		dr["wedged"] = false
	if crew_has(C_INSIDE):
		# Inside Man: the door nearest seat A's spawn (ties: the first in the list) starts wedged
		var best = null
		var bd := INF
		var sp: Vector2 = level.spawns.get("A", Vector2.ZERO)
		for dr in level.doors:
			var dd := sp.distance_to(Level.center(dr["cell"]))
			if dd < bd:
				bd = dd
				best = dr
		if best != null:
			best["wedged"] = true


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
	if crew_has(C_BENT):
		s += BENT_COP_S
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
	if a != null and has_x(a.player, X_SOLES):
		k *= SOLES_FILL          # Soft Soles
	if has_mod(Modes.M_GLASS):
		k *= 2.0                 # Glass Cannon
	if has_boon(Modes.H_LOOKOUT):
		k *= Modes.LOOKOUT_FILL  # spree hire: the Lookout
	return k


## How far guards hear this actor sprint (Soft Step perk: half as far).
func noise_range(a: Actor, r: float) -> float:
	return r * SOFT_RANGE if has_perk(a.player, P_SOFT) else r


## Speed Skates, the Cardboard Box, Sticky Goo.
func speed_k(level: Level, a: Actor) -> float:
	return Gadgets.speed(self, level, a)


## Hidden from guards' and cameras' eyes (the box, an echo in a veil).
func hidden(level: Level, a: Actor, by_nose := false) -> bool:
	return Gadgets.hidden(self, level, a, by_nose)


func jammed(p: Vector2) -> bool:
	return Gadgets.jammed(self, p)


## Level._update_world hook (EMP, goo).
func world(level: Level) -> void:
	Gadgets.world(self, level)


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
		if Geometry2D.get_closest_point_to_segment(c, eye, p).distance_to(c) < float(cl.get("r", SMOKE_RADIUS)):
			return true
	return false


func step(level: Level) -> void:
	for g in level.guards:
		max_sus = maxf(max_sus, float(g["sus"]))
	for c in level.cams:
		max_sus = maxf(max_sus, float(c["sus"]))
	if not clouds.is_empty():
		clouds = clouds.filter(func(cl): return int(cl["until"]) > level.tick)
	Gadgets.step(self, level)


## The gadget field of a frame. Returns {"did": verb, "fail": bits that did nothing} (live
## players' failed bits are removed from the recording, so ghosts never replay a gadget
## that wasn't really used).
func use(level: Level, a: Actor, f: int) -> Dictionary:
	var out := {"did": "", "fail": 0}
	var k := slot_of(f) - 1
	if k < 0:
		return out
	var id := slot_id(seat_of(a.player), k)
	if a.cuffed or id == "" or not _charge(a, k):
		out["fail"] = f & G_MASK
		return out
	var did := Gadgets.use(self, level, a, id, f)
	if did == "":
		out["fail"] = f & G_MASK
		return out
	_spend(a, k)
	out["did"] = did
	return out


func _charge(a: Actor, k: int) -> bool:
	if a.is_ghost:
		return true          # a ghost only replays uses that really happened
	return charges.has(a.tag) and int(charges[a.tag][k]) > 0


func _spend(a: Actor, k: int) -> void:
	if not a.is_ghost and charges.has(a.tag):
		charges[a.tag][k] = int(charges[a.tag][k]) - 1


## Can this live actor use the wedge right now? (HUD prompt; mirrors the wedge's use).
func can_wedge(level: Level, a: Actor) -> bool:
	var k := -1
	for i in SLOTS:
		if slot_id(seat_of(a.player), i) == "door_wedge":
			k = i
	if a.cuffed or k < 0 or not _charge(a, k):
		return false
	var r: float = Gadgets.v(Gadgets.WEDGE_R, has_mk2("door_wedge"))
	for dr in level.doors:
		if dr["open"] and not dr.get("wedged", false) and a.position.distance_to(Level.center(dr["cell"])) <= r:
			return true
	return false


## Charges left this loop in slot k.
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
		h = (h * 31 + int(charges[t][0]) * 64 + int(charges[t][1]) * 8 + int(charges[t][2])) % 1000000007
	for kc in kits:
		h = (h * 31 + posmod(int(kc), 1000000007)) % 1000000007
	h = (h * 31 + Gadgets.hash_fx(fx)) % 1000000007
	var bt := buffs.keys()
	bt.sort()
	for t in bt:
		h = (h * 31 + int(buffs[t].get("skate", 0)) * 3 + int(buffs[t].get("box", 0))) % 1000000007
	var ht := holds.keys()
	ht.sort()
	for t in ht:
		h = (h * 31 + int(holds[t][0]) * 7 + int(holds[t][1]) % 100003) % 1000000007
	h = (h * 31 + int(damper_used) + cuffs * 2) % 1000000007
	h = (h * 31 + mode_bits + int(bust_now) * 4096) % 1000000007
	return h


func has_mod(bit: int) -> bool:
	return (mode_bits & bit) != 0


func has_boon(bit: int) -> bool:
	return ((mode_bits >> 8) & bit) != 0
