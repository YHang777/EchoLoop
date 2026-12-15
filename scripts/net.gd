class_name Net
extends Node
## Online play: deterministic lockstep for 1-4 players (seats A-D, A = host).
##
## Every PC runs the same simulation. Topology is a star: each client sends only
## its own input (one int per tick, scheduled `delay` ticks ahead) to the host.
## The host collects one input per live seat for a tick and broadcasts a single
## BUNDLE with all of them; every PC (the host too) simulates only from bundles,
## so the order of inputs and what happens when someone leaves are decided at one
## point and every PC stays identical.
##
## - Input delay adapts to the measured ping: clamp(ceil(max_rtt / 16.7) + 2, 4, 10)
##   ticks, chosen by the host and sent with every "start" command.
## - Joins only happen between loops (lobby, briefing, result cards). A client that
##   connects mid-loop waits until the loop ends; then the host sends it a snapshot
##   (level, locked crew size, loop number, recordings) and a "seats" command.
## - A mid-loop disconnect: the host picks T = the first tick it hasn't bundled yet.
##   From T the seat's input in every bundle is "stand still" + Actor.GONE, so the
##   live body (and its ghost next loop) stands still on every PC. The seat is freed
##   once the loop is over.
## - Desync check: every 60 ticks each client sends world_hash() to the host, which
##   compares and broadcasts the first mismatch.
## Game-flow commands (pick heist, start loop, undo...) go through the host and run
## on every PC. A command given after a loop ended waits on PCs still finishing it.
##
## Transport: Godot ENet (direct IP). For Steam, swap the peer for a
## SteamMultiplayerPeer (GodotSteam): same RPCs, no port forwarding.

signal joined                    # host: hosting started; client: welcomed into a seat
signal left(reason: String)      # the session ended (host left / we lost the connection)
signal failed(reason: String)    # couldn't host or join
signal seats_changed             # lobby info (names, ready, ping) changed

const PORT := 24680
const MAX_SEATS := 4
const MAX_CLIENTS := 3
const DELAY := 4                 # minimum input delay in ticks (~67 ms)
const MAX_DELAY := 10
const HASH_EVERY := 60
const PING_EVERY := 0.5

var game
var active := false              # in an online session (hosting, or welcomed by a host)
var is_host := false
var local_idx := 0               # our seat: 0 = A (host), 1 = B, 2 = C, 3 = D
var my_name := ""
var epoch := 0                   # bumps every loop start, so stale inputs are ignored
var delay := DELAY               # input delay of the current loop
var force_delay := 0             # tests: > 0 overrides the measured delay
var extra_rtt_ms := 0.0          # tests: pretend every seat's round trip is this much longer
var desynced := false
var desync_info := ""

# seat table (host: the truth; clients: a copy for the lobby UI)
var seat_peer: Array = [0, 0, 0, 0]     # peer id per seat (0 = free, 1 = host)
var seat_name: Array = ["", "", "", ""]
var seat_ready: Array = [false, false, false, false]
var seat_ping: Array = [0, 0, 0, 0]     # round trip in ms
# player profiles (lobby info, never a sim command): wardrobe outfit per seat (visual only),
# crew perk bits per seat (the host folds them into the "loadout" code, which is hashed), and
# the intel the host bought for this contract (visual only: every crew tablet shows it)
var seat_style: Array = [{}, {}, {}, {}]
var seat_perks: Array = [0, 0, 0, 0]
var crew_intel := 0
var my_style := {}
var my_perks := 0
var _profiles: Dictionary = {}          # host: peer id -> [style, perks]
var _pending: Dictionary = {}           # host: peer id -> name ("" until hello) waiting for a seat
var _ping_t := 0.0
var _rtt: Array = [0.0, 0.0, 0.0, 0.0]

# lockstep state of the current loop
var lanes := 0                   # live players this loop (= game.players.size())
var _lane_seat: Array = []       # lane -> seat index
var _local_lane := 0
var _bundles: Dictionary = {}    # tick -> PackedInt32Array (one input per lane)
var _next_local := 0
var _future: Array = []          # messages for epoch + 1 that arrived early
# host only
var _ins: Array = []             # per lane: tick -> input
var _next_bundle := 0
var _drop_at: Array = []         # per lane: tick from which the seat is gone (-1 = here)
var _last_in: Array = []         # per lane: last bundled input (keeps the yaw when dropped)
var _hashes: Dictionary = {}     # tick -> {seat: hash}
var last_bundle_ms := 0          # when the last tick became available (stall display)


func host(port := PORT) -> String:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		return "Couldn't host on port %d (%s). Is another copy already hosting?" % [port, error_string(err)]
	multiplayer.multiplayer_peer = peer
	if multiplayer is SceneMultiplayer:
		(multiplayer as SceneMultiplayer).server_relay = false     # star: clients only talk to the host
	is_host = true
	local_idx = 0
	seat_peer = [1, 0, 0, 0]
	seat_name = [_name_or_default(0), "", "", ""]
	seat_ready = [true, false, false, false]
	seat_style = [my_style, {}, {}, {}]
	seat_perks = [my_perks, 0, 0, 0]
	crew_intel = 0
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	active = true
	joined.emit()
	return ""


func join(ip: String, port := PORT) -> String:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		return "Couldn't connect to %s (%s)" % [ip, error_string(err)]
	multiplayer.multiplayer_peer = peer
	is_host = false
	local_idx = 1
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_gone)
	return ""


func leave() -> void:
	for pair in [[multiplayer.peer_connected, _on_peer_connected], [multiplayer.peer_disconnected, _on_peer_disconnected],
			[multiplayer.connected_to_server, _on_connected], [multiplayer.connection_failed, _on_connection_failed],
			[multiplayer.server_disconnected, _on_server_gone]]:
		if pair[0].is_connected(pair[1]):
			pair[0].disconnect(pair[1])
	if multiplayer.multiplayer_peer and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	active = false
	is_host = false
	local_idx = 0
	desynced = false
	desync_info = ""
	seat_peer = [0, 0, 0, 0]
	seat_ready = [false, false, false, false]
	seat_style = [{}, {}, {}, {}]
	seat_perks = [0, 0, 0, 0]
	crew_intel = 0
	_profiles.clear()
	_pending.clear()
	_future.clear()


static func local_ips() -> Array:
	var out: Array = []
	for ip in IP.get_local_addresses():
		if ip.count(".") == 3 and not ip.begins_with("127.") and not ip.begins_with("169.254"):
			out.append(ip)
	return out


func _name_or_default(seat: int) -> String:
	return my_name if my_name != "" else ("Host" if seat == 0 else "Player " + Gfx.SEATS[seat])


## Seat letters that are taken, in seat order (e.g. ["A", "B", "D"]).
func occupied() -> Array:
	var out: Array = []
	for s in MAX_SEATS:
		if seat_peer[s] != 0:
			out.append(Gfx.SEATS[s])
	return out


func seat_count() -> int:
	return occupied().size()


func all_ready() -> bool:
	for s in MAX_SEATS:
		if seat_peer[s] != 0 and not seat_ready[s]:
			return false
	return true


## Input delay for the next loop, from the worst round trip to any seat.
func pick_delay() -> int:
	if force_delay > 0:
		return force_delay
	var worst := 0.0
	for s in MAX_SEATS:
		if seat_peer[s] > 1:
			worst = maxf(worst, _rtt[s] + extra_rtt_ms)
	return clampi(ceili(worst / (1000.0 / 60.0)) + 2, DELAY, MAX_DELAY)


# ---------------------------------------------------------------- connection events

func _on_peer_connected(id: int) -> void:
	if not is_host:
		return
	if seat_count() + _pending.size() >= MAX_SEATS:
		_kick.rpc_id(id, "The crew is full (4 players).")
		return
	_pending[id] = ""


func _on_peer_disconnected(id: int) -> void:
	_profiles.erase(id)
	if _pending.has(id):
		_pending.erase(id)
		return
	var s := seat_peer.find(id)
	if s <= 0:
		return
	seat_peer[s] = 0
	seat_ready[s] = false
	seat_style[s] = {}
	seat_perks[s] = 0
	_rtt[s] = 0.0
	var lane := _lane_seat.find(s)
	if lane >= 0 and game.state == game.State.PLAYING and lanes > 0 and _drop_at[lane] < 0:
		_drop_at[lane] = _next_bundle      # from here on this seat stands still on every PC
		_try_bundle()
	game._push_feed("%s (%s) left the crew." % [seat_name[s], Gfx.SEATS[s]])
	_broadcast_seats()


func _on_connected() -> void:
	_hello.rpc_id(1, my_name)
	_profile.rpc_id(1, my_style, my_perks)


func _on_connection_failed() -> void:
	leave()
	failed.emit("Couldn't reach the host. Check the IP address, and that the host's firewall allows port %d." % PORT)


func _on_server_gone() -> void:
	active = false
	left.emit("The host left the game.")


@rpc("authority", "call_remote", "reliable")
func _kick(reason: String) -> void:
	leave()
	failed.emit(reason)


@rpc("any_peer", "call_remote", "reliable")
func _hello(name: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if is_host and _pending.has(id):
		_pending[id] = name.strip_edges().left(16)


## Host, every physics frame. Seats waiting players and syncs the crew, but only
## between loops (never mid-loop), when every command so far has been applied here.
func poll() -> void:
	if not active or not is_host:
		return
	_ping_t -= get_physics_process_delta_time()
	if _ping_t <= 0.0:
		_ping_t = PING_EVERY
		for s in range(1, MAX_SEATS):
			if seat_peer[s] > 1:
				_ping.rpc_id(seat_peer[s], Time.get_ticks_msec())
	if game.state == game.State.PLAYING or not game.deferred_cmds.is_empty():
		return
	for id in _pending.keys():
		var s := seat_peer.find(0)
		if s < 0:
			_kick.rpc_id(id, "The crew is full (4 players).")
			_pending.erase(id)
			continue
		seat_peer[s] = id
		seat_name[s] = _pending[id] if _pending[id] != "" else "Player " + Gfx.SEATS[s]
		seat_ready[s] = false
		var pr: Array = _profiles.get(id, [{}, 0])
		seat_style[s] = pr[0]
		seat_perks[s] = pr[1]
		_pending.erase(id)
		_welcome.rpc_id(id, s, game.snapshot(), epoch)
		game._push_feed("%s joined as %s." % [seat_name[s], Gfx.SEATS[s]])
	if game.players != occupied():
		var mask := 0
		for s in MAX_SEATS:
			if seat_peer[s] != 0:
				mask |= 1 << s
		_broadcast_seats()
		request("seats", mask)


@rpc("authority", "call_remote", "reliable")
func _welcome(seat: int, snap: PackedByteArray, ep: int) -> void:
	local_idx = seat
	epoch = ep
	active = true
	game.apply_snapshot(snap)
	joined.emit()


@rpc("authority", "call_remote", "unreliable")
func _ping(ms: int) -> void:
	_pong.rpc_id(1, ms)


@rpc("any_peer", "call_remote", "unreliable")
func _pong(ms: int) -> void:
	var s := seat_peer.find(multiplayer.get_remote_sender_id())
	if s > 0:
		var rtt := float(Time.get_ticks_msec() - ms)
		_rtt[s] = rtt if _rtt[s] == 0.0 else lerpf(_rtt[s], rtt, 0.3)
		seat_ping[s] = roundi(_rtt[s])


## Lobby: toggle "ready". The host's ready is always on.
func set_ready(r: bool) -> void:
	if is_host:
		return
	seat_ready[local_idx] = r
	_ready_up.rpc_id(1, r)


@rpc("any_peer", "call_remote", "reliable")
func _ready_up(r: bool) -> void:
	var s := seat_peer.find(multiplayer.get_remote_sender_id())
	if s > 0:
		seat_ready[s] = r
		_broadcast_seats()


## Our wardrobe outfit + perk bits, for the lobby info (offline: just remembered).
func set_profile(style: Dictionary, perks: int) -> void:
	my_style = Cosmetics.sanitize(style)
	my_perks = perks & 15
	if not active:
		return
	if is_host:
		seat_style[0] = my_style
		seat_perks[0] = my_perks
		_broadcast_seats()
	else:
		_profile.rpc_id(1, my_style, my_perks)


@rpc("any_peer", "call_remote", "reliable")
func _profile(style: Dictionary, perks: int) -> void:
	if not is_host:
		return
	var id := multiplayer.get_remote_sender_id()
	var pr := [Cosmetics.sanitize(style), perks & 15]
	_profiles[id] = pr
	var s := seat_peer.find(id)
	if s > 0:
		seat_style[s] = pr[0]
		seat_perks[s] = pr[1]
		_broadcast_seats()


## Host: the intel bought for the contract about to be played (visual only).
func set_intel(mask: int) -> void:
	if not is_host or mask == crew_intel:
		return
	crew_intel = mask
	if active:
		_broadcast_seats()


func _broadcast_seats() -> void:
	var info := {"peer": seat_peer, "name": seat_name, "ready": seat_ready, "ping": seat_ping,
		"style": seat_style, "perks": seat_perks, "intel": crew_intel}
	for s in range(1, MAX_SEATS):
		if seat_peer[s] > 1:
			_seats.rpc_id(seat_peer[s], info)
	seats_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _seats(info: Dictionary) -> void:
	seat_peer = info["peer"]
	seat_name = info["name"]
	seat_ready = info["ready"]
	seat_ping = info["ping"]
	var st = info.get("style", [])
	if st is Array and st.size() == MAX_SEATS:
		for i in MAX_SEATS:
			seat_style[i] = Cosmetics.sanitize(st[i])
	var pk = info.get("perks", [])
	if pk is Array and pk.size() == MAX_SEATS:
		seat_perks = pk.duplicate()
	crew_intel = int(info.get("intel", 0))
	seats_changed.emit()


func _members() -> Array:
	var out: Array = []
	for s in range(1, MAX_SEATS):
		if seat_peer[s] > 1:
			out.append(seat_peer[s])
	return out


# ---------------------------------------------------------------- commands

## Ask for a game-flow change. Runs on every PC (or locally when offline).
## A command given after a loop ended ("start the next loop") must wait until
## each PC has finished simulating that loop, or the PCs would drift apart.
## A command given mid-loop (restart, back to briefing) aborts the loop at once.
func request(cmd: String, arg := 0) -> void:
	var after_loop: bool = game.state != game.State.PLAYING
	if not active:
		game.run_cmd(cmd, arg)
	elif is_host:
		_issue(cmd, arg, epoch, after_loop)
	else:
		_request.rpc_id(1, cmd, arg, epoch, after_loop)


@rpc("any_peer", "call_remote", "reliable")
func _request(cmd: String, arg: int, ep: int, after_loop: bool) -> void:
	if is_host and cmd != "seats":
		_issue(cmd, arg, ep, after_loop)


func _issue(cmd: String, arg: int, ep: int, after_loop: bool) -> void:
	if cmd == "start":
		arg = pick_delay()
	for id in _members():
		_cmd.rpc_id(id, cmd, arg, ep, after_loop)
	_cmd(cmd, arg, ep, after_loop)


@rpc("authority", "call_remote", "reliable")
func _cmd(cmd: String, arg: int, ep: int, after_loop: bool) -> void:
	if (after_loop and ep == epoch and game.state == game.State.PLAYING) or not game.deferred_cmds.is_empty():
		game.deferred_cmds.append([cmd, arg])
	else:
		game.run_cmd(cmd, arg)


# ---------------------------------------------------------------- lockstep inputs

## Called by the game whenever a loop starts (on every PC, via a command).
func begin_loop(d := 0) -> void:
	epoch += 1
	delay = clampi(d, DELAY, MAX_DELAY) if d > 0 else DELAY
	lanes = game.players.size()
	_lane_seat.clear()
	for p in game.players:
		_lane_seat.append(Gfx.SEATS.find(p))
	_local_lane = maxi(_lane_seat.find(local_idx), 0)
	_bundles.clear()
	_hashes.clear()
	_ins.clear()
	_drop_at.clear()
	_last_in.clear()
	var still := PackedInt32Array()
	still.resize(lanes)
	still.fill(Actor.NEUTRAL)
	for t in delay:
		_bundles[t] = still.duplicate()
	for i in lanes:
		_ins.append({})
		_last_in.append(Actor.NEUTRAL)
		_drop_at.append(-1 if seat_peer[_lane_seat[i]] != 0 else delay)
	_next_local = delay
	_next_bundle = delay
	last_bundle_ms = Time.get_ticks_msec()
	var early := _future.filter(func(m): return m[0] == epoch)
	_future.clear()
	for m in early:
		if m[1] == "down":
			_bundles[m[2]] = m[3]
		else:
			_store_up(m[2], m[3], m[4])
	if is_host:
		_try_bundle()


## Schedule this PC's input for a future tick, unless we're too far ahead.
func push_local(sim_tick: int, f: int) -> void:
	if _next_local - sim_tick > delay + 8:
		return
	if is_host:
		_store_up(local_idx, _next_local, f)
	else:
		_up.rpc_id(1, epoch, _next_local, f)
	_next_local += 1


@rpc("any_peer", "call_remote", "reliable")
func _up(ep: int, t: int, f: int) -> void:
	var s := seat_peer.find(multiplayer.get_remote_sender_id())
	if not is_host or s <= 0:
		return
	if ep == epoch + 1:
		_future.append([ep, "up", s, t, f])
	elif ep == epoch:
		_store_up(s, t, f)


func _store_up(seat: int, t: int, f: int) -> void:
	var lane := _lane_seat.find(seat)
	if lane < 0 or t < _next_bundle:
		return
	_ins[lane][t] = f & ~Actor.GONE
	_try_bundle()


## Host: emit every tick for which each lane has an input (or has left).
func _try_bundle() -> void:
	if not is_host or lanes == 0:
		return
	while true:
		var t := _next_bundle
		for i in lanes:
			if not _ins[i].has(t) and (_drop_at[i] < 0 or t < _drop_at[i]):
				return      # still waiting for this seat
		var b := PackedInt32Array()
		b.resize(lanes)
		for i in lanes:
			if _drop_at[i] >= 0 and t >= _drop_at[i]:
				b[i] = (_last_in[i] & 1023) | Actor.NEUTRAL | Actor.GONE
			else:
				b[i] = _ins[i][t]
				_last_in[i] = b[i]
			_ins[i].erase(t)
		_bundles[t] = b
		for id in _members():
			_down.rpc_id(id, epoch, t, b)
		_next_bundle += 1
		last_bundle_ms = Time.get_ticks_msec()


@rpc("authority", "call_remote", "reliable")
func _down(ep: int, t: int, b: PackedInt32Array) -> void:
	if ep == epoch:
		_bundles[t] = b
		last_bundle_ms = Time.get_ticks_msec()
	elif ep == epoch + 1:
		_future.append([ep, "down", t, b])


## Every lane's input for this tick, or [] if the bundle hasn't arrived yet.
func inputs_at(t: int) -> Array:
	if _bundles.has(t):
		var b: PackedInt32Array = _bundles[t]
		_bundles.erase(t)
		return Array(b)
	return []


## Seats we're waiting on right now (host only; for the "waiting for C..." hint).
func waiting_for() -> Array:
	var out: Array = []
	if not is_host or lanes == 0:
		return out
	for i in lanes:
		if (_drop_at[i] < 0 or _next_bundle < _drop_at[i]) and not _ins[i].has(_next_bundle):
			out.append(Gfx.SEATS[_lane_seat[i]])
	return out


# ---------------------------------------------------------------- desync check

## Every second, compare a checksum of the world across all PCs (at the host).
func check(t: int, h: int) -> void:
	if not active or t % HASH_EVERY != 0:
		return
	if is_host:
		_add_hash(0, t, h)
	else:
		_hash_up.rpc_id(1, epoch, t, h)


@rpc("any_peer", "call_remote", "reliable")
func _hash_up(ep: int, t: int, h: int) -> void:
	var s := seat_peer.find(multiplayer.get_remote_sender_id())
	if is_host and s > 0 and ep == epoch:
		_add_hash(s, t, h)


func _add_hash(seat: int, t: int, h: int) -> void:
	if not _hashes.has(t):
		_hashes[t] = {}
	_hashes[t][seat] = h
	if not _hashes[t].has(0) or desynced:
		return
	for s in _hashes[t]:
		if _hashes[t][s] != _hashes[t][0]:
			var info := "seat %s at tick %d" % [Gfx.SEATS[s], t]
			for id in _members():
				_desync.rpc_id(id, info)
			_desync(info)
			return


@rpc("authority", "call_remote", "reliable")
func _desync(info: String) -> void:
	if desynced:
		return
	desynced = true
	desync_info = info
	push_warning("DESYNC: " + info)
	game._push_feed("Out of sync (%s)! Restart the loop (Esc menu)." % info)
