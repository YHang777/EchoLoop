extends SceneTree
## QA: damaged, hand-edited, injected and future-version save / settings files.
## MUST run with a throw-away user dir (it writes user://echo_loop_save.cfg and settings.cfg):
##   tests/qa/qa_save_corrupt.ps1      (sets APPDATA to a temp folder, then runs this)
## Prints "QA FAIL <case>: ..." per finding. Exit code = failures.

const SAVE := "user://echo_loop_save.cfg"
const SET := "user://settings.cfg"
var fails := 0


func check(id: String, ok: bool, info: String) -> void:
	if ok:
		print("QA OK ", id)
	else:
		fails += 1
		print("QA FAIL ", id, ": ", info)


func _initialize() -> void:
	var ud := OS.get_user_data_dir()
	if ud.findn("Temp") < 0 and ud.findn("qa") < 0:
		push_error("qa_save_corrupt: refusing to run on the real user dir " + ud)
		quit(99)
		return
	_run.call_deferred()


func wipe() -> void:
	var d := DirAccess.open("user://")
	for f in d.get_files():
		if f.begins_with("echo_loop_save") or f.begins_with("settings.cfg"):
			d.remove(f)


func write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func boot() -> Node:
	var g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	await process_frame
	await process_frame
	return g


func kill(g: Node) -> void:
	g.queue_free()
	await process_frame
	await process_frame


func files() -> PackedStringArray:
	return DirAccess.open("user://").get_files()


func _run() -> void:
	wipe()
	# ---- baseline: a real save written by the game
	var g = await boot()
	g.prog.crew_fund = 12345
	g.prog.rep = 777
	g.prog.persist = true
	g.prog.save()
	await kill(g)
	var base := FileAccess.get_file_as_string(SAVE)
	check("baseline_written", base.find("crew_fund=12345") >= 0, base.left(200))
	var prog_line := "crew_fund=12345"

	var cases := {
		"empty_file": "",
		"binary_garbage": "\u0001\u0002\u00ff[[[[\n=====\nzzzz\u0000",
		"truncated_half": base.left(base.length() / 2),
		"negative_money": base.replace(prog_line, "crew_fund=-500\nrep=-1"),
		"huge_int": base.replace(prog_line, "crew_fund=99999999999999999999999"),
		"inf_nan": base.replace(prog_line, "crew_fund=inf\npersonal_cut=nan"),
		"string_money": base.replace(prog_line, "crew_fund=\"lots\""),
		"wrong_types": base.replace(prog_line, "crew_fund=1\nowned=[1, 2, 3]\nstock={\"smoke_charge\": -4, \"door_wedge\": 1000000000}\nloadout={\"seats\": [1, 2, 3, 4]}\nperks=7\nintel={\"0\": [1, \"x\"]}\noutfit=5\nwardrobe=[1]\nhistory=\"x\""),
		"loadout_bad_kit": base.replace(prog_line, "crew_fund=1\nloadout={\"seats\": [{\"kit\": [[5, 5], \"abc\", null]}, {\"kit\": \"abc\", \"tools\": 4}, {}, {}], \"echo\": 3, \"cell\": \"yes\"}"),
		"object_injection": base.replace(prog_line, "crew_fund=Object(Node,\"name\":\"evil\")"),
		"resource_injection": base.replace(prog_line, "crew_fund=Resource(\"res://icon.png\")"),
		"future_version": base + "\n[meta]\nversion=99\nformat=\"v9\"\n[progression_v2]\ncrew_fund=5\n",
		"modes_garbage": base + "\n[modes]\nboards={\"d99999999999999999999999\": [{\"score\": 5}], \"w-5\": [], 7: 1}\nspree={\"active\": true, \"seed\": -1, \"stage\": 999, \"log\": \"x\"}\nmastery={\"-1\": 9, \"999\": 1}\ncounters=[]\n",
		"duplicate_keys": base.replace(prog_line, "crew_fund=5\ncrew_fund=6000"),
		"huge_history": base.replace(prog_line, "crew_fund=1\nhistory=[" + ",".join(PackedStringArray(range(20000).map(func(i): return "{\"net\": 1}"))) + "]"),
	}
	for name in cases:
		wipe()
		write(SAVE, cases[name])
		var t0 := Time.get_ticks_msec()
		g = await boot()
		var ms := Time.get_ticks_msec() - t0
		var info := "fund=%s rep=%s msg='%s' edited=%s files=%s boot=%dms" % [g.prog.crew_fund, g.prog.rep, g.title_msg, g.prog.save_edited, files(), ms]
		print("INFO ", name, ": ", info)
		var ok: bool = typeof(g.prog.crew_fund) == TYPE_INT and g.prog.crew_fund >= 0 and g.prog.crew_fund <= Progression.MAX_MONEY
		# the game must be able to save over it and read its own save back
		g.prog.save()
		var c := ConfigFile.new()
		var rl := c.load(SAVE)
		var txt := FileAccess.get_file_as_string(SAVE)
		ok = ok and rl == OK and txt.find("Object(") < 0 and txt.find("Resource(") < 0
		check("save_" + name, ok, info + " reload=%d" % rl)
		if name == "binary_garbage" or name == "truncated_half":
			var kept := Array(files()).any(func(f): return f.find(".corrupt-") >= 0)
			check("backup_" + name, kept and g.title_msg != "", "corrupt backup kept=%s, player told=%s" % [kept, g.title_msg != ""])
		await kill(g)
	# ---- interrupted write: only a .tmp, and a broken main file with a good .tmp
	wipe()
	write(SAVE + ".tmp", base)
	g = await boot()
	check("tmp_only_recovered", g.prog.crew_fund == 12345, "fund=%d" % g.prog.crew_fund)
	await kill(g)
	wipe()
	write(SAVE, "garbage[[[")
	write(SAVE + ".tmp", base)
	g = await boot()
	check("corrupt_main_good_tmp", g.prog.crew_fund == 12345 and g.title_msg == "", "fund=%d msg=%s" % [g.prog.crew_fund, g.title_msg])
	await kill(g)
	# ---- purchase then crash before save: money and stock must stay consistent
	wipe()
	write(SAVE, base)
	g = await boot()
	var before: int = g.prog.crew_fund
	var bought: bool = g.prog.buy("smoke_charge")
	var after: int = g.prog.crew_fund
	await kill(g)        # "quit" without any explicit save
	g = await boot()
	print("INFO quit_mid_purchase: bought=%s fund %d -> %d, after relaunch %d stock=%s" % [bought, before, after, g.prog.crew_fund, g.prog.stock])
	check("purchase_persisted", not bought or g.prog.crew_fund == after, "bought but relaunch shows fund %d (expected %d)" % [g.prog.crew_fund, after])
	await kill(g)
	# ---- settings.cfg abuse
	var st := GameSettings.inst()
	var set_cases := {
		"binds_ints": "[settings]\nvsync=1\n[input]\np1_use=[1, 2, 3]\n",
		"binds_null": "[input]\np1_use=[null, null, null]\np1_up=\"W\"\n",
		"float_choice": "[settings]\nfps_limit=6.0\nvsync=0.0\npreset=4\n",
		"bad_lists": "[settings]\nresolution=\"0x0\"\nmonitor=99\noutput_device=\"No Such Device\"\n",
		"bad_lists2": "[settings]\nresolution=\"abc\"\nmonitor=-3\n",
		"huge_res": "[settings]\nresolution=\"100000x100000\"\n",
		"nan_sliders": "[settings]\nrender_scale=nan\nfov=inf\nmouse_sens=-5.0\nvol_master=1e30\n",
		"preset_oob": "[settings]\npreset=99\nshadows=-1\naa=77\n",
	}
	for name in set_cases:
		wipe()
		write(SET, set_cases[name])
		st.reset_all(false)
		st.load_file()
		st.apply_bindings()
		var bad := []
		for r in st.schema:
			var v = st.values.get(r["id"])
			if r["type"] == "slider" and (typeof(v) != TYPE_FLOAT or not is_finite(v) or v < r["min"] or v > r["max"]):
				bad.append("%s=%s" % [r["id"], v])
			if r["type"] == "choice" and typeof(v) != TYPE_INT:
				bad.append("%s=%s(%s)" % [r["id"], v, type_string(typeof(v))])
		var res = st.values.get("resolution")
		var mon = st.values.get("monitor")
		print("INFO settings %s: resolution=%s monitor=%s output=%s p1_use=%s bad=%s" % [name, res, mon, st.values.get("output_device"), st.binds.get("p1_use"), bad])
		check("settings_" + name, bad.is_empty(), "non-normal values kept: %s" % [bad])
	# unbind every key, then is there any way to act?
	st.reset_all(false)
	for a in st.binds:
		for s in 3:
			st.bind(a, s, "")
	var any := 0
	for a in st.binds:
		any += InputMap.action_get_events(a).size() if InputMap.has_action(a) else 0
	print("INFO unbind_all: %d events left on the rebindable actions" % any)
	st.reset_all(false)
	wipe()
	print("QA DONE fails=%d" % fails)
	quit(fails)
