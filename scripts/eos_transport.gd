extends Node
## Room-code online play over Epic Online Services (docs/EOS_PLAN.md). Loaded with load()
## only when RoomCode.available() (the EOSG plugin is in the build and credentials exist),
## so nothing in a build without them refers to the plugin's classes.
##
## - Login: EOS Connect with a Device ID (anonymous; players need no Epic account).
## - Host: an EOS lobby (max 4 members) whose "code" attribute is the room code; the host's
##   ProductUserId is the lobby owner and the "host" attribute. Then an EOSGMultiplayerPeer
##   server on the P2P socket, handed to Net.host_with(): NAT traversal + Epic relays.
## - Join: search lobbies by code, join it, then an EOSGMultiplayerPeer client to the owner.
## Net does the rest (version handshake, flood limits, lockstep) exactly as on ENet.
##
## The plugin's high-level nodes (HPlatform, HAuth, HLobbies, EOSGRuntime) are created
## under /root on first use instead of being project autoloads, so the game's start-up and
## the headless tests don't load EOS at all.

signal status(text: String)       # progress for the UI: "Connecting to Epic…", ...

const SOCKET := "EchoLoopP2P"
const BUCKET := "echoloop"
const NODES := [["EOSGRuntime", "res://addons/epic-online-services-godot/runtime.gd"],
	["HPlatform", "res://addons/epic-online-services-godot/heos/hplatform.gd"],
	["HAuth", "res://addons/epic-online-services-godot/heos/hauth.gd"],
	["HLobbies", "res://addons/epic-online-services-godot/heos/hlobbies.gd"]]

var lobby: HLobby = null          # the room we're in
var code := ""                    # its code (host and client)
var _busy := false


func _node(n: String) -> Node:
	return get_tree().root.get_node_or_null(n)


## Starts EOS and logs in (once per run). "" = ready, else a message for the player.
func ensure_ready(display_name: String) -> String:
	var root := get_tree().root
	for pair in NODES:
		if root.get_node_or_null(pair[0]) == null:
			var n: Node = load(pair[1]).new()
			n.name = pair[0]
			root.add_child(n)
	var plat := _node("HPlatform")
	var auth := _node("HAuth")
	if not plat.is_ready():
		status.emit("Connecting to Epic…")
		var c := RoomCode.credentials()
		var cr := HCredentials.new()
		cr.product_name = "Echo Loop"
		cr.product_version = Net.version()
		cr.product_id = c["product_id"]
		cr.sandbox_id = c["sandbox_id"]
		cr.deployment_id = c["deployment_id"]
		cr.client_id = c["client_id"]
		cr.client_secret = c["client_secret"]
		plat.flags = EOS.Platform.PlatformFlags.DisableOverlay   # no Epic overlay: works the same on MS Store / Steam
		plat.task_network_timeout_seconds = 15.0
		if not await plat.setup_eos_async(cr):
			return _explain(plat.last_result, "start Epic Online Services")
	if not auth.is_logged_in():
		status.emit("Signing in…")
		auth.auto_fetch_external_account = false
		var dev := _devauth()
		if dev.size() == 2:
			# testing two copies on one PC: they'd share the device id (one player), so each signs
			# in through the EOS SDK's Dev Auth Tool instead (docs/EOS_PLAN.md)
			if not await auth.login_devtool_async(dev[0], dev[1]):
				return _explain(auth.last_result, "sign in through the Dev Auth Tool")
		else:
			if "--eos-new-device" in OS.get_cmdline_user_args():
				# testing two copies on one PC without a second Epic account: this copy drops the
				# PC's device id (the host, already signed in, keeps its session) and signs in as a
				# fresh anonymous player with its own Product User ID (tests/eos_smoke.ps1)
				await auth.delete_device_id_async()
			var n := Net.clean_name(display_name)
			if not await auth.login_anonymous_async(n if n != "" else "Player"):
				return _explain(auth.last_result, "sign in to Epic")
	return ""


## "--eos-devauth=localhost:4545/Player2" (after "--") -> ["localhost:4545", "Player2"], else [].
static func _devauth() -> Array:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--eos-devauth=") and a.contains("/"):
			var v := a.trim_prefix("--eos-devauth=")
			return [v.get_slice("/", 0), v.get_slice("/", 1)]
	return []


## Creates a room. Returns {"err": String, "code": String, "peer": MultiplayerPeer}.
func host_room(display_name: String) -> Dictionary:
	if _busy:
		return {"err": "Still working on the last request…"}
	_busy = true
	var out := await _host_room(display_name)
	_busy = false
	return out


func _host_room(display_name: String) -> Dictionary:
	var err := await ensure_ready(display_name)
	if err != "":
		return {"err": err}
	status.emit("Opening a room…")
	var lobbies := _node("HLobbies")
	var auth := _node("HAuth")
	for attempt in 3:
		var c := RoomCode.generate()
		var clash: Array = await lobbies.search_by_attribute_async({"code": c})
		if not clash.is_empty():
			continue                                  # someone already has it: roll again
		var l: HLobby = await lobbies.create_lobby_async({
			"bucket_id": BUCKET, "max_players": Net.MAX_SEATS,
			"permission_level": EOS.Lobby.LobbyPermissionLevel.PublicAdvertised,
			"presence_enabled": false, "allow_invites": false, "allow_host_migration": false,
			"attributes": {"code": c, "host": auth.product_user_id, "proto": Net.PROTOCOL, "ver": Net.version(), "pub": 0, "open": 1}})
		if l == null:
			return {"err": _explain(lobbies.last_result, "open a room")}
		var peer := EOSGMultiplayerPeer.new()
		var perr: int = peer.create_server(SOCKET)
		if perr != OK:
			await l.destroy_async()
			return {"err": "Couldn't start the online connection (%s)." % error_string(perr)}
		lobby = l
		code = c
		return {"err": "", "code": c, "peer": peer}
	return {"err": "Couldn't find a free room code. Please try again."}


## Joins the room with [param c] (normalized). Returns {"err": String, "peer": MultiplayerPeer}.
func join_room(c: String, display_name: String) -> Dictionary:
	if _busy:
		return {"err": "Still working on the last request…"}
	_busy = true
	var out := await _join_room(c, display_name)
	_busy = false
	return out


func _join_room(c: String, display_name: String) -> Dictionary:
	var err := await ensure_ready(display_name)
	if err != "":
		return {"err": err}
	status.emit("Looking for room %s…" % RoomCode.pretty(c))
	var lobbies := _node("HLobbies")
	var found: Array = await lobbies.search_by_attribute_async({"code": c})
	if found.is_empty():
		if lobbies.last_result != EOS.Result.Success:
			return {"err": _explain(lobbies.last_result, "look for the room")}
		return {"err": "Room %s not found. Check the code, or ask the host for a new one." % RoomCode.pretty(c)}
	var target: HLobby = found[0]
	var proto = target.get_attribute_value("proto", -1)
	if typeof(proto) == TYPE_INT and int(proto) != Net.PROTOCOL:
		return {"err": "That room runs a different version of Echo Loop (%s). Both players need the same version." % str(target.get_attribute_value("ver", "?"))}
	if target.available_slots <= 0:
		return {"err": "Room %s is full (4 players)." % RoomCode.pretty(c)}
	status.emit("Joining room %s…" % RoomCode.pretty(c))
	var l: HLobby = await lobbies.join_async(target)
	if l == null:
		return {"err": _explain(lobbies.last_result, "join the room")}
	var host_id: String = l.owner_product_user_id
	if host_id == "":
		await l.leave_async()
		return {"err": "The room's host isn't there any more. Ask them for a new code."}
	if host_id == str(_node("HAuth").product_user_id):
		await l.leave_async()
		return {"err": "That's your own room on this PC. Join from another PC or Epic account."}
	var peer := EOSGMultiplayerPeer.new()
	var perr: int = peer.create_client(SOCKET, host_id)
	if perr != OK:
		await l.leave_async()
		return {"err": "Couldn't start the online connection (%s)." % error_string(perr)}
	lobby = l
	code = c
	status.emit("Connecting to the host…")
	return {"err": "", "peer": peer}


# ---------------------------------------------------------------- public rooms (Find a crew)

## Public lobbies waiting for a crew: {"err": String, "rooms": [{code, n, open, proto}]}.
## Searched by attribute (pub = 1, open = 1, our protocol); seats from the lobby's free slots.
func list_public(display_name := "") -> Dictionary:
	if _busy:
		return {"err": "Still working on the last request…"}
	_busy = true
	var out := await _list_public(display_name)
	_busy = false
	return out


func _list_public(display_name: String) -> Dictionary:
	var err := await ensure_ready(display_name)
	if err != "":
		return {"err": err}
	status.emit("Looking for an open crew…")
	var lobbies := _node("HLobbies")
	var found: Array = await lobbies.search_by_attribute_async({"pub": 1, "open": 1, "proto": Net.PROTOCOL})
	if found.is_empty() and lobbies.last_result != EOS.Result.Success:
		return {"err": _explain(lobbies.last_result, "look for a crew")}
	var mine := str(_node("HAuth").product_user_id)
	var rooms: Array = []
	for l: HLobby in found:
		if l.owner_product_user_id == mine:
			continue
		rooms.append({"code": str(l.get_attribute_value("code", "")), "n": l.max_members - l.open_slots, "open": true,
			"proto": int(l.get_attribute_value("proto", -1))})
	return {"err": "", "rooms": rooms}


var _pub_state := ""


## Host: Public on / off and open now (in the lobby with a free seat): the lobby's attributes.
func set_public(on: bool, open: bool) -> void:
	if lobby == null or not lobby.is_active() or not lobby.is_owner():
		return
	var st := "%d%d" % [int(on), int(open)]
	if st == _pub_state:
		return
	_pub_state = st
	lobby.set_attribute("pub", 1 if on else 0)
	lobby.set_attribute("open", 1 if open else 0)
	await lobby.update_async()


## Leaves (client) or closes (host) the room. Net.leave() calls this through on_close.
func close_room() -> void:
	var l := lobby
	lobby = null
	code = ""
	_pub_state = ""
	if l == null or not l.is_active():
		return
	if l.is_owner():
		l.destroy_async()
	else:
		l.leave_async()


## A player-facing sentence for an EOS failure.
func _explain(r: int, what: String) -> String:
	match r:
		EOS.Result.NoConnection, EOS.Result.NetworkDisconnected, EOS.Result.TimedOut:
			return "Couldn't reach Epic Online Services. Check your connection and try again."
		EOS.Result.InvalidCredentials, EOS.Result.InvalidAuth, EOS.Result.AccessDenied, EOS.Result.MissingPermissions, \
				EOS.Result.InvalidSandboxId, EOS.Result.InvalidParameters, EOS.Result.NotConfigured:
			return "Couldn't %s: this build's Epic Online Services setup was refused (credentials or client policy). Use Direct IP for now." % what
		EOS.Result.TooManyRequests:
			return "Couldn't %s: Epic is busy. Wait a moment and try again." % what
		EOS.Result.LobbyTooManyPlayers:
			return "That room is full (4 players)."
		EOS.Result.NotFound:
			return "That room is gone. Ask the host for a new code."
		EOS.Result.ServiceFailure:
			return "Couldn't %s: Epic Online Services is unavailable right now. Try again later, or use Direct IP." % what
	return "Couldn't %s (Epic error %s). Try again, or use Direct IP." % [what, EOS.result_str(r)]
