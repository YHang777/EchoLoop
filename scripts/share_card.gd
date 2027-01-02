class_name ShareCard
extends Control
## The picture the payout receipt's Share button makes (scripts/share_ui.gd): 1200 × 630 (a
## link preview's shape), drawn offscreen in a SubViewport in the menus' own style: the heist's
## name, its stars, loops / time / take, the crew as the cute striped eggs in their seat
## colours with their names (online: the names they chose, Net.label; offline: "Player A"),
## and the free demo's link. No new assets: the eggs are MenuPeek.egg, the type is Gfx's.
## Presentation only: never read by the simulation.

const SIZE := Vector2i(1200, 630)
const LINK := "https://yhang777.github.io/TakeItBack/"
const LINK_SHORT := "yhang777.github.io/TakeItBack"

var info := {}
var drawn := PackedStringArray()     # every string drawn last time (tests)
static var last_drawn := PackedStringArray()     # ...of the last card any render drew (tests)


## What the card says, from the game and its payout receipt (Progression.last_payout).
static func info_from(g, p: Dictionary) -> Dictionary:
	var title := String(p.get("level", "Heist"))
	if title.contains(". "):
		title = title.get_slice(". ", 1)
	var job := int(p.get("level_index", 0))
	var crew: Array = []
	var seats: Array = (g.players as Array) if g != null and g.get("players") is Array else ["A"]
	var online: bool = g != null and g.get("net") != null and bool(g.net.active)
	for s in seats:
		var seat := String(s)
		crew.append({"seat": seat, "name": Net.label(g, seat), "color": Gfx.PLAYER.get(seat, Gfx.TEXT)})
	var d: Dictionary = p.get("d", {}) if p.get("d", {}) is Dictionary else {}
	var q: Dictionary = p.get("p", {}) if p.get("p", {}) is Dictionary else {}
	var ticks := int(p.get("time", 0))
	var tw := 0         # the heist twist that was on (twists.gd), if any: a badge by the job's name
	if g != null and g.get("level") != null and g.level != null and g.level.twist is Dictionary:
		tw = int(g.level.twist.get("id", 0))
	return {
		"twist": tw if tw > 0 and tw < Twists.COUNT else 0,
		"title": title,
		"job": _job_label(job),
		"won": String(p.get("result", "won")) == "won",
		"stars": clampi(int(p.get("stars", 0)), 0, 3),
		"loops": int(p.get("loops", 1)),
		"par": int(p.get("par", 0)),
		"time": time_text(ticks),
		"take": Progression.money(int(q.get("net", 0))),
		"stamp": "UNSEEN" if d.get("ghost_job", false) else ("CLEAN" if d.get("clean", false) else ""),
		"crew": crew,
		"online": online,
		"record": not (p.get("records", {}) as Dictionary).is_empty() if p.get("records", {}) is Dictionary else false,
		"date": Time.get_date_string_from_system(),
	}


static func _job_label(job: int) -> String:
	if LevelGen.is_dealt(job):
		return "%s job" % String(LevelGen.tier_info(LevelGen.tier_of(job))["name"]).capitalize()
	return "Heist %d" % (job + 1)


## Sim ticks (60 a second) as "1:42".
static func time_text(ticks: int) -> String:
	var s := maxi(ticks, 0) / 60
	return "%d:%02d" % [s / 60, s % 60]


## The crew's labels as the card prints them (tests).
static func crew_labels(inf: Dictionary) -> Array:
	return (inf.get("crew", []) as Array).map(func(c): return String(c["name"]))


## Draws the card offscreen and returns it (await it: it takes a frame or two). Headless
## (no renderer) gives a blank image of the same size.
static func render(parent: Node, inf: Dictionary) -> Image:
	var vp := SubViewport.new()
	vp.size = SIZE
	vp.transparent_bg = false
	vp.disable_3d = true
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		vp.msaa_2d = Viewport.MSAA_4X      # (smoother egg edges; the Compatibility renderer has no 2D MSAA)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var card := ShareCard.new()
	card.info = inf
	card.size = Vector2(SIZE)
	vp.add_child(card)
	parent.add_child(vp)
	var tree := parent.get_tree()
	await tree.process_frame
	var img: Image = null
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		img = vp.get_texture().get_image()
	else:
		await tree.process_frame      # (no renderer: no frame_post_draw; the card still draws its text)
	if img == null or img.is_empty():
		img = Image.create_empty(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
		img.fill(Ui.INK_0)
	if img.get_format() != Image.FORMAT_RGB8:
		img.convert(Image.FORMAT_RGB8)     # (no alpha: smaller, and a chat app shows no checkerboard)
	vp.queue_free()
	return img


func _draw() -> void:
	drawn.clear()
	Gfx.font_context(get_instance_id())
	_draw_card()
	Gfx.font_context_end()
	last_drawn = drawn.duplicate()


func _s(f: Font, p: Vector2, s: String, fs: int, col: Color, w := -1.0) -> void:
	drawn.append(s)
	draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, w, fs, col)


func _draw_card() -> void:
	var W := float(SIZE.x)
	var H := float(SIZE.y)
	var full := Rect2(0, 0, W, H)
	# ---- the menus' backdrop, a little richer: deep ink, a warm key light, a cold echo light
	draw_rect(full, Ui.INK_1.lightened(0.03))
	Ui.vfade(self, Rect2(0, H * 0.25, W, H * 0.75), Ui.INK_0, true)
	Ui.light(self, Vector2(260, 60), Vector2(620, 340), Color(Gfx.GOLD, 0.11))
	Ui.light(self, Vector2(900, 380), Vector2(520, 330), Color(Gfx.GHOST_TINT, 0.09))
	Ui.blueprint(self, full, 0.022)
	Ui.vfade(self, Rect2(0, H - 220, W, 220), Color(0, 0, 0, 0.35), true)
	var x := 72.0
	# ---- the job, its name, the gold rule
	var won: bool = info.get("won", true)
	var head := ("HEIST COMPLETE  ·  " if won else "") + String(info.get("job", "Heist")).to_upper()
	_s(Gfx.caps(), Vector2(x, 92), head, 15, Color(Gfx.GOLD, 0.95))
	_draw_twist(Vector2(x + Gfx.text_w(Gfx.caps(), head, 15) + 18.0, 87.0))
	var title := String(info.get("title", "Heist"))
	var fs := 72
	while fs > 36 and Gfx.text_w(Gfx.display(), title, fs) > 560.0:
		fs -= 2
	_s(Gfx.display(), Vector2(x, 106 + fs * 0.8 + 2), title, fs, Color(0, 0, 0, 0.4))
	_s(Gfx.display(), Vector2(x, 106 + fs * 0.8), title, fs, Gfx.TEXT)
	var ry := 106 + fs * 0.8 + 22
	Ui.glow(self, Rect2(x, ry, 64, 5), 2.5, Color(Gfx.GOLD, 0.3), 6.0)
	Ui.rrect(self, Rect2(x, ry, 64, 5), Gfx.GOLD, 2.5)
	# ---- the stars, big, with a soft glow behind the earned ones
	var stars: int = info.get("stars", 0)
	var sy := ry + 64
	for s in 3:
		var c := Vector2(x + 30 + s * 68, sy)
		if s < stars:
			Ui.light(self, c, Vector2(56, 56), Color(Gfx.GOLD, 0.22))
			Gfx.star(self, c + Vector2(0, 3), 27.0, Color(0, 0, 0, 0.35))
			Gfx.star(self, c, 27.0, Gfx.GOLD)
			Gfx.star(self, c + Vector2(-4, -5), 9.0, Color(1, 0.95, 0.8, 0.45))
		else:
			Ui.star_outline(self, c, 27.0, Color(1, 1, 1, 0.3), 2.0)
	_s(Gfx.bold(), Vector2(x + 226, sy + 7), "%d of 3 stars" % stars, 18, Gfx.TEXT_DIM.lightened(0.2))
	# ---- loops / time / take: three tiles
	var ty := sy + 52
	var tiles := [["LOOPS", str(info.get("loops", 1)), ("Par %d" % int(info["par"])) if int(info.get("par", 0)) > 0 else ""],
		["TIME", String(info.get("time", "0:00")), "New record" if info.get("record", false) else ""],
		["TAKE", String(info.get("take", "$0")), "After the fence"]]
	for i in tiles.size():
		var r := Rect2(x + i * 178, ty, 166, 104)
		Ui.panel(self, r, 2, 1.0, Gfx.GOLD if i == 2 else Color(0, 0, 0, 0), 14.0)
		Ui.eyebrow(self, r.position + Vector2(18, 30), tiles[i][0], Gfx.TEXT_DIM.lightened(0.1), 13)
		drawn.append(tiles[i][0])
		var vs := String(tiles[i][1])
		var vfs := 40
		while vfs > 22 and Gfx.text_w(Gfx.display(), vs, vfs) > r.size.x - 32:
			vfs -= 2
		_s(Gfx.display(), r.position + Vector2(18, 72), vs, vfs, Gfx.GOLD if i == 2 else Gfx.TEXT)
		if tiles[i][2] != "":
			_s(Gfx.font(), r.position + Vector2(18, 93), String(tiles[i][2]), 14,
				Gfx.GOOD.lightened(0.2) if tiles[i][2] == "New record" else Gfx.TEXT_DIM)
	# ---- the crew on the right: the eggs on a lit floor, their echoes behind them
	_draw_crew(Rect2(650, 40, 510, 470))
	# ---- a stamp for a clean job (landed: since well past its slam)
	var st := String(info.get("stamp", ""))
	if st != "":
		var sc := Color(0.42, 0.78, 1.0) if st == "UNSEEN" else Gfx.GOOD.lightened(0.15)
		Ui.stamp(self, Vector2(1060, 92), st, sc, 10.0, 30, 0.16)
		drawn.append(st)
	# ---- the foot: the wordmark and the way in
	var fy := H - 76
	draw_rect(Rect2(0, fy, W, 76), Color(Ui.INK_0, 0.82))
	Ui.rule(self, Vector2(0, fy), W, Color(Gfx.GOLD, 0.4))
	_s(Gfx.display(), Vector2(x, fy + 50), "TAKE IT BACK", 34, Color.WHITE)
	var ww := Gfx.text_w(Gfx.display(), "TAKE IT BACK", 34)
	Ui.rrect(self, Rect2(x + ww + 16, fy + 36, 28, 3), Gfx.GOLD, 1.5)
	_s(Gfx.font(), Vector2(x + ww + 54, fy + 44), "Raccoons, loot, and 4 seconds to take back", 15, Gfx.TEXT_DIM.lightened(0.15))
	var lw := Gfx.text_w(Gfx.bold(), LINK_SHORT, 20)
	var lx := W - 72 - lw
	_s(Gfx.caps(), Vector2(lx, fy + 30), "PLAY THE FREE DEMO", 12, Color(Gfx.GOLD, 0.85))
	_s(Gfx.bold(), Vector2(lx, fy + 55), LINK_SHORT, 20, Gfx.TEXT)


## The heist twist's badge (a "Night Cat" job): its glyph and name in its colour, in a pill.
func _draw_twist(p: Vector2) -> void:
	var tw := int(info.get("twist", 0))
	if tw <= 0:
		return
	var inf := Twists.info(tw)
	var col: Color = inf.get("col", Gfx.GOLD)
	var nm := String(inf["name"])
	var w := Gfx.text_w(Gfx.bold(), nm, 16) + 50.0
	var r := Rect2(p.x, p.y - 15.0, w, 30.0)
	Ui.rrect(self, r, Color(col, 0.12), 15, Color(col, 0.6), 1.5)
	TwistsHud.draw_icon(self, r.position + Vector2(16, 15), tw, 10.0)
	_s(Gfx.bold(), r.position + Vector2(32, 21), nm, 16, col.lightened(0.25))


## The crew in the box `b`: one to four eggs in their seat colours, the first waving, each
## with an echo or two trailing behind (their past selves) and a name tag under it.
func _draw_crew(b: Rect2) -> void:
	var crew: Array = info.get("crew", [])
	var n := maxi(crew.size(), 1)
	var ry: float = [100.0, 88.0, 74.0, 64.0][n - 1]
	var floor_y := b.end.y - 92.0
	var cxm := b.get_center().x
	Ui.light(self, Vector2(cxm, floor_y - 120), Vector2(300, 220), Color(1, 0.92, 0.78, 0.07))
	Gfx.ellipse(self, Vector2(cxm, floor_y + 6), Vector2(250, 34), Color(0, 0, 0, 0.32), 40)
	Gfx.ellipse(self, Vector2(cxm, floor_y + 2), Vector2(210, 24), Color(1, 0.9, 0.7, 0.05), 40)
	var gap := minf(b.size.x / n, ry * 2.6)
	var x0 := cxm - gap * (n - 1) / 2.0
	for i in crew.size():
		var c: Dictionary = crew[i]
		var col: Color = c["color"]
		var bob: float = [0.0, -10.0, 4.0, -6.0][i % 4]
		var pos := Vector2(x0 + i * gap, floor_y - ry + bob)
		var tilt: float = [-0.06, 0.05, -0.03, 0.07][i % 4]
		# the echoes: the same egg, ghostly, a step behind
		for e in (2 if n <= 2 else 1):      # (a big crew: one echo each, so they never crowd the tiles)
			var ep := pos + Vector2(-ry * (0.55 + e * 0.5) * (1.0 if n <= 2 else 0.8), -ry * (0.08 + e * 0.06))
			draw_set_transform(ep, tilt - 0.08 * (e + 1), Vector2.ONE * (0.92 - e * 0.06))
			MenuPeek.loaf(self, ry, col.lerp(Gfx.GHOST_TINT, 0.55), 0.16 - e * 0.06, Vector2.ZERO, 0.0, -1.0, false)
		draw_set_transform(Vector2.ZERO)
		Gfx.ellipse(self, Vector2(pos.x, floor_y + 4), Vector2(ry * 0.8, ry * 0.16), Color(0, 0, 0, 0.35), 24)
		draw_set_transform(pos, tilt)
		var look := Vector2(0.4 if i < crew.size() / 2.0 else -0.4, 0.2)
		MenuPeek.loaf(self, ry, col, 1.0, look, 0.0, 0.5 if i == 0 else -1.0, true, 1.0 if i == 0 else -1.0)
		draw_set_transform(Vector2.ZERO)
		# the name tag: a chip with the seat letter, the name in the seat's colour
		var nfs := 17 if n <= 2 else 15
		var nm := Ui.fit(Gfx.bold(), String(c["name"]), nfs, gap - 46.0)
		drawn.append(nm)
		var tw := Gfx.text_w(Gfx.bold(), nm, nfs)
		var tag := Rect2(pos.x - (tw + 42) / 2.0, floor_y + 34, tw + 42, 34)
		Ui.rrect(self, tag, Color(Ui.INK_2, 0.95), 17, Color(col, 0.6), 1.5)
		Ui.crew_chip(self, tag.position + Vector2(18, 17), String(c["seat"]), 20.0)
		draw_string(Gfx.bold(), tag.position + Vector2(32, 17 + nfs * 0.36), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs, col.lerp(Color.WHITE, 0.4))
	# a few sparkles over the crew (the loot glints)
	for p in [[Vector2(cxm - 210, b.position.y + 70), 9.0], [Vector2(cxm + 200, b.position.y + 40), 12.0],
			[Vector2(cxm + 120, b.position.y + 120), 6.0], [Vector2(cxm - 120, b.position.y + 20), 7.0]]:
		Ui.sparkle(self, p[0], p[1], Color(Gfx.GOLD, 0.8), 0.3)
