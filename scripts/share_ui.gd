extends Control
## The payout receipt's Share sheet (scripts/payout_ui.gd: S, gamepad X, a click or a tap on
## "Share"): it draws the share picture (scripts/share_card.gd), shows it, and offers what
## this device can do with it.
##   Desktop: the picture is saved at once to user://shares/ (the game's own data folder);
##     Open folder shows it in the file manager, Copy link copies the demo's link.
##   Browser: Share picture hands it to the phone's share sheet (navigator.share with the file,
##     where the browser can), Download picture saves it, Copy link copies the link.
## Every button acts inside the press (the browser needs the click's user activation; the
## picture is ready before the buttons are). A child of the receipt, which hands it every
## event while it is open. Presentation only.

const Card := preload("res://scripts/share_card.gd")

var game
var info := {}
var image: Image = null
var tex: ImageTexture = null
var saved_path := ""           # desktop: where the picture went (user://shares/...)
var png := PackedByteArray()
var can_share := false         # browser: navigator.share takes files here
var _t0 := 0.0
var _hits: Array = []          # [Rect2, action]
var _press := ""
var _press_at := Vector2.INF
var _toast := ""
var _toast_at := -10.0
var _toast_bad := false
var _wait := ""                # web: "copy" / "share" waiting on the page's answer
var _wait_at := 0.0
var _gen := 0                  # bumps on every open (a late render never lands in a newer sheet)

## The folder pictures go to (tests point it elsewhere; `--no-save` runs use the temp folder).
static var save_dir := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


static func shares_dir() -> String:
	if save_dir != "":
		return save_dir
	if "--no-save" in OS.get_cmdline_user_args():
		return OS.get_temp_dir().path_join("echoloop_shares_test")
	return "user://shares"


## Opens the sheet for the receipt `p` (Progression.last_payout) and starts drawing the card.
func open(g, p: Dictionary) -> void:
	game = g
	info = Card.info_from(g, p)
	image = null
	tex = null
	saved_path = ""
	png = PackedByteArray()
	_toast = ""
	_press = ""
	_wait = ""
	_t0 = Gfx.now()
	_gen += 1
	visible = true
	if OS.has_feature("web"):
		var r = JavaScriptBridge.eval("!!(navigator.share && navigator.canShare && window.File)", true)
		can_share = r == true
	_render(_gen)


func close() -> void:
	visible = false
	_press = ""
	_wait = ""


func ready_() -> bool:
	return image != null


func _render(gen: int) -> void:
	var img: Image = await Card.render(self, info)
	if gen != _gen or not is_inside_tree():
		return
	image = img
	tex = ImageTexture.create_from_image(img)
	png = img.save_png_to_buffer()
	if not OS.has_feature("web"):
		_save()


func file_name() -> String:
	var slug := String(info.get("title", "heist")).to_lower().strip_edges()
	var out := ""
	for ch in slug:
		out += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "_"
	while out.contains("__"):
		out = out.replace("__", "_")
	var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("T", "_")
	return "echo_loop_%s_%s.png" % [out.trim_prefix("_").trim_suffix("_"), stamp]


func _save() -> void:
	var dir := shares_dir()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir) if dir.begins_with("user://") else dir)
	var path := dir.path_join(file_name())
	if image.save_png(path) == OK:
		saved_path = path
	else:
		_say("Couldn't save the picture", true)


func _say(s: String, bad := false) -> void:
	_toast = s
	_toast_at = Gfx.now()
	_toast_bad = bad


func _sound(n: String, db := -10.0, pitch := 1.0) -> void:
	if game != null and is_instance_valid(game) and game.has_method("_play_ui"):
		game._play_ui(n, db, pitch)


func _process(_d: float) -> void:
	if not visible:
		return
	if _wait == "copy":
		var r: String = Clip.poll()
		if r != "wait" or Gfx.now() - _wait_at > 2.0:
			_wait = ""
			_link_copied(r == "ok")
	elif _wait == "share":
		var s = JavaScriptBridge.eval("window.__echoShare", true)
		if s != null:
			_wait = ""
			match String(s):
				"ok":
					_say("Shared")
				"cancel":
					pass
				_:
					_say("Couldn't share: try Download picture", true)
	queue_redraw()


# ---------------------------------------------------------------- actions

## The buttons this device gets: [action, caption, key, pad button].
func buttons() -> Array:
	var out: Array = []
	if OS.has_feature("web"):
		if can_share:
			out.append(["share", "Share picture", "ENTER", JOY_BUTTON_A])
			out.append(["download", "Download", "D", JOY_BUTTON_Y])
		else:
			out.append(["download", "Download picture", "ENTER", JOY_BUTTON_A])
	else:
		out.append(["folder", "Open folder", "ENTER", JOY_BUTTON_A])
	out.append(["link", "Copy link", "C", JOY_BUTTON_X])
	out.append(["close", "Close", "ESC", JOY_BUTTON_B])
	return out


func act(what: String) -> void:
	match what:
		"close":
			close()
			_sound("lever", -10.0, 0.9)
		"link":
			var r: String = Clip.copy(Card.LINK)
			_sound("button", -8.0, 1.5)
			if r == "wait":
				_wait = "copy"
				_wait_at = Gfx.now()
			else:
				_link_copied(r == "ok")
		"folder":
			if saved_path == "":
				_say("The picture is still being drawn", true)
				return
			_sound("button", -8.0, 1.4)
			if DisplayServer.get_name() != "headless" and not "--no-save" in OS.get_cmdline_user_args():
				OS.shell_show_in_file_manager(ProjectSettings.globalize_path(saved_path))
			_say("Opened the shares folder")
		"download":
			if png.is_empty():
				_say("The picture is still being drawn", true)
				return
			_sound("button", -8.0, 1.4)
			if OS.has_feature("web"):
				JavaScriptBridge.download_buffer(png, file_name(), "image/png")
			_say("Picture downloaded")
		"share":
			if png.is_empty():
				_say("The picture is still being drawn", true)
				return
			_sound("button", -8.0, 1.4)
			var r = JavaScriptBridge.eval(SHARE_JS % [JSON.stringify(Marshalls.raw_to_base64(png)), JSON.stringify(file_name()),
				JSON.stringify("We cracked %s in Take It Back. Play the free demo: %s" % [info.get("title", "a heist"), Card.LINK])], true)
			if String(r) == "wait":
				_wait = "share"
				_wait_at = Gfx.now()
			else:
				JavaScriptBridge.download_buffer(png, file_name(), "image/png")     # (no share sheet here after all)
				_say("Picture downloaded")


func _link_copied(ok: bool) -> void:
	if ok:
		_say("Link copied")
	else:
		_say("Couldn't copy: the link is %s" % Card.LINK_SHORT, true)


## The phone's share sheet with the picture as a file (%s: the PNG as base64, the file name,
## the message; JSON strings). "wait" while the sheet is up (window.__echoShare: "ok",
## "cancel" or "fail"), "no" if this browser can't share files.
const SHARE_JS := """(function (b64, name, text) {
		window.__echoShare = null;
		try {
			var bin = atob(b64), u = new Uint8Array(bin.length);
			for (var i = 0; i < bin.length; i++) u[i] = bin.charCodeAt(i);
			var f = new File([u], name, {type: 'image/png'});
			if (!(navigator.canShare && navigator.canShare({files: [f]}))) return 'no';
			navigator.share({files: [f], title: 'Take It Back', text: text}).then(function () { window.__echoShare = 'ok'; },
				function (e) { window.__echoShare = (e && e.name === 'AbortError') ? 'cancel' : 'fail'; });
			return 'wait';
		} catch (e) { return 'no'; }
	})(%s, %s, %s)"""


# ---------------------------------------------------------------- input

## One event from the receipt (mouse positions in the receipt's coordinates).
func handle(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		for b in buttons():
			if k == Ui.hint_keycode(String(b[2])) or (b[2] == "ENTER" and k in [KEY_KP_ENTER, KEY_SPACE]):
				act(b[0])
				return
		if k == KEY_BACKSPACE:
			act("close")
		return
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_START:
			act("close")
			return
		for b in buttons():
			if event.button_index == b[3]:
				act(b[0])
				return
		return
	if event is InputEventMouseButton:
		var e := event as InputEventMouseButton
		if e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
			act("close")
			return
		if e.button_index != MOUSE_BUTTON_LEFT:
			return
		if e.pressed:
			_press = _hit_at(e.position)
			_press_at = e.position
			return
		var was := _press
		_press = ""
		if was == "" or _hit_at(e.position) != was or e.position.distance_to(_press_at) > 24.0:
			return
		if was == "outside":
			act("close")
		elif was not in ["card", "picture"]:
			act(was)


func _hit_at(p: Vector2) -> String:
	for h in _hits:
		if (h[0] as Rect2).has_point(p):
			return h[1]
	return "outside"


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	Gfx.font_context(get_instance_id())
	_draw_sheet()
	Gfx.font_context_end()


func _draw_sheet() -> void:
	var par = get_parent()
	var W: float = par.W if par != null and par.get("W") != null else size.x
	var H: float = par.H if par != null and par.get("H") != null else size.y
	var a := Ui.ease_out((Gfx.now() - _t0) / Ui.MED)
	Ui.scrim(self, Gfx.bleed(self, Rect2(0, 0, W, H)), a)
	draw_rect(Gfx.bleed(self, Rect2(0, 0, W, H)), Color(Ui.INK_0, 0.5 * a))
	var c := Ui.compact
	var r := Rect2(8, 6, W - 16, H - 12) if c else Rect2(W / 2.0 - 360, H / 2.0 - 280, 720, 560)
	r.position.y += (1.0 - a) * 12.0
	_hits = [[r, "card"]]
	Ui.panel(self, r, 1, 1.0, Gfx.GOLD)
	var pad := 16.0 if c else 32.0
	var x := r.position.x + pad
	var y := r.position.y + (24.0 if c else 38.0)
	Ui.eyebrow(self, Vector2(x, y), "SHARE", Color(Gfx.GOLD, 0.9), 11)
	if not c:
		y += 32.0
		Ui.display(self, Vector2(x, y), "Show your crew how it went", 26, Gfx.TEXT)
	var foot := 56.0 if c else 76.0
	var note_h := 0.0 if c else 26.0
	# the picture, as big as fits (16:9-ish 1200 x 630), with a soft lift
	var top := y + (12.0 if c else 18.0)
	var room := Rect2(x, top, r.size.x - pad * 2.0, r.end.y - foot - note_h - top - 8.0)
	var asp := float(Card.SIZE.x) / Card.SIZE.y
	var pw := minf(room.size.x, room.size.y * asp)
	var pr := Rect2(room.get_center().x - pw / 2.0, room.position.y, pw, pw / asp)
	Ui.shadow(self, pr, 10, 24.0, 0.5)
	if tex != null:
		draw_texture_rect(tex, pr, false)
		_hits.push_front([pr, "picture"])
	else:
		Ui.rrect(self, pr, Color(Ui.INK_0, 1.0), 10)
		Ui.spinner(self, pr.get_center(), 18.0, 1.0)
		Gfx.text_c(self, Gfx.font(), pr.get_center() + Vector2(0, 38), "Drawing the picture…", 12, Gfx.TEXT_DIM)
	Ui.rrect(self, pr, Color(0, 0, 0, 0), 10, Color(1, 1, 1, 0.14), 1)
	if not c:
		var note := ""
		if OS.has_feature("web"):
			note = "A picture for your crew chat, with the link to the free demo."
		elif saved_path != "":
			note = "Saved as %s in the game's shares folder." % saved_path.get_file()
		Gfx.text_c(self, Gfx.font(), Vector2(r.get_center().x, pr.end.y + 22), note, 12, Gfx.TEXT_DIM.lightened(0.15))
	# the buttons
	# (a phone with the corner "‹ Back" up: that is the Close, the others sit right of it)
	var bs := buttons()
	var lo := r.position.x + pad
	if Touch.on and TouchBack.showing:
		bs = bs.filter(func(b): return b[0] != "close")
		lo = maxf(lo, TouchBack.corner_rect("Back", false, Vector2(W, H)).end.x + 16.0)
	var bh := 40.0 if c else 44.0
	var gap := 10.0
	var bw := minf(186.0, (r.end.x - pad - lo - gap * (bs.size() - 1)) / bs.size())
	var bx := (lo + r.end.x - pad) / 2.0 - (bw * bs.size() + gap * (bs.size() - 1)) / 2.0
	var by := r.end.y - foot + (foot - bh) / 2.0
	var gs = GameSettings.inst()
	var touch := Touch.on and Touch.last
	for i in bs.size():
		var b: Array = bs[i]
		var br := Rect2(bx + i * (bw + gap), by, bw, bh)
		_hits.push_front([br, b[0]])
		var busy: bool = b[0] in ["folder", "download", "share"] and image == null
		var down: bool = _press == b[0]
		if i == 0:
			Ui.glow(self, br, 10, Color(Gfx.GOLD, 0.3 if not busy else 0.1), 12.0)
			Ui.grad_rrect(self, br.grow(-1.0 if down else 0.0), Ui.ACCENT_HI, Gfx.GOLD, 10)
		else:
			Ui.rrect(self, br, Color(1, 1, 1, 0.1 if down else 0.06), 10, Color(1, 1, 1, 0.16), 1)
		var col: Color = Ui.ACCENT_INK if i == 0 else Gfx.TEXT
		if busy:
			col = Color(col, 0.5)
		var key := ""
		if not touch and gs != null:
			key = gs.code_label("jb:%d" % b[3]) if gs.using_pad else String(gs.menu_glyph(b[2]))
		var fs := 15 if bw > 150.0 else 13
		var lw := Gfx.text_w(Gfx.heading(), b[1], fs)
		var kw := (Ui.keycap_w(key, 11) + 8.0) if key != "" else 0.0
		if lw + kw > bw - 16.0:
			kw = 0.0
			key = ""
		var lx := br.get_center().x - (lw + kw) / 2.0
		draw_string(Gfx.heading(), Vector2(lx, br.get_center().y + 5), b[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		if key != "":
			Ui.keycap_c(self, lx + lw + 8, br.get_center().y, key, 11)
	if _toast != "":
		Ui.toast(self, Vector2(r.get_center().x, by - (24.0 if c else 30.0)), _toast, Gfx.DANGER if _toast_bad else Gfx.GOOD,
			Gfx.now() - _toast_at, 2.8)
