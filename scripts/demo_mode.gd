class_name DemoMode
extends RefCounted
## The free browser demo ("try before you buy", docs/WEB_DEMO.md). On when the export has
## the `demo` feature tag (the "Web Demo" preset), or with `-- --demo` on desktop to try it.
##   - content: the four training heists and Casing jobs; Pro / Mastermind / Legend show a
##     locked "Full game" card; the Daily / Weekly / Spree boards are full-game only;
##   - solo only: no online menu items (and no EOS / ENet in the web build);
##   - Casing jobs come from PINNED (proven offline by tools/demo_seeds.gd): the browser
##     never runs the solver bot;
##   - after the training and CASING_JOBS Casing wins: the demo-end screen (demo_end.gd).
## Never touches the simulation: it only gates menus and picks which proven seed is dealt.

## The store page every "Get the full game" button opens. FILL IN before publishing the demo
## (also window.STORE_URL in packaging/web/shell.html; tests/demo_test.gd checks they match).
const STORE_URL := "https://store.steampowered.com/app/0000000/Echo_Loop/"

const TIERS := [0]              # difficulties the demo deals (0 = Casing)
const CASING_JOBS := 3          # Casing wins after the training that finish the demo
## Proven solo Casing jobs, no modifiers (full seeds: layout | tuned clocks). tools/demo_seeds.gd
const PINNED := [6259877108, 5585896019, 5787801367, 4981605552, 5519438604, 5586582446, 5586980078, 6326938399]
const LOCK_LINE := "Full game"
const LOCKED_MSG := "Pro, Mastermind and Legend jobs are in the full game."
const MODES_MSG := "The Daily Job, Weekly Heist and Crime Spree are in the full game."
## What the full game adds (demo-end screen, locked cards).
const FULL_GAME := [
	["Three more difficulties", "Pro, Mastermind and Legend: keypads, lasers, sharp guards, no slack"],
	["Online co-op for 1-4", "Room codes or direct IP; every loop, everyone's echoes join the crew"],
	["Daily, Weekly and Crime Spree", "Shared boards, modifiers and a four-job Big Score"],
	["The whole hideout", "Echo Lab, Workshop, Crew perks and the full wardrobe"],
]

static var forced := -1         # tests: 1 = act as the demo, 0 = never, -1 = the feature tag decides
static var _deals := -1         # which pinned job comes next


static func active() -> bool:
	if forced >= 0:
		return forced == 1
	return OS.has_feature("demo") or "--demo" in OS.get_cmdline_user_args()


static func web() -> bool:
	return OS.has_feature("web")


## Is this difficulty playable here?
static func tier_ok(t: int) -> bool:
	return not active() or t in TIERS


## Title menu rows that don't apply: online (demo / web) and Quit (a browser tab has no quit).
static func title_hidden(i: int) -> bool:
	return ((active() or web()) and i in [2, 3]) or (web() and i == 6)


## The next title row that's shown, moving dir (+1 / -1) from i.
static func title_step(i: int, dir: int, n: int) -> int:
	for k in n:
		i = posmod(i + dir, n)
		if not title_hidden(i):
			return i
	return i


static func casing_clears(prog) -> int:
	return int(prog.clears.get(str(LevelGen.JOB0), 0))


## Training done and CASING_JOBS Casing jobs won.
static func finished(prog) -> bool:
	return prog.training_done(prog.game) and casing_clears(prog) >= CASING_JOBS


## A pinned, already-proven job for (tier, crew) in the demo; {} otherwise (the normal deal).
static func pinned(t: int, crew: int, prog = null) -> Dictionary:
	if not active() or t != 0 or crew != 1 or PINNED.is_empty():
		return {}
	if _deals < 0:
		_deals = casing_clears(prog) if prog != null else 0     # a returning player sees new layouts first
	var full: int = PINNED[posmod(_deals, PINNED.size())]
	_deals += 1
	return {"sd": full & LevelGen.SEED_MASK, "full": full}


static func store_url() -> String:
	if web():
		var u = JavaScriptBridge.eval("window.STORE_URL || ''", true)
		if u is String and String(u).begins_with("https://"):
			return u
	return STORE_URL


static func open_store() -> void:
	OS.shell_open(store_url())
