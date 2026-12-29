class_name TouchLayout
extends RefCounted
## Where the on-screen touch controls go (scripts/touch_controls.gd draws and reads them).
## Planned for a phone held in landscape, in logical px (on a phone the compact canvas has
## one px per CSS px, about 667 x 375 to 1200 x 540; a tablet about 1024 x 768):
##   left thumb   the move stick (floating: wherever the thumb lands in the left 40%; or fixed)
##   right thumb  Use, the biggest (80 px), in the corner; Run, Throw, Ping and Tablet (60 px)
##                in an arc around it. Throw shows only while you carry something
##   top corner   the rare ones, 56 px: Menu, Done (rewind), Emote, View, out of the thumb arcs
##   top left     the kit slots: the HUD's own kit tiles, tapped (gear_hud.gd), under the top bar
##   left thumb   Note (56 px) just right of the stick's rest: tap drops "Wait here", hold opens
##                the note wheel (slide to pick). The right thumb's arc and corner are full
##   the rest     drag to look
## Nothing goes into the safe-area insets (the notch, the rounded corners) or onto the HUD's
## text (hud_zones: the HUD keeps to them on a phone). "Left-handed" mirrors every button
## and the stick side; "Compact" draws them smaller. The Edit layout screen moves and
## resizes single buttons: saved per preset in the settings file (touch_layout), as an
## offset from the nearest corner, so a layout carries over between screen sizes.
## Display and input only: the buttons send the same input actions as the keyboard.

const PRESETS := ["Default", "Left-handed", "Compact"]
const PRESET_K := [1.0, 1.0, 0.8]       # button scale per preset
const R_PRIMARY := 40.0     # Use: 80 px across at 100 %
const R_SECOND := 30.0      # 60 px
const R_RARE := 28.0        # 56 px
const GAP := 12.0           # the least room between two buttons
const EDGE := 12.0
const ARC := 112.0          # Use's centre to the arc buttons' centres (at 100 %)
const TOP_BAR_H := 64.0
const RARE_W := 112.0       # the top corner the rare buttons use (the HUD's top plates keep out of it)
const KIT_ROW := Rect2(EDGE, 66, 250, 52)   # (top left; top right when left-handed)
const OBJ_W := 220.0        # the objective plate's widest on a phone (hud.gd fits its text)
const STICK_R := 56.0       # the stick ring at 100 %
const LEFT_ZONE := 0.4
const MIN_K := 0.55         # never shrunk past this to fit a small screen
const GRID := 8.0           # Edit layout snaps to this
const NOTE_DY := 30.0       # the Note button sits this much lower than the stick's centre

## Button ids, their labels and size class. Order: drawing and hit order.
const BUTTONS := {
	"p1_use": ["USE", "primary"],
	"p1_sprint": ["RUN", "second"],
	"p1_throw": ["THROW", "second"],
	"p1_ping": ["PING", "second"],
	"p1_tablet": ["TABLET", "second"],
	"esc": ["MENU", "rare"],
	"p1_done": ["DONE", "rare"],
	"p1_emote": ["EMOTE", "rare"],
	"p1_camera": ["VIEW", "rare"],
	"p1_note": ["NOTE", "rare"],
}
const ARC_ANGLES := {"p1_sprint": 180.0, "p1_throw": 220.0, "p1_ping": 260.0, "p1_tablet": 300.0}
## The rare buttons, from the top-right corner: [x in from the right edge, y down from the top].
const RARE_AT := {"esc": Vector2(36, 38), "p1_done": Vector2(36, 108), "p1_emote": Vector2(106, 108), "p1_camera": Vector2(176, 108)}


static func radius_of(id: String) -> float:
	match String(BUTTONS[id][1]):
		"primary": return R_PRIMARY
		"second": return R_SECOND
	return R_RARE


## The least radius a button keeps however small the screen: 44 px across (a fingertip), and
## room for its label at the phone's smallest text (12 px caps, touch_controls.gd _button) with
## 3 px of air each side at the label's cap height, so a label never touches the rim or spills.
const MIN_R := 22.0
const LABEL_PX := 12
static var _min_r := {}


static func min_r(id: String) -> float:
	if _min_r.has(id):
		return _min_r[id]
	var w := Gfx.text_w(Gfx.caps(), String(BUTTONS[id][0]), LABEL_PX)
	var r := maxf(MIN_R, ceilf(sqrt(pow((w + 6.0) / 2.0, 2.0) + 20.0)))
	_min_r[id] = r
	return r


## The settings this layout reads: {"preset", "size" (70..140), "opacity", "stick" (0 floating,
## 1 fixed), "stick_size", "custom" ({preset: {id: [side_x, side_y, ox, oy, k]}})}.
static func opts_from(gs) -> Dictionary:
	var o := {"preset": 0, "size": 100.0, "opacity": 85.0, "stick": 0, "stick_size": 100.0, "custom": {}}
	if gs == null:
		return o
	o["preset"] = clampi(gs.get_i("touch_preset"), 0, PRESETS.size() - 1)
	o["size"] = gs.get_f("touch_size")
	o["opacity"] = gs.get_f("touch_opacity")
	o["stick"] = gs.get_i("touch_stick")
	o["stick_size"] = gs.get_f("touch_stick_size")
	o["custom"] = parse_custom(String(gs.values.get("touch_layout", "")))
	return o


static func parse_custom(s: String) -> Dictionary:
	if s == "":
		return {}
	var d = JSON.parse_string(s)
	return d if d is Dictionary else {}


## The safe area inside the screen: the insets [left, top, right, bottom] (logical px).
static func safe_rect(size: Vector2, insets: Array) -> Rect2:
	var l := float(insets[0]) if insets.size() == 4 else 0.0
	var t := float(insets[1]) if insets.size() == 4 else 0.0
	var r := float(insets[2]) if insets.size() == 4 else 0.0
	var b := float(insets[3]) if insets.size() == 4 else 0.0
	return Rect2(l, t, size.x - l - r, size.y - t - b)


static func left_handed(o: Dictionary) -> bool:
	return int(o.get("preset", 0)) == 1


## Where the HUD draws text on a phone: the touch buttons stay off these. The HUD lays its
## top plates, kit tiles, prompt, carried-item card and crew vote into them (hud.gd).
static func hud_zones(size: Vector2, o: Dictionary, insets: Array = []) -> Dictionary:
	var W := size.x
	var H := size.y
	var sr := safe_rect(size, insets)
	var lh := left_handed(o)
	var z := {}
	# the top plates, beside the rare corner
	var x0 := sr.position.x + EDGE + (RARE_W if lh else 0.0)
	var x1 := sr.end.x - EDGE - (0.0 if lh else RARE_W)
	z["top"] = Rect2(x0, 0, x1 - x0, TOP_BAR_H)
	var kit := KIT_ROW
	kit.position.x = (sr.end.x - EDGE - kit.size.x) if lh else sr.position.x + EDGE
	kit.position.y += sr.position.y
	z["kit"] = kit
	var ow := minf(OBJ_W, roundf(W * 0.3))      # (a narrow phone: the rare corner's third column comes close)
	z["objective"] = Rect2(W / 2.0 - ow / 2.0, 88, ow, 38)
	z["vote"] = Rect2(W / 2.0 - 130, 140, 260, 34)
	z["guide"] = z["vote"]      # the guide's Skip the guide pill and step dots (tutorial.gd): solo, so never with a vote
	z["prompt"] = Rect2(W / 2.0 - 160, H - 70, 320, 38)
	z["timeline"] = Rect2(0, sr.end.y - 30, W, 30)
	var carry := Rect2(sr.position.x + EDGE, sr.end.y - 112, 250, 66)
	if lh:
		carry.position.x = sr.end.x - EDGE - carry.size.x
	z["carry"] = carry
	return z


## Every button now: id -> {"c": centre, "r": radius, "label"}. `show` limits it to the ids
## on screen (Throw only while carrying). Shrinks the whole set (down to MIN_K) when the screen
## is too small for it, so buttons never overlap each other or the HUD's text.
## A short screen (a phone in landscape under 380 px tall, a browser's bars showing) can't fit
## the full set at any scale: then the right thumb's cluster sits lower (Use just over the
## timeline) and every button keeps its min_r. The layout with the fewest problems wins (two
## buttons touching or a button off the safe area worst; one on the HUD's text next), the
## largest scale on a tie. Cached: the touch controls ask several times a frame.
static var _cache := {}


static func resolve(size: Vector2, o: Dictionary, insets: Array = [], show: Array = []) -> Dictionary:
	var key := str([size, o, insets, show])
	if _cache.has(key):
		return _cache[key]
	var k0 := float(o.get("size", 100.0)) / 100.0 * float(PRESET_K[clampi(int(o.get("preset", 0)), 0, 2)])
	var best := {}
	var best_score := INF
	for low in [false, true]:
		var k := k0
		while true:
			var out := _place(size, o, insets, k, show, low)
			var sc := _score(problems(out, size, o, insets))
			if sc < best_score:
				best = out
				best_score = sc
			if sc == 0.0 or k <= MIN_K:
				break
			k = maxf(k - 0.05, MIN_K)
		if best_score == 0.0:
			break
	if _cache.size() > 48:
		_cache.clear()
	_cache[key] = best
	return best


static func _score(bad: Array) -> float:
	var sc := 0.0
	for b in bad:
		sc += 1.0 if " on the HUD " in String(b) else 1000.0
	return sc


static func _place(size: Vector2, o: Dictionary, insets: Array, k: float, show: Array, low := false) -> Dictionary:
	var sr := safe_rect(size, insets)
	var lh := left_handed(o)
	var custom: Dictionary = o.get("custom", {}).get(str(int(o.get("preset", 0))), {})
	var out := {}
	var use := Vector2(sr.end.x - EDGE - 60.0 * k - 28.0, sr.end.y - 70.0 - 30.0 * k)    # the right thumb's rest
	if low:      # (a short screen: just over the timeline)
		use.y = maxf(use.y, sr.end.y - 32.0 - maxf(R_PRIMARY * k, min_r("p1_use")))
	# the arc keeps GAP between neighbours (40 degrees apart) and off Use at any size
	var arc := ARC * k
	var arc_ids := ARC_ANGLES.keys()
	var r_use := maxf(R_PRIMARY * k, min_r("p1_use"))
	for i in arc_ids.size():
		var ra := maxf(R_SECOND * k, min_r(arc_ids[i]))
		arc = maxf(arc, r_use + ra + GAP + 1.0)
		if i + 1 < arc_ids.size():
			var rb := maxf(R_SECOND * k, min_r(arc_ids[i + 1]))
			arc = maxf(arc, (ra + rb + GAP + 1.0) / (2.0 * sin(deg_to_rad(20.0))))
	# the rare corner's grid: each row as tall as its widest button (Menu alone on the first), each
	# column as wide as its widest, GAP apart at any size
	var row_r := [R_RARE * k, R_RARE * k]
	var col_r := [R_RARE * k, R_RARE * k, R_RARE * k]
	for id in RARE_AT:
		var ri := roundi((float(RARE_AT[id].y) - 38.0) / 70.0)
		var ci := roundi((float(RARE_AT[id].x) - 36.0) / 70.0)
		row_r[ri] = maxf(row_r[ri], min_r(id))
		col_r[ci] = maxf(col_r[ci], min_r(id))
	for id in BUTTONS:
		if not show.is_empty() and not id in show:
			continue
		var r := maxf(radius_of(id) * k, min_r(id))
		var c: Vector2
		if id == "p1_use":
			c = use
		elif id == "p1_note":
			c = note_at(size, o, insets, r)
		elif ARC_ANGLES.has(id):
			var ang := deg_to_rad(float(ARC_ANGLES[id]))
			c = use + Vector2(cos(ang), sin(ang)) * arc
		else:
			# the rare corner: a column and a row from the top-right corner, GAP apart at any size
			var at: Vector2 = RARE_AT[id]
			var col := roundi((at.x - 36.0) / 70.0)
			var row := roundi((at.y - 38.0) / 70.0)
			var y := sr.position.y + 10.0 + float(row_r[0])
			if row == 1:
				y += float(row_r[0]) + GAP + 2.0 + float(row_r[1])
			var x := sr.end.x - 8.0 - float(col_r[0])
			for j in col:
				x -= float(col_r[j]) + GAP + 1.0 + float(col_r[j + 1])
			c = Vector2(x, y)
		if lh and id != "p1_note":       # (note_at mirrors with the stick)
			c.x = sr.position.x + sr.end.x - c.x
		if custom.has(id):
			var e: Array = custom[id]
			if e.size() == 5:
				var cx: float = sr.position.x + float(e[2]) if String(e[0]) == "l" else sr.end.x - float(e[2])
				var cy: float = sr.position.y + float(e[3]) if String(e[1]) == "t" else sr.end.y - float(e[3])
				r = maxf(radius_of(id) * k * clampf(float(e[4]), 0.7, 1.4), min_r(id))
				c = Vector2(cx, cy)
		c = clamp_in(c, r, sr)
		out[id] = {"c": c, "r": r, "label": String(BUTTONS[id][0])}
	return out


static func clamp_in(c: Vector2, r: float, sr: Rect2) -> Vector2:
	return Vector2(clampf(c.x, sr.position.x + r + 4.0, sr.end.x - r - 4.0), clampf(c.y, sr.position.y + r + 4.0, sr.end.y - r - 4.0))


## What's wrong with a layout: off the safe area, two buttons closer than GAP, or a button
## on the HUD's text. Empty when it's good.
static func problems(lay: Dictionary, size: Vector2, o: Dictionary, insets: Array = []) -> Array:
	var bad: Array = []
	var sr := safe_rect(size, insets)
	var zones := hud_zones(size, o, insets)
	var ids := lay.keys()
	for i in ids.size():
		var a: Dictionary = lay[ids[i]]
		var ra := Rect2(a["c"] - Vector2.ONE * a["r"], Vector2.ONE * a["r"] * 2.0)
		if not sr.encloses(ra):
			bad.append("%s off the safe area" % ids[i])
		for j in range(i + 1, ids.size()):
			var b: Dictionary = lay[ids[j]]
			if (a["c"] as Vector2).distance_to(b["c"]) < a["r"] + b["r"] + GAP - 0.01:
				bad.append("%s on %s" % [ids[i], ids[j]])
		for zn in zones:
			if _circle_hits(a["c"], a["r"], zones[zn]):
				bad.append("%s on the HUD %s" % [ids[i], zn])
	return bad


static func _circle_hits(c: Vector2, r: float, z: Rect2) -> bool:
	var q := Vector2(clampf(c.x, z.position.x, z.end.x), clampf(c.y, z.position.y, z.end.y))
	return q.distance_to(c) < r


## The fixed stick's centre and the ring radius (floating: where it rests until a thumb lands).
static func stick(size: Vector2, o: Dictionary, insets: Array = []) -> Array:
	var sr := safe_rect(size, insets)
	var k := float(o.get("size", 100.0)) / 100.0 * float(PRESET_K[clampi(int(o.get("preset", 0)), 0, 2)])
	var R := STICK_R * float(o.get("stick_size", 100.0)) / 100.0 * clampf(k, 0.8, 1.2)
	R = minf(R, (sr.size.y - 112.0 - 124.0) / 2.0 + 20.0)
	R = maxf(R, 36.0)
	var c := Vector2(sr.position.x + EDGE + 28.0 + R, sr.end.y - 124.0 - R)
	c.y = maxf(c.y, KIT_ROW.end.y + sr.position.y + 12.0 + R)
	if left_handed(o):
		c.x = sr.position.x + sr.end.x - c.x
	return [c, R]


## The Note button: beside the stick's resting place, on the screen side of it, a little lower
## (under the crew vote, over the carried-item card). Mirrors with the stick (left-handed).
static func note_at(size: Vector2, o: Dictionary, insets: Array, r: float) -> Vector2:
	var st: Array = stick(size, o, insets)
	var dx: float = st[1] + 8.0 + r + 6.0
	# (a short screen: no lower than the carried-item card's top, hud_zones "carry"; but never up
	# on the crew vote / the guide's Skip pill: a narrow screen keeps those clear first)
	var dy := minf(NOTE_DY, safe_rect(size, insets).end.y - 112.0 - 2.0 - r - float(st[0].y))
	var c: Vector2 = st[0] + Vector2(-dx if left_handed(o) else dx, dy)
	var vote := Rect2(size.x / 2.0 - 130, 140, 260, 34)      # (hud_zones "vote")
	if c.x + r > vote.position.x and c.x - r < vote.end.x:
		c.y = maxf(c.y, vote.end.y + 1.0 + r)
	return c


## The part of the screen where a thumb starts the floating stick.
static func stick_zone(size: Vector2, o: Dictionary) -> Rect2:
	if left_handed(o):
		return Rect2(size.x * (1.0 - LEFT_ZONE), 0, size.x * LEFT_ZONE, size.y)
	return Rect2(0, 0, size.x * LEFT_ZONE, size.y)


## Edit layout: an edited button, back into the settings form (the nearest corner, the offset
## from it, its own size against the preset's).
static func to_entry(c: Vector2, rk: float, sr: Rect2) -> Array:
	var sx := "l" if c.x < sr.get_center().x else "r"
	var sy := "t" if c.y < sr.get_center().y else "b"
	var ox := c.x - sr.position.x if sx == "l" else sr.end.x - c.x
	var oy := c.y - sr.position.y if sy == "t" else sr.end.y - c.y
	return [sx, sy, snappedf(ox, 0.5), snappedf(oy, 0.5), snappedf(clampf(rk, 0.7, 1.4), 0.05)]


static func snap(c: Vector2) -> Vector2:
	return Vector2(snappedf(c.x, GRID), snappedf(c.y, GRID))
