class_name Devices
extends RefCounted
## The "unlock" devices of docs/DEVICES.md: mirror relays, twin palm scanners, keycard
## readers (and the card a guard carries), tape-loop terminals, breaker panels, relay
## buttons, radios, mail belts, cryptex rings and floor scales. Owned by a Level (level.dev). Pure sim: every decision is a function
## of the tick, the actors' inputs and positions, and the attempt seed (Level.h3), so a
## ghost replaying its inputs repeats exactly what it did, and every PC agrees (lockstep).
## Everything that matters goes into hash_parts() (world_hash).
##
## Generator contract: each device is one legend entry per cell (the same dicts as the
## level "legend"), or a spec in the level's "devices" list:
##   {"kind": "mirror", "cells": [[x, y], ...], "ch": 3, "params": {"rest": "/", "held": "\\"}}
## spec_to_legend() turns a spec into those entries. plan_for() is the solver helper the
## generator's validation bot calls.

const KINDS := ["emitter", "mirror", "receiver", "twin", "reader", "tape", "fuse", "fusemap", "relay", "radio",
	"belt", "cryptex", "cryptex_sight", "scale"]
## set into a wall line: used from the open side (Level._mount)
const WALL_KINDS := ["emitter", "receiver", "twin", "reader", "tape", "fuse", "fusemap", "relay", "radio", "cryptex", "cryptex_sight"]
const REACH := 1.45         # tiles: how close you stand to work a device
const BEAM_MAX := 96        # cells a beam may cross (stops a mirror loop from spinning forever)
const LIFT_R := 1.25        # tiles: a pickpocket's reach behind a guard
const LIFT_BEHIND := -0.2   # dot(guard facing, guard -> you) below this = behind him
const DIRS := {"N": Vector2i(0, -1), "E": Vector2i(1, 0), "S": Vector2i(0, 1), "W": Vector2i(-1, 0)}
const BODY_W := 2           # floor scale: what one body weighs (live or echo)
const CRATE_W := 4
const ITEM_W := {"loot": 2, "gold": 2, "gem": 1}   # everything else weighs nothing on a scale

var lv                      # Level (untyped: Level also references Devices)
var emitters: Array = []    # {cell, dir}
var mirrors: Array = []     # {cell, rest, held, spring, turned, flip}
var receivers: Array = []   # {cell, ch, lit}
var beams: Array = []       # per emitter, this tick: {"cells": [Vector2i], "end": Vector2, "stop": "wall"|"body"|"receiver"|..}
var twins: Array = []       # {cell, ch, window, last, who, by}
var readers: Array = []     # {cell, ch, hold, timer, guard, valid, lift}
var cards: Array = []       # the keycard each card-carrying guard has: item Dictionaries (also in level.items)
var tapes: Array = []       # {cell, ch, hack, loop, progress, timer}
var fuses: Array = []       # {cell, group, ch, cut, k, want, up}
var fusemaps: Array = []    # {cell, group}
var breakers := {}          # group -> {ch, cut, timer, trips}
var relays: Array = []      # {cell, ch, order, gap, seconds}
var chains := {}            # relay ch -> {n, stage, last, timer, seconds, done}
var radios: Array = []      # {cell, front, range, on, plays}
var belts := {}             # cell -> {cell, dir, slot, ch, speed (px / tick), end}: mail belt cells
var rings: Array = []       # cryptex rings: {cell, group, ch, k, pos, last, want, by}
var cryptexes := {}         # group -> {ch, back, n, notches, done}
var sights: Array = []      # cryptex sight glasses: {cell, group}
var scale_at := {}          # floor-scale cell -> group
var scales := {}            # group -> {ch, max, min, grace, alarm, weight, over, tripped, cells}


func _init(level) -> void:
	lv = level


static func is_kind(kind: String) -> bool:
	return kind in KINDS


# ---------------------------------------------------------------- loading

## A generator spec -> [[cell, legend info], ...] (one entry per cell, like map chars).
## {"kind", "cells": [[x, y]...], "ch" or "links": [ch], "params": {...}, "crew": [min, max]}
static func spec_to_legend(spec: Dictionary) -> Array:
	var info: Dictionary = (spec.get("params", {}) as Dictionary).duplicate(true)
	info["type"] = String(spec.get("kind", spec.get("type", "")))
	if spec.has("ch"):
		info["ch"] = spec["ch"]
	elif spec.has("links"):
		var l = spec["links"]
		info["ch"] = (l[0] if (l as Array).size() == 1 else l) if l is Array else l
	if spec.has("crew"):
		info["crew"] = spec["crew"]
	var out: Array = []
	var cells: Array = spec.get("cells", [])
	for i in cells.size():
		var e: Dictionary = info.duplicate(true)
		if info["type"] == "relay" and not info.has("order"):
			e["order"] = i + 1          # relay buttons listed in order
		if info["type"] == "belt" and not info.has("dir") and cells.size() > 1:
			# the belt runs along the listed cells; the last one is the drop tray
			var j := i if i + 1 < cells.size() else i - 1
			e["dir"] = [clampi(int(cells[j + 1][0]) - int(cells[j][0]), -1, 1), clampi(int(cells[j + 1][1]) - int(cells[j][1]), -1, 1)]
			if i + 1 == cells.size():
				e["end"] = true
		if info["type"] == "scale" and not info.has("group") and not cells.is_empty():
			e["group"] = "scale@%d,%d" % [int(cells[0][0]), int(cells[0][1])]
		out.append([Vector2i(int(cells[i][0]), int(cells[i][1])), e])
	return out


static func _dir(v, fallback: Vector2i) -> Vector2i:
	if v is String and DIRS.has(String(v).to_upper()):
		return DIRS[String(v).to_upper()]
	if v is Array and (v as Array).size() == 2:
		return Vector2i(clampi(int(v[0]), -1, 1), clampi(int(v[1]), -1, 1))
	return fallback


## Adds one legend cell. Called from Level._add_legend after mounting. ch = first channel.
func add(cell: Vector2i, info: Dictionary, ch: int) -> void:
	var kind: String = info["type"]
	var sides: Array = lv.mounted.get(cell, [])
	var open_side: Vector2i = sides[0] if not sides.is_empty() else Vector2i(0, 1)
	match kind:
		"emitter":
			emitters.append({"cell": cell, "dir": _dir(info.get("dir", null), open_side)})
			if sides.is_empty():
				lv._solid[cell] = true
		"mirror":
			mirrors.append({"cell": cell, "rest": String(info.get("rest", "/")), "held": String(info.get("held", "\\")),
				"spring": bool(info.get("spring", true)) and not bool(info.get("fixed", false)),
				"fixed": bool(info.get("fixed", false)), "turned": false, "flip": false})
			lv._solid[cell] = true
		"receiver":
			receivers.append({"cell": cell, "ch": ch, "lit": false})
			if sides.is_empty():
				lv._solid[cell] = true
		"twin":
			twins.append({"cell": cell, "ch": ch, "window": int(float(info.get("window", 0.75)) * 60),
				"last": -9999, "who": "", "by": -1})
			if sides.is_empty():
				lv._solid[cell] = true
			lv.latch_chs[ch] = true
		"reader":
			readers.append({"cell": cell, "ch": ch, "hold": int(float(info.get("seconds", 6.0)) * 60), "timer": 0,
				"guard": int(info.get("guard", 0)), "valid": int(float(info.get("valid", 20.0)) * 60),
				"lift": int(float(info.get("lift", 0.6)) * 60), "held": bool(info.get("hold", false)), "on": false})
			if sides.is_empty():
				lv._solid[cell] = true
		"tape":
			tapes.append({"cell": cell, "ch": ch, "hack": maxi(1, int(float(info.get("hack", 2.0)) * 60)),
				"loop": int(float(info.get("loop", 12.0)) * 60), "progress": 0, "timer": 0})
			if sides.is_empty():
				lv._solid[cell] = true
		"fuse":
			var grp := String(info.get("group", "fuse%d" % ch))
			if not breakers.has(grp):
				breakers[grp] = {"ch": ch, "cut": int(float(info.get("cut", 8.0)) * 60), "timer": 0, "trips": 0, "n": 0}
			var k: int = breakers[grp]["n"]
			breakers[grp]["n"] = k + 1
			fuses.append({"cell": cell, "group": grp, "ch": breakers[grp]["ch"], "k": k, "want": false, "up": false})
		"fusemap":
			fusemaps.append({"cell": cell, "group": String(info.get("group", "fuse%d" % ch))})
			if sides.is_empty():
				lv._solid[cell] = true
		"relay":
			relays.append({"cell": cell, "ch": ch, "order": int(info.get("order", 1)), "gap": int(float(info.get("gap", 1.5)) * 60)})
			if sides.is_empty():
				lv._solid[cell] = true
			if not chains.has(ch):
				chains[ch] = {"n": 0, "stage": 0, "last": -9999, "timer": 0, "seconds": int(float(info.get("seconds", 0.0)) * 60), "done": false}
			chains[ch]["n"] = maxi(int(chains[ch]["n"]), int(info.get("order", 1)))
			if int(chains[ch]["seconds"]) == 0:
				lv.latch_chs[ch] = true
		"radio":
			var front := cell + open_side
			if sides.is_empty():
				lv._solid[cell] = true
				for d in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
					if lv.tile_at(cell + d) == Level.FLOOR:
						front = cell + d
						break
			radios.append({"cell": cell, "front": front, "range": float(info.get("range", 7.0)) * Level.TILE, "on": false, "plays": 0,
				"play": int(float(info.get("play", 15.0)) * 60), "timer": 0})
		"belt":
			# a belt cell set into a wall is a slot: people and sight stop at it, the belt goes through
			var slot: bool = lv.tile_at(cell) == Level.WALL or bool(info.get("slot", false))
			if slot:
				lv.grid[cell.y][cell.x] = Level.WALL
			belts[cell] = {"cell": cell, "dir": _dir(info.get("dir", null), Vector2i(1, 0)), "slot": slot,
				"ch": ch if info.has("ch") else 0, "speed": float(info.get("speed", 3.0)) * Level.TILE / 60.0,
				"end": bool(info.get("end", false))}
		"cryptex":
			var grp := String(info.get("group", "cryptex%d" % ch))
			if not cryptexes.has(grp):
				cryptexes[grp] = {"ch": ch, "back": maxi(30, int(float(info.get("back", 5.0)) * 60)), "n": 0,
					"notches": clampi(int(info.get("notches", 6)), 3, 9), "done": false}
			var k: int = cryptexes[grp]["n"]
			cryptexes[grp]["n"] = k + 1
			rings.append({"cell": cell, "group": grp, "ch": cryptexes[grp]["ch"], "k": k, "pos": 0, "last": -9999, "want": 1, "by": ""})
			if sides.is_empty():
				lv._solid[cell] = true
		"cryptex_sight":
			sights.append({"cell": cell, "group": String(info.get("group", "cryptex%d" % ch))})
			if sides.is_empty():
				lv._solid[cell] = true
		"scale":
			var grp := String(info.get("group", "scale%d" % ch))
			if not scales.has(grp):
				scales[grp] = {"ch": ch if info.has("ch") else 0, "max": int(info.get("max", 3)), "min": int(info.get("min", 0)),
					"grace": int(float(info.get("grace", 0.25)) * 60), "alarm": bool(info.get("alarm", true)),
					"weight": 0, "over": 0, "tripped": false, "cells": []}
			scales[grp]["cells"].append(cell)
			scale_at[cell] = grp


## After the whole map and the guards are loaded: seeded fuse patterns, guards' keycards.
func finish() -> void:
	for grp in breakers:
		var any := false
		for f in fuses:
			if f["group"] == grp:
				f["want"] = (Level.h3(lv.level_seed, "fuse:" + String(grp), int(f["k"])) >> 4) & 1 == 1
				any = any or f["want"]
		if not any:      # all-down is the resting state: the pattern always needs at least one up
			for f in fuses:
				if f["group"] == grp:
					f["want"] = true
					break
	for r in rings:
		var cx: Dictionary = cryptexes[r["group"]]
		r["want"] = ring_want(lv.level_seed, r["group"], int(r["k"]), int(cx["notches"]))
	var given := {}
	for r in readers:
		var gi: int = r["guard"]
		if given.has(gi) or gi < 0 or gi >= lv.guards.size():
			continue
		given[gi] = true
		var it: Dictionary = lv._make_item("card", Level.cell_of(lv.guards[gi]["pos"]))
		it["guard"] = gi
		it["home_guard"] = gi
		it["dead_at"] = -1
		it["valid"] = r["valid"]
		it["lift"] = r["lift"]
		lv.items.append(it)
		cards.append(it)
		lv.guards[gi]["lift_n"] = 0
		lv.guards[gi]["lift_by"] = -1


func reset() -> void:
	for m in mirrors:
		m["turned"] = false
		m["flip"] = false
	for r in receivers:
		r["lit"] = false
	for t in twins:
		t["last"] = -9999
		t["who"] = ""
		t["by"] = -1
	for r in readers:
		r["timer"] = 0
		r["on"] = false
	for c in cards:
		c["guard"] = c["home_guard"]
		c["dead_at"] = -1
	for g in lv.guards:
		if g.has("lift_n"):
			g["lift_n"] = 0
			g["lift_by"] = -1
	for t in tapes:
		t["progress"] = 0
		t["timer"] = 0
	for f in fuses:
		f["up"] = false
	for grp in breakers:
		breakers[grp]["timer"] = 0
		breakers[grp]["trips"] = 0
	for ch in chains:
		chains[ch]["stage"] = 0
		chains[ch]["last"] = -9999
		chains[ch]["timer"] = 0
		chains[ch]["done"] = false
	for r in radios:
		r["on"] = false
		r["plays"] = 0
		r["timer"] = 0
	for r in rings:
		r["pos"] = 0
		r["last"] = -9999
		r["by"] = ""
	for grp in cryptexes:
		cryptexes[grp]["done"] = false
	for grp in scales:
		var sg: Dictionary = scales[grp]
		sg["weight"] = 0
		sg["over"] = 0
		sg["tripped"] = false
	beams = []


# ---------------------------------------------------------------- queries

func _near(a, c: Vector2i, tiles := REACH) -> bool:
	return a.position.distance_to(Level.center(c)) <= tiles * Level.TILE


func _free(a) -> bool:
	return not a.cuffed and a.climb == 0 and not a.tablet


func breaker_on(grp: String) -> bool:
	return breakers.has(grp) and int(breakers[grp]["timer"]) > 0


## Any power cut running (the 3D lights dim). Visual helper.
func power_cut() -> bool:
	for grp in breakers:
		if int(breakers[grp]["timer"]) > 0:
			return true
	return false


## The notch a cryptex ring must show (1..notches-1: the resting notch 0 never opens it).
## A pure function of the attempt seed, so the solver and every PC agree, and a group's
## answer stays the same for the whole attempt (an echo still turns it right).
static func ring_want(seed: int, grp: String, k: int, notches: int) -> int:
	return 1 + (Level.h3(seed, "cryptex:" + grp, k) >> 3) % maxi(1, notches - 1)


## What an item (or nothing) weighs on a floor scale.
static func item_weight(it) -> int:
	if it == null:
		return 0
	return int(ITEM_W.get(String(it.get("kind", "")), 0))


func card_live(it) -> bool:
	return it != null and it.get("kind", "") == "card" and int(it.get("dead_at", -1)) > lv.tick


func _mirror_at(c: Vector2i) -> Variant:
	for m in mirrors:
		if m["cell"] == c:
			return m
	return null


func _receiver_at(c: Vector2i) -> Variant:
	for r in receivers:
		if r["cell"] == c:
			return r
	return null


## Orientation a mirror shows this tick: "/", "\\", "o" (pass straight) or "x" (blocks).
static func face(m: Dictionary) -> String:
	return String(m["held"] if m["turned"] != m["flip"] else m["rest"])


static func reflect(d: Vector2i, o: String) -> Vector2i:
	match o:
		"/": return Vector2i(-d.y, -d.x)
		"\\": return Vector2i(d.y, d.x)
		"x": return Vector2i.ZERO
	return d


# ---------------------------------------------------------------- per tick

## Called by Level._update_world before doors / lasers / cameras read the channels.
func update(actors: Array) -> void:
	var t: int = lv.tick
	# mirrors: a spring mirror is turned while anyone holds E within reach
	for m in mirrors:
		m["turned"] = false
		if m["spring"]:
			for a in actors:
				if a.use_held and _free(a) and _near(a, m["cell"]):
					m["turned"] = true
					break
	_trace_beams(actors)
	for r in receivers:
		if r["lit"]:
			lv.channels[r["ch"]] = true
	# twin palm scanners: every slot of the channel touched within the window, by distinct
	# bodies of the SAME person (you and your echo)
	var tg := {}
	for tw in twins:
		if not tg.has(tw["ch"]):
			tg[tw["ch"]] = []
		tg[tw["ch"]].append(tw)
	for ch in tg:
		if lv.latched.has(ch) or (tg[ch] as Array).size() < 2:
			continue
		var lo := 1 << 30
		var hi := -(1 << 30)
		var who := ""
		var ok := true
		var bys := {}
		for tw in tg[ch]:
			lo = mini(lo, int(tw["last"]))
			hi = maxi(hi, int(tw["last"]))
			if who == "":
				who = tw["who"]
			ok = ok and tw["who"] == who and tw["who"] != "" and not bys.has(tw["by"])
			bys[tw["by"]] = true
		if ok and lo >= 0 and hi - lo <= int(tg[ch][0]["window"]):
			lv.latched[ch] = true
			lv.events.append("Two palms, one print: %s and %s's echo opened the scanner lock" % [who, who])
			lv.sounds.append(["clunk", Level.center(tg[ch][0]["cell"])])
	# keycards: lifted off the back of a guard (hold E behind him), dead after "valid" s
	for c in cards:
		var gi: int = c["guard"]
		if gi < 0:
			continue
		if gi >= lv.guards.size():     # the guard is gone (editor / test removed him): the card drops where it was
			c["guard"] = -1
			continue
		var g: Dictionary = lv.guards[gi]
		c["pos"] = g["pos"] - (g["dir"] as Vector2) * 9.0
		var by := -1
		var cur: int = g["lift_by"]
		if cur >= 0 and cur < actors.size() and _lifting(actors[cur], g):
			by = cur
		if by < 0:
			for i in actors.size():
				if _lifting(actors[i], g):
					by = i
					break
		if by != cur:
			g["lift_n"] = 0
		g["lift_by"] = by
		if by < 0:
			continue
		g["lift_n"] = int(g["lift_n"]) + 1
		if int(g["lift_n"]) >= int(c["lift"]):
			var a = actors[by]
			c["guard"] = -1
			c["carrier"] = a
			c["got"] = t
			c["dead_at"] = t + int(c["valid"])
			a.held = c
			g["lift_n"] = 0
			g["lift_by"] = -1
			lv.events.append("%s lifted the guard's keycard" % a.tag)
			lv.sounds.append(["grab", a.position])
	for r in readers:
		r["on"] = false
		if r["held"]:     # hold mode: on while a live card is held against it (hold E)
			for a in actors:
				if a.use_held and _free(a) and card_live(a.held) and _near(a, r["cell"]):
					r["on"] = true
					break
		if r["timer"] > 0:
			r["on"] = true
			r["timer"] -= 1
		if r["on"]:
			lv.channels[r["ch"]] = true
	# tape loops: hold E for "hack" s, then the cameras on that channel replay old footage for "loop" s
	for tp in tapes:
		var held := false
		for a in actors:
			if a.use_held and _free(a) and _near(a, tp["cell"]):
				held = true
				break
		if held:
			tp["progress"] = int(tp["progress"]) + 1
			if tp["progress"] >= tp["hack"]:
				tp["progress"] = 0
				if tp["timer"] <= 0:
					lv.events.append("The cameras are looping old footage")
				tp["timer"] = tp["loop"]
				lv.sounds.append(["tape", Level.center(tp["cell"])])
		else:
			tp["progress"] = 0
		if tp["timer"] > 0:
			lv.channels[tp["ch"]] = true
			tp["timer"] -= 1
			if tp["timer"] == 0:
				lv.sounds.append(["tape_end", Level.center(tp["cell"])])
	# breakers: the right fuses up -> the breaker trips: power cut for "cut" s, fuses fall back
	for grp in breakers:
		var b: Dictionary = breakers[grp]
		if b["timer"] > 0:
			lv.channels[b["ch"]] = true
			b["timer"] -= 1
			if b["timer"] == 0:
				lv.events.append("The power is back on")
				lv.sounds.append(["power_on", _group_pos(grp)])
			continue
		var match_all := true
		for f in fuses:
			if f["group"] == grp and f["up"] != f["want"]:
				match_all = false
		if match_all:
			b["timer"] = b["cut"]
			b["trips"] = int(b["trips"]) + 1
			lv.channels[b["ch"]] = true
			for f in fuses:
				if f["group"] == grp:
					f["up"] = false
			lv.events.append("The breaker tripped: lights out!")
			lv.sounds.append(["power_off", _group_pos(grp)])
	# relay chains: a stalled chain goes dark; a finished timed one runs its timer
	for ch in chains:
		var cn: Dictionary = chains[ch]
		if cn["timer"] > 0:
			lv.channels[ch] = true
			cn["timer"] -= 1
		elif cn["stage"] > 0 and not cn["done"] and t - int(cn["last"]) > _gap_of(ch, int(cn["stage"]) + 1):
			cn["stage"] = 0
			lv.events.append("Too slow: start again at switch 1, or let an echo press one of them")
			lv.sounds.append(["relay_fail", _relay_pos(ch, 1)])
	# cryptex rings: each springs back to its rest notch `back` s after its last turn; the
	# lock rolls open when every ring of a group shows its notch at the same moment
	for grp in cryptexes:
		var cx: Dictionary = cryptexes[grp]
		var all := true
		for r in rings:
			if r["group"] != grp:
				continue
			if int(r["pos"]) != 0 and t - int(r["last"]) > int(cx["back"]) and not cx["done"]:
				r["pos"] = 0
				lv.sounds.append(["ring_back", Level.center(r["cell"])])
			if int(r["pos"]) != int(r["want"]):
				all = false
		if all and not cx["done"] and int(cx["n"]) > 0:
			cx["done"] = true
			lv.latched[cx["ch"]] = true
			lv.events.append("The rings lined up: the cryptex rolled open")
			lv.sounds.append(["clunk", _ring_pos(grp)])
		if cx["done"]:
			lv.channels[cx["ch"]] = true
	# floor scales: bodies (live or echo), what they carry, loose loot and crates on the plates.
	# Over the limit for longer than `grace` and it tips: the alarm (and its channel drops).
	_weigh(actors)
	# radios: a guard who has walked over and looked switches it off
	for r in radios:
		if not r["on"]:
			continue
		r["timer"] = int(r["timer"]) - 1
		if r["timer"] <= 0:      # the song ends (a guard who can't get there doesn't wait forever)
			r["on"] = false
			lv.sounds.append(["radio_off", Level.center(r["cell"])])
			continue
		for g in lv.guards:
			if g["state"] == Level.G_LOOK and (g["pos"] as Vector2).distance_to(Level.center(r["cell"])) <= 1.7 * Level.TILE:
				r["on"] = false
				lv.events.append("The guard switched the radio off")
				lv.sounds.append(["radio_off", Level.center(r["cell"])])
				break


func _weigh(actors: Array) -> void:
	if scales.is_empty():
		return
	var w := {}
	for grp in scales:
		w[grp] = 0
	for a in actors:
		if a.climb == 0 and scale_at.has(a.cell()):
			w[scale_at[a.cell()]] += BODY_W + item_weight(a.held)
	for it in lv.items:
		if it["gone"] or it["carrier"] != null or float(it["fly"]) > 0.0 or int(it.get("guard", -1)) >= 0:
			continue
		var c := Level.cell_of(it["pos"])
		if scale_at.has(c):
			w[scale_at[c]] += item_weight(it)
	for cr in lv.crates:
		if not cr["gone"] and scale_at.has(Level.cell_of(cr["pos"])):
			w[scale_at[Level.cell_of(cr["pos"])]] += CRATE_W
	for grp in scales:
		var sg: Dictionary = scales[grp]
		sg["weight"] = w[grp]
		if sg["tripped"]:
			continue
		if int(sg["weight"]) > int(sg["max"]):
			sg["over"] = int(sg["over"]) + 1
			if int(sg["over"]) == 1:
				lv.sounds.append(["scale_creak", Level.center(sg["cells"][0])])
			if int(sg["over"]) > int(sg["grace"]):
				sg["tripped"] = true
				lv.sounds.append(["scale_tip", Level.center(sg["cells"][0])])
				if sg["alarm"]:
					lv._call_police(_scale_pos(grp), "The floor scale tipped.")
				else:
					lv.events.append("The floor scale tipped")
				continue
		else:
			sg["over"] = 0
		if int(sg["ch"]) > 0 and int(sg["weight"]) >= int(sg["min"]):
			lv.channels[sg["ch"]] = true


## Mail belts (Level._update_world, after the items moved): a loose item lying on a running
## belt cell rides it, through wall slots, to the drop tray at the end. Bodies don't ride.
func move_items() -> void:
	if belts.is_empty():
		return
	for it in lv.items:
		if it["gone"] or it["carrier"] != null or float(it["fly"]) > 0.0 or it["locked"] or int(it.get("guard", -1)) >= 0:
			continue
		var c := Level.cell_of(it["pos"])
		var b = belts.get(c)
		if b == null or (int(b["ch"]) > 0 and not lv.channels.get(b["ch"], false)):
			continue
		var d: Vector2i = b["dir"]
		var spd: float = b["speed"]
		var cc := Level.center(c)
		var p: Vector2 = it["pos"]
		var along := Vector2(d)
		var off := p - cc
		var nb = belts.get(c + d)
		if not b["end"] and nb != null:
			p -= (off - along * off.dot(along)).limit_length(spd)    # drift to the middle of the belt
			p += along * spd
		else:
			p = p.move_toward(cc, spd)                                 # the tray: it comes to rest
			if p == cc and it["pos"] != cc:
				lv.sounds.append(["chute", cc])
		it["pos"] = p


func belt_running(b: Dictionary) -> bool:
	return int(b["ch"]) <= 0 or lv.channels.get(b["ch"], false)


func _ring_pos(grp: String) -> Vector2:
	for r in rings:
		if r["group"] == grp:
			return Level.center(r["cell"])
	return Vector2.ZERO


func _scale_pos(grp: String) -> Vector2:
	var cs: Array = scales[grp]["cells"]
	var p := Vector2.ZERO
	for c in cs:
		p += Level.center(c)
	return p / maxf(1.0, cs.size())


func _lifting(a, g: Dictionary) -> bool:
	if not a.use_held or not _free(a) or a.held != null:
		return false
	var to: Vector2 = a.position - g["pos"]
	if to.length() > LIFT_R * Level.TILE or to.length() < 1.0:
		return false
	return (g["dir"] as Vector2).dot(to.normalized()) < LIFT_BEHIND and lv._reach(a.position, g["pos"])


func _gap_of(ch: int, order: int) -> int:
	for r in relays:
		if r["ch"] == ch and r["order"] == order:
			return r["gap"]
	return 90


func _relay_pos(ch: int, order: int) -> Vector2:
	for r in relays:
		if r["ch"] == ch and r["order"] == order:
			return Level.center(r["cell"])
	return Vector2.ZERO


func _group_pos(grp: String) -> Vector2:
	for f in fuses:
		if f["group"] == grp:
			return Level.center(f["cell"])
	return Vector2.ZERO


## The cells every beam crosses with every spring mirror at rest (held = false) or turned
## (held = true), ignoring bodies, crates and doors. For solvers and generators.
func static_beam(held: bool) -> Array:
	var out: Array = []
	for e in emitters:
		var d: Vector2i = e["dir"]
		var c: Vector2i = e["cell"]
		var seen := {}
		for i in BEAM_MAX:
			c += d
			if _receiver_at(c) != null:
				out.append(c)
				break
			var m = _mirror_at(c)
			if m != null:
				var key := "%d,%d,%d,%d" % [c.x, c.y, d.x, d.y]
				if seen.has(key):
					break
				seen[key] = true
				out.append(c)
				d = reflect(d, String(m["held"] if held and m["spring"] else m["rest"]))
				if d == Vector2i.ZERO:
					break
				continue
			if lv.tile_at(c) == Level.WALL or lv._solid.has(c):
				break
			out.append(c)
	return out


## A beam from every emitter: straight through floor, turned by mirrors, stopped by walls,
## shut doors, crates and bodies (live or echo). It lights the receiver it reaches.
func _trace_beams(actors: Array) -> void:
	beams = []
	for r in receivers:
		r["lit"] = false
	var bodies := {}
	for a in actors:
		if a.climb == 0:
			bodies[a.cell()] = true
	for e in emitters:
		var cells: Array = []
		var d: Vector2i = e["dir"]
		var c: Vector2i = e["cell"]
		var stop := "wall"
		var seen := {}
		for i in BEAM_MAX:
			c += d
			var rc = _receiver_at(c)
			if rc != null:
				rc["lit"] = true
				cells.append(c)
				stop = "receiver"
				break
			var m = _mirror_at(c)
			if m != null:
				cells.append(c)
				var key := Vector4i(c.x, c.y, d.x, d.y)
				if seen.has(key):
					stop = "loop"
					break
				seen[key] = true
				d = reflect(d, face(m))
				if d == Vector2i.ZERO:
					stop = "mirror"
					break
				continue
			if lv.tile_at(c) == Level.WALL or lv._closed(c):
				stop = "wall"
				break
			if lv._crate_cells.has(c):
				stop = "crate"
				cells.append(c)
				break
			cells.append(c)
			if bodies.has(c):
				stop = "body"
				break
		beams.append({"from": e["cell"], "dir": e["dir"], "cells": cells, "stop": stop})


# ---------------------------------------------------------------- E key

## E press on one of these devices. "" = not near any (Level.interact carries on).
func interact(a) -> String:
	var t: int = lv.tick
	var held = a.held
	for r in readers:
		if _near(a, r["cell"]):
			if held != null and held["kind"] == "card":
				if r["held"]:
					return "hold"
				if card_live(held):
					r["timer"] = r["hold"]
					lv.events.append("%s swiped the keycard" % a.tag)
					lv.sounds.append(["swipe", Level.center(r["cell"])])
					return "swipe"
				lv.events.append("%s's keycard was refused: security cancelled it" % a.tag)
				lv.sounds.append(["code_bad", Level.center(r["cell"])])
				return "card dead"
			if held == null:
				lv.sounds.append(["beep", Level.center(r["cell"])])
				return "reader"
	for tw in twins:
		if _near(a, tw["cell"]) and held == null:
			tw["last"] = t
			tw["who"] = a.player
			tw["by"] = lv._actors.find(a)
			lv.sounds.append(["palm", Level.center(tw["cell"])])
			return "palm scan"
	for rl in relays:
		if _near(a, rl["cell"], 1.2):
			_press_relay(a, rl)
			return "relay"
	for r in rings:
		if _near(a, r["cell"], 1.2):
			var cx: Dictionary = cryptexes[r["group"]]
			if cx["done"]:
				lv.sounds.append(["beep", Level.center(r["cell"])])
				return "ring"
			r["pos"] = (int(r["pos"]) + 1) % int(cx["notches"])
			r["last"] = t
			r["by"] = a.player
			lv.sounds.append(["ring", Level.center(r["cell"])])
			return "ring"
	for f in fuses:
		if _near(a, f["cell"], 1.15):
			f["up"] = not f["up"]
			lv.sounds.append(["fuse", Level.center(f["cell"])])
			return "fuse"
	for r in radios:
		if _near(a, r["cell"]):
			r["on"] = not r["on"]
			if r["on"]:
				r["plays"] = int(r["plays"]) + 1
				r["timer"] = r["play"]
				lv.events.append("%s switched the radio on" % a.tag)
			lv.sounds.append(["radio_on" if r["on"] else "radio_off", Level.center(r["cell"])])
			return "radio"
	for m in mirrors:
		if _near(a, m["cell"]) and not m["fixed"]:
			if not m["spring"]:
				m["flip"] = not m["flip"]
				lv.sounds.append(["mirror", Level.center(m["cell"])])
				return "mirror turn"
			return "hold"
	for tp in tapes:
		if _near(a, tp["cell"]):
			return "hold"
	for c in cards:
		if c["guard"] >= 0 and c["guard"] < lv.guards.size() and held == null and _lifting_pose(a, lv.guards[c["guard"]]):
			return "hold"
	return ""


func _lifting_pose(a, g: Dictionary) -> bool:
	var to: Vector2 = a.position - g["pos"]
	return to.length() <= LIFT_R * Level.TILE and to.length() >= 1.0 and (g["dir"] as Vector2).dot(to.normalized()) < LIFT_BEHIND


func _press_relay(a, rl: Dictionary) -> void:
	var ch: int = rl["ch"]
	var cn: Dictionary = chains[ch]
	var t: int = lv.tick
	var pos := Level.center(rl["cell"])
	if cn["done"] or cn["timer"] > 0:
		lv.sounds.append(["beep", pos])
		return
	var o: int = rl["order"]
	if o == int(cn["stage"]) + 1 and (o == 1 or t - int(cn["last"]) <= int(rl["gap"])):
		cn["stage"] = o
		cn["last"] = t
		if o >= int(cn["n"]):
			cn["stage"] = 0
			if int(cn["seconds"]) > 0:
				cn["timer"] = cn["seconds"]
			else:
				cn["done"] = true
				lv.latched[ch] = true
			lv.events.append("%s pressed the last switch in time: it's open!" % a.tag)
			lv.sounds.append(["relay_ok", pos])
		else:
			lv.sounds.append(["relay", pos])
		return
	# out of order (or too late): the chain drops; a "1" starts a new one
	cn["stage"] = 1 if o == 1 else 0
	cn["last"] = t
	if o != 1:
		lv.events.append("%s pressed switch %d too early: switch 1 comes first" % [a.tag, o])
	lv.sounds.append(["relay" if o == 1 else "relay_fail", pos])


## What E would do here, for the prompt (mirrors interact()). {} when nothing.
func info(a) -> Dictionary:
	var held = a.held
	for r in readers:
		if _near(a, r["cell"]) and (held == null or held["kind"] == "card"):
			if held != null:
				if r["held"]:
					return {"verb": "hold the keycard to the reader" + ("" if card_live(held) else " (dead)"), "icon": "card",
						"pos": Level.center(r["cell"]), "cell": r["cell"], "hold": true}
				return {"verb": "swipe the keycard" if card_live(held) else "swipe the keycard (dead)", "icon": "card",
					"pos": Level.center(r["cell"]), "cell": r["cell"]}
			return {"verb": "card reader (needs a keycard)", "icon": "card", "pos": Level.center(r["cell"]), "cell": r["cell"]}
	for tw in twins:
		if _near(a, tw["cell"]) and held == null:
			return {"verb": "press your palm on the scanner", "icon": "palm", "pos": Level.center(tw["cell"]), "cell": tw["cell"]}
	for rl in relays:
		if _near(a, rl["cell"], 1.2):
			return {"verb": "press relay switch %d" % rl["order"], "icon": "relay", "pos": Level.center(rl["cell"]), "cell": rl["cell"]}
	for r in rings:
		if _near(a, r["cell"], 1.2):
			return {"verb": "turn the ring", "icon": "ring", "pos": Level.center(r["cell"]), "cell": r["cell"]}
	for f in fuses:
		if _near(a, f["cell"], 1.15):
			return {"verb": "flip the fuse " + ("down" if f["up"] else "up"), "icon": "fuse", "pos": Level.center(f["cell"]), "cell": f["cell"]}
	for r in radios:
		if _near(a, r["cell"]):
			return {"verb": "switch the radio " + ("off" if r["on"] else "on"), "icon": "radio", "pos": Level.center(r["cell"]), "cell": r["cell"]}
	for m in mirrors:
		if _near(a, m["cell"]) and not m["fixed"]:
			if m["spring"]:
				return {"verb": "turn the mirror", "icon": "mirror", "pos": Level.center(m["cell"]), "cell": m["cell"], "hold": true}
			return {"verb": "turn the mirror", "icon": "mirror", "pos": Level.center(m["cell"]), "cell": m["cell"]}
	for tp in tapes:
		if _near(a, tp["cell"]):
			return {"verb": "loop the camera footage (hold)", "icon": "tape", "pos": Level.center(tp["cell"]), "cell": tp["cell"], "hold": true}
	for c in cards:
		if c["guard"] >= 0 and c["guard"] < lv.guards.size() and held == null and _lifting_pose(a, lv.guards[c["guard"]]):
			return {"verb": "lift his keycard (hold)", "icon": "card", "pos": c["pos"], "hold": true}
	return {}


## HUD "n / need" chip for devices that need more people at once.
func coop_need(a, actors: Array) -> Vector2i:
	for tw in twins:
		if lv.latched.has(tw["ch"]) or not _near(a, tw["cell"]) or lv.tick - int(tw["last"]) > 60:
			continue
		var n := 0
		var total := 0
		for o in twins:
			if o["ch"] == tw["ch"]:
				total += 1
				if lv.tick - int(o["last"]) <= int(o["window"]) and o["who"] == tw["who"]:
					n += 1
		return Vector2i(maxi(n, 1), total)
	for rl in relays:
		var cn: Dictionary = chains[rl["ch"]]
		if _near(a, rl["cell"], 1.2) and not cn["done"] and int(cn["stage"]) > 0:
			return Vector2i(int(cn["stage"]), int(cn["n"]))
	for r in rings:
		var cx: Dictionary = cryptexes[r["group"]]
		if cx["done"] or not _near(a, r["cell"], 1.2) or int(r["pos"]) == 0:
			continue
		var n := 0
		for o in rings:
			if o["group"] == r["group"] and int(o["pos"]) != 0:
				n += 1
		return Vector2i(n, int(cx["n"]))     # how many rings are turned (not whether they're right)
	return Vector2i.ZERO


## Hold progress 0..1 at the device `a` is working (tape hack, card lift), or -1.
func hold_progress(a) -> float:
	for tp in tapes:
		if a.use_held and _near(a, tp["cell"]) and tp["progress"] > 0:
			return float(tp["progress"]) / float(tp["hack"])
	for c in cards:
		if c["guard"] >= 0 and c["guard"] < lv.guards.size():
			var g: Dictionary = lv.guards[c["guard"]]
			if int(g.get("lift_by", -1)) == lv._actors.find(a) and int(g["lift_n"]) > 0:
				return float(g["lift_n"]) / float(c["lift"])
	return -1.0


## Radios playing: [position, range px] for Level._hear.
func lures() -> Array:
	var out: Array = []
	for r in radios:
		if r["on"]:
			out.append([Level.center(r["front"]), float(r["range"])])
	return out


func hash_parts(parts: Array) -> void:
	for m in mirrors:
		parts.append(int(m["turned"]) * 2 + int(m["flip"]))
	for r in receivers:
		parts.append(int(r["lit"]) + 3)
	for b in beams:
		parts.append((b["cells"] as Array).size() * 8 + ["wall", "body", "receiver", "crate", "mirror", "loop"].find(b["stop"]))
	for tw in twins:
		parts.append(int(tw["last"]) * 8 + int(tw["by"]) + 2)
		parts.append(String(tw["who"]).unicode_at(0) if tw["who"] != "" else 0)
	for r in readers:
		parts.append(int(r["timer"]) * 2 + int(r["on"]))
	for c in cards:
		parts.append(int(c["guard"]) * 100003 + int(c["dead_at"]))
	for g in lv.guards:
		if g.has("lift_n"):
			parts.append(int(g["lift_n"]) * 16 + int(g["lift_by"]) + 2)
	for tp in tapes:
		parts.append(int(tp["progress"]) * 4096 + int(tp["timer"]))
	for f in fuses:
		parts.append(int(f["up"]) + int(f["want"]) * 2)
	for grp in breakers:
		parts.append(int(breakers[grp]["timer"]) * 64 + int(breakers[grp]["trips"]))
	for ch in chains:
		var cn: Dictionary = chains[ch]
		parts.append(int(cn["stage"]) * 1000003 + int(cn["last"]) * 3 + int(cn["done"]))
		parts.append(cn["timer"])
	for r in radios:
		parts.append(int(r["on"]) + int(r["plays"]) * 2 + int(r["timer"]) * 64)
	if not belts.is_empty():
		for it in lv.items:
			if belts.has(Level.cell_of(it["pos"])):
				parts.append(int((it["pos"] as Vector2).x * 8.0) * 4096 + int((it["pos"] as Vector2).y * 8.0))
	for r in rings:
		parts.append(int(r["pos"]) * 1000003 + int(r["last"]) * 3 + int(r["want"]))
	for grp in cryptexes:
		parts.append(int(cryptexes[grp]["done"]) + 11)
	for grp in scales:
		var sg: Dictionary = scales[grp]
		parts.append(int(sg["weight"]) * 4096 + int(sg["over"]) * 2 + int(sg["tripped"]))


## Cause -> effect sources for the tablet's discovered links (Fog.links_of).
func sources() -> Array:
	var out: Array = []
	for r in receivers: out.append([r["cell"], r["ch"]])
	for t in twins: out.append([t["cell"], t["ch"]])
	for r in readers: out.append([r["cell"], r["ch"]])
	for t in tapes: out.append([t["cell"], t["ch"]])
	for f in fuses: out.append([f["cell"], f["ch"]])
	for r in relays: out.append([r["cell"], r["ch"]])
	for r in rings: out.append([r["cell"], r["ch"]])
	for grp in scales:
		if int(scales[grp]["ch"]) > 0:
			out.append([scales[grp]["cells"][0], scales[grp]["ch"]])
	return out


## Every device cell (fog-of-war and generators: what not to build over).
func cells() -> Array:
	var out: Array = []
	for list in [emitters, mirrors, receivers, twins, readers, tapes, fuses, fusemaps, relays, radios, rings, sights]:
		for d in list:
			out.append(d["cell"])
	out.append_array(belts.keys())
	out.append_array(scale_at.keys())
	return out


# ---------------------------------------------------------------- tablet (2D, visual only)

func draw_tablet(ci, t: float) -> void:
	var ink := Color(0.85, 0.88, 0.95)
	for b in beams:
		if (b["cells"] as Array).is_empty() or not ci._known(b["from"]):
			continue
		var pts := PackedVector2Array([Level.center(b["from"]) + Vector2(b["dir"]) * 12.0])
		for c in b["cells"]:
			pts.append(Level.center(c))
		var lit: bool = b["stop"] == "receiver"
		var col := Color(1.0, 0.25, 0.3) if not lit else Color(1.0, 0.45, 0.4)
		ci.draw_polyline(pts, Color(col, 0.25), 6.0)
		ci.draw_polyline(pts, Color(col, 0.9 if lit else 0.6), 1.6)
	for e in emitters:
		if ci._known(e["cell"]):
			var p := Level.center(e["cell"])
			ci.draw_circle(p, 7, Color(0.15, 0.16, 0.2))
			ci.draw_circle(p + Vector2(e["dir"]) * 4.0, 3.0, Color(1, 0.3, 0.3))
	for m in mirrors:
		if not ci._known(m["cell"]):
			continue
		var p := Level.center(m["cell"])
		ci.draw_circle(p, 11, Color(0.14, 0.15, 0.2))
		var o := face(m)
		var a := Vector2(-8, 8) if o == "/" else Vector2(-8, -8)
		if o == "/" or o == "\\":
			ci.draw_line(p + a, p - a, Color(0.75, 0.9, 1.0), 3.0)
		ci.draw_arc(p, 11, 0, TAU, 20, Color(0.75, 0.9, 1.0, 0.5 if m["turned"] or m["flip"] else 0.2), 1.5)
	for r in receivers:
		if ci._known(r["cell"]):
			var p := Level.center(r["cell"])
			var col: Color = ci._ch_color(r["ch"])
			ci.draw_circle(p, 8, Color(0.14, 0.15, 0.2))
			ci.draw_circle(p, 5, col if r["lit"] else col.darkened(0.6))
	for tw in twins:
		if ci._known(tw["cell"]):
			var p := Level.center(tw["cell"])
			Gfx.rrect(ci, Rect2(p - Vector2(8, 9), Vector2(16, 18)), Color(0.12, 0.13, 0.17), 3, Color(ci._ch_color(tw["ch"]), 0.9), 1.5)
			var on: bool = lv.latched.has(tw["ch"])
			for i in 4:
				ci.draw_line(p + Vector2(-4.5 + i * 3, -1), p + Vector2(-4.5 + i * 3, -6 + absf(i - 1.5)), Gfx.GOOD if on else ink, 1.4)
			ci.draw_circle(p + Vector2(0, 2), 4, Gfx.GOOD if on else ink)
	for r in readers:
		if ci._known(r["cell"]):
			var p := Level.center(r["cell"])
			Gfx.rrect(ci, Rect2(p - Vector2(7, 9), Vector2(14, 18)), Color(0.12, 0.13, 0.17), 3, Color(ci._ch_color(r["ch"]), 0.9), 1.5)
			ci.draw_line(p + Vector2(-4, -2), p + Vector2(4, -2), Gfx.GOOD if r["timer"] > 0 else Color(1, 0.35, 0.3), 2.0)
	for tp in tapes:
		if ci._known(tp["cell"]):
			var p := Level.center(tp["cell"])
			Gfx.rrect(ci, Rect2(p - Vector2(10, 7), Vector2(20, 14)), Color(0.12, 0.13, 0.17), 3, Color(ci._ch_color(tp["ch"]), 0.9), 1.5)
			var spin: float = t * 4.0 if tp["timer"] > 0 else 0.0
			for s in [-4.0, 4.0]:
				ci.draw_arc(p + Vector2(s, 0), 3, spin, spin + 4.5, 8, ink, 1.4)
	for f in fuses:
		if ci._known(f["cell"]):
			var p := Level.center(f["cell"])
			ci.draw_rect(Rect2(p - Vector2(4, 8), Vector2(8, 16)), Color(0.12, 0.13, 0.17))
			ci.draw_rect(Rect2(p + Vector2(-3, -7 if f["up"] else 1), Vector2(6, 6)), Gfx.GOLD if not breaker_on(f["group"]) else Gfx.GOOD)
	for fm in fusemaps:
		if ci._known(fm["cell"]):
			var p := Level.center(fm["cell"])
			ci.draw_rect(Rect2(p - Vector2(9, 7), Vector2(18, 14)), Color(0.85, 0.82, 0.7))
			for i in 3:
				ci.draw_line(p + Vector2(-6, -3 + i * 3), p + Vector2(6, -3 + i * 3), Color(0.2, 0.25, 0.4), 1.0)
	for rl in relays:
		if ci._known(rl["cell"]):
			var p := Level.center(rl["cell"])
			var cn: Dictionary = chains[rl["ch"]]
			var lit: bool = cn["done"] or cn["timer"] > 0 or int(cn["stage"]) >= int(rl["order"])
			ci.draw_circle(p, 9, Color(0.14, 0.15, 0.2))
			ci.draw_arc(p, 9, 0, TAU, 18, Color(ci._ch_color(rl["ch"]), 0.9), 1.5)
			for i in int(rl["order"]):
				ci.draw_circle(p + Vector2(-(int(rl["order"]) - 1) * 2.5 + i * 5.0, 0), 1.8, Gfx.GOOD if lit else ink)
	for r in radios:
		if ci._known(r["cell"]):
			var p := Level.center(r["cell"])
			Gfx.rrect(ci, Rect2(p - Vector2(9, 6), Vector2(18, 12)), Color(0.85, 0.35, 0.3), 3)
			ci.draw_circle(p + Vector2(-3, 1), 3, Color(0.15, 0.15, 0.18))
			if r["on"]:
				for k in 2:
					ci.draw_arc(p + Vector2(4, -2), 6 + k * 4 + fmod(t * 8.0, 4.0), -0.8, 0.8, 8, Color(1, 0.9, 0.5, 0.7), 1.4)
	for c in belts:
		if not ci._known(c):
			continue
		var b: Dictionary = belts[c]
		var p := Level.center(c)
		var d := Vector2(b["dir"])
		var side := Vector2(-d.y, d.x)
		ci.draw_rect(Rect2(p - Vector2(13, 13), Vector2(26, 26)), Color(0.13, 0.14, 0.17, 0.9 if b["slot"] else 0.7))
		if b["end"]:
			Gfx.rrect(ci, Rect2(p - Vector2(11, 11), Vector2(22, 22)), Color(0, 0, 0, 0), 4, Color(Gfx.GOLD, 0.8), 1.5)
			continue
		var k := fmod(t * 1.5, 1.0) if belt_running(b) else 0.0
		for j in 2:
			var q := p + d * (-12.0 + (j + k) * 12.0)
			ci.draw_polyline(PackedVector2Array([q - d * 4.0 + side * 5.0, q, q - d * 4.0 - side * 5.0]), Color(ink, 0.7), 1.6)
	for r in rings:
		if ci._known(r["cell"]):
			var p := Level.center(r["cell"])
			var done: bool = cryptexes[r["group"]]["done"]
			ci.draw_circle(p, 10, Color(0.14, 0.15, 0.2))
			ci.draw_arc(p, 9, 0, TAU, 20, Color(Gfx.GOOD if done else Gfx.GOLD, 0.9), 2.0)
			var n := int(cryptexes[r["group"]]["notches"])
			var ang := -PI / 2 + TAU * float(r["pos"]) / float(n)
			ci.draw_line(p, p + Vector2.from_angle(ang) * 7.0, ink, 1.6)
	for s in sights:
		if ci._known(s["cell"]):
			var p := Level.center(s["cell"])
			ci.draw_circle(p, 8, Color(0.14, 0.15, 0.2))
			ci.draw_arc(p, 6, 0, TAU, 16, Color(0.75, 0.9, 1.0, 0.8), 1.5)
	for grp in scales:
		var sg: Dictionary = scales[grp]
		var col := Gfx.DANGER if sg["tripped"] else (Gfx.GOLD if int(sg["weight"]) > int(sg["max"]) else Color(0.55, 0.6, 0.7))
		for c in sg["cells"]:
			if ci._known(c):
				var p := Level.center(c)
				ci.draw_rect(Rect2(p - Vector2(14, 14), Vector2(28, 28)), Color(col, 0.18))
				ci.draw_rect(Rect2(p - Vector2(14, 14), Vector2(28, 28)), Color(col, 0.6), false, 1.0)


# ---------------------------------------------------------------- solver helper

## The solver helper for the generator's validation bot. Returns
##   {"hands": int, "roles": [[step, ...], ...], "same_player": bool, "timed": bool, "note": String}
## where each role is a list of bot steps in the tests/run_tests.gd vocabulary:
##   {"go": cell}  walk there      {"use": 1}  press E      {"hold": true/false}  hold E
##   {"face": dir} look            {"until": s} wait for loop time s
##   {"lift": guard}  stalk a guard from behind and hold E until the keycard is yours
## `device` is a spec ({"kind", "cells", "ch", "params"}) or a level legend entry plus "cell".
## Roles that share a time ("same moment") are listed together; "same_player" means the roles
## must be bodies of ONE player (you and your echo), "timed" that the effect is a window.
## A generator that already knows where each part is worked from (it planned the room
## around it) passes "stands": [[x, y], ...], one per cell; otherwise stand_cell() picks.
static func plan_for(device: Dictionary, level) -> Dictionary:
	var kind := String(device.get("kind", device.get("type", "")))
	var cells: Array = []
	for c in device.get("cells", [device.get("cell", Vector2i.ZERO)]):
		cells.append(c if c is Vector2i else Vector2i(int(c[0]), int(c[1])))
	var params: Dictionary = device.get("params", device)
	var stands: Array = device.get("stands", [])
	var stand := func(i: int, off_beam := false) -> Vector2i:
		if i < stands.size():
			var s = stands[i]
			return s if s is Vector2i else Vector2i(int(s[0]), int(s[1]))
		return stand_cell(level, cells[i], off_beam)
	match kind:
		"mirror":
			# one hand per spring mirror, standing off the beam
			var roles: Array = []
			for i in cells.size():
				roles.append([{"go": stand.call(i, true)}, {"face": Vector2(cells[i] - stand.call(i, true))}, {"hold": true}])
			return {"hands": roles.size() if bool(params.get("spring", true)) else 0, "roles": roles, "same_player": false,
				"timed": false, "note": "hold E next to each spring mirror (off the beam) while the door is needed"}
		"twin":
			var t := float(params.get("at", 3.0))
			var roles: Array = []
			for i in cells.size():
				roles.append([{"go": stand.call(i)}, {"until": t}, {"use": 1}])
			return {"hands": cells.size(), "roles": roles, "same_player": true, "timed": false,
				"note": "the same player presses every palm scanner at the same loop time, in different loops"}
		"reader":
			var gi := int(params.get("guard", 0))
			var work: Dictionary = {"hold": true} if bool(params.get("hold", false)) else {"use": 1}
			return {"hands": 1, "roles": [[{"lift": gi}, {"go": stand.call(0)}, work]], "same_player": false, "timed": true,
				"note": "lift the card off guard %d's back (hold E behind him), then %s within %.0f s" % [gi,
					"hold it to the reader" if work.has("hold") else "swipe it", float(params.get("valid", 20.0))]}
		"tape":
			var c: Vector2i = cells[0]
			return {"hands": 1, "roles": [[{"go": stand_cell(level, c)}, {"hold": true}, {"wait": float(params.get("hack", 2.0)) + 0.1}, {"hold": false}]],
				"same_player": false, "timed": true, "note": "hold E for the hack time; the window lasts 'loop' s from then"}
		"fuse":
			var steps: Array = []
			var lvl_fuses: Array = level.dev.fuses if level != null and level.dev != null else []
			for f in lvl_fuses:
				if f["cell"] in cells and f["want"]:
					steps.append({"go": stand_cell(level, f["cell"])})
					steps.append({"use": 1})
			return {"hands": 1, "roles": [steps], "same_player": false, "timed": true,
				"note": "flip up exactly the fuses the fuse map lights (seeded); the cut lasts 'cut' s"}
		"relay":
			var roles: Array = []
			var gap := float(params.get("gap", 1.5))
			var t0 := float(params.get("at", 3.0))
			var ordered := cells.duplicate()
			for i in ordered.size():
				roles.append([{"go": stand_cell(level, ordered[i])}, {"until": t0 + i * gap * 0.6}, {"use": 1}])
			return {"hands": cells.size(), "roles": roles, "same_player": false, "timed": float(params.get("seconds", 0.0)) > 0.0,
				"note": "press the switches in order, each within 'gap' s of the last (echoes take the early ones)"}
		"radio":
			return {"hands": 1, "roles": [[{"go": stand_cell(level, cells[0])}, {"use": 1}]], "same_player": false, "timed": true,
				"note": "switch it on: smart guards within 'range' tiles walk over, look, and switch it off"}
		"cryptex":
			# one body per ring, all turning at the same loop time `at` (they spring back after
			# `back` s): each presses E as often as its ring's notch. The notches come from the
			# attempt seed (the level's sight glass shows them; a solver reads them here)
			var t := float(params.get("at", 3.0))
			var grp := String(params.get("group", "cryptex%d" % int(device.get("ch", 0))))
			var notches := int(params.get("notches", 6))
			var roles: Array = []
			for k in cells.size():
				var want := ring_want(int(params.get("seed", 0)), grp, k, notches)
				if level != null and level.dev != null:
					for r in level.dev.rings:
						if r["cell"] == cells[k]:
							want = int(r["want"])
				var steps: Array = [{"go": stand_cell(level, cells[k])}, {"until": t}]
				for i in want:
					steps.append({"use": 1})
				roles.append(steps)
			return {"hands": cells.size(), "roles": roles, "same_player": false, "timed": false,
				"note": "read the notches at the sight glass; every ring turned to its notch within 'back' s of the others (echoes take some)"}
		"belt":
			# the loader drops an item on the first cell; it rides to the last (the tray)
			var spd := float(params.get("speed", 3.0))
			var travel := float(cells.size()) / maxf(spd, 0.1) + 0.5
			return {"hands": 1, "roles": [[{"go": cells[0]}, {"use": 1}], [{"go": stand_cell(level, cells[-1]) if level != null and level.tile_at(cells[-1]) != Level.FLOOR else cells[-1]}, {"wait": travel}, {"use": 1}]],
				"same_player": false, "timed": false,
				"note": "drop the item on the belt (E with it in hand); it rides through the walls to the tray in about %.0f s" % travel}
		"scale":
			# nothing heavy crosses on foot: throw it over (or to a catcher), then walk across empty-handed
			if not params.has("from") or not params.has("dir"):
				return {"hands": 0, "roles": [], "same_player": false, "timed": false,
					"note": "one body at a time and nothing heavy: throw the loot across, walk over empty-handed"}
			var fr: Vector2i = params["from"] if params["from"] is Vector2i else Vector2i(int(params["from"][0]), int(params["from"][1]))
			var dv: Vector2i = _dir(params["dir"], Vector2i(-1, 0))
			var land: Vector2i = fr + dv * 6
			if level != null:
				for i in range(1, 7):        # a throw stops at the first wall
					if level.blocks_item(fr + dv * i):
						land = fr + dv * (i - 1)
						break
			return {"hands": 0, "roles": [[{"go": fr}, {"throw": Vector2(dv)}, {"go": land}, {"use": 1}]], "same_player": false,
				"timed": false, "note": "throw it over the plates, walk across empty-handed, pick it up"}
		"receiver", "emitter", "fusemap", "cryptex_sight":
			return {"hands": 0, "roles": [], "same_player": false, "timed": false, "note": "passive part"}
	return {"hands": 0, "roles": [], "same_player": false, "timed": false, "note": "unknown kind " + kind}


## A floor cell to stand on to work the device at c (wall-mounted: its open side). With
## off_beam, a mirror's stand cell is one the beam never crosses (not in line with it).
static func stand_cell(level, c: Vector2i, off_beam := false) -> Vector2i:
	if level == null:
		return c
	var sides: Array = level.mounted.get(c, [])
	if not sides.is_empty():
		return c + Vector2i(sides[0])
	var beam := {}
	if off_beam and level.dev != null:
		for held in [false, true]:
			for bc in level.dev.static_beam(held):
				beam[bc] = true
	for d in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]:
		var n: Vector2i = c + d
		if level.tile_at(n) == Level.FLOOR and not level._solid.has(n) and not beam.has(n):
			return n
	return c + Vector2i(0, 1)
