class_name Net
extends Node
## Online play: deterministic lockstep for 2 players.
##
## Both PCs run the same simulation. Each tick, each PC sends only its player's
## input (a single int), scheduled DELAY ticks ahead to hide latency. A tick is
## simulated once both inputs for it have arrived, so both PCs stay identical.
## Game-flow commands (pick heist, start loop, undo...) go through the host and
## run on both PCs at the same moment.
##
## Transport: Godot ENet (direct IP). For Steam, swap the peer for a
## SteamMultiplayerPeer (GodotSteam): same RPCs, no port forwarding.

signal joined                    # both players connected
signal left(reason: String)      # connection lost / partner quit
signal failed(reason: String)    # couldn't host or join

const PORT := 24680
const DELAY := 4                 # input delay in ticks (~67 ms)
const MAX_AHEAD := 12            # don't run further ahead of the partner than this

var game
var active := false              # connected to a partner
var is_host := false
var local_idx := 0               # 0 = player A (host), 1 = player B (client)
var epoch := 0                   # bumps every loop start, so stale inputs are ignored
var _inputs: Array = [{}, {}]    # per player: tick -> input
var _next_local := 0
var _hashes := {}                # tick -> our checksum, for desync detection
var _remote_hashes := {}
var desynced := false


func host(port := PORT) -> String:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, 1)
	if err != OK:
		return "Couldn't host on port %d (%s). Is another copy already hosting?" % [port, error_string(err)]
	multiplayer.multiplayer_peer = peer
	is_host = true
	local_idx = 0
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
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


static func local_ips() -> Array:
	var out: Array = []
	for ip in IP.get_local_addresses():
		if ip.count(".") == 3 and not ip.begins_with("127.") and not ip.begins_with("169.254"):
			out.append(ip)
	return out


func _on_peer_connected(_id: int) -> void:
	active = true
	joined.emit()


func _on_peer_disconnected(_id: int) -> void:
	active = false
	left.emit("Your partner left the game.")


func _on_connected() -> void:
	active = true
	joined.emit()


func _on_connection_failed() -> void:
	leave()
	failed.emit("Couldn't reach the host. Check the IP address, and that the host's firewall allows port %d." % PORT)


func _on_server_gone() -> void:
	active = false
	left.emit("The host left the game.")


# ---------------------------------------------------------------- commands

## Ask for a game-flow change. Runs on both PCs (or locally when offline).
## A command given after a loop ended ("start the next loop") must wait until
## each PC has finished simulating that loop, or the two PCs would drift apart.
## A command given mid-loop (restart, back to briefing) aborts the loop at once.
func request(cmd: String, arg := 0) -> void:
	var after_loop: bool = game.state != game.State.PLAYING
	if not active:
		game.run_cmd(cmd, arg)
	elif is_host:
		_cmd.rpc(cmd, arg, epoch, after_loop)
	else:
		_request.rpc_id(1, cmd, arg, epoch, after_loop)


@rpc("any_peer", "call_remote", "reliable")
func _request(cmd: String, arg: int, ep: int, after_loop: bool) -> void:
	if is_host:
		_cmd.rpc(cmd, arg, ep, after_loop)


@rpc("authority", "call_local", "reliable")
func _cmd(cmd: String, arg: int, ep: int, after_loop: bool) -> void:
	if after_loop and ep == epoch and game.state == game.State.PLAYING:
		game.deferred_cmds.append([cmd, arg])
	else:
		game.run_cmd(cmd, arg)


# ---------------------------------------------------------------- lockstep inputs

## Called by the game whenever a loop starts (on both PCs, via a command).
func begin_loop() -> void:
	epoch += 1
	_inputs = [{}, {}]
	_hashes.clear()
	_remote_hashes.clear()
	for t in DELAY:
		_inputs[0][t] = Actor.NEUTRAL
		_inputs[1][t] = Actor.NEUTRAL
	_next_local = DELAY


## Schedule this PC's input for a future tick, unless we're too far ahead.
func push_local(sim_tick: int, f: int) -> void:
	if _next_local - sim_tick > MAX_AHEAD:
		return
	_inputs[local_idx][_next_local] = f
	_recv_input.rpc(epoch, _next_local, f)
	_next_local += 1


@rpc("any_peer", "call_remote", "reliable")
func _recv_input(ep: int, t: int, f: int) -> void:
	if ep == epoch:
		_inputs[1 - local_idx][t] = f


## Both players' inputs for this tick, or [] if we still have to wait.
func inputs_at(t: int) -> Array:
	if _inputs[0].has(t) and _inputs[1].has(t):
		var out: Array = [_inputs[0][t], _inputs[1][t]]
		_inputs[0].erase(t)
		_inputs[1].erase(t)
		return out
	return []


## Every second, compare a checksum of the world with the partner's.
func check(t: int, h: int) -> void:
	if not active or t % 60 != 0:
		return
	_hashes[t] = h
	_hash.rpc(epoch, t, h)
	if _remote_hashes.has(t):
		_compare(t)


@rpc("any_peer", "call_remote", "reliable")
func _hash(ep: int, t: int, h: int) -> void:
	if ep != epoch:
		return
	_remote_hashes[t] = h
	if _hashes.has(t):
		_compare(t)


func _compare(t: int) -> void:
	if _hashes[t] != _remote_hashes[t] and not desynced:
		desynced = true
		push_warning("DESYNC at tick %d" % t)
		game._push_feed("Out of sync with your partner! Restart the loop (Esc).")
