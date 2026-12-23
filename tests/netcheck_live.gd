extends SceneTree
## MANUAL live probe of this PC's network (talks to the router and one STUN server; never run in
## CI). Prints which mapping method worked and the verdict, never an address. Removes the mapping.
## Run:  godot --headless --path . -s res://tests/netcheck_live.gd -- --no-save --live


func _initialize() -> void:
	if not "--live" in OS.get_cmdline_user_args():
		print("netcheck_live: pass --live to talk to the router and a STUN server")
		quit(0)
		return
	var t0 := Time.get_ticks_msec()
	var gws := NetCheck.find_gateways(OnlineHelp.lan_ips())
	print("gateways found: %d" % gws.size())
	var m := NetCheck.open_port(Net.PORT)
	for line in m["log"]:
		print("  ", line)
	print("mapping: %s via %s, router reports external address: %s, lease %d s  (%d ms)" % [
		"OK" if m["ok"] else "failed", m["method"] if m["method"] != "" else "-",
		"yes" if String(m["ext"]).is_valid_ip_address() else "no", m["lifetime"], Time.get_ticks_msec() - t0])
	t0 = Time.get_ticks_msec()
	var sig := NetCheck.check(m, Net.PORT, false)
	print("STUN: %s, CGNAT: %s, hairpin: %s  (%d ms)" % ["public IP obtained" if sig["stun_ip"] != "" else "no answer",
		"yes" if NetCheck.is_cgnat(sig["router_ext"], sig["stun_ip"]) else "no", sig["hairpin"], Time.get_ticks_msec() - t0])
	var v := NetCheck.verdict(sig)
	print("verdict: %s. %s" % [v["title"], v["fix"]])
	if m["ok"]:
		print("removed mapping: ", NetCheck.refresh(m, Net.PORT, 0).get("ok", false))
	quit(0)
