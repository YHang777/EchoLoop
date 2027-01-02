class_name OnlineHelp
extends CanvasLayer
## Direct IP play (LAN / advanced), self-contained so a room-code flow can sit above it:
##  - Port mapping: when you host, a worker thread asks YOUR router to open UDP Net.PORT
##    (UPnP, then PCP, then NAT-PMP: NetCheck) and tells us the router's external address.
##    Never the main thread; skipped in tests / bots / headless / `-- --no-upnp` /
##    Settings > Gameplay > Online. The mapping is renewed while hosting, removed when
##    hosting ends (and on quit).
##  - The connection check ("can friends reach me?"): one STUN request for the public
##    address, CGNAT detection and a hairpin probe, then one verdict with one fix
##    (NetCheck.verdict). Same skips, plus `-- --no-netcheck`.
##  - The host lobby's "Invite your crew" card: Same Wi-Fi + Internet addresses, copy one (only the address),
##    hide the public address (streamers). The public address is only ever drawn on the
##    host's own screen and only put on the clipboard when the host asks.
##  - Join screen extras: paste (Ctrl+V / RB), address parsing, connect timeout.
##  - The "How to play online" guide (F1 / gamepad Y) from the title, host and join screens.
## Nothing here touches the simulation, the handshake or the anti-cheat in net.gd.

const INVITE := "%s"      # (Copy puts only the address on the clipboard)
const UPNP_TIMEOUT := 14.0       # s: UPnP + PCP + NAT-PMP; after this the lobby says "needs port forwarding" (a late answer still upgrades it)
const JOIN_TIMEOUT := 15.0       # s: a join that never connects gives up with a friendly reason
const CARD_W := 264.0
const GAP := 16.0

var game      # game.gd
var help_open := false
var _foot: Array = []            # the guide's footer hints as drawn (a tap or click on one is its key)
var help_sel := 0
var hide_public := false
var upnp_state := "idle"         # idle, off, disabled, checking, ready, manual, cgnat
var public_ip := ""              # from the router (UPnP / PCP / NAT-PMP), else from STUN
var net_state := "idle"          # idle, off, checking, done: the connection check
var net_sig := {}                # NetCheck.check() signals
var net_verdict := {}            # NetCheck.verdict(): {id, title, fix}
var _map := {}                   # NetCheck.open_port() result: method, gateway, lease
var _map_t := 0.0                # when the PCP / NAT-PMP lease was last granted
var _mapped := false
var _thread: Thread
var _job := ""                   # "open" / "check" / "renew" / "close": what the worker thread is doing
var _want_close := false
var _was_hosting := false
var _check_t0 := 0.0
var _join_t0 := -1.0
var _toast := ""
var _toast_t := -10.0
var _help_t0 := 0.0
var _c: Control


func _ready() -> void:
	layer = 50       # over the HUD (1) and the hideout (5), under Settings (60)
	_c = Control.new()
	_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_draw_all)
	add_child(_c)


# ================================================================ addresses (pure)

## The invite string a host sends their friends.
static func invite(addr: String) -> String:
	return INVITE % addr


## Parses what a player typed or pasted: "ip", "ip:port", "[v6]:port", a hostname, or a
## whole invite string ("Join my Take It Back crew: 1.2.3.4"). Returns {ok, host, port, text, err}.
static func parse_address(raw: String, default_port := Net.PORT) -> Dictionary:
	var s := raw.strip_edges()
	var bad := func(msg: String) -> Dictionary: return {"ok": false, "host": "", "port": default_port, "text": s, "err": msg}
	if s == "":
		return bad.call("Type the host's address first, like 192.168.1.20.")
	var words := s.replace("\t", " ").replace("\n", " ").split(" ", false)
	s = words[words.size() - 1]                       # an invite ends with the address
	while s.length() > 0 and s.right(1) in [".", ",", "!", ")", "\"", "'", ";"]:
		s = s.left(-1)
	while s.length() > 0 and s.left(1) in ["(", "\"", "'"]:
		s = s.substr(1)
	if s.begins_with("echoloop://"):
		s = s.substr(11)
	var host := s
	var port := default_port
	var port_s := ""
	if s.begins_with("["):                            # [v6]:port
		var close := s.find("]")
		if close < 0:
			return bad.call("That address is missing a closing bracket.")
		host = s.substr(1, close - 1)
		var rest := s.substr(close + 1)
		if rest != "":
			if not rest.begins_with(":"):
				return bad.call("That address isn't valid.")
			port_s = rest.substr(1)
	elif s.count(":") == 1:                           # ip:port / name:port
		host = s.get_slice(":", 0)
		port_s = s.get_slice(":", 1)
	if port_s != "":
		if not port_s.is_valid_int() or int(port_s) < 1 or int(port_s) > 65535:
			return bad.call("That port number isn't valid. It should be 1 to 65535 (Take It Back uses %d)." % Net.PORT)
		port = int(port_s)
	if host == "":
		return bad.call("Type the host's address first, like 192.168.1.20.")
	if host.contains(":"):
		if not host.is_valid_ip_address():
			return bad.call("That IPv6 address isn't valid.")
	elif _looks_numeric(host):
		if not host.is_valid_ip_address():
			return bad.call("That IP address isn't valid. It should look like 192.168.1.20.")
		if host == "0.0.0.0" or host.begins_with("255."):
			return bad.call("That isn't a host's address. Ask them for the one in their lobby.")
	elif not _valid_hostname(host):
		return bad.call("That address isn't valid. Use an IP like 192.168.1.20 or a name like my-pc.local.")
	var text := host
	if port != default_port:
		text = ("[%s]:%d" if host.contains(":") else "%s:%d") % [host, port]
	return {"ok": true, "host": host, "port": port, "text": text, "err": ""}


static func _looks_numeric(h: String) -> bool:
	for ch in h:
		if not (ch in "0123456789."):
			return false
	return true


static func _valid_hostname(h: String) -> bool:
	if h.length() > 253:
		return false
	for label in h.split("."):
		if label.is_empty() or label.length() > 63 or label.begins_with("-") or label.ends_with("-"):
			return false
		for ch in label:
			if not (ch in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-"):
				return false
	return true


## True for addresses nobody on the internet can reach: private ranges and the carrier-grade
## NAT block 100.64.0.0/10. A router reporting one of these is behind someone else's NAT.
static func is_unreachable_ip(ip: String) -> bool:
	var p := ip.split(".")
	if p.size() != 4:
		return false
	var a := int(p[0])
	var b := int(p[1])
	return a == 10 or a == 127 or a == 0 or (a == 172 and b >= 16 and b <= 31) or (a == 192 and b == 168) \
		or (a == 100 and b >= 64 and b <= 127) or (a == 169 and b == 254)


## The best "same Wi-Fi" address first (home networks first, VPN / virtual adapters last).
static func lan_ips() -> Array:
	var ips: Array = Net.local_ips()
	var rank := func(ip: String) -> int:
		if ip.begins_with("192.168."):
			return 0
		if ip.begins_with("10."):
			return 1
		if ip.begins_with("172."):
			return 2
		return 3
	ips.sort_custom(func(x, y) -> bool: return rank.call(x) < rank.call(y))
	return ips


# ================================================================ UPnP (worker thread)

func _upnp_allowed() -> bool:
	if DisplayServer.get_name() == "headless" or game.test_mode or game.bot_driven:
		return false
	return not ("--no-upnp" in OS.get_cmdline_user_args())


func _netcheck_allowed() -> bool:
	return _upnp_allowed() and not ("--no-netcheck" in OS.get_cmdline_user_args())


func _start_upnp() -> void:
	public_ip = ""
	net_sig = {}
	net_verdict = {}
	net_state = "idle"
	_want_close = false
	if not _upnp_allowed():
		upnp_state = "off"
		net_state = "off"
		return
	if not GameSettings.inst().get_b("upnp"):
		upnp_state = "disabled"
		_start_check()
		return
	upnp_state = "checking"
	net_state = "checking" if _netcheck_allowed() else "off"
	_check_t0 = Gfx.now()
	if _thread == null:
		_run("open", NetCheck.open_port.bind(Net.PORT))


## The "can friends reach me?" check (after the router answered, or with auto setup off).
func _start_check() -> void:
	if not _netcheck_allowed():
		net_state = "off"
		return
	net_state = "checking"
	if _thread == null:
		_run("check", NetCheck.check.bind(_map, Net.PORT, upnp_state == "disabled"))


## "Check again": retry the router if it said no, then the check.
func recheck() -> void:
	if not _was_hosting or _thread != null or upnp_state in ["off", "checking"]:
		return
	if not _mapped and upnp_state != "disabled":
		_start_upnp()
	else:
		_start_check()


func _stop_upnp() -> void:
	upnp_state = "idle"
	net_state = "idle"
	public_ip = ""
	_want_close = true
	if _thread == null and _mapped:
		_run("close", NetCheck.refresh.bind(_map, Net.PORT, 0))


func _run(job: String, fn: Callable) -> void:
	_job = job
	_thread = Thread.new()
	_thread.start(fn, Thread.PRIORITY_LOW)


func _finish_thread() -> void:
	var r: Dictionary = _thread.wait_to_finish()
	_thread = null
	match _job:
		"open":
			if _mapped:                                # a "Check again" re-open: drop the old lease
				NetCheck.delete_now(_map, Net.PORT)
			_map = r
			_mapped = bool(r.get("ok", false))
			_map_t = Gfx.now()
			var ext := String(r.get("ext", ""))
			if not _want_close:
				public_ip = ext if ext.is_valid_ip_address() and not is_unreachable_ip(ext) else ""
				if ext.is_valid_ip_address() and is_unreachable_ip(ext):
					upnp_state = "cgnat"
				else:
					upnp_state = "ready" if _mapped else "manual"
				_start_check()
		"check":
			if not _want_close:
				net_sig = r
				net_verdict = NetCheck.verdict(r)
				net_state = "done"
				var s := String(r.get("stun_ip", ""))
				if public_ip == "" and _mapped and s.is_valid_ip_address() and not NetCheck.is_cgnat(String(r.get("router_ext", "")), s):
					public_ip = s                      # the router opened the port but didn't say its address
		"renew":
			if r.get("ok", false):
				_map_t = Gfx.now()
				_map["lifetime"] = int(r.get("lifetime", _map.get("lifetime", 0)))
		"close":
			_mapped = false
	if _want_close and _mapped and _thread == null:
		_run("close", NetCheck.refresh.bind(_map, Net.PORT, 0))


func _exit_tree() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
	if _mapped:
		NetCheck.delete_now(_map, Net.PORT)          # quitting while hosting
		_mapped = false


# ================================================================ per frame

func _process(_d: float) -> void:
	if game == null or game.net == null:
		return
	var hosting: bool = game.net.active and game.net.is_host and game.net.transport == "enet"   # room codes need no router
	if hosting and not _was_hosting:
		_start_upnp()
	elif not hosting and _was_hosting:
		_stop_upnp()
	_was_hosting = hosting
	if _thread != null and not _thread.is_alive():
		_finish_thread()
	if upnp_state == "checking" and Gfx.now() - _check_t0 > UPNP_TIMEOUT:
		upnp_state = "manual"
	# PCP / NAT-PMP leases: renew at half-life while hosting
	var life := int(_map.get("lifetime", 0))
	if hosting and _mapped and _thread == null and String(_map.get("method", "")) in ["pcp", "natpmp"] \
			and life > 0 and Gfx.now() - _map_t > life / 2.0:
		_map_t = Gfx.now()
		_run("renew", NetCheck.refresh.bind(_map, Net.PORT, NetCheck.LEASE))
	# a join that never connects (no answer at all) gives up with a reason, not an endless spinner
	var joining: bool = game.state_name() == "LOBBY" and not game.typing_ip and not game.net.active
	if joining and _join_t0 < 0.0:
		_join_t0 = Gfx.now()
	elif not joining:
		_join_t0 = -1.0
	if joining and Gfx.now() - _join_t0 > JOIN_TIMEOUT and String(game.get("auto_net")) == "" and not game.test_mode:
		_join_t0 = -1.0
		game.net.leave()
		game._on_net_failed("No answer from %s. Check the address, that the host is in their crew lobby, and that "
			% game.join_ip.strip_edges() + "you both have the same version. Press F1 for help.")
	var vis := _visible_now()
	_c.visible = vis
	if vis:
		_c.queue_redraw()
	if not vis:
		help_open = false


func _visible_now() -> bool:
	if game.settings_open or game.pause_open or not game.confirm.is_empty():
		return false
	if game.prog != null and game.prog.get("hideout") != null and game.prog.hideout.visible:
		return false
	var st: String = game.state_name()
	return st == "TITLE" or st == "LOBBY"


func _host_lobby() -> bool:
	return game.state_name() == "LOBBY" and not game.typing_ip and game.net.active and game.net.is_host \
		and not (game.hideout_world != null and game.hideout_world.covers())   # (the walkable lobby: its corner card, no address)


## How far the HUD moves the lobby panel left so the invite card fits beside it (hud.gd hook).
static func lobby_shift(g) -> float:
	return (CARD_W + GAP) / 2.0 if _invite_up(g) else 0.0


static func _invite_up(g) -> bool:
	return g != null and g.state_name() == "LOBBY" and not g.typing_ip and g.net.active and g.net.is_host


## The crew lobby card's width (hud.gd _draw_lobby): 600 on the design canvas; on a phone what
## the screen has beside the invite card, clear of the corner Menu chip (72 px on the left).
static func lobby_w(g, w: float) -> float:
	if not Ui.compact:
		return 600.0
	if _invite_up(g):
		return clampf(w - 72.0 - 12.0 - CARD_W - GAP, 330.0, 600.0)     # (an iPhone SE, 667 px: 330)
	return minf(600.0, w - 24.0)


## The lobby card's left edge (the invite card follows it, GAP to the right).
static func lobby_x(g, w: float) -> float:
	var lw := lobby_w(g, w)
	var x := w / 2.0 - lw / 2.0 - lobby_shift(g)
	if Ui.compact and _invite_up(g):
		x = maxf(minf(72.0, w - lw - GAP - CARD_W - 8.0), (w - lw - GAP - CARD_W) / 2.0)     # (both cards on screen)
	return x


# ================================================================ input

func _unhandled_input(event: InputEvent) -> void:
	if game == null or not _visible_now():
		return
	if help_open and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var fk := Ui.hint_key_at(_foot, _c.get_global_transform_with_canvas().affine_inverse() * event.position)
		if fk > 0:
			Ui.send_key(fk)       # the guide's footer: "Close" is Esc
			get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey or event is InputEventJoypadButton) or not event.is_pressed() or event.is_echo():
		return
	var kc: int = event.physical_keycode if event is InputEventKey else -1
	var jb: int = event.button_index if event is InputEventJoypadButton else -1
	if help_open:
		_help_input(kc, jb)
		get_viewport().set_input_as_handled()
		return
	var st: String = game.state_name()
	var help_key := kc == KEY_F1 or jb == JOY_BUTTON_Y
	if st == "TITLE":
		if help_key and game.menu_sel in [2, 3]:
			_open_help(1 if game.menu_sel == 2 else 0)
			get_viewport().set_input_as_handled()
		return
	if game.typing_ip:
		if help_key:
			_open_help(0)
		elif (kc == KEY_V and event.ctrl_pressed) or (kc == KEY_INSERT and event.shift_pressed) or jb == JOY_BUTTON_RIGHT_SHOULDER:
			paste()
		else:
			return
		get_viewport().set_input_as_handled()
		return
	if not _host_lobby():
		if help_key:
			_open_help(4)
			get_viewport().set_input_as_handled()
		return
	if _room() != "":
		if kc == KEY_C or jb == JOY_BUTTON_X:
			if DisplayServer.get_name() != "headless":
				DisplayServer.clipboard_set(game.online_ui.invite_text(_room()))
			_say("Room code copied")
			_ui_sound()
			get_viewport().set_input_as_handled()
		return
	if help_key:
		_open_help(0)
	elif kc == KEY_C or jb == JOY_BUTTON_X:
		_copy(lan_ips()[0] if not lan_ips().is_empty() else "", "Same Wi-Fi address copied")
	elif kc == KEY_I or jb == JOY_BUTTON_RIGHT_SHOULDER:
		if public_ip == "":
			_say("No internet address yet")
		else:
			_copy(public_ip, "Internet address copied")
	elif kc == KEY_P or jb == JOY_BUTTON_LEFT_SHOULDER:
		hide_public = not hide_public
	elif (kc == KEY_K or jb == JOY_BUTTON_RIGHT_STICK) and net_state in ["done", "idle"] and upnp_state != "off":
		recheck()
		_say("Checking again")
	else:
		return
	_ui_sound()
	get_viewport().set_input_as_handled()


func _ui_sound() -> void:
	if game.has_method("_play_ui"):
		game._play_ui("lever", -14.0, 1.6)


## Paste the host's address (or a whole invite) from the clipboard into the join box.
func paste() -> void:
	var clip := DisplayServer.clipboard_get() if DisplayServer.get_name() != "headless" else ""
	var a := parse_address(clip.left(300))
	if a["ok"]:
		game.join_ip = String(a["text"])
		game.lobby_msg = ""
	else:
		game.lobby_msg = "The clipboard doesn't hold an address. " + String(a["err"])
	_ui_sound()


func _copy(addr: String, msg: String) -> void:
	if addr == "":
		_say("No address to copy")
		return
	if DisplayServer.get_name() != "headless":
		DisplayServer.clipboard_set(invite(addr))
	_say(msg)


func _say(msg: String) -> void:
	_toast = msg
	_toast_t = Gfx.now()


func _open_help(sel: int) -> void:
	help_open = true
	help_sel = sel
	_help_t0 = Gfx.now()
	_ui_sound()


func _help_input(kc: int, jb: int) -> void:
	if kc in [KEY_W, KEY_UP] or jb == JOY_BUTTON_DPAD_UP:
		help_sel = posmod(help_sel - 1, TOPICS.size())
	elif kc in [KEY_S, KEY_DOWN, KEY_TAB] or jb == JOY_BUTTON_DPAD_DOWN:
		help_sel = posmod(help_sel + 1, TOPICS.size())
	elif kc in [KEY_ESCAPE, KEY_F1, KEY_BACKSPACE, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] \
			or jb in [JOY_BUTTON_B, JOY_BUTTON_Y, JOY_BUTTON_A, JOY_BUTTON_START]:
		help_open = false
	else:
		return
	_ui_sound()


# ================================================================ drawing

static func _pad() -> bool:
	return GameSettings.inst().using_pad


static func _btn(b: int) -> String:
	return GameSettings.inst().code_label("jb:%d" % b)


static func _k(key: String, b: int) -> String:
	return _btn(b) if _pad() else key


func _draw_all() -> void:
	var t := Gfx.now()
	var W: float = Gfx.ui_size(_c).x     # = Hud.W / Hud.H: the UI canvas
	var H: float = Gfx.ui_size(_c).y
	var st: String = game.state_name()
	if st == "TITLE" and game.menu_sel in [2, 3]:
		if not Ui.compact:      # (a phone's title is laid out in two columns: the hint sat on a job card)
			_draw_title_hint(W, H)
	elif st == "LOBBY" and game.typing_ip:
		_draw_join_extras(W, H)
	elif _host_lobby():
		_draw_invite_card(W, H, t)
	elif st == "LOBBY" and not game.net.active:
		_hint_centre(Vector2(W / 2.0, H / 2.0 + 176 + 34), [[_k("F1", JOY_BUTTON_Y), "How to play online"]])
	if help_open:
		_draw_help(W, H, t)


func _hint_centre(c: Vector2, keys: Array) -> void:
	var total := -Ui.S5
	for k in keys:
		total += Ui.key_hint_w(k[0], k[1], 12) + Ui.S5
	var x := c.x - total / 2.0
	for k in keys:
		x += Ui.key_hint(_c, Vector2(x, c.y), k[0], k[1], 12) + Ui.S5


func _draw_title_hint(_W: float, H: float) -> void:
	var oy := floorf((H - Gfx.DESIGN.y) / 2.0)
	var y: float = oy + Hud.TITLE_Y + float(DemoMode.title_line(game.menu_sel)) * Hud.TITLE_RH + (Hud.TITLE_RH - 4.0) / 2.0
	var w := Ui.key_hint_w(_k("F1", JOY_BUTTON_Y), "Guide", 12)
	Ui.key_hint(_c, Vector2(64.0 - 14.0 + 440.0 - 12.0 - w, Ui.hint_baseline(y)), _k("F1", JOY_BUTTON_Y), "Guide", 12, 0.9)     # inside the row


func _draw_join_extras(W: float, H: float) -> void:
	# under the join panel (hud.gd _draw_lobby: 600 wide, from H/2 - 180, sized to its message)
	var msg: String = game.lobby_msg
	var top := H / 2.0 - 180.0 + 262.0 + (Gfx.font().get_multiline_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, 528, 13).y + 8.0 if msg != "" else 0.0) - 4.0
	Gfx.text_c(_c, Gfx.font(), Vector2(W / 2.0, top + 30), "Type or paste the host's address, like 192.168.1.20 or 203.0.113.7:%d" % Net.PORT,
		13, Gfx.TEXT_DIM)
	_hint_centre(Vector2(W / 2.0, top + 64), [[_k("CTRL+V", JOY_BUTTON_RIGHT_SHOULDER), "Paste"],
		[_k("F1", JOY_BUTTON_Y), "How to play online"]])


func status_text() -> Array:
	match upnp_state:
		"checking": return ["Checking your router…", Gfx.TEXT_DIM]
		"ready": return ["Ready: port opened automatically", Gfx.GOOD]
		"manual": return ["Needs port forwarding (UDP %d)" % Net.PORT, Gfx.GOLD]
		"cgnat": return ["Your provider blocks direct hosting", Gfx.DANGER.lightened(0.15)]
		"disabled": return ["Automatic setup is off", Gfx.TEXT_DIM]
		"off": return ["Automatic setup skipped", Gfx.TEXT_DIM]
	return ["", Gfx.TEXT_DIM]


## The connection check's verdict once it's done, else the router status: [text, colour, fix].
func verdict_text() -> Array:
	if net_state == "done" and not net_verdict.is_empty():
		var col: Color = {"join": Gfx.GOOD, "probably": Gfx.GOLD, "blocked": Gfx.DANGER}.get(net_verdict["id"], Gfx.TEXT_DIM)
		return [net_verdict["title"], col, net_verdict["fix"]]
	var stt := status_text()
	if net_state == "checking" and upnp_state != "checking":
		stt = ["Checking if friends can reach you…", Gfx.TEXT_DIM]
	return [stt[0], stt[1], ""]


## The room code while hosting a room-code (EOS) session, else "".
func _room() -> String:
	var ui = game.get("online_ui")
	return String(ui.room) if ui != null and game.net.transport in ["eos", "webrtc"] else ""


func _draw_invite_card(W: float, H: float, t: float) -> void:
	var r := Rect2(lobby_x(game, W) + lobby_w(game, W) + GAP, H / 2.0 - 180.0, CARD_W, 356.0)
	if Ui.compact and r.position.y < 4.0:      # a short phone screen: on screen, like the lobby card beside it
		r.position.y = maxf(4.0, (H - 356.0) / 2.0)
		r.size.y = minf(356.0, H - 8.0)
	Ui.panel(_c, r, 1, 1.0, Gfx.GOLD)
	var x := r.position.x + Ui.S5
	var w := r.size.x - Ui.S5 * 2.0
	if _room() != "":
		_draw_room_card(r, x, w)
		return
	Ui.eyebrow(_c, Vector2(x, r.position.y + 42), "INVITE YOUR CREW", Color(Gfx.GOLD, 0.85))
	# ---- same Wi-Fi
	var y := r.position.y + 78.0
	_c.draw_string(Gfx.bold(), Vector2(x, y), "Same Wi-Fi", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Gfx.TEXT)
	var lan := lan_ips()
	var lan_ip: String = lan[0] if not lan.is_empty() else "127.0.0.1"
	_c.draw_string(Gfx.bold(), Vector2(x, y + 30), lan_ip, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Gfx.TEXT)
	if lan.size() > 1:
		_c.draw_string(Gfx.font(), Vector2(x + Gfx.text_w(Gfx.bold(), lan_ip, 22) + 10, y + 29), "+%d more" % (lan.size() - 1),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM.lightened(0.1))
	Ui.key_hint(_c, Vector2(x, y + 60), _k("C", JOY_BUTTON_X), "Copy address", 12)
	Ui.rule(_c, Vector2(x, y + 84), w, Ui.LINE)
	# ---- direct IP over the internet (advanced)
	y += 116.0
	_c.draw_string(Gfx.bold(), Vector2(x, y), "Internet", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Gfx.TEXT)
	var badge := "ADVANCED"                           # once the port is open: how (UPnP / PCP / NAT-PMP)
	if net_state == "done" and String(net_verdict.get("how", "")) != "":
		badge = String(net_verdict["how"]).to_upper()
	Ui.badge(_c, Vector2(r.end.x - Ui.S5 - Ui.badge_w(badge, 11) / 2.0, y - 4), badge, Gfx.TEXT_DIM, 11)
	var stt := verdict_text()
	var dot_c: Color = stt[1]
	if upnp_state == "checking" or net_state == "checking":
		dot_c = Color(dot_c, 0.4 + 0.6 * absf(sin(t * 3.0)))
	_c.draw_circle(Vector2(x + 4, y + 18), 3.5, dot_c)
	_c.draw_string(Gfx.font(), Vector2(x + 14, y + 23), stt[0], HORIZONTAL_ALIGNMENT_LEFT, w - 14, 12, stt[1])
	var ny := y + 52.0
	if stt[2] != "":                                  # the one fix (one line when the address shows below)
		_c.draw_multiline_string(Gfx.font(), Vector2(x + 14, y + 40), stt[2], HORIZONTAL_ALIGNMENT_LEFT, w - 14, 11,
			1 if public_ip != "" else 4, Color(Gfx.TEXT_DIM.lightened(0.1), 1.0))
		ny += 16.0
	if public_ip != "":
		if hide_public:
			_c.draw_string(Gfx.bold(), Vector2(x, ny), "••••••••••", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Gfx.TEXT_DIM.lightened(0.1))
			_c.draw_string(Gfx.font(), Vector2(x + Gfx.text_w(Gfx.bold(), "••••••••••", 20) + 10, ny - 2), "Hidden for streaming",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM.lightened(0.1))
		else:
			_c.draw_string(Gfx.bold(), Vector2(x, ny), public_ip, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Gfx.TEXT)
		var kx := x
		kx += Ui.key_hint(_c, Vector2(kx, ny + 30), _k("I", JOY_BUTTON_RIGHT_SHOULDER), "Copy address", 12) + Ui.S5
		Ui.key_hint(_c, Vector2(kx, ny + 30), _k("P", JOY_BUTTON_LEFT_SHOULDER), "Show" if hide_public else "Hide", 12)
	elif stt[2] == "":
		var note := ""
		match upnp_state:
			"checking": note = "Asking your router to open the port. Same Wi-Fi works already."
			"manual": note = "Your router didn't open it. Same Wi-Fi still works. Press %s for the fix." % _k("F1", JOY_BUTTON_Y)
			"cgnat": note = "Your internet is shared with other homes, so friends can't reach you. Try a virtual LAN: see %s." % _k("F1", JOY_BUTTON_Y)
			"disabled": note = "Turn on \"Open port automatically\" in Settings > Gameplay, or see %s." % _k("F1", JOY_BUTTON_Y)
			_: note = "Same Wi-Fi works. For the internet, see %s." % _k("F1", JOY_BUTTON_Y)
		_c.draw_multiline_string(Gfx.font(), Vector2(x, ny - 2), note, HORIZONTAL_ALIGNMENT_LEFT, w, 12, 3,
			Color(Gfx.TEXT_DIM.lightened(0.1), 1.0))
	# ---- footer: the guide (and a copy toast in its place for a moment)
	var fr := Rect2(r.position.x, r.end.y - 48, r.size.x, 48)
	if Gfx.now() - _toast_t < 2.2:
		Ui.rule(_c, Vector2(fr.position.x + fr.size.x * 0.1, fr.position.y), fr.size.x * 0.8, Color(1, 1, 1, 0.07))
		Ui.check(_c, Vector2(r.get_center().x - Gfx.text_w(Gfx.font(), _toast, 12) / 2.0 - 12, fr.get_center().y), 5, Gfx.GOOD)
		Gfx.text_c(_c, Gfx.font(), fr.get_center() + Vector2(6, 0), _toast, 12, Gfx.GOOD)
	else:
		var keys := [[_k("F1", JOY_BUTTON_Y), "Guide" if net_state == "done" else "How to play online"]]
		if net_state == "done":
			keys.append([_k("K", JOY_BUTTON_RIGHT_STICK), "Check again"])
		Ui.footer(_c, fr, keys)


## Room-code session: the code is all the crew needs (no addresses, no router).
func _draw_room_card(r: Rect2, x: float, w: float) -> void:
	Ui.eyebrow(_c, Vector2(x, r.position.y + 42), "INVITE YOUR CREW", Color(Gfx.GOLD, 0.85))
	_c.draw_string(Gfx.bold(), Vector2(x, r.position.y + 82), "Room code", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Gfx.TEXT)
	var box := Rect2(x, r.position.y + 98, w, 64)
	Ui.ticket(_c, box, RoomCode.pretty(_room()), 34, 1.0, 10.0, Ui.INK_1.lightened(0.055))     # the code as a ticket stub
	Ui.key_hint(_c, Vector2(x, box.end.y + 32), _k("C", JOY_BUTTON_X), "Copy code", 12)
	_c.draw_multiline_string(Gfx.font(), Vector2(x, box.end.y + 76), "Friends pick Play online, then Join with code, and type it. No router setup needed.",
		HORIZONTAL_ALIGNMENT_LEFT, w, 12, 4, Color(Gfx.TEXT_DIM.lightened(0.1), 1.0))
	var fr := Rect2(r.position.x, r.end.y - 48, r.size.x, 48)
	if Gfx.now() - _toast_t < 2.2:
		Gfx.text_c(_c, Gfx.font(), fr.get_center(), _toast, 12, Gfx.GOOD)


# ---------------------------------------------------------------- the guide

const TOPICS := [
	{"title": "Same Wi-Fi", "art": "lan", "steps": [
		"The host picks Play online › Direct IP › Host by IP. The lobby shows a Same Wi-Fi address (like 192.168.1.20).",
		"The host copies the address (C) and sends it, or reads it out.",
		"Friends pick Join by IP, paste or type the address and press Enter. That's it."]},
	{"title": "Over the internet", "art": "internet", "steps": [
		"Direct IP is the advanced way. When you host, Take It Back asks your router to open UDP port 24680 (UPnP, PCP or NAT-PMP).",
		"If the lobby says Friends can join, press I to copy the Internet address and send it to friends you trust.",
		"Your public address comes from your router or a public STUN server and is only shown on your screen. Press P to hide it."]},
	{"title": "Port forwarding", "art": "forward", "steps": [
		"If the lobby says Friends can't reach you, use a room code. Or turn on UPnP in your router's settings and host again.",
		"Or open your router's settings page and forward UDP port 24680 to your Same Wi-Fi address.",
		"Router pages differ by brand: search \"port forwarding\" with your router's name."]},
	{"title": "Virtual LAN", "art": "vlan", "steps": [
		"No access to the router, or your provider blocks direct hosting? Use a free virtual LAN app.",
		"Everyone installs the same one (Tailscale, ZeroTier or Radmin VPN) and joins one network.",
		"Then play as if on the same Wi-Fi: friends join the host's virtual LAN address."]},
	{"title": "Troubleshooting", "art": "fix", "steps": [
		"The first time you host, Windows may ask about the firewall: choose Allow for Take It Back.",
		"Everyone needs the same version of Take It Back. The join screen says so if they differ.",
		"A heist takes up to 4 players, The Rush up to 6. Still stuck? Check the address and that the host is in their lobby."]},
]


func _draw_help(W: float, H: float, t: float) -> void:
	var a := Ui.ease_out((t - _help_t0) / Ui.MED)
	Ui.scrim(_c, Rect2(-W, -H, W * 3, H * 3), 0.9 * a)
	var r := Rect2(W / 2.0 - 440.0, H / 2.0 - 268.0 + (1.0 - a) * 12.0, 880.0, 536.0)
	Ui.rrect(_c, r, Color(Ui.INK_1, a), Ui.R_LG)     # opaque: nothing of the lobby shows through
	Ui.panel(_c, r, 1, a, Gfx.GOLD)
	var L := r.position.x + Ui.S6
	Ui.eyebrow(_c, Vector2(L, r.position.y + 42), "PLAY ONLINE  ·  DIRECT IP", Color(Gfx.GOLD, 0.85 * a))
	Ui.display(_c, Vector2(L - 1, r.position.y + 78), "How to play online", 32, Color(Gfx.TEXT, a))
	# ---- topics
	var ny := r.position.y + 112.0
	for i in TOPICS.size():
		var row := Rect2(L - Ui.S3, ny + i * 48.0, 232.0, 40.0)
		var k := Ui.glide(["online_help", i], 1.0 if i == help_sel else 0.0, 20.0)
		Ui.row_select(_c, row, k)
		var cc := row.position + Vector2(Ui.S3 + 12, 20)
		_c.draw_circle(cc, 12, Color(Gfx.GOLD, a) if i == help_sel else Color(1, 1, 1, 0.1 * a))
		Gfx.text_c(_c, Gfx.bold(), cc + Vector2(0, -0.5), str(i + 1), 12, Color(Ui.ACCENT_INK if i == help_sel else Gfx.TEXT_DIM, a))
		_c.draw_string(Gfx.heading(), Vector2(cc.x + 24, cc.y + 6), TOPICS[i]["title"], HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
			Color(Color(Gfx.TEXT_DIM, 0.9).lerp(Gfx.TEXT, k), a))
	# ---- the picture and the steps
	var px := r.position.x + 300.0
	var pw := r.end.x - Ui.S6 - px
	var topic: Dictionary = TOPICS[help_sel]
	var art := Rect2(px, r.position.y + 104, pw, 148)
	Ui.rrect(_c, art, Color(0, 0, 0, 0.28 * a), Ui.R_MD, Color(1, 1, 1, 0.06 * a), 1)
	_draw_art(String(topic["art"]), art, t, a)
	var y := art.end.y + Ui.S6
	var f := Gfx.font()
	for i in topic["steps"].size():
		var s: String = String(topic["steps"][i]).replace("presses C ", "presses %s " % _k("C", JOY_BUTTON_X)) \
			.replace("press I ", "press %s " % _k("I", JOY_BUTTON_RIGHT_SHOULDER)).replace("Press P ", "Press %s " % _k("P", JOY_BUTTON_LEFT_SHOULDER))
		var cc := Vector2(px + 11, y + 2)
		_c.draw_circle(cc, 11, Color(Gfx.GOLD, 0.16 * a))
		Gfx.text_c(_c, Gfx.bold(), cc + Vector2(0, -0.5), str(i + 1), 12, Color(Gfx.GOLD, a))
		var tw := pw - 36.0
		_c.draw_multiline_string(f, Vector2(px + 36, y + 7), s, HORIZONTAL_ALIGNMENT_LEFT, tw, 15, -1, Color(Gfx.TEXT, 0.92 * a))
		y += f.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, tw, 15).y + Ui.S5
	_foot = Ui.footer(_c, Rect2(r.position.x, r.end.y - 52, r.size.x, 52),
		[["W / S", "topic"], [_k("ESC", JOY_BUTTON_B), "close"]], a)


## Small diagrams: computers, routers, the internet, and the links between them.
func _draw_art(kind: String, r: Rect2, t: float, a: float) -> void:
	var cy := r.get_center().y + 4
	var A: Color = Gfx.PLAYER["A"]
	var B: Color = Gfx.PLAYER["B"]
	var C: Color = Gfx.PLAYER["C"]
	var x0 := r.position.x
	var w := r.size.x
	match kind:
		"lan":
			var rt := Vector2(x0 + w * 0.5, cy - 18)
			_router(rt, a)
			for p in [[Vector2(x0 + w * 0.18, cy + 26), A, "Host"], [Vector2(x0 + w * 0.82, cy + 26), B, "Friend"]]:
				_link(p[0] + Vector2(0, -16), rt + Vector2(0, 8), t, a, Gfx.GHOST_TINT)
				_laptop(p[0], p[1], p[2], a)
			_label(Vector2(rt.x, cy + 60), "One home network", a)     # on the laptops' name baseline
		"internet":
			var g := Vector2(x0 + w * 0.5, cy - 4)
			var r1 := Vector2(x0 + w * 0.3, cy + 4)
			var r2 := Vector2(x0 + w * 0.7, cy + 4)
			var h := Vector2(x0 + w * 0.1, cy + 26)
			var fr := Vector2(x0 + w * 0.9, cy + 26)
			_link(h + Vector2(16, -10), r1, t, a, Gfx.GHOST_TINT)
			_link(r1, g, t, a, Gfx.GOLD)
			_link(g, r2, t, a, Gfx.GOLD)
			_link(r2, fr + Vector2(-16, -10), t, a, Gfx.GHOST_TINT)
			_globe(g, a)
			_router(r1, a, true)
			_router(r2, a)
			_laptop(h, A, "Host", a)
			_laptop(fr, B, "Friend", a)
			_label(Vector2((r1.x + g.x) / 2.0, cy + 60), "Port 24680 open", a)
		"forward":
			var rt := Vector2(x0 + w * 0.5, cy - 4)
			var h := Vector2(x0 + w * 0.82, cy + 26)
			_link(Vector2(x0 + w * 0.12, rt.y), rt, t, a, Gfx.GOLD)
			_link(rt, h + Vector2(-16, -10), t, a, Gfx.GHOST_TINT)
			_globe(Vector2(x0 + w * 0.12, rt.y), a)
			_router(rt, a, true)
			_laptop(h, A, "Host", a)
			_label(Vector2(rt.x, r.end.y - 14), "UDP 24680  →  this PC", a)
		"vlan":
			var c := Vector2(x0 + w * 0.5, cy - 2)
			var pts := [Vector2(c.x - w * 0.24, cy + 10), Vector2(c.x, cy - 12), Vector2(c.x + w * 0.24, cy + 10)]
			_dashed_ellipse(c + Vector2(0, -4), Vector2(w * 0.38, 44), Color(Gfx.GHOST_TINT, 0.5 * a), t)
			for i in 3:
				_link(pts[i], pts[(i + 1) % 3], t + i * 0.3, a * 0.8, Gfx.GHOST_TINT)
			_laptop(pts[0], A, "Host", a)
			_laptop(pts[1], B, "Friend", a)
			_laptop(pts[2], C, "Friend", a)
			_label(Vector2(c.x, r.end.y - 8), "One virtual network over the internet", a)
		"fix":
			var c := Vector2(x0 + w * 0.5 - 44, cy - 2)
			_laptop(c + Vector2(0, 14), A, "", a)
			# a shield with a tick: the firewall prompt (about the laptop's height, the pair centred)
			var s := Vector2(x0 + w * 0.5 + 44, cy + 8)
			var shield := PackedVector2Array([s + Vector2(-16, -19), s + Vector2(16, -19), s + Vector2(16, 0), s + Vector2(0, 19),
				s + Vector2(-16, 0)])
			_c.draw_colored_polygon(shield, Color(Gfx.GOOD, 0.16 * a))
			shield.append(shield[0])
			_c.draw_polyline(shield, Color(Gfx.GOOD, 0.9 * a), 2.0, true)
			Ui.check(_c, s + Vector2(0, -2), 6, Color(Gfx.GOOD, a), 2.2)
			_label(Vector2(r.get_center().x, r.end.y - 14), "Allow Take It Back  ·  Same version", a)


func _label(c: Vector2, s: String, a: float) -> void:
	Gfx.text_c(_c, Gfx.font(), c, s, 12, Color(Gfx.TEXT_DIM.lightened(0.12), a))


func _laptop(c: Vector2, col: Color, name: String, a: float) -> void:
	var scr := Rect2(c + Vector2(-20, -16), Vector2(40, 26))
	Ui.rrect(_c, scr, Color(Ui.INK_3, a), 3, Color(col, 0.9 * a), 1.5)
	Ui.rrect(_c, scr.grow(-5), Color(col, 0.28 * a), 2)
	_c.draw_colored_polygon(PackedVector2Array([c + Vector2(-26, 11), c + Vector2(26, 11), c + Vector2(22, 16), c + Vector2(-22, 16)]),
		Color(col.darkened(0.25), a))
	if name != "":
		Gfx.text_c(_c, Gfx.bold(), c + Vector2(0, 34), name, 12, Color(col.lightened(0.2), a))


func _router(c: Vector2, a: float, open := false) -> void:
	var r := Rect2(c + Vector2(-22, -8), Vector2(44, 16))
	_c.draw_line(c + Vector2(-12, -8), c + Vector2(-16, -22), Color(Gfx.TEXT_DIM, a), 2.0, true)
	_c.draw_line(c + Vector2(12, -8), c + Vector2(16, -22), Color(Gfx.TEXT_DIM, a), 2.0, true)
	Ui.rrect(_c, r, Color(Ui.INK_3, a), 4, Color(Gfx.TEXT_DIM, 0.8 * a), 1.5)
	for i in 3:
		_c.draw_circle(c + Vector2(-10 + i * 7, 0), 1.8, Color(Gfx.GOOD if open or i < 2 else Gfx.TEXT_DIM, a))


func _globe(c: Vector2, a: float) -> void:
	var col := Color(Gfx.GOLD, 0.9 * a)
	_c.draw_circle(c, 20, Color(Gfx.GOLD, 0.12 * a))
	_c.draw_arc(c, 20, 0, TAU, 32, col, 1.5, true)
	_c.draw_line(c + Vector2(-20, 0), c + Vector2(20, 0), Color(col, 0.6 * a), 1.0, true)
	var pts := PackedVector2Array()
	for i in 25:
		var ang := TAU * i / 24.0
		pts.append(c + Vector2(cos(ang) * 8.0, sin(ang) * 20.0))
	_c.draw_polyline(pts, Color(col, 0.6 * a), 1.0, true)


func _link(p: Vector2, q: Vector2, t: float, a: float, col: Color) -> void:
	_c.draw_dashed_line(p, q, Color(col, 0.35 * a), 1.5, 5.0, true)
	var k := fmod(t * 0.6, 1.0)
	_c.draw_circle(p.lerp(q, k), 2.6, Color(col, a))


func _dashed_ellipse(c: Vector2, r: Vector2, col: Color, t: float) -> void:
	var n := 48
	for i in n:
		if i % 2 == 1:
			continue
		var a0 := TAU * i / n + t * 0.05
		var a1 := TAU * (i + 1) / n + t * 0.05
		_c.draw_line(c + Vector2(cos(a0) * r.x, sin(a0) * r.y), c + Vector2(cos(a1) * r.x, sin(a1) * r.y), col, 1.5, true)
