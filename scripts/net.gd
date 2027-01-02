class_name Net
extends Node
## Online play: deterministic lockstep for 1-4 players, 6 in the Rush (seats A-F, A = host).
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
## - Seats are only handed out between loops (lobby, briefing, result cards). A client that
##   connects mid-loop WATCHES it (drop-in): the host sends the snapshot taken at the loop's
##   start plus every bundle so far, the newcomer fast-forwards through them and then follows
##   the live bundles (a follow-cam on a crewmate, no lane of its own). When the loop ends the
##   host seats it as before: a fresh snapshot (level, locked crew size, loop number,
##   recordings) and a "seats" command. Nobody's current loop changes.
## - A mid-loop disconnect: the host picks T = the first tick it hasn't bundled yet.
##   From T the seat's input in every bundle is "stand still" + Actor.GONE, so the
##   live body stands still on every PC. The seat is HELD for HOLD_MS (name kept, "Pip lost
##   connection · Waiting 30 s"): the player's game reconnects by itself with its rejoin key,
##   gets the loop-start snapshot + bundles like a watcher, catches up, and the host picks a
##   tick R from which that lane takes its inputs again (bundles before R stay GONE, so every
##   PC agrees). After HOLD_MS without them the seat is freed as before.
## - Desync check: every 60 ticks each client sends world_hash() to the host, which
##   compares and broadcasts the first mismatch.
## Game-flow commands (pick heist, start loop, undo...) go through the host and run
## on every PC. A command given after a loop ended waits on PCs still finishing it.
##
## Abuse protection (docs/SECURITY.md): a version handshake (SceneMultiplayer auth) before
## any RPC is accepted; the host checks every client message (rate limit, seat from the
## sender id only, input ticks inside a window, first input per tick wins, host-only commands,
## clean names); a forged world hash only flags the sender; a seat that stalls the lockstep
## for STALL_KICK_MS is dropped. Clients validate what the host sends (sizes, types).
##
## Transport seam: everything above runs on Godot's MultiplayerPeer + SceneMultiplayer, so
## the transport is only the peer handed to host_with() / join_with():
## - "enet": ENetMultiplayerPeer, direct IP (LAN / advanced / tests). host() and join().
## - "eos": EOSGMultiplayerPeer over Epic P2P (NAT traversal + relays), found by a room
##   code (scripts/eos_transport.gd, docs/EOS_PLAN.md). No port forwarding.
## - "webrtc": WebRTCMultiplayerPeer, the browser build's room codes (scripts/webrtc_transport.gd,
##   docs/WEB_ONLINE.md). Transfer modes on channel 0 map to its reliable / unreliable channels.
## - later "steam": a SteamMultiplayerPeer (GodotSteam) the same way.
## The handshake, flood limits, staller kicks and the lockstep are the same on every one.

signal joined                    # host: hosting started; client: welcomed into a seat
signal left(reason: String)      # the session ended (host left / we lost the connection)
signal failed(reason: String)    # couldn't host or join
signal seats_changed             # lobby info (names, ready, ping) changed
signal crew_mark(seat: int, m: Array)   # a crewmate's aimed ping / echo note (presentation only, never the sim)
signal reconnect_changed         # client: started / stopped reconnecting (the HUD's overlay)

const PORT := 24680
const MAX_SEATS := 6             # (the Rush; a heist takes HEIST_SEATS: seats_open)
const MAX_CLIENTS := 5
const HEIST_SEATS := 4
const DELAY := 4                 # minimum input delay in ticks (~67 ms)
const MAX_DELAY := 10
const MAX_DELAY_RELAY := 16       # a crew with a relayed player (scripts/ws_relay_peer.gd batches every 50 ms)
const HASH_EVERY := 60
const PING_EVERY := 0.5
const PROTOCOL := 23             # bump when the RPC set or the simulation changes: other versions are refused (3: DMath sim; 4: lobby ready-up RPC, hideout emote tag; 5: "replay" between loops, loop_choice.gd; 6: crew marks RPC; 7: heist twists in the job seed, twists.gd; 8: pup-aware fairness solver, so the same seed can deal a different twist; 9: co-op pass: boost ledges dealt, rescue in cuffs, echo combos; 10: sharper guards: evidence, team search, guarding the cuffed, doors shut by hand; 11: rescue window 13 s -> 7 s; 12: "count", the crew's 3 s countdown before a briefing's start; 13: reconnect + drop-in: rejoin keys, held seats, watch / resume RPCs, a lane can come back from GONE; 14: the host's goodbye RPC, seats for watchers; 15: the Night Cat guard (a heist twist) and the Laser Pointer gadget; 16: the cat stops to sniff a still body it bumps into, aim-distance nudges in the input (the pointer follows the camera pitch); 17: push bars on the inside of timed doors; 18: the Rush online: "pick", drafted powers and deliveries in the recordings; 19: the Rush: guards gloat after a knockdown, longer safe time; 20: the Rush without loops: rewind, cell, alarm levels, a guard grabs first, guard players and their matches; 21: the first heist without loops: keys, the drill; 22: the cell takes 10 s, guards can watch it; 23: the museum and its statue)
const AUTH_MAGIC := "ECHOLOOP"
const AUTH_TIMEOUT := 5.0        # s: a connection that doesn't complete the handshake is dropped
const MAX_NAME := 16
const RATE_LIMIT := 2400         # messages per second per client (legit: about one per physics tick)
const CMD_LIMIT := 20            # game-flow commands per second per client
const AHEAD_WINDOW := 240        # host: inputs further than this past the next bundle are dropped
const FUTURE_CAP := 4096         # host/clients: early messages kept for the next loop
const HASH_KEEP := 8             # desync checks remembered
const HITCH_MS := 250            # host: a gap this long between two physics frames is our own hitch
const STALL_KICK_MS := 30000     # host: a seat that sends no input for this long is dropped
const MARK_RATE := 8              # crew marks (aimed pings, echo notes) per second per client; more are dropped
const MARK_MAX := 8               # ints in one crew mark
const CLIENT_CMDS := ["pick", "start", "undo", "level", "briefing", "trim", "delay", "replay"]   # never "loadout" / "seats"
const HOLD_MS := 30000           # host: a dropped player's seat (and name) waits this long for them to reconnect
const RETRY_MS := 3000           # client: a reconnect attempt that hasn't got back in by then is retried
const WATCH_MAX := 60 * 60 * 15 * 4   # ints in a watch log (a 15 min loop for 4 lanes): bigger is refused
const CATCHUP_LEFT := 6          # client: a rejoiner asks for its lane back once at most this many bundles wait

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
var session := 0                 # bumps whenever a session starts or ends (a stale deal can't land in a new one)
var _host_seen_ms := 0           # client: when the host last sent anything (a crash vs a clean quit)
var _host_left := false          # client: the host said goodbye (a clean leave, never a reconnect)
var _bye_sent := false           # the goodbye of this session already went out (say_goodbye())
const PEER_TIMEOUT := [32, 2500, 5000]     # ENet: a silent peer is dropped after 2.5-5 s (default ~10-30 s)
const HOST_SILENT_MS := 1500     # client: no word from the host for this long before the drop = connection lost
var desync_info := ""

# seat table (host: the truth; clients: a copy for the lobby UI)
var seat_peer: Array = [0, 0, 0, 0, 0, 0]     # peer id per seat (0 = free, 1 = host)
var seat_name: Array = ["", "", "", "", "", ""]
var seat_ready: Array = [false, false, false, false, false, false]
var seat_ping: Array = [0, 0, 0, 0, 0, 0]     # round trip in ms
# player profiles (lobby info, never a sim command): wardrobe outfit per seat (visual only),
# crew perk bits per seat (the host folds them into the "loadout" code, which is hashed), and
# the intel the host bought for this contract (visual only: every crew tablet shows it)
var seat_style: Array = [{}, {}, {}, {}, {}, {}]
var seat_perks: Array = [0, 0, 0, 0, 0, 0]
var crew_intel := 0
var my_style := {}
var my_perks := 0
var _profiles: Dictionary = {}          # host: peer id -> [style, perks]
var _pending: Dictionary = {}           # host: peer id -> name ("" until hello) waiting for a seat
var _ping_t := 0.0
var _rtt: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]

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
var _poll_ms := 0                # host: when poll() last ran (spots our own hitches)
var protocol := PROTOCOL         # tests: pretend to be another version
var stall_kick_ms := STALL_KICK_MS   # tests: shorter
var kicked: Array = []           # host: [peer id, reason] of every peer removed for abuse (log, tests)
var desync_seats: Array = []     # host: seats whose world hash didn't match ours this loop
var desync_log: Array = []       # host: every seat ever flagged out of sync this session (tests)
var dropped_msgs := 0            # host: client messages ignored as invalid (tests)
var _rate: Dictionary = {}       # host: peer id -> [window start ms, messages, commands]
var _mark_rate: Dictionary = {}  # host: peer id -> [window start ms, marks]
var transport := "enet"          # the peer in use: "enet" (direct IP), "eos" or "webrtc" (room code)
var _on_close := Callable()      # transport clean-up leave() runs (EOS: leave / close the lobby)

# reconnect + drop-in (protocol 13)
var rejoin_key := 0              # client: our seat's secret from the host (_welcome / _watch); 0 = none yet
var rejoin_cb := Callable()      # client: opens a new link to the same room and calls rejoin_with() (set by whoever joined)
var reconnecting := false        # client: the link dropped mid-session; trying to get back into our seat
var reconnect_until := 0         # client: ms when we give up
var reconnect_tries := 0
var _retry_at := 0               # client: ms of the next attempt
var _try_open := false           # client: an attempt is under way (its link is connecting)
var watching := false            # client: watching a running loop until the next loop seats us (drop-in)
var _await_resume := false       # client: rejoined mid-loop; our lane comes back at the tick the host picks
var _resume_asked := false
var hold_until: Array = [0, 0, 0, 0, 0, 0]    # ms per seat: > 0 while a dropped seat waits for its player (seat_peer -1)
var _seat_key: Array = [0, 0, 0, 0, 0, 0]     # host: each seat's rejoin key (only its own player ever gets it)
var _hello_key: Dictionary = {}  # host: peer id -> the rejoin key it said hello with
var _watchers: Array = []        # host: peer ids (no seat yet) streamed the running loop's bundles
var _loop_snap := PackedByteArray()   # host: game.snapshot() at this loop's start
var _loop_log: Array = []        # host: every bundle of this loop, by tick
var _resume_at: Dictionary = {}  # host: lane -> tick from which its rejoined player's inputs count again
var hash_log: Dictionary = {}    # tests (record_hashes): tick -> world hash of every HASH_EVERY tick simulated here
var record_hashes := false


## For logs and diagnostics only: the transport as the traffic actually goes. A room-code
## session whose links all go through the room server's relay (scripts/ws_relay_peer.gd) says
## "relay", a crew mixing direct and relayed links "webrtc+relay", else `transport`.
func link_kind() -> String:
	var n := relayed_count()
	if transport != "webrtc" or n == 0:
		return transport
	return "relay" if n >= multiplayer.get_peers().size() else "webrtc+relay"


func host(port := PORT) -> String:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		return "Couldn't host on port %d (%s). Is another copy already hosting?" % [port, error_string(err)]
	return host_with(peer)


## Hosts on a server peer that is already listening (any transport). [param on_close] runs
## once when the session ends (leave()), e.g. to close the room's lobby.
func host_with(peer: MultiplayerPeer, kind := "enet", on_close := Callable()) -> String:
	session += 1
	_bye_sent = false
	transport = kind
	_on_close = on_close
	_setup_auth()
	multiplayer.multiplayer_peer = peer
	if multiplayer is SceneMultiplayer:
		(multiplayer as SceneMultiplayer).server_relay = false     # star: clients only talk to the host
	is_host = true
	kicked.clear()
	_poll_ms = 0
	desync_log.clear()
	_rate.clear()
	local_idx = 0
	seat_peer = [1, 0, 0, 0, 0, 0]
	seat_name = [_name_or_default(0), "", "", "", "", ""]
	seat_ready = [true, false, false, false, false, false]
	seat_style = [my_style, {}, {}, {}, {}, {}]
	seat_perks = [my_perks, 0, 0, 0, 0, 0]
	crew_intel = 0
	hold_until = [0, 0, 0, 0, 0, 0]
	_seat_key = [0, 0, 0, 0, 0, 0]
	_hello_key.clear()
	_watchers.clear()
	_resume_at.clear()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	active = true
	joined.emit()
	return ""


func join(ip: String, port := PORT, key := 0) -> String:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		return "Couldn't connect to %s (%s)" % [ip, error_string(err)]
	_set_timeout(peer, 1)
	var e := join_with(peer, "enet", Callable(), key)
	rejoin_cb = _enet_rejoin.bind(ip, port)      # a dropped link reconnects to the same address
	return e


func _enet_rejoin(ip: String, port: int) -> void:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(ip, port) != OK:
		rejoin_failed()
		return
	rejoin_with(peer)


## ENet: notice a crashed / unplugged peer in seconds, not ENet's default ~10-30 s.
static func _set_timeout(peer: MultiplayerPeer, id: int) -> void:
	if peer is ENetMultiplayerPeer:
		var p: ENetPacketPeer = (peer as ENetMultiplayerPeer).get_peer(id)
		if p != null:
			p.set_timeout(PEER_TIMEOUT[0], PEER_TIMEOUT[1], PEER_TIMEOUT[2])


## Joins through a client peer that is already connecting to the host (any transport).
## [param key]: a rejoin key from an earlier seat in this room (a restarted game), or 0.
func join_with(peer: MultiplayerPeer, kind := "enet", on_close := Callable(), key := 0) -> String:
	session += 1
	_bye_sent = false
	_host_left = false
	rejoin_key = key
	reconnecting = false
	watching = false
	_await_resume = false
	_link(peer, kind, on_close)
	local_idx = 1
	return ""


func _link(peer: MultiplayerPeer, kind: String, on_close: Callable) -> void:
	_host_seen_ms = Time.get_ticks_msec()
	transport = kind
	_on_close = on_close
	_setup_auth()
	multiplayer.multiplayer_peer = peer
	is_host = false
	for pair in [[multiplayer.connected_to_server, _on_connected], [multiplayer.connection_failed, _on_connection_failed],
			[multiplayer.server_disconnected, _on_server_gone]]:
		if not pair[0].is_connected(pair[1]):
			pair[0].connect(pair[1])


# ---------------------------------------------------------------- reconnect (client)

## True while a dropped link can still try to get back into our seat.
func can_rejoin() -> bool:
	return rejoin_key != 0 and rejoin_cb.is_valid()


## The link to the host dropped without a goodbye: keep the game as it is (frozen: no bundles
## arrive) and keep trying to get back into the same seat until the host's hold runs out.
func _begin_reconnect() -> void:
	reconnecting = true
	reconnect_tries = 0
	reconnect_until = Time.get_ticks_msec() + HOLD_MS
	_retry_at = Time.get_ticks_msec() + 400
	_drop_link()
	game.push_feed_line("Connection lost. Reconnecting…", local_idx)
	reconnect_changed.emit()


## Closes the current link only (the session, the seat table and the game stay).
func _drop_link() -> void:
	_try_open = false
	for pair in [[multiplayer.connected_to_server, _on_connected], [multiplayer.connection_failed, _on_connection_failed],
			[multiplayer.server_disconnected, _on_server_gone]]:
		if pair[0].is_connected(pair[1]):
			pair[0].disconnect(pair[1])
	if multiplayer.multiplayer_peer and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if _on_close.is_valid():
		var cb := _on_close
		_on_close = Callable()
		cb.call()


## rejoin_cb's answer: a new client peer to the same room (any transport), still connecting.
func rejoin_with(peer: MultiplayerPeer, kind := "enet", on_close := Callable()) -> void:
	if not reconnecting:
		if on_close.is_valid():
			on_close.call()
		return
	_link(peer, kind, on_close)
	_set_timeout(peer, 1)
	_try_open = true
	_retry_at = Time.get_ticks_msec() + RETRY_MS * 3     # (a room-code link takes a few seconds to come up)


## rejoin_cb couldn't open a link this time (the room server didn't answer...): try again soon.
func rejoin_failed(_why := "") -> void:
	if reconnecting:
		_try_open = false
		_retry_at = Time.get_ticks_msec() + RETRY_MS


func _reconnect_step() -> void:
	var now := Time.get_ticks_msec()
	if now >= reconnect_until:
		give_up_reconnect("Lost connection to the host and couldn't get back in. Your progress is saved: join again from Play online.")
		return
	if now < _retry_at:
		return
	if _try_open:
		_drop_link()          # this attempt hung: start a fresh one
	reconnect_tries += 1
	_retry_at = now + RETRY_MS
	_try_open = true
	rejoin_cb.call()


## Stop reconnecting and end the session (the player chose Leave, or the hold ran out).
func give_up_reconnect(reason := "") -> void:
	if not reconnecting:
		return
	reconnecting = false
	reconnect_changed.emit()
	leave()
	left.emit(reason if reason != "" else "You left the crew.")


## Seconds left in the host's hold (the overlay's countdown).
func reconnect_left() -> int:
	return maxi(0, ceili((reconnect_until - Time.get_ticks_msec()) / 1000.0)) if reconnecting else 0


## Back in our seat (welcome or watch): the overlay goes away.
func _rejoined() -> void:
	if reconnecting:
		reconnecting = false
		_try_open = false
		game.push_feed_line("Reconnected. You're back in your seat.", local_idx)
		reconnect_changed.emit()


func leave() -> void:
	if active or multiplayer.multiplayer_peer is ENetMultiplayerPeer or _on_close.is_valid():
		session += 1
	say_goodbye()
	_bye_sent = false
	_host_left = false
	RejoinNote.clear()
	for pair in [[multiplayer.peer_connected, _on_peer_connected], [multiplayer.peer_disconnected, _on_peer_disconnected],
			[multiplayer.connected_to_server, _on_connected], [multiplayer.connection_failed, _on_connection_failed],
			[multiplayer.server_disconnected, _on_server_gone], [_sm().peer_authenticating, _on_authenticating],
			[_sm().peer_authentication_failed, _on_auth_failed]]:
		if pair[0].is_connected(pair[1]):
			pair[0].disconnect(pair[1])
	if multiplayer.multiplayer_peer and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if _on_close.is_valid():
		var cb := _on_close
		_on_close = Callable()
		cb.call()
	transport = "enet"
	active = false
	is_host = false
	reconnecting = false
	watching = false
	_await_resume = false
	_try_open = false
	rejoin_key = 0
	rejoin_cb = Callable()
	hold_until = [0, 0, 0, 0, 0, 0]
	_seat_key = [0, 0, 0, 0, 0, 0]
	_hello_key.clear()
	_watchers.clear()
	_resume_at.clear()
	_loop_log.clear()
	_loop_snap = PackedByteArray()
	go_counting = false
	_go_token += 1
	local_idx = 0
	desynced = false
	desync_info = ""
	seat_peer = [0, 0, 0, 0, 0, 0]
	seat_ready = [false, false, false, false, false, false]
	seat_style = [{}, {}, {}, {}, {}, {}]
	seat_perks = [0, 0, 0, 0, 0, 0]
	crew_intel = 0
	_profiles.clear()
	_pending.clear()
	_future.clear()
	_rate.clear()
	_mark_rate.clear()
	desync_seats.clear()


static func local_ips() -> Array:
	var out: Array = []
	for ip in IP.get_local_addresses():
		if ip.count(".") == 3 and not ip.begins_with("127.") and not ip.begins_with("169.254"):
			out.append(ip)
	return out


func _name_or_default(seat: int) -> String:
	var n := clean_name(my_name)
	return n if n != "" else ("Host" if seat == 0 else "Player " + Gfx.SEATS[seat])


## A player name safe to show anywhere: no control / invisible / direction-override
## characters, single spaces, at most MAX_NAME characters.
static func clean_name(s: String) -> String:
	var out := ""
	for ch in s.left(256):
		var c := ch.unicode_at(0)
		if c < 32 or (c >= 127 and c < 160) or (c >= 0x200B and c <= 0x200F) or (c >= 0x2028 and c <= 0x202E) \
				or (c >= 0x2060 and c <= 0x206F) or c == 0xFEFF or (c >= 0xFFF0 and c <= 0xFFFF) or (c >= 0xD800 and c <= 0xDFFF):
			continue
		out += ch
	return " ".join(out.split(" ", false)).left(MAX_NAME).strip_edges()


## The name a seat gets: cleaned, and never the same as another seat's or "Host" (a client
## can't pass itself off as someone else in the lobby or the feed).
func _seat_name_for(seat: int, wanted: String) -> String:
	var n := clean_name(wanted)
	if n == "":
		return "Player " + Gfx.SEATS[seat]
	var taken := n.to_lower() == "host" and seat != 0
	for s in MAX_SEATS:
		if s != seat and seat_peer[s] != 0 and String(seat_name[s]).to_lower() == n.to_lower():
			taken = true
	return "%s (%s)" % [n.left(MAX_NAME - 4), Gfx.SEATS[seat]] if taken else n


# ---------------------------------------------------------------- names (presentation only)

## The name a seat chose, or "" offline, for a free seat and for a seat without a chosen name
## (the host's placeholder "Host", a joiner's "Player B"). Presentation only: never read by
## the simulation, never hashed. `seat`: 0-3 or a seat letter ("B").
func name_of(seat) -> String:
	var s: int = Gfx.SEATS.find(seat) if seat is String else int(seat)
	if not active or s < 0 or s >= MAX_SEATS or int(seat_peer[s]) == 0:
		return ""
	var n := String(seat_name[s])
	if n == "" or n == "Host" or n == "Player " + Gfx.SEATS[s]:
		return ""
	return n


## How the UI calls a seat: its name online, else `fallback` ("Player B" if empty).
func seat_label(seat, fallback := "") -> String:
	var n := name_of(seat)
	if n != "":
		return n
	if fallback != "":
		return fallback
	var s: int = Gfx.SEATS.find(seat) if seat is String else int(seat)
	return "Player " + (Gfx.SEATS[s] if s >= 0 and s < MAX_SEATS else "?")


## The same from anywhere that holds the game (g.net may be missing in tools and tests).
static func label(g, seat, fallback := "") -> String:
	var n = g.get("net") if g != null else null
	if n != null:
		return n.seat_label(seat, fallback)
	if fallback != "":
		return fallback
	return "Player " + (String(seat) if seat is String else Gfx.SEATS[clampi(int(seat), 0, MAX_SEATS - 1)])


# ---------------------------------------------------------------- handshake + abuse limits

## Both sides use SceneMultiplayer authentication: no RPC is delivered (and the host sees no
## peer_connected) until the client sent the right magic + protocol and the host said OK.
func _setup_auth() -> void:
	var sm := _sm()
	sm.auth_callback = _on_auth
	sm.auth_timeout = AUTH_TIMEOUT
	if not sm.peer_authenticating.is_connected(_on_authenticating):
		sm.peer_authenticating.connect(_on_authenticating)
	if not sm.peer_authentication_failed.is_connected(_on_auth_failed):
		sm.peer_authentication_failed.connect(_on_auth_failed)


func _sm() -> SceneMultiplayer:
	return multiplayer as SceneMultiplayer


static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0"))


func _on_authenticating(id: int) -> void:
	if not is_host and id == 1:
		_sm().send_auth(1, ("%s|%d|%s" % [AUTH_MAGIC, protocol, version()]).to_utf8_buffer())


func _on_auth(id: int, data: PackedByteArray) -> void:
	var sm := _sm()
	if is_host:
		var parts := data.get_string_from_utf8().split("|") if data.size() <= 128 else PackedStringArray()
		if parts.size() >= 2 and parts[0] == AUTH_MAGIC and parts[1] == str(PROTOCOL):
			sm.send_auth(id, ("OK|" + version()).to_utf8_buffer())
			sm.complete_auth(id)
		else:
			# tell them why; never complete: the auth timeout drops the connection
			sm.send_auth(id, ("VERSION|%s|%d" % [version(), PROTOCOL]).to_utf8_buffer())
			kicked.append([id, "wrong version"])
	elif id == 1:
		var reply := data.get_string_from_utf8().left(64)
		if reply.begins_with("OK|"):
			sm.complete_auth(1)
		else:
			leave()
			failed.emit("The host runs a different version of Take It Back (%s, protocol %s; you have %s, protocol %d). Both copies must be the same version."
				% [clean_name(reply.get_slice("|", 1)), clean_name(reply.get_slice("|", 2)), version(), protocol])


func _on_auth_failed(id: int) -> void:
	if not is_host and id == 1 and not active:
		leave()
		failed.emit("The host didn't answer the handshake. Check that you both run the same version of Take It Back, then join again.")


## Host: counts a client's messages; over the limit the peer is kicked. True = drop this one.
func _flood(id: int, is_cmd := false) -> bool:
	var now := Time.get_ticks_msec()
	var r: Array = _rate.get(id, [now, 0, 0])
	if now - int(r[0]) >= 1000:
		r = [now, 0, 0]
	r[1] += 1
	if is_cmd:
		r[2] += 1
	_rate[id] = r
	if r[1] > RATE_LIMIT or r[2] > CMD_LIMIT:
		kick_peer(id, "Removed from the crew: too many messages.")
		return true
	return false


## Host: removes a peer (abuse, timeout). Its lane stands still from the next bundle on.
func kick_peer(id: int, reason: String) -> void:
	if not is_host or id <= 1 or multiplayer.multiplayer_peer == null:
		return
	for k in kicked:
		if k[0] == id and k[1] == reason:
			return
	kicked.append([id, reason])
	push_warning("kicked peer %d: %s" % [id, reason])
	var ks := seat_peer.find(id)
	if ks > 0:
		_seat_key[ks] = 0          # a kicked player's seat is not held for them
	if multiplayer.get_peers().has(id):
		_kick.rpc_id(id, reason)
		var ep := multiplayer.multiplayer_peer as ENetMultiplayerPeer
		if ep != null and ep.get_peer(id) != null:
			ep.get_peer(id).peer_disconnect_later()     # after the kick message goes out
		get_tree().create_timer(2.0).timeout.connect(func() -> void:
			if multiplayer.multiplayer_peer != null and multiplayer.get_peers().has(id):
				multiplayer.multiplayer_peer.disconnect_peer(id, true))
	_on_peer_disconnected(id)


## Seat letters that are taken, in seat order (e.g. ["A", "B", "D"]).
func occupied() -> Array:
	var out: Array = []
	for s in MAX_SEATS:
		if seat_peer[s] != 0:
			out.append(Gfx.SEATS[s])
	return out


## How many may be in the room now: a heist takes four, the lobby and the Rush six.
func seats_open() -> int:
	return HEIST_SEATS if game.state not in [game.State.LOBBY, game.State.TITLE] and game.level != null and not game.level.rush else MAX_SEATS


func seat_count() -> int:
	return occupied().size()


func all_ready() -> bool:
	for s in MAX_SEATS:
		if seat_peer[s] > 0 and not seat_ready[s]:     # (a held seat doesn't hold up the start)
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
	return clampi(ceili(worst / (1000.0 / 60.0)) + 2, DELAY, MAX_DELAY_RELAY if relayed_count() > 0 else MAX_DELAY)


## Room codes: is this seat's link to us going through the room server's relay
## (scripts/ws_relay_peer.gd)? Host: any joiner's; a joiner knows only its own (seat 0's link).
func seat_relayed(seat: int) -> bool:
	var p := multiplayer.multiplayer_peer
	if p == null or not p.has_method("is_relayed") or seat < 0 or seat >= MAX_SEATS or seat_peer[seat] == 0:
		return false
	if is_host:
		return seat > 0 and p.is_relayed(seat_peer[seat])
	return seat == 0 and p.is_relayed(1)


func relayed_count() -> int:
	var p := multiplayer.multiplayer_peer
	return p.relayed_count() if p != null and p.has_method("relayed_count") else 0


# ---------------------------------------------------------------- connection events

func _on_peer_connected(id: int) -> void:
	if not is_host:
		return
	_set_timeout(multiplayer.multiplayer_peer, id)
	# (a held seat may be this player coming back: their hello's key decides)
	if seat_count() + _pending.size() >= seats_open() and held_count() == 0:
		_kick.rpc_id(id, "The crew is full (%d players)." % seats_open())
		return
	_pending[id] = ""


## Seats waiting for their dropped player to reconnect.
func held_count() -> int:
	return seat_peer.count(-1)


func _on_peer_disconnected(id: int) -> void:
	_profiles.erase(id)
	_rate.erase(id)
	_hello_key.erase(id)
	_watchers.erase(id)
	if _pending.has(id):
		_pending.erase(id)
		return
	var s := seat_peer.find(id)
	if s <= 0:
		return
	var who := name_of(s)        # (before the seat is freed: a free seat has no name)
	var hold: bool = int(_seat_key[s]) != 0 and active
	seat_peer[s] = -1 if hold else 0
	seat_ready[s] = false
	_rtt[s] = 0.0
	seat_ping[s] = 0
	if hold:
		hold_until[s] = Time.get_ticks_msec() + HOLD_MS     # name, outfit and perks stay for their return
		game._rush_go()                                     # (the Rush: nobody waits for their card)
	else:
		_free_seat_info(s)
	_drop_lane(s)
	if hold:
		game.push_feed_line("%s lost connection. Waiting %d s for them." % [who if who != "" else "Player " + Gfx.SEATS[s],
			HOLD_MS / 1000], s)
	else:
		game.push_feed_line(("%s (%s) left the crew." % [who, Gfx.SEATS[s]]) if who != "" \
			else "Player %s left the crew." % Gfx.SEATS[s], s)
	_broadcast_seats()


func _free_seat_info(s: int) -> void:
	seat_peer[s] = 0
	seat_ready[s] = false
	seat_style[s] = {}
	seat_perks[s] = 0
	hold_until[s] = 0
	_seat_key[s] = 0


## Host: this seat's lane stands still on every PC from the next bundle on (mid-loop).
func _drop_lane(s: int) -> void:
	var lane := _lane_seat.find(s)
	if lane >= 0 and game.state == game.State.PLAYING and lanes > 0 and lane < _drop_at.size() and _drop_at[lane] < 0:
		_drop_at[lane] = _next_bundle      # from here on this seat stands still on every PC
		_resume_at.erase(lane)
		_try_bundle()


## Host, every frame: a held seat whose player didn't come back in time is freed.
func _expire_holds() -> void:
	var now := Time.get_ticks_msec()
	for s in range(1, MAX_SEATS):
		if seat_peer[s] == -1 and now >= int(hold_until[s]):
			var who := name_of(s)
			_free_seat_info(s)
			game.push_feed_line("%s didn't make it back. Their seat is free." % (who if who != "" else "Player " + Gfx.SEATS[s]), s)
			_broadcast_seats()


## "Pip lost connection · Waiting 27 s" for every held seat ("" if none). Everyone's HUD shows it.
func hold_banner() -> String:
	if not active:
		return ""
	var out := PackedStringArray()
	var now := Time.get_ticks_msec()
	for s in range(1, MAX_SEATS):
		if int(seat_peer[s]) == -1 and s != local_idx:
			var left_s := maxi(0, ceili((int(hold_until[s]) - now) / 1000.0))
			out.append("%s lost connection  ·  Waiting %d s" % [seat_label(s), left_s])
	return "   ".join(out)


func _on_connected() -> void:
	_hello.rpc_id(1, clean_name(my_name), rejoin_key)
	_profile.rpc_id(1, my_style, my_perks)


func _on_connection_failed() -> void:
	if reconnecting:
		rejoin_failed()       # this attempt couldn't reach the host: the next one comes in a moment
		_drop_link()
		return
	leave()
	if transport == "eos":
		failed.emit("Couldn't reach the room's host through Epic. Check your internet connection, or ask for a new code.")
	elif transport == "webrtc":
		failed.emit("Couldn't connect to the host. Check your internet connection, or ask for a new code.")
	else:
		failed.emit("Couldn't reach the host. Check the address, that the host is in their crew lobby, and that their firewall allows UDP port %d. Press F1 for help." % PORT)


func _on_server_gone() -> void:
	# a host that quits says goodbye at once; one that crashed or lost its connection goes
	# silent first (no pings, no inputs) and is only dropped by the ENet timeout
	var silent := Time.get_ticks_msec() - _host_seen_ms > HOST_SILENT_MS and not _host_left
	if reconnecting:
		rejoin_failed()
		_drop_link()
		return
	if active and silent and can_rejoin():
		_begin_reconnect()      # our Wi-Fi blinked (or the host's): try to get back into the seat
		return
	active = false
	left.emit("Lost connection to the host. Your progress is saved: join again from Play online." if silent \
		else "The host left the game. Host your own crew from Play online, or join another.")


@rpc("authority", "call_remote", "reliable")
func _kick(reason: String) -> void:
	leave()
	failed.emit(reason)


@rpc("any_peer", "call_remote", "reliable")
func _hello(name: String, key: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not is_host or _flood(id) or not _pending.has(id):
		return
	_pending[id] = clean_name(name)
	_hello_key[id] = key
	# coming back to a held seat (or one whose old link we haven't seen drop yet)
	var s := _seat_key.find(key) if key != 0 else -1
	if s > 0:
		var old := int(seat_peer[s])
		if old > 1 and old != id:
			_on_peer_disconnected(old)       # its old link is dead: hold the seat, then hand it back
			multiplayer.multiplayer_peer.disconnect_peer(old, true)
		if int(seat_peer[s]) == -1:
			_reclaim(id, s)
			return
	if seat_count() + _pending.size() > seats_open():
		_kick.rpc_id(id, "The crew is full (%d players)." % seats_open())
		_pending.erase(id)
		return
	if game.state == game.State.PLAYING:
		_start_watch(id)      # drop-in: watch this loop, take a seat at the next one


## Leaving on purpose (Leave crew, Exit game, the window's X): a client tells the host to free
## its seat at once (no 30 s hold); the host tells the crew it left (they see "The host left",
## never "Reconnecting..."). Sent once a session; leave() calls it, quit_game() calls it a
## moment before leave() so the packet can go out before the peer closes.
func say_goodbye() -> void:
	if _bye_sent or not active or reconnecting:
		return
	var mp := multiplayer.multiplayer_peer
	if mp == null or mp is OfflineMultiplayerPeer or mp.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	_bye_sent = true
	if is_host:
		if multiplayer.get_peers().size() > 0:
			_host_bye.rpc()
	else:
		_bye.rpc_id(1)
	mp.poll()


## Host -> clients: the host left on purpose. Handled a frame later (not inside the peer's poll).
@rpc("authority", "call_remote", "reliable")
func _host_bye() -> void:
	if is_host or not active:
		return
	_host_left = true
	_host_gone.call_deferred(session)


func _host_gone(s: int) -> void:
	if s == session and active and _host_left:
		_on_server_gone()


## Client -> host: leaving on purpose (Leave crew, quit): no seat hold, no reconnect.
@rpc("any_peer", "call_remote", "reliable")
func _bye() -> void:
	var id := multiplayer.get_remote_sender_id()
	var s := seat_peer.find(id)
	if is_host and s > 0:
		_seat_key[s] = 0


## Host: a dropped player is back with their key. Between loops poll() seats them with a
## welcome; mid-loop they get the loop so far, catch up and take their lane back (_caught_up).
func _reclaim(id: int, s: int) -> void:
	_pending.erase(id)
	seat_peer[s] = id
	hold_until[s] = 0
	seat_ready[s] = false
	var pr: Array = _profiles.get(id, [seat_style[s], seat_perks[s]])
	seat_style[s] = pr[0]
	seat_perks[s] = pr[1]
	var who := name_of(s)
	game.push_feed_line("%s is back." % (who if who != "" else "Player " + Gfx.SEATS[s]), s)
	if game.state == game.State.PLAYING and lanes > 0 and not _loop_snap.is_empty():
		_watch.rpc_id(id, _loop_snap, epoch, delay, _pack_log(), s, _seat_key[s])
	else:
		_welcome.rpc_id(id, s, game.snapshot(), epoch, _seat_key[s])
	_broadcast_seats()


## Host: streams the running loop to a newcomer (from its start: the snapshot + every bundle).
func _start_watch(id: int) -> void:
	if _loop_snap.is_empty() or lanes == 0 or _watchers.has(id):
		return
	_watchers.append(id)
	_watch.rpc_id(id, _loop_snap, epoch, delay, _pack_log(), -1, 0)
	_seats.rpc_id(id, _seat_info())      # the crew's names (the watching card, name tags, the feed)


## This loop's bundles so far, flat (lanes ints a tick) and compressed.
func _pack_log() -> PackedByteArray:
	var flat := PackedInt32Array()
	for b in _loop_log:
		flat.append_array(b)
	var raw := flat.to_byte_array()
	var out := PackedByteArray()
	out.resize(4)
	out.encode_u32(0, raw.size())
	return out + raw.compress(FileAccess.COMPRESSION_ZSTD)


## The other side of _pack_log, checked (null if malformed).
static func unpack_log(bytes: PackedByteArray, n_lanes: int) -> Variant:
	if bytes.size() < 4 or n_lanes < 1 or n_lanes > MAX_SEATS:
		return null
	var n := bytes.decode_u32(0)
	if n % (4 * n_lanes) != 0 or n > WATCH_MAX * 4:
		return null
	if n == 0:
		return PackedInt32Array()
	var raw := bytes.slice(4).decompress(n, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != n:
		return null
	return raw.to_int32_array()


## Client: the running loop from its start (drop-in: seat -1, watch until the next loop; a
## rejoin: our own seat, our lane comes back once we've caught up).
@rpc("authority", "call_remote", "reliable")
func _watch(snap: PackedByteArray, ep: int, d: int, log_z: PackedByteArray, seat: int, key: int) -> void:
	_host_seen_ms = Time.get_ticks_msec()
	var sd = game.parse_snapshot(snap)
	if sd == null or seat >= MAX_SEATS or seat == 0:
		return
	var flat = unpack_log(log_z, (sd["players"] as Array).size())
	if flat == null:
		return
	game.apply_snapshot(snap)
	active = true
	if seat > 0:
		local_idx = seat
		rejoin_key = key
	else:
		local_idx = Gfx.SEATS.find(String(game.players[0]))     # follow a crewmate (the host first)
	epoch = ep - 1
	game.start_turn(d)              # begin_loop: epoch = ep, our lanes
	game.freeze_ticks = 0           # (the crew is past the "GO!": catch up straight away)
	watching = seat < 0
	_await_resume = seat > 0
	_resume_asked = false
	var n := lanes
	for t in (flat as PackedInt32Array).size() / n:
		_bundles[t] = (flat as PackedInt32Array).slice(t * n, t * n + n)
	last_bundle_ms = Time.get_ticks_msec()
	_rejoined()
	if seat < 0:
		game.push_feed_line("Watching the crew. You join at the next loop.", local_idx)
	joined.emit()


## Client (a rejoiner): caught up with the live loop, ready to take our lane back.
@rpc("any_peer", "call_remote", "reliable")
func _caught_up(ep: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not is_host or _flood(id, true):
		return
	var s := seat_peer.find(id)
	var lane := _lane_seat.find(s) if s > 0 else -1
	if ep != epoch or lane < 0 or game.state != game.State.PLAYING or lane >= _drop_at.size() or _drop_at[lane] < 0:
		return
	var r := _next_bundle + maxi(delay, 6) + 6     # a moment ahead: their first input is on its way by then
	_resume_at[lane] = r
	_resume.rpc_id(id, epoch, r)


## Client: our inputs count again from tick r (bundles before it keep us standing still).
@rpc("authority", "call_remote", "reliable")
func _resume(ep: int, r: int) -> void:
	_host_seen_ms = Time.get_ticks_msec()
	if ep != epoch or not _await_resume or r < 0:
		return
	_await_resume = false
	_next_local = r


## Host, every physics frame. Seats waiting players and syncs the crew, but only
## between loops (never mid-loop), when every command so far has been applied here.
func poll() -> void:
	if reconnecting:
		_reconnect_step()
		return
	if not active or not is_host:
		return
	_expire_holds()
	# Our own hitch (a level load, a dragged window, a starved CPU) is nobody's stall: the
	# clients' inputs are sitting unread in the socket, and the physics steps that catch up
	# run before the network is polled again. Without this, a long enough host hitch kicked
	# every client whose input for the next tick hadn't been read yet.
	var now := Time.get_ticks_msec()
	if _poll_ms > 0 and now - _poll_ms > HITCH_MS:
		last_bundle_ms += now - _poll_ms
	_poll_ms = now
	# a seat that stops sending input freezes everyone (lockstep): drop it after a while
	if game.state == game.State.PLAYING and lanes > 0 and Time.get_ticks_msec() - last_bundle_ms > stall_kick_ms:
		for letter in waiting_for():
			var st := Gfx.SEATS.find(letter)
			if st > 0 and seat_peer[st] > 1:
				kick_peer(seat_peer[st], "Removed from the crew: no input for %d s." % (stall_kick_ms / 1000))
		last_bundle_ms = Time.get_ticks_msec()
	_ping_t -= get_physics_process_delta_time()
	if _ping_t <= 0.0:
		_ping_t = PING_EVERY
		for s in range(1, MAX_SEATS):
			if seat_peer[s] > 1:
				_ping.rpc_id(seat_peer[s], Time.get_ticks_msec())
	if game.state == game.State.PLAYING:
		# someone who arrived during the briefing's "Starting in 3…" waited it out unseated (a
		# new seat would have stopped the crew's countdown): they watch this loop, seated at the next
		for id in _pending.keys():
			if _hello_key.has(id) and not _watchers.has(id):
				_start_watch(id)
		return
	if not game.deferred_cmds.is_empty():
		return
	if go_counting:
		return      # (seated after the countdown: the crew's start isn't cancelled by a joiner)
	for id in _pending.keys():
		if not _hello_key.has(id):
			continue          # (its hello says whether it is a dropped player coming back)
		var s := seat_peer.find(0)
		if s < 0 or seat_count() >= seats_open():
			_kick.rpc_id(id, "The crew is full (%d players)." % seats_open())
			_pending.erase(id)
			continue
		seat_peer[s] = id
		seat_name[s] = _seat_name_for(s, _pending[id])
		seat_ready[s] = false
		var pr: Array = _profiles.get(id, [{}, 0])
		seat_style[s] = pr[0]
		seat_perks[s] = pr[1]
		_pending.erase(id)
		_watchers.erase(id)
		_seat_key[s] = new_key()
		_welcome.rpc_id(id, s, game.snapshot(), epoch, _seat_key[s])
		var nm := name_of(s)
		game.push_feed_line(("%s joined as Player %s." % [nm, Gfx.SEATS[s]]) if nm != "" \
			else "Player %s joined." % Gfx.SEATS[s], s)
	if game.players != occupied():
		var mask := 0
		for s in MAX_SEATS:
			if seat_peer[s] != 0:
				mask |= 1 << s
		_broadcast_seats()
		request("seats", mask)


## A rejoin key: random, never 0, only ever sent to the seat's own player.
static func new_key() -> int:
	var k := 0
	while k == 0:
		k = (randi() << 31) ^ randi()
	return k


@rpc("authority", "call_remote", "reliable")
func _welcome(seat: int, snap: PackedByteArray, ep: int, key: int) -> void:
	if seat < 1 or seat >= MAX_SEATS or game.parse_snapshot(snap) == null:
		leave()
		failed.emit("The host sent a broken game state. Join again; if it keeps happening, both restart the game.")
		return
	local_idx = seat
	epoch = ep
	active = true
	watching = false
	_await_resume = false
	rejoin_key = key
	game.apply_snapshot(snap)
	_rejoined()
	joined.emit()


@rpc("authority", "call_remote", "unreliable")
func _ping(ms: int) -> void:
	_host_seen_ms = Time.get_ticks_msec()
	_pong.rpc_id(1, ms)


@rpc("any_peer", "call_remote", "unreliable")
func _pong(ms: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	var s := seat_peer.find(id)
	if is_host and not _flood(id) and s > 0:
		var rtt := clampf(float(Time.get_ticks_msec() - ms), 0.0, 2000.0)   # a forged stamp can't go negative / huge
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
	var id := multiplayer.get_remote_sender_id()
	var s := seat_peer.find(id)
	if is_host and not _flood(id, true) and s > 0:
		seat_ready[s] = r
		_broadcast_seats()


## Our wardrobe outfit + perk bits, for the lobby info (offline: just remembered).
func set_profile(style: Dictionary, perks: int) -> void:
	my_style = Cosmetics.sanitize(style)
	my_perks = perks & 127     # (bits 4-6: the rank 10-30 perks)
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
	var id := multiplayer.get_remote_sender_id()
	if not is_host or _flood(id, true):
		return
	var pr := [Cosmetics.sanitize(style), perks & 127]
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
	var info := _seat_info()
	for s in range(1, MAX_SEATS):
		if seat_peer[s] > 1:
			_seats.rpc_id(seat_peer[s], info)
	for id in _watchers:
		if seat_peer.find(id) < 0 and id in multiplayer.get_peers():
			_seats.rpc_id(id, info)      # (a drop-in watcher sees the crew's names too)
	seats_changed.emit()


## The seat table as the crew gets it (_seats).
func _seat_info() -> Dictionary:
	var hold: Array = [0, 0, 0, 0, 0, 0]
	var now := Time.get_ticks_msec()
	for s in MAX_SEATS:
		if int(seat_peer[s]) == -1:
			hold[s] = maxi(0, int(hold_until[s]) - now)
	return {"peer": seat_peer, "name": seat_name, "ready": seat_ready, "ping": seat_ping,
		"style": seat_style, "perks": seat_perks, "intel": crew_intel, "hold": hold}


@rpc("authority", "call_remote", "reliable")
func _seats(info: Dictionary) -> void:
	for k in ["peer", "name", "ready", "ping"]:
		if not (info.get(k) is Array) or info[k].size() != MAX_SEATS:
			return
	for i in MAX_SEATS:
		seat_peer[i] = int(info["peer"][i]) if typeof(info["peer"][i]) == TYPE_INT else 0
		seat_name[i] = clean_name(str(info["name"][i]))
		seat_ready[i] = info["ready"][i] is bool and info["ready"][i]
		seat_ping[i] = clampi(int(info["ping"][i]) if typeof(info["ping"][i]) == TYPE_INT else 0, 0, 9999)
	var st = info.get("style", [])
	if st is Array and st.size() == MAX_SEATS:
		for i in MAX_SEATS:
			seat_style[i] = Cosmetics.sanitize(st[i])
	var pk = info.get("perks", [])
	if pk is Array and pk.size() == MAX_SEATS:
		for i in MAX_SEATS:
			seat_perks[i] = (int(pk[i]) if typeof(pk[i]) == TYPE_INT else 0) & 127     # (all 7 crew perk bits: set_profile, progression.gd)
	var it = info.get("intel", 0)
	crew_intel = int(it) & 255 if typeof(it) == TYPE_INT else 0
	var hd = info.get("hold", [])
	for i in MAX_SEATS:
		var ms: int = clampi(int(hd[i]), 0, HOLD_MS) if hd is Array and hd.size() == MAX_SEATS and typeof(hd[i]) == TYPE_INT else 0
		hold_until[i] = Time.get_ticks_msec() + ms if int(seat_peer[i]) == -1 else 0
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
	if active and not is_host and (reconnecting or watching):
		return            # no link (or no seat yet): nothing to ask the host
	if not active:
		game.run_cmd(cmd, arg)
	elif is_host:
		_issue(cmd, arg, epoch, after_loop)
	else:
		_request.rpc_id(1, cmd, arg, epoch, after_loop)


@rpc("any_peer", "call_remote", "reliable")
func _request(cmd: String, arg: int, ep: int, after_loop: bool) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not is_host or _flood(id, true) or seat_peer.find(id) <= 0:
		return
	# clients may start / undo / restart / switch heists and edit echoes; the crew loadout
	# (gear, Heat, payout multiplier) and the seats are the host's alone
	if not cmd in CLIENT_CMDS:
		dropped_msgs += 1
		return
	if cmd == "level":
		# the host deals: a client may ask for a difficulty or a restart, never pick the seed
		# (or a job above the crew's rank). See docs/SECURITY.md, docs/LEVELGEN.md.
		if game.host_level_arg(arg, false) < 0:
			dropped_msgs += 1
			return
		game.host_level(arg, func(a: int) -> void: _issue("level", a, epoch, game.state != game.State.PLAYING))
		return
	if cmd == "pick":
		arg = (arg & ~7) | seat_peer.find(id)      # the Rush: a card for your own seat only
	elif cmd == "start" and game.level.rush and not game.rush_all_picked():
		return                                   # (someone is still choosing)
	_issue(cmd, arg, ep, after_loop)


func _issue(cmd: String, arg: int, ep: int, after_loop: bool) -> void:
	if cmd == "level" and (arg & 255) != Rush.JOB and seat_count() > HEIST_SEATS:
		var why := "Heists take %d players. With %d, choose The Rush." % [HEIST_SEATS, seat_count()]
		game.lobby_msg = why
		game.push_feed_line(why)
		return
	if cmd == "start" and _go_counts():
		# a briefing's start (anyone's Enter): the crew sees "Starting in 3…" first, so nobody is
		# thrown into the loop mid-read. Nobody can skip it; more starts meanwhile do nothing.
		# (Presentation only: the "start" that follows is the same command, the sim unchanged.)
		if go_counting:
			return
		go_counting = true
		_go_token += 1
		var tok := _go_token
		_send("count", ceili(GO_COUNT), ep, after_loop)
		get_tree().create_timer(GO_COUNT).timeout.connect(func() -> void:
			if go_counting and tok == _go_token:
				go_counting = false
				if active and is_host and game.state == game.State.BRIEFING:
					_send("start", pick_delay(), epoch, true))
		return
	if go_counting and cmd in ["undo", "level", "briefing", "seats", "mode", "replay"]:
		go_counting = false          # the briefing changed under the countdown: it stops (Enter again)
		_go_token += 1
	if cmd == "start":
		arg = pick_delay()
	_send(cmd, arg, ep, after_loop)


## The host's briefing start waits out the crew's countdown (not in tests and bots, nor when
## the loop choice's own 3 s countdown is up, loop_choice.gd).
const GO_COUNT := 3.0
var go_counting := false           # host: the countdown before "start" is running
var _go_token := 0


func _go_counts() -> bool:
	if not active or not is_host or game.state != game.State.BRIEFING or game.test_mode or game.bot_driven:
		return false
	return not (game.get("loop_choice") != null and game.loop_choice.is_open())


func _send(cmd: String, arg: int, ep: int, after_loop: bool) -> void:
	for id in _members():
		_cmd.rpc_id(id, cmd, arg, ep, after_loop)
	_cmd(cmd, arg, ep, after_loop)


@rpc("authority", "call_remote", "reliable")
func _cmd(cmd: String, arg: int, ep: int, after_loop: bool) -> void:
	_host_seen_ms = Time.get_ticks_msec()
	if (after_loop and ep == epoch and game.state == game.State.PLAYING) or not game.deferred_cmds.is_empty():
		game.deferred_cmds.append([cmd, arg])
	else:
		game.run_cmd(cmd, arg)


# ---------------------------------------------------------------- lockstep inputs

## Called by the game whenever a loop starts (on every PC, via a command).
func begin_loop(d := 0) -> void:
	epoch += 1
	delay = clampi(d, DELAY, MAX_DELAY_RELAY) if d > 0 else DELAY
	lanes = game.players.size()
	_lane_seat.clear()
	for p in game.players:
		_lane_seat.append(Gfx.SEATS.find(p))
	_local_lane = maxi(_lane_seat.find(local_idx), 0)
	_bundles.clear()
	_hashes.clear()
	desync_seats.clear()
	desynced = false              # a fresh loop starts from the same state everywhere: check again
	desync_info = ""
	_ins.clear()
	_drop_at.clear()
	_last_in.clear()
	var still := PackedInt32Array()
	still.resize(lanes)
	still.fill(Actor.NEUTRAL)
	for t in delay:
		_bundles[t] = still.duplicate()
	_resume_at.clear()
	_await_resume = false
	for i in lanes:
		_ins.append({})
		_last_in.append(Actor.NEUTRAL)
		_drop_at.append(-1 if seat_peer[_lane_seat[i]] > 0 else delay)     # (a held seat stands still until its player is back)
	_next_local = delay
	_next_bundle = delay
	last_bundle_ms = Time.get_ticks_msec()
	if is_host:
		_loop_log.clear()
		for t in delay:
			_loop_log.append(still)
		_loop_snap = game.snapshot()     # (taken before the first tick: what a newcomer starts this loop from)
		_watchers.clear()
		for id in _pending:
			if _hello_key.has(id):
				_start_watch(id)
	var early := _future.filter(func(m): return m[0] == epoch)
	_future.clear()
	for m in early:
		if m[1] == "down":
			if (m[3] as PackedInt32Array).size() == lanes:
				_bundles[m[2]] = m[3]
		else:
			_store_up(m[2], m[3], m[4])
	if is_host:
		_try_bundle()


## Schedule this PC's input for a future tick, unless we're too far ahead.
func push_local(sim_tick: int, f: int) -> void:
	if reconnecting or watching:
		return
	if _await_resume:
		if not _resume_asked and _bundles.size() <= CATCHUP_LEFT:
			_resume_asked = true          # caught up: ask for our lane back
			_caught_up.rpc_id(1, epoch)
		return
	if _next_local - sim_tick > delay + 8:
		return
	if is_host:
		_store_up(local_idx, _next_local, f)
	else:
		_up.rpc_id(1, epoch, _next_local, f)
	_next_local += 1


@rpc("any_peer", "call_remote", "reliable")
func _up(ep: int, t: int, f: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not is_host or _flood(id):
		return
	var s := seat_peer.find(id)      # the seat comes from the sender, never from the message
	if s <= 0:
		return
	if ep == epoch + 1:
		if _future.size() < FUTURE_CAP and t >= 0 and t < AHEAD_WINDOW:
			_future.append([ep, "up", s, t, f])
	elif ep == epoch:
		_store_up(s, t, f)


func _store_up(seat: int, t: int, f: int) -> void:
	var lane := _lane_seat.find(seat)
	# past ticks, far-future ticks and a second input for the same tick are dropped (first wins)
	if lane < 0 or t < _next_bundle or t > _next_bundle + AHEAD_WINDOW or _ins[lane].has(t) or _lane_gone(lane, t):
		dropped_msgs += 1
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
			if not _ins[i].has(t) and not _lane_gone(i, t):
				return      # still waiting for this seat
		var b := PackedInt32Array()
		b.resize(lanes)
		for i in lanes:
			if _lane_gone(i, t):
				b[i] = (_last_in[i] & 1023) | Actor.NEUTRAL | Actor.GONE
			else:
				b[i] = _ins[i][t]
				_last_in[i] = b[i]
				if _resume_at.has(i):          # its rejoined player is back in: an ordinary lane again
					_resume_at.erase(i)
					_drop_at[i] = -1
			_ins[i].erase(t)
		_bundles[t] = b
		_loop_log.append(b)
		for id in _members():
			_down.rpc_id(id, epoch, t, b)
		for id in _watchers:
			_down.rpc_id(id, epoch, t, b)
		_next_bundle += 1
		last_bundle_ms = Time.get_ticks_msec()


@rpc("authority", "call_remote", "reliable")
func _down(ep: int, t: int, b: PackedInt32Array) -> void:
	_host_seen_ms = Time.get_ticks_msec()
	if ep == epoch:
		if b.size() != lanes:
			return           # malformed: never index past the lanes
		_bundles[t] = b
		last_bundle_ms = Time.get_ticks_msec()
	elif ep == epoch + 1 and _future.size() < FUTURE_CAP:
		_future.append([ep, "down", t, b])


## Host: does this lane stand still (GONE) at tick t? Dropped from _drop_at on, unless its
## player rejoined and takes it back from _resume_at.
func _lane_gone(lane: int, t: int) -> bool:
	if _drop_at[lane] < 0 or t < _drop_at[lane]:
		return false
	return not (_resume_at.has(lane) and t >= int(_resume_at[lane]))


## Bundles that arrived but aren't simulated yet (a newcomer catching up has many).
func backlog() -> int:
	return _bundles.size()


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
		if not _lane_gone(i, _next_bundle) and not _ins[i].has(_next_bundle):
			out.append(Gfx.SEATS[_lane_seat[i]])
	return out


# ---------------------------------------------------------------- desync check

## Every second, compare a checksum of the world across all PCs (at the host).
func check(t: int, h: int) -> void:
	if t % HASH_EVERY != 0:
		return
	if record_hashes:
		hash_log["%d:%d" % [game.loop_no, t]] = h
	if not active or reconnecting or watching:
		return
	if is_host:
		_add_hash(0, t, h)
	else:
		_hash_up.rpc_id(1, epoch, t, h)


@rpc("any_peer", "call_remote", "reliable")
func _hash_up(ep: int, t: int, h: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not is_host or _flood(id):
		return
	var s := seat_peer.find(id)
	if s > 0 and ep == epoch and t > 0 and t % HASH_EVERY == 0 and t <= _next_bundle + HASH_EVERY \
			and t > game.tick - HASH_EVERY * HASH_KEEP:
		_add_hash(s, t, h)
	else:
		dropped_msgs += 1


## Host: the host's simulation is the reference. A seat whose hash differs is out of sync
## (or lying): only that seat is told, so a forged hash can't flag the rest of the crew.
func _add_hash(seat: int, t: int, h: int) -> void:
	if not _hashes.has(t):
		_hashes[t] = {}
	if _hashes[t].has(seat):
		return            # one hash per seat per check (a replay can't overwrite it)
	_hashes[t][seat] = h
	for old in _hashes.keys():
		if old < t - HASH_EVERY * HASH_KEEP:
			_hashes.erase(old)
	if not _hashes[t].has(0):
		return
	for s in _hashes[t]:
		if _hashes[t][s] != _hashes[t][0] and not desync_seats.has(s):
			desync_seats.append(s)
			desync_log.append(s)
			var info := "seat %s at tick %d" % [Gfx.SEATS[s], t]
			desync_info = info
			push_warning("DESYNC: " + info)
			game.push_feed_line("%s is out of sync (tick %d)." % [seat_label(s, "Seat " + Gfx.SEATS[s]), t], s)
			if seat_peer[s] > 1:
				_desync.rpc_id(seat_peer[s], info)


@rpc("authority", "call_remote", "reliable")
func _desync(info: String) -> void:
	if desynced:
		return
	desynced = true
	desync_info = info
	push_warning("DESYNC: " + info)
	game._push_feed("Out of sync with the host (%s)." % info)


## A line the HUD keeps up while this loop is out of sync ("" if all is well). The client may
## restart the loop itself (Esc menu: "briefing" is a client command) or wait for the host.
func desync_banner() -> String:
	if not active:
		return ""
	if desynced:
		return "Out of sync with the host. Restart the loop (Esc menu) or wait for the host to restart it."
	if is_host and not desync_seats.is_empty():
		var named := false
		for st in desync_seats:
			named = named or name_of(st) != ""
		var who := PackedStringArray()
		for st in desync_seats:
			who.append(seat_label(st) if named else Gfx.SEATS[st])
		return "%s%s %s out of sync. Restart the loop (Esc menu)." % ["" if named else "Player ", ", ".join(who),
			"are" if named and who.size() > 1 else "is"]
	return ""


# ---------------------------------------------------------------- crew marks (presentation only)

## An aimed ping or an echo note for the rest of the crew (scripts/ping.gd, scripts/echo_marks.gd).
## Never part of the lockstep: no tick, no hash, nothing the simulation reads. `m` is a short
## list of ints ([kind, x, y, ...]); the host relays it to everyone else, tagged with our seat.
func send_mark(m: Array) -> void:
	if not active or not valid_mark(m) or reconnecting or watching:
		return
	if is_host:
		_relay_mark(local_idx, m, 0)
	else:
		_mark_up.rpc_id(1, m)


## A crew mark is a list of 2..MARK_MAX plain ints in a sane range (anything else is dropped).
static func valid_mark(m) -> bool:
	if not (m is Array) or m.size() < 2 or m.size() > MARK_MAX:
		return false
	for v in m:
		if typeof(v) != TYPE_INT or absi(v) > 1000000:
			return false
	return true


@rpc("any_peer", "call_remote", "reliable")
func _mark_up(m: Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not is_host or _flood(id):
		return
	var s := seat_peer.find(id)
	if s <= 0 or not valid_mark(m):
		dropped_msgs += 1
		return
	var now := Time.get_ticks_msec()
	var r: Array = _mark_rate.get(id, [now, 0])
	if now - int(r[0]) >= 1000:
		r = [now, 0]
	r[1] += 1
	_mark_rate[id] = r
	if r[1] > MARK_RATE:
		return       # a spammed ping key: the extra marks are dropped (no kick, it's only a marker)
	_relay_mark(s, m, id)


## Host: shows a mark from `seat` here (unless it is our own) and passes it on to every other client.
func _relay_mark(seat: int, m: Array, from_id: int) -> void:
	for id in _members():
		if id != from_id:
			_mark_down.rpc_id(id, seat, m)
	if seat != local_idx:
		crew_mark.emit(seat, m)


@rpc("authority", "call_remote", "reliable")
func _mark_down(seat: int, m: Array) -> void:
	if seat < 0 or seat >= MAX_SEATS or seat == local_idx or not valid_mark(m):
		return
	crew_mark.emit(seat, m)
