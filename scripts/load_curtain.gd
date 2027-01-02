class_name LoadCurtain
extends CanvasLayer
## Hides the level-load hitch (client-side, visual only; never touches the sim).
##
## Building a heist (Heist3D.build) is a long synchronous step, and the frame after it pays
## for the engine work the build deferred (primitive meshes, material shaders, ~3000 render
## instances: ~100-150 ms on a Legend map, even with the level hidden). Instead of a frozen
## frame of the menu / briefing followed by a stutter, the curtain is put on screen *before*
## the build (`RenderingServer.force_draw`), stays up, opaque, while the first frames of the
## new level settle, then fades out over the briefing overview and hides itself entirely.
##
## wait(text): while the host proves a fresh job on a worker thread (scripts/predeal.gd) the
## curtain dims in with an animated "Casing the building" card and an Esc hint; the level
## build that follows covers it fully (cover), a cancel fades it off (unwait).

const HOLD_FRAMES := 4      # frames after the build kept fully covered (the deferred work + first draws)
const HOLD_MIN := 0.12      # s
const FADE := 0.3           # s

var _rect: ColorRect
var _card: Control          # the drawn card: "Casing the joint…" (cover) or the wait panel
var _frames := 0
var _t := 0.0
var _up := false
var _drawn_at := 0
var _last_us := 0
var _wait := false
var _wait_text := ""
var _wait_t := 0.0
var _text_on := false       # the cover caption (it goes before the fade ends)
var _panel_on := false      # the wait panel (spinner, text, cancel hint)
const WAIT_ALPHA := 0.9
const COVER_TEXT := "Casing the joint…"
var _cover_text := COVER_TEXT
var _cover_ms := 0
# one tip per load, in turn (a counter, not the RNG), and a new one every TIP_EVERY s while a
# deal keeps the card up. A tip is a String, or {"pc": ..., "touch": ...} where a phone says it
# differently ("Tap PING" for "Ping with Q"). {action} names follow the bindings (keyboard / pad,
# GameSettings.hint) or, on a phone, the on-screen button (Touch.LABELS). Shown while the build
# runs, so they cost no extra time.
const TIPS := [
	"Every loop you play becomes an echo. Plan the setup first and save the last loop for the job.",
	"Hold {p1_use} on a plate or a switch until the loop ends: next loop, your echo keeps holding it.",
	{"pc": "Guards hear a sprint four tiles away. Walk near them and keep the stamina for the getaway.",
		"touch": "Guards hear a sprint four tiles away. Walk near them and save {p1_sprint} for the getaway."},
	{"pc": "The tablet ({p1_tablet}) keeps everything you've scouted, from one loop to the next.",
		"touch": "Tap {p1_tablet}: it keeps everything you've scouted, from one loop to the next."},
	{"pc": "Ping with {p1_ping}. Hold it for the wheel: Go here, Danger or Wait.",
		"touch": "Tap {p1_ping} to ping. Hold it and slide for the wheel: Go here, Danger or Wait."},
	{"pc": "Leave an echo note with {p1_note}: your next loops find it where you stood.",
		"touch": "Tap {p1_note} to leave an echo note: your next loops find it where you stood."},
	"Each heist has three stars to earn. Missed one? Run it again and go for the rest.",
	"Heat raises every payout, and how hard the guards look. The Cleaner at the fence brings it down.",
	"A loop where you did nothing isn't kept, so a quick look around costs you nothing.",
	"Feeling queasy? Settings has field of view, head bob and Reduce motion.",
	{"pc": "Done early? Press {p1_done} to end the loop and rewind.",
		"touch": "Done early? Tap {p1_done} to end the loop and rewind."},
	"Watch your echoes: a guard who spots one is just as much trouble as one who spots you.",
]
## The Rush plays by other rules: its own tips (no loops, no echoes).
const RUSH_TIPS := [
	{"pc": "R takes you back 4 seconds, without your loot. Put it in the van first.",
		"touch": "REWIND takes you back 4 seconds, without your loot. Put it in the van first."},
	"Jewels go in your pocket. A gold bar fills your hands.",
	"A friend in the cell? Hold {p1_use} at the bars to let them out.",
	"A guard in your way? {p1_throw} shoves them over.",
	"The alarm goes up with every haul, and it never comes down.",
	"The round plate on the floor opens the vault. Someone can stand on it.",
]
var rush := Callable()      # is the Rush what's loading? (set by the game)
const TIP_EVERY := 6.0      # s, while the wait card stays up
static var _tip_n := -1
var _tip := ""
var _tip_at := 0.0       # _wait_t when the tip last changed


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS     # fades out even while the tree is paused
	_rect = ColorRect.new()
	_rect.color = Color(0.02, 0.022, 0.03)
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)
	_card = Control.new()
	_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.draw.connect(_draw_card)
	_rect.add_child(_card)
	# kept drawn (recorded) but transparent, so showing it is just a modulate change that
	# force_draw can present on the spot
	_rect.modulate.a = 0.0
	_drawn_at = Engine.get_process_frames() + 2


## Covers the screen right now (presents one frame with the curtain) before a heavy build.
func cover(text := COVER_TEXT) -> void:
	_cover_text = text
	_cover_ms = Time.get_ticks_msec()
	_tip = _next_tip()
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	_frames = HOLD_FRAMES
	_t = 0.0
	_up = true
	_wait = false
	_panel_on = false
	_text_on = true
	_rect.visible = true
	_card.queue_redraw()
	_rect.modulate.a = 1.0
	_web_flag(true)
	Sfx.hush()     # a phone: the streamed music fades out before the build's stall, back once steady (sfx.gd)
	RenderingServer.force_draw(true)


## Changes the cover's caption while it is up (a progress line: "Setting up the print shop… 40%").
func caption(text: String) -> void:
	if text != _cover_text:
		_cover_text = text
		_card.queue_redraw()


## Dims the screen with an animated "working" card while the host waits on a job proof.
func wait(text: String) -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless" or _up:
		return
	_wait = true
	_wait_text = text.rstrip(".…") + "…"     # a static ellipsis: the centred line never shifts
	_wait_t = 0.0
	_tip = _next_tip()
	_rect.visible = true
	_panel_on = true
	_text_on = false


## The wait is over (cancelled, or the job is in): fades the card off unless a build covered it.
func unwait() -> void:
	_wait = false


## True while the curtain covers (or is still fading off) the screen.
func is_up() -> bool:
	return _up


func _process(delta: float) -> void:
	if _wait or (not _up and _panel_on):
		# waiting on a proof: ease in (or, once over, out) the dimmed card
		_wait_t += minf(delta, 0.05)
		var a := _rect.modulate.a
		a = move_toward(a, WAIT_ALPHA if _wait else 0.0, minf(delta, 0.05) / 0.25)
		_rect.modulate.a = a
		if _wait and _wait_t - _tip_at >= TIP_EVERY:
			_tip = _next_tip()      # a long deal: the next tip (it fades across, _tip_alpha)
		_card.queue_redraw()
		if not _wait and a <= 0.0:
			_hide()
		return
	if not _up:
		if _rect.visible and Engine.get_process_frames() > _drawn_at:
			_hide()      # (drawn once: its commands stay recorded while hidden)
		return
	var now := Time.get_ticks_usec()
	if _frames > 0 or ShaderWarm.busy():      # (the browser: held while the new level's shaders compile)
		_frames = maxi(_frames - 1, 0)
		_last_us = now
		return
	# wall-clock time (each step capped), not the frame delta: a long build frame or a
	# time-scaled tree must not leave a half-faded curtain and its label over the level
	_t += clampf((now - _last_us) / 1e6, 0.0, 0.05)
	_last_us = now
	if _t < HOLD_MIN:
		return
	var k := clampf((_t - HOLD_MIN) / FADE, 0.0, 1.0)
	_rect.modulate.a = 1.0 - k * k * (3.0 - 2.0 * k)
	if _text_on and k >= 0.6:
		_text_on = false           # the text goes first: never a faint caption over the scene
		_card.queue_redraw()
	if k >= 1.0:
		_up = false
		_hide()
		_web_flag(false)
		if "--web-stats" in OS.get_cmdline_user_args():
			print("[stats] curtain down (%s) after %d ms" % [_cover_text, Time.get_ticks_msec() - _cover_ms])


## The browser: tells the page the curtain covers the game (window.__echoCurtain). A phone's
## Chrome without parallel shader compiles links the page's shader list only then (and under
## its start screen): packaging/web/shell.html "serial". tools/web/glprog.mjs files the links
## behind it apart from the ones a player sees.
func _web_flag(on: bool) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__echoCurtain = %d" % (1 if on else 0), true)


func _hide() -> void:
	_rect.modulate.a = 0.0
	_rect.visible = false
	_text_on = false
	_panel_on = false


## The card, drawn with the UI's own type and keycaps, centred on the 16:9 design canvas
## (so it scales with the rest of the UI).
func _draw_card() -> void:
	var vs := _card.get_viewport_rect().size
	var k := minf(vs.x / Gfx.DESIGN.x, vs.y / Gfx.DESIGN.y)
	if Ui.compact:      # a phone's small canvas: the card at full size, so the tip reads at arm's length
		k = clampf(minf(vs.x / 760.0, vs.y / 330.0), k, 1.0)
	var c := vs / 2.0
	_card.draw_set_transform(c, 0.0, Vector2(k, k))
	if _panel_on:
		var r := Rect2(-210, -75, 420, 150)
		Ui.panel(_card, r, 1, 1.0, Gfx.GOLD)
		Ui.spinner(_card, Vector2(0, -34), 14.0, 1.0, 3.0)
		Gfx.text_c(_card, Gfx.heading(), Vector2(0, 4), _wait_text, 18, Gfx.TEXT)
		var kw := Ui.key_hint_w("ESC", "Cancel", 12)
		Ui.key_hint(_card, Vector2(-kw / 2.0, 36), "ESC", "Cancel", 12)
		Gfx.text_c(_card, Gfx.font(), Vector2(0, 56), "The fence keeps working on it", 12, Color(Gfx.TEXT_DIM, 0.85))
		_draw_tip(Vector2(0, 118))
	elif _text_on:
		# the branded beat: the loop mark, the name, what's happening, and a tip
		Ui.glyph(_card, "loop", Vector2(0, -66), 26.0, Color(Gfx.GOLD, 0.9))
		Gfx.text_c(_card, Gfx.display(), Vector2(0, -28), "TAKE IT BACK", 26, Color(Gfx.TEXT, 0.92))
		Ui.rule(_card, Vector2(-60, -8), 120, Color(Gfx.GOLD, 0.35))
		Gfx.text_c(_card, Gfx.heading(), Vector2(0, 16), _cover_text, 18, Color(Gfx.GOLD, 0.85))
		_draw_tip(Vector2(0, 76))
	_card.draw_set_transform(Vector2.ZERO)


func _next_tip() -> String:
	_tip_n = (_tip_n + 1) % TIPS.size()
	_tip_at = _wait_t
	return tip_text(_tip_n, Touch.on, rush.is_valid() and rush.call())


## Tip `i` as the player reads it: the phone wording on a touch screen, the key names filled in
## (the on-screen button names on a phone, else the bound key / pad button). Starts with a capital.
static func tip_text(i: int, touch: bool, the_rush := false) -> String:
	var from: Array = RUSH_TIPS if the_rush else TIPS
	var t = from[posmod(i, from.size())]
	var s: String = (t["touch"] if touch else t["pc"]) if t is Dictionary else String(t)
	var gs := GameSettings.inst()
	var re := RegEx.create_from_string("\\{(p1_[a-z0-9_]+)\\}")
	for m in re.search_all(s):
		var act := m.get_string(1)
		var name: String = Touch.LABELS.get(act, "") if touch else ""
		if name == "":
			name = gs.hint(act)
		s = s.replace(m.get_string(0), name)
	return Ui.cap(s)


## The tip line: a TIP tag and one sentence (two lines at most), centred under the card.
func _draw_tip(c: Vector2) -> void:
	if _tip == "":
		return
	var txt := _tip
	var font := Gfx.font()
	var ta := _tip_alpha()
	var maxw := 520.0
	var tw := minf(font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x, maxw)
	var ew := Ui.eyebrow_w("TIP") + 16.0
	var x0 := c.x - (tw + ew + 12.0) / 2.0
	Ui.rrect(_card, Rect2(x0, c.y - 15, ew, 22), Color(Ui.ACCENT, 0.9), 11.0)
	Ui.eyebrow(_card, Vector2(x0 + 8, c.y + 0.5), "TIP", Ui.ACCENT_INK)
	_card.draw_multiline_string(font, Vector2(x0 + ew + 12.0, c.y + 1), txt, HORIZONTAL_ALIGNMENT_LEFT, tw + 2.0, 14, 2,
		Color(Gfx.TEXT, 0.82 * ta))


## The tip line's fade: in over 0.3 s after it changes, out over the 0.3 s before the next one
## (the wait card only; the cover is up for a moment and keeps its tip).
func _tip_alpha() -> float:
	if not _panel_on:
		return 1.0
	var age := _wait_t - _tip_at
	return clampf(minf(age / 0.3, (TIP_EVERY - age) / 0.3), 0.0, 1.0)
