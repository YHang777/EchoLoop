extends SceneTree
## Direct IP helpers: address parser, invite string, unreachable-address check.
## Run:  godot --headless --path . -s res://tests/online_test.gd -- --no-save

var failures := 0


func _ok(name: String, cond: bool) -> void:
	if not cond:
		failures += 1
		print("FAIL ", name)
	else:
		print("ok   ", name)


func _p(s: String) -> Dictionary:
	return OnlineHelp.parse_address(s)


func _initialize() -> void:
	var P := Net.PORT
	var a := _p("192.168.1.20")
	_ok("plain ipv4", a["ok"] and a["host"] == "192.168.1.20" and a["port"] == P and a["text"] == "192.168.1.20")
	a = _p("  10.0.0.5:30000 \n")
	_ok("ipv4:port trimmed", a["ok"] and a["host"] == "10.0.0.5" and a["port"] == 30000 and a["text"] == "10.0.0.5:30000")
	a = _p("10.0.0.5:%d" % P)
	_ok("default port collapses", a["ok"] and a["text"] == "10.0.0.5")
	a = _p(OnlineHelp.invite("203.0.113.7"))
	_ok("invite string round trip", a["ok"] and a["host"] == "203.0.113.7" and a["port"] == P)
	_ok("invite text", OnlineHelp.invite("1.2.3.4") == "Join my Echo Loop crew: 1.2.3.4")
	a = _p("Join my Echo Loop crew: 203.0.113.7:4000.")
	_ok("invite with port and full stop", a["ok"] and a["host"] == "203.0.113.7" and a["port"] == 4000)
	a = _p("::1")
	_ok("ipv6", a["ok"] and a["host"] == "::1" and a["port"] == P)
	a = _p("[2001:db8::2]:5000")
	_ok("[ipv6]:port", a["ok"] and a["host"] == "2001:db8::2" and a["port"] == 5000 and a["text"] == "[2001:db8::2]:5000")
	a = _p("my-pc.local")
	_ok("hostname", a["ok"] and a["host"] == "my-pc.local")
	_ok("empty", not _p("   ")["ok"] and _p("")["err"] != "")
	_ok("bad ipv4 octet", not _p("192.168.1.300")["ok"])
	_ok("three octets", not _p("192.168.1")["ok"])
	_ok("bad port", not _p("1.2.3.4:99999")["ok"] and not _p("1.2.3.4:abc")["ok"] and not _p("1.2.3.4:0")["ok"])
	_ok("bad hostname", not _p("bad_host!")["ok"] and not _p("-x.com")["ok"])
	_ok("bad ipv6", not _p("2001:::zz")["ok"] and not _p("[::1")["ok"])
	_ok("0.0.0.0 refused", not _p("0.0.0.0")["ok"])
	_ok("errors are sentences", _p("1.2.3")["err"].left(1) == _p("1.2.3")["err"].left(1).to_upper())
	_ok("cgnat", OnlineHelp.is_unreachable_ip("100.64.1.1") and OnlineHelp.is_unreachable_ip("100.127.255.1"))
	_ok("private", OnlineHelp.is_unreachable_ip("192.168.0.1") and OnlineHelp.is_unreachable_ip("10.1.2.3")
		and OnlineHelp.is_unreachable_ip("172.20.0.1"))
	_ok("public", not OnlineHelp.is_unreachable_ip("203.0.113.7") and not OnlineHelp.is_unreachable_ip("100.128.0.1")
		and not OnlineHelp.is_unreachable_ip("172.32.0.1"))
	# the game: UPnP is skipped in tests (never touches a router), the hooks are wired
	var game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	root.add_child(game)
	await process_frame
	_ok("online node wired", game.online != null and game.online.game == game)
	game.net.host(P + 7)
	await process_frame
	await process_frame
	_ok("upnp skipped in tests", game.online.upnp_state == "off" and game.online._thread == null)
	_ok("connection check (STUN) skipped in tests", game.online.net_state == "off" and game.online.net_verdict.is_empty())
	game.online.recheck()
	_ok("check again does nothing in tests", game.online._thread == null and game.online.net_state == "off")
	game.net.leave()
	await process_frame
	_ok("idle after hosting", game.online.upnp_state == "idle")
	game.join_ip = "1.2.3.4:99999"
	game._join()
	_ok("join refuses a bad address with a reason", not game.net.active and game.lobby_msg.begins_with("That port"))
	_ok("setting exists, default on", GameSettings.inst().row("upnp").get("default") == true)
	print("online_test: %d failure(s)" % failures)
	quit(1 if failures else 0)
