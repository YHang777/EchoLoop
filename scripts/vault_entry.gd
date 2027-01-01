class_name VaultEntry
extends RefCounted
## The way into the vault, said out loud: which door is the vault's, what opens it, how far along
## the crew is and where the next thing to use stands. Read only: the HUD's goal chip, marker and
## door card (game.objective, Hud) and the sign over the door (Heist3D) ask here; the sim never does.

const NONE := Vector2i(-1, -1)
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


## The vault's door: a dealt job names it; elsewhere it is the door that seals the room with the
## safe. NONE when nothing seals it. Cached on the level (the map never changes in a loop).
static func cell(lv: Level) -> Vector2i:
	if lv == null:
		return NONE
	if not lv.has_meta("vault_entry"):
		lv.set_meta("vault_entry", _find(lv))
	return lv.get_meta("vault_entry")


static func _find(lv: Level) -> Vector2i:
	if lv.def.has("vault"):      # (the Rush names it)
		return Vector2i(lv.def["vault"][0], lv.def["vault"][1])
	var gen: Dictionary = lv.def.get("gen", {})
	if gen.has("vault_door"):
		var vd: Vector2i = gen["vault_door"]
		return vd if _is_door(lv, vd) else NONE
	var from := NONE
	for it in lv.items:
		if it["kind"] == "loot":
			from = Level.cell_of(it["start"])
	if from == NONE:
		return NONE
	var inside := _flood(lv, from, false)
	var far := _flood(lv, Level.cell_of(lv.spawns.get("A", Vector2.ZERO)), true)
	var best := NONE
	var best_d := 1 << 30
	for c in inside:
		if lv.spawns.values().any(func(p): return Level.cell_of(p) == c):
			return NONE             # (the safe stands in the open)
		for d in DIRS:
			var n: Vector2i = c + d
			if _is_door(lv, n) and not lv.secrets.has(n) and int(far.get(n, 1 << 29)) < best_d:
				best = n
				best_d = int(far.get(n, 1 << 29))
	return best


static func _is_door(lv: Level, c: Vector2i) -> bool:
	return lv._door_at.has(c) or lv._lock_at.has(c)


## Floor cells reachable from `from` -> steps. `doors`: closed doors count as open.
static func _flood(lv: Level, from: Vector2i, doors: bool) -> Dictionary:
	var out := {from: 0}
	var q: Array = [from]
	var i := 0
	while i < q.size():
		var c: Vector2i = q[i]
		i += 1
		for d in DIRS:
			var n: Vector2i = c + d
			if out.has(n) or lv.tile_at(n) == Level.WALL or (not doors and _is_door(lv, n)):
				continue
			out[n] = int(out[c]) + 1
			q.append(n)
	return out


static func is_open(lv: Level, at := NONE) -> bool:
	var c := at if at != NONE else cell(lv)
	if c == NONE:
		return true
	return bool(lv._lock_at[c]["open"]) if lv._lock_at.has(c) else bool(lv._door_at[c]["open"])


## What opens the vault, one entry per lock: {"kind", "name" (for its marker), "on", "need",
## "left": [cells still to use]}. Empty when nothing does.
static func locks(lv: Level, at := NONE) -> Array:
	var c := at if at != NONE else cell(lv)
	var out: Array = []
	if c == NONE:
		return out
	if lv._lock_at.has(c):
		var keys: Array = lv.items.filter(func(it): return it["kind"] == "key" and not it["gone"]).map(func(it): return Level.cell_of(it["pos"]))
		out.append({"kind": "key", "name": "Key", "on": 1 if lv._lock_at[c]["open"] else 0, "need": 1, "left": keys,
			"guard": lv.items.any(func(it): return it["kind"] == "key" and not it["gone"] and int(it.get("guard", -1)) >= 0)})
		return out
	for ch in lv._door_at[c]["chs"]:
		var e := _lock(lv, ch)
		if lv.latched.has(ch) or lv.channels.get(ch, false):
			e["on"] = e["need"]
			e["left"] = []
		if not out.is_empty() and out[-1]["kind"] == e["kind"]:      # two plates: one line
			out[-1]["on"] += e["on"]
			out[-1]["need"] += e["need"]
			out[-1]["left"] += e["left"]
		else:
			out.append(e)
	return out


static func _lock(lv: Level, ch: int) -> Dictionary:
	var at := func(list: Array) -> Array:
		return list.filter(func(d): return d["ch"] == ch).map(func(d): return d["cell"])
	var pair: Array = lv.buttons.filter(func(d): return d["ch"] == ch and int(d["shuttle"]) != 0)
	if not pair.is_empty():     # two buttons in turn: the one pressed last does nothing
		var last: int = int(lv.shuttle_last.get(pair[0]["shuttle"], -1))
		var fresh: Array = pair.filter(func(d): return lv.buttons.find(d) != last).map(func(d): return d["cell"])
		return {"kind": "shuttle", "name": "Button", "on": 0, "need": 1, "left": fresh, "secs": ceili(pair[0]["hold"] / 60.0)}
	var chain: Array = lv.dev.relays.filter(func(d): return d["ch"] == ch)
	if not chain.is_empty():    # numbered switches, one right after the other: only the next one counts
		var cn: Dictionary = lv.dev.chains[ch]
		var stage := int(cn["stage"])
		var out := {"kind": "relay", "name": "Switch %d" % (stage + 1), "on": stage, "need": int(cn["n"]),
			"left": chain.filter(func(d): return int(d["order"]) == stage + 1).map(func(d): return d["cell"])}
		if stage > 0:
			out["left_s"] = ceili(maxf(0.0, lv.dev._gap_of(ch, stage + 1) - (lv.tick - int(cn["last"]))) / 60.0)
		return out
	for kp in lv.keypads:       # a code: first its halves, then the keypad
		if kp["ch"] != ch:
			continue
		var halves: Array = lv.infos.filter(func(d): return d["code"] == kp["code"])
		var got: Dictionary = lv.fog.read if lv.fog != null else {}
		var miss: Array = halves.filter(func(d): return not got.has(d["cell"])).map(func(d): return d["cell"])
		var digits := ""
		if miss.size() < halves.size():
			var code: Array = lv.codes.get(kp["code"], [])
			for i in code.size():
				digits += (" " if i > 0 else "") + (str(code[i]) if halves.any(func(d): return got.has(d["cell"]) and i in d["digits"]) else "–")
		if not miss.is_empty():
			return {"kind": "code", "name": "Code clue", "on": halves.size() - miss.size(), "need": halves.size(), "left": miss, "digits": digits}
		return {"kind": "keypad", "name": "Keypad", "on": 0, "need": 1, "left": [kp["cell"]], "digits": digits}
	for row in [["plate", "Plate", lv.plates], ["lever", "Lever", lv.levers], ["button", "Button", lv.buttons]]:
		var cells: Array = at.call(row[2])
		if not cells.is_empty():
			return {"kind": row[0], "name": row[1], "on": 0, "need": 1, "left": cells}
	for wh in lv.wheels:
		if wh["ch"] == ch:
			return {"kind": "wheel", "name": "Vault wheel", "on": mini(int(wh["holders"]), int(wh["need"])), "need": int(wh["need"]), "left": [wh["cell"]]}
	var dk: Array = lv.dualkeys.filter(func(d): return d["ch"] == ch)
	if not dk.is_empty():
		var idle: Array = dk.filter(func(d): return lv.tick - int(d["last"]) > int(d["window"]))
		return {"kind": "dualkey", "name": "Key switch", "on": dk.size() - idle.size(), "need": dk.size(), "left": idle.map(func(d): return d["cell"])}
	var rings: Array = lv.dev.rings.filter(func(r): return r["ch"] == ch)
	if not rings.is_empty():
		var off: Array = rings.filter(func(r): return int(r["pos"]) != int(r["want"]))
		return {"kind": "cryptex", "name": "Ring", "on": rings.size() - off.size(), "need": rings.size(), "left": off.map(func(r): return r["cell"])}
	if not at.call(lv.dev.receivers).is_empty():
		var ms: Array = lv.dev.mirrors.filter(func(d): return not d["fixed"]).map(func(d): return d["cell"])
		return {"kind": "mirror", "name": "Mirror", "on": 0, "need": 1, "left": ms}
	for row in [["reader", "Card reader", lv.dev.readers], ["twin", "Palm panel", lv.dev.twins],
			["fuse", "Fuse box", lv.dev.fuses]]:
		var cells: Array = at.call(row[2])
		if not cells.is_empty():
			return {"kind": row[0], "name": row[1], "on": 0, "need": 1, "left": cells}
	return {"kind": "switch", "name": "Switch", "on": 0, "need": 1, "left": []}


const MANY := ["", "the", "both", "all 3", "all 4", "all 5", "all 6"]


## One lock in plain words: what to do with it.
static func rule(e: Dictionary) -> String:
	var n := int(e["need"])
	var many: String = MANY[clampi(n, 1, MANY.size() - 1)]
	var s := "" if n == 1 else "s"
	match String(e["kind"]):
		"plate": return "Stand on %s floor plate%s%s" % [many, s, "" if n == 1 else " at once"]
		"wheel": return "Turn the big wheel, %d at once" % n if n > 1 else "Turn the big wheel"
		"dualkey": return "Turn %s key switch%s at the same moment" % [many, "" if n == 1 else "es"]
		"cryptex": return "Turn %s wall ring%s to the lit notch" % [many, s]
		"key": return "Bring the key: a guard carries one" if e.get("guard", false) else "Bring the key"
		"code": return "Find the code, on a screen and a sticky note"
		"keypad": return "Enter the code on the keypad"
		"lever": return "Flip %s lever%s" % [many, s]
		"button": return "Press %s button%s" % [many, s]
		"mirror": return "Aim the light beam at its sensor with a mirror"
		"reader": return "Swipe the guard's card at the reader"
		"twin": return "One person palms both panels at once"
		"relay": return "Press the %d numbered switches in order, quickly" % n
		"shuttle": return "Press the two buttons in turn: each opens it for %d s" % int(e.get("secs", 4))
		"fuse": return "Flip the right fuses"
	return "Find its switch"


## Everything the HUD needs, or {} (no vault door, or it is open):
## {"cell", "rule", "on", "need", "next": the lock to work on}.
## `at`: any other door instead of the vault's.
static func status(lv: Level, at := NONE) -> Dictionary:
	if is_open(lv, at):
		return {}
	var ls := locks(lv, at)
	if ls.is_empty():
		return {}
	var on := 0
	var need := 0
	var next: Dictionary = {}
	for e in ls:
		on += int(e["on"])
		need += int(e["need"])
		if next.is_empty() and int(e["on"]) < int(e["need"]):
			next = e
	if next.is_empty():
		next = ls[0]
	return {"cell": at if at != NONE else cell(lv), "rule": rule(next), "on": on, "need": need, "next": next,
		"digits": String(next.get("digits", "")), "left_s": int(next.get("left_s", 0))}


## How long until an echo stands on `c` and stays there (s), 0 when it does, -1 for never.
## `reach` in tiles: beside it counts (a mirror). recordings: game.recordings.
static func echo_eta(lv: Level, recordings: Array, c: Vector2i, reach := 0.6) -> int:
	# (per set of echoes: the level outlives the loop, and loop 1's "never" stuck for good)
	var key := "eta_%d_%d_%d_%d_%d" % [c.x, c.y, recordings.size(), 0 if recordings.is_empty() else recordings[-1]["path"].size(), int(reach * 10.0)]
	if not lv.has_meta(key):
		var ticks: Array = []
		for r in recordings:
			var path: PackedVector2Array = r["path"]
			var i := path.size()
			while i > 0 and path[i - 1].distance_to(Level.center(c)) < reach * Level.TILE:
				i -= 1
			if i < path.size():
				ticks.append(i)
		lv.set_meta(key, ticks.min() if not ticks.is_empty() else -1)
	var at: int = lv.get_meta(key)
	return -1 if at < 0 else maxi(0, ceili((at - lv.tick) / 60.0))


## What a channel works, in words ("a door", "a laser and a camera"), "" for nothing.
static func controls(lv: Level, ch: int) -> String:
	var out: Array = []
	if lv.doors.any(func(d): return ch in d["chs"] and not (lv.fog != null and lv.fog.hidden(d["cell"]))):
		out.append("the vault door" if lv._door_at.has(cell(lv)) and ch in lv._door_at[cell(lv)]["chs"] else "a door")
	if lv.lasers.any(func(d): return ch in d["chs"]):
		out.append("a laser")
	if lv.cams.any(func(d): return d["ch"] == ch):
		out.append("a camera")
	return " and ".join(out)


const WINDS := ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]


## Which way to walk for a switch nobody has seen yet ("north-west"): toward the next doorway on
## the way there, not straight at it through the walls. "" for a secret one.
static func bearing(lv: Level, fog, from: Vector2, cells: Array) -> String:
	var at := Level.cell_of(from)
	var best := NONE
	for c in cells:
		if fog != null and fog.hidden(c):
			continue
		if best == NONE or Vector2(c - at).length() < Vector2(best - at).length():
			best = c
	if best == NONE:
		return ""
	var sig := "%s|%s|%d" % [at, best, fog.version if fog != null else 0]
	if lv.get_meta("look_sig", "") != sig:
		lv.set_meta("look_sig", sig)
		lv.set_meta("look", route(lv, fog, at, best))
	var to := Level.center(lv.get_meta("look")[0]) - from
	return "%s, %d m on foot" % [WINDS[posmod(roundi(to.angle() / (PI / 4.0)), 8)], int(lv.get_meta("look")[1]) * 2]


## How long until an echo next presses (turns) the device at `c` (s), -1 for never again.
static func press_eta(lv: Level, recordings: Array, c: Vector2i) -> int:
	var best := -1
	for r in recordings:
		for m in r.get("marks", []):
			if int(m["tick"]) < lv.tick or not String(m["text"]) in ["relay", "key turn", "button"]:
				continue
			if (m["pos"] as Vector2).distance_to(Level.center(c)) < 1.6 * Level.TILE:
				best = int(m["tick"]) if best < 0 else mini(best, int(m["tick"]))
				break
	return -1 if best < 0 else ceili((best - lv.tick) / 60.0)


## What the echoes will do about this lock on their own: {"line", "free": [cells nobody covers],
## "wait": they do all of it}, or {} when they do none. So the goal never sends anyone to a
## switch their own echo is about to press.
static func help(lv: Level, recordings: Array, st: Dictionary) -> Dictionary:
	if recordings.is_empty() or st.is_empty():
		return {}
	var left: Array = st["next"]["left"]
	match String(st["next"]["kind"]):
		"plate":
			var etas: Array = left.map(func(c): return echo_eta(lv, recordings, c))
			var free: Array = left.filter(func(c): return echo_eta(lv, recordings, c) <= 0)
			if left.is_empty() or etas.max() <= 0:
				return {}
			if free.is_empty():
				return {"line": "Wait here: your echo gets to the plate in %d s" % etas.max(), "free": free, "wait": true, "secs": etas.max(), "short": "your echo gets to the plate in %d s" % etas.max()}
			return {"line": "Your echo takes one plate in %d s: take the other" % etas.max(), "free": free, "wait": false, "secs": etas.max(), "short": "your echo takes one plate in %d s, take the other" % etas.max()}
		"shuttle", "button":
			var next := -1
			for b in lv.buttons:
				if b["ch"] in lv._door_at.get(st["cell"], {}).get("chs", []):
					var e := press_eta(lv, recordings, b["cell"])
					if e >= 0 and (next < 0 or e < next):
						next = e
			if next < 0:
				return {}
			var in_s := "now" if next <= 0 else "in %d s" % next
			return {"line": "Wait here: your echo opens it " + in_s, "free": [], "wait": true, "secs": next, "short": "your echo opens it %s, be there" % in_s}
		"dualkey":
			var first := NONE
			for c in left:
				var e := press_eta(lv, recordings, c)
				if e >= 0 and (first == NONE or e < press_eta(lv, recordings, first)):
					first = c
			if first == NONE:
				return {}
			var s := press_eta(lv, recordings, first)
			var rest: Array = left.filter(func(c): return c != first and absi(press_eta(lv, recordings, c) - s) > 1)
			var when := "now" if s <= 0 else "in %d s" % s
			if rest.is_empty():
				return {"line": "Wait here: your echoes turn the keys " + when, "free": [], "wait": true, "secs": s, "short": "your echoes turn the keys " + when}
			return {"line": "Your echo turns a key %s: turn the other at that moment" % when, "free": rest, "wait": false, "secs": s, "short": "your echo turns its key %s, turn the other with it" % when}
		"relay":
			var ch := -1
			for d in lv.dev.relays:
				if d["cell"] in left:
					ch = d["ch"]
			var from := int(st["next"]["on"]) + 1
			var n := from
			var s := -1
			while n <= int(st["next"]["need"]):
				var c := relay_cell(lv, ch, n)
				var e := press_eta(lv, recordings, c) if c != NONE else -1
				if e < 0:
					break
				s = e if s < 0 else s
				n += 1
			if n == from:
				# the first one is ours; an echo does the next: press just before it does
				var nc := relay_cell(lv, ch, from + 1)
				var ne := press_eta(lv, recordings, nc) if nc != NONE else -1
				if ne < 0:
					return {}
				var at := "now" if ne <= 1 else "in %d s" % ne
				return {"line": "Your echo presses switch %d %s: press switch %d just before" % [from + 1, at, from], "free": left, "wait": false, "secs": ne,
					"short": "your echo presses switch %d %s, press switch %d just before" % [from + 1, at, from]}
			var when := "now" if s <= 0 else "in %d s" % s
			if n > int(st["next"]["need"]):
				return {"line": "Wait here: your echo presses switch %d %s" % [from, when], "free": [], "wait": true, "secs": s, "short": "your echo presses switch %d %s" % [from, when]}
			return {"line": "Your echo presses switch %d %s: be at switch %d" % [n - 1, when, n], "free": [relay_cell(lv, ch, n)], "wait": false, "secs": s,
				"name": "Switch %d" % n, "short": "your echo presses switch %d %s, be at switch %d" % [n - 1, when, n]}
	return {}


static func relay_cell(lv: Level, ch: int, order: int) -> Vector2i:
	for d in lv.dev.relays:
		if d["ch"] == ch and int(d["order"]) == order:
			return d["cell"]
	return NONE


## The other devices of the same lock somebody has seen: [[cell, name]], for quiet extra markers.
static func others(lv: Level, fog, st: Dictionary, but: Vector2i) -> Array:
	var out: Array = []
	var ch := -1
	for d in lv.dev.relays + lv.dualkeys:
		if d["cell"] in st["next"]["left"]:
			ch = d["ch"]
	for d in lv.dev.relays + lv.dualkeys:
		if d["ch"] == ch and d["cell"] != but and known(fog, d["cell"]):
			out.append([d["cell"], "Switch %d" % int(d["order"]) if d.has("order") else "Key switch"])
	return out


## `a` stands on the plate that holds the open door on the way.
static func holding(lv: Level, fog, a: Actor) -> bool:
	gate(lv, fog, a.cell())
	var c: Vector2i = lv.get_meta("gate_open", NONE)
	return c != NONE and lv.plates.any(func(p): return p["cell"] == a.cell() and p["ch"] in lv._door_at[c]["chs"])


## The timed door on the way that stands open right now: {"cell", "s"}, or {}.
static func timed(lv: Level, fog, from: Vector2i) -> Dictionary:
	gate(lv, fog, from)
	var c: Vector2i = lv.get_meta("gate_open", NONE)
	if c == NONE:
		return {}
	var left := 0
	for ch in lv._door_at[c]["chs"]:
		for b in lv.buttons:
			if b["ch"] == ch:
				left = maxi(left, int(b["timer"]))
		if lv.dev.chains.has(ch):
			left = maxi(left, int(lv.dev.chains[ch]["timer"]))
	return {"cell": c, "s": ceili(left / 60.0), "walk": int(route(lv, fog, from, c)[1]) * 2} if left > 0 else {}


## The door to work on next, from where the crew stands: the first shut door on the way to the
## vault that somebody has seen, or the vault's own. NONE while neither has been seen.
static func gate(lv: Level, fog, from: Vector2i) -> Vector2i:
	var vault := cell(lv)
	if vault == NONE:
		return NONE
	var sig := "%s|%s|%d" % [from, fog._door_sig() if fog != null else "", fog.version if fog != null else 0]
	if lv.get_meta("gate_sig", "") == sig:
		return lv.get_meta("gate")
	var out := NONE
	var open := NONE
	for through in [false, true]:       # a free way first, then one through shut doors
		var prev := {from: from}
		var q: Array = [from]
		var i := 0
		while i < q.size() and not prev.has(vault):
			var c: Vector2i = q[i]
			i += 1
			for d in DIRS:
				var n: Vector2i = c + d
				if prev.has(n) or lv.tile_at(n) == Level.WALL or lv._solid.has(n) or (fog != null and fog.hidden(n)) \
						or (not through and n != vault and _is_door(lv, n) and not is_open(lv, n)):
					continue
				prev[n] = c
				q.append(n)
		if prev.has(vault):
			var at := vault
			while at != from:
				if _is_door(lv, at) and not is_open(lv, at) and known(fog, at):
					out = at
				elif lv._door_at.has(at) and is_open(lv, at):
					open = at
				at = prev[at]
			break
	lv.set_meta("gate_sig", sig)
	lv.set_meta("gate", out)
	lv.set_meta("gate_open", open)
	return out


## Where a thing is for the eye: a switch set in a wall cell sits on that wall's face, half a tile
## nearer than the cell's middle (markers and prompts floated beside it).
static func face(lv: Level, c: Vector2i, from: Vector2) -> Vector2:
	var at := Level.center(c)
	var best := at
	for d in lv.mounted.get(c, []):
		var p := at + Vector2(d) * Level.TILE * 0.5
		if best == at or p.distance_squared_to(from) < best.distance_squared_to(from):
			best = p
	return best

## The shut door `a` stands at and looks at ({} for none): its status(), plus "vault". Secrets
## nobody found, and doors that are shut by a switch rather than opened by one, say nothing.
static func door_ahead(lv: Level, fog, a: Actor, yaw: float) -> Dictionary:
	var best := NONE
	var best_d := INF
	var vault := cell(lv)
	for list in [lv.doors, lv.locks]:
		for d in list:
			var c: Vector2i = d["cell"]
			var to: Vector2 = Level.center(c) - a.position
			var near := 2.6 if c == vault else 1.9
			if d["open"] or d.get("invert", false) or to.length() > near * Level.TILE or to.length() >= best_d:
				continue
			if absf(wrapf(to.angle() - yaw, -PI, PI)) > deg_to_rad(40.0) or (fog != null and fog.hidden(c)):
				continue
			best = c
			best_d = to.length()
	if best == NONE:
		return {}
	var st := status(lv, best)
	if not st.is_empty():
		st["vault"] = best == vault
	return st


## What the light beam is doing, for whoever works a mirror or stands by its sensor: [line, good]
## or []. The beam stops at the first body: people turned the mirror while standing in it.
static func beam_note(lv: Level, a: Actor) -> Array:
	if lv.dev == null or lv.dev.mirrors.is_empty():
		return []
	for m in lv.dev.mirrors:
		if a.position.distance_to(Level.center(m["cell"])) > 1.7 * Level.TILE:
			continue
		for b in lv.dev.beams:
			var cells: Array = b["cells"]
			if cells.is_empty():
				continue
			if b["stop"] == "body" and cells[-1] == a.cell():
				return ["You're standing in the beam. Step aside", false]
			if not cells.has(m["cell"]):
				continue
			if b["stop"] == "body":
				return ["Somebody is standing in the beam", false]
			if b["stop"] == "receiver" and m["turned"]:
				return ["The beam hits its sensor. Keep holding", true]
	return []


## The next spot on the way from `from` to `to` that is in plain sight: the far end itself, or the
## doorway before it. So a marker never sits on a wall with its target somewhere behind.
static func way(lv: Level, fog, from: Vector2i, to: Vector2i) -> Vector2i:
	return route(lv, fog, from, to)[0]


## way() plus the walk there in tiles: [cell, tiles]. `seen_only`: along floor the crew has seen
## (a marker never gives away a passage nobody has found); no such way: straight at it.
static func route(lv: Level, fog, from: Vector2i, to: Vector2i, seen_only := false) -> Array:
	var direct := roundi(Vector2(from).distance_to(Vector2(to)))
	if from == to or _clear(lv, from, to):
		return [to, direct]
	var prev := {from: from}
	var q: Array = [from]
	var i := 0
	while i < q.size() and not prev.has(to):
		var c: Vector2i = q[i]
		i += 1
		for d in DIRS:
			var n: Vector2i = c + d
			if prev.has(n) or (n != to and (lv.tile_at(n) == Level.WALL or lv._solid.has(n) or (fog != null and (fog.hidden(n) or (seen_only and not fog.is_seen(n)))))):
				continue
			prev[n] = c
			q.append(n)
	if not prev.has(to):
		return [to, direct]
	var steps := 0
	var b: Vector2i = to
	while b != from:
		b = prev[b]
		steps += 1
	var at: Vector2i = to
	while at != from and not _clear(lv, from, at):
		at = prev[at]
	return [to if at == from else at, steps]


## route() along seen floor, worked out again only when somebody moved a cell or a door did.
static func route_memo(lv: Level, fog, from: Vector2i, to: Vector2i) -> Array:
	var sig := "%s|%s|%s|%d" % [from, to, fog._door_sig() if fog != null else "", fog.version if fog != null else 0]
	if lv.get_meta("route_sig", "") != sig:
		lv.set_meta("route_sig", sig)
		lv.set_meta("route", route(lv, fog, from, to, true))
	return lv.get_meta("route")


## Nothing that blocks sight strictly between two cells' centres.
static func _clear(lv: Level, a: Vector2i, b: Vector2i) -> bool:
	var pa := Level.center(a)
	var pb := Level.center(b)
	var n := maxi(1, int(pa.distance_to(pb) / (Level.TILE * 0.25)))
	for i in range(1, n):
		var c := Level.cell_of(pa.lerp(pb, float(i) / n))
		if c != a and c != b and lv.blocks_sight(c):
			return false
	return true


## Has the crew seen this cell, or (a switch set in a wall) the floor beside it?
static func known(fog, c: Vector2i) -> bool:
	if fog == null:
		return true
	if fog.hidden(c):
		return false
	return fog.is_seen(c)
