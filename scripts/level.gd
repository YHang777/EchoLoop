class_name Level
extends Node2D
## The heist site. Everything here is a pure function of (tick, what actors do),
## with no randomness, so a replayed ghost behaves the same as when it was recorded.

const TILE := 32
## Optional per-section sim timings (usec totals) for tests/playtest/perf_sim.gd; empty in the game.
static var PROF := {}

enum { FLOOR, WALL, CHASM }

const CH_COLORS := [
	Color(1, 1, 1), Color(0.3, 0.9, 1.0), Color(1.0, 0.45, 0.9),
	Color(1.0, 0.75, 0.2), Color(0.55, 1.0, 0.4),
]

var def: Dictionary
var w := 0
var h := 0
var grid: Array = []
var exit_cells: Array = []
var spawns := {}
var crew_size := 1             # live players this attempt (1-4), locked when the attempt starts; set before load_level()
var plates: Array = []
var buttons: Array = []
var levers: Array = []
var doors: Array = []
var locks: Array = []
var lasers: Array = []
var items: Array = []
var guards: Array = []
var cams: Array = []
var terminals: Array = []     # cells: someone standing here guides the safe cracker
# --- co-op mechanisms (see docs/COOP_DESIGN.md section B)
var level_seed := 0           # fixed for an attempt: keypad codes and seeded variants are pure functions of it
var dualkeys: Array = []      # {cell, ch, window, last}: every slot turned within `window` ticks -> latch
var keypads: Array = []       # {cell, code, ch, len, max_strikes, entered, strikes, solved}
var infos: Array = []         # monitors / sticky notes: {cell, kind, code, digits}
var wheels: Array = []        # vault wheels: {cell, ch, spokes, need, total, progress, holders, done}
var vents: Array = []         # leg-up vents: {cell, front, dir, to, brace, brace_by, uses}
var deadmen: Array = []       # dead-man's plates: {cell, ch, grace, armed, last_on, tripped}
var crawl := {}               # crawl-space cells: slow, hidden from guards and cameras
var codes := {}               # code name -> Array of digits
var latch_chs := {}           # channels that stay on once they have been on
var rush := false             # the Rush's rules (rush.gd), from the heist's data
var rush_claims := {}         # loot id -> tag of the echo that carries it this loop
var rush_by := {}             # tag -> $ that body carried out this loop
var rush_heat := 0            # points for what was stolen and seen: the alarm level (Rush.level_of)
var rush_open := {}           # door channel -> the tick it shuts again
var rush_dark := 0            # ticks until the lights are back (RushHeist.lights_out)
var rush_alarm := -1          # tick the alarm went off, -1: quiet
var rush_clues: Array = []    # {"pts": where, "t": tick}: what guard players get to see
var rush_prints: Array = []  # {"p": where, "d": which way, "t": tick}: paw prints of thieves who sprint
var bin_cells := {}         # the rubbish bins of a heist (rush_heist.gd): guards walk round them
var called_off := false      # the Rush: everybody gave up (no side won)
var rush_hint := {}          # {"c": middle of a part of the building, "t": tick}: a noise, for guards with nothing else to go on
var rush_shots: Array = []    # {"from", "to", "t", "hit"}: freeze shots just fired
var rush_drill := {}         # a heist's vault drill (rush_heist.gd)
var rush_statue := {}        # the museum's golden raccoon (rush_statue.gd)
var rush_bombs: Array = []    # {"pos", "t": ticks to the bang, "by"}
var latched := {}             # channel -> true (this loop)
var mounted := {}             # wall-mounted prop cell -> Array of open sides (Vector2i)
var secrets := {}             # cell -> tell kind ("seam", "scratch", "draft"...): drawn as scenery until found
var _solid := {}              # cells that block people and items but not sight (the wheel hub)
# --- Phase 2: guards, small talk, two-person carry, seeded layout variants
var talks: Array = []         # small-talk spots: {cell, guard, patience}
var crates: Array = []        # heavy crates: {cell, start, pos, ca, cb, gone, value}
var _crate_cells := {}        # cells a crate sits over this tick: they block guard / camera sight
var noises: Array = []        # positions guards may hear this tick (thrown items landing, crates dropped)
var reported := {}            # actor index -> true: a guard already radioed this cuffed body in
# Rescue (co-op, crew of 2+): a caught live player is held in cuffs where they stand, quietly,
# for CUFF_HOLD_S; a crewmate (or an echo) holding Use next to them for RESCUE_TICKS frees them.
# Time out, or every live player caught, and the loop is lost (step() returns the catch).
var cuff_left := {}           # actor index -> ticks until the guards haul them off (co-op live catches)
var cuff_by := {}             # actor index -> who caught them ("the guard", "a camera"...)
var rescue_k := {}            # actor index -> ticks a crewmate has held Use on them
const CUFF_HOLD_S := 7.0
var combos: Array = []        # echo combos this loop (scripts/combos.gd): {kind, tick, tag, echo, pos}
var combo_keys := {}          # each combo moment counts once a loop: "kind|tag|subject" -> true
var ghost_noise := {}         # this tick's noises an echo made (a throw landing): position -> actor index
var _heard_by := {}           # ...last tick's, as the guards hear them
const RESCUE_TICKS := 90      # 1.5 s
const RESCUE_R := 46.0        # px: reach to free someone (Quick Hands: x1.5)
var variant := {}             # seeded layout picks for this attempt: key -> index ("vault", "guards", "cameras")
var forced_variants := {}     # tests: key -> index, overrides the seed
enum { G_PATROL, G_SUSPICIOUS, G_INVESTIGATE, G_LOOK, G_RETURN, G_TALK }
const G_NAMES := ["patrol", "suspicious", "investigate", "look", "return", "talk", "track", "hold", "sweep", "ward", "pounce"]   # 6: GuardTypes.G_TRACK; 7-9: GuardSmarts; 10: GuardTypes.G_POUNCE
var sharp := false            # sharper guards this level (guards/guard_smarts.gd): evidence, team search, guarding the cuffed
var alert_lvl := 0            # 0..3 this loop: evidence the guards found (suspicion fills faster)
var evidence_seen := {}       # evidence key -> guard index: each piece is noticed once a loop
var marks: Array = []         # evidence the guards found this loop: {pos, kind, tick, guard} (drawn as marks)
var _ev: Array = []           # (this tick's evidence list, built on demand)
var _ev_at := -1
var scent := {}               # cell -> last tick a crew body (live or echo) stood there (only with a hound: GuardTypes)
var has_hound := false
var scent_live := {}          # the same for live crew only: the guard pup's nose (only with a pup: GuardTypes)
var has_pup := false
var has_cat := false          # a Night Cat in the level (the night cat twist: GuardTypes)
var twist := {}               # a dealt job's heist twist (def "twist", scripts/twists.gd); empty: none
var twist_state := {}         # its per-loop state (moved, dark, open): reset every loop
const HEAR_TILES := 5.0       # smart guards hear a sprint / a landing item this far away (tiles)
const SUSPICIOUS_TICKS := 36  # "?": stop and turn toward the noise before walking over
const LOOK_TICKS := 150       # look around at the spot (head turns, flashlight sweeps)
const RADIO_TICKS := 100      # walkie-talkie up after spotting a cuffed crewmate
const RADIO_CUT := 4.0        # ... and the police arrive this many seconds sooner
const MAX_ROUTE := 18         # a guard only walks over to noises this many cells away (path length)
const GRIP_R := 1.0 * 32.0    # crate grips: within a tile of its centre, holding E, empty hands
const CRATE_SPEED := 0.7      # carriers walk at 70 % and can't sprint
const CRATE_MAX := 2.3 * 32.0 # carriers further apart than this rip it out of each other's hands
const CLIMB_TICKS := 30
const LIGHT_ITEMS := ["key", "gem", "coin", "card"]
const MOUNTABLE := ["dualkey", "keypad", "monitor", "note", "vent", "button", "lever", "talk",
	"emitter", "receiver", "twin", "reader", "tape", "fuse", "fusemap", "relay", "radio", "cryptex", "cryptex_sight"]
var _actors: Array = []       # everyone in the world this tick (for shove / snatch / rescue)
var channels := {}
var tick := 0
var events: Array = []
var sounds: Array = []        # [name, position] for the game to play
var coins_taken := 0
var haul := 0                 # $ value of bonus valuables carried out
var police_ticks := -1        # -1: nobody has touched the valuables yet; then counts down to 0
var theft_alarm := false      # the police were called by lifting a valuable (Ghost modifier: other alarms are a bust)
const POLICE_SECONDS := 20.0
## weight = speed multiplier while carried. valuable = taking it alerts the police.
const ITEMS := {
	"key": {"weight": 1.0, "value": 0, "valuable": false, "name": "key"},
	"loot": {"weight": 0.75, "value": 1000, "valuable": true, "name": "money bag"},
	"gold": {"weight": 0.55, "value": 400, "valuable": true, "name": "gold bar"},
	"gem": {"weight": 0.92, "value": 250, "valuable": true, "name": "diamond"},
	"coin": {"weight": 1.0, "value": 10, "valuable": false, "name": "coin"},
	"card": {"weight": 1.0, "value": 0, "valuable": false, "name": "keycard"},
}
const SUS_FILL := 1.0 / 24.0  # fastest fill: 0.4 s of being watched point-blank -> caught
const SUS_DECAY := 1.0 / 50.0
# Detection (design rule change, docs/CHANGELOG_DESIGN.md): the meter fills in 0.4 s at one
# tile and in 1.5 s at the edge of the watcher's range (sus_fill()). "?" while it fills, "!"
# when it is full. At Casing / Pro (and in training) the first full meter each loop only
# makes the watcher investigate ("grace" in the level dict, watch_stage()).
const SUS_NEAR_S := 0.4
const SUS_FAR_S := 1.5
const SPOT_REFILL := 0.3      # a forgiven spot leaves the meter this full: stay in view and the next one is real
const ALERT_TICKS := 90       # "!" shows this long after a spot (forgiven or not)
const NOISE_RANGE := 1.5 * 32.0   # 3 m: a guard this close notices anyone sprinting (with no wall between)
# Sprint noise (design rule change): any awake guard with ears hears a sprint within 4 tiles
# (through walls only within 2): smart guards come to look, plain guards turn to stare.
const SPRINT_NOISE := 4.0 * 32.0
const SPRINT_WALL := 2.0 * 32.0
const HEAVY := ["loot", "gold"]   # nobody sprints carrying these (design rule change)
var grace_left := 0           # forgiven spots left this loop (def "grace"; Glass Cannon: none)
var last_catch := {}          # fail feedback: the last cuff / bust this loop ({"cause", "by", "pos", "at", "tick", "tag"})
var alarm_src := {}           # what called the police first this loop ({"cause", "pos", "tick", "tag"})
var spots_forgiven := 0       # (stats / tests)
var shuttle_last := {}        # shuttle switch group -> index of the switch pressed last (alternate presses)
var _door_at := {}
var _lock_at := {}
## Per-cell blocking flags (index y * w + x), built once the map is final (end of
## load_level): the hot collision / line-of-sight checks read these instead of the nested
## grid and three Dictionaries. Doors' and locks' open state is still read live. The grid,
## _solid, _door_at and _lock_at never change after load_level (call _build_blocks if a
## tool ever does). Empty = not built: the checks fall back to the Dictionaries.
var _bk := PackedByteArray()
const BK_NOTFLOOR := 1        # wall or chasm (people can't stand here)
const BK_WALL := 2
const BK_SOLID := 4
const BK_DOOR := 8
const BK_LOCK := 16
var gear: Gear = null         # progression hook: the crew's loadout in the sim (null = no gear)
var dev: Devices              # mirrors, palm scanners, keycards, tape loops, breakers, relays, radios (docs/DEVICES.md)


# ---------------------------------------------------------------- loading

func load_level(d: Dictionary) -> void:
	def = d
	rush = bool(d.get("rush", false))
	Rush.playing = rush
	var eff := _apply_variants(d)
	var rows: Array = eff["map"]
	h = rows.size()
	w = String(rows[0]).length()
	var legend: Dictionary = d.get("legend", {})
	var pending: Array = []   # legend cells, added once the whole grid is known (wall mounting)
	dev = Devices.new(self)
	for y in h:
		var row: Array = []
		var s: String = rows[y]
		for x in w:
			var c: String = s[x] if x < s.length() else "#"
			var cell := Vector2i(x, y)
			var t := FLOOR
			match c:
				"#": t = WALL
				"~": t = CHASM
				"X": exit_cells.append(cell)
				"1": spawns["A"] = center(cell)
				"2": spawns["B"] = center(cell)
				"3": spawns["C"] = center(cell)
				"4": spawns["D"] = center(cell)
				"K": items.append(_make_item("key", cell))
				"$": items.append(_make_item("loot", cell))
				"c": items.append(_make_item("coin", cell))
				"G": items.append(_make_item("gold", cell))
				"J": items.append(_make_item("gem", cell))
				"C": terminals.append(cell)
				"L":
					var lk := {"cell": cell, "open": false}
					locks.append(lk)
					_lock_at[cell] = lk
				".", " ": pass
				_:
					if legend.has(c):
						if _crew_ok(legend[c]):
							pending.append([cell, legend[c]])
					else:
						push_warning("Unknown map char '%s' at %s" % [c, cell])
			row.append(t)
		grid.append(row)
	_fill_spawns(rows)
	# generator specs ({"kind", "cells", "ch", "params"}): the same entries as map legend chars
	var specs: Array = d.get("devices", []).duplicate()
	for inst in d.get("gen", {}).get("devices", []):     # a dealt job's device specs (levelgen.gd)
		specs.append_array(inst.get("specs", []))
	for spec in specs:
		for pc in Devices.spec_to_legend(spec):
			if _crew_ok(pc[1]):
				pending.append(pc)
	_mount_pending.clear()
	for pc in pending:      # wall parts side by side (a fuse panel) still sit in one wall line
		if String(pc[1].get("type", "")) in MOUNTABLE:
			_mount_pending[pc[0]] = true
	for pc in pending:
		_add_legend(pc[0], pc[1])
	for kp in keypads:
		if not codes.has(kp["code"]):
			var digits: Array = []
			for i in kp["len"]:
				digits.append(h3(level_seed, String(kp["code"]), i) % 10)
			codes[kp["code"]] = digits

	for gd in eff["guards"]:
		if not _crew_ok(gd):
			continue
		var pts: Array = []
		for p in (gd["path"] if gd.has("path") else [gd["post"]]):
			pts.append(center(Vector2i(p[0], p[1])))
		var total := 0.0
		for i in range(1, pts.size()):
			total += (pts[i - 1] as Vector2).distance_to(pts[i])
		var face := DMath.from_angle(deg_to_rad(float(gd.get("face", 90.0))))
		guards.append({
			"pts": pts, "total": total,
			"speed": float(gd.get("speed", 2.0)) * TILE / 60.0,
			"range": float(gd.get("range", 4.0)) * TILE,
			"fov": deg_to_rad(float(gd.get("fov", 70.0))),
			"offset": float(gd.get("offset", 0.0)) * TILE,
			"pos": pts[0], "dir": face, "face": face, "sus": 0.0,
			# F-GUARD (docs/COOP_DESIGN.md): smart guards investigate noises and sightings,
			# posted guards can be chatted up. Plain guards keep the fixed timetable.
			"smart": bool(gd.get("smart", gd.has("post"))),
			"hear": float(gd.get("hear", HEAR_TILES)) * TILE,
			"clock": 0, "state": G_PATROL, "timer": 0, "route": [], "ri": 0, "home": pts[0], "target": pts[0],
			"talk_by": -1, "talked": 0, "bored": false, "radio_t": 0, "saw": false, "last_seen": pts[0], "look0": 0.0,
		})
		guards[-1]["gi"] = guards.size() - 1
		GuardTypes.init(self, guards[-1], gd)   # archetypes: sleepy, hound, chief, drone, watcher (guards/guard_types.gd)

	for cd in eff["cameras"]:
		if not _crew_ok(cd):
			continue
		cams.append({
			"pos": center(Vector2i(cd["cell"][0], cd["cell"][1])),
			"a0": deg_to_rad(float(cd["from"])), "a1": deg_to_rad(float(cd["to"])),
			"period": float(cd.get("period", 4.0)) * 60.0,
			"range": float(cd.get("range", 6.0)) * TILE,
			"fov": deg_to_rad(float(cd.get("fov", 45.0))),
			"ch": int(cd.get("ch", 0)), "angle": 0.0, "on": true, "sus": 0.0,
		})
	dev.finish()              # seeded fuse patterns, the guards' keycards
	sharp = GuardSmarts.sharp_for(d)
	twist = d.get("twist", {})
	if not twist.is_empty():
		Twists.setup(self)
	if gear:
		gear.apply_heat(self)   # progression hook: Heat modifiers
		if gear.crew_has(Gear.C_TIP):
			_hot_tip()
	_build_blocks()
	reset()


func _build_blocks() -> void:
	var bk := PackedByteArray()
	bk.resize(w * h)
	for y in h:
		var row: Array = grid[y]
		for x in w:
			var c := Vector2i(x, y)
			var t: int = row[x]
			var b := 0
			if t != FLOOR:
				b |= BK_NOTFLOOR
			if t == WALL:
				b |= BK_WALL
			if _solid.has(c):
				b |= BK_SOLID
			if _door_at.has(c):
				b |= BK_DOOR
			if _lock_at.has(c):
				b |= BK_LOCK
			bk[y * w + x] = b
	_bk = bk


## Maps without '2'/'3'/'4' get those spawns on a free floor tile ('.') next to
## '1' (B, C) or '2' (D): the first free one in a fixed search order, so every PC agrees.
func _fill_spawns(rows: Array) -> void:
	if not spawns.has("A"):
		spawns["A"] = center(Vector2i(1, 1))
	var order := {"B": ["A", Vector2i(1, 0)], "C": ["A", Vector2i(0, 1)], "D": ["B", Vector2i(0, 1)],
		"E": ["C", Vector2i(0, 1)], "F": ["D", Vector2i(0, 1)]}
	for p in ["B", "C", "D"] + (["E", "F"] if rush else []):
		if spawns.has(p):
			continue
		var from := cell_of(spawns[order[p][0]])
		var used := {}
		for q in spawns:
			used[cell_of(spawns[q])] = true
		var found := from
		var dirs: Array = [order[p][1], Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]
		for r in range(1, 6):
			var hit := false
			for d in dirs + [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
				var c: Vector2i = from + d * r
				if c.y < 0 or c.y >= rows.size() or c.x < 0 or c.x >= String(rows[c.y]).length():
					continue
				if String(rows[c.y])[c.x] == "." and not used.has(c):
					found = c
					hit = true
					break
			if hit:
				break
		spawns[p] = center(found)


## Hot Tip (progression): one extra diamond on the first free floor next to the loot's safe
## (fixed neighbour order: every PC puts it in the same place).
func _hot_tip() -> void:
	for it in items:
		if it["kind"] != "loot":
			continue
		var c := cell_of(it["start"])
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var n: Vector2i = c + d
			if tile_at(n) == FLOOR and not _door_at.has(n) and not _lock_at.has(n) and not _solid.has(n) and not mounted.has(n):
				items.append(_make_item("gem", n))
				return
		return


## Residual Copy (echo-tech): the game lists [seat, kind] for every live player who ended
## the last loop holding a key or keycard; each such item reappears at that seat's spawn.
var residual: Array = []


func _place_residual() -> void:
	items = items.filter(func(it): return not it.get("residual", false))
	if gear == null or gear.echo_id() != "residual_copy":
		return
	for r in residual:
		var c := cell_of(spawns.get(str(r[0]), center(Vector2i(1, 1))))
		var it := _make_item(str(r[1]), c)
		it["residual"] = true
		it["got"] = -1
		items.append(it)


func _make_item(kind: String, cell: Vector2i) -> Dictionary:
	return {"kind": kind, "start": center(cell), "pos": center(cell), "carrier": null,
		"vel": Vector2.ZERO, "fly": 0.0, "fly_total": 1.0, "gone": false, "thrower": null,
		"safe": kind == "loot", "locked": kind == "loot"}


## Is this map part in play for the attempt's crew size? (`"crew": [min, max]`)
func _crew_ok(info: Dictionary) -> bool:
	if not info.has("crew"):
		return true
	var r: Array = info["crew"]
	return crew_size >= int(r[0]) and crew_size <= int(r[1])


## Seeded layout variation (F-SEED, fixed for the attempt): the level's "variants" pick one of
## several vault cells ("vault": [[x, y], ...] moves the $ safe), guard routes ("guards":
## [[guard, ...], ...]) and camera placements ("cameras": [[camera, ...], ...]). Each key is
## picked independently from the seed; forced_variants (tests) overrides it.
func _apply_variants(d: Dictionary) -> Dictionary:
	var eff := {"map": d["map"], "guards": d.get("guards", []), "cameras": d.get("cameras", [])}
	variant = {}
	var vs: Dictionary = d.get("variants", {})
	for key in vs:
		var opts: Array = vs[key]
		var i: int = int(forced_variants.get(key, (h3(level_seed, "layout:" + String(key), 0) >> 8) % opts.size())) % opts.size()
		variant[key] = i
		match String(key):
			"vault":
				var rows: Array = (d["map"] as Array).duplicate()
				for y in rows.size():
					rows[y] = String(rows[y]).replace("$", ".")
				var c: Array = opts[i]
				var r: String = rows[c[1]]
				rows[c[1]] = r.substr(0, c[0]) + "$" + r.substr(c[0] + 1)
				eff["map"] = rows
			"guards", "cameras":
				eff[key] = opts[i]
	return eff


## Pure seeded hash (FNV-1a over seed, id and k): the same on every PC, no RNG state.
static func h3(s: int, id: String, k: int) -> int:
	var hv := 2166136261
	for b in (str(s) + "|" + id + "|" + str(k)).to_utf8_buffer():
		hv = ((hv ^ b) * 16777619) & 0x7fffffff
	return hv


## Counted mechanisms: how many hands for this crew size ({"1": 2, "4": 3} or a plain int).
func hands_for(v) -> int:
	if v is Dictionary:
		return int(v.get(str(crew_size), v.get("2", 2)))
	return int(v)


static func _chs(info: Dictionary) -> Array:
	var c = info.get("ch", 0)
	return (c as Array).map(func(x): return int(x)) if c is Array else [int(c)]


## Channels of a door / laser for this crew size. `"crew_ch": {"3": [1, 3], "4": [1, 3, 4]}`
## (bigger crews: the entry with the largest size <= crew_size) replaces "ch", so the same
## door can need one more plate held for every extra live player.
func chs_for(info: Dictionary) -> Array:
	var best := -1
	var out := _chs(info)
	var cc: Dictionary = info.get("crew_ch", {})
	for k in cc:
		var n := int(k)
		if n <= crew_size and n > best:
			best = n
			var v = cc[k]
			out = (v as Array).map(func(x): return int(x)) if v is Array else [int(v)]
	return out


func _add_legend(cell: Vector2i, info: Dictionary) -> void:
	var chs := chs_for(info)
	var ch: int = chs[0]
	var kind: String = info["type"]
	if info.has("variant"):
		# seeded: the element sits at one of several cells (fixed for the attempt)
		var vs: Array = info["variant"]
		var pick: Array = vs[h3(level_seed, "variant:%s" % kind, cell.x * 100 + cell.y) % vs.size()]
		if Vector2i(pick[0], pick[1]) != cell:
			grid[cell.y][cell.x] = WALL if tile_at(cell + Vector2i(1, 0)) == WALL and tile_at(cell - Vector2i(1, 0)) == WALL \
				or tile_at(cell + Vector2i(0, 1)) == WALL and tile_at(cell - Vector2i(0, 1)) == WALL else FLOOR
			cell = Vector2i(pick[0], pick[1])
			grid[cell.y][cell.x] = FLOOR
	if bool(info.get("latch", false)):
		for c in chs:
			latch_chs[c] = true
	if bool(info.get("secret", false)):
		secrets[cell] = String(info.get("tell", "seam"))
	if kind in MOUNTABLE:
		_mount(cell, kind == "vent")
	if Devices.is_kind(kind):
		dev.add(cell, info, ch)
		return
	match kind:
		"plate":
			plates.append({"cell": cell, "ch": ch})
		"button":
			# "shuttle": switches of one group must be pressed in turn (the same one twice does nothing)
			buttons.append({"cell": cell, "ch": ch, "hold": int(float(info.get("seconds", 2.5)) * 60), "timer": 0,
				"shuttle": int(info.get("shuttle", 0))})
		"lever":
			levers.append({"cell": cell, "ch": ch, "on": false, "spring": bool(info.get("hold", false))})
		"door":
			var dr := {"cell": cell, "ch": ch, "chs": chs, "invert": bool(info.get("invert", false)), "open": false}
			doors.append(dr)
			_door_at[cell] = dr
		"laser":
			# "grid": a gate laser (a full-height mesh): no grapple over it, immune to EMP (gadgets.gd)
			lasers.append({"cell": cell, "ch": ch, "chs": chs, "active": true, "grid": bool(info.get("grid", false))})
		"dualkey":
			dualkeys.append({"cell": cell, "ch": ch, "window": int(float(info.get("window", 0.5)) * 60), "last": -9999})
			latch_chs[ch] = true
		"keypad":
			keypads.append({"cell": cell, "code": String(info.get("code", "code")), "ch": ch, "len": int(info.get("len", 4)),
				"max_strikes": int(info.get("strikes", 2)), "entered": [], "strikes": 0, "solved": false})
			latch_chs[ch] = true
		"monitor", "note":
			infos.append({"cell": cell, "kind": kind, "code": String(info.get("code", "code")), "digits": info.get("digits", [])})
		"wheel_hub":
			var spin := float(info.get("spin_s", 5.0))
			wheels.append({"cell": cell, "ch": ch, "spokes": [], "need": hands_for(info.get("hands", 2)),
				"total": int(spin * 60.0) * 4, "progress": 0, "holders": 0, "done": false})
			_solid[cell] = true
			latch_chs[ch] = true
		"wheel_spoke":
			var best = null
			for wh in wheels:
				if Vector2(wh["cell"]).distance_to(Vector2(cell)) < 1.6:
					best = wh
			if best == null:   # spokes listed before their hub: attach later
				_orphan_spokes.append(cell)
			else:
				best["spokes"].append(cell)
		"vent":
			var sides: Array = mounted.get(cell, [Vector2i(-1, 0)])
			var to: Array = info.get("to", [cell.x + 1, cell.y])
			vents.append({"cell": cell, "front": cell + sides[0], "dir": -sides[0], "to": Vector2i(to[0], to[1]),
				"brace": -9999, "brace_by": null, "uses": 0})
		"ledge":
			# Boost (two-person action): a waist-high wall. Nobody climbs it alone from the low
			# side: one crouches at its foot (hold E, facing it), the other vaults over off their
			# back. From the high side anyone hops down. Blocks people and items, never sight.
			var lt: Array = info.get("to", [cell.x + 1, cell.y])
			var tc := Vector2i(lt[0], lt[1])
			var ld := tc - cell
			_solid[cell] = true
			vents.append({"cell": cell, "front": cell - ld, "dir": ld, "to": tc,
				"brace": -9999, "brace_by": null, "uses": 0, "ledge": true})
		"crawl":
			crawl[cell] = true
		"deadman":
			deadmen.append({"cell": cell, "ch": ch, "grace": int(float(info.get("grace", 0.2)) * 60),
				"armed": false, "last_on": -9999, "tripped": false})
		"talk":
			talks.append({"cell": cell, "guard": int(info.get("guard", 0)), "patience": int(float(info.get("patience", 12.0)) * 60)})
		"crate":
			crates.append({"cell": cell, "start": center(cell), "pos": center(cell), "ca": null, "cb": null,
				"gone": false, "value": int(info.get("value", 0))})
		_:
			push_warning("Unknown legend type %s" % kind)
	if kind == "wheel_hub":
		for sc in _orphan_spokes.duplicate():
			if Vector2(sc).distance_to(Vector2(cell)) < 1.6:
				wheels[-1]["spokes"].append(sc)
				_orphan_spokes.erase(sc)


var _orphan_spokes: Array = []


## A prop set into a wall line (walls on both sides along one axis) becomes part of the
## wall: it blocks people and sight, and is used from the open side(s).
var _mount_pending := {}       # legend cells of wall parts still to be mounted (load time)


func _wallish(c: Vector2i) -> bool:
	return tile_at(c) == WALL or _mount_pending.has(c)


func _mount(cell: Vector2i, force: bool) -> void:
	var sides: Array = []
	var horiz := _wallish(cell + Vector2i(1, 0)) and _wallish(cell - Vector2i(1, 0))
	var vert := _wallish(cell + Vector2i(0, 1)) and _wallish(cell - Vector2i(0, 1))
	if horiz:
		for d in [Vector2i(0, -1), Vector2i(0, 1)]:
			if not _wallish(cell + d):
				sides.append(d)
	elif vert:
		for d in [Vector2i(-1, 0), Vector2i(1, 0)]:
			if not _wallish(cell + d):
				sides.append(d)
	elif force:
		for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
			if tile_at(cell + d) == FLOOR:
				sides.append(d)
				break
	if sides.is_empty():
		return
	mounted[cell] = sides
	grid[cell.y][cell.x] = WALL


func reset() -> void:
	tick = 0
	events.clear()
	sounds.clear()
	coins_taken = 0
	haul = 0
	police_ticks = -1
	theft_alarm = false
	noises.clear()
	reported.clear()
	cuff_left.clear()
	cuff_by.clear()
	rescue_k.clear()
	combos.clear()
	combo_keys.clear()
	ghost_noise.clear()
	_heard_by.clear()
	grace_left = grace_per_loop()
	last_catch = {}
	alarm_src = {}
	spots_forgiven = 0
	shuttle_last.clear()
	for g in guards:
		g["sus"] = 0.0
		g["alert_t"] = 0
		g["clock"] = 0
		g["state"] = G_PATROL
		g["timer"] = 0
		g["route"] = []
		g["ri"] = 0
		g["talk_by"] = -1
		g["talked"] = 0
		g["bored"] = false
		g["radio_t"] = 0
		g["saw"] = false
		g["dir"] = g["face"]
		g["lured_by"] = -1
		g["seen_by"] = -1
		GuardTypes.reset(g)
		GuardSmarts.reset_guard(g)
	GuardSmarts.reset(self)
	scent.clear()
	scent_live.clear()
	for cr in crates:
		cr["pos"] = cr["start"]
		cr["ca"] = null
		cr["cb"] = null
		cr["gone"] = false
	_crate_cells.clear()
	for cr in crates:
		_crate_cells[cell_of(cr["pos"])] = true
	for c in cams:
		c["sus"] = 0.0
		c["alert_t"] = 0
	for b in buttons:
		b["timer"] = 0
	for l in levers:
		l["on"] = false
	for lk in locks:
		lk["open"] = false
	latched.clear()
	for dk in dualkeys:
		dk["last"] = -9999
		dk["by"] = -1
	for kp in keypads:
		kp["entered"] = []
		kp["strikes"] = 0
		kp["solved"] = false
	for wh in wheels:
		wh["progress"] = 0
		wh["holders"] = 0
		wh["done"] = false
	for v in vents:
		v["brace"] = -9999
		v["brace_by"] = null
		v["uses"] = 0
	for dm in deadmen:
		dm["armed"] = false
		dm["last_on"] = -9999
		dm["tripped"] = false
	_actors = []
	for it in items:
		it["pos"] = it["start"]
		it["carrier"] = null
		it["vel"] = Vector2.ZERO
		it["fly"] = 0.0
		it["gone"] = false
		it["thrower"] = null
		it["got"] = -1
		it["locked"] = it["safe"]
	dev.reset()
	if not twist.is_empty():
		Twists.reset(self)
	_place_residual()
	if gear:
		gear.reset(self)        # progression hook
	if rush:
		Rush.reset(self)
	_update_world([])
	GuardSmarts.note_start(self)   # (doors shut now count as evidence once left open)
	for g in guards:
		g["prev"] = g["pos"]
	queue_redraw()


# ---------------------------------------------------------------- queries

static func center(c: Vector2i) -> Vector2:
	return Vector2(c) * TILE + Vector2(TILE, TILE) * 0.5


static func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / TILE), floori(p.y / TILE))


func tile_at(c: Vector2i) -> int:
	if c.x < 0 or c.y < 0 or c.x >= w or c.y >= h:
		return WALL
	return grid[c.y][c.x]


func _closed(c: Vector2i) -> bool:
	if not _bk.is_empty() and c.x >= 0 and c.y >= 0 and c.x < w and c.y < h:
		var b := _bk[c.y * w + c.x]
		if b & BK_SOLID:
			return true
		if b & BK_DOOR and not _door_at[c]["open"]:
			return true
		if b & BK_LOCK and not _lock_at[c]["open"]:
			return true
		return false
	if _solid.has(c):
		return true
	if _door_at.has(c) and not _door_at[c]["open"]:
		return true
	if _lock_at.has(c) and not _lock_at[c]["open"]:
		return true
	return false


func blocks_item(c: Vector2i) -> bool:
	if not _bk.is_empty():
		if c.x < 0 or c.y < 0 or c.x >= w or c.y >= h:
			return true
		var b := _bk[c.y * w + c.x]
		if b & (BK_WALL | BK_SOLID):
			return true
		if b & BK_DOOR and not _door_at[c]["open"]:
			return true
		return b & BK_LOCK != 0 and not _lock_at[c]["open"]
	return tile_at(c) == WALL or _closed(c)


func blocks_sight(c: Vector2i) -> bool:
	if not _bk.is_empty():
		return _sight_bk(c)
	return tile_at(c) == WALL or (_closed(c) and not _solid.has(c)) or _crate_cells.has(c)


## blocks_sight on the flag grid (built): a wall, a shut door or lock that isn't a solid
## prop, or a crate over the cell.
func _sight_bk(c: Vector2i) -> bool:
	if c.x < 0 or c.y < 0 or c.x >= w or c.y >= h:
		return true
	var b := _bk[c.y * w + c.x]
	if b & BK_WALL:
		return true
	if not (b & BK_SOLID):
		if b & BK_DOOR and not _door_at[c]["open"]:
			return true
		if b & BK_LOCK and not _lock_at[c]["open"]:
			return true
	return not _crate_cells.is_empty() and _crate_cells.has(c)


## Actor._move_axis: true if a body's box can sweep from p to p + d without touching
## anything, so every 1 px step of that move is free too. The cells checked cover every
## step's box: on an axis the move doesn't change, exactly the cells blocks_actor checks
## for the box at p (a body sliding along a wall still counts as free); along the move,
## those plus the cells up to 0.05 px past the far end (float rounding of the steps).
func sweep_clear(p: Vector2, d: Vector2) -> bool:
	if _bk.is_empty():
		return false
	var r := Rect2(p - Vector2(Actor.HALF, Actor.HALF), Vector2(Actor.HALF * 2, Actor.HALF * 2))
	var x0 := floori(r.position.x / TILE)
	var x1 := floori((r.end.x - 0.01) / TILE)
	var y0 := floori(r.position.y / TILE)
	var y1 := floori((r.end.y - 0.01) / TILE)
	var q := p + d
	if d.x != 0.0:
		x0 = mini(x0, floori((minf(p.x, q.x) - Actor.HALF - 0.05) / TILE))
		x1 = maxi(x1, floori((maxf(p.x, q.x) + Actor.HALF + 0.05) / TILE))
	if d.y != 0.0:
		y0 = mini(y0, floori((minf(p.y, q.y) - Actor.HALF - 0.05) / TILE))
		y1 = maxi(y1, floori((maxf(p.y, q.y) + Actor.HALF + 0.05) / TILE))
	if x0 < 0 or y0 < 0 or x1 >= w or y1 >= h:
		return false
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var b := _bk[y * w + x]
			if b & (BK_NOTFLOOR | BK_SOLID):
				return false
			if b & BK_DOOR and not _door_at[Vector2i(x, y)]["open"]:
				return false
			if b & BK_LOCK and not _lock_at[Vector2i(x, y)]["open"]:
				return false
	return true


## Actor._nudge: true if no sideways slide can free a body stuck moving along `step` (an
## axis): every candidate box (offset 1..NUDGE px along `perp`, then one step on) is
## blocked. Exact and conservative: each column of cells along `perp` that any candidate
## box could touch has a blocking cell in the rows they all cover, so every candidate
## touches one. False = don't know (check the candidates one by one).
## Corner forgiveness: more in the Rush, where you run through doors with a camera over the shoulder.
func nudge_px() -> int:
	return Actor.NUDGE if not rush else 14


func nudge_hopeless(p: Vector2, step: Vector2, perp: Vector2) -> bool:
	if _bk.is_empty() or (perp.x != 0.0 and perp.y != 0.0):
		return false
	var lo := (p + step) - Vector2(Actor.HALF, Actor.HALF)     # the candidates' extent along the move
	var hi := lo + Vector2(Actor.HALF * 2, Actor.HALF * 2)
	var reach := nudge_px() + Actor.HALF + 0.1
	var along_x := perp.x == 0.0
	var m0 := floori((lo.x if along_x else lo.y) / TILE)
	var m1 := floori(((hi.x if along_x else hi.y) - 0.01) / TILE)
	var pc: float = p.y if along_x else p.x
	var k0 := floori((pc - reach) / TILE)
	var k1 := floori((pc + reach) / TILE)
	for k in range(k0, k1 + 1):
		var col := false
		for m in range(m0, m1 + 1):
			var x := m if along_x else k
			var y := k if along_x else m
			if x < 0 or y < 0 or x >= w or y >= h:
				col = true
				break
			var b := _bk[y * w + x]
			if b & (BK_NOTFLOOR | BK_SOLID) or (b & BK_DOOR and not _door_at[Vector2i(x, y)]["open"]) \
					or (b & BK_LOCK and not _lock_at[Vector2i(x, y)]["open"]):
				col = true
				break
		if not col:
			return false
	return true


## blocks_actor(Actor.rect_at(p)): a body's box centred on p, the same float math, without
## building the Rect2.
func blocks_box(p: Vector2) -> bool:
	var lo := p - Vector2(Actor.HALF, Actor.HALF)
	if _bk.is_empty():
		return blocks_actor(Rect2(lo, Vector2(Actor.HALF * 2, Actor.HALF * 2)))
	var hi := lo + Vector2(Actor.HALF * 2, Actor.HALF * 2)
	var x0 := floori(lo.x / TILE)
	var x1 := floori((hi.x - 0.01) / TILE)
	var y0 := floori(lo.y / TILE)
	var y1 := floori((hi.y - 0.01) / TILE)
	if x0 < 0 or y0 < 0 or x1 >= w or y1 >= h:
		return true
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var b := _bk[y * w + x]
			if b & (BK_NOTFLOOR | BK_SOLID):
				return true
			if b & BK_DOOR and not _door_at[Vector2i(x, y)]["open"]:
				return true
			if b & BK_LOCK and not _lock_at[Vector2i(x, y)]["open"]:
				return true
	return false


func blocks_actor(r: Rect2) -> bool:
	var x0 := floori(r.position.x / TILE)
	var x1 := floori((r.end.x - 0.01) / TILE)
	var y0 := floori(r.position.y / TILE)
	var y1 := floori((r.end.y - 0.01) / TILE)
	if not _bk.is_empty():
		if x0 < 0 or y0 < 0 or x1 >= w or y1 >= h:
			return true          # (off the map is wall)
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				var b := _bk[y * w + x]
				if b & (BK_NOTFLOOR | BK_SOLID):
					return true
				if b & BK_DOOR and not _door_at[Vector2i(x, y)]["open"]:
					return true
				if b & BK_LOCK and not _lock_at[Vector2i(x, y)]["open"]:
					return true
		return false
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var c := Vector2i(x, y)
			if tile_at(c) != FLOOR or _closed(c):
				return true
	return false


func loot_escaped() -> bool:
	if rush:
		return haul >= int(def["target"])
	for it in items:
		if it["kind"] == "loot" and not it["gone"] and it["carrier"] != null:
			if it["carrier"].cell() in exit_cells:
				return true
	return false


## Movement speed multiplier: heavy things slow you down.
func speed_mult(a: Actor) -> float:
	if rush:
		return Rush.speed(a)
	var k := 0.6 if crawl.has(a.cell()) else 1.0
	if crate_of(a) != null:
		return k * CRATE_SPEED
	if a.held == null:
		if gear and gear.has_x(a.player, Gear.X_LIGHT):
			k *= 1.05                    # progression hook: Light Feet
		return k * (gear.speed_k(self, a) if gear else 1.0)   # progression hook: skates, box, goo
	var w := float(ITEMS.get(a.held["kind"], {}).get("weight", 1.0))
	return k * (gear.weight(a, w) if gear else w) * (gear.speed_k(self, a) if gear else 1.0)   # progression hook: Carry Harness


## The crate this actor is carrying (one of its two grips), or null.
func crate_of(a: Actor) -> Variant:
	for cr in crates:
		if cr["ca"] == a or cr["cb"] == a:
			return cr
	return null


## Can this actor sprint? (not while carrying a crate, the money bag or a gold bar)
func can_sprint(a: Actor) -> bool:
	if rush:
		return not RushStatue.holds(self, a)
	if a.held != null and String(a.held["kind"]) in HEAVY:
		return false
	return crate_of(a) == null


## Meter fill per tick for a watcher with range `rng` seeing someone `dist` px away:
## 0.4 s to full at one tile, 1.5 s at the edge of the range (linear in between).
static func sus_fill(dist: float, rng: float) -> float:
	var k := clampf((dist - TILE) / maxf(rng - TILE, 1.0), 0.0, 1.0)
	return 1.0 / (60.0 * lerpf(SUS_NEAR_S, SUS_FAR_S, k))


## Readable detection stage of a guard or camera dict: 0 calm, 1 "?" (meter filling or
## investigating), 2 "!" (just spotted someone). For the HUD and the 3D marks.
static func watch_stage(d: Dictionary) -> int:
	if int(d.get("alert_t", 0)) > 0:
		return 2
	if float(d.get("sus", 0.0)) > 0.0:
		return 1
	if d.has("state") and int(d["state"]) in [G_SUSPICIOUS, G_INVESTIGATE, G_LOOK, GuardSmarts.G_HOLD, GuardSmarts.G_SWEEP, GuardSmarts.G_WARD]:
		return 1
	return 0


## Forgiven spots per loop for this level (Casing / Pro / training: 1). Glass Cannon: none.
func grace_per_loop() -> int:
	if gear and gear.has_mod(Modes.M_GLASS):
		return 0
	return int(def.get("grace", 0))


static func item_name(kind: String) -> String:
	return ITEMS.get(kind, {}).get("name", kind)


## Seconds from the alarm to the police (progression hook: Heat, Police Scanner).
func police_seconds() -> float:
	var s := float(def.get("police_seconds", POLICE_SECONDS))
	return gear.police_seconds(s) if gear else s


func _took(a: Actor, it: Dictionary) -> void:
	if rush:
		if Rush.value(it["kind"]) > 0:
			it["by"] = a.tag
			Rush.alarm(self, a.position)
		return
	if ITEMS.get(it["kind"], {}).get("valuable", false) and police_ticks < 0:
		police_ticks = int(police_seconds() * 60)
		theft_alarm = true
		_alarm_from("theft", it["start"], a.tag)
		events.append("ALARM! %s set off the alarm. Police on the way!" % a.tag)
		sounds.append(["siren", a.position])


## Who (other than a) stands at a security terminal? They can see the safe's
## sweet spots and guide the cracker. Ghosts count too.
func spotter_for(a: Actor) -> Actor:
	if gear and gear.lockdown(self):   # progression hook: Heat 5 lockdown
		return null
	for c in terminals:
		for o in _actors:
			if o != a and not o.cuffed and _near(o, c, 2.5 if gear and gear.has_x(o.player, Gear.X_EAR) else 1.25):   # progression hook: Spotter Earpiece
				return o
	return null


## Nothing is reached through a wall or a shut door: pick-ups, rescues, hand-offs, snatches
## and shoves all need a clear line (a body against one side of a wall used to reach an
## item or a crewmate pressed against the other side).
func _reach(p: Vector2, q: Vector2) -> bool:
	var steps := int(p.distance_to(q) / 4.0) + 1
	for i in range(1, steps):
		if blocks_item(cell_of(p.lerp(q, float(i) / steps))):
			return false
	return true


## Quick Hands (perk): snatch and rescue reach +50%.
func _reach_k(a: Actor) -> float:
	return 1.5 if gear != null and gear.has_x(a.player, Gear.X_QUICK) else 1.0


func _cuffed_near(a: Actor) -> Actor:
	for o in _actors:
		if o != a and o.cuffed and a.position.distance_to(o.position) < RESCUE_R * _reach_k(a) and _reach(a.position, o.position):
			return o
	return null


## Co-op rules for catches (a crew of 2+ this attempt): held in cuffs, freed by a held Use.
## Solo keeps the old rule (cuffed, the police called, one press frees).
func coop_rescue() -> bool:
	return crew_size >= 2


## Ticks left before the guards haul caught actor `a` off (-1: not on the clock).
func cuff_ticks(a: Actor) -> int:
	var i := _actors.find(a)
	return int(cuff_left.get(i, -1)) if i >= 0 else -1


## 0..1: how far a crewmate's held Use has got freeing `a` (0 when nobody is at it).
func rescue_progress(a: Actor) -> float:
	var i := _actors.find(a)
	return clampf(float(rescue_k.get(i, 0)) / RESCUE_TICKS, 0.0, 1.0) if i >= 0 else 0.0


## The first actor (processing order: echoes, then live crew by seat) holding Use within
## reach of cuffed `c`: the one freeing them. Never someone in cuffs or mid-climb.
func _rescuer(c: Actor) -> Actor:
	for o in _actors:
		if o != c and not o.cuffed and o.use_held and o.climb == 0 and o.position.distance_to(c.position) < RESCUE_R * _reach_k(o) \
				and _reach(o.position, c.position):
			return o
	return null


func _free(c: Actor, by: Actor) -> void:
	var i := _actors.find(c)
	c.cuffed = false
	reported.erase(i)
	cuff_left.erase(i)
	cuff_by.erase(i)
	rescue_k.erase(i)
	events.append("%s freed %s!" % [by.tag, c.tag])
	sounds.append(["unlock", c.position])
	_rescue_combo(c, by)


## Freed by an echo: an echo combo (scripts/combos.gd).
func _rescue_combo(freed: Actor, by: Actor) -> void:
	EchoCombos.add(self, "rescue", freed, by, freed.position, "rescue")


## Co-op: a held Use frees a cuffed crewmate (echoes too); the held-in-cuffs clocks run down.
func _update_rescues(actors: Array) -> void:
	if not coop_rescue():
		return
	for i in actors.size():
		var c: Actor = actors[i]
		if not c.cuffed:
			continue
		var by := _rescuer(c)
		if by == null:
			rescue_k.erase(i)
		else:
			var k := int(rescue_k.get(i, 0)) + 1
			rescue_k[i] = k
			if k == 1 or k % 30 == 0:
				sounds.append(["rattle", c.position])     # the bolt cutters on the cuffs
			if k >= RESCUE_TICKS:
				_free(c, by)
				continue
		if cuff_left.has(i):
			cuff_left[i] = int(cuff_left[i]) - 1


## The catch that ends a co-op loop ({} if none): a held-in-cuffs clock ran out, or every
## live player is caught (nobody left to come). Checked after this tick's catches.
func _rescue_lost(actors: Array) -> Dictionary:
	if not coop_rescue() or cuff_left.is_empty():
		return {}
	var lives := 0
	var caught: Actor = null
	var out := {}
	for i in actors.size():
		var a: Actor = actors[i]
		if a.is_ghost:
			continue
		lives += 1
		if a.cuffed:
			caught = a if caught == null or cuff_left.has(i) else caught
			if cuff_left.has(i) and int(cuff_left[i]) <= 0 and out.is_empty():
				out = {"actor": a, "by": String(cuff_by.get(i, "the guard")), "why": "time"}
	if out.is_empty() and lives > 0 and caught != null:
		var all_caught := true
		for a in actors:
			if not a.is_ghost and not a.cuffed:
				all_caught = false
		if all_caught and cuff_left.has(actors.find(caught)):
			out = {"actor": caught, "by": String(cuff_by.get(actors.find(caught), "the guard")), "why": "all"}
	if not out.is_empty():
		events.append("Nobody got to %s in time: the guards took them away" % (out["actor"] as Actor).tag
			if out["why"] == "time" else "The whole crew is in cuffs: the guards took them away")
	return out


## A crewmate (not cuffed) holding something you could snatch. Not if they only got it
## this very tick: two people grabbing the same thing on the same tick must not turn into
## "A grabbed it, B snatched it" in one frame (the first to act keeps it).
func _holder_near(a: Actor) -> Actor:
	for o in _actors:
		if o != a and o.held != null and not o.cuffed and a.position.distance_to(o.position) < 40.0 * _reach_k(a) \
				and int(o.held.get("got", -1)) != tick and _reach(a.position, o.position):
			return o
	return null


func _drop(a: Actor) -> void:
	var it = a.held
	if it == null:
		return
	it["carrier"] = null
	it["pos"] = a.position + Vector2(0, 6)
	if blocks_item(cell_of(it["pos"])):
		it["pos"] = a.position    # pressed against a wall: drop it at your feet, not inside the wall
	a.held = null


## Someone got caught: they're cuffed where they stand, drop what they carry,
## and the police are called (if they weren't already).
func cuff(a: Actor, by: String, at := Vector2.INF, hold := false) -> void:
	last_catch = {"cause": catch_cause(by), "by": by, "pos": a.position, "at": a.position if at == Vector2.INF else at,
		"tick": tick, "tag": a.tag, "ghost": a.is_ghost}
	a.cuffed = true
	a.push = Vector2.ZERO
	if by == "a laser":   # zapped back out of the beam, so you can be freed safely
		var back := a.prev_position - a.position
		a.push = (back.normalized() if back.length() > 0.01 else -a.facing) * 4.0
	var had = a.held
	_drop(a)
	var i := _actors.find(a)
	rescue_k.erase(i)
	if hold and i >= 0:
		# co-op: held where they stand, quietly; a crewmate has CUFF_HOLD_S to come and free them
		cuff_left[i] = int(CUFF_HOLD_S * 60)
		cuff_by[i] = by
		reported[i] = true       # (the guard holding them doesn't radio it in while the clock runs)
		last_catch["held"] = true
		events.append("%s got cuffed by %s!%s Hold [use] next to them within %d s to free them" % [a.tag, by,
			(" (dropped the %s)" % item_name(had["kind"])) if had != null else "", int(CUFF_HOLD_S)])
		sounds.append(["alarm", a.position])
		if gear:
			gear.damp(a)          # (Glass Cannon / Ghost: still one cuff and it's over)
		return
	# (solo with no echo yet: nobody can come, so don't tell them to "free them")
	var alone := _actors.size() <= 1
	events.append("%s got cuffed by %s!%s %s" % [a.tag, by,
		(" (dropped the %s)" % item_name(had["kind"])) if had != null else "",
		"Nobody can free you this loop: end it and try again" if alone else "Free them: [use] next to them"])
	sounds.append(["alarm", a.position])
	if gear and gear.damp(a):   # progression hook: Paradox Damper
		events.append("Paradox Damper: %s's cuffs stayed quiet" % a.tag)
	elif police_ticks < 0:
		police_ticks = int(police_seconds() * 60)
		_alarm_from(last_catch["cause"], last_catch["at"], a.tag)
		events.append("ALARM! Police on the way!")
		sounds.append(["siren", a.position])


## Cause kind of a catch for the fail card: "laser", "camera", "guard" (any archetype), "police"...
static func catch_cause(by: String) -> String:
	if by == "a laser":
		return "laser"
	if by == "a camera":
		return "camera"
	if by == "police":
		return "police"
	return "guard"


func _alarm_from(cause: String, pos: Vector2, tag: String) -> void:
	if alarm_src.is_empty():
		alarm_src = {"cause": cause, "pos": pos, "tick": tick, "tag": tag}


## Thermal Drill (progression): holding E at a locked safe for 12 s opens it with no
## lock-pick. Loud: every second it is a noise guards hear. Let go and it starts over.
func _update_drills(actors: Array) -> void:
	if rush:
		return      # (the Rush counts its own holds at a safe in drill_t)
	for a in actors:
		if not gear.has_x(a.player, Gear.X_DRILL) or a.cuffed or not a.use_held or a.held != null:
			a.drill_t = 0
			continue
		var it = locked_safe_near(a)
		if it == null:
			a.drill_t = 0
			continue
		a.drill_t += 1
		if a.drill_t % 60 == 0:
			noises.append(it["pos"])
			sounds.append(["rattle", it["pos"]])
		if a.drill_t >= Gear.DRILL_TICKS:
			a.drill_t = 0
			it["locked"] = false
			events.append("%s drilled the safe open!" % a.tag)
			sounds.append(["unlock", a.position])


func locked_safe_near(a: Actor) -> Variant:
	for it in items:
		if it["locked"] and not it["gone"] and not (rush and not Rush.free_for(self, a, it)) and a.position.distance_to(it["pos"]) < 44.0 and _reach(a.position, it["pos"]):
			return it
	return null


## Called when the lock-picking puzzle is solved (input bit CRACK).
func crack(a: Actor) -> String:
	if a.cuffed:
		return ""
	var it = locked_safe_near(a)
	if it == null:
		return ""
	it["locked"] = false
	events.append("%s cracked the safe!" % a.tag)
	sounds.append(["unlock", a.position])
	return "crack"


func take_events() -> Array:
	var e := events.duplicate()
	events.clear()
	return e


# ---------------------------------------------------------------- actions

## The shut timed door whose inside `a` stands at (index in doors, -1: none). A door on a timer has
## a push bar on the side its buttons can't be reached from: the way out never depends on them.
func push_bar(a: Actor) -> int:
	for i in doors.size():
		var d: Dictionary = doors[i]
		if d["open"] or d.get("invert", false) or not _near(a, d["cell"], 1.5) or d["chs"].size() != 1:
			continue
		var mine: Array = buttons.filter(func(b): return b["ch"] in d["chs"] and int(b["shuttle"]) != 0)
		if not mine.is_empty() and _inside_of(d["cell"], cell_of(a.position), mine):
			return i
	return -1


## No button of `mine` stands on this side of the door (every other door counts as open). Cached:
## the map never changes.
func _inside_of(door: Vector2i, from: Vector2i, mine: Array) -> bool:
	var side := from - door
	if side.x != 0 and side.y != 0 or side == Vector2i.ZERO:
		return false                # straight in front of it only
	var key := "bar_%d_%d_%d_%d" % [door.x, door.y, signi(side.x) + 1, signi(side.y) + 1]
	if not has_meta(key):
		var seen := {door: true, from: true}
		var q: Array = [from]
		var i := 0
		while i < q.size():
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = q[i] + d
				if not seen.has(n):
					seen[n] = true
					if tile_at(n) == FLOOR:
						q.append(n)
			i += 1
		set_meta(key, not mine.any(func(b): return seen.has(b["cell"])))
	return get_meta(key)


func _near(a: Actor, c: Vector2i, tiles: float) -> bool:
	return a.position.distance_to(center(c)) <= tiles * TILE


## E key: free a cuffed crewmate > unlock > button > lever > key console > vent >
## holds (wheel spoke, spring lever, brace) > give > drop > pick up > snatch.
## Returns a short verb for the ghost timeline ("" if nothing happened).
func interact(a: Actor) -> String:
	if rush:
		var b := RushHeist.use_bin(self, a)
		if b != "":
			return b
	if a.cop or a.cuffed or a.tablet or a.climb > 0:
		return ""
	var held = a.held
	var friend := _cuffed_near(a)
	if friend != null:
		if coop_rescue():
			return "rescue"        # co-op: freeing takes a held Use (_update_rescues); the press starts it
		friend.cuffed = false
		reported.erase(_actors.find(friend))
		events.append("%s freed %s!" % [a.tag, friend.tag])
		sounds.append(["unlock", a.position])
		_rescue_combo(friend, a)
		return "rescue"
	if held != null and held["kind"] == "key":
		for lk in locks:
			if not lk["open"] and _near(a, lk["cell"], 1.6):
				lk["open"] = true
				lk["used"] = true         # (unlocked: [use] shuts it and opens it again, no key)
				held["gone"] = true
				held["carrier"] = null
				a.held = null
				events.append("%s unlocked the door" % a.tag)
				sounds.append(["unlock", center(lk["cell"])])
				return "unlock"
	for bi in buttons.size():
		var b: Dictionary = buttons[bi]
		if _near(a, b["cell"], 1.2):
			var sg: int = b["shuttle"]
			if sg != 0:
				if int(shuttle_last.get(sg, -1)) == bi:
					sounds.append(["rattle", center(b["cell"])])   # the other switch is next
					events.append("%s pressed the same button twice: the other one is next" % a.tag)
					return ""
				shuttle_last[sg] = bi
			b["timer"] = b["hold"]
			events.append("%s pressed the %s" % [a.tag, "button, the other one is next" if sg != 0 else "button"])
			sounds.append(["button", a.position])
			return "button"
	var bar := push_bar(a)
	if bar >= 0:
		for b in buttons:
			if b["ch"] in doors[bar]["chs"]:
				b["timer"] = b["hold"]
		events.append("%s pushed the door open from the inside" % a.tag)
		sounds.append(["button", a.position])
		return "push"
	for l in levers:
		if _near(a, l["cell"], 1.2):
			if l["spring"]:
				return "hold"       # a spring lever only stays down while E is held
			l["on"] = not l["on"]
			var works := VaultEntry.controls(self, l["ch"])
			events.append("%s flipped the lever %s%s" % [a.tag, "ON" if l["on"] else "OFF", ": it works " + works if works != "" else ""])
			sounds.append(["lever", a.position])
			return "lever"
	for dk in dualkeys:
		if _near(a, dk["cell"], 1.2):
			if tick - int(dk["last"]) > 180 and not latched.has(dk["ch"]):
				var mates := dualkeys.filter(func(o): return o["ch"] == dk["ch"] and o != dk)
				if not mates.is_empty() and not mates.any(func(o): return tick - int(o["last"]) <= int(dk["window"])):
					events.append("%s turned one key: the other must turn at the same moment" % a.tag)
			dk["last"] = tick
			dk["by"] = _actors.find(a)
			sounds.append(["keyturn", center(dk["cell"])])
			return "key turn"
	var dn := GuardSmarts.door_near(self, a)
	if not dn.is_empty():
		return GuardSmarts.toggle_door(self, a, dn)
	for kp in keypads:
		if _near(a, kp["cell"], 1.4):
			return "keypad"        # digits come in through the DIGIT input bits
	var dv := dev.interact(a)
	if dv != "":
		return dv
	for v in vents:
		var ledge: bool = v.get("ledge", false)
		if ledge and _hop_down_ok(a, v):
			a.climb = CLIMB_TICKS
			a.climb_len = CLIMB_TICKS      # (an arc over the wall, back down to the floor)
			a.climb_from = a.position
			a.climb_to = center(v["front"])
			a.vel = Vector2.ZERO
			events.append("%s hopped down off the ledge" % a.tag)
			sounds.append(["climb", a.position])
			return "hop down"
		var to_front: Vector2 = center(v["front"]) - a.position
		if to_front.length() > 1.4 * TILE:
			continue
		if v["brace"] >= tick - 1 and v["brace_by"] != a:
			if held != null and not held["kind"] in LIGHT_ITEMS:
				sounds.append(["drop", a.position])
				return ""              # too bulky to squeeze through (or to vault with)
			a.climb = CLIMB_TICKS
			a.climb_from = a.position
			a.climb_to = center(v["to"])
			if ledge:
				a.climb_len = CLIMB_TICKS
			a.vel = Vector2.ZERO
			v["uses"] += 1
			var booster: Actor = v["brace_by"]
			if ledge:
				events.append("%s vaulted over the ledge, boosted by %s" % [a.tag, booster.tag])
			else:
				events.append("%s climbed into the vent" % a.tag)
			sounds.append(["climb", a.position])
			_boost_combo(a, booster)
			return "vault" if ledge else "climb"
		if _bracing(a, v):
			return "boost" if ledge else "brace"
	if _on_spoke(a) != null:
		return "hold"
	if _talk_spot(a) != null:
		return "small talk"     # held: the guard turns to chat while E stays down
	if held == null and _crate_near(a) != null:
		return "grip"           # held: two grips on opposite sides lift the crate
	if held != null:
		var r := _give_target(a)
		if r != null:
			held["carrier"] = r
			held["got"] = tick
			r.held = held
			a.held = null
			events.append("%s handed the %s to %s" % [a.tag, item_name(held["kind"]), r.tag])
			sounds.append(["give", a.position])
			EchoCombos.add(self, "handoff", r, a, r.position, String(held["kind"]))
			return "give"
		held["carrier"] = null
		held["pos"] = a.position
		a.held = null
		events.append("%s dropped the %s" % [a.tag, item_name(held["kind"])])
		sounds.append(["drop", a.position])
		return "drop"
	var best = _item_near(a)
	if rush and best != null and not RushHeist.prompt(self, a).is_empty():      # (at the drill: Use works the drill)
		return "hold"
	if rush and best != null and locked_safe_near(a) != null:      # (the prompt says "crack the safe": Use does that, not the bar beside it)
		return "hold"
	if best != null:
		best["carrier"] = a
		best["fly"] = 0.0
		best["got"] = tick
		a.held = best
		events.append("%s grabbed the %s" % [a.tag, item_name(best["kind"])])
		sounds.append(["grab", a.position])
		_took(a, best)
		return "grab"
	var victim := _holder_near(a)
	if victim != null:
		var it = victim.held
		victim.held = null
		it["carrier"] = a
		it["got"] = tick
		a.held = it
		events.append("%s snatched the %s from %s!" % [a.tag, item_name(it["kind"]), victim.tag])
		sounds.append(["catch", a.position])
		_took(a, it)
		return "snatch"
	for lk in locks:
		if not lk["open"] and _near(a, lk["cell"], 1.6):
			sounds.append(["rattle", center(lk["cell"])])   # locked: it rattles
	return ""


func _item_near(a: Actor) -> Variant:
	var best = null
	var best_d := 44.0
	for it in items:
		if it["gone"] or it["carrier"] != null or it["kind"] == "coin" or (rush and (it["kind"] == "gem" or not Rush.free_for(self, a, it))) or it["locked"] or int(it.get("guard", -1)) >= 0:
			continue
		var dd: float = a.position.distance_to(it["pos"])
		if rush and dd < 44.0 and dd > 6.0:      # (among several: the one you look at, not the one nearest your feet)
			dd *= 1.0 - 0.55 * maxf(0.0, ((it["pos"] as Vector2) - a.position).normalized().dot(a.facing))
		if dd < best_d and _reach(a.position, it["pos"]):
			best_d = dd
			best = it
	return best


## Empty-handed, un-cuffed crewmate (live or ghost) right in front of you.
func _give_target(a: Actor) -> Actor:
	if rush:
		return null      # (echoes have their own loot to carry)
	var best: Actor = null
	var best_d := 40.0
	for o in _actors:
		if o == a or o.cuffed or o.held != null or o.climb > 0:
			continue
		var to: Vector2 = o.position - a.position
		var d := to.length()
		if d < best_d and (d < 6.0 or to.normalized().dot(a.facing) > 0.5) and _reach(a.position, o.position):
			best_d = d
			best = o
	return best


func _bracing(a: Actor, v: Dictionary) -> bool:
	return a.position.distance_to(center(v["front"])) <= 0.8 * TILE and a.facing.dot(Vector2(v["dir"])) > 0.7


## On top of a ledge, right by it and facing it: hop down to the low side (no help needed).
func _hop_down_ok(a: Actor, v: Dictionary) -> bool:
	return a.position.distance_to(center(v["to"])) <= 1.2 * TILE and a.facing.dot(-Vector2(v["dir"])) > 0.5


## A leg-up / boost off an echo's back is an echo combo (scripts/combos.gd).
func _boost_combo(climber: Actor, booster: Actor) -> void:
	EchoCombos.add(self, "boost", climber, booster, climber.position, "boost")


func _on_spoke(a: Actor) -> Variant:
	var c := a.cell()
	for wh in wheels:
		if not wh["done"] and c in wh["spokes"]:
			return wh
	return null


## Keypad digit (input bits 23-26). Order-independent: one shared entry buffer per keypad.
func keypad_input(a: Actor, d: int) -> String:
	if a.cuffed or a.tablet:
		return ""
	for kp in keypads:
		if not _near(a, kp["cell"], 1.4) or kp["solved"]:
			continue
		if d == Actor.DIGIT_CLEAR:
			kp["entered"] = []
			sounds.append(["beep", center(kp["cell"])])
			return ""
		kp["entered"].append(d)
		sounds.append(["beep", center(kp["cell"])])
		if kp["entered"].size() < kp["len"]:
			return ""
		var ok: bool = kp["entered"] == codes[kp["code"]]
		kp["entered"] = []
		if ok:
			kp["solved"] = true
			latched[kp["ch"]] = true
			events.append("%s entered the right code" % a.tag)
			sounds.append(["code_ok", center(kp["cell"])])
			return "code"
		kp["strikes"] += 1
		sounds.append(["code_bad", center(kp["cell"])])
		if kp["strikes"] >= kp["max_strikes"]:
			kp["strikes"] = 0
			_call_police(a.position, "%s entered a wrong code twice." % a.tag)
		else:
			events.append("%s entered a wrong code" % a.tag)
		return "wrong code"
	return ""


func _call_police(pos: Vector2, why: String) -> void:
	_alarm_from("device", pos, "")
	events.append("ALARM! " + why + " Police on the way!")
	sounds.append(["alarm", pos])
	if police_ticks < 0:
		police_ticks = int(police_seconds() * 60)    # (Heat and the Police Scanner apply to every alarm)
		sounds.append(["siren", pos])


## What pressing (or holding) E would do right now, for the on-screen prompt.
## Mirrors interact(): {"verb", "icon", "pos", "cell"} or {}. "icon" is one of
## hand, key, gear, lock, keypad, climb, give, free, safe.
func interact_info(a: Actor) -> Dictionary:
	if rush and a.bin >= 0:
		return {"verb": "climb out of the bin", "icon": "hand", "pos": a.position, "touch": "Out"}
	if a.cop or a.cuffed or a.climb > 0:
		return {}
	var held = a.held
	var friend := _cuffed_near(a)
	if friend != null:
		if coop_rescue():
			return {"verb": "free " + friend.tag + " (hold)", "icon": "free", "pos": friend.position, "hold": true, "touch": "Free"}
		return {"verb": "free " + friend.tag, "icon": "free", "pos": friend.position, "touch": "Free"}
	if held != null and held["kind"] == "key":
		for lk in locks:
			if not lk["open"] and _near(a, lk["cell"], 1.6):
				return {"verb": "unlock the door", "icon": "key", "pos": center(lk["cell"]), "cell": lk["cell"]}
	for b in buttons:
		if _near(a, b["cell"], 1.2):
			return {"verb": "press the button", "icon": "hand", "pos": center(b["cell"]), "cell": b["cell"]}
	if push_bar(a) >= 0:
		return {"verb": "push the door open", "icon": "hand", "pos": center(doors[push_bar(a)]["cell"]), "cell": doors[push_bar(a)]["cell"], "touch": "Push"}
	for l in levers:
		if _near(a, l["cell"], 1.2):
			if l["spring"]:
				return {"verb": "hold the lever down", "icon": "hold", "pos": center(l["cell"]), "cell": l["cell"], "hold": true}
			return {"verb": "flip the lever " + ("OFF" if l["on"] else "ON"), "icon": "gear", "pos": center(l["cell"]), "cell": l["cell"]}
	for dk in dualkeys:
		if _near(a, dk["cell"], 1.2):
			return {"verb": "turn the key", "icon": "key", "pos": center(dk["cell"]), "cell": dk["cell"], "touch": "Turn"}
	var dn := GuardSmarts.door_near(self, a)
	if not dn.is_empty():
		return {"verb": "close the door" if dn["open"] else "open the door", "icon": "hand", "pos": center(dn["d"]["cell"]),
			"cell": dn["d"]["cell"], "touch": "Close" if dn["open"] else "Open"}
	for kp in keypads:
		if _near(a, kp["cell"], 1.4):
			return {"verb": "use the keypad", "icon": "keypad", "pos": center(kp["cell"]), "cell": kp["cell"]}
	var di := dev.info(a)
	if not di.is_empty():
		return di
	for v in vents:
		var ledge: bool = v.get("ledge", false)
		if ledge and _hop_down_ok(a, v):
			return {"verb": "hop down", "icon": "climb", "pos": center(v["cell"]), "cell": v["cell"], "touch": "Hop"}
		if (center(v["front"]) - a.position).length() > 1.4 * TILE:
			continue
		if v["brace"] >= tick - 1 and v["brace_by"] != a:
			if ledge:
				return {"verb": "vault over, boosted by %s" % (v["brace_by"] as Actor).tag, "icon": "climb", "pos": center(v["cell"]),
					"cell": v["cell"], "touch": "Vault"}
			return {"verb": "climb into the vent", "icon": "climb", "pos": center(v["cell"]), "cell": v["cell"], "touch": "Climb"}
		if _bracing(a, v):
			if ledge:
				return {"verb": "crouch for a boost (hold)", "icon": "boost", "pos": center(v["cell"]), "cell": v["cell"], "hold": true,
					"touch": "Boost"}
			return {"verb": "brace for a leg-up (hold)", "icon": "hold", "pos": center(v["cell"]), "cell": v["cell"], "hold": true,
				"touch": "Brace"}
	var wh = _on_spoke(a)
	if wh != null:
		return {"verb": "push the wheel (hold)", "icon": "hold", "pos": center(wh["cell"]), "cell": wh["cell"], "hold": true}
	var tk = _talk_spot(a)
	if tk != null:
		return {"verb": "chat up the guard (hold)", "icon": "talk", "pos": center(tk["cell"]), "cell": tk["cell"], "hold": true}
	var cr = _crate_near(a) if held == null else null
	if cr != null:
		return {"verb": "grip the crate (hold, needs two)", "icon": "hold", "pos": cr["pos"], "hold": true, "touch": "Lift"}
	if held != null:
		var r := _give_target(a)
		if r != null:
			return {"verb": "give the %s to %s" % [item_name(held["kind"]), r.tag], "icon": "give", "pos": r.position, "touch": "Pass"}
		return {"verb": "drop the " + item_name(held["kind"]), "icon": "drop", "pos": a.position + a.facing * 20.0, "touch": "Drop"}
	var bn := RushHeist.bin_near(self, a) if rush and not a.cop and held == null and _item_near(a) == null else -1
	if bn >= 0 and not _actors.any(func(o): return o.bin == bn):
		return {"verb": "hide in the bin", "icon": "hand", "pos": RushHeist.bin_at(self, bn), "touch": "Hide"}
	var sf = locked_safe_near(a)
	if sf != null and rush:
		return {"verb": "crack the safe open", "icon": "safe", "pos": sf["pos"], "hold": true}
	if sf != null:
		return {"verb": "crack the safe", "icon": "safe", "pos": sf["pos"]}
	if rush and (not RushHeist.prompt(self, a).is_empty() or RushStatue.near(self, a)):
		return {}      # (one prompt at a time: RushUi draws the drill's)
	var it = _item_near(a)
	if it != null:
		var wt: float = ITEMS.get(it["kind"], {}).get("weight", 1.0)
		return {"verb": "grab the " + item_name(it["kind"]) + (" (heavy)" if wt < 0.7 else ""), "icon": "hand", "pos": it["pos"]}
	var victim := _holder_near(a)
	if victim != null:
		return {"verb": "snatch the %s from %s" % [item_name(victim.held["kind"]), victim.tag], "icon": "hand", "pos": victim.position}
	return {}


## Read-only, for the HUD: while `a` is working a device that needs more people at once
## (the vault wheel, the crate, the dual keys) and it isn't moving, how many are on it
## and how many it needs. Vector2i.ZERO when that doesn't apply. Never changes the sim.
func coop_need(a: Actor, actors: Array) -> Vector2i:
	if a == null or a.cuffed or a.climb > 0:
		return Vector2i.ZERO
	if a.use_held:
		var wh = _on_spoke(a)
		if wh != null and int(wh["holders"]) < int(wh["need"]):
			return Vector2i(int(wh["holders"]), int(wh["need"]))
		var cr = _crate_near(a) if a.held == null and crate_of(a) == null else null
		if cr != null:
			var n := 0
			for b in actors:
				if b.use_held and not b.cuffed and b.held == null and b.position.distance_to(cr["pos"]) <= GRIP_R:
					n += 1
			return Vector2i(mini(n, 1), 2)
	for dk in dualkeys:
		if latched.has(dk["ch"]) or not _near(a, dk["cell"], 1.2) or tick - int(dk["last"]) > 60:
			continue
		var n := 0
		var total := 0
		for other in dualkeys:
			if other["ch"] == dk["ch"]:
				total += 1
				if tick - int(other["last"]) <= int(other["window"]):
					n += 1
		return Vector2i(maxi(n, 1), total)
	return dev.coop_need(a, actors)


## What pressing E would do right now (text). Mirrors interact().
func interact_preview(a: Actor) -> String:
	return String(interact_info(a).get("verb", ""))


## The throw's speed (px per tick) and range (px) for `a` (Pitching Arm Brace: x1.35).
func _throw_arm(a: Actor) -> float:
	return 1.35 if gear != null and gear.has_x(a.player, Gear.X_BRACE) else 1.0   # progression hook: Pitching Arm Brace


## Read only, for the aim arc: where a throw from `a` right now would fly, tick by tick, the
## same steps _update_item takes (a wall stops it; no chasm glide). {"pts": every tick's
## position, "land": where it comes down, "catch": the first crewmate or echo it would fly
## into (null if none), "total": its full range}.
func throw_path(a: Actor) -> Dictionary:
	var arm := _throw_arm(a)
	var v := a.facing.normalized() * 7.0 * arm
	var p := a.position
	var fly := TILE * 6.0 * arm
	var pts: Array = [p]
	var catcher: Actor = null
	for n in 64:
		if fly <= 0.0:
			break
		var np := p + v
		if blocks_item(cell_of(np)):
			break
		p = np
		fly -= v.length()
		pts.append(p)
		if catcher == null:
			for o in _actors:
				if o != a and o.held == null and not o.cuffed and o.climb == 0 and o.position.distance_to(p) < 16.0:
					catcher = o
					break
		if catcher != null:
			break
	return {"pts": pts, "land": p, "catch": catcher, "total": TILE * 6.0 * arm}


## F key: throw what you hold, or with empty hands, shove whoever is in front of you.
func throw(a: Actor) -> String:
	if a.cuffed or a.climb > 0:     # (hauled up into a vent: hands on the ledge)
		return ""
	var it = a.held
	if rush and (it == null or it["kind"] == "key" and Rush.can_shove(self, a)):      # (a key in hand: the guard in your face comes first)
		return Rush.act(self, a)
	if it == null:
		return shove(a)
	it["carrier"] = null
	it["pos"] = a.position
	var arm := _throw_arm(a)
	it["vel"] = a.facing.normalized() * 7.0 * arm
	it["fly"] = TILE * 6.0 * arm
	it["fly_total"] = TILE * 6.0 * arm
	it["thrower"] = a
	a.held = null
	events.append("%s threw the %s" % [a.tag, item_name(it["kind"])])
	sounds.append(["throw", a.position])
	return "throw"


func shove(a: Actor) -> String:
	if a.shove_cd > 0:
		return ""
	var best: Actor = null
	var best_d := 44.0
	for o in _actors:
		if o == a or o.cuffed or o.climb > 0:   # mid-climb you can't be knocked out of the vent
			continue
		var to: Vector2 = o.position - a.position
		var d := to.length()
		if d < best_d and (d < 8.0 or to.normalized().dot(a.facing) > 0.45) and _reach(a.position, o.position):
			best_d = d
			best = o
	var pads: bool = gear != null and gear.has_x(a.player, Gear.X_PADS)   # progression hook: Shoulder Pads
	a.shove_cd = 27 if pads else 45
	if best == null:
		return ""
	var dir: Vector2 = (best.position - a.position)
	dir = a.facing if dir.length() < 1.0 else dir.normalized()
	best.push = dir * (6.5 if pads else 5.0)
	var had = best.held
	_drop(best)
	events.append("%s shoved %s!%s" % [a.tag, best.tag, (" %s dropped the %s" % [best.tag, item_name(had["kind"])]) if had != null else ""])
	sounds.append(["shove", best.position])
	return "shove"


# ---------------------------------------------------------------- simulation

## Advance one tick. Returns {} or {"actor": Actor, "by": String} if someone was seen.
## Getting caught cuffs you (see cuff()); the heist only fails when the police
## arrive. Returns {} or {"actor": null, "by": "police"}.
func step(actors: Array) -> Dictionary:
	if rush:
		Rush.step(self, actors)
		return {}
	_actors = actors
	_update_world(actors)
	_update_rescues(actors)
	var free_ones := actors.filter(func(a): return not a.cuffed)
	var seen := _detect(free_ones)
	if not seen.is_empty():
		# co-op: a live player is held in cuffs on the clock (a crewmate can free them); solo and
		# echoes: the old rule (cuffed, the police called)
		cuff(seen["actor"], seen["by"], seen.get("at", Vector2.INF), coop_rescue() and not (seen["actor"] as Actor).is_ghost)
		if seen.has("type"):
			last_catch["type"] = seen["type"]
		if seen.get("whisker", false):
			last_catch["whisker"] = true
			if String(alarm_src.get("tag", "")) == (seen["actor"] as Actor).tag:
				alarm_src["whisker"] = true     # (the police it called: the fail card still tells the cat's lesson)
		if seen.has("guard"):
			# the guard who cuffed you radios it in himself (that is the alarm cuff() raised)
			reported[actors.find(seen["actor"])] = true
			seen["guard"]["radio_t"] = RADIO_TICKS
			if coop_rescue() and not (seen["actor"] as Actor).is_ghost:
				GuardSmarts.ward(self, seen["guard"], actors.find(seen["actor"]), actors)   # he stands over them
			GuardSmarts.call_team(self, seen["guard"], (seen["actor"] as Actor).position)
		seen = {}
	var lost := _rescue_lost(actors)
	_spot_cuffed(actors)
	for g in guards:
		if g["state"] == G_PATROL and not (g["smart"] and g["radio_t"] > 0) and GuardTypes.clock_runs(self, g):
			g["clock"] += 1          # F-GUARD: the timetable only runs while he patrols (and is awake)
	if gear:
		gear.step(self)         # progression hook
	if police_ticks > 0:
		police_ticks -= 1
		if police_ticks == 0:
			seen = {"actor": null, "by": "police"}
			last_catch = {"cause": "police", "by": "police", "pos": alarm_src.get("pos", Vector2.ZERO),
				"at": alarm_src.get("pos", Vector2.ZERO), "tick": tick, "tag": alarm_src.get("tag", ""),
				"alarm": alarm_src.get("cause", ""), "alarm_tick": int(alarm_src.get("tick", -1)), "whisker": bool(alarm_src.get("whisker", false))}
	if seen.is_empty() and not lost.is_empty():
		seen = lost              # co-op: nobody came in time (or nobody was left): the loop is lost
		last_catch["held_out"] = String(lost["why"])
	tick += 1
	return seen


func _update_world(actors: Array) -> void:
	channels.clear()
	var heard := noises.duplicate()   # last tick's noises (crates dropped, items landing)
	noises.clear()
	_heard_by = ghost_noise.duplicate()
	ghost_noise.clear()
	for p in plates:
		for a in actors:
			if a.cell() == p["cell"]:
				channels[p["ch"]] = true
	for b in buttons:
		if b["timer"] > 0:
			channels[b["ch"]] = true
			b["timer"] -= 1
	for l in levers:
		if l["spring"]:
			l["on"] = false
			for a in actors:
				if a.use_held and _near(a, l["cell"], 1.2):
					l["on"] = true
		if l["on"]:
			channels[l["ch"]] = true
	GuardTypes.world(self, actors)   # scent trails for hounds
	dev.update(actors)
	_update_coop(actors)
	_update_talks(actors)
	_update_crates(actors)
	if not twist.is_empty():
		Twists.channels(self, actors)   # the bonus room's door
	for dr in doors:
		var want: bool = true
		for c in dr["chs"]:
			if not channels.get(c, false):
				want = false
		want = want != dr["invert"]
		if dr.get("shut", false):     # pulled shut by hand (guards/guard_smarts.gd), until pushed open again
			want = false
		if not want and dr["open"]:
			for a in actors:  # never close a door on someone
				if a.overlaps_cell(dr["cell"]):
					want = true
			for cr in crates:  # ...or on a crate two people are carrying through it
				if not cr["gone"] and cr["ca"] != null and cell_of(cr["pos"]) == dr["cell"]:
					want = true
		if dr.get("wedged", false):   # progression hook: Door Wedge
			want = true
		if want != dr["open"] and tick > 0:
			sounds.append(["door", center(dr["cell"])])
		dr["open"] = want
	for lz in lasers:
		var off := true            # a laser is off only while ALL its channels are on
		for c in lz["chs"]:
			if not channels.get(c, false):
				off = false
		lz["active"] = not off
	for g in guards:
		_hear(g, heard, actors)
		_update_guard(g, actors)
	for c in cams:
		var k := 0.5 - 0.5 * DMath.cos(TAU * tick / float(c["period"]))
		c["angle"] = lerpf(c["a0"], c["a1"], k)
		c["on"] = not (c["ch"] != 0 and channels.get(c["ch"], false))
	if not twist.is_empty():
		Twists.world(self)      # power cut (lasers, cameras, guards' sight), the moving safe
	if gear:
		gear.world(self)        # progression hook: EMP puck, sticky goo
	for it in items:
		_update_item(it, actors)
	dev.move_items()          # mail belts carry loose items
	if gear:
		_update_drills(actors)
	_settle_props()
	EchoCombos.update(self, actors)    # moves about where people are: plate held for you, slip past


## Nothing rests inside a wall or a shut door: an item or crate left in a doorway that just
## closed (or knocked into a wall) slides out to the nearest open neighbouring tile. Pure
## function of positions and the grid, with a fixed neighbour order: deterministic.


func _settle_props() -> void:
	for it in items:
		if not it["gone"] and it["carrier"] == null and blocks_item(cell_of(it["pos"])) and not dev.belts.has(cell_of(it["pos"])):
			it["pos"] = _settled(it["pos"])
			it["fly"] = 0.0
	for cr in crates:
		if not cr["gone"] and cr["ca"] == null and blocks_item(cell_of(cr["pos"])):
			cr["pos"] = _settled(cr["pos"])


func _settled(p: Vector2) -> Vector2:
	var c := cell_of(p)
	var best := p
	var best_d := INF
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: Vector2i = c + d
		if tile_at(n) != FLOOR or _closed(n):
			continue
		var lo := Vector2(n) * TILE + Vector2(4, 4)
		var q := p.clamp(lo, lo + Vector2(TILE - 8, TILE - 8))
		var dd := p.distance_squared_to(q)
		if dd < best_d:
			best_d = dd
			best = q
	return best


## Dual keys, the wheel, vents, dead-man's plates, latches. Every "same moment" check
## compares stored ticks, so the order actors were processed in never matters.
func _update_coop(actors: Array) -> void:
	var groups := {}
	for dk in dualkeys:
		if not groups.has(dk["ch"]):
			groups[dk["ch"]] = []
		groups[dk["ch"]].append(dk)
	for ch in groups:
		if latched.has(ch):
			continue
		var lo := 1 << 30
		var hi := -(1 << 30)
		for dk in groups[ch]:
			lo = mini(lo, dk["last"])
			hi = maxi(hi, dk["last"])
		if lo >= 0 and hi - lo <= int(groups[ch][0]["window"]):
			latched[ch] = true
			events.append("The keys turned together: the lock is open")
			sounds.append(["clunk", center(groups[ch][0]["cell"])])
			var live_t: Actor = null       # a live player and an echo turned them: an echo combo
			var echo_t: Actor = null
			for dk in groups[ch]:
				var bi := int(dk.get("by", -1))
				if bi >= 0 and bi < _actors.size():
					if (_actors[bi] as Actor).is_ghost:
						echo_t = _actors[bi] if echo_t == null else echo_t
					else:
						live_t = _actors[bi] if live_t == null else live_t
			EchoCombos.add(self, "keys", live_t, echo_t, center(groups[ch][0]["cell"]), "keys%d" % ch)
	for wh in wheels:
		var n := 0
		for sc in wh["spokes"]:
			for a in actors:
				if a.use_held and a.cell() == sc:
					n += 1
					break
		wh["holders"] = n
		if wh["done"]:
			continue
		var before: int = wh["progress"]
		if n >= int(wh["need"]) and n > 0:
			wh["progress"] = before + 4 + (n - int(wh["need"]))   # each extra hand: +25 %
			if before == 0 or tick % 40 == 0:
				sounds.append(["creak", center(wh["cell"])])
		else:
			wh["progress"] = maxi(0, before - 4)
		if wh["progress"] >= wh["total"]:
			wh["progress"] = wh["total"]
			wh["done"] = true
			latched[wh["ch"]] = true
			events.append("The vault wheel spun all the way round")
			sounds.append(["clunk", center(wh["cell"])])
	for v in vents:
		for a in actors:
			if a.use_held and _bracing(a, v):
				v["brace"] = tick
				v["brace_by"] = a
	var blocked := {}
	for dm in deadmen:
		if dm["tripped"]:
			blocked[dm["ch"]] = true
			continue
		var on := false
		for a in actors:
			if a.cell() == dm["cell"]:
				on = true
		if on:
			if not dm["armed"]:
				sounds.append(["click", center(dm["cell"])])
			dm["armed"] = true
			dm["last_on"] = tick
			channels[dm["ch"]] = true
		elif dm["armed"] and tick - int(dm["last_on"]) > int(dm["grace"]):
			dm["tripped"] = true
			blocked[dm["ch"]] = true
			_call_police(center(dm["cell"]), "Somebody stepped off the pressure plate.")
	for ch in latch_chs:
		if channels.get(ch, false):
			latched[ch] = true
	for ch in latched:
		channels[ch] = true
	for ch in blocked:
		channels.erase(ch)


## Everything the co-op mechanisms add to the world checksum.
func hash_into(hv: int) -> int:
	var parts: Array = [police_ticks, coins_taken, haul]
	if def.has("hash"):
		parts.append(int(def["hash"]))     # a dealt job: every PC built the same heist (docs/LEVELGEN.md)
	for ch in latched:
		parts.append(int(ch) * 7 + 1)
	for dk in dualkeys:
		parts.append(dk["last"])
	for kp in keypads:
		parts.append(kp["strikes"] * 100 + kp["entered"].size() + (1000 if kp["solved"] else 0))
	for wh in wheels:
		parts.append(wh["progress"])
	for v in vents:
		parts.append(v["brace"] * 10 + v["uses"])
	for dm in deadmen:
		parts.append(dm["last_on"] * 4 + int(dm["armed"]) * 2 + int(dm["tripped"]))
	for l in levers:
		parts.append(int(l["on"]))
	for b in buttons:
		parts.append(b["timer"])
	for dr in doors:
		parts.append(int(dr["open"]))
	parts.append(grace_left)
	for a in _actors:
		parts.append(a.climb * 2 + int(a.use_held) + a.stamina * 4 + int(a.winded) * 4096)
		parts.append(0 if a.held == null else items.find(a.held) + 1)
	for g in guards:    # F-GUARD: the state machine is sim state
		parts.append(int(g["clock"]) * 8 + int(g["state"]))
		parts.append(int(g["timer"]) * 64 + int(g["ri"]))
		parts.append(int((g["pos"] as Vector2).x * 8.0) * 4096 + int((g["pos"] as Vector2).y * 8.0))
		parts.append(int(DMath.angle(g["dir"]) * 1000.0))
		parts.append(int(g["talk_by"]) * 100000 + int(g["talked"]) * 2 + int(g["bored"]))
		parts.append(int(g["radio_t"]) * 2 + int(g["saw"]))
	for cr in crates:
		parts.append(int((cr["pos"] as Vector2).x * 8.0) * 4096 + int((cr["pos"] as Vector2).y * 8.0))
		parts.append((_actors.find(cr["ca"]) + 2) * 64 + _actors.find(cr["cb"]) + 2 + int(cr["gone"]) * 7)
	for k in reported:
		parts.append(int(k) * 13 + 5)
	for k in cuff_left:        # co-op rescue: the held-in-cuffs clocks and the bolt cutters
		parts.append(int(k) * 100003 + int(cuff_left[k]))
	for k in rescue_k:
		parts.append(int(k) * 1009 + int(rescue_k[k]) + 77)
	for a in _actors:
		parts.append(int(a.cuffed) + 3)
	parts.append(combos.size() * 7 + 1)
	for c in combos:
		parts.append(int(c["tick"]) * 16 + EchoCombos.KINDS.keys().find(c["kind"]))
	for g in guards:
		parts.append(int(g.get("lured_by", -1)) + 11)
	for k in variant:
		parts.append(int(variant[k]) + 17)
	parts.append(noises.size())
	dev.hash_parts(parts)
	if rush:
		Rush.hash_into(self, parts)
	GuardTypes.hash_parts(self, parts)
	GuardSmarts.hash_parts(self, parts)
	if not twist.is_empty():
		parts.append(Twists.hash_part(self))
	if gear:
		parts.append(gear.hash_state(self))   # progression hook: gadgets, wedges, charges
	for p in parts:
		hv = (hv * 31 + int(p) + 1000003) % 1000000007
	return hv


## Where the guard's patrol puts him at this clock value: [pos, dir]. A pure function of
## the clock (posted guards: their post and facing), so bots can read the timetable.
func guard_pose(g: Dictionary, clock: int) -> Array:
	var pts: Array = g["pts"]
	var total: float = g["total"]
	if pts.size() < 2 or total <= 0.0:
		return [pts[0], GuardTypes.posted_dir(g, clock)]
	var d := fmod(clock * float(g["speed"]) + float(g["offset"]), total * 2.0)
	var back := d > total
	if back:
		d = total * 2.0 - d
	for i in range(1, pts.size()):
		var a: Vector2 = pts[i - 1]
		var b: Vector2 = pts[i]
		var seg := a.distance_to(b)
		if d <= seg or i == pts.size() - 1:
			var t: float = clampf(d / seg, 0.0, 1.0) if seg > 0.0 else 0.0
			return [a.lerp(b, t), (a - b).normalized() if back else (b - a).normalized()]
		d -= seg
	return [pts[0], g["face"]]


## F-GUARD state machine: patrol -> suspicious ("?", turns to the noise) -> investigate
## (walks a BFS route to it) -> look (looks around) -> return (walks back to where he left
## his route) -> patrol, whose clock resumes where it paused. Talk pauses him too. Driven
## only by sim state and ticks.
func _update_guard(g: Dictionary, actors: Array) -> void:
	if rush:
		Rush.guard(self, g, actors)
		return
	g["prev"] = g["pos"]
	if g["radio_t"] > 0:
		g["radio_t"] -= 1
	if GuardTypes.pre_update(self, g, actors):   # darted, gooed, EMP'd, napping, tracking a scent
		return
	GuardSmarts.look(self, g)       # an open door, an empty case, a colleague out cold
	_guard_state(g, actors)
	GuardTypes.post_update(self, g)


func _guard_state(g: Dictionary, actors: Array) -> void:
	match int(g["state"]):
		G_PATROL:
			var pose := guard_pose(g, g["clock"])
			g["pos"] = pose[0]
			g["dir"] = pose[1]
		G_SUSPICIOUS:
			g["timer"] -= 1
			if g["timer"] <= 0:
				g["route"] = GuardSmarts.route_near(self, cell_of(g["pos"]), cell_of(g["target"]), MAX_ROUTE) \
					if String(g.get("ev", "")) != "" else _guard_route(cell_of(g["pos"]), cell_of(g["target"]))
				g["ri"] = 0
				g["state"] = G_INVESTIGATE if not g["route"].is_empty() else G_LOOK
				g["timer"] = LOOK_TICKS
				g["look0"] = DMath.angle(g["dir"])
		G_INVESTIGATE:
			if _walk_route(g):
				g["state"] = G_LOOK
				g["timer"] = LOOK_TICKS
				var to: Vector2 = g["target"] - g["pos"]
				g["look0"] = DMath.angle(to) if to.length() > 4.0 else DMath.angle(g["dir"])
		G_LOOK:
			g["timer"] -= 1
			var k := float(LOOK_TICKS - int(g["timer"]))
			g["dir"] = DMath.from_angle(float(g["look0"]) + 1.1 * DMath.sin(k * TAU / 75.0))
			if g["timer"] <= 0:
				GuardSmarts.look_done(self, g)   # evidence: the alert goes up
				# the way home may be longer than any investigation route (two noises in a row):
				# no length cap, or he would walk straight there through the walls
				g["route"] = _guard_route(cell_of(g["pos"]), cell_of(g["home"]), 1 << 30) + [g["home"]]
				g["ri"] = 0
				g["state"] = G_RETURN
		G_RETURN:
			if _walk_route(g):
				g["state"] = G_PATROL
				var pose := guard_pose(g, g["clock"])
				g["dir"] = pose[1]
				g["say"] = ""
		G_TALK:
			var by: int = g["talk_by"]
			if by >= 0 and by < actors.size():
				var to: Vector2 = actors[by].position - g["pos"]
				if to.length() > 1.0:
					g["dir"] = to.normalized()
		_:
			GuardSmarts.update(self, g, actors)   # team search, guarding the cuffed


## Walks the guard along g["route"] (positions) at patrol speed. True once at the end.
func _walk_route(g: Dictionary) -> bool:
	var route: Array = g["route"]
	var left: float = g["speed"]
	while g["ri"] < route.size() and left > 0.0:
		var to: Vector2 = route[g["ri"]] - g["pos"]
		var d := to.length()
		if d <= left:
			g["pos"] = route[g["ri"]]
			left -= d
			g["ri"] += 1
			if d > 0.01:
				g["dir"] = to / d
		else:
			g["dir"] = to / d
			g["pos"] = g["pos"] + g["dir"] * left
			left = 0.0
	return g["ri"] >= route.size()


func _guard_walkable(c: Vector2i) -> bool:
	return tile_at(c) == FLOOR and not _solid.has(c) and not _door_at.has(c) and not _lock_at.has(c)


## Shortest 4-neighbour route (fixed neighbour order, so ties break the same on every PC)
## over floor that isn't a door, as cell centres from `from` to `to`. [] if unreachable or
## longer than MAX_ROUTE.
func _guard_route(from: Vector2i, to: Vector2i, max_len := MAX_ROUTE) -> Array:
	if from == to:
		return [center(to)]
	if not _guard_walkable(to):
		return []
	var prev := {from: from}
	var q: Array = [from]
	var qi := 0
	while qi < q.size():
		var c: Vector2i = q[qi]
		qi += 1
		if c == to:
			break
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if prev.has(n) or not _guard_walkable(n) or n != to and bin_cells.has(n):
				continue
			prev[n] = c
			q.append(n)
	if not prev.has(to):
		return []
	var cells: Array = [to]
	while cells[0] != from:
		cells.push_front(prev[cells[0]])
	if cells.size() > max_len + 1:
		return []
	var out: Array = []
	for c in cells:
		out.append(center(c))
	return out


## A smart guard hears a sprint, a thrown item landing or a crate dropped within earshot
## and goes to have a look (never while chatting or on the radio).
func _hear(g: Dictionary, heard: Array, actors: Array) -> void:
	if not GuardTypes.can_hear(self, g):
		GuardTypes.hear_wake(self, g, heard, actors)   # a napping Snoozer wakes on noise
		return
	var runner = _sprint_heard(g, actors)
	var on_watch: bool = int(g["state"]) == GuardSmarts.G_WARD   # (standing over a cuffed crewmate: any guard goes to look)
	if not g["smart"] and not on_watch:
		if runner != null and int(g["state"]) == G_PATROL:
			# a plain guard turns to stare at the footsteps (his patrol clock keeps running)
			g["look_at"] = runner.position
			if int(g.get("look_t", 0)) == 0:
				sounds.append(["huh", g["pos"]])
			g["look_t"] = maxi(int(g.get("look_t", 0)), 45)
		return
	for p in heard:
		if (p as Vector2).distance_to(g["pos"]) <= g["hear"]:
			_investigate(g, p, on_watch, int(_heard_by.get(p, -1)))
			return
	for lure in dev.lures():   # a radio playing: he goes to switch it off
		if (lure[0] as Vector2).distance_to(g["pos"]) <= float(lure[1]) * GuardTypes.lure_k(g):   # the Radio Chief: x2
			_investigate(g, lure[0], on_watch)
			return
	if runner != null:
		_investigate(g, runner.position, on_watch)


## The first actor (in actor order) whose sprint this guard hears: within SPRINT_NOISE
## (only with a clear line beyond SPRINT_WALL); progression hooks shorten it.
func _sprint_heard(g: Dictionary, actors: Array) -> Variant:
	var gp: Vector2 = g["pos"]
	var base: float = GuardTypes.ear(g)      # 4 tiles; a smart guard's own "hear" if longer
	if base <= 0.0:
		return null
	for a in actors:
		if not a.sprinting or a.cuffed or a.climb != 0 or crawl.has(a.cell()):
			continue
		if a.is_ghost and gear and gear.has_x(a.player, Gear.X_WHISPER):
			continue          # progression hook: Ghost Whisperer (your echoes run silent)
		if a.is_ghost and GuardTypes.live_only(g):
			continue          # the guard pup only hears the live crew run
		var r: float = gear.noise_range(a, base) if gear else base   # progression hook: Soft Step, Soft Soles
		var d: float = a.position.distance_to(gp)
		if d <= r and (d <= SPRINT_WALL * (r / base) or _clear_line(gp, a.position)):
			return a
	return null


func _investigate(g: Dictionary, p: Vector2, force := false, by := -1) -> void:
	var st: int = g["state"]
	if (not g["smart"] and not force) or st in [G_TALK, G_SUSPICIOUS, G_INVESTIGATE, GuardTypes.G_TRACK] or g["radio_t"] > 0 \
			or not GuardTypes.can_hear(self, g):
		return
	g["lured_by"] = by          # who drew him off (an actor index; an echo's lure: combo "slip")
	if st == G_PATROL:
		g["home"] = g["pos"]
	g["ev"] = ""
	g["say"] = ""
	g["ward"] = -1
	g["state"] = G_SUSPICIOUS
	g["timer"] = SUSPICIOUS_TICKS
	g["target"] = p
	var to: Vector2 = p - g["pos"]
	if to.length() > 1.0:
		g["dir"] = to.normalized()
	sounds.append(["huh", g["pos"]])
	GuardTypes.on_investigate(self, g, p)   # the Radio Chief calls his crew


## Small Talk: standing at a talk spot, holding E and facing its guard keeps him chatting:
## he turns to the talker, his clock pauses and he ignores the talker. After "patience"
## seconds of chat per loop he gets bored and goes back to work.
func _talk_spot(a: Actor) -> Variant:
	for tk in talks:
		if _talk_ok(a, tk):
			return tk
	return null


func _talk_ok(a: Actor, tk: Dictionary) -> bool:
	if a.cuffed or a.climb > 0 or tk["guard"] >= guards.size() or not _near(a, tk["cell"], 1.4):
		return false
	var g: Dictionary = guards[tk["guard"]]
	if (g["pos"] as Vector2).distance_to(center(tk["cell"])) > 4.5 * TILE:
		return false
	var to: Vector2 = g["pos"] - a.position
	return to.length() < 1.0 or to.normalized().dot(a.facing) > 0.3


func _update_talks(actors: Array) -> void:
	for tk in talks:
		if tk["guard"] >= guards.size():
			continue
		var g: Dictionary = guards[tk["guard"]]
		var st: int = g["state"]
		var by := -1
		if st == G_TALK:
			var cur: int = g["talk_by"]
			if cur >= 0 and cur < actors.size() and actors[cur].use_held and _talk_ok(actors[cur], tk):
				by = cur      # the current talker keeps him (order-independent)
		if by < 0 and st in [G_PATROL, G_TALK] and not g["bored"] and g["radio_t"] == 0:
			for i in actors.size():
				if actors[i].use_held and _talk_ok(actors[i], tk):
					by = i
					break
		if by < 0:
			if st == G_TALK:
				g["state"] = G_PATROL
				g["talk_by"] = -1
				sounds.append(["huh", g["pos"]])
			continue
		if st != G_TALK:
			events.append("%s is chatting up the guard" % actors[by].tag)
			sounds.append(["chat", g["pos"]])
		g["state"] = G_TALK
		g["talk_by"] = by
		g["talked"] += 1
		if g["talked"] >= tk["patience"]:
			g["bored"] = true
			g["state"] = G_PATROL
			g["talk_by"] = -1
			events.append("The guard got bored of %s's small talk and went back to work" % actors[by].tag)
			sounds.append(["huh", g["pos"]])


## A guard who sees a cuffed crewmate (live or ghost) radios it in: the police come sooner.
func _spot_cuffed(actors: Array) -> void:
	for g in guards:
		if g["state"] == G_TALK or not GuardTypes.can_see(self, g) or GuardTypes.type_of(g) == "drone":
			continue
		if gear and gear.jammed(g["pos"]):   # progression hook: Signal Jammer (no radio)
			continue
		for i in actors.size():
			var a: Actor = actors[i]
			if not a.cuffed or reported.has(i):
				continue
			if GuardTypes.sees(self, g, g["pos"], DMath.angle(g["dir"]), a.position):
				reported[i] = true
				g["radio_t"] = RADIO_TICKS
				sounds.append(["radio", g["pos"]])
				if police_ticks > 0:
					police_ticks = maxi(60, police_ticks - int(RADIO_CUT * 60))
					events.append("The guard found %s in cuffs and radioed it in: police %d s sooner!" % [a.tag, int(RADIO_CUT)])
				else:
					police_ticks = int(police_seconds() * 60)
					events.append("ALARM! The guard found %s in cuffs and radioed it in. Police on the way!" % a.tag)
					sounds.append(["siren", g["pos"]])
				break


## Two-Person Carry: a crate lifts when two empty-handed crew (live or ghost) hold E on
## opposite sides of it. It rides at their midpoint while both keep holding and stay
## 0.5-2.3 tiles apart; otherwise it drops (loud: smart guards come to look). Carriers walk
## at 70 % and can't sprint. A crate (carried or not) blocks guard and camera sight.
## It never presses a plate: items don't replace the extra hand.
func _update_crates(actors: Array) -> void:
	_crate_cells.clear()
	for cr in crates:
		if cr["gone"]:
			continue
		if cr["ca"] != null:
			var a: Actor = cr["ca"]
			var b: Actor = cr["cb"]
			var d := a.position.distance_to(b.position)
			var ok: bool = a.use_held and b.use_held and not a.cuffed and not b.cuffed and a.held == null and b.held == null \
				and d <= CRATE_MAX and d >= 0.5 * TILE and actors.has(a) and actors.has(b)
			if ok:
				var mid := (a.position + b.position) * 0.5
				if not blocks_item(cell_of(mid)):
					cr["pos"] = mid     # (carried round a corner: it waits a tick rather than ride through the wall)
				if int(cr["value"]) > 0 and (a.cell() in exit_cells or b.cell() in exit_cells):
					cr["gone"] = true
					cr["ca"] = null
					cr["cb"] = null
					haul += int(cr["value"])
					events.append("%s and %s got the crate out! +$%d" % [a.tag, b.tag, cr["value"]])
					sounds.append(["coin", a.position])
					continue
			else:
				cr["ca"] = null
				cr["cb"] = null
				events.append("The crate slipped out of %s and %s's hands" % [a.tag, b.tag])
				sounds.append(["drop", cr["pos"]])
				noises.append(cr["pos"])
		else:
			var grips: Array = []
			for a in actors:
				if a.use_held and not a.cuffed and a.held == null and a.climb == 0 and crate_of(a) == null \
						and a.position.distance_to(cr["pos"]) <= GRIP_R:
					grips.append(a)
			var done := false
			for i in grips.size():
				for j in range(i + 1, grips.size()):
					var pa: Vector2 = grips[i].position - cr["pos"]
					var pb: Vector2 = grips[j].position - cr["pos"]
					if pa.dot(pb) < 0.0:
						cr["ca"] = grips[i]
						cr["cb"] = grips[j]
						events.append("%s and %s lifted the crate" % [grips[i].tag, grips[j].tag])
						sounds.append(["grab", cr["pos"]])
						EchoCombos.pair(self, "carry", grips[i], grips[j], cr["pos"], "crate%s" % cell_of(cr["start"]))
						done = true
						break
				if done:
					break
		_crate_cells[cell_of(cr["pos"])] = true


func _crate_near(a: Actor) -> Variant:
	for cr in crates:
		if not cr["gone"] and cr["ca"] == null and a.position.distance_to(cr["pos"]) <= GRIP_R:
			return cr
	return null


func _update_item(it: Dictionary, actors: Array) -> void:
	if it["gone"]:
		return
	if int(it.get("guard", -1)) >= 0:
		return              # a keycard still on a guard's belt (Devices.update moves it with him)
	if it["kind"] == "coin":
		for a in actors:
			if a.position.distance_to(it["pos"]) < 20.0:
				it["gone"] = true
				coins_taken += 1
				sounds.append(["coin", it["pos"]])
				events.append("%s pocketed a coin" % a.tag)
				return
		return
	var carrier = it["carrier"]
	if carrier != null:
		it["pos"] = carrier.position + Vector2(0, -14)
		# bonus valuables are banked as soon as someone carries them out
		if not rush and it["kind"] in ["gold", "gem"] and carrier.cell() in exit_cells:
			it["gone"] = true
			it["carrier"] = null
			carrier.held = null
			haul += int(ITEMS[it["kind"]]["value"])
			events.append("%s got the %s out! +$%d" % [carrier.tag, item_name(it["kind"]), ITEMS[it["kind"]]["value"]])
			sounds.append(["coin", carrier.position])
		return
	if it["fly"] <= 0.0:
		return
	var v: Vector2 = it["vel"]
	var np: Vector2 = it["pos"] + v
	var hit_wall := blocks_item(cell_of(np))
	if hit_wall:
		it["fly"] = 0.0
	else:
		it["pos"] = np
		it["fly"] -= v.length()
	# catch: anyone with free hands (except the thrower) grabs it out of the air. Not someone in
	# cuffs or hauled up into a vent: a cuffed body in the exit used to catch the loot and win
	for a in actors:
		if not rush and a != it["thrower"] and a.held == null and not a.cuffed and a.climb == 0 \
				and a.position.distance_to(it["pos"]) < 16.0:
			it["carrier"] = a
			it["fly"] = 0.0
			it["got"] = tick
			a.held = it
			events.append("%s caught the %s!" % [a.tag, item_name(it["kind"])])
			sounds.append(["catch", a.position])
			if it["thrower"] is Actor:
				EchoCombos.add(self, "catch", a, it["thrower"], a.position, String(it["kind"]))
			_took(a, it)
			return
	if it["fly"] <= 0.0:
		it["fly"] = 0.0
		if tile_at(cell_of(it["pos"])) != CHASM:
			noises.append(it["pos"])   # it clatters down: smart guards come to look
			if it["thrower"] is Actor and (it["thrower"] as Actor).is_ghost:
				ghost_noise[it["pos"]] = _actors.find(it["thrower"])   # an echo's lure (combo: slip past)
			sounds.append(["land_heavy" if float(ITEMS.get(it["kind"], {}).get("weight", 1.0)) < 0.8 else "land", it["pos"]])
		if tile_at(cell_of(it["pos"])) == CHASM:
			if not hit_wall:
				it["fly"] = v.length()   # still over the gap: keep gliding
			else:
				it["pos"] = it["start"]
				events.append("The %s fell into the chasm (it's back at the start)" % item_name(it["kind"]))
				sounds.append(["fall", it["pos"]])


## Lasers catch instantly. Guards and cameras have a suspicion meter: being
## watched fills it ("?"), and when it's full you're caught ("!").
func _detect(actors: Array) -> Dictionary:
	actors = actors.filter(func(a): return a.climb == 0 and not crawl.has(a.cell()))
	if not lasers.is_empty():
		for a in actors:
			var ac: Vector2i = a.cell()
			for lz in lasers:
				var lc: Vector2i = lz["cell"]
				# a body's box (0.7 m) only reaches the cells next to its own
				if absi(lc.x - ac.x) > 1 or absi(lc.y - ac.y) > 1:
					continue
				if lz["active"] and a.overlaps_cell(lc):
					return {"actor": a, "by": "a laser", "at": center(lc)}
	var watchers: Array = []
	for g in guards:
		watchers.append([g, g["pos"], DMath.angle(g["dir"]), g["fov"], g["range"], GuardTypes.label(g),
			GuardTypes.can_see(self, g), true])
	for c in cams:
		watchers.append([c, c["pos"], c["angle"], c["fov"], c["range"], "a camera", c["on"], false])
	for w in watchers:
		var d: Dictionary = w[0]
		var seen = null
		var guard: bool = w[7]
		var nose: bool = guard and GuardTypes.has_nose(d)
		var talker = _actors[d["talk_by"]] if guard and d["state"] == G_TALK and d["talk_by"] < _actors.size() else null
		var cat: bool = guard and has_cat and GuardTypes.is_cat(d)     # (the Night Cat only sees what moves)
		var whisk := false     # the cat only touched them (standing still in its whiskers): a slow meter
		if w[6]:
			# nobody beyond the eyes' reach can be seen (a drone looks `ahead` of itself): skip
			# those without the (pure) checks below, which could only answer no
			var eye: Vector2 = w[1]
			var reach: float = float(w[4]) + (absf(float(d["ahead"])) if guard and GuardTypes.type_of(d) == "drone" else 0.0)
			var reach2 := (reach + 2.0) * (reach + 2.0)
			for a in actors:
				if a.position.distance_squared_to(eye) > reach2:
					continue
				if a == talker or (gear and gear.hidden(self, a, nose)):   # progression hook: box, veil
					continue
				if cat:
					var near := GuardTypes.in_whiskers(d, a.position)
					if GuardTypes.sniffing(d):
						if near:          # nose down: it only feels what stays under its whiskers
							seen = a
							whisk = true
							break
						continue
					if not a.walking:
						if not near:
							continue      # standing still: the Night Cat looks right past you
						whisk = true      # ...unless it walks right into you
				if not guard and a.is_ghost and gear and gear.echo_id() == "phase_coat":
					continue      # progression hook: Phase Coat (cameras don't see echoes)
				if (GuardTypes.sees(self, d, w[1], w[2], a.position) if guard else _sees(w[1], w[2], w[3], w[4], a.position)):
					seen = a
					break
				whisk = false
			if seen == null and guard and d["state"] != G_TALK and GuardTypes.can_hear(self, d):
				# running footsteps carry (a chatting guard doesn't notice): a guard turns on anyone sprinting nearby
				for a in actors:
					if not a.sprinting or a.position.distance_squared_to(eye) > (NOISE_RANGE + 2.0) * (NOISE_RANGE + 2.0):
						continue     # (gear.noise_range only ever shortens the range)
					if a != talker and a.sprinting and a.position.distance_to(w[1]) < (gear.noise_range(a, NOISE_RANGE) if gear else NOISE_RANGE) and _clear_line(w[1], a.position):   # progression hook: Soft Step
						seen = a
						break
		var before: float = d["sus"]
		d["watching"] = seen
		if int(d.get("alert_t", 0)) > 0:
			d["alert_t"] = int(d["alert_t"]) - 1
		if seen != null:
			if guard:
				d["saw"] = true
				d["last_seen"] = seen.position
				d["seen_by"] = _actors.find(seen)
			var fill := GuardTypes.whisker_fill(d) if whisk else sus_fill(seen.position.distance_to(w[1]), float(w[4]))
			d["sus"] = minf(1.0, before + fill * (gear.sus_mult(seen) if gear else 1.0) \
				* ((1.0 if whisk else GuardTypes.sus_k(self, d, seen, actors)) * GuardSmarts.sus_k(self) if guard else 1.0))   # progression hook: Heat 4, Cool Head; the Night Owl; evidence
			if before == 0.0:
				sounds.append(["huh", w[1]])
			if d["sus"] >= 1.0:
				d["alert_t"] = ALERT_TICKS
				if grace_left > 0:
					_forgive(d, guard, seen, w)
					continue
				d["sus"] = 0.0
				d["saw"] = false
				var out := {"actor": seen, "by": w[5], "at": w[1]}
				if guard:
					out["guard"] = d
					out["type"] = GuardTypes.type_of(d)
					if whisk:
						out["whisker"] = true     # (the cat bumped into them: its own fail advice)
				else:
					out["type"] = "camera"
				return out
		else:
			d["sus"] = maxf(0.0, before - SUS_DECAY)
			if guard and d["saw"]:
				# Ghost Bait: half-seen, then gone: a smart guard goes to the last place he saw you
				d["saw"] = false
				if before >= 0.5:
					_investigate(d, d["last_seen"], false, int(d.get("seen_by", -1)))
					if int(d["state"]) == G_SUSPICIOUS:
						GuardSmarts.call_team(self, d, d["last_seen"])   # a sighting: backup comes
	return {}


## Casing / Pro / training: the loop's first full meter is a near miss. The guard comes to
## look where he saw you (any guard, smart or not); a camera sends the nearest guard who can
## hear. The meter stays part full, so staying in view makes the next spot real.
func _forgive(d: Dictionary, guard: bool, seen: Actor, w: Array) -> void:
	grace_left -= 1
	spots_forgiven += 1
	d["sus"] = SPOT_REFILL
	d["saw"] = false
	sounds.append(["huh", w[1]])
	events.append("%s was nearly spotted by %s! They're coming to look. Next time it's the cuffs" % [seen.tag, w[5]])
	if guard:
		_investigate(d, seen.position, true)
		GuardSmarts.call_team(self, d, seen.position)
		return
	var best = null
	var bd := INF
	for g in guards:
		if not GuardTypes.can_hear(self, g):
			continue
		var dd: float = (g["pos"] as Vector2).distance_to(seen.position)
		if dd < bd:
			bd = dd
			best = g
	if best != null:
		_investigate(best, seen.position, true)
		GuardSmarts.call_team(self, best, seen.position)


func _sees(eye: Vector2, facing: float, fov: float, rng: float, p: Vector2) -> bool:
	var to := p - eye
	var dist := to.length()
	if dist > rng:
		return false
	if dist > 4.0 and absf(DMath.angle_difference(facing, DMath.angle(to))) > fov * 0.5:
		return false
	if gear and gear.smoked(eye, p):   # progression hook: Smoke Charge
		return false
	return _clear_line(eye, p)


func _clear_line(a: Vector2, b: Vector2) -> bool:
	var steps := int(a.distance_to(b) / 4.0)
	if _bk.is_empty():
		for i in range(1, steps):
			if blocks_sight(cell_of(a.lerp(b, float(i) / steps))):
				return false
		return true
	# the same 4 px samples; a sample in the cell just checked is skipped (same answer)
	var last := Vector2i(-1000000, -1000000)
	for i in range(1, steps):
		var p := a.lerp(b, float(i) / steps)
		var c := Vector2i(floori(p.x / TILE), floori(p.y / TILE))
		if c == last:
			continue
		last = c
		if _sight_bk(c):
			return false
	return true


func _ray_len(eye: Vector2, ang: float, rng: float) -> float:
	var dir := Vector2.from_angle(ang)
	var d := 0.0
	while d < rng:
		d += 6.0      # visual only (the tablet's cones)
		if blocks_sight(cell_of(eye + dir * d)):
			return d
	return rng


# ---------------------------------------------------------------- drawing
# Everything below is visual only.

var alarm := false            # set by the game when someone is spotted
var fog = null                # Fog: the tablet only draws what the crew has scouted (null = everything)
var _door_vis := {}           # Vector2i -> 0..1 how open the door looks
var _static: Node2D           # floor + walls, recorded once (again only when a secret is found)
var _static_vp: SubViewport   # ...rendered into this texture only when they change
var _static_view: Node2D      # draws that texture on the tablet
var _found_n := -1            # secrets found when the static layer was recorded
var _mask: Node2D             # tablet fog: one w x h texture over the static layer (unscouted = dark)
var _mask_img: Image
var _mask_tex: ImageTexture
var _mask_fog = null          # the Fog the mask was built from


func _ch_color(ch: int) -> Color:
	return CH_COLORS[ch % CH_COLORS.size()]


func _process(delta: float) -> void:
	if not WebProf.on:
		_process_body(delta)
		return
	var t0 := Time.get_ticks_usec()
	_process_body(delta)
	WebProf.add("level", Time.get_ticks_usec() - t0)


func _process_body(delta: float) -> void:
	for dr in doors:
		var c: Vector2i = dr["cell"]
		_door_vis[c] = move_toward(_door_vis.get(c, 0.0), 1.0 if dr["open"] else 0.0, delta * 7.0)
	for lk in locks:
		var c: Vector2i = lk["cell"]
		_door_vis[c] = move_toward(_door_vis.get(c, 0.0), 1.0 if lk["open"] else 0.0, delta * 4.0)


func _is_wall(x: int, y: int) -> bool:
	return tile_at(Vector2i(x, y)) == WALL


func _draw() -> void:
	var t := Gfx.now()
	if _static == null:
		# the floor + walls are recorded once and rendered into their own texture, so the
		# tablet's 12 Hz refresh draws one textured rect instead of thousands of tiles
		_static_vp = SubViewport.new()
		_static_vp.transparent_bg = true
		_static_vp.disable_3d = true
		_static_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(_static_vp)
		_static = Node2D.new()
		_static.draw.connect(func(): _draw_floor_and_walls(_static))
		_static_vp.add_child(_static)
		_static_view = Node2D.new()
		_static_view.z_index = -1
		_static_view.draw.connect(func():
			_static_view.draw_texture_rect(_static_vp.get_texture(), Rect2(0, 0, w * TILE, h * TILE), false))
		add_child(_static_view)
	var vp := get_viewport()
	var want: Vector2i = vp.size if vp is SubViewport else Vector2i(w * TILE, h * TILE)
	if _static_vp.size != want:
		_static_vp.size = want
		_static_vp.canvas_transform = Transform2D().scaled(Vector2(want) / Vector2(w * TILE, h * TILE))
		_static_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	if fog != null and fog.found.size() != _found_n:
		_found_n = fog.found.size()
		_static.queue_redraw()
		_static_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_update_mask()
	_draw_wires(t)
	_draw_exits(t)
	for p in plates:
		if _known(p["cell"]):
			_draw_plate(p)
	for b in buttons:
		if _known(b["cell"]):
			_draw_button(b)
	for l in levers:
		if _known(l["cell"]):
			_draw_lever(l)
	for lz in lasers:
		if _known(lz["cell"]):
			_draw_laser(lz, t)
	for dr in doors:
		if _known(dr["cell"]):
			_draw_door(dr["cell"], _ch_color(dr["ch"]), false)
	for lk in locks:
		if _known(lk["cell"]):
			_draw_door(lk["cell"], Gfx.GOLD, true)
	_draw_coop(t)
	var watched: Array = Gadgets.watched_guards(gear, self) if gear else []   # sticky cams: shown through walls
	for gi in guards.size():
		var g: Dictionary = guards[gi]
		if _in_sight(cell_of(g["pos"])) or watched.has(gi):
			draw_guard_view(g, Color(1, 0.25, 0.2, 0.30 if alarm else 0.16))
	for c in cams:
		if c["on"] and _known(cell_of(c["pos"])):
			_draw_cone(c["pos"], c["angle"], c["fov"], c["range"], Color(1, 0.9, 0.3, 0.14))
	for it in items:
		if not it["gone"] and it["carrier"] == null and _known(cell_of(it["pos"])):
			var bob := 0.0 if it["fly"] > 0.0 else sin(t * 2.5 + it["start"].x) * 1.5
			Gfx.draw_item(self, it["pos"] + Vector2(0, bob), it["kind"], t)
	for gi in guards.size():
		var g: Dictionary = guards[gi]
		if _in_sight(cell_of(g["pos"])) or watched.has(gi):
			_draw_guard(g, t)
			if watched.has(gi):
				draw_arc(g["pos"], 16.0, 0, TAU, 20, Color(1.0, 0.3, 0.3, 0.8), 1.5)
	for c in cams:
		if _known(cell_of(c["pos"])):
			_draw_camera(c, t)
	if fog != null and fog.intel != 0:
		fog.draw_intel(self, t)   # progression hook: bought intel on the tablet


## Tablet fog: scouted this attempt (and not a still-hidden secret)? No fog = all known.
func _known(c: Vector2i) -> bool:
	return fog == null or (fog.is_seen(c) and not fog.hidden(c))


## Moving things (guards) only show where the crew can see them right now.
func _in_sight(c: Vector2i) -> bool:
	return fog == null or fog.is_visible(c)


## Tablet fog as a texture: one pixel per cell, dark where nobody has scouted. Updated
## incrementally from the cells the fog newly saw, so scouting never re-records the
## static layer (the 12 Hz tablet refresh only re-records the moving parts).
func _update_mask() -> void:
	if fog == null:
		if _mask != null:
			_mask.visible = false
		return
	if _mask == null or _mask_fog != fog:
		_mask_fog = fog
		_mask_img = Image.create(w, h, false, Image.FORMAT_RGBA8)
		_mask_img.fill(Color(0.02, 0.024, 0.034, 1.0))
		for i in w * h:
			if fog.seen[i] == 1:
				_unmask(i)
		fog.fresh.clear()
		_mask_tex = ImageTexture.create_from_image(_mask_img)
		if _mask == null:
			_mask = Node2D.new()
			_mask.z_index = -1
			_mask.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_mask.draw.connect(func(): _mask.draw_texture_rect(_mask_tex, Rect2(0, 0, w * TILE, h * TILE), false))
			add_child(_mask)
		_mask.visible = true
		_mask.queue_redraw()
	elif not fog.fresh.is_empty():
		for i in fog.fresh:
			_unmask(i)
		fog.fresh.clear()
		_mask_tex.update(_mask_img)


## A scouted cell shows, and so do the walls (and still-hidden secrets) around it.
func _unmask(i: int) -> void:
	var c := Vector2i(i % w, i / w)
	_mask_img.set_pixel(c.x, c.y, Color(0, 0, 0, 0))
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
		var n: Vector2i = c + d
		if n.x >= 0 and n.y >= 0 and n.x < w and n.y < h and (grid[n.y][n.x] == WALL or fog.hidden(n)):
			_mask_img.set_pixel(n.x, n.y, Color(0, 0, 0, 0))


## Static minimap layer (floor + walls of the whole map): drawn once per level onto its own
## canvas item; the fog mask on top hides what hasn't been scouted.
func _draw_floor_and_walls(ci: CanvasItem) -> void:
	# floor
	for y in h:
		for x in w:
			var r := Rect2(x * TILE, y * TILE, TILE, TILE)
			if fog != null and fog.hidden(Vector2i(x, y)):
				continue
			match grid[y][x]:
				FLOOR:
					var shade := 0.0 if (x + y) % 2 == 0 else 0.012
					ci.draw_rect(r, Color(0.105 + shade, 0.115 + shade, 0.155 + shade))
					ci.draw_rect(r, Color(1, 1, 1, 0.025), false, 1.0)
				CHASM:
					ci.draw_rect(r, Color(0.008, 0.008, 0.02))
					if tile_at(Vector2i(x, y - 1)) != CHASM:
						ci.draw_rect(Rect2(r.position, Vector2(TILE, 7)), Color(0.08, 0.09, 0.13))
						ci.draw_rect(Rect2(r.position + Vector2(0, 7), Vector2(TILE, 5)), Color(0.04, 0.04, 0.07))
					var sp := Vector2(fmod(x * 13.7 + y * 7.1, 26.0) + 3, fmod(x * 5.3 + y * 11.9, 18.0) + 12)
					ci.draw_circle(r.position + sp, 0.8, Color(0.4, 0.45, 0.7, 0.35))
	# soft shadow cast by walls onto the floor below them
	for y in h:
		for x in w:
			if grid[y][x] != WALL and _is_wall(x, y - 1):
				ci.draw_rect(Rect2(x * TILE, y * TILE, TILE, 7), Color(0, 0, 0, 0.28))
				ci.draw_rect(Rect2(x * TILE, y * TILE + 7, TILE, 5), Color(0, 0, 0, 0.12))
	# walls: top face + front face where the floor is in front (an unfound secret door is wall)
	for y in h:
		for x in w:
			var hid: bool = fog != null and fog.hidden(Vector2i(x, y))
			if grid[y][x] != WALL and not hid:
				continue
			var r := Rect2(x * TILE, y * TILE, TILE, TILE)
			var front := not _is_wall(x, y + 1) and y + 1 < h
			var top := Rect2(r.position, Vector2(TILE, TILE - (9 if front else 0)))
			ci.draw_rect(top, Color(0.2, 0.225, 0.3))
			if front:
				ci.draw_rect(Rect2(r.position + Vector2(0, TILE - 9), Vector2(TILE, 9)), Color(0.13, 0.145, 0.2))
				ci.draw_line(r.position + Vector2(0, TILE - 9), r.position + Vector2(TILE, TILE - 9), Color(0.32, 0.36, 0.47), 1.0)
			# edge highlights where the wall meets open space
			var hi := Color(0.34, 0.38, 0.5)
			if not _is_wall(x, y - 1):
				ci.draw_line(r.position, r.position + Vector2(TILE, 0), hi, 2.0)
			if not _is_wall(x - 1, y):
				ci.draw_line(r.position, r.position + Vector2(0, top.size.y), Color(hi, 0.6), 1.0)
			if not _is_wall(x + 1, y):
				ci.draw_line(r.position + Vector2(TILE - 1, 0), r.position + Vector2(TILE - 1, top.size.y), Color(0, 0, 0, 0.3), 1.0)
	# crawl spaces: a dashed duct outline
	for c in crawl:
		if not (fog != null and fog.hidden(c)):
			var r := Rect2(Vector2(c) * TILE, Vector2(TILE, TILE)).grow(-5)
			ci.draw_rect(r, Color(0.3, 0.32, 0.38, 0.5))
			for i in 4:
				ci.draw_line(r.position + Vector2(0, 4 + i * 6), r.position + Vector2(r.size.x, 4 + i * 6), Color(0.55, 0.58, 0.66, 0.6), 1.0)


## Faint wires from each switch to the things it controls, so cause -> effect is readable.
func _draw_wires(t: float) -> void:
	var sources: Array = []
	for p in plates:
		sources.append([p["cell"], p["ch"]])
	for b in buttons:
		sources.append([b["cell"], b["ch"]])
	for l in levers:
		sources.append([l["cell"], l["ch"]])
	sources.append_array(dev.sources())
	var targets: Array = []
	for dr in doors:
		for ch in dr["chs"]:
			targets.append([dr["cell"], ch])
	for lz in lasers:
		for ch in lz["chs"]:
			targets.append([lz["cell"], ch])
	for c in cams:
		if c["ch"] != 0:
			targets.append([cell_of(c["pos"]), c["ch"]])
	for s in sources:
		for tg in targets:
			if s[1] != tg[1]:
				continue
			if fog != null and not fog.link_known(s[0], tg[0]):
				continue      # cause -> effect shows on the tablet once the crew has seen it work
			var on: bool = channels.get(s[1], false)
			var col := _ch_color(s[1])
			var a := center(s[0])
			var b := center(tg[0])
			var mid := Vector2(b.x, a.y)   # L-shaped run
			_dashed(a, mid, Color(col, 0.55 if on else 0.16), t if on else 0.0)
			_dashed(mid, b, Color(col, 0.55 if on else 0.16), t if on else 0.0)


func _dashed(a: Vector2, b: Vector2, col: Color, t: float) -> void:
	var len := a.distance_to(b)
	if len < 1.0:
		return
	var dir := (b - a) / len
	var d := fmod(t * 40.0, 10.0)
	if d < len:
		# one engine call instead of a draw_line per 10 px (a Legend map's wires were
		# hundreds of commands on every tablet refresh); same 5 px dash, 5 px gap from d
		draw_dashed_line(a + dir * d, b, col, 2.0, 5.0, false)


func _draw_exits(t: float) -> void:
	for c in exit_cells:
		if not _known(c):
			continue
		var r := Rect2(Vector2(c) * TILE, Vector2(TILE, TILE))
		var pulse := 0.5 + 0.5 * sin(t * 3.0)
		draw_rect(r, Color(0.15, 0.75, 0.4, 0.22 + 0.12 * pulse))
		draw_rect(r.grow(-2), Color(Gfx.GOOD, 0.7), false, 2.0)
		for i in 2:
			var y := r.position.y + 9 + i * 8 - fmod(t * 10.0, 8.0) + 4
			var cx := r.get_center().x
			draw_polyline(PackedVector2Array([Vector2(cx - 6, y + 4), Vector2(cx, y - 2), Vector2(cx + 6, y + 4)]),
				Color(Gfx.GOOD, 0.4 + 0.5 * pulse), 2.0)
		Gfx.text_c(self, Gfx.bold(), r.get_center() + Vector2(0, 22), "EXIT", 10, Color(Gfx.GOOD, 0.9))


func _draw_plate(p: Dictionary) -> void:
	var r := Rect2(Vector2(p["cell"]) * TILE, Vector2(TILE, TILE)).grow(-4)
	var col := _ch_color(p["ch"])
	var on: bool = channels.get(p["ch"], false)
	Gfx.rrect(self, r, Color(0.16, 0.17, 0.22), 4)
	var inner := r.grow(-3)
	if on:
		Gfx.rrect(self, inner, Color(col, 0.75), 3)
		draw_rect(r.grow(3), Color(col, 0.25), false, 3.0)
	else:
		Gfx.rrect(self, Rect2(inner.position + Vector2(0, -2), inner.size), Color(0.3, 0.32, 0.4), 3)
		Gfx.rrect(self, Rect2(inner.position + Vector2(0, -2), inner.size).grow(-4), Color(col, 0.35), 2)
	draw_rect(r, Color(col, 0.8), false, 1.5)


func _draw_button(b: Dictionary) -> void:
	var pos := center(b["cell"])
	var col := _ch_color(b["ch"])
	var lit: bool = b["timer"] > 0
	Gfx.ellipse(self, pos + Vector2(0, 6), Vector2(12, 5), Color(0, 0, 0, 0.35))
	draw_circle(pos + Vector2(0, 3), 11, Color(0.22, 0.24, 0.3))
	draw_circle(pos + Vector2(0, 1 if lit else -1), 7.5, col.darkened(0.45))
	draw_circle(pos + Vector2(0, 0 if lit else -2), 6.5, col if lit else col.darkened(0.15))
	if lit:
		draw_circle(pos, 14, Color(col, 0.18))
		draw_arc(pos, 15, -PI / 2, -PI / 2 + TAU * b["timer"] / float(b["hold"]), 32, col, 3.0)


func _draw_lever(l: Dictionary) -> void:
	var pos := center(l["cell"]) + Vector2(0, 4)
	var col := _ch_color(l["ch"])
	var on: bool = l["on"]
	Gfx.rrect(self, Rect2(pos - Vector2(10, 4), Vector2(20, 9)), Color(0.24, 0.26, 0.33), 3)
	var ang := deg_to_rad(-55.0 if not on else -125.0)
	var tip := pos + Vector2.from_angle(ang) * 15.0
	draw_line(pos, tip, Color(0.75, 0.77, 0.85), 3.0)
	draw_circle(tip, 4.0, col if on else col.darkened(0.4))
	draw_circle(pos + Vector2(6.0 if on else -6.0, 0), 2.0, Gfx.GOOD if on else Gfx.DANGER)


func _draw_laser(lz: Dictionary, t: float) -> void:
	var r := Rect2(Vector2(lz["cell"]) * TILE, Vector2(TILE, TILE))
	# emitters on both sides
	draw_rect(Rect2(r.position + Vector2(0, 6), Vector2(4, 20)), Color(0.35, 0.1, 0.12))
	draw_rect(Rect2(r.position + Vector2(TILE - 4, 6), Vector2(4, 20)), Color(0.35, 0.1, 0.12))
	if lz["active"]:
		for i in 3:
			var yy := r.position.y + 9 + i * 7
			var fl := 0.75 + 0.25 * sin(t * 30.0 + i * 2.0)
			draw_line(Vector2(r.position.x + 3, yy), Vector2(r.end.x - 3, yy), Color(1, 0.1, 0.12, 0.35 * fl), 6.0)
			draw_line(Vector2(r.position.x + 3, yy), Vector2(r.end.x - 3, yy), Color(1, 0.55, 0.5, fl), 1.5)
	else:
		for i in 3:
			var yy := r.position.y + 9 + i * 7
			draw_circle(Vector2(r.position.x + 2, yy), 1.2, Color(1, 0.3, 0.3, 0.4))
			draw_circle(Vector2(r.end.x - 2, yy), 1.2, Color(1, 0.3, 0.3, 0.4))


func _draw_door(c: Vector2i, col: Color, is_lock: bool) -> void:
	var r := Rect2(Vector2(c) * TILE, Vector2(TILE, TILE))
	var open: float = _door_vis.get(c, 0.0)
	var horizontal := _is_wall(c.x - 1, c.y) or _is_wall(c.x + 1, c.y)
	# frame
	draw_rect(r, Color(0.07, 0.075, 0.1))
	var slide := open * (TILE / 2.0 - 2.0)
	var halves: Array = []
	if horizontal:
		halves = [Rect2(r.position + Vector2(-slide, 3), Vector2(TILE / 2.0, TILE - 6)),
			Rect2(r.position + Vector2(TILE / 2.0 + slide, 3), Vector2(TILE / 2.0, TILE - 6))]
	else:
		halves = [Rect2(r.position + Vector2(3, -slide), Vector2(TILE - 6, TILE / 2.0)),
			Rect2(r.position + Vector2(3, TILE / 2.0 + slide), Vector2(TILE - 6, TILE / 2.0))]
	for hr in halves:
		var clipped: Rect2 = (hr as Rect2).intersection(r)
		if clipped.size.x < 1 or clipped.size.y < 1:
			continue
		draw_rect(clipped, col.darkened(0.55))
		draw_rect(clipped.grow(-1.5), Color(col, 0.9), false, 1.5)
	if open < 0.05:
		if is_lock:
			draw_circle(r.get_center(), 5, Gfx.GOLD)
			draw_rect(Rect2(r.get_center() + Vector2(-1.5, 1), Vector2(3, 6)), Color(0.15, 0.1, 0))
		else:
			draw_line(r.get_center() + Vector2(0, -8) if horizontal else r.get_center() + Vector2(-8, 0),
				r.get_center() + Vector2(0, 8) if horizontal else r.get_center() + Vector2(8, 0), Color(0, 0, 0, 0.5), 2.0)
	else:
		draw_rect(r.grow(-1), Color(col, 0.25 * open), false, 1.0)


## A guard's sight on the tablet: a cone, a drone's pool of light, nothing while out cold. A
## Night Cat's cone in its own colour (CAT_VIEW: it only sees what moves).
const CAT_VIEW := Color(0.72, 0.95, 0.45)


func draw_guard_view(g: Dictionary, col: Color) -> void:
	if not GuardTypes.can_see(self, g):
		return
	if has_cat and GuardTypes.is_cat(g):
		col = Color(CAT_VIEW, col.a * 1.2)
	if GuardTypes.type_of(g) == "drone":
		var c: Vector2 = g["pos"] + (g["dir"] as Vector2) * float(g["ahead"])
		draw_circle(c, g["range"], col)
		draw_arc(c, g["range"], 0, TAU, 24, Color(col, minf(1.0, col.a * 3.0)), 1.5)
		return
	_draw_cone(g["pos"], (g["dir"] as Vector2).angle(), g["fov"], g["range"], col)


func _draw_guard(g: Dictionary, t: float) -> void:
	var kind := GuardTypes.type_of(g)
	if kind != "guard":
		# archetypes: a dark disc with their glyph (the tablet is a map, not a portrait)
		var pos2: Vector2 = g["pos"]
		Gfx.ellipse(self, pos2 + Vector2(0, 10), Vector2(11, 4), Color(0, 0, 0, 0.4))
		draw_circle(pos2, 11.0, Color(0.12, 0.13, 0.2))
		draw_arc(pos2, 11.0, 0, TAU, 20, Color(1.0, 0.45, 0.38), 1.5)
		load("res://scripts/gadget_icons.gd").draw(self, "guard_" + kind, pos2, 18.0, Color(1.0, 0.85, 0.75))     # (by path: scripts/web_loader.gd)
		draw_line(pos2 + (g["dir"] as Vector2) * 11.0, pos2 + (g["dir"] as Vector2) * 16.0, Color(1.0, 0.45, 0.38), 3.0)
		if not GuardTypes.can_see(self, g):
			Gfx.text_c(self, Gfx.bold(), pos2 + Vector2(10, -14), "z", 12, Color(0.8, 0.85, 1.0))
		return
	var pos: Vector2 = g["pos"]
	var dir: Vector2 = g["dir"]
	var step := sin(t * 14.0) * 2.5
	var side := Vector2(-dir.y, dir.x)
	Gfx.ellipse(self, pos + Vector2(0, 10), Vector2(11, 4), Color(0, 0, 0, 0.4))
	draw_circle(pos + Vector2(0, 8) + side * 4 + dir * step, 3.0, Color(0.08, 0.08, 0.12))
	draw_circle(pos + Vector2(0, 8) - side * 4 - dir * step, 3.0, Color(0.08, 0.08, 0.12))
	draw_circle(pos + Vector2(0, 2), 10, Color(0.18, 0.2, 0.32))
	draw_circle(pos + Vector2(0, -5), 7.5, Color(0.9, 0.72, 0.58))
	# cap with brim toward facing
	draw_circle(pos + Vector2(0, -8), 7.5, Color(0.15, 0.17, 0.28))
	draw_line(pos + Vector2(0, -6) + side * 6 + dir * 4, pos + Vector2(0, -6) - side * 6 + dir * 4, Color(0.1, 0.11, 0.18), 3.0)
	draw_circle(pos + Vector2(0, -10), 2.0, Gfx.GOLD)
	# flashlight
	draw_line(pos + dir * 6, pos + dir * 15, Color(0.3, 0.3, 0.35), 4.0)
	draw_circle(pos + dir * 15, 3, Color(1, 0.95, 0.7))


func _draw_camera(c: Dictionary, t: float) -> void:
	var pos: Vector2 = c["pos"]
	var ang: float = c["angle"]
	draw_circle(pos, 9, Color(0.18, 0.19, 0.24))
	var fwd := Vector2.from_angle(ang)
	var side := Vector2(-fwd.y, fwd.x)
	var body := PackedVector2Array([pos - fwd * 5 + side * 6, pos + fwd * 13 + side * 5,
		pos + fwd * 13 - side * 5, pos - fwd * 5 - side * 6])
	draw_colored_polygon(body, Color(0.82, 0.84, 0.9) if c["on"] else Color(0.35, 0.36, 0.4))
	draw_circle(pos + fwd * 13, 3.5, Color(0.1, 0.12, 0.2))
	var blink: bool = c["on"] and fmod(t, 1.0) < 0.5
	draw_circle(pos + fwd * 2, 2.2, Gfx.DANGER if blink else Color(0.3, 0.1, 0.1))


## Visual only: the 3D view's cached ray march (Heist3D.sight_ray), same answer as _ray_len.
var ray_override := Callable()


func _draw_cone(eye: Vector2, ang: float, fov: float, rng: float, col: Color) -> void:
	var n := 22
	var a0 := ang - fov / 2.0
	var far: Array = []
	for i in range(n + 1):
		var a := a0 + fov * i / n
		far.append(eye + Vector2.from_angle(a) * (ray_override.call(eye, a, rng) if ray_override.is_valid() else _ray_len(eye, a, rng)))
	var uvs := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	var c_in := Color(col, col.a * 1.6)
	var c_out := Color(col, col.a * 0.35)
	for i in range(n):
		draw_primitive(PackedVector2Array([eye, far[i], far[i + 1]]), PackedColorArray([c_in, c_out, c_out]), uvs)
	var edge := Color(col, minf(col.a * 3.0, 0.8))
	draw_line(eye, far[0], edge, 1.0)
	draw_line(eye, far[n], edge, 1.0)
	for i in range(n):
		draw_line(far[i], far[i + 1], Color(edge, edge.a * 0.6), 1.0)


## The co-op props on the tablet: small symbols, so the plan reads at a glance.
func _draw_coop(t: float) -> void:
	var ink := Color(0.85, 0.88, 0.95)
	for m in marks:           # evidence a guard found this loop (guards/guard_smarts.gd): an amber "?"
		if tick - int(m["tick"]) > 8 * 60:
			continue
		var mp: Vector2 = m["pos"]
		draw_circle(mp, 9.0, Color(0.12, 0.1, 0.06, 0.85))
		draw_arc(mp, 9.0, 0, TAU, 20, Color(Gfx.GOLD, 0.9), 1.5, true)
		Gfx.text_c(self, Gfx.bold(), mp + Vector2(0, 4), "?", 11, Gfx.GOLD)
	for dk in dualkeys:
		if not _known(dk["cell"]):
			continue
		var p := center(dk["cell"])
		var col := _ch_color(dk["ch"])
		Gfx.rrect(self, Rect2(p - Vector2(9, 9), Vector2(18, 18)), Color(0.12, 0.13, 0.17), 3, Color(col, 0.9), 1.5)
		draw_circle(p + Vector2(-2, 0), 3.5, Gfx.GOOD if latched.has(dk["ch"]) else Gfx.GOLD)
		draw_line(p + Vector2(1, 0), p + Vector2(7, 0), Gfx.GOLD, 2.0)
	for kp in keypads:
		if not _known(kp["cell"]):
			continue
		var p := center(kp["cell"])
		Gfx.rrect(self, Rect2(p - Vector2(8, 10), Vector2(16, 20)), Color(0.12, 0.13, 0.17), 3, Color(_ch_color(kp["ch"]), 0.9), 1.5)
		for i in 9:
			draw_circle(p + Vector2(-4 + (i % 3) * 4, -4 + (i / 3) * 4), 1.1, Gfx.GOOD if kp["solved"] else ink)
	for inf in infos:
		if not _known(inf["cell"]):
			continue
		var p := center(inf["cell"])
		var col := Color(0.35, 0.6, 1.0) if inf["kind"] == "monitor" else Color(1.0, 0.92, 0.35)
		draw_rect(Rect2(p - Vector2(8, 6), Vector2(16, 12)), Color(col, 0.85))
		draw_rect(Rect2(p - Vector2(8, 6), Vector2(16, 12)), Color(0, 0, 0, 0.5), false, 1.0)
		Gfx.text_c(self, Gfx.bold(), p + Vector2(0, 4), "#", 10, Color(0.05, 0.05, 0.08))
	for wh in wheels:
		if not _known(wh["cell"]):
			continue
		var p := center(wh["cell"])
		var col := _ch_color(wh["ch"])
		draw_circle(p, 11, Color(0.35, 0.25, 0.15))
		for i in 4:
			draw_line(p, p + Vector2.from_angle(i * PI / 2) * 26, Color(0.6, 0.45, 0.25), 3.0)
		var k: float = float(wh["progress"]) / maxf(float(wh["total"]), 1.0)
		draw_arc(p, 14, -PI / 2, -PI / 2 + TAU * (1.0 if wh["done"] else k), 32, Gfx.GOOD if wh["done"] else col, 3.0)
		Gfx.text_c(self, Gfx.bold(), p + Vector2(0, 4), "x%d" % wh["need"], 10, ink)
	for v in vents:
		if not _known(v["cell"]) and not (fog != null and fog.found.has(v["cell"])):
			continue
		if fog != null and fog.hidden(v["cell"]):
			continue
		if v.get("ledge", false):
			# a low wall: a brick strip with a cap, and a little "up" chevron on the low side
			var lc := center(v["cell"])
			draw_rect(Rect2(lc - Vector2(15, 15), Vector2(30, 30)), Color(0.55, 0.4, 0.32))
			draw_rect(Rect2(lc - Vector2(15, 15), Vector2(30, 30)), Color(0.82, 0.7, 0.55), false, 2.0)
			var up := Vector2(v["dir"])
			var fp := center(v["front"]) + up * 6.0
			draw_polyline(PackedVector2Array([fp - up * 4.0 + up.orthogonal() * 6.0, fp + up * 3.0, fp - up * 4.0 - up.orthogonal() * 6.0]),
				Color(1, 0.86, 0.45), 2.0)
			continue
		var p := center(v["front"]) - Vector2(v["dir"]) * (TILE * 0.5)
		draw_rect(Rect2(p - Vector2(8, 8), Vector2(16, 16)), Color(0.4, 0.42, 0.48))
		for i in 4:
			draw_line(p + Vector2(-7, -6 + i * 4), p + Vector2(7, -6 + i * 4), Color(0.08, 0.08, 0.1), 1.5)
	for dm in deadmen:
		if not _known(dm["cell"]):
			continue
		var p := center(dm["cell"])
		draw_circle(p, 12, Color(0.98, 0.78, 0.1))
		draw_circle(p, 9, Color(0.7, 0.18, 0.16) if not channels.get(dm["ch"], false) else _ch_color(dm["ch"]))
		if dm["tripped"]:
			draw_arc(p, 15, 0, TAU, 24, Color(Gfx.DANGER, 0.5 + 0.5 * sin(t * 10.0)), 2.0)
	dev.draw_tablet(self, t)
