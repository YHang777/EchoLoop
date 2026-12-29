class_name Gadgets
extends RefCounted
## The gadget roster (docs/GADGETS.md): data for the Armory and the HUD, and every
## gadget's effect in the deterministic simulation.
##
## A gadget sits in one of three kit SLOTS of a crew member (Gear.kit). Pressing a gadget
## key sends the slot number in the frame's gadget field (Gear.G_MASK, bits 29-30), so a
## ghost replays the exact same use at the same tick: "used once, used forever". A live
## player spends one charge per use; an echo replaying a use costs nothing more.
## Everything here is a pure function of (gear state, level state, actor, tick).

# Stable gadget indices (they travel in the "kit" net command and in saves): never reorder.
const IDS := ["", "smoke_charge", "door_wedge", "decoy_egg", "emp_puck", "tranq_dart", "grapple_line", "bump_key",
	"sticky_cam", "speed_skates", "cardboard_box", "echo_anchor", "ghost_veil", "magnet_glove", "signal_jammer", "sticky_goo", "laser_pointer"]
const KIT_BAG_BIT := 23                 # crew upgrade bit: the Kit Bag (+1 kit capacity per player)

## Per gadget: name, HUD label, kit weight, price, unlock, description, the Workshop Mk II.
## "counter": what the guards (or the world) do about it (shown in the Armory).
const DEFS := {
	"smoke_charge": {"name": "Smoke Charge", "short": "SMOKE", "kit": 2, "price": 60, "req": "",
		"desc": "Thrown 2.5 tiles ahead: for 4 s a cloud 3 m wide blocks guards' and cameras' sight, wipes their suspicion and kills any scent trail inside it.",
		"counter": "Drones see over it from above only if you're outside the cloud.",
		"mk2": "Dense Smoke", "mk2_desc": "The cloud lasts 6 s and is a third wider.", "mk2_price": 450, "mk2_req": "ws:1"},
	"door_wedge": {"name": "Door Wedge", "short": "WEDGE", "kit": 1, "price": 50, "req": "",
		"desc": "Use at an open door: it stays open for the rest of the loop, even when its plate is let go. Not for key-locked doors.",
		"counter": "A wedged door also lets the guards through.",
		"mk2": "Long Wedge", "mk2_desc": "Wedge a door from 2.5 tiles away (1.4 before).", "mk2_price": 300, "mk2_req": "ws:1"},
	"decoy_egg": {"name": "Decoy Egg", "short": "DECOY", "kit": 1, "price": 45, "req": "",
		"desc": "Lobbed 4 tiles ahead, it chirps 6 times over 3 s. Guards within 4 tiles turn to stare at it; curious guards walk over. It wakes sleepers too.",
		"counter": "Drones ignore it. A Radio Chief who hears it calls his whole crew over.",
		"mk2": "Twin Yolk", "mk2_desc": "Chirps for 5 s and carries 6 tiles.", "mk2_price": 350, "mk2_req": "ws:1"},
	"emp_puck": {"name": "EMP Puck", "short": "EMP", "kit": 2, "price": 110, "req": "rank:3",
		"desc": "Slid 3 tiles ahead: for 6 s, cameras, laser beams and drones within 2.5 tiles shut down.",
		"counter": "Living guards don't care. Gate laser grids have hardened emitters: EMP only drops room and alcove beams.",
		"mk2": "Overcharged Puck", "mk2_desc": "9 s, and 3.5 tiles wide.", "mk2_price": 700, "mk2_req": "ws:2"},
	"tranq_dart": {"name": "Tranq Dart", "short": "DART", "kit": 2, "price": 90, "req": "rank:2",
		"desc": "Fires straight ahead up to 6 tiles: the first guard it hits naps for 8 s where he stands. A miss is still a spent dart.",
		"counter": "Drones are immune. A Radio Chief who sees a napping guard raises the alarm to come look.",
		"mk2": "Heavy Dose", "mk2_desc": "The guard sleeps 12 s.", "mk2_price": 600, "mk2_req": "ws:2"},
	"grapple_line": {"name": "Grapple Line", "short": "GRAPPLE", "kit": 2, "price": 120, "req": "rank:5",
		"desc": "Zip straight over a chasm, a live laser or a crate to the floor beyond (up to 5 tiles). Needs empty hands: throw the loot over first.",
		"counter": "You can't grapple through walls, shut doors or a gate's full-height laser grid.",
		"mk2": "Long Line", "mk2_desc": "Reaches 7 tiles.", "mk2_price": 650, "mk2_req": "ws:2"},
	"bump_key": {"name": "Bump Key", "short": "BUMP", "kit": 2, "price": 100, "req": "rank:6",
		"desc": "Opens a key-locked door next to you without its key. It's LOUD: guards within 6 tiles come running or turn to look.",
		"counter": "The noise wakes sleepers and sends hounds and chiefs your way.",
		"mk2": "Silent Bump", "mk2_desc": "No noise at all.", "mk2_price": 800, "mk2_req": "ws:3"},
	"sticky_cam": {"name": "Sticky Cam", "short": "CAM", "kit": 1, "price": 65, "req": "rank:2",
		"desc": "Stick a tiny camera where you look. For the rest of the loop every guard in its 6-tile view shows to the whole crew, through walls, and on the tablet.",
		"counter": "It only watches; it doesn't stop anyone.",
		"mk2": "Fisheye Lens", "mk2_desc": "A full circle of view, 8 tiles.", "mk2_price": 400, "mk2_req": "ws:1"},
	"speed_skates": {"name": "Speed Skates", "short": "SKATES", "kit": 1, "price": 70, "req": "rank:3",
		"desc": "Snap them on: 40% faster for 5 s, loot or not.",
		"counter": "Sprinting on skates is just as loud as sprinting.",
		"mk2": "Ball Bearings", "mk2_desc": "Lasts 8 s.", "mk2_price": 400, "mk2_req": "ws:1"},
	"cardboard_box": {"name": "Cardboard Box", "short": "BOX", "kit": 2, "price": 75, "req": "rank:4",
		"desc": "Hide in a box for 8 s: standing still, guards and cameras see just a box. Moving, you crawl at half speed and they see you.",
		"counter": "Lasers still catch you. A hound's nose isn't fooled.",
		"mk2": "Corrugated Pro", "mk2_desc": "12 s, and you stay hidden while you creep.", "mk2_price": 650, "mk2_req": "ws:3"},
	"echo_anchor": {"name": "Echo Anchor", "short": "ANCHOR", "kit": 2, "price": 150, "req": "rank:7",
		"desc": "Drop it as you work: next loop your ECHO stops right there for 6 s, still holding E on whatever it held, then carries on 6 s late.",
		"counter": "The whole rest of that echo's run slides 6 s later.",
		"mk2": "Deep Anchor", "mk2_desc": "The echo holds for 10 s.", "mk2_price": 900, "mk2_req": "ws:3"},
	"ghost_veil": {"name": "Ghost Veil", "short": "VEIL", "kit": 3, "price": 180, "req": "rank:8",
		"desc": "A shimmer 2.5 tiles wide for 6 s where you stand: your ECHOES inside it are invisible to guards and cameras. Live players aren't.",
		"counter": "Lasers and hounds' noses still find echoes.",
		"mk2": "Wide Veil", "mk2_desc": "9 s, 3.5 tiles wide.", "mk2_price": 900, "mk2_req": "ws:3"},
	"magnet_glove": {"name": "Magnet Glove", "short": "MAGNET", "kit": 1, "price": 80, "req": "rank:4",
		"desc": "Yank the first light item (key, gem, card, coin) in front of you, up to 5 tiles, over lasers and gaps, into your hands.",
		"counter": "Not through walls. Grabbing a valuable still trips the alarm.",
		"mk2": "Power Magnet", "mk2_desc": "8 tiles, and it pulls gold bars too.", "mk2_price": 550, "mk2_req": "ws:2"},
	"signal_jammer": {"name": "Signal Jammer", "short": "JAM", "kit": 2, "price": 130, "req": "rank:6",
		"desc": "For 10 s, guards within 5 tiles of where you used it can't radio: no calling others over, no reporting cuffed crew (police stay on schedule).",
		"counter": "It doesn't stop eyes, only mouths.",
		"mk2": "Wideband", "mk2_desc": "15 s, 7 tiles.", "mk2_price": 700, "mk2_req": "ws:2"},
	"sticky_goo": {"name": "Sticky Goo", "short": "GOO", "kit": 1, "price": 55, "req": "rank:2",
		"desc": "Splat a puddle where you stand (lasts 20 s). The first guard to walk into it is stuck for 5 s. The crew wades through it at half speed.",
		"counter": "Drones fly over it.",
		"mk2": "Superglue", "mk2_desc": "Stuck for 8 s.", "mk2_price": 350, "mk2_req": "ws:1"},
	"laser_pointer": {"name": "Laser Pointer", "short": "POINTER", "kit": 1, "price": 50, "req": "rank:2",
		"desc": "A Night Cat chases its red dot: up to 7 tiles where you look, for 6 s, and you turn to steer it. Your echo points it again every loop.",
		"counter": "Only cats care. When the dot goes out the cat grooms for a moment, then strolls back.",
		"mk2": "Bright Pointer", "mk2_desc": "The dot lasts 10 s and reaches 9 tiles.", "mk2_price": 300, "mk2_req": "ws:1"},
}

# ---- tuning: [base, Mk II]
const SMOKE_R := [1.5 * 32.0, 2.0 * 32.0]
const SMOKE_T := [4 * 60, 6 * 60]
const SMOKE_REACH := 2.5 * 32.0
const WEDGE_R := [1.4 * 32.0, 2.5 * 32.0]
const DECOY_T := [3 * 60, 5 * 60]
const DECOY_R := [4.0 * 32.0, 6.0 * 32.0]
const DECOY_REACH := 4.0 * 32.0
const DECOY_EVERY := 30
const EMP_T := [6 * 60, 9 * 60]
const EMP_R := [2.5 * 32.0, 3.5 * 32.0]
const EMP_REACH := 3.0 * 32.0
const DART_T := [8 * 60, 12 * 60]
const DART_REACH := 6.0 * 32.0
const DART_WIDTH := 13.0
const GRAPPLE_REACH := [5.0 * 32.0, 7.0 * 32.0]
const GRAPPLE_SPEED := 6.0             # px per tick along the line
const BUMP_R := 1.6 * 32.0
const BUMP_NOISE := 6.0 * 32.0
const CAM_R := [6.0 * 32.0, 8.0 * 32.0]
const CAM_FOV := deg_to_rad(80.0)
const SKATE_T := [5 * 60, 8 * 60]
const SKATE_K := 1.4
const BOX_T := [8 * 60, 12 * 60]
const BOX_K := 0.5
const ANCHOR_T := [6 * 60, 10 * 60]
const VEIL_T := [6 * 60, 9 * 60]
const VEIL_R := [2.5 * 32.0, 3.5 * 32.0]
const MAGNET_REACH := [5.0 * 32.0, 8.0 * 32.0]
const JAM_T := [10 * 60, 15 * 60]
const JAM_R := [5.0 * 32.0, 7.0 * 32.0]
const GOO_T := [5 * 60, 8 * 60]
const GOO_LIFE := 20 * 60
const GOO_R := 13.0
const GOO_K := 0.5
const DOT_T := [6 * 60, 10 * 60]
const DOT_REACH := [7.0 * 32.0, 9.0 * 32.0]
const STARE_TICKS := 40                # a plain guard keeps staring at a chirp this long


static func gid(id: String) -> int:
	return maxi(IDS.find(id), 0)


static func id_of(g: int) -> String:
	return IDS[g] if g > 0 and g < IDS.size() else ""


static func def(id: String) -> Dictionary:
	return DEFS.get(id, {})


static func is_gadget(id: String) -> bool:
	return DEFS.has(id)


static func mk2_id(id: String) -> String:
	return id + "_mk2"


## Does this level-1/2 value apply? k: the [base, mk2] table, up: Mk II owned.
static func v(k: Array, up: bool) -> Variant:
	return k[1] if up else k[0]


# ---------------------------------------------------------------- use

## One gadget use. Returns the verb for the echo marks ("" = nothing happened: the live
## player keeps the charge and the bit is not recorded).
static func use(gear: Gear, level: Level, a: Actor, id: String, f: int) -> String:
	var up := gear.has_mk2(id)
	match id:
		"smoke_charge":
			var p := _land(level, a, SMOKE_REACH)
			gear.clouds.append({"pos": p, "until": level.tick + int(v(SMOKE_T, up)), "r": float(v(SMOKE_R, up)), "t0": level.tick})
			for g in level.guards:
				if (g["pos"] as Vector2).distance_to(p) < 8.0 * 32.0:
					g["sus"] = 0.0
			for c in level.cams:
				if (c["pos"] as Vector2).distance_to(p) < 8.0 * 32.0:
					c["sus"] = 0.0
			GuardTypes.wipe_scent(level, p, float(v(SMOKE_R, up)))
			_say(level, a, "%s threw a smoke charge", "throw")
			return "smoke"
		"door_wedge":
			var best = null
			var best_d: float = v(WEDGE_R, up)
			for dr in level.doors:
				if not dr["open"] or dr.get("wedged", false):
					continue
				var dd := a.position.distance_to(Level.center(dr["cell"]))
				if dd <= best_d:
					best_d = dd
					best = dr
			if best == null:
				return ""
			best["wedged"] = true
			_say(level, a, "%s wedged the door open", "lever")
			return "wedge"
		"decoy_egg":
			var p := _land(level, a, DECOY_REACH)
			gear.fx.append({"k": "decoy", "pos": p, "t0": level.tick, "until": level.tick + int(v(DECOY_T, up)),
				"r": float(v(DECOY_R, up)), "by": a.tag})
			_say(level, a, "%s lobbed a decoy egg", "throw")
			return "decoy"
		"emp_puck":
			var p := _land(level, a, EMP_REACH)
			var r: float = v(EMP_R, up)
			gear.fx.append({"k": "emp", "pos": p, "t0": level.tick, "until": level.tick + int(v(EMP_T, up)), "r": r, "by": a.tag})
			for g in level.guards:
				if GuardTypes.type_of(g) == "drone" and (g["pos"] as Vector2).distance_to(p) <= r:
					g["emp_t"] = int(v(EMP_T, up))
					g["sus"] = 0.0
			_say(level, a, "%s set off an EMP puck", "emp")
			return "emp"
		"tranq_dart":
			var hit = _dart_target(level, a)
			level.sounds.append(["dart", a.position])
			if hit == null:
				level.events.append("%s's dart missed" % a.tag)
				gear.fx.append({"k": "dart", "pos": a.position, "to": a.position + a.facing.normalized() * DART_REACH,
					"t0": level.tick, "until": level.tick + 20, "by": a.tag})
				return "dart (miss)"
			hit["sleep_t"] = int(v(DART_T, up))
			hit["sus"] = 0.0
			hit["watching"] = null
			gear.fx.append({"k": "dart", "pos": a.position, "to": hit["pos"], "t0": level.tick, "until": level.tick + 20, "by": a.tag})
			level.events.append("%s darted %s: out cold for %d s" % [a.tag, GuardTypes.label(hit), int(v(DART_T, up)) / 60])
			level.sounds.append(["snore", hit["pos"]])
			return "tranq"
		"grapple_line":
			if a.held != null or a.climb > 0:
				return ""
			var to = _grapple_to(level, a, float(v(GRAPPLE_REACH, up)))
			if to == null:
				return ""
			var d: float = a.position.distance_to(to)
			a.climb = maxi(12, ceili(d / GRAPPLE_SPEED))
			a.climb_len = a.climb
			a.climb_from = a.position
			a.climb_to = to
			a.vel = Vector2.ZERO
			gear.fx.append({"k": "line", "pos": a.position, "to": to, "t0": level.tick, "until": level.tick + a.climb + 12, "by": a.tag})
			_say(level, a, "%s zipped across on a grapple line", "grapple")
			return "grapple"
		"bump_key":
			for lk in level.locks:
				if not lk["open"] and a.position.distance_to(Level.center(lk["cell"])) <= BUMP_R:
					lk["open"] = true
					level.events.append("%s bumped the lock open%s" % [a.tag, "" if up else " (LOUD!)"])
					level.sounds.append(["unlock", Level.center(lk["cell"])])
					if not up:
						level.sounds.append(["bang", a.position])
						_alert_guards(level, a.position, BUMP_NOISE, true)
					return "bump key"
			return ""
		"sticky_cam":
			var dir := a.facing.normalized() if a.facing.length() > 0.0 else Vector2.RIGHT
			var p := _land(level, a, 10.0)
			gear.fx.append({"k": "cam", "pos": p, "dir": DMath.angle(dir), "t0": level.tick, "until": 1 << 30,
				"r": float(v(CAM_R, up)), "fov": TAU if up else CAM_FOV, "by": a.tag})
			_say(level, a, "%s stuck a camera on the wall", "click")
			return "sticky cam"
		"speed_skates":
			gear.buff(a)["skate"] = level.tick + int(v(SKATE_T, up))
			_say(level, a, "%s snapped on the speed skates", "skates")
			return "skates"
		"cardboard_box":
			gear.buff(a)["box"] = level.tick + int(v(BOX_T, up))
			_say(level, a, "%s hid in a cardboard box", "box")
			return "box"
		"echo_anchor":
			if a.is_ghost:
				gear.holds[a.tag] = [level.tick + int(v(ANCHOR_T, up)), (f & (1023 | Actor.USE_HELD)) | Actor.NEUTRAL]
				level.events.append("%s held at its anchor" % a.tag)
				level.sounds.append(["anchor", a.position])
			else:
				level.events.append("%s dropped an echo anchor" % a.tag)
				level.sounds.append(["anchor", a.position])
			gear.fx.append({"k": "anchor", "pos": a.position, "t0": level.tick,
				"until": level.tick + (int(v(ANCHOR_T, up)) if a.is_ghost else 90), "by": a.tag})
			return "anchor"
		"ghost_veil":
			gear.fx.append({"k": "veil", "pos": a.position, "t0": level.tick, "until": level.tick + int(v(VEIL_T, up)),
				"r": float(v(VEIL_R, up)), "by": a.tag})
			_say(level, a, "%s spread a ghost veil", "veil")
			return "veil"
		"magnet_glove":
			var it = _magnet_target(level, a, float(v(MAGNET_REACH, up)), up)
			if it == null:
				return ""
			var to: Vector2 = a.position - it["pos"]
			it["vel"] = to.normalized() * 7.0
			it["fly"] = maxf(to.length() - 4.0, 1.0)
			it["fly_total"] = it["fly"]
			it["thrower"] = null
			gear.fx.append({"k": "magnet", "pos": a.position, "to": it["pos"], "t0": level.tick, "until": level.tick + 24, "by": a.tag})
			level.events.append("%s magnet-pulled the %s" % [a.tag, Level.item_name(it["kind"])])
			level.sounds.append(["magnet", a.position])
			return "magnet"
		"signal_jammer":
			gear.fx.append({"k": "jam", "pos": a.position, "t0": level.tick, "until": level.tick + int(v(JAM_T, up)),
				"r": float(v(JAM_R, up)), "by": a.tag})
			_say(level, a, "%s switched on a signal jammer", "jam")
			return "jammer"
		"sticky_goo":
			gear.fx.append({"k": "goo", "pos": Level.center(a.cell()), "t0": level.tick, "until": level.tick + GOO_LIFE,
				"stuck": int(v(GOO_T, up)), "by": a.tag})
			_say(level, a, "%s splatted sticky goo", "goo")
			return "goo"
		"laser_pointer":
			var r: float = v(DOT_REACH, up)
			gear.fx.append({"k": "dot", "pos": dot_point(level, a, r), "t0": level.tick, "until": level.tick + int(v(DOT_T, up)),
				"r": r, "by": a.tag})
			_say(level, a, "%s switched on a laser pointer", "pointer")
			return "pointer"
	return ""


## Where a laser pointer held by `a` puts its dot: along the facing line, as far ahead as the
## holder aims along the floor (Actor.aim, the camera's pitch: look down and it lands nearer),
## at most `reach`, stopping at the first thing that blocks sight (a wall, a shut door, a crate).
static func dot_point(level: Level, a: Actor, reach: float) -> Vector2:
	var dir := a.facing.normalized() if a.facing.length() > 0.0 else Vector2.RIGHT
	var p := a.position
	var d := 4.0
	var far := Actor.aim_dist(a.aim, reach)
	while d <= far:
		var np := a.position + dir * d
		if level.blocks_sight(Level.cell_of(np)):
			break
		p = np
		d += 4.0
	return p


static func _say(level: Level, a: Actor, text: String, snd: String) -> void:
	level.events.append(text % a.tag)
	level.sounds.append([snd, a.position])


## Where something thrown / slid ahead lands: up to `reach`, stopping at walls and shut doors.
static func _land(level: Level, a: Actor, reach: float) -> Vector2:
	var dir := a.facing.normalized() if a.facing.length() > 0.0 else Vector2.RIGHT
	var p := a.position
	var d := 0.0
	while d < reach:
		var np := a.position + dir * (d + 4.0)
		if level.blocks_item(Level.cell_of(np)):
			break
		p = np
		d += 4.0
	return p


## The first guard on the dart's straight line (not drones; not through walls).
static func _dart_target(level: Level, a: Actor) -> Variant:
	var dir := a.facing.normalized() if a.facing.length() > 0.0 else Vector2.RIGHT
	var best = null
	var best_d := DART_REACH
	for g in level.guards:
		if GuardTypes.type_of(g) == "drone" or int(g.get("sleep_t", 0)) > 0:
			continue
		var to: Vector2 = g["pos"] - a.position
		var along := to.dot(dir)
		if along < 0.0 or along > best_d:
			continue
		if absf(to.cross(dir)) > DART_WIDTH:
			continue
		if not level._clear_line(a.position, g["pos"]):
			continue
		best_d = along
		best = g
	return best


## Grapple: along the facing line, over at least one gap cell (chasm, live laser, crate),
## to the first floor beyond where a body fits. null if there's nothing to cross or no room.
static func _grapple_to(level: Level, a: Actor, reach: float) -> Variant:
	var dir := a.facing.normalized() if a.facing.length() > 0.0 else Vector2.RIGHT
	var crossed := false
	var d := 6.0
	var start := a.cell()
	while d <= reach:
		var p := a.position + dir * d
		var c := Level.cell_of(p)
		if level.blocks_item(c):
			return null
		if c != start:
			if _gap(level, c):
				crossed = true
			elif crossed:
				var land := Level.center(c)
				if not level.blocks_actor(a.rect_at(land)) and not _gap(level, c):
					return land
		d += 4.0
	return null


static func _gap(level: Level, c: Vector2i) -> bool:
	if level.tile_at(c) == Level.CHASM:
		return true
	for lz in level.lasers:
		if lz["active"] and lz["cell"] == c:
			# a gate's laser grid is a full-height mesh: nothing to zip over (docs/GADGETS.md)
			return not bool(lz.get("grid", false))
	for cr in level.crates:
		if not cr["gone"] and Level.cell_of(cr["pos"]) == c:
			return true
	return false


static func _magnet_target(level: Level, a: Actor, reach: float, up: bool) -> Variant:
	var dir := a.facing.normalized() if a.facing.length() > 0.0 else Vector2.RIGHT
	var best = null
	var best_d := reach
	for it in level.items:
		if it["gone"] or it["carrier"] != null or it["locked"] or int(it.get("guard", -1)) >= 0 or float(it["fly"]) > 0.0:
			continue
		if not (it["kind"] in Level.LIGHT_ITEMS or (up and it["kind"] == "gold")):
			continue
		var to: Vector2 = it["pos"] - a.position
		var along := to.dot(dir)
		if along < 4.0 or along > best_d or absf(to.cross(dir)) > 14.0:
			continue
		if not _item_line(level, a.position, it["pos"]):
			continue
		best_d = along
		best = it
	return best


static func _item_line(level: Level, p: Vector2, q: Vector2) -> bool:
	var steps := int(p.distance_to(q) / 4.0)
	for i in range(1, steps):
		if level.blocks_item(Level.cell_of(p.lerp(q, float(i) / steps))):
			return false
	return true


## A loud noise: smart guards come to look, plain guards turn to stare, sleepers wake.
static func _alert_guards(level: Level, p: Vector2, r: float, investigate: bool) -> void:
	for g in level.guards:
		if (g["pos"] as Vector2).distance_to(p) > r or GuardTypes.type_of(g) == "drone":
			continue
		if int(g.get("sleep_t", 0)) > 0:
			continue
		GuardTypes.wake(level, g)
		if investigate and g["smart"]:
			level._investigate(g, p)
		else:
			g["look_at"] = p
			g["look_t"] = STARE_TICKS


# ---------------------------------------------------------------- per tick

## Level._update_world, after doors, lasers and cameras: effects that switch things off.
static func world(gear: Gear, level: Level) -> void:
	for e in gear.fx:
		match String(e["k"]):
			"emp":
				var p: Vector2 = e["pos"]
				var r: float = e["r"]
				for c in level.cams:
					if (c["pos"] as Vector2).distance_to(p) <= r:
						c["on"] = false
						c["sus"] = 0.0
				for lz in level.lasers:
					if not bool(lz.get("grid", false)) and Level.center(lz["cell"]).distance_to(p) <= r:
						lz["active"] = false      # (gate grids have hardened emitters: EMP-proof)
				for g in level.guards:
					if GuardTypes.type_of(g) == "drone" and (g["pos"] as Vector2).distance_to(p) <= r:
						g["emp_t"] = maxi(int(g.get("emp_t", 0)), 2)
			"dot":
				# the dot follows its holder's aim every tick; it goes out if they're caught
				var by: Actor = null
				for x in level._actors:
					if (x as Actor).tag == String(e["by"]):
						by = x
						break
				if by == null or by.cuffed:
					e["until"] = mini(int(e["until"]), level.tick)
				else:
					e["pos"] = dot_point(level, by, float(e["r"]))
			"goo":
				if int(e.get("used", 0)) == 0:
					for g in level.guards:
						if GuardTypes.type_of(g) != "drone" and int(g.get("stuck_t", 0)) == 0 \
								and (g["pos"] as Vector2).distance_to(e["pos"]) <= GOO_R + 4.0:
							g["stuck_t"] = int(e["stuck"])
							e["used"] = 1
							e["until"] = mini(int(e["until"]), level.tick + int(e["stuck"]))
							level.events.append("%s is stuck in the goo!" % GuardTypes.label(g).capitalize())
							level.sounds.append(["goo", g["pos"]])
							break


## Level.step: decoys chirp, effects run out.
static func step(gear: Gear, level: Level) -> void:
	for e in gear.fx:
		if e["k"] == "decoy" and (level.tick - int(e["t0"])) % DECOY_EVERY == 0 and level.tick < int(e["until"]):
			level.sounds.append(["chirp", e["pos"]])
			_alert_guards(level, e["pos"], float(e["r"]), true)
	if not gear.fx.is_empty():
		gear.fx = gear.fx.filter(func(e): return int(e["until"]) > level.tick)
	for tag in gear.holds.keys():
		if int(gear.holds[tag][0]) <= level.tick:
			gear.holds.erase(tag)


# ---------------------------------------------------------------- queries

static func speed(gear: Gear, level: Level, a: Actor) -> float:
	var k := 1.0
	var b: Dictionary = gear.buffs.get(a.tag, {})
	if int(b.get("skate", 0)) > level.tick:
		k *= SKATE_K
	if int(b.get("box", 0)) > level.tick:
		k *= BOX_K
	for e in gear.fx:
		if e["k"] == "goo" and a.position.distance_to(e["pos"]) <= GOO_R + Actor.HALF:
			k *= GOO_K
			break
	return k


## Hidden from guards' and cameras' eyes this tick (the box standing still, an echo in a veil).
## by_nose: a hound sniffing (it isn't fooled by either).
static func hidden(gear: Gear, level: Level, a: Actor, by_nose := false) -> bool:
	if by_nose:
		return false
	var b: Dictionary = gear.buffs.get(a.tag, {})
	if int(b.get("box", 0)) > level.tick and (not a.walking or (gear.has_mk2("cardboard_box") and not a.sprinting)):
		return true
	if a.is_ghost:
		for e in gear.fx:
			if e["k"] == "veil" and a.position.distance_to(e["pos"]) <= float(e["r"]):
				return true
	return false


static func jammed(gear: Gear, p: Vector2) -> bool:
	for e in gear.fx:
		if e["k"] == "jam" and p.distance_to(e["pos"]) <= float(e["r"]):
			return true
	return false


## Guards some sticky cam on the map is watching right now (indices; visual only).
static func watched_guards(gear: Gear, level: Level) -> Array:
	var out: Array = []
	for e in gear.fx:
		if e["k"] != "cam":
			continue
		for i in level.guards.size():
			var g: Dictionary = level.guards[i]
			if out.has(i):
				continue
			var to: Vector2 = g["pos"] - e["pos"]
			if to.length() > float(e["r"]):
				continue
			if float(e["fov"]) < TAU and absf(DMath.angle_difference(float(e["dir"]), DMath.angle(to))) > float(e["fov"]) * 0.5:
				continue
			if level._clear_line(e["pos"], g["pos"]):
				out.append(i)
	return out


static func hash_fx(fx: Array) -> int:
	var h := 7
	for e in fx:
		h = (h * 31 + IDS.find(String(e["k"])) + String(e["k"]).length() * 101) % 1000000007
		h = (h * 31 + int((e["pos"] as Vector2).x * 8.0) * 4096 + int((e["pos"] as Vector2).y * 8.0)) % 1000000007
		h = (h * 31 + int(e["until"]) % 1000000 + int(e.get("used", 0))) % 1000000007
	return h


## HUD: a word when this gadget has something to work on right here ("" = nothing).
static func hint(gear: Gear, level: Level, a: Actor, id: String) -> String:
	var up := gear.has_mk2(id)
	match id:
		"door_wedge":
			for dr in level.doors:
				if dr["open"] and not dr.get("wedged", false) and a.position.distance_to(Level.center(dr["cell"])) <= float(v(WEDGE_R, up)):
					return "door!"
		"bump_key":
			for lk in level.locks:
				if not lk["open"] and a.position.distance_to(Level.center(lk["cell"])) <= BUMP_R:
					return "lock!"
		"grapple_line":
			if a.held == null and a.climb == 0 and _grapple_to(level, a, float(v(GRAPPLE_REACH, up))) != null:
				return "gap!"
		"magnet_glove":
			if _magnet_target(level, a, float(v(MAGNET_REACH, up)), up) != null:
				return "item!"
		"tranq_dart":
			if _dart_target(level, a) != null:
				return "aim!"
		"laser_pointer":
			if level.has_cat:
				var p := dot_point(level, a, float(v(DOT_REACH, up)))
				for g in level.guards:
					if GuardTypes.is_cat(g) and int(g["state"]) != GuardTypes.G_POUNCE and GuardTypes.sees_dot(level, g, p):
						return "Cat!"
	return ""


## HUD: seconds left on a gadget this actor is using (skates, box), 0 if none.
static func active_left(gear: Gear, level: Level, a: Actor, id: String) -> float:
	var b: Dictionary = gear.buffs.get(a.tag, {})
	var key: String = {"speed_skates": "skate", "cardboard_box": "box"}.get(id, "")
	if key == "":
		return 0.0
	return maxf(0.0, (int(b.get(key, 0)) - level.tick) / 60.0)
