extends Node
## Room-code online play over WebRTC (docs/WEB_ONLINE.md): the browser build's transport,
## since a browser has neither UDP (ENet) nor the Epic plugin. Same interface as
## scripts/eos_transport.gd, so scripts/online_rooms.gd drives either one.
##
## - A small signalling server (tools/signal/: Cloudflare Worker, or the local Node runner)
##   hands out 6-character room codes and relays the WebRTC handshake (SDP offer / answer,
##   ICE candidates). No game traffic goes through it.
## - Host: WebRTCMultiplayerPeer.create_server() (peer id 1); for every joiner the server
##   announces, a WebRTCPeerConnection + an offer. Joiner: create_client(id from the server),
##   one connection to peer 1, answers the host's offer. A star, like net.gd expects.
## - Channels: WebRTCMultiplayerPeer's default reserved channels map Godot's transfer modes
##   on channel 0 to a reliable ordered, an unreliable ordered and an unreliable data channel,
##   so net.gd's "reliable" lockstep RPCs and the hideout's "unreliable_ordered" presence
##   work unchanged.
## - ICE: STUN from the server's reply (plus TURN if the server has it configured: short-lived
##   credentials, nothing secret in the game). Without TURN, two players behind strict NATs
##   (CGNAT on both ends) may not connect.
## Net does the rest (version handshake, flood limits, staller kicks, lockstep) exactly as on
## ENet / EOS.

signal status(text: String)

## The deployed signalling server (tools/signal/worker.js). One place; docs/WEB_ONLINE.md.
## Until it is deployed the room options say online rooms aren't set up yet.
const SIGNAL_URL := "wss://echoloop-signal.YOUR-SUBDOMAIN.workers.dev"
const SIGNAL_PROTO := 1
const CONNECT_TIMEOUT := 12.0     # s: reaching the signalling server
const PEER_TIMEOUT := 25.0        # s: joiner, the WebRTC link to the host must be up by then
const KEEPALIVE := 20.0           # s: ping the signalling server (proxies drop idle sockets)
const MAX_ICE := 8
const ERRORS := {
	"bad_code": "No room with that code. Check the code, or ask the host for a new one.",
	"full": "That room is full (4 players).",
	"version": "That room runs a different version of Echo Loop. Both players need the same version (reload the page).",
	"expired": "That room expired. The host can open a new one.",
	"host_left": "The host closed the room.",
	"busy": "Too many tries from this connection. Wait a minute and try again.",
	"rate": "Too many messages to the room server.",
	"too_big": "The room server refused a message.",
	"bad_msg": "The room server refused a message.",
}

var code := ""
var peer: WebRTCMultiplayerPeer = null
var _ws: WebSocketPeer = null
var _ice: Array = []
var _is_host := false
var _conns: Dictionary = {}       # peer id -> WebRTCPeerConnection
var _keep := 0.0
var _busy := false
var _waiting := false             # joiner: WebRTC link not up yet
var _wait_t := 0.0
var _inbox: Array = []            # messages read while a host_room / join_room awaits
var failed_reason := ""           # joiner: why the link didn't come up (online_rooms shows it)


## The signalling URL in use: SIGNAL_URL, or a local test server (`-- --signal=ws://127.0.0.1:8787`
## on desktop, `?signal=ws://127.0.0.1:8787` on the web). Only localhost may override it, so a
## crafted link can't point the game at someone else's server.
static func signal_url() -> String:
	var over := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--signal="):
			over = a.trim_prefix("--signal=")
	if over == "" and OS.has_feature("web"):
		var q = JavaScriptBridge.eval("new URLSearchParams(location.search).get('signal') || ''", true)
		over = str(q) if q != null else ""
	if over.begins_with("ws://127.0.0.1:") or over.begins_with("ws://localhost:"):
		return over.rstrip("/")
	return SIGNAL_URL


## WebRTC works in this build: always in a browser; on desktop only with the webrtc-native
## GDExtension (docs/WEB_ONLINE.md).
static func rtc_available() -> bool:
	if OS.has_feature("web"):
		return true
	var c := WebRTCPeerConnection.new()
	var ok := c.initialize({}) == OK
	c.close()
	return ok


## Room codes over WebRTC work here: WebRTC + a signalling server that is set up.
static func available() -> bool:
	return rtc_available() and not signal_url().contains("YOUR-SUBDOMAIN")


static func unavailable_reason() -> String:
	if not rtc_available():
		return "Browser rooms need the WebRTC plugin in this build."
	if signal_url().contains("YOUR-SUBDOMAIN"):
		return "Online rooms aren't set up in this build yet (no room server)."
	return ""


# ---------------------------------------------------------------- host / join

## Creates a room. Returns {"err": String, "code": String, "peer": MultiplayerPeer}.
func host_room(_display_name: String) -> Dictionary:
	if _busy:
		return {"err": "Still working on the last request…"}
	_busy = true
	close_room()
	_is_host = true
	var r := await _open("/host?v=%d&g=%d" % [SIGNAL_PROTO, Net.PROTOCOL], "hosted")
	_busy = false
	if r.has("err"):
		close_room()
		return r
	code = str(r.get("code", ""))
	if not RoomCode.is_valid(code):
		close_room()
		return {"err": "The room server sent a broken room code."}
	peer = WebRTCMultiplayerPeer.new()
	var e := peer.create_server()
	if e != OK:
		close_room()
		return {"err": "Couldn't start WebRTC (%s)." % error_string(e)}
	return {"err": "", "code": code, "peer": peer}


## Joins a room. Returns {"err": String, "peer": MultiplayerPeer}: the peer is still connecting;
## Net sees connected_to_server once the link to the host is up (or connection_failed).
func join_room(room: String, _display_name: String) -> Dictionary:
	if _busy:
		return {"err": "Still working on the last request…"}
	_busy = true
	close_room()
	_is_host = false
	var r := await _open("/join/%s?v=%d&g=%d" % [RoomCode.normalize(room), SIGNAL_PROTO, Net.PROTOCOL], "joined")
	_busy = false
	if r.has("err"):
		close_room()
		return r
	var id := int(r.get("id", 0)) if typeof(r.get("id")) in [TYPE_INT, TYPE_FLOAT] else 0
	if id < 2:
		close_room()
		return {"err": "The room server sent a broken reply."}
	code = RoomCode.normalize(room)
	peer = WebRTCMultiplayerPeer.new()
	var e := peer.create_client(id)
	if e != OK or not _add_conn(1):
		close_room()
		return {"err": "Couldn't start WebRTC (%s)." % error_string(e)}
	status.emit("Connecting to the host…")
	_waiting = true
	_wait_t = 0.0
	return {"err": "", "peer": peer}


## Leaves the room (Net.leave() calls this through host_with / join_with's on_close).
func close_room() -> void:
	if _ws != null:
		_ws.close(1000, "bye")
	_ws = null
	for id in _conns:
		_conns[id].close()
	_conns.clear()
	peer = null           # (Net closes the multiplayer peer itself)
	code = ""
	_waiting = false
	_inbox.clear()


## Connects to the signalling server and waits for the first reply of type `want`.
func _open(path: String, want: String) -> Dictionary:
	status.emit("Connecting to the room server…")
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 65536
	_ws.outbound_buffer_size = 65536
	var e := _ws.connect_to_url(signal_url() + path)
	if e != OK:
		return {"err": "Couldn't reach the room server (%s)." % error_string(e)}
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < CONNECT_TIMEOUT * 1000.0:
		await get_tree().process_frame
		if _ws == null:
			return {"err": "Cancelled."}
		_ws.poll()
		while _ws.get_available_packet_count() > 0:
			var m = _parse(_ws.get_packet())
			if m == null:
				continue
			if m["t"] == "error":
				return {"err": ERRORS.get(str(m.get("code", "")), "The room server refused (%s)." % str(m.get("code", "?")).left(16))}
			if m["t"] == want:
				_ice = _clean_ice(m.get("ice", []))
				_keep = KEEPALIVE
				return m
			_inbox.append(m)
		if _ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			return {"err": "Couldn't reach the room server. Check your internet connection."}
	return {"err": "The room server didn't answer. Check your internet connection and try again."}


static func _parse(pkt: PackedByteArray):
	if pkt.size() > 65536:
		return null
	var m = JSON.parse_string(pkt.get_string_from_utf8())
	if not (m is Dictionary) or not (m.get("t") is String):
		return null
	return m


## The ICE servers from the room server, checked: at most MAX_ICE, stun: / turn: / turns: urls,
## string credentials. Nothing here is hard-coded but the STUN fallback.
static func _clean_ice(raw) -> Array:
	var out: Array = []
	if raw is Array:
		for s in raw.slice(0, MAX_ICE):
			if not (s is Dictionary):
				continue
			var urls: Array = []
			for u in (s.get("urls") if s.get("urls") is Array else [s.get("urls")]):
				if u is String and u.length() < 256 and (u.begins_with("stun:") or u.begins_with("turn:") or u.begins_with("turns:")):
					urls.append(u)
			if urls.is_empty():
				continue
			var e := {"urls": urls}
			if s.get("username") is String and s.get("credential") is String:
				e["username"] = String(s["username"]).left(512)
				e["credential"] = String(s["credential"]).left(512)
			out.append(e)
	if out.is_empty():
		out.append({"urls": ["stun:stun.l.google.com:19302", "stun:stun.cloudflare.com:3478"]})
	return out


# ---------------------------------------------------------------- WebRTC handshake

func _add_conn(id: int) -> bool:
	var c := WebRTCPeerConnection.new()
	if c.initialize({"iceServers": _ice}) != OK:
		return false
	c.session_description_created.connect(func(type: String, sdp: String) -> void:
		c.set_local_description(type, sdp)
		_send({"t": "sig", "to": id, "d": {"k": type, "sdp": sdp}}))
	c.ice_candidate_created.connect(func(mid: String, index: int, sdp: String) -> void:
		_send({"t": "sig", "to": id, "d": {"k": "ice", "m": mid, "i": index, "c": sdp}}))
	if peer.add_peer(c, id) != OK:
		return false
	_conns[id] = c
	return true


func _send(d: Dictionary) -> void:
	if _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.send_text(JSON.stringify(d))


func _process(delta: float) -> void:
	if _ws == null or _busy:
		return
	_ws.poll()
	var msgs := _inbox.duplicate()
	_inbox.clear()
	while _ws.get_available_packet_count() > 0:
		var m = _parse(_ws.get_packet())
		if m != null:
			msgs.append(m)
	for m in msgs:
		_handle(m)
	_keep -= delta
	if _keep <= 0.0:
		_keep = KEEPALIVE
		_send({"t": "ping"})
	if _waiting:
		_wait_t += delta
		var st := peer.get_connection_status() if peer != null else MultiplayerPeer.CONNECTION_DISCONNECTED
		if st == MultiplayerPeer.CONNECTION_CONNECTED:
			_waiting = false
			status.emit("Connected")
		elif _wait_t > PEER_TIMEOUT or (_ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_CLOSED and failed_reason != ""):
			_give_up(failed_reason if failed_reason != "" else
				"Couldn't connect to the host directly. One of your networks blocks peer-to-peer links (the room server needs a TURN relay for this; docs/WEB_ONLINE.md).")


## Joiner: the link to the host never came up. Closing the peer makes Net see connection_failed.
func _give_up(reason: String) -> void:
	_waiting = false
	failed_reason = reason
	for id in _conns:
		_conns[id].close()
	if peer != null:
		peer.close()


func _handle(m: Dictionary) -> void:
	match m["t"]:
		"peer":
			if _is_host and peer != null and typeof(m.get("id")) in [TYPE_INT, TYPE_FLOAT]:
				var id := int(m["id"])
				if id >= 2 and not _conns.has(id) and _conns.size() < 16 and _add_conn(id):
					_conns[id].create_offer()
		"peer_left":
			if _is_host and peer != null and typeof(m.get("id")) in [TYPE_INT, TYPE_FLOAT]:
				var id := int(m["id"])
				# a joiner that left before its WebRTC link came up; a connected one stays (Net sees it go)
				if _conns.has(id) and _conns[id].get_connection_state() != WebRTCPeerConnection.STATE_CONNECTED:
					if peer.has_peer(id):
						peer.remove_peer(id)
					_conns[id].close()
					_conns.erase(id)
		"sig":
			var from := int(m.get("from", 0)) if typeof(m.get("from")) in [TYPE_INT, TYPE_FLOAT] else 0
			var d = m.get("d")
			if not _conns.has(from) or not (d is Dictionary):
				return
			var c: WebRTCPeerConnection = _conns[from]
			var k := str(d.get("k", ""))
			if k in ["offer", "answer"] and d.get("sdp") is String and (k == "offer") != _is_host:
				c.set_remote_description(k, d["sdp"])
			elif k == "ice" and d.get("m") is String and d.get("c") is String and typeof(d.get("i")) in [TYPE_INT, TYPE_FLOAT]:
				c.add_ice_candidate(d["m"], int(d["i"]), d["c"])
		"error":
			var why := str(m.get("code", ""))
			if _waiting:
				failed_reason = ERRORS.get(why, "The room server closed the connection.")
			# the host's room closing (expired) doesn't end a session already playing over WebRTC
