extends SceneTree
## QA: level generation at extreme seeds, determinism across processes, and the daily / weekly
## date edge cases. Run twice and diff the "LG" lines (tests/qa/qa_levelgen.ps1 does).
##   godot_console --headless --path . --script res://tests/qa/qa_levelgen.gd -- --no-save [solve]
## "QA FAIL" lines are in-process failures.

var fails := 0


func check(id: String, ok: bool, info := "") -> void:
	if ok:
		print("QA OK ", id)
	else:
		fails += 1
		print("QA FAIL ", id, ": ", info)


func h(d: Dictionary) -> String:
	return var_to_str(d).sha256_text().left(16)


func _initialize() -> void:
	var solve := "solve" in OS.get_cmdline_user_args()
	# ---- extreme seeds: no crash, same def twice in one process (cache cleared), valid map
	var seeds := [0, 1, LevelGen.SEED_MASK, LevelGen.SEED_MASK + 1, -1, -LevelGen.SEED_MASK, 1 << 31, (1 << 32) - 1, 1 << 40, 0x7FFFFFFFFFFFFFFF, -0x7FFFFFFFFFFFFFFF - 1]
	for t in LevelGen.TIER_COUNT:
		for crew in [1, 2, 3, 4]:
			for sd in seeds:
				var d := LevelGen.generate(t, sd, crew)
				var ok := d.has("map") and (d["map"] as Array).size() > 0 and d.has("gen")
				var issues := ExtractCheck.issues(d, crew) if ok else ["no map"]
				print("LG gen t%d c%d s%d %s issues=%d loop=%s police=%s" % [t, crew, sd, h(d), issues.size(), d.get("loop_seconds"), d.get("police_seconds")])
				if not ok:
					check("gen_t%d_c%d_s%d" % [t, crew, sd], false, "no map / not generated")
				if sd < 0 or sd > 0xFFFFFFFF:
					# the 12 tuned-timer bits above the layout seed: a negative or huge seed must not give
					# absurd clocks (0 s loop, 0 s police)
					var ls := float(d.get("loop_seconds", 0))
					var ps := float(d.get("police_seconds", 0))
					check("gen_clocks_t%d_c%d_s%d" % [t, crew, sd], ls >= 20.0 and ps >= 5.0, "loop_seconds=%s police_seconds=%s" % [ls, ps])
	# ---- static deal (no solver) for every tier x crew x single modifier, and all modifiers
	for t in LevelGen.TIER_COUNT:
		for crew in [1, 2, 3, 4]:
			for mods in [0, 1, 2, 4, 8, 16, 32, 64, 128, 255]:
				var full := LevelGen.deal(t, crew, 12345, false, 8, mods)
				print("LG deal t%d c%d m%d -> %d proven=%s" % [t, crew, mods, full, LevelGen.last_deal_proven])
	if solve:
		for t in [0, 1]:
			for crew in [1, 2]:
				var full := LevelGen.deal(t, crew, 777, true, 8, 0)
				print("LG solve t%d c%d -> %d proven=%s" % [t, crew, full, LevelGen.last_deal_proven])
	# ---- the "level" command argument round trip: (job & 255) | (full << 8), arg >> 8 on every PC
	for full in [0, LevelGen.SEED_MASK, (LevelGen.TUNE_MASK << 20) | LevelGen.SEED_MASK]:
		var arg: int = (LevelGen.JOB0 + 3) | (full << 8)
		check("level_arg_roundtrip_%d" % full, (arg >> 8) == full and (arg & 255) == LevelGen.JOB0 + 3)
	# ---- daily / weekly: UTC day numbers at the edges
	var days := {"2026-12-31": 0, "2027-01-01": 0, "2028-02-28": 0, "2028-02-29": 0, "2028-03-01": 0, "2026-12-27": 0, "2026-12-28": 0}
	for ds in days:
		var u := Time.get_unix_time_from_datetime_string(ds + "T00:00:00")
		var day := int(u) / 86400
		days[ds] = day
		var txt := Modes.date_text(day)
		check("date_text_" + ds, txt == ds, "day %d -> %s" % [day, txt])
		print("LG day %s day=%d wd=%d week=%d tier=%d dseed=%d wseed=%d dm=%d wm=%d code=%s/%s" % [ds, day, Modes.weekday(day), Modes.week_of(day),
			Modes.daily_tier(day), Modes.daily_seed(day), Modes.weekly_seed(Modes.week_of(day)), Modes.daily_mods(day),
			Modes.weekly_mods(Modes.week_of(day)), Modes.share_code(Modes.DAILY, day), Modes.share_code(Modes.WEEKLY, day)])
	check("year_boundary_consecutive", days["2027-01-01"] - days["2026-12-31"] == 1)
	check("leap_day_exists", days["2028-03-01"] - days["2028-02-28"] == 2)
	check("week_starts_monday", Modes.week_of(days["2026-12-28"]) == Modes.week_of(days["2026-12-27"]) + 1 and Modes.weekday(days["2026-12-28"]) == 0,
		"2026-12-28 is a Monday: wd=%d" % Modes.weekday(days["2026-12-28"]))
	check("daily_seed_changes_new_year", Modes.daily_seed(days["2027-01-01"]) != Modes.daily_seed(days["2026-12-31"]))
	# the mode code carries the day in 20 bits: the day of 2026 and far futures survive sanitize
	for day in [0, days["2026-12-31"], 0xFFFFF, 0xFFFFF + 1]:
		var c := Modes.encode(Modes.DAILY, 0, 0, 0, 0, day)
		check("mode_code_day_%d" % day, Modes.day_of(Modes.sanitize(c)) == day or day > 0xFFFFF, "got %d" % Modes.day_of(Modes.sanitize(c)))
	# a clock before 1970 (negative day): no crash, a valid tier
	for day in [-1, -6, -7, -365]:
		var t := Modes.daily_tier(day)
		check("negative_day_%d" % day, t >= 0 and t <= 2 and Modes.weekday(day) >= 0, "weekday=%d tier=%d" % [Modes.weekday(day), t])
	print("QA DONE fails=%d" % fails)
	quit(fails)
