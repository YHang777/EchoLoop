extends "res://tests/run_tests.gd"
## Player names online (presentation only): the feed, the rescue marker, the fail recap, the
## results' CARRIED OUT row, the lobbies and the desync lines use the name a seat chose; offline
## (and a seat without a name) keeps today's "Player B" wording exactly.
## Run:  godot --headless --path . --script res://tests/names_test.gd -- --no-save

const PayoutUI := preload("res://scripts/payout_ui.gd")


class FakeLevel:
	var last_catch := {}


## Enough of game for Results.recap().
class FakeGame:
	var level := FakeLevel.new()
	var net
	var tick := 0
	func fmt_time(t: int) -> String:
		return "0:%02d" % (t / 60)


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	root.add_child(game)
	_run.call_deferred()


func _online(on: bool) -> void:
	var n: Net = game.net
	n.active = on
	n.is_host = on
	n.local_idx = 0
	n.seat_peer = [1, 5, 6, 0, 0, 0] if on else [0, 0, 0, 0, 0, 0]
	n.seat_name = ["Big D", "Pip", "Player C", "", "", ""] if on else ["", "", "", "", "", ""]


func _feed(line: String) -> Dictionary:
	game._push_feed(line)
	return game.feed[0]


func _run() -> void:
	for i in 3:
		await process_frame
	var n: Net = game.net
	var B: Color = Gfx.PLAYER["B"]
	# ---- offline: today's wording, exactly
	_online(false)
	_ok("offline: no names", game.feed_names().is_empty() and n.name_of(1) == "")
	var e := _feed("B grabbed the vase")
	_ok("offline feed: Player B", e["text"] == "Player B grabbed the vase" and e["color"] == B, str(e))
	e = _feed("B1 grabbed the vase")
	_ok("offline feed: Echo B1", e["text"] == "Echo B1 grabbed the vase", str(e))
	_ok("offline rescue marker: Free B", CoopHud.free_label(game, "B") == "Free B")
	_ok("offline label: Player B", Net.label(game, "B") == "Player B" and Net.label(game, 2, "Seat C") == "Seat C")
	var fg := FakeGame.new()
	fg.net = n
	fg.level.last_catch = {"cause": "guard", "by": "Guard Bob", "tag": "B", "tick": 600}
	_ok("offline recap: unchanged", Results.recap(fg) == "Spotted by Guard Bob at 0:10", Results.recap(fg))
	var rows: Array = PayoutUI.crew_row_items(game, {"B": [1200, "Vase"]})
	_ok("offline results row: no name", rows.size() == 1 and rows[0]["seat"] == "B" and rows[0]["name"] == "")
	_ok("offline: no desync banner", n.desync_banner() == "")
	# ---- online: names
	_online(true)
	_ok("online: names by seat", n.name_of(0) == "Big D" and n.name_of("B") == "Pip")
	_ok("a seat without a chosen name has none", n.name_of(2) == "" and n.name_of(3) == "")
	_ok("the host's placeholder is no name", (func() -> bool:
		n.seat_name[0] = "Host"
		var r := n.name_of(0) == ""
		n.seat_name[0] = "Big D"
		return r).call())
	e = _feed("B grabbed the vase")
	_ok("online feed: the name", e["text"] == "Pip grabbed the vase", str(e))
	_ok("...coloured by the seat", e["color"] == B)
	e = _feed("A picked up a keycard")
	_ok("a name with a lone letter is not re-worded", e["text"] == "Big D picked up a keycard" and e["color"] == Gfx.PLAYER["A"], str(e))
	e = _feed("C opened the door")
	_ok("an unnamed seat stays Player C", e["text"] == "Player C opened the door", str(e))
	e = _feed("B1 grabbed the vase")
	_ok("echoes stay Echo B1", e["text"] == "Echo B1 grabbed the vase", str(e))
	e = _feed("B got cuffed by Guard Bob! Free them: [use] next to them")
	_ok("a cuffing names them", e["text"].begins_with("Pip got cuffed by Guard Bob!"), str(e))
	game.push_feed_line("Big D joined as Player A.", 0)
	_ok("a net line is never re-worded", game.feed[0]["text"] == "Big D joined as Player A." and game.feed[0]["color"] == Gfx.PLAYER["A"])
	n.seat_peer[2] = 0           # (only B left to broadcast to: no RPC to a fake peer)
	n._on_peer_disconnected(5)
	_ok("leaving: by name, coloured by the seat", game.feed[0]["text"] == "Pip (B) left the crew." and game.feed[0]["color"] == B,
		str(game.feed[0]))
	_online(true)
	_ok("rescue marker: Free Pip", CoopHud.free_label(game, "B") == "Free Pip")
	_ok("rescue marker: an unnamed seat stays Free C", CoopHud.free_label(game, "C") == "Free C")
	n.seat_name[1] = "WWWWWWWWWWWWWWWW"
	_ok("rescue marker: a long name is shortened", CoopHud.free_label(game, "B").ends_with("…") \
		and Gfx.text_w(Gfx.bold(), CoopHud.free_label(game, "B"), 12) < 180.0, CoopHud.free_label(game, "B"))
	n.seat_name[1] = "Pip"
	_ok("recap: who it was, by name", Results.recap(fg) == "Pip: spotted by Guard Bob at 0:10", Results.recap(fg))
	fg.level.last_catch["tag"] = "B2"
	_ok("recap: an echo stays an echo", Results.recap(fg) == "Echo B2: spotted by Guard Bob at 0:10", Results.recap(fg))
	fg.level.last_catch["tag"] = "C"
	_ok("recap: an unnamed seat unchanged", Results.recap(fg) == "Spotted by Guard Bob at 0:10", Results.recap(fg))
	rows = PayoutUI.crew_row_items(game, {"C": [50, "Coin"], "B": [1200, "Vase"]})
	_ok("results row: names by the chips, by seat", rows.size() == 2 and rows[0]["seat"] == "B" and rows[0]["name"] == "Pip" \
		and rows[1]["name"] == "" and rows[0]["what"] == "Vase", str(rows))
	_ok("loadout / lounge label: the name", Net.label(game, 1) == "Pip" and Net.label(game, "C") == "Player C")
	# the walkable lobby's crew corner: the role always shows
	n.seat_name[0] = "Bartholomew Pipz"
	var row := LobbyReady.corner_name(n, 0, 192.0)
	_ok("a 16-letter host name keeps (you) · Host", row.ends_with(" (you)  ·  Host") and row.contains("…") \
		and Gfx.text_w(Gfx.bold(), row, 13) <= 192.0, row)
	_ok("a short name is left whole", LobbyReady.corner_name(n, 1, 192.0) == "Pip")
	n.seat_name[0] = "Big D"
	# desync lines
	n.desync_seats = [1]
	_ok("desync banner: by name", n.desync_banner() == "Pip is out of sync. Restart the loop (Esc menu).", n.desync_banner())
	n.desync_seats = [2]
	_ok("desync banner: unnamed unchanged", n.desync_banner() == "Player C is out of sync. Restart the loop (Esc menu).", n.desync_banner())
	n.desync_seats = []
	# Direct IP asks for a name first (only if none is saved)
	var gs := GameSettings.inst()
	var keep := gs.player_name
	_online(false)
	gs.player_name = ""
	game._open_online(true)
	var ui = game.online_ui
	ui._activate(1)
	_ok("Join by IP without a name asks for one first", ui.page == ui.Page.NAME and ui._name_then == 1)
	ui._cancel_name()
	_ok("...Esc goes back to Direct IP", ui.page == ui.Page.DIRECT)
	ui.close()
	gs.player_name = keep
	_ok("the 2D lobby can host a room code invite (webrtc)", (func() -> bool:
		n.transport = "webrtc"
		ui.room = "K7Q4MX"
		var r: bool = game.lobby_invite_text() == "Room code  K7Q-4MX"
		n.transport = "enet"
		ui.room = ""
		return r).call())
	_online(false)
	game.feed.clear()
	print("names_test: %d failures" % failures)
	quit(1 if failures > 0 else 0)
