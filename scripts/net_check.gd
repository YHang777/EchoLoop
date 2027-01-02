class_name NetCheck
extends RefCounted
## Direct IP hosting helpers that run on OnlineHelp's worker thread (never the main thread):
##  - Port mapping fallbacks when UPnP fails: PCP (RFC 6887, MAP) then NAT-PMP (RFC 6886),
##    both to the default gateway on UDP 5351, 2 h leases renewed at half-life, deleted on stop.
##  - The "can friends reach me?" check: one STUN Binding Request (RFC 5389) to a public STUN
##    server for the public address (nothing else is sent), CGNAT detection and a hairpin probe.
##  - verdict(): a pure function from those signals to one plain-language verdict and fix.
## Everything that builds or parses bytes is static and pure (tests/netcheck_test.gd).

const PCP_PORT := 5351
const LEASE := 7200                       # s: asked-for lifetime of a PCP / NAT-PMP mapping
const SCHEDULE := [250, 500, 1000, 1250]  # ms between resends (RFC 6886 doubling, ~3 s in all)
const STUN_SERVERS := [["stun.l.google.com", 19302], ["stun.cloudflare.com", 3478]]
const STUN_COOKIE := 0x2112A442
const PCP_RESULTS := ["Success", "Unsupported version", "Not authorized", "Malformed request",
	"Unsupported opcode", "Unsupported option", "Malformed option", "Network failure", "No resources",
	"Unsupported protocol", "User quota exceeded", "Cannot provide external", "Address mismatch",
	"Excessive remote peers"]
const NATPMP_RESULTS := ["Success", "Unsupported version", "Refused", "Network failure",
	"Out of resources", "Unsupported opcode"]


# ================================================================ bytes (pure)

static func _put16(b: PackedByteArray, v: int) -> void:
	b.append((v >> 8) & 0xff)
	b.append(v & 0xff)


static func _put32(b: PackedByteArray, v: int) -> void:
	_put16(b, (v >> 16) & 0xffff)
	_put16(b, v & 0xffff)


static func _u16(b: PackedByteArray, i: int) -> int:
	return (b[i] << 8) | b[i + 1]


static func _u32(b: PackedByteArray, i: int) -> int:
	return (_u16(b, i) << 16) | _u16(b, i + 2)


static func _ip4(ip: String) -> PackedByteArray:
	var out := PackedByteArray()
	var p := ip.split(".")
	for i in 4:
		out.append(int(p[i]) & 0xff if p.size() == 4 else 0)
	return out


static func _ip4_str(b: PackedByteArray, i: int) -> String:
	return "%d.%d.%d.%d" % [b[i], b[i + 1], b[i + 2], b[i + 3]]


## 16 bytes: an IPv4 address as an IPv4-mapped IPv6 address (::ffff:a.b.c.d), as PCP wants.
static func _ip_mapped(ip: String) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(10)
	out.append_array(PackedByteArray([0xff, 0xff]))
	out.append_array(_ip4(ip))
	return out


## The IPv4 address in a 16-byte PCP address field ("" if it isn't IPv4-mapped).
static func _ip_unmapped(b: PackedByteArray, i: int) -> String:
	for k in 10:
		if b[i + k] != 0:
			return ""
	if b[i + 10] != 0xff or b[i + 11] != 0xff:
		return ""
	return _ip4_str(b, i + 12)


# ================================================================ PCP (RFC 6887)

## A 60-byte PCP MAP request for UDP `port` (version 2, opcode 1). lifetime 0 deletes.
static func pcp_map_request(client_ip: String, nonce: PackedByteArray, port: int, lifetime: int) -> PackedByteArray:
	var b := PackedByteArray([2, 1, 0, 0])
	_put32(b, lifetime)
	b.append_array(_ip_mapped(client_ip))
	b.append_array(nonce.slice(0, 12))
	b.append_array(PackedByteArray([17, 0, 0, 0]))    # UDP, reserved
	_put16(b, port)                                   # internal port
	_put16(b, port if lifetime > 0 else 0)            # suggested external port
	b.append_array(_ip_mapped("0.0.0.0") if lifetime > 0 else PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]))
	return b


## Parses a PCP MAP response. {ok, result, err, lifetime, ext_ip, ext_port, natpmp_only}.
## natpmp_only: a NAT-PMP router answered "unsupported version" (try NAT-PMP next).
static func pcp_parse(b: PackedByteArray, nonce: PackedByteArray) -> Dictionary:
	var r := {"ok": false, "result": -1, "err": "", "lifetime": 0, "ext_ip": "", "ext_port": 0, "natpmp_only": false}
	if b.size() >= 4 and b[0] == 0 and b[1] >= 128:   # NAT-PMP's answer to a version it doesn't know
		r["result"] = _u16(b, 2)
		r["natpmp_only"] = true
		r["err"] = "Router speaks NAT-PMP only"
		return r
	if b.size() < 24 or b[0] != 2 or b[1] != 0x81:
		r["err"] = "Not a PCP MAP response"
		return r
	r["result"] = b[3]
	r["lifetime"] = _u32(b, 4)
	if b[3] != 0:
		r["err"] = PCP_RESULTS[b[3]] if b[3] < PCP_RESULTS.size() else "PCP error %d" % b[3]
		return r
	if b.size() < 60 or b.slice(24, 36) != nonce.slice(0, 12):
		r["err"] = "PCP answer for another request"
		r["result"] = -1
		return r
	r["ext_port"] = _u16(b, 42)
	r["ext_ip"] = _ip_unmapped(b, 44)
	r["ok"] = true
	return r


# ================================================================ NAT-PMP (RFC 6886)

static func natpmp_addr_request() -> PackedByteArray:
	return PackedByteArray([0, 0])


## A 12-byte NAT-PMP "map UDP" request (opcode 1). lifetime 0 (and external port 0) deletes.
static func natpmp_map_request(port: int, lifetime: int) -> PackedByteArray:
	var b := PackedByteArray([0, 1, 0, 0])
	_put16(b, port)
	_put16(b, port if lifetime > 0 else 0)
	_put32(b, lifetime)
	return b


static func _natpmp_err(code: int) -> String:
	return NATPMP_RESULTS[code] if code < NATPMP_RESULTS.size() else "NAT-PMP error %d" % code


## Opcode 0 answer: {ok, result, err, ip}.
static func natpmp_parse_addr(b: PackedByteArray) -> Dictionary:
	var r := {"ok": false, "result": -1, "err": "", "ip": ""}
	if b.size() < 4 or b[0] != 0 or b[1] != 128:
		r["err"] = "Not a NAT-PMP address response"
		return r
	r["result"] = _u16(b, 2)
	if r["result"] != 0:
		r["err"] = _natpmp_err(r["result"])
		return r
	if b.size() < 12:
		r["err"] = "Short NAT-PMP response"
		return r
	r["ip"] = _ip4_str(b, 8)
	r["ok"] = true
	return r


## Opcode 1 answer: {ok, result, err, int_port, ext_port, lifetime}.
static func natpmp_parse_map(b: PackedByteArray) -> Dictionary:
	var r := {"ok": false, "result": -1, "err": "", "int_port": 0, "ext_port": 0, "lifetime": 0}
	if b.size() < 4 or b[0] != 0 or b[1] != 129:
		r["err"] = "Not a NAT-PMP map response"
		return r
	r["result"] = _u16(b, 2)
	if r["result"] != 0:
		r["err"] = _natpmp_err(r["result"])
		return r
	if b.size() < 16:
		r["err"] = "Short NAT-PMP response"
		return r
	r["int_port"] = _u16(b, 8)
	r["ext_port"] = _u16(b, 10)
	r["lifetime"] = _u32(b, 12)
	r["ok"] = true
	return r


# ================================================================ STUN (RFC 5389)

## A 20-byte Binding Request with no attributes.
static func stun_request(txid: PackedByteArray) -> PackedByteArray:
	var b := PackedByteArray()
	_put16(b, 0x0001)
	_put16(b, 0)
	_put32(b, STUN_COOKIE)
	b.append_array(txid.slice(0, 12))
	return b


## A Binding Success Response: {ok, ip, port, err}. XOR-MAPPED-ADDRESS first, MAPPED-ADDRESS else.
static func stun_parse(b: PackedByteArray, txid: PackedByteArray) -> Dictionary:
	var r := {"ok": false, "ip": "", "port": 0, "err": ""}
	if b.size() < 20 or _u32(b, 4) != STUN_COOKIE or b.slice(8, 20) != txid.slice(0, 12):
		r["err"] = "Not a STUN answer to our request"
		return r
	var kind := _u16(b, 0)
	if kind == 0x0111:
		r["err"] = "STUN error response"
		return r
	if kind != 0x0101:
		r["err"] = "Unexpected STUN message"
		return r
	var end := mini(b.size(), 20 + _u16(b, 2))
	var i := 20
	var plain := {}
	while i + 4 <= end:
		var at := _u16(b, i)
		var ln := _u16(b, i + 2)
		var v := i + 4
		if v + ln > end:
			break
		if (at == 0x0020 or at == 0x0001) and ln >= 8 and b[v + 1] == 0x01:     # IPv4 only
			var port := _u16(b, v + 2)
			var ip := b.slice(v + 4, v + 8)
			if at == 0x0020:
				port ^= STUN_COOKIE >> 16
				for k in 4:
					ip[k] ^= (STUN_COOKIE >> (24 - 8 * k)) & 0xff
				return {"ok": true, "ip": _ip4_str(ip, 0), "port": port, "err": ""}
			plain = {"ok": true, "ip": _ip4_str(ip, 0), "port": port, "err": ""}
		i = v + ((ln + 3) & ~3)
	if not plain.is_empty():
		return plain
	r["err"] = "No mapped address in the STUN answer"
	return r


# ================================================================ gateway (pure parsing)

## Default gateways from `route print -4 0.0.0.0` (Windows), `ip route show default` (Linux)
## or `route -n get default` (macOS), best (lowest metric) first.
static func parse_gateways(text: String) -> Array:
	var found: Array = []
	for raw in text.split("\n"):
		var line := raw.strip_edges()
		var w := line.replace("\t", " ").split(" ", false)
		var gw := ""
		var metric := 0
		if w.size() >= 3 and w[0] == "0.0.0.0" and w[1] == "0.0.0.0":     # Windows
			gw = w[2]
			metric = int(w[w.size() - 1]) if w.size() >= 5 else 0
		elif w.size() >= 3 and w[0] == "default" and w[1] == "via":       # Linux
			gw = w[2]
			var m := w.find("metric")
			metric = int(w[m + 1]) if m >= 0 and m + 1 < w.size() else 0
		elif w.size() >= 2 and w[0] == "gateway:":                        # macOS
			gw = w[1]
		if gw.is_valid_ip_address() and not gw.contains(":") and gw != "0.0.0.0":
			found.append([metric, gw])
	found.sort_custom(func(x, y) -> bool: return x[0] < y[0])
	var out: Array = []
	for f in found:
		if not f[1] in out:
			out.append(f[1])
	return out


## x.y.z.1 for each private LAN address (the usual home router), when the OS won't tell us.
static func guess_gateways(lan: Array) -> Array:
	var out: Array = []
	for ip in lan:
		var p := String(ip).split(".")
		if p.size() == 4 and OnlineHelp.is_unreachable_ip(ip) and not ip.begins_with("127.") and not ip.begins_with("169.254."):
			var g := "%s.%s.%s.1" % [p[0], p[1], p[2]]
			if g != ip and not g in out:
				out.append(g)
	return out


## The local address on the gateway's subnet (PCP wants it in the request).
static func client_ip_for(gw: String, lan: Array) -> String:
	var best := ""
	var best_n := -1
	var g := gw.split(".")
	for ip in lan:
		var p := String(ip).split(".")
		if p.size() != 4 or g.size() != 4:
			continue
		var n := 0
		while n < 4 and p[n] == g[n]:
			n += 1
		if n > best_n:
			best_n = n
			best = ip
	return best


# ================================================================ the verdict (pure)

## CGNAT: the router's own outside address is private / 100.64/10, or isn't the public one.
static func is_cgnat(router_ext: String, stun_ip: String) -> bool:
	if router_ext != "" and OnlineHelp.is_unreachable_ip(router_ext):
		return true
	return router_ext != "" and stun_ip != "" and router_ext != stun_ip


## sig: {mapped, method, router_ext, stun_ip, hairpin ("ok" / "fail" / "unknown"), auto_off}.
## Returns {id: join / probably / blocked / unknown, title, fix, how (the mapping method's name)}.
static func verdict(sig: Dictionary) -> Dictionary:
	var v := _verdict(sig)
	v["how"] = {"upnp": "UPnP", "pcp": "PCP", "natpmp": "NAT-PMP"}.get(String(sig.get("method", "")), "") if sig.get("mapped", false) else ""
	return v


static func _verdict(sig: Dictionary) -> Dictionary:
	var mapped := bool(sig.get("mapped", false))
	var router_ext := String(sig.get("router_ext", ""))
	var stun_ip := String(sig.get("stun_ip", ""))
	var hairpin := String(sig.get("hairpin", "unknown"))
	if stun_ip == "" and router_ext == "" and not mapped:
		return {"id": "unknown", "title": "Couldn't check",
			"fix": "Check you're online, then check again. Same Wi-Fi works anyway."}
	if is_cgnat(router_ext, stun_ip):
		var why := "Your internet is shared with other homes."
		var p := router_ext.split(".")
		if p.size() == 4 and OnlineHelp.is_unreachable_ip(router_ext) and not (p[0] == "100" and int(p[1]) >= 64 and int(p[1]) <= 127):
			why = "Another router sits in front of yours."   # 10/8, 172.16/12, 192.168/16: double NAT (or the provider's)
		return {"id": "blocked", "title": "Friends can't reach you",
			"fix": why + " Use a room code instead: it works on any connection."}
	if not mapped:
		var fix := "Use a room code instead. Or turn on UPnP in your router settings."
		if bool(sig.get("auto_off", false)):
			fix = "Use a room code instead. Or turn on Open port automatically in Settings > Gameplay."
		return {"id": "blocked", "title": "Friends can't reach you", "fix": fix}
	var confirmed := stun_ip != "" and router_ext == stun_ip
	if hairpin == "ok" or confirmed:
		return {"id": "join", "title": "Friends can join", "fix": "Allow Take It Back if the firewall asks."}
	return {"id": "probably", "title": "Probably works", "fix": "Not confirmed. Room codes always work."}


# ================================================================ network I/O (worker thread only)

## Sends `req` to ip:port and resends on SCHEDULE until `accept` returns a non-empty
## Dictionary for an answer from that address. {} on timeout.
static func _exchange(ip: String, port: int, req: PackedByteArray, accept: Callable, schedule: Array = SCHEDULE,
		sock: PacketPeerUDP = null) -> Dictionary:
	var own := sock == null
	if own:
		sock = PacketPeerUDP.new()
		if sock.bind(0) != OK:
			return {}
	sock.set_dest_address(ip, port)
	for wait_ms in schedule:
		sock.put_packet(req)
		var t_end := Time.get_ticks_msec() + int(wait_ms)
		while Time.get_ticks_msec() < t_end:
			while sock.get_available_packet_count() > 0:
				var pkt := sock.get_packet()
				if sock.get_packet_ip() != ip:
					continue
				var r: Dictionary = accept.call(pkt)
				if not r.is_empty():
					if own:
						sock.close()
					return r
			OS.delay_msec(10)
	if own:
		sock.close()
	return {}


## Default gateways from the OS (no console window: OS.execute captures the output), else guesses.
static func find_gateways(lan: Array) -> Array:
	var out := []
	var text := ""
	var res: Array = []
	match OS.get_name():
		"Windows":
			if OS.execute("route", ["print", "-4", "0.0.0.0"], res, true) == 0 and not res.is_empty():
				text = String(res[0])
		"Linux", "FreeBSD":
			if OS.execute("ip", ["route", "show", "default"], res, true) == 0 and not res.is_empty():
				text = String(res[0])
		"macOS":
			if OS.execute("route", ["-n", "get", "default"], res, true) == 0 and not res.is_empty():
				text = String(res[0])
	out = parse_gateways(text)
	if out.is_empty():
		out = guess_gateways(lan)
	return out


static func _random_bytes(n: int) -> PackedByteArray:
	return Crypto.new().generate_random_bytes(n)


## PCP MAP to the gateway. {ok, method, ext, ext_port, lifetime, natpmp_only, answered, err}.
static func pcp_map(gw: String, client_ip: String, nonce: PackedByteArray, port: int, lifetime: int) -> Dictionary:
	var r := _exchange(gw, PCP_PORT, pcp_map_request(client_ip, nonce, port, lifetime),
		func(b: PackedByteArray) -> Dictionary:
			var p := pcp_parse(b, nonce)
			return p if p["result"] >= 0 else {})
	if r.is_empty():
		return {"ok": false, "answered": false, "err": "No PCP answer"}
	r["answered"] = true
	return r


## NAT-PMP: the external address, then the UDP mapping. {ok, ext, ext_port, lifetime, answered, err}.
static func natpmp_map(gw: String, port: int, lifetime: int, want_addr := true) -> Dictionary:
	var ext := ""
	if want_addr:
		var a := _exchange(gw, PCP_PORT, natpmp_addr_request(), func(b: PackedByteArray) -> Dictionary:
			var p := natpmp_parse_addr(b)
			return p if p["result"] >= 0 else {})
		if a.is_empty():
			return {"ok": false, "answered": false, "err": "No NAT-PMP answer"}
		ext = String(a.get("ip", ""))
	var m := _exchange(gw, PCP_PORT, natpmp_map_request(port, lifetime), func(b: PackedByteArray) -> Dictionary:
		var p := natpmp_parse_map(b)
		return p if p["result"] >= 0 else {})
	if m.is_empty():
		return {"ok": false, "answered": want_addr, "err": "No NAT-PMP map answer"}
	m["answered"] = true
	m["ext_ip"] = ext
	return m


## Worker thread: open UDP `port` on the router. UPnP first (if use_upnp), then PCP, then
## NAT-PMP. Returns the mapping: {ok, method, ext, upnp, gw, client_ip, nonce, lifetime, log}.
static func open_port(port: int, use_upnp := true, use_fallback := true) -> Dictionary:
	var m := {"ok": false, "method": "", "ext": "", "upnp": null, "gw": "", "client_ip": "", "nonce": PackedByteArray(),
		"lifetime": 0, "log": []}
	if use_upnp:
		var u := UPNP.new()
		if u.discover(1500, 2, "") == UPNP.UPNP_RESULT_SUCCESS and u.get_gateway() != null and u.get_gateway().is_valid_gateway():
			m["ext"] = u.query_external_address()
			var res := u.add_port_mapping(port, port, "Take It Back", "UDP", 0)
			if res != UPNP.UPNP_RESULT_SUCCESS:
				res = u.add_port_mapping(port, port, "Take It Back", "UDP", 4 * 3600)    # routers that refuse a permanent lease
			if res == UPNP.UPNP_RESULT_SUCCESS:
				m.merge({"ok": true, "method": "upnp", "upnp": u}, true)
				m["log"].append("upnp: mapped")
				return m
			m["log"].append("upnp: mapping refused")
		else:
			m["log"].append("upnp: no valid gateway")
	if not use_fallback:
		return m
	var lan: Array = OnlineHelp.lan_ips()
	var gws := find_gateways(lan)
	for gw in gws.slice(0, 2):
		var cip := client_ip_for(gw, lan)
		var nonce := _random_bytes(12)
		var p := pcp_map(gw, cip, nonce, port, LEASE)
		if p["ok"]:
			m.merge({"ok": true, "method": "pcp", "gw": gw, "client_ip": cip, "nonce": nonce, "lifetime": int(p["lifetime"]),
				"ext": p["ext_ip"] if String(m["ext"]) == "" else m["ext"]}, true)
			m["log"].append("pcp: mapped")
			return m
		m["log"].append("pcp: " + String(p.get("err", "")))
		var n := natpmp_map(gw, port, LEASE)
		if n["ok"]:
			m.merge({"ok": true, "method": "natpmp", "gw": gw, "lifetime": int(n["lifetime"]),
				"ext": n["ext_ip"] if String(m["ext"]) == "" else m["ext"]}, true)
			m["log"].append("natpmp: mapped")
			return m
		m["log"].append("natpmp: " + String(n.get("err", "")))
		if n.get("answered", false) and String(m["ext"]) == "":
			m["ext"] = String(n.get("ext_ip", ""))
		if p.get("answered", false) or n.get("answered", false):
			break                                     # found the router; it said no
	return m


## Worker thread: renew (lifetime LEASE) or delete (lifetime 0) a PCP / NAT-PMP / UPnP mapping.
static func refresh(m: Dictionary, port: int, lifetime: int) -> Dictionary:
	match String(m.get("method", "")):
		"upnp":
			if lifetime == 0 and m.get("upnp") != null:
				(m["upnp"] as UPNP).delete_port_mapping(port, "UDP")
			return {"ok": true}
		"pcp":
			return pcp_map(m["gw"], m["client_ip"], m["nonce"], port, lifetime)
		"natpmp":
			return natpmp_map(m["gw"], port, lifetime, false)
	return {"ok": false}


## Main thread on quit: delete a PCP / NAT-PMP mapping without waiting for the answer.
static func delete_now(m: Dictionary, port: int) -> void:
	var req := PackedByteArray()
	match String(m.get("method", "")):
		"upnp":
			if m.get("upnp") != null:
				(m["upnp"] as UPNP).delete_port_mapping(port, "UDP")
			return
		"pcp": req = pcp_map_request(m["client_ip"], m["nonce"], port, 0)
		"natpmp": req = natpmp_map_request(port, 0)
		_: return
	var s := PacketPeerUDP.new()
	if s.bind(0) == OK:
		s.set_dest_address(m["gw"], PCP_PORT)
		s.put_packet(req)
		s.put_packet(req)
		s.close()


## Worker thread: the public address from STUN (one Binding Request, fallback server). "" if none.
static func stun_public_ip() -> String:
	for srv in STUN_SERVERS:
		var ip := IP.resolve_hostname(srv[0], IP.TYPE_IPV4)
		if not ip.is_valid_ip_address():
			continue
		var txid := _random_bytes(12)
		var r := _exchange(ip, srv[1], stun_request(txid), func(b: PackedByteArray) -> Dictionary:
			var p := stun_parse(b, txid)
			return p if p["ok"] else {}, [500, 1000, 1500])
		if not r.is_empty():
			return String(r["ip"])
	return ""


## Worker thread: hairpin probe. The game port is held by ENet, so open a short-lived test port
## with the same method, listen on it, and send a token to public_ip:test_port from another
## socket. "ok" if it arrives; "unknown" otherwise (many routers don't hairpin).
static func hairpin(m: Dictionary, public_ip: String, game_port: int) -> String:
	if not m.get("ok", false) or public_ip == "":
		return "unknown"
	var listen := PacketPeerUDP.new()
	var tp := 0
	for p in [game_port + 11, game_port + 12, game_port + 13]:
		if listen.bind(p) == OK:
			tp = p
			break
	if tp == 0:
		return "unknown"
	var probe := m.duplicate()
	var ok := false
	match String(m["method"]):
		"upnp": ok = (m["upnp"] as UPNP).add_port_mapping(tp, tp, "Take It Back check", "UDP", 120) == UPNP.UPNP_RESULT_SUCCESS
		"pcp":
			probe["nonce"] = _random_bytes(12)
			ok = pcp_map(m["gw"], m["client_ip"], probe["nonce"], tp, 120).get("ok", false)
		"natpmp": ok = natpmp_map(m["gw"], tp, 120, false).get("ok", false)
	var got := "unknown"
	if ok:
		var token := _random_bytes(8)
		var send := PacketPeerUDP.new()
		if send.bind(0) == OK:
			send.set_dest_address(public_ip, tp)
			for i in 6:
				send.put_packet(token)
				var t_end := Time.get_ticks_msec() + 200
				while Time.get_ticks_msec() < t_end and got != "ok":
					while listen.get_available_packet_count() > 0:
						if listen.get_packet() == token:
							got = "ok"
					OS.delay_msec(10)
				if got == "ok":
					break
			send.close()
		refresh(probe, tp, 0)
	listen.close()
	return got


## Worker thread: the whole check. Returns the signals verdict() reads.
static func check(m: Dictionary, port: int, auto_off: bool) -> Dictionary:
	var stun := stun_public_ip()
	var router_ext := String(m.get("ext", ""))
	if not router_ext.is_valid_ip_address():
		router_ext = ""
	var sig := {"mapped": bool(m.get("ok", false)), "method": String(m.get("method", "")), "router_ext": router_ext,
		"stun_ip": stun, "hairpin": "unknown", "auto_off": auto_off}
	if sig["mapped"] and not is_cgnat(router_ext, stun):
		sig["hairpin"] = hairpin(m, stun if stun != "" else router_ext, port)
	return sig
