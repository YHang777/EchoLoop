class_name Modes
extends RefCounted
## Game modes on top of the dealt jobs (docs/MODES.md): Contract (pick a difficulty, stack
## modifiers), Daily Job, Weekly Heist and Crime Spree, plus per-job mastery challenges.
##
## Lockstep rules: everything the simulation reads from a mode travels in ONE int, the "mode"
## command (host-only, never in Net.CLIENT_CMDS), sent before every "level". Every PC decodes
## the same code; Gear gets its sim bits (mutators + spree boons) before the level loads, and
## they are hashed into the world hash. Daily / weekly seeds are a pure function of the UTC
## date (no server); a client's request can never choose a mode, a seed or a modifier.
##
## Host / local state (spree, daily boards, mastery, chosen modifiers) is saved in the
## "modes" section of the save, type-checked and clamped on load like progression.

const SECTION := "modes"
## Progression / Results / Cosmetics by path, not class name: the simulation's scripts (level,
## modes, levelgen...) then compile apart from the menus' in the browser's start-up
## (scripts/web_loader.gd: no single long freeze). Same calls, same values.
static func _prog() -> Script: return load("res://scripts/progression.gd")
static func _results() -> Script: return load("res://scripts/results.gd")
static func _cosmetics() -> Script: return load("res://scripts/cosmetics.gd")

# ---- modes
const STANDARD := 0
const DAILY := 1
const WEEKLY := 2
const SPREE := 3
const MODE_COUNT := 4
const MODE_INFO := [
	{"name": "CONTRACT", "tag": "pick a difficulty", "blurb": "Choose the difficulty, stack modifiers for a bigger payout.",
		"col": Color(0.96, 0.74, 0.32)},
	{"name": "DAILY JOB", "tag": "new every day", "blurb": "One job for everyone today, with a modifier of the day. Beat your best score.",
		"col": Color(0.45, 0.78, 1.0)},
	{"name": "WEEKLY HEIST", "tag": "a big one each week", "blurb": "A Mastermind job with two modifiers, the same for every crew all week.",
		"col": Color(0.78, 0.55, 1.0)},
	{"name": "CRIME SPREE", "tag": "4 jobs, one run", "blurb": "Chain four sealed jobs, rising in difficulty, to the Big Score. A bust ends the spree.",
		"col": Color(0.95, 0.42, 0.42)},
]

# ---- contract modifiers (sim bits 0-7)
const M_LIGHTS := 1
const M_TIGHT := 2
const M_QUIET := 4
const M_GLASS := 8
const M_PATROLS := 16
const M_SPEED := 32
const M_GREEDY := 64
const M_GHOST := 128
const MOD_MASK := 255
const MUTATORS := [
	{"bit": M_LIGHTS, "id": "lights_out", "name": "LIGHTS OUT", "icon": "L", "bonus": 15,
		"desc": "The power is cut. Emergency lights only, and the tablet maps only what you see up close."},
	{"bit": M_TIGHT, "id": "one_take", "name": "ONE TAKE", "icon": "1", "bonus": 30,
		"desc": "No spare loops: the loop budget is par."},
	{"bit": M_QUIET, "id": "no_talking", "name": "NO TALKING", "icon": "Q", "bonus": 10,
		"desc": "Radio silence: pings don't go out. Plan on the tablet, then trust each other."},
	{"bit": M_GLASS, "id": "glass_cannon", "name": "GLASS CANNON", "icon": "G", "bonus": 35,
		"desc": "Guards and cameras notice you twice as fast, and any cuff, echoes too, is a bust."},
	{"bit": M_PATROLS, "id": "double_patrols", "name": "DOUBLE PATROLS", "icon": "2", "bonus": 30,
		"desc": "Every patrolling guard has a twin, walking the same route half a lap behind."},
	{"bit": M_SPEED, "id": "speedrun", "name": "SPEEDRUN", "icon": "S", "bonus": 25,
		"desc": "A run clock adds up every loop. Beat it to keep this bonus."},
	{"bit": M_GREEDY, "id": "greedy", "name": "GREEDY", "icon": "$", "bonus": 10,
		"desc": "Bonus valuables are worth double, but everything you carry is heavier."},
	{"bit": M_GHOST, "id": "ghost", "name": "SILENT", "icon": "?", "bonus": 40,
		"desc": "No alarms: a cuff, a wrong code or a dropped plate before the loot is lifted is a bust."},
]

# ---- spree boons (sim bits 8-13): one-shot for a job, or hired for the rest of the spree
const B_SPARE := 1
const B_BENT_COP := 2
const B_INSIDE := 4
const H_DRIVER := 8
const H_HACKER := 16
const H_LOOKOUT := 32
const BOON_MASK := 63
const HIRE_MASK := H_DRIVER | H_HACKER | H_LOOKOUT
const BOONS := [
	{"bit": B_SPARE, "id": "spare_loop", "name": "Spare Loop", "price": 700, "hire": false,
		"desc": "One more loop on the next job."},
	{"bit": B_BENT_COP, "id": "bent_cop", "name": "Bent Cop", "price": 450, "hire": false,
		"desc": "The police take 5 s longer on the next job."},
	{"bit": B_INSIDE, "id": "inside_man", "name": "Inside Man", "price": 350, "hire": false,
		"desc": "The next job's whole layout is on the tablet from the start."},
	{"bit": H_DRIVER, "id": "driver", "name": "Hire: Getaway Driver", "price": 1100, "hire": true,
		"desc": "Police take 3 s longer on every job for the rest of the spree."},
	{"bit": H_HACKER, "id": "hacker", "name": "Hire: Hacker", "price": 1100, "hire": true,
		"desc": "Cameras sweep 25% slower on every job for the rest of the spree."},
	{"bit": H_LOOKOUT, "id": "lookout", "name": "Hire: Lookout", "price": 1100, "hire": true,
		"desc": "Guards and cameras notice the crew 15% slower for the rest of the spree."},
]
const BENT_COP_S := 5.0
const DRIVER_S := 3.0
const HACKER_SLOW := 1.25
const LOOKOUT_FILL := 0.85
const GREEDY_WEIGHT := 1.5        # carried-weight penalty x1.5
const SPEED_PAR := 0.85           # speedrun clock: par loops x loop length x this

# ---- spree tuning
const SPREE_LEN := 4
const SPREE_STAKE := 600          # the fence fronts the crew this much for boons
const SPREE_SHARE := 0.5          # this share of every job's net also goes into the spree bag
const SPREE_FINISH := 2.0         # the bag pays out x2 at the end of the Big Score
const SPREE_CASH_OUT := 0.5       # walking away between jobs keeps half the bag
const STAGE_TIERS := [[0, 0, 1], [1, 1, 2], [1, 2, 2], [2, 2]]
const OFFER_NAMES := [["SAFE", "SPICY", "RISKY"], ["SAFE", "SPICY", "RISKY"], ["SPICY", "RISKY", "NASTY"], ["THE BIG SCORE", "THE BIG SCORE"]]
const MAX_BAG := 10_000_000

# ---- mastery challenges (per job id: 0-3 hand-made, 4-7 per difficulty)
const C_GHOST := 1
const C_CLEAN := 2
const C_LOOT := 4
const CHALLENGES := [
	{"bit": C_GHOST, "name": "Unseen", "desc": "Nobody seen, nobody cuffed"},
	{"bit": C_CLEAN, "name": "Clean hands", "desc": "Win at par without using a gadget"},
	{"bit": C_LOOT, "name": "Clean sweep", "desc": "Carry out every bonus valuable"},
]
const MASTERY_CASH := 250
const MASTERY_REP := 60
const DAILY_CASH := 600
const DAILY_REP := 120
const WEEKLY_CASH := 2500
const WEEKLY_REP := 400
const BOARD_KEEP := 5             # runs kept per daily / weekly board
const BOARDS_KEPT := 21           # boards kept (days + weeks)

## Cosmetics earned only by playing modes (cosmetics.gd "earn" items): id -> [counter, need].
const EARNED := {"beanie_gold": ["mastery", 6], "trail_gold": ["dailies", 3], "duffel_weekly": ["weeklies", 1],
	"mitt_spree": ["sprees", 1], "domino_master": ["mastery", 15]}

var game
var code := 0                     # the ACTIVE mode code (synced by the "mode" command): mode, modifiers, boons, stage, heat, day
var std_mods := 0                 # host: modifiers chosen for plain contracts (saved)
var spree := {}                   # host: the crime spree in progress (saved)
var boards := {}                  # "d<day>" / "w<week>" -> [runs] (saved)
var mastery := {}                 # "job" -> challenge bits (saved)
var counters := {"dailies": 0, "weeklies": 0, "sprees": 0}
var streak := {"last": -1, "n": 0, "best": 0}   # Daily Job streak: last cleared UTC day, days in a row, the longest (saved)
var day_override := -1            # tests: pretend it is this UTC day
var last_run := {}                # the summary of the last mode run (HUD / payout)
var attempt_spree := -1          # the spree (seed) the attempt in progress belongs to (-1: none)
var _deal_cache := {}             # "tier:seed:crew" -> proven full seed (daily / weekly / spree replays deal at once)


# ---------------------------------------------------------------- the mode code

static func encode(mode: int, mods: int, boons: int, stage: int, heat: int, day: int) -> int:
	return (clampi(mode, 0, 3)) | ((mods & MOD_MASK) << 2) | ((boons & BOON_MASK) << 10) | (clampi(stage, 0, 7) << 16) \
		| (clampi(heat, 0, 3) << 19) | ((maxi(day, 0) & 0xFFFFF) << 21)


static func mode_of(c: int) -> int:
	return c & 3


static func mods_of(c: int) -> int:
	return (c >> 2) & MOD_MASK


static func boons_of(c: int) -> int:
	return (c >> 10) & BOON_MASK


static func stage_of(c: int) -> int:
	return (c >> 16) & 7


static func heat_of(c: int) -> int:
	return (c >> 19) & 3


static func day_of(c: int) -> int:
	return (c >> 21) & 0xFFFFF


## A code from the host, cleaned (any int is safe: unknown bits are dropped).
static func sanitize(c: int) -> int:
	if c < 0:
		return 0
	return encode(mode_of(c), mods_of(c), boons_of(c), mini(stage_of(c), SPREE_LEN - 1), heat_of(c), day_of(c))


## What the simulation reads (Gear.mode_bits): modifiers | boons << 8.
static func sim_bits_of(c: int) -> int:
	return mods_of(c) | (boons_of(c) << 8)


func mode() -> int:
	return mode_of(code)


func mods() -> int:
	return mods_of(code)


## "mode" command (every PC, in order, before the "level" it belongs to).
func apply_code(c: int) -> void:
	code = sanitize(c)


# ---------------------------------------------------------------- daily / weekly (UTC date, no server)

func today() -> int:
	if day_override >= 0:
		return day_override
	return int(Time.get_unix_time_from_system()) / 86400


static func week_of(day: int) -> int:
	return floori((day + 3) / 7.0)     # weeks start on Monday (1970-01-01 was a Thursday); floor before 1970


static func weekday(day: int) -> int:
	return posmod(day + 3, 7)     # 0 = Monday (never negative, even for days before 1970)


static func daily_seed(day: int) -> int:
	return Level.h3(day, "daily", 1) & LevelGen.SEED_MASK


static func weekly_seed(week: int) -> int:
	return Level.h3(week, "weekly", 2) & LevelGen.SEED_MASK


## Mon Casing, Tue Pro, Wed Pro, Thu Mastermind, Fri Pro, Sat Mastermind, Sun Casing.
static func daily_tier(day: int) -> int:
	return [0, 1, 1, 2, 1, 2, 0][weekday(day)]


static func daily_mods(day: int) -> int:
	return pick_mods(Level.h3(day, "daily-mods", 3), 2 if weekday(day) >= 5 else 1)


## The Daily Job's heist twist (twists.gd): every crew gets the same one on the same date.
static func daily_twist(day: int) -> int:
	return Twists.pick(daily_tier(day), daily_seed(day), true)


## Days in a row with a Daily Job cleared, still alive today (cleared today or yesterday).
func streak_now() -> int:
	var last := int(streak.get("last", -1))
	return int(streak.get("n", 0)) if last >= 0 and today() - last <= 1 else 0


## A Daily Job clear on `day`: extends the streak (once per day), or starts a new one.
func _streak_clear(day: int) -> void:
	var last := int(streak.get("last", -1))
	if day == last:
		return
	var n := int(streak.get("n", 0)) + 1 if last >= 0 and day - last == 1 else 1
	streak = {"last": day, "n": n, "best": maxi(int(streak.get("best", 0)), n)}


## The best run of a date's Daily Job ({} if none): score, time, take, stars...
func daily_best(day: int) -> Dictionary:
	var b: Array = boards.get("d%d" % day, [])
	return b[0] if not b.is_empty() else {}


static func weekly_mods(week: int) -> int:
	return pick_mods(Level.h3(week, "weekly-mods", 4), 2)


## n distinct modifiers, a pure function of h.
static func pick_mods(h: int, n: int, exclude := 0) -> int:
	var pool: Array = []
	for m in MUTATORS:
		if not (int(m["bit"]) & exclude):
			pool.append(int(m["bit"]))
	var out := 0
	var k := h
	for i in mini(n, pool.size()):
		var j := k % pool.size()
		out |= int(pool[j])
		pool.remove_at(j)
		k = Level.h3(k, "next", i)
	return out


static func date_text(day: int) -> String:
	var d := Time.get_date_dict_from_unix_time(day * 86400)
	return "%04d-%02d-%02d" % [d["year"], d["month"], d["day"]]


## The shareable code of a daily / weekly job: everyone who types the same date gets this job.
static func share_code(mode: int, day: int) -> String:
	if mode == WEEKLY:
		return "W%d-%05X" % [week_of(day), weekly_seed(week_of(day))]
	return "D%s-%05X" % [date_text(day).replace("-", ""), daily_seed(day)]


# ---------------------------------------------------------------- jobs and seeds for the active mode

## The job a mode plays (-1: any; the crew picks the difficulty).
func forced_job() -> int:
	match mode():
		DAILY:
			return LevelGen.JOB0 + daily_tier(day_of(code))
		WEEKLY:
			return LevelGen.JOB0 + 2
		SPREE:
			var o := current_offer()
			return LevelGen.JOB0 + int(o.get("tier", 0)) if not o.is_empty() else -1
	return -1


## The seed the host deals for this job in the active mode (-1: a random one).
func forced_seed(job: int) -> int:
	if job != forced_job() or job < 0:
		return -1
	match mode():
		DAILY:
			return daily_seed(day_of(code))
		WEEKLY:
			return weekly_seed(week_of(day_of(code)))
		SPREE:
			return int(current_offer().get("seed", -1))
	return -1


func cached_deal(t: int, sd: int, crew: int) -> int:
	return int(_deal_cache.get("%d:%d:%d" % [t, sd, crew], -1))


func cache_deal(t: int, sd: int, crew: int, full: int) -> void:
	if _deal_cache.size() > 32:
		_deal_cache.clear()
	_deal_cache["%d:%d:%d" % [t, sd, crew]] = full


## The building style a seed gets (levelgen picks it from the seed alone): a sealed-dossier hint.
static func style_hint(t: int, sd: int) -> String:
	return LevelGen.STYLE_ORDER[Level.h3(sd & LevelGen.SEED_MASK, "style", t) % LevelGen.STYLE_ORDER.size()]


const STYLE_WORDS := {"bank": "a bank", "museum": "a museum", "casino": "a casino", "docks": "a harbour depot"}


# ---------------------------------------------------------------- modifiers

static func mutator(bit: int) -> Dictionary:
	for m in MUTATORS:
		if int(m["bit"]) == bit:
			return m
	return {}


static func mod_list(mods: int) -> Array:
	return MUTATORS.filter(func(m): return mods & int(m["bit"]))


## Payout bonus of a set of modifiers, in percent.
static func mod_bonus(mods: int) -> int:
	var n := 0
	for m in mod_list(mods):
		n += int(m["bonus"])
	return n


static func mod_names(mods: int) -> String:
	var out: PackedStringArray = []
	for m in mod_list(mods):
		out.append(Ui.cap(String(m["name"]).to_lower()))     # "Lights out, Speedrun" (the tiles keep the caps)
	return ", ".join(out) if not out.is_empty() else "No modifiers"


static func boon(bit: int) -> Dictionary:
	for b in BOONS:
		if int(b["bit"]) == bit:
			return b
	return {}


func toggle_std_mod(bit: int) -> void:
	std_mods ^= bit & MOD_MASK
	save()


## The speedrun target in ticks for the loaded job.
static func speed_target(g) -> int:
	return roundi(float(g.loop_ticks) * g.par() * SPEED_PAR)


## Ticks played this attempt: every kept loop plus this one.
static func run_ticks(g) -> int:
	var per_loop := {}
	for r in g.recordings:
		per_loop[int(r["loop"])] = maxi(int(per_loop.get(int(r["loop"]), 0)), (r["frames"] as PackedInt32Array).size())
	var n := 0
	for k in per_loop:
		n += int(per_loop[k])
	return n + (g.tick if g.state_name() in ["PLAYING", "WON", "FAILED"] else 0)


# ---------------------------------------------------------------- host: starting a mode

func _crew() -> int:
	return maxi(game.net.occupied().size() if game.net.active else 1, 1)


## "" if the local player may start a job now, else why not.
func can_start() -> String:
	if game.net.active and not game.net.is_host:
		return "The host picks the job."
	if game.net.active and game.state_name() == "LOBBY" and not game.net.all_ready():
		return "Waiting for everyone to be ready."
	if game.dealing != "":
		return "The fence is still dealing."
	return ""


## The code a mode starts with right now (host).
func code_for(m: int) -> int:
	var day := today()
	match m:
		DAILY:
			return encode(DAILY, daily_mods(day), 0, 0, 0, day)
		WEEKLY:
			return encode(WEEKLY, weekly_mods(week_of(day)), 0, 0, 0, day)
		SPREE:
			var o := current_offer()
			return encode(SPREE, int(o.get("mods", 0)), (int(spree.get("boons", 0)) | int(spree.get("hires", 0))) & BOON_MASK,
				int(spree.get("stage", 0)), int(spree.get("heat", 0)), day)
	return encode(STANDARD, std_mods, 0, 0, 0, day)


## Host / solo: announce a mode (every PC applies it before the next "level").
func announce(m: int) -> void:
	game.net.request("mode", code_for(m))


## Host / solo: start a job in mode m (job: the difficulty for a plain contract). "" or why not.
func start(m: int, job := -1) -> String:
	var why := can_start()
	if why != "":
		return why
	if m != STANDARD and DemoMode.active():
		return DemoMode.MODES_MSG
	if m == SPREE and current_offer().is_empty():
		return "Pick the next spree contract on the Job Board (H)."
	var g = game
	if not g.net.active:
		g.set_players(1)
	announce(m)
	var j := forced_job() if m != STANDARD else job
	if j < 0:
		j = LevelGen.JOB0
	if LevelGen.is_dealt(j) and not g.prog.tier_unlocked(LevelGen.tier_of(j)):
		return DemoMode.LOCKED_MSG if DemoMode.active() else "Legend jobs open at Crew Rank %d." % LevelGen.tier_info(3)["rank"]
	g.prog._sync_intel(j)
	g.prog.sync_gear(_crew())          # loadout code + every seat's kit
	# fresh: a mode's job is always dealt anew from its seed (cached once proven)
	g.with_level_arg(j, func(a: int) -> void: g.net.request("level", a), true)
	return ""


## Plain contracts from the title / lobby / CONTRACTS tab: the chosen modifiers, no mode.
func use_standard() -> void:
	if not game.net.active or game.net.is_host:
		announce(STANDARD)


# ---------------------------------------------------------------- crime spree (host)

func spree_active() -> bool:
	return bool(spree.get("active", false))


func new_spree() -> void:
	spree = {"active": true, "seed": randi() & 0xFFFFF, "stage": 0, "bag": SPREE_STAKE, "heat": 0, "hires": 0, "boons": 0,
		"pick": -1, "log": [], "result": "", "paid": 0}
	save()


## The sealed contracts on offer for the current stage (pure function of the spree seed).
func offers() -> Array:
	if not spree_active():
		return []
	var st: int = clampi(int(spree.get("stage", 0)), 0, SPREE_LEN - 1)
	var out: Array = []
	var tiers: Array = STAGE_TIERS[st]
	var heat_mods := heat_mods_of(int(spree.get("heat", 0)))
	for i in tiers.size():
		var h := Level.h3(int(spree["seed"]), "offer:%d" % st, i)
		var t: int = tiers[i]
		if st == SPREE_LEN - 1 and i == 1 and game != null and game.prog.tier_unlocked(3):
			t = 3                 # the Big Score can be a Legend job once it is open
		var n := 0 if (i == 0 and st < SPREE_LEN - 1) else 1
		if st == SPREE_LEN - 1 and t == 2:
			n = 2
		var mods := pick_mods(h, n, heat_mods) | heat_mods
		var sd := Level.h3(h, "seed", st) & LevelGen.SEED_MASK
		var mult: float = float(LevelGen.tier_info(t)["mult"]) * (1.0 + mod_bonus(mods) / 100.0)
		out.append({"i": i, "tier": t, "seed": sd, "mods": mods, "name": OFFER_NAMES[st][i], "style": style_hint(t, sd),
			"mult": mult})
	return out


## Spree Heat rides along: 2+ doubles the patrols, 3 cuts the lights too.
static func heat_mods_of(h: int) -> int:
	return (M_PATROLS if h >= 2 else 0) | (M_LIGHTS if h >= 3 else 0)


func current_offer() -> Dictionary:
	var p := int(spree.get("pick", -1))
	var os := offers()
	return os[p] if p >= 0 and p < os.size() else {}


func pick_offer(i: int) -> bool:
	if not spree_active() or i < 0 or i >= offers().size():
		return false
	spree["pick"] = i
	save()
	return true


## "" if this boon / hire can be bought from the spree bag now, else why not.
func boon_reason(bit: int) -> String:
	var b := boon(bit)
	if b.is_empty() or not spree_active():
		return "No spree running"
	var have := int(spree.get("hires", 0)) if b["hire"] else int(spree.get("boons", 0))
	if have & bit:
		return "Hired" if b["hire"] else "Bought"
	if int(b["price"]) > int(spree.get("bag", 0)):
		return "Not enough in the bag"
	return ""


func buy_boon(bit: int) -> bool:
	if boon_reason(bit) != "":
		return false
	var b := boon(bit)
	spree["bag"] = int(spree["bag"]) - int(b["price"])
	var key := "hires" if b["hire"] else "boons"
	spree[key] = int(spree.get(key, 0)) | bit
	save()
	return true


## Walk away between jobs with part of the bag.
func cash_out() -> int:
	if not spree_active() or game.prog.loadout_locked():
		return 0
	var paid := roundi(int(spree.get("bag", 0)) * SPREE_CASH_OUT) if int(spree.get("stage", 0)) > 0 else 0
	_end_spree("cashed", paid)
	return paid


func _end_spree(result: String, paid: int) -> void:
	spree["active"] = false
	spree["result"] = result
	spree["paid"] = paid
	if paid > 0 and game.prog.is_boss():
		game.prog.crew_fund = mini(game.prog.crew_fund + paid, _prog().MAX_MONEY)
		game.prog.rep = mini(game.prog.rep + paid / 20, _prog().MAX_REP)
		game.prog.save()
	save()


# ---------------------------------------------------------------- results (progression hooks)

## Extra payout lines for a won job in the active mode (Progression.compute_payout "extra").
func payout_extra(g, take: int) -> Dictionary:
	var out := {}
	var ms := mods_of(code)
	var pct := mod_bonus(ms)
	if ms & M_SPEED and run_ticks(g) > speed_target(g):
		pct -= int(mutator(M_SPEED)["bonus"])        # missed the run clock: that bonus is lost
	if pct > 0:
		out["Modifiers"] = roundi(take * pct / 100.0)
	var first := challenges_new(g)
	if first > 0:
		out["Mastery"] = MASTERY_CASH * first
	match mode():
		DAILY:
			if board_for(DAILY, day_of(code)).is_empty():
				out["Daily Job"] = DAILY_CASH
		WEEKLY:
			if board_for(WEEKLY, day_of(code)).is_empty():
				out["Weekly Heist"] = WEEKLY_CASH
	return out


## Mastery challenges this win completes: bits.
func challenges_met(g) -> int:
	var gear: Gear = g.level.gear
	var bits := 0
	var cuffs: int = gear.cuffs if gear else g.caught_log.size()
	if cuffs == 0 and (gear == null or gear.max_sus <= 0.0):
		bits |= C_GHOST
	var recs: Array = g.recordings.duplicate()
	for i in g.lives.size():
		recs.append({"player": g.players[i], "frames": g.cur[i]["frames"]})
	var used: Array = _prog().count_uses(recs)
	if g.loop_no <= g.par() and used[0] + used[1] + used[2] == 0:   # no gadget in any kit slot
		bits |= C_CLEAN
	if int(g.level.haul) >= max_haul(g.level) and max_haul(g.level) > 0:
		bits |= C_LOOT
	return bits


func challenges_new(g) -> int:
	var have := int(mastery.get(str(g.level_index), 0))
	var bits := challenges_met(g) & ~have
	var n := 0
	for c in CHALLENGES:
		if bits & int(c["bit"]):
			n += 1
	return n


## $ of every bonus valuable on the map (what Clean Sweep needs).
static func max_haul(lv: Level) -> int:
	var n := 0
	for it in lv.items:
		if it["kind"] != "loot" and bool(Level.ITEMS.get(it["kind"], {}).get("valuable", false)):
			n += int(Level.ITEMS[it["kind"]]["value"])
	return n


static func mastery_count(m: Dictionary) -> int:
	var n := 0
	for k in m:
		for c in CHALLENGES:
			if int(m[k]) & int(c["bit"]):
				n += 1
	return n


## Stealth rating of the final loop: S nobody seen, A nobody cuffed, B one cuff, C more.
static func stealth(g) -> String:
	var gear: Gear = g.level.gear
	var cuffs: int = gear.cuffs if gear else g.caught_log.size()
	if cuffs == 0 and (gear == null or gear.max_sus <= 0.0):
		return "S"
	if cuffs == 0:
		return "A"
	return "B" if cuffs == 1 else "C"


static func score_of(loops: int, par: int, ticks: int, loot: int, rating: String, mods: int) -> int:
	var s: int = 1000 * maxi(1, 6 + par - loops) + maxi(0, 3000 - ticks / 6) + loot + {"S": 2000, "A": 1200, "B": 500}.get(rating, 0)
	return roundi(s * (1.0 + mod_bonus(mods) / 100.0))


## Progression._settle_won (every PC): mastery, boards, spree, earned cosmetics.
func on_won(g, payout: Dictionary) -> void:
	var key := str(g.level_index)
	var met := challenges_met(g)
	var had := int(mastery.get(key, 0))
	mastery[key] = had | met
	var ticks := run_ticks(g)
	var rating := stealth(g)
	var loot: int = int(payout.get("p", {}).get("net", 0))
	last_run = {"mode": mode(), "mods": mods(), "loops": g.loop_no, "par": g.par(), "ticks": ticks, "loot": loot,
		"stealth": rating, "challenges": met, "crew": g.players.size(), "day": day_of(code), "won": true,
		"speed_ok": ticks <= speed_target(g), "speed_target": speed_target(g)}
	last_run["score"] = score_of(g.loop_no, g.par(), ticks, int(g.level.haul), rating, mods())
	last_run["stars"] = int(_results().popcount(_results().met_mask(g))) if g.level else 0
	last_run["haul"] = int(g.level.haul) if g.level else 0
	if mode() == DAILY:
		_streak_clear(day_of(code))
	if mode() in [DAILY, WEEKLY]:
		var first := board_for(mode(), day_of(code)).is_empty()
		_record(mode(), last_run)
		if first:
			counters["dailies" if mode() == DAILY else "weeklies"] = int(counters.get("dailies" if mode() == DAILY else "weeklies", 0)) + 1
			var rep := DAILY_REP if mode() == DAILY else WEEKLY_REP
			g.prog.rep = mini(g.prog.rep + rep, _prog().MAX_REP)
	var mrep := 0
	for c in CHALLENGES:
		if met & int(c["bit"]) and not (had & int(c["bit"])):
			mrep += MASTERY_REP
	g.prog.rep = mini(g.prog.rep + mrep, _prog().MAX_REP)
	if mode() == SPREE and spree_active() and g.prog.is_boss():
		_spree_won(g, payout)
	last_run["unlocked"] = grant_earned(g.prog)
	save()


func _spree_won(g, payout: Dictionary) -> void:
	var net: int = int(payout.get("p", {}).get("net", 0))
	var o := current_offer()
	spree["bag"] = mini(int(spree.get("bag", 0)) + roundi(net * SPREE_SHARE), MAX_BAG)
	var gear: Gear = g.level.gear
	var cuffs: int = gear.cuffs if gear else 0
	var h := int(spree.get("heat", 0)) + (1 if cuffs > 0 else 0) - (1 if stealth(g) == "S" else 0)
	if LevelGen.is_dealt(g.level_index) and LevelGen.tier_of(g.level_index) >= 2:
		h += 1                    # the big jobs make the news
	spree["heat"] = clampi(h, 0, 3)
	var log: Array = spree.get("log", [])
	log.append({"name": String(g.level.def.get("name", "")).left(40), "tier": int(o.get("tier", 0)), "net": net, "result": "won"})
	spree["log"] = log
	spree["boons"] = 0
	spree["pick"] = -1
	spree["stage"] = int(spree.get("stage", 0)) + 1
	if int(spree["stage"]) >= SPREE_LEN:
		counters["sprees"] = int(counters.get("sprees", 0)) + 1
		var paid := roundi(int(spree["bag"]) * SPREE_FINISH)
		last_run["spree_paid"] = paid
		spree["stage"] = SPREE_LEN - 1
		_end_spree("won", paid)


## Progression._settle_lost (every PC): a bust or walking away ends a spree.
func on_lost(g, why: String) -> void:
	last_run = {"mode": mode(), "won": false, "why": why}
	if spree_active() and attempt_spree == int(spree.get("seed", -2)) and g.prog.is_boss():
		var log: Array = spree.get("log", [])
		log.append({"name": String(g.level.def.get("name", "")).left(40) if g.level else "", "tier": int(current_offer().get("tier", 0)),
			"net": 0, "result": why})
		spree["log"] = log
		_end_spree("busted", 0)


## Is a bust final right now (no retrying the loop)? Crime Spree: yes.
## game.load_level (after the previous attempt is settled): which spree this attempt is for.
func on_attempt() -> void:
	attempt_spree = int(spree.get("seed", -1)) if mode() == SPREE and spree_active() and not current_offer().is_empty() else -1


func bust_is_final() -> bool:
	return mode() == SPREE


func board_key(m: int, day := -1) -> String:
	var d := today() if day < 0 else day
	return ("w%d" % week_of(d)) if m == WEEKLY else ("d%d" % d)


func board_for(m: int, day := -1) -> Array:
	return boards.get(board_key(m, day), [])


func best_for(m: int) -> Dictionary:
	var b := board_for(m)
	return b[0] if not b.is_empty() else {}


func _record(m: int, run: Dictionary) -> void:
	var key := board_key(m, int(run.get("day", today())))
	var b: Array = boards.get(key, [])
	b.append({"score": int(run["score"]), "ticks": int(run["ticks"]), "loops": int(run["loops"]), "loot": int(run["loot"]),
		"stealth": String(run["stealth"]), "crew": int(run["crew"]), "stars": clampi(int(run.get("stars", 0)), 0, 3)})
	b.sort_custom(func(x, y): return int(x["score"]) > int(y["score"]))
	if b.size() > BOARD_KEEP:
		b.resize(BOARD_KEEP)
	boards[key] = b
	_trim_boards()


func _trim_boards() -> void:
	var keys := boards.keys()
	if keys.size() <= BOARDS_KEPT:
		return
	keys.sort_custom(func(a, b): return int(String(a).substr(1)) * (7 if String(a).begins_with("w") else 1) \
		< int(String(b).substr(1)) * (7 if String(b).begins_with("w") else 1))
	for k in keys.slice(0, keys.size() - BOARDS_KEPT):
		boards.erase(k)


## Earned cosmetics whose goal is now met: added to the wardrobe. Returns the new ids.
func grant_earned(prog) -> Array:
	var got: Array = []
	for id in EARNED:
		var need: Array = EARNED[id]
		var have := mastery_count(mastery) if need[0] == "mastery" else int(counters.get(need[0], 0))
		if have >= int(need[1]) and not prog.wardrobe.has(id) and not (_cosmetics().item(id) as Dictionary).is_empty():
			prog.wardrobe[id] = true
			got.append(id)
	if not got.is_empty():
		prog.save()
	return got


## How to earn an earned cosmetic, and how far along this save is.
func earn_text(id: String) -> String:
	if not EARNED.has(id):
		return ""
	var need: Array = EARNED[id]
	var have := mastery_count(mastery) if need[0] == "mastery" else int(counters.get(need[0], 0))
	var what: String = {"mastery": "mastery stars", "dailies": "Daily Jobs", "weeklies": "Weekly Heists", "sprees": "Crime Sprees"}[need[0]]
	return "Earn: %s %d / %d" % [what, mini(have, int(need[1])), int(need[1])]


# ---------------------------------------------------------------- save (type-checked, clamped)

func load_from(c: ConfigFile) -> void:
	std_mods = SaveIO.num(c.get_value(SECTION, "std_mods", 0), 0, 0, MOD_MASK)
	spree = {}
	var sp = c.get_value(SECTION, "spree", {})
	if sp is Dictionary and sp.has("active") and sp["active"] is bool:
		spree = {"active": sp.get("active", false), "seed": SaveIO.num(sp.get("seed", 0), 0, 0, 0xFFFFF),
			"stage": SaveIO.num(sp.get("stage", 0), 0, 0, SPREE_LEN - 1), "bag": SaveIO.num(sp.get("bag", 0), 0, 0, MAX_BAG),
			"heat": SaveIO.num(sp.get("heat", 0), 0, 0, 3), "hires": SaveIO.num(sp.get("hires", 0), 0, 0, HIRE_MASK) & HIRE_MASK,
			"boons": SaveIO.num(sp.get("boons", 0), 0, 0, BOON_MASK) & ~HIRE_MASK & BOON_MASK,
			"pick": SaveIO.num(sp.get("pick", -1), -1, -1, 2), "log": [], "result": str(sp.get("result", "")).left(12),
			"paid": SaveIO.num(sp.get("paid", 0), 0, 0, MAX_BAG * 2)}
		var lg = sp.get("log", [])
		if lg is Array:
			for e in lg.slice(0, SPREE_LEN + 1):
				if e is Dictionary:
					spree["log"].append({"name": str(e.get("name", "")).left(40), "tier": SaveIO.num(e.get("tier", 0), 0, 0, 3),
						"net": SaveIO.num(e.get("net", 0), 0, 0, _prog().MAX_MONEY), "result": str(e.get("result", "")).left(12)})
	boards = {}
	var bd = c.get_value(SECTION, "boards", {})
	if bd is Dictionary:
		for k in bd:
			if not (k is String) or k.length() < 2 or not (k[0] in ["d", "w"]) or not k.substr(1).is_valid_int() or not (bd[k] is Array):
				continue
			var runs: Array = []
			for r in (bd[k] as Array).slice(0, BOARD_KEEP):
				if r is Dictionary:
					runs.append({"score": SaveIO.num(r.get("score", 0), 0, 0, 10_000_000), "ticks": SaveIO.num(r.get("ticks", 0), 0, 0, 60 * 60 * 60),
						"loops": SaveIO.num(r.get("loops", 1), 1, 1, 64), "loot": SaveIO.num(r.get("loot", 0), 0, 0, _prog().MAX_MONEY),
						"stealth": str(r.get("stealth", "C")).left(1) if str(r.get("stealth", "C")).left(1) in ["S", "A", "B", "C"] else "C",
						"crew": SaveIO.num(r.get("crew", 1), 1, 1, 4), "stars": SaveIO.num(r.get("stars", 0), 0, 0, 3)})
			runs.sort_custom(func(x, y): return int(x["score"]) > int(y["score"]))
			boards[k] = runs
		_trim_boards()
	mastery = {}
	var ma = c.get_value(SECTION, "mastery", {})
	if ma is Dictionary:
		for k in ma:
			if str(k).is_valid_int() and int(str(k)) >= 0 and int(str(k)) < LevelGen.JOB0 + LevelGen.TIER_COUNT:
				mastery[str(int(str(k)))] = SaveIO.num(ma[k], 0, 0, 7)
	counters = {"dailies": 0, "weeklies": 0, "sprees": 0}
	var co = c.get_value(SECTION, "counters", {})
	if co is Dictionary:
		for k in counters:
			counters[k] = SaveIO.num(co.get(k, 0), 0, 0, 100000)
	streak = {"last": -1, "n": 0, "best": 0}
	var sk = c.get_value(SECTION, "streak", {})
	if sk is Dictionary:
		streak = {"last": SaveIO.num(sk.get("last", -1), -1, -1, 0xFFFFF), "n": SaveIO.num(sk.get("n", 0), 0, 0, 100000),
			"best": SaveIO.num(sk.get("best", 0), 0, 0, 100000)}
		streak["best"] = maxi(int(streak["best"]), int(streak["n"]))


func save_to(c: ConfigFile) -> void:
	c.set_value(SECTION, "std_mods", std_mods)
	c.set_value(SECTION, "spree", spree)
	c.set_value(SECTION, "boards", boards)
	c.set_value(SECTION, "mastery", mastery)
	c.set_value(SECTION, "counters", counters)
	c.set_value(SECTION, "streak", streak)


func save() -> void:
	if game == null or game.prog == null:
		return
	game.prog.save()          # (Progression.save_to writes this section too)
