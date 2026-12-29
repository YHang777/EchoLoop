class_name NetHud
## The HUD's online status cards for reconnect + drop-in (scripts/net.gd, protocol 13).
## Display only; drawn on the HUD's fast layer over every state (hud.gd _draw_fast):
## - Reconnecting: our link dropped mid-session; a dimmed screen with a spinner, the seat's
##   countdown and a Leave button (Esc / pad B / a tap).
## - Watching (drop-in): "Watching Pip · You join at the next loop", Tab / tap: next crewmate.
## - Catching up (a rejoiner fast-forwarding to the live loop).
## - Held seats: "Pip lost connection · Waiting 27 s" for everyone else in the crew.

static var leave_r := Rect2()      # the Leave button on the reconnect card (HUD canvas), for game._reconnect_input
static var stay_r := Rect2()       # the Stay button while it asks "Leave your crew?"
static var ask_leave := false      # the reconnect card asks first (one stray Esc must not throw the seat away)
const ESC_GRACE_MS := 2000         # the first 2 s of a reconnect: Esc / B do nothing (the key that was down as it dropped)


## A card that takes the tip cards' place is up (design_hud.gd shows no tips meanwhile): watching
## a loop before our seat, catching up after a rejoin, reconnecting.
static func card_up(game) -> bool:
	var net = game.get("net") if game != null else null
	if net == null or not net.active:
		return false
	var st: String = game.state_name()
	return net.reconnecting or (net.watching and st in ["PLAYING", "BRIEFING", "REWIND"]) or (net._await_resume and st == "PLAYING")


static func draw(ci: CanvasItem, game, w: float, h: float) -> void:
	var net = game.net
	leave_r = Rect2()
	stay_r = Rect2()
	if net == null or not net.active or not net.reconnecting:
		ask_leave = false
	if net == null or not net.active:
		return
	var st: String = game.state_name()
	if net.reconnecting:
		_draw_reconnecting(ci, net, w, h)
		return
	if DesignHud.modal_up(game):
		return      # (never over the pause menu, Settings, the Esc menu or a question: the cards wait underneath)
	var y := 150.0 if not Ui.compact else 96.0
	if DesignHud.tips_end > 0.0 and not card_up(game):
		y = maxf(y, DesignHud.tips_end + 10.0)     # (a held-seat banner: under the tip stack, never over it)
	if net.watching and st in ["PLAYING", "BRIEFING"]:
		y = _draw_watching(ci, game, w, y) + 10.0
	elif net._await_resume and st == "PLAYING":
		y = _draw_status(ci, w, y, "Catching up with the crew…", "Your egg moves again in a moment", Gfx.GOLD, true) + 10.0
	var hb: String = net.hold_banner()
	if hb != "" and st != "TITLE":
		_draw_status(ci, w, y, hb, "", Gfx.GOLD, false)


## A centred status card: one bold line (+ an optional dim one), a coloured edge, maybe a spinner.
static func _draw_status(ci: CanvasItem, w: float, y: float, l1: String, l2: String, edge: Color, spin: bool) -> float:
	var tw := maxf(Gfx.text_w(Gfx.bold(), l1, 14), Gfx.text_w(Gfx.font(), l2, 12)) + (64.0 if spin else 40.0)
	tw = minf(tw, w - 24.0)
	var hh := 52.0 if l2 != "" else 36.0
	var r := Rect2(w / 2.0 - tw / 2.0, y, tw, hh)
	Ui.rrect(ci, r, Color(Ui.INK_1, 0.93), Ui.R_MD, Color(edge, 0.75), 1.0)
	var x := r.position.x + 20.0
	if spin:
		Ui.spinner(ci, Vector2(x + 6, r.get_center().y), 8.0, 1.0, 2.5)
		x += 26.0
	var inner := r.end.x - 20.0 - x
	ci.draw_string(Gfx.bold(), Vector2(x, r.position.y + (22.0 if l2 != "" else 23.0)), Ui.fit(Gfx.bold(), l1, 14, inner),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Gfx.TEXT)
	if l2 != "":
		ci.draw_string(Gfx.font(), Vector2(x, r.position.y + 40.0), Ui.fit(Gfx.font(), l2, 12, inner), HORIZONTAL_ALIGNMENT_LEFT,
			-1, 12, Gfx.TEXT_DIM.lightened(0.15))
	return r.end.y


static func _draw_watching(ci: CanvasItem, game, w: float, y: float) -> float:
	var net = game.net
	var who: String = net.seat_label(net.local_idx)
	var hint := "Tap to watch the next crewmate" if Touch.on else ("A  Next crewmate" if GameSettings.inst().using_pad
		else "TAB  Next crewmate")
	var l1 := "Watching %s  ·  You join at the next loop" % who
	if game.state_name() == "BRIEFING":
		l1 = "Loop over  ·  Joining the crew…"
		hint = "The host gives you a seat now"
	var bottom := _draw_status(ci, w, y, l1, hint, Gfx.PLAYER.get(Gfx.SEATS[clampi(net.local_idx, 0, 3)], Gfx.GOLD), false)
	return bottom


static func _draw_reconnecting(ci: CanvasItem, net, w: float, h: float) -> void:
	ci.draw_rect(Rect2(-200, -200, w + 400, h + 400), Color(0.02, 0.02, 0.05, 0.62))
	var cw := minf(440.0, w - 32.0)
	var r := Rect2(w / 2.0 - cw / 2.0, h / 2.0 - 104.0, cw, 208.0)
	Ui.panel(ci, r, 1, 1.0, Gfx.GOLD)
	var left: int = net.reconnect_left()
	if ask_leave:
		# a second step: Leave (Enter / A / a tap) or Stay (Esc / B / a tap)
		Gfx.text_c(ci, Gfx.heading(), Vector2(r.get_center().x, r.position.y + 58), "Leave your crew?", 22, Gfx.TEXT)
		ci.draw_multiline_string(Gfx.font(), Vector2(r.position.x + 28, r.position.y + 92),
			"Your seat is held for %d s. Stay and you're back in by yourself the moment the link returns." % left,
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 56, 13, -1, Gfx.TEXT_DIM.lightened(0.15))
		var pad: bool = GameSettings.inst().using_pad and not Touch.on
		var bl := _button(ci, Vector2(r.get_center().x - 8, r.end.y - 46), "Leave", "A" if pad else "ENTER", true, Gfx.DANGER)
		var bs := _button(ci, Vector2(r.get_center().x + 8, r.end.y - 46), "Stay", "B" if pad else "ESC", false, Gfx.GOLD)
		leave_r = bl.grow(6)
		stay_r = bs.grow(6)
		return
	Ui.spinner(ci, Vector2(r.get_center().x, r.position.y + 44), 16.0, 1.0, 3.0)
	Gfx.text_c(ci, Gfx.heading(), Vector2(r.get_center().x, r.position.y + 92), "Getting you back in…", 22, Gfx.TEXT)
	var l2 := "Your seat is held for %d s. The crew plays on; you catch up when you're back." % left
	ci.draw_multiline_string(Gfx.font(), Vector2(r.position.x + 28, r.position.y + 122), l2, HORIZONTAL_ALIGNMENT_CENTER,
		r.size.x - 56, 13, -1, Gfx.TEXT_DIM.lightened(0.15))
	# Leave (Esc / B / a tap): asks first
	var cap := "Leave"
	var key := "ESC"      # (Ui.key_hint shows a pad's B instead)
	var bw := Ui.key_hint_w(key, cap, 13) + 28.0
	var br := Rect2(r.get_center().x - bw / 2.0, r.end.y - 46, bw, 32)
	Ui.rrect(ci, br, Color(0, 0, 0, 0.35), 16.0, Color(1, 1, 1, 0.16), 1.0)
	if Touch.on:
		Gfx.text_c(ci, Gfx.bold(), br.get_center() + Vector2(0, 0.5), cap, 14, Gfx.TEXT)
	else:
		Ui.key_hint(ci, Vector2(br.position.x + 14, br.get_center().y + 1), key, cap, 13)
	leave_r = br.grow(6)


## A pill button beside x (right_edge: it ends at x, else it starts there) at y. Returns its rect.
static func _button(ci: CanvasItem, at: Vector2, cap: String, key: String, right_edge: bool, edge: Color) -> Rect2:
	var bw := (Gfx.text_w(Gfx.bold(), cap, 14) + 36.0) if Touch.on else Ui.key_hint_w(key, cap, 13) + 28.0
	var br := Rect2(at.x - bw if right_edge else at.x, at.y, bw, 32)
	Ui.rrect(ci, br, Color(0, 0, 0, 0.35), 16.0, Color(edge, 0.55), 1.0)
	if Touch.on:
		Gfx.text_c(ci, Gfx.bold(), br.get_center() + Vector2(0, 0.5), cap, 14, Gfx.TEXT)
	else:
		Ui.key_hint(ci, Vector2(br.position.x + 14, br.get_center().y + 1), key, cap, 13)
	return br
