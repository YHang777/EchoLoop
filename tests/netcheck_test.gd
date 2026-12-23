extends SceneTree
## NetCheck: PCP / NAT-PMP / STUN packets, gateway parsing, CGNAT and the verdict. Offline: no
## packet leaves this PC. Run:  godot --headless --path . -s res://tests/netcheck_test.gd -- --no-save

var failures := 0


func _ok(name: String, cond: bool) -> void:
	if not cond:
		failures += 1
		print("FAIL ", name)
	else:
		print("ok   ", name)


func _hex(s: String) -> PackedByteArray:
	return s.replace(" ", "").hex_decode()


func _initialize() -> void:
	var NONCE := _hex("0102030405060708090a0b0c")
	# ---------------------------------------------------------------- PCP
	var req := NetCheck.pcp_map_request("192.168.1.20", NONCE, 24680, 7200)
	_ok("pcp request size", req.size() == 60)
	_ok("pcp header", req.slice(0, 8) == _hex("02010000 00001c20"))
	_ok("pcp client ip mapped", req.slice(8, 24) == _hex("00000000000000000000ffff c0a80114"))
	_ok("pcp nonce + udp + ports", req.slice(24, 44) == _hex("0102030405060708090a0b0c 11000000 6068 6068"))
	_ok("pcp suggested ext ip", req.slice(44, 60) == _hex("00000000000000000000ffff00000000"))
	var del := NetCheck.pcp_map_request("192.168.1.20", NONCE, 24680, 0)
	_ok("pcp delete", del.slice(4, 8) == _hex("00000000") and del.slice(42, 44) == _hex("0000"))
	var ok_resp := _hex("02810000 00000e10 0000abcd 000000000000000000000000") + NONCE \
		+ _hex("11000000 6068 606a 00000000000000000000ffff cb007107")
	var p := NetCheck.pcp_parse(ok_resp, NONCE)
	_ok("pcp success", p["ok"] and p["lifetime"] == 3600 and p["ext_port"] == 24682 and p["ext_ip"] == "203.0.113.7")
	var bad_nonce := ok_resp.duplicate()
	bad_nonce[24] = 0xee
	_ok("pcp other nonce ignored", not NetCheck.pcp_parse(bad_nonce, NONCE)["ok"] and NetCheck.pcp_parse(bad_nonce, NONCE)["result"] == -1)
	var err := _hex("02810002 00000000 00000000 000000000000000000000000")
	p = NetCheck.pcp_parse(err, NONCE)
	_ok("pcp not authorized", not p["ok"] and p["result"] == 2 and p["err"] == "Not authorized")
	p = NetCheck.pcp_parse(_hex("0281000c 00000000 00000000 000000000000000000000000"), NONCE)
	_ok("pcp address mismatch", p["result"] == 12 and p["err"] == "Address mismatch")
	p = NetCheck.pcp_parse(_hex("00810001 00001234"), NONCE)
	_ok("pcp answered by nat-pmp", p["natpmp_only"] and not p["ok"] and p["result"] == 1)
	_ok("pcp junk", NetCheck.pcp_parse(_hex("deadbeef"), NONCE)["result"] == -1)
	# ---------------------------------------------------------------- NAT-PMP
	_ok("natpmp addr request", NetCheck.natpmp_addr_request() == _hex("0000"))
	_ok("natpmp map request", NetCheck.natpmp_map_request(24680, 7200) == _hex("00010000 6068 6068 00001c20"))
	_ok("natpmp delete request", NetCheck.natpmp_map_request(24680, 0) == _hex("00010000 6068 0000 00000000"))
	var a := NetCheck.natpmp_parse_addr(_hex("00800000 00001234 cb007107"))
	_ok("natpmp addr", a["ok"] and a["ip"] == "203.0.113.7")
	a = NetCheck.natpmp_parse_addr(_hex("00800003 00001234 00000000"))
	_ok("natpmp addr network failure", not a["ok"] and a["result"] == 3 and a["err"] == "Network failure")
	var m := NetCheck.natpmp_parse_map(_hex("00810000 00001234 6068 6068 00001c20"))
	_ok("natpmp map", m["ok"] and m["int_port"] == 24680 and m["ext_port"] == 24680 and m["lifetime"] == 7200)
	m = NetCheck.natpmp_parse_map(_hex("00810002 00001234 6068 0000 00000000"))
	_ok("natpmp refused", not m["ok"] and m["result"] == 2 and m["err"] == "Refused")
	m = NetCheck.natpmp_parse_map(_hex("00810009 00001234"))
	_ok("natpmp unknown code", m["result"] == 9 and m["err"] == "NAT-PMP error 9")
	_ok("natpmp wrong opcode", NetCheck.natpmp_parse_map(_hex("00800000 00001234 cb007107"))["result"] == -1)
	# ---------------------------------------------------------------- STUN
	var TX := _hex("a1a2a3a4a5a6a7a8a9aaabac")
	var sreq := NetCheck.stun_request(TX)
	_ok("stun request", sreq == _hex("0001 0000 2112a442") + TX)
	# 203.0.113.7:24680 XORed: port 0x6068 ^ 0x2112 = 0x417a; ip cb007107 ^ 2112a442 = ea12d545
	var sresp := _hex("0101 000c 2112a442") + TX + _hex("0020 0008 0001 417a ea12d545")
	var s := NetCheck.stun_parse(sresp, TX)
	_ok("stun xor-mapped", s["ok"] and s["ip"] == "203.0.113.7" and s["port"] == 24680)
	var s2 := _hex("0101 0018 2112a442") + TX + _hex("8022 0004 74657374 0001 0008 0001 6068 cb007108")
	_ok("stun mapped-address fallback (after unknown attr)", NetCheck.stun_parse(s2, TX)["ip"] == "203.0.113.8")
	var s3 := _hex("0101 0018 2112a442") + TX + _hex("0001 0008 0001 6068 cb007108 0020 0008 0001 417a ea12d545")
	_ok("stun prefers xor-mapped", NetCheck.stun_parse(s3, TX)["ip"] == "203.0.113.7")
	_ok("stun other txid", not NetCheck.stun_parse(_hex("0101 000c 2112a442") + NONCE + _hex("0020 0008 0001 417a ea12d545"), TX)["ok"])
	s = NetCheck.stun_parse(_hex("0111 0000 2112a442") + TX, TX)
	_ok("stun error response", not s["ok"] and s["err"] == "STUN error response")
	_ok("stun truncated attr", not NetCheck.stun_parse(_hex("0101 000c 2112a442") + TX + _hex("0020 0008 0001"), TX)["ok"])
	# ---------------------------------------------------------------- gateways
	var win := """===========================================================================
Interface List
 12...00 11 22 33 44 55 ......Wi-Fi
===========================================================================

IPv4 Route Table
===========================================================================
Active Routes:
Network Destination        Netmask          Gateway       Interface  Metric
          0.0.0.0          0.0.0.0     10.20.30.254     10.20.30.40     55
          0.0.0.0          0.0.0.0      192.168.1.1    192.168.1.20     25
===========================================================================
Persistent Routes:
  None
"""
	_ok("windows route print", NetCheck.parse_gateways(win) == ["192.168.1.1", "10.20.30.254"])
	_ok("windows on-link only", NetCheck.parse_gateways("          0.0.0.0          0.0.0.0         On-link     10.8.0.2    281\n").is_empty())
	_ok("linux ip route", NetCheck.parse_gateways("default via 192.168.0.1 dev wlan0 proto dhcp src 192.168.0.5 metric 600\n"
		+ "default via 10.0.0.1 dev eth0 proto dhcp metric 100\n") == ["10.0.0.1", "192.168.0.1"])
	_ok("macos route get", NetCheck.parse_gateways("   route to: default\ndestination: default\n       mask: default\n    gateway: 192.168.8.1\n  interface: en0\n") == ["192.168.8.1"])
	_ok("empty output", NetCheck.parse_gateways("").is_empty())
	_ok("gateway guesses", NetCheck.guess_gateways(["192.168.1.20", "10.0.0.7", "8.8.8.8", "127.0.0.1", "192.168.1.30"]) == ["192.168.1.1", "10.0.0.1"])
	_ok("client ip on gateway subnet", NetCheck.client_ip_for("192.168.1.1", ["10.0.0.7", "192.168.1.20"]) == "192.168.1.20")
	# ---------------------------------------------------------------- CGNAT
	_ok("cgnat 100.64/10", NetCheck.is_cgnat("100.72.1.2", "") and NetCheck.is_cgnat("100.127.0.1", "203.0.113.7"))
	_ok("cgnat private wan", NetCheck.is_cgnat("10.1.2.3", ""))
	_ok("cgnat stun mismatch", NetCheck.is_cgnat("198.51.100.4", "203.0.113.7"))
	_ok("no cgnat", not NetCheck.is_cgnat("203.0.113.7", "203.0.113.7") and not NetCheck.is_cgnat("", "203.0.113.7")
		and not NetCheck.is_cgnat("100.128.0.1", "") and not NetCheck.is_cgnat("", ""))
	# ---------------------------------------------------------------- verdict (table)
	var PUB := "203.0.113.7"
	var table := [
		[{}, "unknown"],
		[{"mapped": true, "method": "pcp", "router_ext": PUB, "stun_ip": PUB}, "join"],
		[{"mapped": true, "method": "upnp", "router_ext": "", "stun_ip": PUB, "hairpin": "ok"}, "join"],
		[{"mapped": true, "method": "natpmp", "router_ext": "", "stun_ip": PUB, "hairpin": "unknown"}, "probably"],
		[{"mapped": true, "method": "natpmp", "router_ext": PUB, "stun_ip": "", "hairpin": "fail"}, "probably"],
		[{"mapped": true, "method": "upnp", "router_ext": "100.64.3.4", "stun_ip": PUB, "hairpin": "ok"}, "blocked"],
		[{"mapped": true, "method": "upnp", "router_ext": "198.51.100.4", "stun_ip": PUB}, "blocked"],
		[{"mapped": false, "router_ext": "", "stun_ip": PUB}, "blocked"],
		[{"mapped": false, "router_ext": "10.0.0.2", "stun_ip": ""}, "blocked"],
		[{"mapped": false, "stun_ip": PUB, "auto_off": true}, "blocked"],
	]
	for i in table.size():
		var v := NetCheck.verdict(table[i][0])
		_ok("verdict %d -> %s" % [i, table[i][1]], v["id"] == table[i][1] and String(v["title"]).left(1) == String(v["title"]).left(1).to_upper())
	var v := NetCheck.verdict({"mapped": false, "stun_ip": PUB})
	_ok("no mapping: room code first", String(v["fix"]).begins_with("Use a room code") and String(v["fix"]).contains("UPnP"))
	_ok("auto off fix", String(NetCheck.verdict({"stun_ip": PUB, "auto_off": true})["fix"]).contains("Settings"))
	_ok("method shown", NetCheck.verdict(table[3][0])["how"] == "NAT-PMP" and NetCheck.verdict(table[1][0])["how"] == "PCP")
	_ok("cgnat says room code", String(NetCheck.verdict(table[5][0])["fix"]).contains("room code"))
	_ok("cgnat wording", String(NetCheck.verdict(table[5][0])["fix"]).begins_with("Your internet is shared"))
	_ok("double nat wording", String(NetCheck.verdict(table[8][0])["fix"]).begins_with("Another router"))
	print("netcheck_test: %d failure(s)" % failures)
	quit(1 if failures > 0 else 0)
