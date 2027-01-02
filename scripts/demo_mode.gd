class_name DemoMode
extends RefCounted
## The free browser demo ("try before you buy", docs/WEB_DEMO.md). On when the export has
## the `demo` feature tag (the "Web Demo" preset), or with `-- --demo` on desktop to try it.
##   - content: the four training heists and Casing jobs; Pro / Mastermind / Legend show a
##     locked "Full game" card; the Daily / Weekly / Spree boards are full-game only;
##   - online: in the browser, room codes over WebRTC (docs/WEB_ONLINE.md), same content
##     gating (the host deals pinned Casing jobs for the crew size: PINNED_CREW); no Direct IP
##     (no UDP in a browser) and no EOS;
##   - Casing jobs come from PINNED (proven offline by tools/demo_seeds.gd): the browser
##     never runs the solver bot;
##   - after the training and CASING_JOBS Casing wins: the demo-end screen (demo_end.gd).
## Never touches the simulation: it only gates menus and picks which proven seed is dealt.

## Where every call-to-action button goes, and what it says. Until a store page exists it is
## the GitHub repo page ("Get updates / wishlist soon"), not a dead store link; when the Steam
## page is up, change both here AND window.STORE_URL / window.CTA_LABEL in
## packaging/web/shell.html (tests/demo_test.gd checks they match).
const STORE_URL := "https://github.com/YHang777/TakeItBack"
const CTA_LABEL := "Get updates / wishlist soon"

const TIERS := [0]              # difficulties the demo deals (0 = Casing)
const CASING_JOBS := 3          # Casing wins after the training that finish the demo
## Proven solo Casing jobs, no modifiers (full seeds: layout | tuned clocks). tools/demo_seeds.gd
const PINNED := [6259877108, 5585896019, 5787801367, 4981605552, 5519438604, 5586582446, 5586980078, 6326938399]
## Online crews in the browser demo: proven for that crew size (tools/demo_seeds.gd crew=N)
const PINNED_CREW := {
	2: [6393598224, 5923372877, 5586333193, 5385114348],
	3: [5520694872, 5384839586, 6797616317, 5923141048],
	4: [4711750764, 6124253358, 5384807024, 6259789124],
}
const LOCK_LINE := "Full game"
const LOCKED_MSG := "Pro, Mastermind and Legend jobs are in the full game."
const MODES_MSG := "The Daily Job, Weekly Heist and Crime Spree are in the full game."
## What the full game adds (demo-end screen, locked cards).
const FULL_GAME := [
	["Three more difficulties", "Pro, Mastermind and Legend: keypads, lasers, sharp guards, no slack"],
	["Online co-op on every job", "Room codes or direct IP, on desktop too; Pro to Legend with your crew"],
	["Daily, Weekly and Crime Spree", "Shared boards, modifiers and a four-job Big Score"],
	["Heist twists and every trophy", "Power cuts, guard pups, rolling safes; trophy hats from the harder jobs"],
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


## Title menu rows that don't apply: Play online in the desktop demo (the browser has its
## WebRTC rooms), Direct IP in the demo and the browser (no UDP), Quit in the browser (a tab
## has no quit).
static func title_hidden(i: int, in_browser := web()) -> bool:
	return (i == 2 and active() and not in_browser) or (i == 3 and (active() or in_browser)) or (i == 7 and in_browser)


## The title rows from top to bottom (a row keeps its number: the Rush came later, it is 8, and leads).
const TITLE_ORDER := [8, 0, 1, 2, 3, 4, 5, 6, 7]


## Which line of the menu row i is on.
static func title_line(i: int) -> int:
	return TITLE_ORDER.slice(0, TITLE_ORDER.find(i)).filter(func(k): return not title_hidden(k)).size()


## The next title row that's shown, moving dir (+1 / -1) from i.
static func title_step(i: int, dir: int, n: int) -> int:
	for k in n:
		i = TITLE_ORDER[posmod(TITLE_ORDER.find(i) + dir, n)]
		if not title_hidden(i):
			return i
	return i


static func casing_clears(prog) -> int:
	return int(prog.clears.get(str(LevelGen.JOB0), 0))


## Training done and CASING_JOBS Casing jobs won.
static func finished(prog) -> bool:
	return prog.training_done(prog.game) and casing_clears(prog) >= CASING_JOBS


## The pinned jobs for a crew size: PINNED solo, PINNED_CREW online.
static func pinned_list(crew: int) -> Array:
	return PINNED if crew == 1 else PINNED_CREW.get(crew, [])


## A pinned, already-proven job for (tier, crew) in the demo; {} otherwise (the normal deal).
static func pinned(t: int, crew: int, prog = null) -> Dictionary:
	var list := pinned_list(crew)
	if not active() or t != 0 or list.is_empty():
		return {}
	if _deals < 0:
		_deals = casing_clears(prog) if prog != null else 0     # a returning player sees new layouts first
	var full: int = list[posmod(_deals, list.size())]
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
