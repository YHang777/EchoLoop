class_name HudFx
extends RefCounted
## The HUD's game feel (render only: it reads the game's state once a frame and never
## writes it, so the sim, world_hash and sim_hash are untouched).
##
## It notices moments by watching state change (no hooks into the sim): loot picked up,
## the haul growing, the police called, a keypad accepting or refusing a code, a loop
## starting with echoes, the game moving between screens. Each moment gets a timestamp
## (`since(name)`) that hud.gd's drawing reads for squash, pops and pulses, plus a small
## pool of 2D sparkles drawn on the fast layer.
##
## Budget (docs/PERFORMANCE.md, browser on built-in GPUs): sparkles are one polygon each,
## at most MAX_PARTS, none at all when Settings > Particle density is Low (the built-in-GPU
## browser default); no soft shadows or glows. Reduce motion (Ui.calm_motion): no flying
## chips, shakes or bounces, fewer sparkles that do not travel. Reduce flashing
## (Gfx.calm_fx): the spotted / alarm / transition washes are much softer and slow.

const MAX_PARTS := 28

var hud          # Hud
var _ev := {}            # moment -> Gfx.now() when it happened
var _val := {}           # moment -> a value that came with it (the amount picked up, ...)
var _last := {}          # what was observed last frame
var _parts: Array = []   # sparkles: {p, v, age, life, r, col, rot, spin, kind}
var _flyers: Array = []  # "+$400" chips flying from the mittens to the haul plate
var _once := {}
var _level_id := 0
var crew_tally := {}     # this loop: seat letter -> [value carried out, "Money bag, Gold bar"] (the receipt's crew row)
var _carry_by := {}      # item index -> the seat letter that last carried it (echoes count for their player)
var haul_anchor := Vector2(-1, -1)     # where the top bar drew the haul (set while drawing)
var _rng := RandomNumberGenerator.new()     # its own: never the global RNG


func since(name: String) -> float:
	return Gfx.now() - float(_ev.get(name, -100.0))


## When a moment last happened (Gfx.now() then; -100 when never): a stable key for once().
func at(name: String) -> float:
	return float(_ev.get(name, -100.0))


func value(name: String, default = 0):
	return _val.get(name, default)


func fire(name: String, v = null) -> void:
	_ev[name] = Gfx.now()
	if v != null:
		_val[name] = v


## True the first time `key` is asked (a star landing, a stamp hitting): fire-once effects
## inside immediate-mode drawing.
func once(key) -> bool:
	if _once.has(key):
		return false
	if _once.size() > 200:
		_once.clear()
	_once[key] = true
	return true


## The slow layer (top bar) redraws every frame while one of its effects is moving.
func slow_hot() -> bool:
	return since("haul") < 1.0 or since("carry_land") < 0.5 or since("echoes") < 1.6 or not _flyers.is_empty() \
		or since("freed") < 1.5 or since("cuffed") < 0.5


## 0 (no sparkles: Settings > Particle density Low), 0.6 (Medium) or 1 (High).
static func density() -> float:
	var q := GameSettings.inst().get_i("particles")
	return [0.0, 0.6, 1.0][clampi(q, 0, 2)]


# ---------------------------------------------------------------- watching the game

func observe(game, delta: float) -> void:
	var st: String = game.state_name()
	var lv = game.level
	var lid: int = lv.get_instance_id() if lv != null else 0
	var fresh := lid != _level_id
	if fresh:
		_level_id = lid
		_last.clear()
		_parts.clear()
		_flyers.clear()
		crew_tally = {}
		_carry_by.clear()
	# ---- screen changes (title -> briefing -> heist -> results)
	var prev_st: String = _last.get("state", st)
	if prev_st != st:
		fire("state")
		_val["state_from"] = prev_st
		_val["state_to"] = st
	_last["state"] = st
	if lv == null:
		return
	_tally(game, lv, st, prev_st)
	# ---- loot: the carried value appears (pickup), the banked haul grows
	var carried: int = hud._carried_value() if st == "PLAYING" else 0
	var c0: int = _last.get("carried", carried)
	if carried > c0 and not fresh and st == "PLAYING":
		fire("pickup", carried)
		_fly(carried)
	_last["carried"] = carried
	# anything else picked up (a key, a keycard, a crate): a small puff of sparkles at the mittens
	var me = game.local_view().actor if game.local_view() != null else null
	var held: String = String(me.held["kind"]) if me != null and me.held != null and st == "PLAYING" else ""
	if held != "" and held != String(_last.get("held", held)) and carried == 0 and not fresh:
		fire("grab")
		burst(Vector2(Hud.W / 2.0, Hud.H * 0.74), 6, Color(0.85, 0.95, 1.0), 100.0)
	_last["held"] = held
	var haul: int = hud.haul()
	var h0: int = _last.get("haul", haul)
	if haul > h0 and not fresh:
		_val["haul_from"] = int(_val.get("haul_from", h0)) if since("haul") < 0.6 else h0
		fire("haul", haul)
		if haul_anchor.x >= 0.0:
			burst(haul_anchor, 6, Gfx.GOLD, 90.0)
	_last["haul"] = haul
	# ---- the police are called
	var police: bool = int(lv.police_ticks) > 0 and st != "REWIND"
	if police and not _last.get("police", police):
		fire("alarm")
	_last["police"] = police
	# ---- a loop starts (the echoes pop in)
	var ts: float = game.fx_turn_start
	if ts != float(_last.get("turn", ts)) and st == "PLAYING" and ts > Gfx.now() - 1.0:
		if game.freeze_ticks > 0 or not _ev.has("loop_start") or since("loop_start") > 1.5:
			fire("loop_start")
			if not game.ghosts.is_empty():
				fire("echoes", game.ghosts.size())
	_last["turn"] = ts
	# ---- keypad: a code accepted / refused (watching the one you stand at)
	var kp: Dictionary = game._keypad_near() if st == "PLAYING" and game.has_method("_keypad_near") else {}
	var ks := "%s|%s" % [kp.get("solved", false), kp.get("strikes", 0)] if not kp.is_empty() else ""
	var k0: String = _last.get("kp", ks)
	if ks != k0 and ks != "" and k0 != "" and _last.get("kp_cell") == kp.get("cell"):
		if kp.get("solved", false):
			fire("kp_ok")
			burst(Vector2(Hud.W / 2.0, Hud.H / 2.0 - 140), 10, Gfx.GOOD, 150.0)
		else:
			fire("kp_bad")
	_last["kp"] = ks
	_last["kp_cell"] = kp.get("cell")
	# ---- cuffs: a crewmate caught (their chip shakes) or freed (the cuffs break: sparkles, "Freed!")
	for i in game.lives.size():
		var cf: bool = game.lives[i].cuffed
		var ck := "cuff%d" % i
		if st == "PLAYING" and prev_st == "PLAYING" and not fresh and _last.has(ck) and cf != bool(_last[ck]):
			fire("cuffed%d" % i if cf else "freed%d" % i)
			fire("cuffed" if cf else "freed")
			if not cf and me != null and game.lives[i] == me:     # you: the cuffs break at your mittens
				burst(Vector2(Hud.W / 2.0, Hud.H * 0.74), 12, Gfx.GOOD.lightened(0.3), 170.0)
		_last[ck] = cf
	step(delta)


## Who carried what out this loop (render-side bookkeeping: read-only on the level). Valuables
## are credited when they bank at an exit; the money bag when the heist is won.
func _tally(game, lv, st: String, prev_st: String) -> void:
	if st == "PLAYING" and prev_st != "PLAYING" and prev_st != "":
		if prev_st in ["BRIEFING", "REWIND", "TITLE", "LOBBY"]:
			crew_tally = {}
			_carry_by.clear()
			for k in _last.keys():
				if String(k).begins_with("bag"):
					_last.erase(k)
	if st != "PLAYING" and not (st == "WON" and prev_st == "PLAYING"):
		return
	for i in lv.items.size():
		var it: Dictionary = lv.items[i]
		var kind := String(it.get("kind", ""))
		if kind not in ["loot", "gold", "gem"]:
			continue
		var c = it.get("carrier")
		if c != null:
			_carry_by[i] = String(c.player)
		var gk := "gone%d" % i
		var gone: bool = it.get("gone", false)
		var won_bag: bool = kind == "loot" and st == "WON"
		if ((gone and not _last.get(gk, gone)) or won_bag) and _carry_by.has(i) and not _last.get("bag%d" % i, false):
			var who: String = _carry_by[i]
			var e: Array = crew_tally.get(who, [0, ""])
			var nm := Level.item_name(kind)
			e[0] = int(e[0]) + int(Level.ITEMS.get(kind, {}).get("value", 0))
			e[1] = (String(e[1]) + ", " if String(e[1]) != "" else "") + nm.left(1).to_upper() + nm.substr(1)
			crew_tally[who] = e
			if won_bag:
				_last["bag%d" % i] = true
		_last[gk] = gone


# ---------------------------------------------------------------- sparkles

## A burst of `n` sparkles at c (scaled by the particle density; none on Low).
func burst(c: Vector2, n: int, col: Color, speed := 120.0, kind := "spark") -> void:
	var k := density()
	if k <= 0.0:
		return
	n = maxi(1, roundi(n * k))
	if Ui.calm_motion:
		n = mini(n, 3)
		speed *= 0.15
	for i in n:
		if _parts.size() >= MAX_PARTS:
			_parts.pop_front()
		var a := TAU * (float(i) + _rng.randf() * 0.6) / n
		var sp := speed * _rng.randf_range(0.55, 1.0)
		_parts.append({"p": c, "v": Vector2.from_angle(a) * sp, "age": 0.0, "life": _rng.randf_range(0.45, 0.75),
			"r": _rng.randf_range(4.0, 8.0) if kind == "spark" else _rng.randf_range(2.0, 3.5), "col": col,
			"rot": _rng.randf() * PI, "spin": _rng.randf_range(-6.0, 6.0), "kind": kind})


## Sparks that start on the edge of r and fly outwards (a toast's celebration that never
## crosses its own text).
func burst_ring(r: Rect2, n: int, col: Color, speed := 120.0) -> void:
	var k := density()
	if k <= 0.0:
		return
	n = maxi(1, roundi(n * k))
	if Ui.calm_motion:
		n = mini(n, 3)
		speed *= 0.15
	var c := r.get_center()
	for i in n:
		if _parts.size() >= MAX_PARTS:
			_parts.pop_front()
		var a := TAU * (float(i) + _rng.randf() * 0.5) / n
		var u := Vector2(cos(a), sin(a))
		var p := c + Vector2(u.x * (r.size.x / 2.0 + 8.0), u.y * (r.size.y / 2.0 + 8.0))
		var sp := speed * _rng.randf_range(0.55, 1.0)
		_parts.append({"p": p, "v": u * sp, "age": 0.0, "life": _rng.randf_range(0.45, 0.75),
			"r": _rng.randf_range(4.0, 7.0), "col": col, "rot": _rng.randf() * PI, "spin": _rng.randf_range(-6.0, 6.0), "kind": "spark"})


func _fly(amount: int) -> void:
	var start := Vector2(Hud.W / 2.0, Hud.H * 0.74)
	if Ui.calm_motion:
		fire("carry_land")      # no flight: the top bar's figure just brightens
		return
	_flyers.append({"from": start, "age": 0.0, "amount": amount})
	burst(start, 8, Gfx.GOLD, 140.0)


func step(delta: float) -> void:
	delta = clampf(delta, 0.0, 0.05)
	for p in _parts:
		p["age"] += delta
		p["p"] += p["v"] * delta
		p["v"] *= 1.0 - minf(1.0, 4.0 * delta)
		p["v"].y -= 20.0 * delta       # a gentle float upwards, like dust in a lamp beam
		p["rot"] += p["spin"] * delta
	_parts = _parts.filter(func(p): return p["age"] < p["life"])
	for f in _flyers:
		f["age"] += delta
		if f["age"] >= FLY and not f.get("landed", false):
			f["landed"] = true
			fire("carry_land", f["amount"])
			if haul_anchor.x >= 0.0:
				burst(haul_anchor + Vector2(40, 0), 8, Gfx.GOLD, 110.0)
	_flyers = _flyers.filter(func(f): return f["age"] < FLY + 0.05)


const FLY := 0.55


## Sparkles and flying chips: on the fast layer, after everything else in the heist.
func draw(ci: CanvasItem) -> void:
	for p in _parts:
		var k: float = p["age"] / p["life"]
		var a := (1.0 - k) * minf(1.0, p["age"] / 0.05)
		var r: float = p["r"] * (1.0 - 0.5 * k)
		if p["kind"] == "spark":
			Ui.sparkle(ci, p["p"], r * 1.6, Color(p["col"].lightened(0.35), a), p["rot"])
		else:
			ci.draw_circle(p["p"], r, Color(p["col"].lightened(0.25), a * 0.9))
	if haul_anchor.x < 0.0:
		return
	for f in _flyers:
		var k := clampf(f["age"] / FLY, 0.0, 1.0)
		var e := k * k * (3.0 - 2.0 * k)
		var to := haul_anchor + Vector2(40, 0)
		var mid: Vector2 = (f["from"] + to) / 2.0 + Vector2(-90, 30)
		var p: Vector2 = f["from"].lerp(mid, e).lerp(mid.lerp(to, e), e)     # a curve up to the top bar
		var s := lerpf(1.25, 0.7, e) * (1.0 + 0.25 * Ui.bump(f["age"], 0.3))
		var txt := "+" + Progression.money(int(f["amount"]))
		var w := Gfx.text_w(Gfx.display(), txt, 20) + 22.0
		Ui.scale_at(ci, p, s)
		Ui.rrect(ci, Rect2(p - Vector2(w / 2.0, 15), Vector2(w, 30)), Color(Ui.INK_1, 0.86), 15, Color(Gfx.GOLD, 0.7), 1.0)
		Ui.display_c(ci, p + Vector2(0, 1), txt, 20, Gfx.GOLD)
		ci.draw_set_transform(Vector2.ZERO)
		if _rng.randf() < 0.5 * density() and not Ui.calm_motion:
			_parts.append({"p": p + Vector2(_rng.randf_range(-w / 2.0, w / 2.0), _rng.randf_range(-8, 8)), "v": Vector2(0, 20), "age": 0.0,
				"life": 0.35, "r": 2.5, "col": Gfx.GOLD, "rot": 0.0, "spin": 0.0, "kind": "dot"})
			if _parts.size() > MAX_PARTS:
				_parts.pop_front()


func busy() -> bool:
	return not _parts.is_empty() or not _flyers.is_empty()
