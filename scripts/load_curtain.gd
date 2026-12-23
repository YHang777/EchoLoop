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
	RenderingServer.force_draw(true)


## Dims the screen with an animated "working" card while the host waits on a job proof.
func wait(text: String) -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless" or _up:
		return
	_wait = true
	_wait_text = text.rstrip(".…") + "…"     # a static ellipsis: the centred line never shifts
	_wait_t = 0.0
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
		_card.queue_redraw()
		if not _wait and a <= 0.0:
			_hide()
		return
	if not _up:
		if _rect.visible and Engine.get_process_frames() > _drawn_at:
			_hide()      # (drawn once: its commands stay recorded while hidden)
		return
	var now := Time.get_ticks_usec()
	if _frames > 0:
		_frames -= 1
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
	elif _text_on:
		Gfx.text_c(_card, Gfx.heading(), Vector2(0, 0), _cover_text, 20, Color(Gfx.GOLD, 0.85))
	_card.draw_set_transform(Vector2.ZERO)
