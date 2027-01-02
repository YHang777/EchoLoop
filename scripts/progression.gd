class_name Progression
extends Node
## Meta-progression ("after the heist"), MVP slice of docs/PROGRESSION.md:
## the item catalog, the wallet (Crew Fund, Personal Cut, Rep / Crew Rank, Heat),
## owned items + loadout, the payout after a heist, the hideout menu and the
## "loadout" / "trim" / "delay" net commands.
##
## Saved under [progression] in the game's own ConfigFile (user://echo_loop_save.cfg);
## other sections ([progress], [settings], [stars]) are left alone.
##
## Working items ("mvp": true): Tension Wrench Set, Contact Mic, Carry Harness, Police
## Scanner, Smoke Charge, Door Wedge, Echo Trim, Delay Line, Paradox Damper, Extra Loop Cell;
## the intel (Blueprint, Guard Schedule, Camera Feed, Insider Tip: visual only, the tablet);
## the crew perks (Quick Fingers, Soft Step, Packmule, Cool Head: one point per Crew Rank,
## free respec, per seat in the "loadout" code). The rest of the catalog is data and is not
## shown. The simulation side lives in gear.gd.
##
## Wardrobe (cosmetics.gd): ~25 looks bought with your own Personal Cut. Visual only: the
## outfit travels in the seats info (Net.seat_style), never in a sim command or the hash.

const SECTION := "progression"
const START_FUND := 500
const FENCE_CUT := 0.25
const CREW_SHARE := 0.70
const BAIL := 150
const KIT_CAP := 4
const TOOL_SLOTS := 2
const SELL_BACK := 0.5
const CLEANER := 300              # $ x current Heat to drop it by 1
const LAB_RANK := 5               # Echo Lab opens at this Crew Rank
const WORKSHOP_PRICE := {2: 2000, 3: 8000}
const MAX_DELAY_TICKS := 180      # Delay Line: up to 3 s per ghost
# save sanity limits (a hand-edited save is clamped to these on load: docs/SECURITY.md)
const MAX_MONEY := 999_999_999
const MAX_REP := 10_000_000
const MAX_STOCK := 99
const MAX_CLEARS := 1_000_000
const GearHud := preload("res://scripts/gear_hud.gd")
const PayoutUi := preload("res://scripts/payout_ui.gd")
const HideoutUi := preload("res://scripts/hideout_ui.gd")
const GearFx := preload("res://scripts/gear_fx.gd")
const Gadgets3D := preload("res://scripts/gadgets3d.gd")
const LOCKPICK_TOOLS := ["tension_wrench", "contact_mic", "steady_rig", "thermal_drill"]
const SIM_INTEL := {"inside_man": Gear.C_INSIDE, "bent_cop": Gear.C_BENT, "hot_tip": Gear.C_TIP, "partial_combination": Gear.C_PARTIAL}
const INTEL_BITS := {"blueprint": Fog.I_BLUEPRINT, "guard_schedule": Fog.I_GUARDS, "camera_feed": Fog.I_CAMS,
	"insider_tip": Fog.I_TIP}

## The whole catalog (docs/PROGRESSION.md section 3). Every item works ("mvp": true); the
## rank 10-30 unlocks (design pass 2) ride in the kit codes (Gear.X_* / Gear.C_*).
## req: "" (start), "rank:N", "ws:N" (Workshop tier), "lab:N" (Echo Lab tier), "later" (district / mastery).
const BASE_CATALOG := [
	# ---- 3.1 gadgets: built from Gadgets.DEFS (gadgets.gd) by _build_catalog(), with their Workshop Mk II upgrades
	# ---- 3.2 tools (permanent, Workshop)
	{"id": "tension_wrench", "name": "Tension Wrench Set", "cat": "tool", "price": 600, "req": "", "mvp": true,
		"desc": "Lock-pick sweet spot 20% wider on every pin."},
	{"id": "contact_mic", "name": "Contact Mic", "cat": "tool", "price": 900, "req": "ws:1", "mvp": true,
		"desc": "Cracking blind, the pick ticks audibly in the sweet spot and the needle slows (x0.8 to x0.65)."},
	{"id": "steady_rig", "name": "Steady Rig", "cat": "tool", "price": 1200, "req": "rank:14", "mvp": true,
		"desc": "Your first missed press per safe doesn't drop a pin."},
	{"id": "carry_harness", "name": "Carry Harness", "cat": "tool", "price": 800, "req": "", "mvp": true,
		"desc": "Loot weight penalties cut by 40%: money bag 75% to 85% speed, gold 55% to 73%."},
	{"id": "soft_soles", "name": "Soft Soles", "cat": "tool", "price": 700, "req": "rank:10", "mvp": true,
		"desc": "Guards and cameras fill suspicion 25% slower on you."},
	{"id": "pitching_brace", "name": "Pitching Arm Brace", "cat": "tool", "price": 500, "req": "rank:15", "mvp": true,
		"desc": "Throw range +35%."},
	{"id": "shoulder_pads", "name": "Shoulder Pads", "cat": "tool", "price": 400, "req": "rank:11", "mvp": true,
		"desc": "Shove cooldown -40%, shove impulse +30%."},
	{"id": "spotter_earpiece", "name": "Spotter Earpiece", "cat": "tool", "price": 1000, "req": "rank:17", "mvp": true,
		"desc": "As the spotter, you read the safe from twice as far from the terminal."},
	{"id": "police_scanner", "name": "Police Scanner", "cat": "tool", "price": 1100, "req": "ws:2", "mvp": true,
		"desc": "The police arrive 4 s later on every heist, and the HUD shows the exact ETA."},
	{"id": "thermal_drill", "name": "Thermal Drill", "cat": "tool", "price": 2500, "req": "rank:26", "mvp": true,
		"desc": "Hold E at a safe for 12 s and it opens with no lock-pick. Loud: guards hear it every second."},
	# ---- 3.3 echo-tech (one crew echo slot)
	{"id": "echo_trim", "name": "Echo Trim", "cat": "echo", "price": 1500, "req": "lab:1", "mvp": true,
		"desc": "In the briefing, cut the tail of any echo's recording: it stops there and stands still for the rest of the loop."},
	{"id": "delay_line", "name": "Delay Line", "cat": "echo", "price": 1500, "req": "lab:1", "mvp": true,
		"desc": "In the briefing, start any echo up to 3 s later. Fixes timing without replaying a loop."},
	{"id": "extra_loop_cell", "name": "Extra Loop Cell", "cat": "consumable", "price": 300, "req": "", "mvp": true,
		"desc": "+1 loop for this heist. Par doesn't change, so stars still need a clean plan. Only spent if you use the extra loop."},
	{"id": "loop_stretcher", "name": "Loop Stretcher", "cat": "consumable", "price": 250, "req": "rank:18", "mvp": true,
		"desc": "+5 s of loop time for this heist."},
	{"id": "paradox_damper", "name": "Paradox Damper", "cat": "echo", "price": 2500, "req": "lab:1", "mvp": true,
		"desc": "The first time an echo is cuffed each loop, the police aren't called. Your past mistakes stop ending your present."},
	{"id": "phase_coat", "name": "Phase Coat", "cat": "echo", "price": 3000, "req": "rank:16", "mvp": true,
		"desc": "Your echoes are invisible to cameras."},
	{"id": "residual_copy", "name": "Residual Copy", "cat": "echo", "price": 5000, "req": "rank:23", "mvp": true,
		"desc": "End a loop holding a key or keycard and a copy waits at your spawn next loop."},
	# ---- 3.4 intel (per contract; visual only: what this crew's tablets show)
	{"id": "blueprint", "name": "Blueprint", "cat": "intel", "price": 200, "req": "", "mvp": true,
		"desc": "The building's floor plan: the whole layout shows on the tablet from the start. Secrets, devices and loot stay unscouted."},
	{"id": "guard_schedule", "name": "Guard Schedule", "cat": "intel", "price": 150, "req": "", "mvp": true,
		"desc": "Every guard's patrol route on the tablet, and where each guard is right now, even out of sight."},
	{"id": "camera_feed", "name": "Camera Feed", "cat": "intel", "price": 150, "req": "", "mvp": true,
		"desc": "Every camera and its sweeping cone on the tablet, scouted or not."},
	{"id": "insider_tip", "name": "Insider Tip", "cat": "intel", "price": 250, "req": "rank:3", "mvp": true,
		"desc": "Someone who works there marks one secret's location on the tablet. You still have to find how it opens."},
	{"id": "inside_man", "name": "Inside Man", "cat": "intel", "price": 400, "req": "rank:22", "mvp": true,
		"desc": "The door nearest the crew's spawn starts wedged open, every loop of this contract."},
	{"id": "partial_combination", "name": "Partial Combination", "cat": "intel", "price": 350, "req": "rank:12", "mvp": true,
		"desc": "The safe's first pin is already set."},
	{"id": "bent_cop", "name": "Bent Cop", "cat": "intel", "price": 500, "req": "rank:24", "mvp": true,
		"desc": "Police +8 s for this contract."},
	{"id": "hot_tip", "name": "Hot Tip", "cat": "intel", "price": 250, "req": "rank:19", "mvp": true,
		"desc": "One extra diamond waits next to the safe."},
	# ---- 3.5 crew perks (points: one per Crew Rank; per player, free respec)
	{"id": "quick_fingers", "name": "Quick Fingers", "cat": "perk", "price": 1, "req": "", "mvp": true,
		"desc": "Your lock-pick sweet spot is 15% wider (stacks with the Tension Wrench Set)."},
	{"id": "soft_step", "name": "Soft Step", "cat": "perk", "price": 1, "req": "rank:2", "mvp": true,
		"desc": "Guards hear you sprint from half as far away (0.75 tiles instead of 1.5)."},
	{"id": "packmule", "name": "Packmule", "cat": "perk", "price": 2, "req": "rank:3", "mvp": true,
		"desc": "Loot slows you 30% less: the gold bar 55% → 68% speed (stacks with the Carry Harness)."},
	{"id": "cool_head", "name": "Cool Head", "cat": "perk", "price": 2, "req": "rank:5", "mvp": true,
		"desc": "Guards and cameras fill their suspicion 20% slower while watching you."},
	{"id": "light_feet", "name": "Light Feet", "cat": "perk", "price": 1, "req": "rank:13", "mvp": true,
		"desc": "+5% move speed with empty hands."},
	{"id": "quick_hands", "name": "Quick Hands", "cat": "perk", "price": 1, "req": "rank:20", "mvp": true,
		"desc": "Snatch and rescue range +50%."},
	{"id": "ghost_whisperer", "name": "Ghost Whisperer", "cat": "perk", "price": 1, "req": "rank:21", "mvp": true,
		"desc": "Your echoes run silent: guards never hear an echo of yours sprint."},
	{"id": "silver_tongue", "name": "Silver Tongue", "cat": "perk", "price": 2, "req": "rank:27", "mvp": true,
		"desc": "The fence takes 5% less."},
	# ---- 3.6 cosmetics: the wardrobe (cosmetics.gd). The old data-only entries (Tailored Suit,
	# Matte Mask, Echo Tint, Lounge Decor, Trophy Case) were removed: the wardrobe covers them.
	# Echo Swap, Stasis Field, Chrono Scrubber, Splice Point and Alternate Entry were removed too
	# (docs/CHANGELOG_DESIGN.md): every item left in the catalog works.
]

## The whole catalog: BASE_CATALOG + every gadget (Gadgets.DEFS) and its Mk II upgrade.
static var CATALOG: Array = _build_catalog()


static func _build_catalog() -> Array:
	var out: Array = []
	for id in Gadgets.IDS:
		if id == "":
			continue
		var d: Dictionary = Gadgets.DEFS[id]
		out.append({"id": id, "name": d["name"], "cat": "gadget", "price": d["price"], "kit": d["kit"], "req": d["req"],
			"mvp": true, "desc": d["desc"], "counter": d.get("counter", "")})
	for it in BASE_CATALOG:
		out.append(it)
	for id in Gadgets.IDS:
		if id == "":
			continue
		var d: Dictionary = Gadgets.DEFS[id]
		out.append({"id": Gadgets.mk2_id(id), "name": "%s Mk II" % d["name"], "cat": "upgrade", "gadget": id, "price": d["mk2_price"],
			"req": d["mk2_req"], "mvp": true, "desc": "%s: %s" % [d["mk2"], d["mk2_desc"]]})
	out.append({"id": "kit_bag", "name": "Kit Bag", "cat": "upgrade", "gadget": "", "price": 1200, "req": "ws:2", "mvp": true,
		"desc": "Every player carries one more kit point of gadgets (capacity 4 to 5)."})
	return out


## Heat 0-5: what each level adds (cumulative) and its payout multiplier.
const HEAT_RULES := [
	"No extra security",
	"Police arrive 2 s sooner",
	"Cameras sweep 20% faster",
	"One extra guard (heists with guards)",
	"Guards and cameras notice you 25% faster",
	"Lockdown: the terminal is offline for the first 10 s",
]

var game                          # game.gd
var cfg: ConfigFile               # the game's save file object (shared)
var save_path := "user://echo_loop_save.cfg"
var persist := true               # false in tests: never write to disk

# ---- wallet + inventory (saved)
var crew_fund := START_FUND
var personal := 0
var rep := 0
var heat := 0
var owned := {}                   # tool / echo id -> true
var stock := {}                   # consumable id -> count
var workshop := 1
var clears := {}                  # "level index" -> wins
var history: Array = []           # last payouts (short summaries)
var loadout := {}                 # {"seats": [{tools: [ids], kit: [[gadget id, n] x3]} x4], "echo": id, "cell": bool}
var wardrobe := {}                # cosmetic id -> true (bought with the Personal Cut; defaults are free)
var outfit := {}                  # slot -> cosmetic id (Cosmetics.SLOTS)
var perks := {}                   # perk id -> true (this player's Crew Board)
var intel := {}                   # "level index" -> [intel ids] bought for that contract (spent when it pays out / busts)
var save_edited := false          # the save's integrity signature didn't match (noted, never punished)
var coach_seen := {}              # coach card id -> true (Onboarding: shown once, the first time it appears)
var records := {}                 # local leaderboards: key -> {"ticks", "loops", "haul", "runs", "crew"} (record_run)
var star_goals := {}              # "job id" -> bitmask of the heist's 3 star goals ever met (results.gd)
var guide_state := 0              # the guided first heist (tutorial.gd): 0 never asked, 1 skipped, 2 finished
var rush_best := {}               # the Rush: "building|crew" -> the most ever carried out in one loop
var combo_best := 0               # most echo combos pulled off in one heist (the "In Sync" trophy)
var combo_total := 0              # echo combos ever (stats)
var trophies := {}                # trophy id -> true (trophies.gd: the hideout's shelf; most unlock a hat)

# ---- session
var synced_code := 0              # the loadout every PC simulates with (set by the "loadout" command)
var synced_kit: Array = [0, 0, 0, 0]   # each seat's gadget kit (the "kit" commands; Gear.encode_kit)
var attempt := {}                 # the heist attempt in progress (for settling it)
var last_payout := {}             # the receipt shown on the payout screen
var hideout: Control
var payout_ui: Control
var gear_hud: Control
var gear_fx: Node
var gadgets_fx: Node
var _layer: CanvasLayer


static func item(id: String) -> Dictionary:
	for it in CATALOG:
		if it["id"] == id:
			return it
	return {}


static func items_in(cat: String) -> Array:
	return CATALOG.filter(func(it): return it["cat"] == cat)


static func money(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("−$" if v < 0 else "$") + s + out     # a true minus sign (U+2212)


## Total Rep needed to reach a Crew Rank (design pass 2): 400, 1000, 1800, 2800, ... 10800 at
## Rank 10, 92800 at Rank 30. Training (~900 rep) ends around Rank 2; a Mastermind job is
## worth ~650 and a Legend job ~1300, so Rank 30 is a long-term goal.
static func rep_for_rank(r: int) -> int:
	return 100 * (r - 1) * (r - 1) + 300 * (r - 1)


static func rank_of(rp: int) -> int:
	var r := 1
	while r < 50 and rp >= rep_for_rank(r + 1):
		r += 1
	return r


## Payout multiplier of a job: hand-made heists by number, dealt jobs by difficulty.
static func contract_mult(level_index: int) -> float:
	if LevelGen.is_dealt(level_index):
		return float(LevelGen.tier_info(LevelGen.tier_of(level_index))["mult"])
	return 1.0 + 0.15 * level_index


## Is this difficulty open to the crew? Crew Rank, and (design pass 2) training: Mastermind
## waits for training heist 3, Legend for all four.
func tier_unlocked(t: int) -> bool:
	if not DemoMode.tier_ok(t):
		return false          # the browser demo: Casing only (scripts/demo_mode.gd)
	return tier_lock_reason(t) == ""


## "" if this difficulty is open, else why not ("Clear training heist 3", "Crew rank 6").
func tier_lock_reason(t: int) -> String:
	var info: Dictionary = LevelGen.tier_info(t)
	var need_train := int(info.get("training", 0))
	for i in need_train:
		if int(clears.get(str(i), 0)) == 0:
			return "Clear training heist %d" % need_train if need_train < 4 else "Finish training"
	if rank() < int(info["rank"]):
		return "Crew rank %d" % int(info["rank"])
	return ""


## Districts open to the crew (bit per LevelGen.STYLE_ORDER entry) by Crew Rank.
func district_mask() -> int:
	var m := 0
	for i in LevelGen.STYLE_ORDER.size():
		if rank() >= int(LevelGen.DISTRICTS[LevelGen.STYLE_ORDER[i]]["rank"]):
			m |= 1 << i
	return m


## Every unlock from Rank 2 to 30, in rank order: [{"rank", "kind", "id", "name"}] for the
## hideout's "next unlocks" display (the UI draws it).
static func unlock_track() -> Array:
	var out: Array = []
	for it in CATALOG:
		var req: String = it.get("req", "")
		if req.begins_with("rank:"):
			out.append({"rank": int(req.get_slice(":", 1)), "kind": String(it["cat"]), "id": String(it["id"]), "name": String(it["name"])})
	for k in LevelGen.DISTRICTS:
		var r := int(LevelGen.DISTRICTS[k]["rank"])
		if r > 1:
			out.append({"rank": r, "kind": "district", "id": k, "name": String(LevelGen.DISTRICTS[k]["name"])})
	for t in LevelGen.TIER_COUNT:
		var r := int(LevelGen.tier_info(t)["rank"])
		if r > 1:
			out.append({"rank": r, "kind": "tier", "id": String(LevelGen.tier_info(t)["id"]), "name": String(LevelGen.tier_info(t)["name"]).capitalize()})
	out.append({"rank": LAB_RANK, "kind": "room", "id": "echo_lab", "name": "Echo Lab"})
	out.sort_custom(func(a, b): return int(a["rank"]) < int(b["rank"]) or (int(a["rank"]) == int(b["rank"]) and String(a["id"]) < String(b["id"])))
	return out


## What reaching rank r unlocked (for the receipt's "Unlocked:" line).
static func unlocks_at(r: int) -> Array:
	return unlock_track().filter(func(u): return int(u["rank"]) == r)


## The first-run path: the first hand-made heist not cleared yet (-1 once all are).
func next_training(g) -> int:
	for i in g.levels.size():
		if int(clears.get(str(i), 0)) == 0:
			return i
	return -1


func training_done(g) -> bool:
	return next_training(g) < 0


func _init() -> void:
	reset_state()


func reset_state() -> void:
	crew_fund = START_FUND
	personal = 0
	rep = 0
	heat = 0
	owned = {}
	stock = {}
	workshop = 1
	clears = {}
	history = []
	loadout = empty_loadout()
	wardrobe = {}
	outfit = Cosmetics.DEFAULT.duplicate()
	perks = {}
	intel = {}
	coach_seen = {}
	records = {}
	star_goals = {}
	guide_state = 0
	rush_best = {}
	combo_best = 0
	combo_total = 0
	trophies = {}
	synced_code = 0
	attempt = {}
	last_payout = {}


static func _empty_seat() -> Dictionary:
	return {"tools": [], "kit": [["", 0], ["", 0], ["", 0]]}


static func empty_loadout() -> Dictionary:
	var seats: Array = []
	for i in 4:
		seats.append(_empty_seat())
	return {"seats": seats, "echo": "", "cell": false}


func rank() -> int:
	return rank_of(rep)


func _ready() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 5
	add_child(_layer)
	gear_hud = GearHud.new()
	gear_hud.prog = self
	_layer.add_child(gear_hud)
	payout_ui = PayoutUi.new()
	payout_ui.prog = self
	_layer.add_child(payout_ui)
	hideout = HideoutUi.new()
	hideout.prog = self
	_layer.add_child(hideout)
	gear_fx = GearFx.new()
	gear_fx.prog = self
	add_child(gear_fx)
	gadgets_fx = Gadgets3D.new()
	gadgets_fx.prog = self
	add_child(gadgets_fx)
	if game != null:
		game.net.seats_changed.connect(_on_seats_changed)
	push_profile()


# ---------------------------------------------------------------- save / load

func load_from(c: ConfigFile) -> void:
	cfg = c
	reset_state()
	# Every value is type-checked and clamped: a hand-edited or damaged save can't crash the
	# game, go negative, overflow or own things that don't exist (docs/SECURITY.md).
	save_edited = SaveIO.verify(c) < 0
	if save_edited:
		push_warning("The save file was edited by hand: values are clamped to their normal ranges.")
	crew_fund = SaveIO.num(c.get_value(SECTION, "crew_fund", START_FUND), START_FUND, 0, MAX_MONEY)
	personal = SaveIO.num(c.get_value(SECTION, "personal_cut", 0), 0, 0, MAX_MONEY)
	rep = SaveIO.num(c.get_value(SECTION, "rep", 0), 0, 0, MAX_REP)
	heat = SaveIO.num(c.get_value(SECTION, "heat", 0), 0, 0, 5)
	workshop = SaveIO.num(c.get_value(SECTION, "workshop", 1), 1, 1, 3)
	var ow = c.get_value(SECTION, "owned", {})
	if ow is Dictionary:
		for id in ow:
			var it := item(str(id)) if id is String else {}
			if not it.is_empty() and it["cat"] in ["tool", "echo", "upgrade"] and it["mvp"]:
				owned[id] = true
	var st = c.get_value(SECTION, "stock", {})
	if st is Dictionary:
		for id in st:
			var it := item(str(id)) if id is String else {}
			if not it.is_empty() and it["cat"] in ["gadget", "consumable"] and it["mvp"]:
				var n := SaveIO.num(st[id], 0, 0, MAX_STOCK)
				if n > 0:
					stock[id] = n
	var cl = c.get_value(SECTION, "clears", {})
	if cl is Dictionary:
		for k in cl:
			if str(k).is_valid_int() and int(str(k)) >= 0 and int(str(k)) < 64:
				clears[str(int(str(k)))] = SaveIO.num(cl[k], 0, 0, MAX_CLEARS)
	var hi = c.get_value(SECTION, "history", [])
	if hi is Array:
		for e in hi.slice(0, 6):
			if e is Dictionary:
				history.append({"result": str(e.get("result", "")).left(16), "level": str(e.get("level", "")).left(40),
					"net": SaveIO.num(e.get("net", 0), 0, 0, MAX_MONEY), "heat": SaveIO.num(e.get("heat", 0), 0, 0, 5)})
	var lo = c.get_value(SECTION, "loadout") if c.has_section_key(SECTION, "loadout") else null
	if lo is Dictionary and lo.has("seats"):
		loadout = lo.duplicate(true)
	_sanitize_loadout()
	# added after the MVP: older saves simply don't have these keys
	var wd = c.get_value(SECTION, "wardrobe", {})
	wardrobe = {}
	if wd is Dictionary:
		for id in wd:
			if id is String and int(Cosmetics.item(id).get("price", 0)) > 0 and Cosmetics.item(id).get("trophy", "") == "":
				wardrobe[id] = true
	var pk = c.get_value(SECTION, "perks", {})
	perks = pk.duplicate() if pk is Dictionary else {}
	_sanitize_perks()
	var it = c.get_value(SECTION, "intel", {})
	intel = {}
	if it is Dictionary:
		for k in it:
			if it[k] is Array:
				intel[str(k)] = (it[k] as Array).filter(func(id): return id is String and (INTEL_BITS.has(id) or SIM_INTEL.has(id)))
	var cs = c.get_value(SECTION, "coach_seen", {})
	coach_seen = {}
	if cs is Dictionary:
		for k in cs:
			if k is String and k.length() <= 32 and coach_seen.size() < 256:
				coach_seen[k] = true
	var rc = c.get_value(SECTION, "records", {})
	records = {}
	if rc is Dictionary:
		for k in rc:
			if k is String and k.length() <= 40 and rc[k] is Dictionary and records.size() < 128:
				var e: Dictionary = rc[k]
				records[k] = {"ticks": SaveIO.num(e.get("ticks", 0), 0, 0, 1 << 30), "loops": SaveIO.num(e.get("loops", 0), 0, 0, 99),
					"haul": SaveIO.num(e.get("haul", 0), 0, 0, MAX_MONEY), "runs": SaveIO.num(e.get("runs", 0), 0, 0, MAX_CLEARS),
					"crew": SaveIO.num(e.get("crew", 1), 1, 1, 4)}
	var sg = c.get_value(SECTION, "star_goals", {})
	star_goals = {}
	if sg is Dictionary:
		for k in sg:
			if str(k).is_valid_int() and int(str(k)) >= 0 and int(str(k)) < 64:
				var m := SaveIO.num(sg[k], 0, 0, 7)
				if m > 0:
					star_goals[str(int(str(k)))] = m
	guide_state = SaveIO.num(c.get_value(SECTION, "guide", 0), 0, 0, 2)
	rush_best = {}
	var rb = c.get_value(SECTION, "rush_best", {})
	if rb is Dictionary:
		for b in Rush.BUILDINGS.size():
			for n in range(1, 5):
				var m := SaveIO.num(rb.get("%d|%d" % [b, n], 0), 0, 0, 1 << 24)
				if m > 0:
					rush_best["%d|%d" % [b, n]] = m
	combo_best = SaveIO.num(c.get_value(SECTION, "combo_best", 0), 0, 0, 999)
	combo_total = SaveIO.num(c.get_value(SECTION, "combo_total", 0), 0, 0, 1 << 24)
	# trophies (added later: older saves don't have the key, and earn what they already
	# qualify for right here; the game-mode ones follow in refresh_trophies() once Modes loads)
	var tr = c.get_value(SECTION, "trophies", {})
	if tr is Dictionary:
		for k in tr:
			if k is String and Trophies.has(k):
				trophies[k] = true
	refresh_trophies(null, false)
	outfit = Cosmetics.sanitize(c.get_value(SECTION, "outfit", {}), _owned_looks())
	LevelGen.district_mask = district_mask()
	if is_inside_tree():
		push_profile()


func save_to(c: ConfigFile) -> void:
	c.set_value(SECTION, "crew_fund", crew_fund)
	c.set_value(SECTION, "personal_cut", personal)
	c.set_value(SECTION, "rep", rep)
	c.set_value(SECTION, "heat", heat)
	c.set_value(SECTION, "owned", owned)
	c.set_value(SECTION, "stock", stock)
	c.set_value(SECTION, "workshop", workshop)
	c.set_value(SECTION, "clears", clears)
	c.set_value(SECTION, "history", history)
	c.set_value(SECTION, "loadout", loadout)
	c.set_value(SECTION, "wardrobe", wardrobe)
	c.set_value(SECTION, "outfit", outfit)
	c.set_value(SECTION, "perks", perks)
	c.set_value(SECTION, "intel", intel)
	c.set_value(SECTION, "coach_seen", coach_seen)
	c.set_value(SECTION, "records", records)
	c.set_value(SECTION, "star_goals", star_goals)
	c.set_value(SECTION, "guide", guide_state)
	c.set_value(SECTION, "rush_best", rush_best)
	c.set_value(SECTION, "combo_best", combo_best)
	c.set_value(SECTION, "combo_total", combo_total)
	c.set_value(SECTION, "trophies", trophies)
	if game != null and game.get("modes") != null:
		game.modes.save_to(c)            # game modes (modes.gd): boards, mastery, spree, modifiers


func save() -> void:
	if cfg == null:
		return
	save_to(cfg)
	if persist:
		SaveIO.save_atomic(cfg, save_path, true, SaveIO.SAVE_SECTIONS)     # temp file + rename + integrity signature


# ---------------------------------------------------------------- shop rules

## "" if this item can be bought now, else the reason.
func lock_reason(id: String) -> String:
	var it := item(id)
	if it.is_empty():
		return "Unknown item"
	if not it["mvp"]:
		return "Coming soon"
	var req: String = it["req"]
	if req.begins_with("rank:") and rank() < int(req.get_slice(":", 1)):
		return "Crew Rank %s" % req.get_slice(":", 1)
	if req.begins_with("ws:") and workshop < int(req.get_slice(":", 1)):
		return "Workshop %s" % ["I", "II", "III"][int(req.get_slice(":", 1)) - 1]
	if req.begins_with("lab:") and rank() < LAB_RANK:
		return "Echo Lab (Crew Rank %d)" % LAB_RANK
	return ""


func is_consumable(id: String) -> bool:
	return item(id).get("cat", "") in ["gadget", "consumable"]


func can_buy(id: String) -> String:
	var r := lock_reason(id)
	if r != "":
		return r
	if not is_consumable(id) and owned.has(id):
		return "Owned"
	if int(item(id)["price"]) > crew_fund:
		return "Not enough in the Crew Fund"
	return ""


func buy(id: String) -> bool:
	if can_buy(id) != "":
		return false
	crew_fund -= int(item(id)["price"])
	if is_consumable(id):
		stock[id] = int(stock.get(id, 0)) + 1
	else:
		owned[id] = true
	save()
	return true


func sell_price(id: String) -> int:
	return int(int(item(id).get("price", 0)) * SELL_BACK)


func sell(id: String) -> bool:
	# mid-heist the kit is already in the crew's loadout code: selling it now would refund
	# gear the heist still uses (and the stock would only clamp at 0 when it's spent)
	if loadout_locked():
		return false
	if is_consumable(id):
		if int(stock.get(id, 0)) <= 0:
			return false
		stock[id] = int(stock[id]) - 1
	else:
		if not owned.has(id):
			return false
		owned.erase(id)
		if loadout["echo"] == id:
			loadout["echo"] = ""
	crew_fund += sell_price(id)
	_sanitize_loadout()
	save()
	return true


func cleaner_price() -> int:
	return CLEANER * heat


func clean_heat() -> bool:
	if heat <= 0 or crew_fund < cleaner_price():
		return false
	crew_fund -= cleaner_price()
	heat -= 1
	save()
	return true


func workshop_upgrade_price() -> int:
	return int(WORKSHOP_PRICE.get(workshop + 1, 0))


func upgrade_workshop() -> bool:
	var p := workshop_upgrade_price()
	if p <= 0 or crew_fund < p:
		return false
	crew_fund -= p
	workshop += 1
	save()
	return true


# ---------------------------------------------------------------- loadout

func kit_cap() -> int:
	return KIT_CAP + (1 if owned.has("kit_bag") else 0)


func kit_used(seat: int) -> int:
	var n := 0
	for sl in loadout["seats"][seat]["kit"]:
		if String(sl[0]) != "":
			n += int(sl[1]) * int(Gadgets.def(sl[0]).get("kit", 1))
	return n


## Total of a gadget assigned across seats (the crew shares one stock). Legacy keys
## "smoke" / "wedge" mean the smoke charge / door wedge.
func assigned(key: String, seats_in_use := 4) -> int:
	var id: String = {"smoke": "smoke_charge", "wedge": "door_wedge"}.get(key, key)
	var n := 0
	for i in seats_in_use:
		for sl in loadout["seats"][i]["kit"]:
			if sl[0] == id:
				n += int(sl[1])
	return n


## Gadgets a seat could put in slot k: in stock, unlocked, not in its other slots.
func slot_choices(seat: int, k: int) -> Array:
	var out: Array = [""]
	var kit: Array = loadout["seats"][seat]["kit"]
	for id in Gadgets.IDS:
		if id == "" or lock_reason(id) != "" or int(stock.get(id, 0)) <= 0:
			continue
		var taken := false
		for j in kit.size():
			if j != k and kit[j][0] == id:
				taken = true
		if not taken:
			out.append(id)
	return out


## A/D on a kit slot: the next gadget that fits (one charge of it).
func cycle_slot(seat: int, k: int, dir: int) -> bool:
	var kit: Array = loadout["seats"][seat]["kit"]
	var ch := slot_choices(seat, k)
	var i := ch.find(kit[k][0])
	for step in range(1, ch.size() + 1):
		var id: String = ch[posmod(i + dir * step, ch.size())]
		var old: Array = kit[k].duplicate()
		kit[k] = [id, 1 if id != "" else 0]
		if id == "" or (kit_used(seat) <= kit_cap() and assigned(id) <= int(stock.get(id, 0))):
			save()
			return true
		kit[k] = old
	return false


## +/- one charge in a kit slot (max Gear.SLOT_MAX, the stock and the kit capacity).
func change_slot_n(seat: int, k: int, dir: int) -> String:
	var sl: Array = loadout["seats"][seat]["kit"][k]
	var id: String = sl[0]
	if id == "":
		return "Pick a gadget first."
	var n: int = int(sl[1]) + dir
	if n < 1:
		return ""
	if dir > 0:
		if n > Gear.SLOT_MAX:
			return "A slot holds %d at most." % Gear.SLOT_MAX
		if assigned(id) + 1 > int(stock.get(id, 0)):
			return "None left in stock: buy more."
		if kit_used(seat) + int(Gadgets.def(id)["kit"]) > kit_cap():
			return "Kit is full (capacity %d)." % kit_cap()
	sl[1] = n
	save()
	return ""


func set_tool(seat: int, slot: int, id: String) -> void:
	var tl: Array = loadout["seats"][seat]["tools"]
	while tl.size() <= slot:
		tl.append("")
	tl[slot] = id
	_sanitize_loadout()


## Tools a seat may put in a slot (owned, not already in the other slot, max one lock-pick tool).
func tool_choices(seat: int, slot: int) -> Array:
	var out: Array = [""]
	var tl: Array = loadout["seats"][seat]["tools"]
	var other: String = tl[1 - slot] if tl.size() > 1 - slot else ""
	for it in items_in("tool"):
		var id: String = it["id"]
		if not owned.has(id) or id == other:
			continue
		if id in LOCKPICK_TOOLS and other in LOCKPICK_TOOLS:
			continue
		out.append(id)
	return out


func cycle_tool(seat: int, slot: int, dir: int) -> void:
	var tl: Array = loadout["seats"][seat]["tools"]
	var cur: String = tl[slot] if tl.size() > slot else ""
	var ch := tool_choices(seat, slot)
	var i := ch.find(cur)
	set_tool(seat, slot, ch[posmod(i + dir, ch.size())])
	save()


## Legacy helper (tests): +/- one smoke charge ("smoke") or door wedge ("wedge"), in the
## slot that already holds it or the first free slot.
func change_kit(seat: int, key: String, dir: int) -> bool:
	var id: String = {"smoke": "smoke_charge", "wedge": "door_wedge"}.get(key, key)
	var kit: Array = loadout["seats"][seat]["kit"]
	var k := -1
	for j in kit.size():
		if kit[j][0] == id:
			k = j
	if k < 0:
		if dir < 0:
			return false
		for j in kit.size():
			if kit[j][0] == "":
				k = j
				break
		if k < 0 or int(stock.get(id, 0)) <= assigned(id) or kit_used(seat) + int(Gadgets.def(id)["kit"]) > kit_cap():
			return false
		kit[k] = [id, 1]
		save()
		return true
	if dir < 0 and int(kit[k][1]) <= 1:
		kit[k] = ["", 0]
		save()
		return true
	return change_slot_n(seat, k, dir) == ""


func echo_choices() -> Array:
	var out: Array = [""]
	for it in items_in("echo"):
		if owned.has(it["id"]) and it["mvp"]:
			out.append(it["id"])
	return out


func cycle_echo(dir: int) -> void:
	var ch := echo_choices()
	loadout["echo"] = ch[posmod(ch.find(loadout["echo"]) + dir, ch.size())]
	save()


func toggle_cell() -> void:
	loadout["cell"] = not loadout["cell"] and int(stock.get("extra_loop_cell", 0)) > 0
	save()


## Drops anything no longer owned / in stock / over capacity (and migrates old saves'
## smoke / wedge counts into kit slots).
func _sanitize_loadout() -> void:
	if not (loadout.get("seats") is Array) or loadout["seats"].size() < 4:
		loadout = empty_loadout()
	loadout["seats"] = loadout["seats"].slice(0, 4)
	for i in 4:
		if not (loadout["seats"][i] is Dictionary):
			loadout["seats"][i] = _empty_seat()
	if not (loadout.get("echo", "") is String):
		loadout["echo"] = ""
	for s in loadout["seats"]:
		var keep: Array = []
		var tl = s.get("tools", [])
		for id in (tl if tl is Array else []):
			if id is String and id != "" and owned.has(id) and not keep.has(id) and keep.size() < TOOL_SLOTS:
				if id in LOCKPICK_TOOLS and keep.any(func(k): return k in LOCKPICK_TOOLS):
					continue
				keep.append(id)
		s["tools"] = keep
		var kit = s.get("kit", null)
		if not (kit is Array):
			kit = [["smoke_charge", SaveIO.num(s.get("smoke", 0), 0, 0, Gear.SLOT_MAX)],
				["door_wedge", SaveIO.num(s.get("wedge", 0), 0, 0, Gear.SLOT_MAX)], ["", 0]]
		var clean: Array = []
		for j in Gear.SLOTS:
			var sl = kit[j] if j < kit.size() else null
			var id := ""
			var n := 0
			if sl is Array and sl.size() == 2 and sl[0] is String and Gadgets.is_gadget(sl[0]):
				id = sl[0]
				n = SaveIO.num(sl[1], 0, 0, Gear.SLOT_MAX)
			for prev in clean:
				if prev[0] == id:
					id = ""
			clean.append([id, n] if id != "" and n > 0 else ["", 0])
		s["kit"] = clean
		s.erase("smoke")
		s.erase("wedge")
	var have := {}
	for s in loadout["seats"]:
		for sl in s["kit"]:
			if sl[0] == "":
				continue
			var left: int = int(have.get(sl[0], stock.get(sl[0], 0)))
			var take := mini(int(sl[1]), left)
			have[sl[0]] = left - take
			if take <= 0 or lock_reason(sl[0]) != "":
				sl[0] = ""
				sl[1] = 0
			else:
				sl[1] = take
	for i in 4:
		var kit: Array = loadout["seats"][i]["kit"]
		var j := Gear.SLOTS - 1
		while kit_used(i) > kit_cap() and j >= 0:
			if int(kit[j][1]) > 0:
				kit[j][1] = int(kit[j][1]) - 1
				if int(kit[j][1]) == 0:
					kit[j] = ["", 0]
			else:
				j -= 1
	if loadout.get("echo", "") != "" and not owned.has(loadout["echo"]):
		loadout["echo"] = ""
	if not loadout.has("echo"):
		loadout["echo"] = ""
	var cell = loadout.get("cell", false)
	loadout["cell"] = typeof(cell) == TYPE_BOOL and cell and int(stock.get("extra_loop_cell", 0)) > 0


## The loadout + Heat as one int for the "loadout" command (see Gear.encode).
func local_code(crew := 4) -> int:
	var seats: Array = []
	for i in 4:
		var s: Dictionary = loadout["seats"][i]
		var bits := 0
		if i < crew:
			for id in s["tools"]:
				for b in Gear.TOOL_IDS:
					if Gear.TOOL_IDS[b] == id:
						bits |= b
		seats.append({"tools": bits, "perks": seat_perk_bits(i) if i < crew else 0})
	var e := Gear.ECHO_IDS.find(loadout["echo"])
	return Gear.encode(seats, maxi(e, 0), bool(loadout["cell"]), heat)


## Workshop Mk II bits (and the Kit Bag) for Gear.encode_kit.
func upgrade_bits() -> int:
	var b := 0
	for id in Gadgets.IDS:
		if id != "" and owned.has(Gadgets.mk2_id(id)):
			b |= 1 << Gadgets.gid(id)
	if owned.has("kit_bag"):
		b |= 1 << Gadgets.KIT_BAG_BIT
	return b


## Each seat's kit as the "kit" command arguments (empty for seats not in the crew).
func local_kits(crew := 4) -> Array:
	var out: Array = []
	var up := upgrade_bits()
	for i in 4:
		var slots: Array = []
		if i < crew:
			for sl in loadout["seats"][i]["kit"]:
				slots.append([Gadgets.gid(sl[0]), int(sl[1])])
		out.append(Gear.encode_kit(i, slots, up, seat_x_bits(i) if i < crew else 0))
	return out


## Rank 10-30 bits a seat brings (Gear.X_* tools and perks; Gear.C_* crew bits: the boss's
## stretcher toggle and this contract's sim intel).
func seat_x_bits(seat: int) -> int:
	var b := 0
	var tl: Array = loadout["seats"][seat]["tools"]
	for bit in Gear.X_IDS:
		if tl.has(Gear.X_IDS[bit]):
			b |= bit
	var pb := seat_perk_bits(seat) if game != null else (perk_bits() if seat == 0 else 0)
	for bit in Gear.XPERK_IDS:
		if perk_x_has(pb, bit):
			b |= bit
	if seat == 0:
		if bool(loadout.get("stretch", false)) and int(stock.get("loop_stretcher", 0)) > 0:
			b |= Gear.C_STRETCH
		var li: int = int(attempt.get("level", game.level_index if game != null else 0)) if not attempt.is_empty() else (game.level_index if game != null else 0)
		for id in intel_for(li):
			b |= int(SIM_INTEL.get(id, 0))
	return b


## Perk bits 16+ (perk_bits() << ...): the rank 10-30 perks travel in bits 4-6 of a seat's perks.
static func perk_x_has(pb: int, xbit: int) -> bool:
	match xbit:
		Gear.X_LIGHT: return pb & 16 != 0
		Gear.X_QUICK: return pb & 32 != 0
		Gear.X_WHISPER: return pb & 64 != 0
	return false


## Gadget ids in this player's kit (coach cards for gadgets met for the first time).
func my_gadgets() -> Array:
	var out: Array = []
	var seat := 0
	if game != null and game.net.active:
		seat = clampi(int(game.net.local_idx), 0, 3)
	for sl in loadout["seats"][seat]["kit"]:
		if String(sl[0]) != "" and not out.has(String(sl[0])):
			out.append(String(sl[0]))
	return out


func mark_coach(cards: Array) -> void:
	for c in cards:
		coach_seen[String(c["id"])] = true
	save()


## Loop Stretcher: the boss brings one into the next heist (spent when it is played).
func toggle_stretch() -> void:
	loadout["stretch"] = not bool(loadout.get("stretch", false)) and int(stock.get("loop_stretcher", 0)) > 0
	save()


# ---------------------------------------------------------------- local leaderboards

## Key of a finished run's board: hand-made heists by number, dealt jobs by tier, and the
## daily / weekly by their day (modes.gd). Plus the crew size: "h1:c2", "t3:c4", "daily:812:c1".
static func record_key(level_index: int, crew: int, mode_key := "") -> String:
	var base := mode_key if mode_key != "" else (("t%d" % LevelGen.tier_of(level_index)) if LevelGen.is_dealt(level_index) else ("h%d" % (level_index + 1)))
	return "%s:c%d" % [base, clampi(crew, 1, 4)]


## Keeps the best time (ticks, lower), fewest loops and biggest haul for a board. Returns
## the fields that are new bests ({"ticks": true, ...}).
func record_run(key: String, ticks: int, loops: int, haul: int, crew: int) -> Dictionary:
	var e: Dictionary = records.get(key, {})
	var news := {}
	if e.is_empty():
		e = {"ticks": ticks, "loops": loops, "haul": haul, "runs": 0, "crew": crew}
		news = {"ticks": true, "loops": true, "haul": true}
	else:
		if ticks < int(e["ticks"]):
			e["ticks"] = ticks
			news["ticks"] = true
		if loops < int(e["loops"]):
			e["loops"] = loops
			news["loops"] = true
		if haul > int(e["haul"]):
			e["haul"] = haul
			news["haul"] = true
	e["runs"] = int(e["runs"]) + 1
	records[key] = e
	if records.size() > 128:
		records.erase(records.keys()[0])
	return news


## Every local board, sorted by key: [{"key", "ticks", "loops", "haul", "runs", "crew"}].
func leaderboard() -> Array:
	var out: Array = []
	var ks := records.keys()
	ks.sort()
	for k in ks:
		var e: Dictionary = records[k].duplicate()
		e["key"] = k
		out.append(e)
	return out


## The host sends the loadout code, then one "kit" per seat (every PC builds the same Gear).
func sync_gear(crew: int) -> void:
	if game == null:
		return
	game.net.request("loadout", local_code(crew))
	for kc in local_kits(crew):
		game.net.request("kit", kc)


## Who decides crew things (fund, stock, Heat): offline, or the host online.
func is_boss() -> bool:
	return game == null or not game.net.active or game.net.is_host


# ---------------------------------------------------------------- wardrobe (visual only)

func owns_cosmetic(id: String) -> bool:
	var it := Cosmetics.item(id)
	if it.is_empty():
		return false
	if it.get("trophy", "") != "":
		return trophies.has(it["trophy"])       # trophy hats: yours while the trophy is on the shelf
	return int(it["price"]) == 0 or wardrobe.has(id)


## Every look this save may wear (for Cosmetics.sanitize): bought + trophy hats unlocked.
func _owned_looks() -> Dictionary:
	var d := wardrobe.duplicate()
	for it in Cosmetics.ITEMS:
		if it.get("trophy", "") != "" and trophies.has(it["trophy"]):
			d[it["id"]] = true
	return d


func is_equipped(id: String) -> bool:
	var it := Cosmetics.item(id)
	return not it.is_empty() and outfit.get(it["slot"], "") == id


## "" if this look can be bought now, else the reason.
func cosmetic_reason(id: String) -> String:
	var it := Cosmetics.item(id)
	if it.is_empty():
		return "Unknown item"
	if owns_cosmetic(id):
		return "Owned"
	if it.get("trophy", "") != "":
		return "Trophy: " + Trophies.how(it["trophy"])
	if it.get("earn", false):
		return game.modes.earn_text(id) if game != null else "Earned in the game modes"
	if int(it["price"]) > personal:
		return "Not enough in your cut yet"
	return ""


## Buys (with your own Personal Cut) and puts it on.
func buy_cosmetic(id: String) -> bool:
	if cosmetic_reason(id) != "":
		return false
	personal -= int(Cosmetics.item(id)["price"])
	wardrobe[id] = true
	equip(id)
	return true


func equip(id: String) -> bool:
	if not owns_cosmetic(id):
		return false
	outfit[Cosmetics.item(id)["slot"]] = id
	save()
	push_profile()
	return true


## Trophies whose rule the saved progress now meets: put on the shelf (and their hats in the
## wardrobe). `modes`: the Modes node for the game-mode trophies (null: the game's own, if
## any). Returns the new trophy ids; saves when there are any and `persist_now`.
func refresh_trophies(modes = null, persist_now := true) -> Array:
	if modes == null and game != null and game.get("modes") != null:
		modes = game.modes
	var got: Array = []
	for id in Trophies.ids():
		if not trophies.has(id) and Trophies.met(id, self, modes):
			trophies[id] = true
			got.append(id)
	for it in Cosmetics.ITEMS:
		if it.get("trophy", "") != "" and trophies.has(it["trophy"]):
			wardrobe[it["id"]] = true       # (the rail shows it; ownership itself reads the trophy)
	if not got.is_empty() and persist_now:
		save()
	return got


## Looks you could buy right now (for the payout's nudge).
func affordable_looks() -> int:
	return Cosmetics.for_sale().filter(func(it): return not wardrobe.has(it["id"]) and int(it["price"]) <= personal).size()


## The local seat letter (offline: A).
func my_seat() -> String:
	return Gfx.SEATS[game.net.local_idx] if game != null and game.net.active else "A"


## Tells the 3D view who wears what (from the save and the seats info).
func refresh_outfits() -> void:
	var d := {}
	if game != null and game.net.active:
		for s in Net.MAX_SEATS:
			d[Gfx.SEATS[s]] = game.net.seat_style[s]
	d[my_seat()] = outfit
	Cosmetics.seat_outfits = d
	Cosmetics.apply_colours()


## Our outfit + perks for the other PCs (the lobby / seats info; never a sim command).
func push_profile() -> void:
	refresh_outfits()
	if game != null:
		game.net.set_profile(outfit, perk_bits())


var _seen_perks: Array = [0, 0, 0, 0, 0, 0]


func _on_seats_changed() -> void:
	refresh_outfits()
	var g = game
	if g == null or g.level == null:
		return
	if g.net.active and not g.net.is_host:
		apply_intel(g.fog)
		return
	# host: a crewmate re-specced between heists. A fresh briefing picks it up at once.
	if g.net.active and g.net.seat_perks != _seen_perks:
		_seen_perks = g.net.seat_perks.duplicate()
		if not g.test_mode and g.state_name() == "BRIEFING" and g.recordings.is_empty() and not hideout.visible \
				and local_code(g.net.occupied().size()) != synced_code:
			sync_gear(g.net.occupied().size())
			g.with_level_arg(g.level_index, func(a: int) -> void: g.net.request("level", a))


# ---------------------------------------------------------------- crew perks (Crew Board)

static func perk_items() -> Array:
	return items_in("perk").filter(func(it): return it["mvp"])


## One point per Crew Rank.
func perk_points() -> int:
	return rank()


func perk_spent() -> int:
	var n := 0
	for id in perks:
		n += int(item(id).get("price", 0))
	return n


## "" if this perk can be switched on now, else the reason.
func perk_reason(id: String) -> String:
	var r := lock_reason(id)
	if r != "":
		return r
	if perks.has(id):
		return ""
	if perk_spent() + int(item(id)["price"]) > perk_points():
		return "Not enough points"
	return ""


## Switch a perk on / off (respec is free). Returns "" or why not.
func toggle_perk(id: String) -> String:
	if loadout_locked():
		return "Perks are locked in mid-heist."
	if perks.has(id):
		perks.erase(id)
	else:
		var r := perk_reason(id)
		if r != "":
			return r
		perks[id] = true
	save()
	push_profile()
	return ""


func respec() -> void:
	perks.clear()
	save()
	push_profile()


func perk_bits() -> int:
	var b := 0
	for bit in Gear.PERK_IDS:
		if perks.has(Gear.PERK_IDS[bit]):
			b |= bit
	# the rank 10-30 perks (bits 4-6; Gear.X_* in the kit code, see seat_x_bits)
	for pair in [["light_feet", 16], ["quick_hands", 32], ["ghost_whisperer", 64]]:
		if perks.has(pair[0]):
			b |= int(pair[1])
	return b


## Perks a seat brings: ours from the save, crewmates' from the seats info (online).
func seat_perk_bits(seat: int) -> int:
	if game != null and game.net.active:
		return perk_bits() if seat == game.net.local_idx else int(game.net.seat_perks[seat]) & 127
	return perk_bits() if seat == 0 else 0


func _sanitize_perks() -> void:
	var keep := {}
	var spent := 0
	for it in perk_items():
		var id: String = it["id"]
		if perks.has(id) and lock_reason(id) == "" and spent + int(it["price"]) <= perk_points():
			keep[id] = true
			spent += int(it["price"])
	perks = keep


# ---------------------------------------------------------------- intel (visual only)

static func intel_items() -> Array:
	return items_in("intel").filter(func(it): return it["mvp"])


func intel_for(level_index: int) -> Array:
	return intel.get(str(level_index), [])


func intel_mask(level_index: int) -> int:
	var m := 0
	for id in intel_for(level_index):
		m |= int(INTEL_BITS.get(id, 0))
	return m


## Does this contract have a secret for the Insider Tip?
func has_secret(level_index: int) -> bool:
	if LevelGen.is_dealt(level_index):
		return float(LevelGen.tier_info(LevelGen.tier_of(level_index))["secret"]) > 0.0
	if game == null or level_index < 0 or level_index >= game.levels.size():
		return true
	var legend: Dictionary = game.levels[level_index].get("legend", {})
	for k in legend:
		if legend[k] is Dictionary and bool(legend[k].get("secret", false)):
			return true
	return false


## "" if this intel can be bought for this contract, else the reason.
func intel_reason(level_index: int, id: String) -> String:
	var r := lock_reason(id)
	if r != "":
		return r
	if intel_for(level_index).has(id):
		return "Bought"
	if id == "insider_tip" and not has_secret(level_index):
		return "No secrets on this job"
	if int(item(id)["price"]) > crew_fund:
		return "Not enough in the Crew Fund"
	return ""


func buy_intel(level_index: int, id: String) -> bool:
	if not is_boss() or intel_reason(level_index, id) != "":
		return false
	crew_fund -= int(item(id)["price"])
	var arr: Array = intel_for(level_index).duplicate()
	arr.append(id)
	intel[str(level_index)] = arr
	save()
	# bought in this heist's briefing: the tablet shows it right away
	if game != null and game.level != null and game.level_index == level_index and attempt.get("open", false):
		_sync_intel(level_index)
		apply_intel(game.fog)
	return true


## The intel this PC's tablet shows: ours offline / as host, the host's online.
func active_intel() -> int:
	if game == null:
		return 0
	if game.net.active and not game.net.is_host:
		return int(game.net.crew_intel)
	return intel_mask(int(attempt.get("level", game.level_index)))


## game.load_level() after fog.setup() (and when the host's intel arrives).
func apply_intel(fog) -> void:
	if fog != null:
		fog.apply_intel(active_intel())


func _sync_intel(level_index: int) -> void:
	if game != null and game.net.active and game.net.is_host:
		game.net.set_intel(intel_mask(level_index))


## The contract paid out (or the crew got busted): its intel is used up.
func _spend_intel(level_index: int) -> void:
	if is_boss():
		intel.erase(str(level_index))


# ---------------------------------------------------------------- game hooks

## game.load_level() (after settle()): builds this attempt's Gear.
func begin_attempt(g) -> Gear:
	var code: int = synced_code
	if not g.test_mode and not g.net.active:
		code = local_code(g.players.size())     # offline: always the saved loadout + current Heat
		synced_code = code
		synced_kit = local_kits(g.players.size())
	attempt = {"open": true, "code": code, "kit": synced_kit.duplicate(), "level": g.level_index, "busted": false, "won": false,
		"crew": g.players.size()}
	refresh_outfits()
	if not g.test_mode:
		_sync_intel(g.level_index)
	return Gear.new(code, synced_kit)


## game._prepare_loop(): each live player's charges = brought - used by their kept recordings.
func prepare_loop(g) -> void:
	if not attempt.is_empty():
		attempt["busted"] = false     # a retried bust no longer sticks: only walking away from one counts
	var gear: Gear = g.level.gear
	if gear == null:
		return
	gear.charges.clear()
	for a in g.lives:
		var s := Gear.seat_of(a.player)
		var used := count_uses(g.recordings, a.player)
		var ch: Array = []
		for k in Gear.SLOTS:
			ch.append(maxi(gear.slot_n(s, k) - int(used[k]), 0))
		gear.charges[a.tag] = ch


## Uses per kit slot [slot 1, slot 2, slot 3] in a player's recordings (all players: "").
static func count_uses(recs: Array, player := "") -> Array:
	var n := [0, 0, 0]
	for r in recs:
		if player != "" and r["player"] != player:
			continue
		for f in r["frames"]:
			var k := Gear.slot_of(f)
			if k > 0:
				n[k - 1] += 1
	return n


## Gadget id -> uses in these recordings (each player's slots read from the gear's kits).
static func uses_by_id(gear: Gear, recs: Array) -> Dictionary:
	var out := {}
	for r in recs:
		var s := Gear.seat_of(String(r["player"]))
		var n := count_uses([r])
		for k in Gear.SLOTS:
			var id := gear.slot_id(s, k)
			if id != "" and int(n[k]) > 0:
				out[id] = int(out.get(id, 0)) + mini(int(n[k]), gear.slot_n(s, k))
	return out


## Does the local player's slot i aim before it goes (held key)? Not when it has no charge left.
func _aims(i: int) -> bool:
	var v = game.local_view()
	var gear: Gear = game.level.gear if game.level else null
	if v == null or v.actor == null or gear == null:
		return false
	var id := gear.slot_id(Gear.seat_of(v.actor.player), i)
	return id in GadgetModels.AIMED and gear.left(v.actor, i) > 0


func _send_gadget(i: int) -> void:
	game._pending_bits = (game._pending_bits & ~Gear.G_MASK) | Gear.slot_bits(i)
	var v = game.local_view()
	var gear: Gear = game.level.gear if game.level else null
	if v != null and v.actor != null and gear != null and gear.slot_id(Gear.seat_of(v.actor.player), i) != "" \
			and gear.left(v.actor, i) <= 0:
		game._play("gadget_empty", -6.0)      # empty slot: a dud click (the HUD chip shakes)
		gadgets_fx.dud(v.actor, gear.slot_id(Gear.seat_of(v.actor.player), i))


## game._apply(): gadget bits. A live player's failed gadget bit is removed from the recording.
func use_gadgets(g, a: Actor, f: int, did: String) -> String:
	var gear: Gear = g.level.gear
	if gear == null:
		return did
	var r := gear.use(g.level, a, f)
	if r["did"] != "" and gadgets_fx != null:
		gadgets_fx.on_use(a, gear.slot_id(Gear.seat_of(a.player), Gear.slot_of(f) - 1), r["did"])   # visual only
	if r["fail"] != 0 and not a.is_ghost:
		var i: int = g.lives.find(a)
		if i >= 0:
			var fr: PackedInt32Array = g.cur[i]["frames"]
			if not fr.is_empty():
				fr[fr.size() - 1] = fr[fr.size() - 1] & ~int(r["fail"])
				g.cur[i]["frames"] = fr
	return r["did"] if r["did"] != "" else did


## Max loops without an Extra Loop Cell.
static func base_max_loops(g) -> int:
	var n: int = maxi(maxi(g.crew_lock, g.players.size()), 1)
	return mini(int(g.level.def["max_loops"]), 1 + g.GHOST_CAP / n)


func extra_loops(g) -> int:
	return 1 if g.level != null and g.level.gear != null and g.level.gear.cell else 0


func tune_lockpick(lp: Lockpick, player: String) -> void:
	var gear: Gear = game.level.gear if game and game.level else null
	if lp == null or gear == null:
		return
	var width := 1.2 if gear.has_tool(player, Gear.T_WRENCH) else 1.0
	if gear.has_perk(player, Gear.P_FINGERS):
		width *= Gear.FINGERS_WIDTH          # Quick Fingers (perk)
	lp.tune(width, 0.65 if gear.has_tool(player, Gear.T_MIC) else 0.8, gear.has_tool(player, Gear.T_MIC))
	lp.steady = _seat_tool(player, "steady_rig")   # Steady Rig (local: the lock-pick runs on the cracker's own PC)
	if gear.crew_has(Gear.C_PARTIAL):
		lp.start_at(1)                       # Partial Combination: the first pin is already set


func _seat_tool(player: String, id: String) -> bool:
	var s := Gear.seat_of(player)
	if game != null and game.net.active:
		s = clampi(int(game.net.local_idx), 0, 3)
	return (loadout["seats"][s]["tools"] as Array).has(id) and owned.has(id)


## Net commands (run on every PC, in order).
func run_cmd(g, cmd: String, arg: int) -> void:
	match cmd:
		"loadout":
			synced_code = arg
			synced_kit = [0, 0, 0, 0]     # the "kit" commands follow
		"kit":
			synced_kit[Gear.kit_seat(arg)] = arg
		"trim":
			_edit_recording(g, arg / 100000, arg % 100000, false)
		"delay":
			_edit_recording(g, arg / 100000, arg % 100000, true)


## Echo Trim (cut the recording at tick t) or Delay Line (start it t ticks later).
func _edit_recording(g, idx: int, t: int, delay: bool) -> void:
	if idx < 0 or idx >= g.recordings.size() or g.state == g.State.PLAYING:
		return
	var gear: Gear = g.level.gear
	var need := "delay_line" if delay else "echo_trim"
	if gear == null or gear.echo_id() != need:
		return
	var rec: Dictionary = g.recordings[idx]
	var frames: PackedInt32Array = rec["frames"]
	var path: PackedVector2Array = rec["path"]
	if delay:
		var n := clampi(t, 0, MAX_DELAY_TICKS - int(rec.get("delay", 0)))
		if n <= 0 or frames.is_empty():
			return
		var hold := PackedInt32Array()
		hold.resize(n)
		hold.fill((frames[0] & 1023) | Actor.NEUTRAL)
		rec["frames"] = hold + frames
		var p0 := PackedVector2Array()
		p0.resize(n)
		p0.fill(path[0] if not path.is_empty() else Vector2.ZERO)
		rec["path"] = p0 + path
		var marks: Array = []
		for m in rec["marks"]:
			var m2: Dictionary = m.duplicate()
			m2["tick"] = int(m["tick"]) + n
			marks.append(m2)
		rec["marks"] = marks
		rec["delay"] = int(rec.get("delay", 0)) + n
	else:
		if t >= frames.size() or t < 0:
			return
		rec["frames"] = frames.slice(0, t)
		rec["path"] = path.slice(0, mini(t, path.size()))
		rec["marks"] = rec["marks"].filter(func(m): return int(m["tick"]) < t)
		rec["trim"] = t
	g._show_briefing()


# ---------------------------------------------------------------- results + payout

## game._win() / game._fail() (police). A bust only sticks if the crew walks away from it.
func on_result(g, result: String) -> void:
	if attempt.is_empty():
		return
	if result == "busted":
		attempt["busted"] = true
		if g.modes.bust_is_final():
			g.modes.on_lost(g, "busted")     # Crime Spree: a bust is final, even if the loop is retried
		return
	if result == "won" and attempt.get("open", false):
		attempt["won"] = true
		_settle_won(g)


## The Rush is over: a win pays a share of the haul, a near miss a little of it (`paid`: what
## this run already paid, when its last loop was played again). -> {"fund", "cut", "rep",
## "best" (before this run), "new_best"}
const RUSH_SHARE := 0.3
const RUSH_MISS := 0.08
const RUSH_FEE := 25           # $ for playing a round, and again for winning it


func on_rush(g, won: bool, paid: Dictionary = {}) -> Dictionary:
	if not attempt.is_empty():
		attempt["open"] = false
	var haul: int = g.level.haul
	var crew: int = maxi(g.players.size(), 1)
	var key := "%d|%d" % [Rush.building_of(g.level_seed), crew]
	var best := int(rush_best.get(key, 0))
	var pay := roundi(haul * (RUSH_SHARE if won else RUSH_MISS))
	var out := {"fund": roundi(pay * CREW_SHARE), "cut": roundi(pay * (1.0 - CREW_SHARE)) / crew,
		"rep": haul / 50 + (30 if won else 0), "best": best, "new_best": haul > best}
	# a fee for showing up, more for your side winning, and a bit of what you made yourself: enough
	# for a silly hat after an evening, on either side of the law
	var cop: bool = g.rush_ui.guard()
	var mine := 0
	if g.net != null and g.local_view() != null and g.local_view().actor != null:
		var me: Actor = g.local_view().actor
		mine = int(g.level.rush_by.get(me.tag, 0)) if not me.cop else me.nabbed * RushPvp.CATCH + me.assists * RushPvp.ASSIST
	var stay := minf(1.0, g.level.tick / 3600.0)      # (a full minute of it)
	out["cut"] += roundi((RUSH_FEE + (RUSH_FEE if won != cop else 0)) * stay + mine * 0.02)
	out["rep"] += roundi(10 * stay) if not cop else roundi((40 if not won else 10) * stay)
	rush_best[key] = maxi(best, haul)
	_apply_result(maxi(int(out["fund"]) - int(paid.get("fund", 0)), 0), maxi(int(out["cut"]) - int(paid.get("cut", 0)), 0),
		maxi(int(out["rep"]) - int(paid.get("rep", 0)), 0), 0, {})
	save()
	return out


## Close the current attempt if it wasn't won: busted, out of loops / walked away, or nothing.
func settle(g) -> void:
	if attempt.is_empty() or not attempt.get("open", false):
		return
	attempt["open"] = false
	if g.level != null and g.level.rush:
		return                    # (the Rush: paid by on_rush, nothing to lose by leaving)
	var gear := Gear.new(int(attempt["code"]), attempt.get("kit", []))
	var loops: int = _loops_played(g)
	if bust_sticks(g):
		_settle_lost(g, gear, "busted", loops)
	elif attempt["busted"]:
		_settle_lost(g, gear, "out", loops)   # busted on the first loop: only the kit it used
	elif not g.recordings.is_empty():
		_settle_lost(g, gear, "out", loops)


func _loops_played(g) -> int:
	var n := 0
	for r in g.recordings:
		n = maxi(n, int(r["loop"]))
	return n + (1 if g.state in [g.State.FAILED, g.State.WON] else 0)


static func compute_payout(d: Dictionary) -> Dictionary:
	var take: int = int(d.get("loot", 0)) + int(d.get("haul", 0)) + int(d.get("coins", 0)) * 10
	var mult: float = float(d.get("contract", 1.0)) * (1.0 + 0.1 * int(d.get("heat", 0)))
	var gross := roundi(take * mult)
	var bonus := {}
	if d.get("ghost_job", false):
		bonus["Unseen"] = roundi(take * 0.25)
	if d.get("clean", false):
		bonus["Clean Plan"] = roundi(take * 0.15)
	if d.get("no_cuffs", false):
		bonus["No Cuffs"] = roundi(take * 0.10)
	if int(d.get("combos", 0)) > 0:      # echo combos in the winning loop (scripts/combos.gd)
		bonus["Echo Combos"] = EchoCombos.bonus(take, int(d["combos"]))
	var extra = d.get("extra", {})        # game modes: modifiers, mastery, daily / weekly (modes.gd)
	if extra is Dictionary:
		for k in extra:
			bonus[str(k)] = clampi(int(extra[k]), 0, MAX_MONEY)
	var bsum := 0
	for k in bonus:
		bsum += bonus[k]
	var fence := roundi(gross * float(d.get("fence", FENCE_CUT)))
	var bail: int = int(d.get("cuffed", 0)) * BAIL
	var net := maxi(gross + bsum - fence - bail, 0)
	var fund := roundi(net * CREW_SHARE)
	var crew: int = maxi(int(d.get("crew", 1)), 1)
	return {"take": take, "mult": mult, "gross": gross, "bonus": bonus, "bonus_sum": bsum, "fence": fence,
		"bail": bail, "net": net, "fund": fund, "cut_total": net - fund, "cut_each": (net - fund) / crew}


func _settle_won(g) -> void:
	attempt["open"] = false
	var gear: Gear = g.level.gear
	var lv: Dictionary = g.level.def
	var loot := 0
	for it in g.level.items:
		if it["kind"] == "loot" and not it["gone"]:
			loot = int(Level.ITEMS["loot"]["value"])
	var cuffed_end := 0
	for a in g.ghosts + g.lives:
		if a.cuffed:
			cuffed_end += 1
	var cuffs: int = gear.cuffs if gear else g.caught_log.size()
	var ghost_job: bool = cuffs == 0 and (gear == null or gear.max_sus <= 0.0)
	var haul: int = g.level.haul * (2 if gear and gear.has_mod(Modes.M_GREEDY) else 1)   # Greedy: valuables x2
	var d := {"loot": loot, "haul": haul, "coins": g.level.coins_taken,
		"contract": contract_mult(g.level_index), "heat": gear.heat if gear else 0,
		"ghost_job": ghost_job, "clean": g.loop_no <= g.par(), "no_cuffs": cuffs == 0,
		"cuffed": cuffed_end, "crew": g.players.size(), "combos": g.level.combos.size()}
	d["extra"] = g.modes.payout_extra(g, loot + haul + int(g.level.coins_taken) * 10)
	var heist_combos: int = (g.combo_log.size() if g.get("combo_log") != null else 0)
	combo_best = maxi(combo_best, heist_combos)
	combo_total = mini(combo_total + heist_combos, 1 << 24)
	if perks.has("silver_tongue"):
		d["fence"] = FENCE_CUT - 0.05          # Silver Tongue (perk): the fence takes 5% less
	var p := compute_payout(d)
	var first: bool = int(clears.get(str(g.level_index), 0)) == 0
	var rep_gain: int = 20 + p["net"] / 10 + (100 if first else 0)
	var heat_before: int = gear.heat if gear else heat
	var heat_delta := -1 if ghost_job else (1 if cuffs > 0 else 0)
	if LevelGen.is_dealt(g.level_index):
		heat_delta += int(LevelGen.tier_info(LevelGen.tier_of(g.level_index))["heat"])   # a Legend score makes the news
	# kit: what the final timeline really used (kept recordings + this loop)
	var recs: Array = g.recordings.duplicate()
	for i in g.lives.size():
		recs.append({"player": g.players[i], "frames": g.cur[i]["frames"]})
	var cell_used: bool = gear != null and gear.cell and g.loop_no > base_max_loops(g)
	var lost := uses_by_id(gear, recs) if gear else {}
	lost["extra_loop_cell"] = 1 if cell_used else 0
	lost["loop_stretcher"] = 1 if gear != null and gear.crew_has(Gear.C_STRETCH) else 0
	_apply_result(p["fund"], p["cut_each"], rep_gain, heat_delta, lost)
	_spend_intel(g.level_index)
	var mk := ""
	if g.modes.mode() in [Modes.DAILY, Modes.WEEKLY]:
		mk = "%s:%d" % ["daily" if g.modes.mode() == Modes.DAILY else "weekly", g.modes.day_of(g.modes.code)]
	var rkey := record_key(g.level_index, g.players.size(), mk)
	var had_record: bool = records.has(rkey)
	var news := record_run(rkey, Modes.run_ticks(g), g.loop_no, haul + loot, g.players.size())
	clears[str(g.level_index)] = int(clears.get(str(g.level_index), 0)) + 1
	last_payout = {"result": "won", "level": String(lv["name"]), "level_index": g.level_index, "loops": g.loop_no,
		"stars": g.last_stars,
		"par": g.par(), "d": d, "p": p, "rep": rep_gain, "first": first, "rank_before": rank_of(rep - rep_gain),
		"rep_before": rep - rep_gain, "heat_before": heat_before, "heat_after": clampi(heat_before + heat_delta, 0, 5),
		"lost": lost, "crew": g.players.size(), "boss": is_boss(), "records": news,
		"time": Modes.run_ticks(g), "best": int(records.get(rkey, {}).get("ticks", 0)), "had_record": had_record,
		"unlocked": _unlocked_between(rank_of(rep - rep_gain), rank())}
	g.modes.on_won(g, last_payout)     # game modes: mastery, boards, spree, earned looks
	last_payout["trophies"] = refresh_trophies(g.modes, false)     # the hideout's trophy shelf (saved by _finish)
	_finish(g)


## Unlocks reached going from rank a to rank b (the receipt's "Unlocked:" line).
static func _unlocked_between(a: int, b: int) -> Array:
	var out: Array = []
	for r in range(a + 1, b + 1):
		out.append_array(unlocks_at(r))
	return out


func _settle_lost(g, gear: Gear, why: String, loops: int) -> void:
	var lost := {}
	if why == "busted":
		var crew: int = int(attempt.get("crew", 4))
		for s in mini(crew, 4):
			for k in Gear.SLOTS:
				var id := gear.slot_id(s, k)
				if id != "":
					lost[id] = int(lost.get(id, 0)) + gear.slot_n(s, k)
		lost["extra_loop_cell"] = 1 if gear.cell else 0
	else:
		lost = _walk_away_lost(g, gear, loops)
	var rep_gain := (20 + 10 * loops) / 2
	var heat_delta := 2 if why == "busted" else 0
	var lvl: Dictionary = g.level.def if g.level != null else g.levels[0]
	_apply_result(0, 0, rep_gain, heat_delta, lost)
	if g.modes:
		g.modes.on_lost(g, why)          # game modes: a lost job ends a crime spree
	if why == "busted":
		_spend_intel(int(attempt.get("level", g.level_index)))
	# walked away after a quiet scouting loop: nothing to report, so no empty receipt
	var quiet: bool = why == "out" and _sum(lost) == 0 and _haul(g) == 0
	last_payout = {"result": why, "level": String(lvl["name"]), "level_index": int(attempt.get("level", 0)),
		"loops": loops, "rep": rep_gain, "rank_before": rank_of(rep - rep_gain), "rep_before": rep - rep_gain,
		"heat_before": gear.heat, "heat_after": clampi(gear.heat + heat_delta, 0, 5), "lost": lost,
		"crew": int(attempt.get("crew", 1)), "boss": is_boss()}
	_finish(g, not quiet)


func _walk_away_lost(g, gear: Gear, loops: int) -> Dictionary:
	var recs: Array = g.recordings.duplicate()
	if attempt.get("busted", false):
		for i in g.cur.size():       # the busted loop itself ran to its end: its gadgets were used
			recs.append({"player": g.players[i] if i < g.players.size() else "A", "frames": g.cur[i]["frames"]})
	var cell_used: bool = gear.cell and loops > base_max_loops(g)
	var lost := uses_by_id(gear, recs)
	lost["extra_loop_cell"] = 1 if cell_used else 0
	return lost


static func _sum(d: Dictionary) -> int:
	var n := 0
	for k in d:
		n += int(d[k])
	return n


static func _haul(g) -> int:
	return int(g.level.haul) + int(g.level.coins_taken) if g.level else 0


## What leaving the open attempt right now would settle, for a confirm prompt
## ("" if nothing: no bust, no kit used, nothing taken; then no receipt is shown either).
func walk_away_note(g) -> String:
	if attempt.is_empty() or not attempt.get("open", false):
		return ""
	if bust_sticks(g):
		return "This attempt ends as a bust: Heat +2 and the crew's whole loadout is lost."
	if g.recordings.is_empty() and not attempt["busted"]:
		return ""
	var lost := _walk_away_lost(g, Gear.new(int(attempt["code"]), attempt.get("kit", [])), _loops_played(g))
	var parts: Array = []
	for id in lost:
		if int(lost[id]) > 0:
			parts.append("%s ×%d" % [item(id)["name"], int(lost[id])])
	if parts.is_empty():
		return "" if _haul(g) == 0 else "Walking away leaves what the crew picked up behind."
	return "Walking away uses up the kit your loops used: %s." % ", ".join(parts)


## A bust only costs Heat and the whole kit if the crew had loops to lose: walking away from a
## first-loop bust (nothing kept, nothing gained) only uses up the gadgets that loop threw.
func bust_sticks(g) -> bool:
	return not attempt.is_empty() and attempt.get("busted", false) and not g.recordings.is_empty()


func _apply_result(fund: int, cut_each: int, rep_gain: int, heat_delta: int, lost: Dictionary) -> void:
	personal += cut_each
	rep += rep_gain
	LevelGen.district_mask = district_mask()
	if is_boss():
		crew_fund += fund
		heat = clampi(heat + heat_delta, 0, 5)
		for id in lost:
			if int(lost[id]) > 0:
				stock[id] = maxi(int(stock.get(id, 0)) - int(lost[id]), 0)
		_sanitize_loadout()


func _finish(g, show := true) -> void:
	history.push_front({"result": last_payout["result"], "level": last_payout["level"],
		"net": int(last_payout.get("p", {}).get("net", 0)), "heat": last_payout["heat_after"]})
	if history.size() > 6:
		history.resize(6)
	save()
	if show and not g.test_mode and payout_ui:
		payout_ui.show_receipt()
	# online host: the new Heat / stock applies from the next heist. Deferred: a settle can run
	# inside load_level, and the clients have already loaded this heist with the old code.
	if g.net.active and g.net.is_host:
		sync_gear.call_deferred(g.players.size())


# ---------------------------------------------------------------- flow

## Starts a contract from the hideout: syncs the loadout, then loads the heist on every PC.
func start_contract(level_index: int) -> void:
	var g = game
	if g.net.active and not g.net.is_host:
		return
	if not g.net.active:
		g.set_players(1)
	if g.get("hideout_world") != null:
		g.hideout_world.note_start()     # the walkable hideout leaves once the heist loads
	_sync_intel(level_index)
	g.modes.use_standard()               # a plain contract, with the Job Board's modifiers
	sync_gear(g.net.occupied().size() if g.net.active else 1)
	g.with_level_arg(level_index, func(a: int) -> void: g.net.request("level", a))
	close_hideout()


func open_hideout(tab := -1) -> void:
	if game.state in [game.State.FAILED, game.State.OUT_OF_TURNS, game.State.TITLE]:
		settle(game)
		if payout_ui.visible:
			return          # the receipt first; ENTER on it opens the hideout
	var hw = game.get("hideout_world")
	if hw != null and not hw.active and not hideout.visible and hw.wants():
		hw.enter(tab)   # the walkable Print Shop (Settings > Hideout); its stations open this menu
		return
	hideout.open(tab)


func close_hideout() -> void:
	hideout.close()


func ui_blocking() -> bool:
	return (hideout and hideout.visible) or (payout_ui and payout_ui.visible) \
		or (game != null and game.get("hideout_world") != null and game.hideout_world.active)


## The loadout may change only between heists (no recordings yet).
func loadout_locked() -> bool:
	return game != null and not game.recordings.is_empty() and attempt.get("open", false)


func _process(_delta: float) -> void:
	if game == null:
		return
	# walked away to the title: the attempt ends here
	if game.state == game.State.TITLE and attempt.get("open", false) and (not game.recordings.is_empty() or attempt["busted"]):
		settle(game)
	# Contact Mic: an audible tick when the needle enters the sweet spot (cracking blind)
	var lp: Lockpick = game.lockpick
	if lp != null and lp.ticked:
		lp.ticked = false
		if lp.blind:
			game._play("pick_hit", -2.0, 1.5)


func _unhandled_input(event: InputEvent) -> void:
	if game == null or game.intro != null:
		return
	if hideout.visible:
		hideout.handle(event)
		get_viewport().set_input_as_handled()
		return
	if payout_ui.visible:
		if payout_ui.handle(event):
			get_viewport().set_input_as_handled()
		return
	if gear_hud.editing:
		gear_hud.handle_edit(event)
		get_viewport().set_input_as_handled()
		return
	if game.settings_open or game.typing_ip or game.pause_open or not game.confirm.is_empty():
		return
	# gadgets: rebindable actions (Settings > Controls), sent as input bits. Thrown / aimed
	# gadgets (GadgetModels.AIMED) aim while the key is held (arc, landing ring: gadgets3d.gd)
	# and go on release; the rest go on press. Only when the bit is sent matters to the sim.
	if game.state_name() == "PLAYING" and game.lockpick == null and not game.keypad_open:
		for i in Gear.SLOTS:
			var act := "p1_gadget%d" % (i + 1)
			if event.is_action_pressed(act) and not event.is_echo():
				if _aims(i):
					game.gadget_aim = {"slot": i, "t0": Gfx.now()}
				else:
					_send_gadget(i)
				get_viewport().set_input_as_handled()
				return
			if event.is_action_released(act) and int(game.gadget_aim.get("slot", -1)) == i:
				game.gadget_aim = {}
				_send_gadget(i)
				get_viewport().set_input_as_handled()
				return
	var k := -1
	if event is InputEventKey and event.pressed and not event.echo:
		k = event.physical_keycode
	elif event is InputEventJoypadButton and event.pressed:
		k = {JOY_BUTTON_DPAD_UP: KEY_1, JOY_BUTTON_DPAD_DOWN: KEY_2, JOY_BUTTON_LEFT_STICK: KEY_T}.get(event.button_index, -1)
		if event.button_index == JOY_BUTTON_X and game.state_name() == "TITLE":
			k = KEY_H     # the title's HIDEOUT chip (elsewhere X is undo; the pause menu has the Hideout)
	if k < 0:
		return
	var st: String = game.state_name()
	match st:
		"PLAYING":
			pass
		"TITLE", "BRIEFING", "WON", "FAILED", "OUT_OF_TURNS":
			if k == KEY_H:
				open_hideout(HideoutUi.T_WARDROBE if game.level != null and game.level.rush and st != "TITLE" else 0 if st != "BRIEFING" else -1)
				get_viewport().set_input_as_handled()
			elif k == KEY_T and st == "BRIEFING" and gear_hud.can_edit():
				gear_hud.begin_edit()
				get_viewport().set_input_as_handled()
		"LOBBY":
			if k == KEY_H and game.net.active and game.net.is_host:
				open_hideout(HideoutUi.T_JOBS)     # the host picks modifiers / spree contracts
				get_viewport().set_input_as_handled()
				return
			# the host starts the heist: send the loadout first (the game sends "level" right after)
			if game.net.active and game.net.is_host and k in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER] and game.net.all_ready():
				_sync_intel(game.hud.title_sel)
				sync_gear(game.net.occupied().size())
