extends MultiplayerPeerExtension
## The relay fallback for room-code online play (docs/WEB_ONLINE.md, "Relay"): when two
## players can't get a direct WebRTC link (CGNAT on both ends), their game data goes through
## the room server instead, as binary frames on the signalling WebSocket that is already open.
## No new service, no TURN.
##
## This is the MultiplayerPeer Net sees for every room-code session (scripts/webrtc_transport.gd
## builds it): it wraps the WebRTCMultiplayerPeer (optional: null when relay-only) and adds
## relayed links per peer, so a crew can mix direct and relayed players. Peer ids are the
## WebRTC ones (host 1, joiners 2, 3, ...); a star, like Net expects.
## - Reliable / unreliable: the WebSocket is ordered and reliable, so every packet arrives in
##   order; unreliable packets are dropped instead of queued when the socket is backed up.
## - Fewer messages (the room server's free plan counts incoming messages): packets are
##   batched per destination and sent every FLUSH_MS (Net's input delay is measured from ping
##   through the relay, so it covers the wait); packets larger than a frame go in parts.
## - Frames: [type][peer][...] (tools/signal/protocol.mjs): 1 = [ch][payload], 2 = batch of
##   [ch][len lo][len hi][payload], 3 = part [ch][last][chunk]; ch = channel << 2 | mode. We
##   write the destination (0 = every relayed joiner), the server writes back the source.
## Net's handshake, flood limits and seat checks see these packets like any other.

const FLUSH_MS := 50              # batch window (the free-tier message budget: docs/WEB_ONLINE.md)
const MAX_FRAME := 2048           # payload bytes per frame (= the server's relayMax)
const MAX_PACKET := 1 << 18       # a reassembled packet larger than this is dropped (and the link)
const BACKLOG := 256 * 1024       # outbound bytes queued on the socket before unreliable sends drop
const MAX_INBOX := 4096           # packets waiting to be read

var rtc: WebRTCMultiplayerPeer = null
var ws: WebSocketPeer = null
var _id := 1
var _relayed: Dictionary = {}     # peer id -> true: links that go through the relay
var _in: Array = []               # [peer, channel, mode, PackedByteArray]
var _out: Dictionary = {}         # dest -> [[ch byte, PackedByteArray], ...] waiting for the next batch
var _out_bytes := 0
var _flush_at := 0
var _last_flush := 0
var _parts: Dictionary = {}       # peer -> PackedByteArray being reassembled
var _target := 0
var _mode := TRANSFER_MODE_RELIABLE
var _channel := 0
var _refuse := false
var _closed := false
var frames_sent := 0              # tests / stats
var frames_got := 0


func _init(rtc_peer: WebRTCMultiplayerPeer, socket: WebSocketPeer, id: int) -> void:
	rtc = rtc_peer
	ws = socket
	_id = id
	if rtc != null:
		rtc.peer_connected.connect(_on_rtc_peer.bind(true))
		rtc.peer_disconnected.connect(_on_rtc_peer.bind(false))


func _on_rtc_peer(id: int, up: bool) -> void:
	if _relayed.has(id):
		return
	if up:
		peer_connected.emit(id)
	else:
		peer_disconnected.emit(id)


func is_relayed(id: int) -> bool:
	return _relayed.has(id)


func relayed_count() -> int:
	return _relayed.size()


## The room server switched the relay on for this peer (host: a joiner id; joiner: 1).
## Its WebRTC link (never connected) is dropped first.
func relay_up(id: int) -> void:
	if _relayed.has(id) or _closed:
		return
	if rtc != null:
		if _id == 1:
			if rtc.has_peer(id):
				rtc.remove_peer(id)
		else:
			_drop_rtc()
	_relayed[id] = true
	peer_connected.emit(id)


## The relayed peer is gone (it left, the relay ended, or the room server dropped it).
func relay_down(id: int) -> void:
	if not _relayed.has(id):
		return
	_relayed.erase(id)
	_parts.erase(id)
	_out.erase(id)
	peer_disconnected.emit(id)


func _drop_rtc() -> void:
	if rtc == null:
		return
	rtc.peer_connected.disconnect(_on_rtc_peer)
	rtc.peer_disconnected.disconnect(_on_rtc_peer)
	rtc.close()
	rtc = null


## The room server's binary frame (scripts/webrtc_transport.gd reads the socket and passes them on).
func feed(pkt: PackedByteArray) -> void:
	if pkt.size() < 3 or _closed:
		return
	var from := pkt[1]
	if not _relayed.has(from) or (_id != 1 and from != 1):
		return
	frames_got += 1
	match pkt[0]:
		1:
			_push(from, pkt[2], pkt.slice(3))
		2:
			var i := 2
			while i + 3 <= pkt.size():
				var n := pkt[i + 1] | (pkt[i + 2] << 8)
				if i + 3 + n > pkt.size():
					return
				_push(from, pkt[i], pkt.slice(i + 3, i + 3 + n))
				i += 3 + n
		3:
			if pkt.size() < 4:
				return
			var buf: PackedByteArray = _parts.get(from, PackedByteArray())
			buf.append_array(pkt.slice(4))
			if buf.size() > MAX_PACKET:
				_parts.erase(from)
				relay_down(from)
				return
			if pkt[3] == 1:
				_parts.erase(from)
				_push(from, pkt[2], buf)
			else:
				_parts[from] = buf


func _push(from: int, ch: int, data: PackedByteArray) -> void:
	if _in.size() < MAX_INBOX:
		_in.append([from, ch >> 2, ch & 3, data])


# ---------------------------------------------------------------- MultiplayerPeerExtension

func _get_available_packet_count() -> int:
	return _in.size()


func _get_packet_peer() -> int:
	return _in[0][0] if not _in.is_empty() else 0


func _get_packet_channel() -> int:
	return _in[0][1] if not _in.is_empty() else 0


func _get_packet_mode() -> TransferMode:
	return _in[0][2] if not _in.is_empty() else TRANSFER_MODE_RELIABLE


func _get_packet_script() -> PackedByteArray:
	return _in.pop_front()[3] if not _in.is_empty() else PackedByteArray()


func _get_max_packet_size() -> int:
	return MAX_PACKET


func _put_packet_script(buf: PackedByteArray) -> Error:
	if _closed:
		return ERR_UNCONFIGURED
	var to := _target
	# relayed destinations
	var relay_to: Array = []
	if _id != 1:
		if (to == 0 or to == 1) and _relayed.has(1):
			relay_to = [1]
	elif to == 0:
		relay_to = _relayed.keys()      # (sent as one frame to 0 when the batches match: _flush)
	elif to > 0:
		relay_to = [to] if _relayed.has(to) else []
	else:
		for id in _relayed:
			if id != -to:
				relay_to.append(id)
	for d in relay_to:
		_queue(d, buf)
	# direct destinations: the WebRTC peer reaches only its own (non-relayed) peers anyway
	if rtc != null and not (to > 0 and _relayed.has(to)) and not (_id != 1 and _relayed.has(1)):
		rtc.set_target_peer(to)
		rtc.transfer_mode = _mode
		rtc.transfer_channel = _channel
		if to == 0 or to < 0 or rtc.has_peer(to):
			rtc.put_packet(buf)
	return OK


func _queue(dest: int, buf: PackedByteArray) -> void:
	if ws == null or ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	if _mode == TRANSFER_MODE_UNRELIABLE and ws.get_current_outbound_buffered_amount() > BACKLOG:
		return                         # unreliable: dropped under backpressure
	var ch := ((_channel & 63) << 2) | (_mode & 3)
	if buf.size() + 3 > MAX_FRAME - 2:
		_flush()                       # keep the order: everything before it goes first
		var i := 0
		while i < buf.size():
			var n := mini(MAX_FRAME - 2, buf.size() - i)
			var f := PackedByteArray([3, dest, ch, 1 if i + n >= buf.size() else 0])
			f.append_array(buf.slice(i, i + n))
			_send(f)
			i += n
		return
	if _out.is_empty():
		_flush_at = _last_flush + FLUSH_MS       # at most one batch per FLUSH_MS (a lone packet goes at once)
	if not _out.has(dest):
		_out[dest] = []
	_out[dest].append([ch, buf])
	_out_bytes += buf.size() + 3
	if _out_bytes > MAX_FRAME * 3:
		_flush()


## Sends the queued packets as few frames as possible: one batch per destination (order is
## only kept per destination: each receiver sees its own stream). When every relayed joiner
## gets the very same bytes (Net sends a tick's bundle to each member), one frame to 0 does.
func _flush() -> void:
	if _out.is_empty():
		return
	var per: Dictionary = {}           # dest -> frames (destination byte filled in at send)
	for dest in _out:
		per[dest] = _batch(_out[dest])
	_out.clear()
	_out_bytes = 0
	_last_flush = Time.get_ticks_msec()
	var dests := per.keys()
	var same := _id == 1 and dests.size() >= 2 and dests.size() == _relayed.size()
	if same:
		for d in dests:
			if per[d] != per[dests[0]] or not _relayed.has(d):
				same = false
				break
	for d in ([0] if same else dests):
		for f in per[dests[0] if same else d]:
			var g: PackedByteArray = f.duplicate()
			g[1] = d
			_send(g)


static func _batch(items: Array) -> Array:
	var frames: Array = []
	var i := 0
	while i < items.size():
		var f := PackedByteArray([2, 0])
		var start := i
		while i < items.size() and f.size() + 3 + items[i][1].size() <= MAX_FRAME + 2:
			var b: PackedByteArray = items[i][1]
			f.append(items[i][0])
			f.append(b.size() & 255)
			f.append(b.size() >> 8)
			f.append_array(b)
			i += 1
		if i - start == 1:           # a lone packet: the short form
			f = PackedByteArray([1, 0, items[start][0]])
			f.append_array(items[start][1])
		frames.append(f)
	return frames


func _send(f: PackedByteArray) -> void:
	if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send(f, WebSocketPeer.WRITE_MODE_BINARY)
		frames_sent += 1


func _poll() -> void:
	if rtc != null:
		rtc.poll()
		while rtc != null and rtc.get_available_packet_count() > 0:
			var from := rtc.get_packet_peer()
			var ch := rtc.get_packet_channel()
			var mode := rtc.get_packet_mode()
			var data := rtc.get_packet()
			if not _relayed.has(from) and _in.size() < MAX_INBOX:
				_in.append([from, ch, mode, data])
	if not _out.is_empty() and Time.get_ticks_msec() >= _flush_at:
		_flush()
	# the room server's socket went away: every relayed link with it
	if not _relayed.is_empty() and (ws == null or ws.get_ready_state() == WebSocketPeer.STATE_CLOSED):
		for id in _relayed.keys():
			relay_down(id)


func _set_transfer_channel(c: int) -> void:
	_channel = c


func _get_transfer_channel() -> int:
	return _channel


func _set_transfer_mode(m: TransferMode) -> void:
	_mode = m


func _get_transfer_mode() -> TransferMode:
	return _mode


func _set_target_peer(p: int) -> void:
	_target = p


func _is_server() -> bool:
	return _id == 1


func _get_unique_id() -> int:
	return _id


func _is_server_relay_supported() -> bool:
	return false


func _set_refuse_new_connections(r: bool) -> void:
	_refuse = r
	if rtc != null:
		rtc.refuse_new_connections = r


func _is_refusing_new_connections() -> bool:
	return _refuse


func _get_connection_status() -> ConnectionStatus:
	if _closed:
		return CONNECTION_DISCONNECTED
	if _id == 1:
		return CONNECTION_CONNECTED
	if _relayed.has(1):
		return CONNECTION_CONNECTED
	if rtc != null:
		return rtc.get_connection_status()
	return CONNECTION_CONNECTING if ws != null and ws.get_ready_state() != WebSocketPeer.STATE_CLOSED else CONNECTION_DISCONNECTED


func _disconnect_peer(p: int, force: bool) -> void:
	# (Net kicks a relayed peer here: the room server is asked to close its socket too)
	if _relayed.has(p):
		_out.erase(p)
		if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN and _id == 1:
			ws.send_text(JSON.stringify({"t": "drop", "to": p}))      # the room server closes its socket
		_relayed.erase(p)
		_parts.erase(p)
		peer_disconnected.emit(p)
	elif rtc != null and rtc.has_peer(p):
		rtc.disconnect_peer(p, force)


func _close() -> void:
	if _closed:
		return
	_flush()
	_closed = true
	var ids := _relayed.keys()
	_relayed.clear()
	_in.clear()
	if rtc != null:
		_drop_rtc()
	for id in ids:
		peer_disconnected.emit(id)
