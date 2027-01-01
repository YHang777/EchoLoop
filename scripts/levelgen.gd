class_name LevelGen
extends RefCounted
## Dealt heists (docs/LEVELGEN.md). The player picks a difficulty TIER; the host picks a
## seed; every PC builds the same level from (tier, seed, crew size), in the levels.gd format.
##
## Building plan (a floor plan, not noise):
##   west: the LOBBY hall (spawns, the green EXIT), back rooms behind it
##   middle: a CORRIDOR spine split into segments by GATES (the co-op locks), with front
##           rooms on both sides and back rooms behind them on the bigger tiers
##   east: the VAULT WING: the vault hall (antechamber), the security office above the
##         strongroom, a store below it, an archive / loading dock in the back bands
## Zones: every gate on the spine starts a new zone; rooms take the zone of the corridor
## segment they open onto, and doors between zones exist only at gates. The controls
## for gate g (plates, a vent, a talk hatch...) sit in rooms of zone <= g's own, so the
## locks are layered: the crew opens them in order, with their echoes holding the way.
##
## Devices are data in a REGISTRY (registry(), register()): each kind declares where it
## goes, how many hands it needs, a difficulty weight, a placement hook and a solver hook.
## The solver (levelgen_solver.gd) turns the placed devices into tasks for bots and proves
## the level in the real simulation.

const JOB0 := 4                # job ids: 0-3 hand-made heists, JOB0 + tier = a dealt job
const TIER_COUNT := 4
const MAX_TRIES := 48          # layout retries per seed (static fairness checks)
const CH := 3                  # corridor height

## Difficulty tiers. Every number here is a knob (docs/LEVELGEN.md, "Tiers").
const TIERS := [
	{"id": "casing", "name": "CASING", "tag": "easy", "rank": 1, "crew_hint": "1-2", "threats": "A camera, a sleepy patrol", "blurb": "forgiving",
		"cols": [2, 2], "depth": [[1, 1]], "gates": 2, "lobby_w": [8, 9], "col_w": [8, 10], "front_h": [5, 6],
		"back_h": [5, 6], "ante_w": [6, 7], "strong_w": [6, 7],
		"loops": 2, "solo_loops": 3, "spare": 3,
		"guards": [1, 1], "room_guards": [0, 0], "smart": 0.0, "guard_speed": [11, 13], "cams": [1, 1], "cam_switch": 0.0,
		"laser_rooms": [0, 0], "kinds": {"plate_door": 1.0, "relay_door": 0.8, "shuttle_door": 0.8}, "vaults": {"plate_vault": 1.0}, "talk": 0.0,
		"lesson": ["relay_door", "shuttle_door"], "grace": 1,
		"crack": 17.0, "loop_pad": 2.5, "police_slack": 9.0, "loop_slack": 22.0, "police_min": 7.0,
		"mult": 1.0, "gold": [1, 1], "gems": [0, 1], "coins": [6, 9], "crate": 0.0, "key_room": 0.0, "secret": 0.0,
		"heat": 0},
	{"id": "pro", "name": "PRO", "tag": "normal", "rank": 1, "crew_hint": "2-3", "threats": "Patrols, cameras, keypads", "blurb": "a proper job",
		"cols": [3, 4], "depth": [[1, 1], [2, 1], [1, 2]], "gates": 3, "lobby_w": [8, 10], "col_w": [8, 11], "front_h": [5, 7],
		"back_h": [5, 6], "ante_w": [6, 8], "strong_w": [6, 7],
		"loops": 2, "solo_loops": 3, "spare": 2,
		"guards": [1, 1], "room_guards": [0, 1], "smart": 0.3, "guard_speed": [12, 14], "cams": [1, 2], "cam_switch": 0.5,
		"laser_rooms": [0, 1], "kinds": {"plate_door": 1.0, "laser_plate": 0.8, "keypad_door": 0.6, "relay_door": 0.8, "shuttle_door": 0.8},
		"vaults": {"wheel_vault": 1.0, "dualkey_vault": 0.7, "plate_vault": 0.4}, "talk": 0.0, "grace": 1,
		"crack": 14.0, "loop_pad": 2.0, "police_slack": 6.5, "loop_slack": 15.0, "police_min": 5.0,
		"mult": 1.6, "gold": [1, 2], "gems": [1, 1], "coins": [8, 12], "crate": 0.5, "key_room": 0.4, "secret": 0.5,
		"heat": 0},
	{"id": "mastermind", "name": "MASTERMIND", "tag": "hard", "rank": 3, "training": 3, "crew_hint": "3-4", "threats": "Sharp guards, lasers", "blurb": "tight",
		"cols": [4, 5], "depth": [[2, 1], [1, 2], [2, 2]], "gates": 4, "lobby_w": [9, 10], "col_w": [8, 11], "front_h": [5, 7],
		"back_h": [5, 6], "ante_w": [7, 8], "strong_w": [6, 7],
		"loops": 3, "solo_loops": 4, "spare": 1,
		"guards": [1, 2], "room_guards": [1, 1], "smart": 0.6, "guard_speed": [12, 15], "cams": [2, 3], "cam_switch": 0.4,
		"laser_rooms": [1, 1], "kinds": {"plate_door": 0.8, "laser_plate": 0.8, "keypad_door": 0.5, "deadman_door": 0.8, "vent_lever": 0.9, "relay_door": 0.8, "breaker_laser": 0.8, "shuttle_door": 0.8},
		"vaults": {"wheel_vault": 1.0, "dualkey_vault": 0.8}, "talk": 0.6,
		"crack": 11.0, "loop_pad": 1.5, "police_slack": 5.0, "loop_slack": 11.0, "police_min": 3.5,
		"mult": 2.5, "gold": [2, 3], "gems": [1, 2], "coins": [10, 14], "crate": 0.6, "key_room": 0.5, "secret": 0.7,
		"heat": 0},
	{"id": "legend", "name": "LEGEND", "tag": "expert", "rank": 6, "training": 4, "crew_hint": "3-4", "threats": "Everything, wide awake", "blurb": "no slack",
		"cols": [5, 6], "depth": [[2, 2]], "gates": 5, "lobby_w": [9, 11], "col_w": [8, 11], "front_h": [6, 7],
		"back_h": [5, 6], "ante_w": [7, 8], "strong_w": [7, 7],
		"loops": 3, "solo_loops": 5, "spare": 1,
		"guards": [2, 3], "room_guards": [1, 2], "smart": 1.0, "guard_speed": [13, 16], "cams": [3, 4], "cam_switch": 0.3,
		"laser_rooms": [1, 2], "kinds": {"deadman_door": 1.0, "laser_plate": 0.8, "keypad_door": 0.4, "vent_lever": 1.0, "plate_door": 0.6, "relay_door": 0.9, "breaker_laser": 1.0, "shuttle_door": 0.8},
		"vaults": {"wheel_vault": 1.0, "dualkey_vault": 0.6}, "talk": 0.9,
		"crack": 8.5, "loop_pad": 1.0, "police_slack": 3.5, "loop_slack": 8.0, "police_min": 2.5,
		"mult": 4.0, "gold": [3, 4], "gems": [2, 3], "coins": [12, 16], "crate": 0.7, "key_room": 0.6, "secret": 0.8,
		"heat": 1},
]

## Building styles: a heist3d.gd theme, a job-name generator and wall signs.
const STYLES := {
	"bank": {"pre": ["Copperline", "Ashgrove", "Kingsmere", "Brightwater", "Halloway", "Silverbrook", "Larkspur", "Ironvale",
			"Old Mint", "Wexford", "Marrow & Sons", "Goldcrest"],
		"post": ["Depository", "Savings & Loan", "Trust Company", "Reserve", "Exchange", "Bank"],
		"signs": ["TELLERS: CLOSED", "PLEASE WAIT HERE", "VAULT HOURS: NEVER", "NO LOITERING", "INTEREST: SOME", "SMILE! :)",
			"STAFF ONLY", "MIND THE ROPE", "ONE QUEUE ONLY", "FREE PENS (NOT REALLY)"],
		"rooms": ["tellers", "office", "records", "lounge", "office"]},
	"museum": {"pre": ["Verity", "Halcyon", "Marlowe", "Northlight", "Aurelian", "Saint Ives", "Whitcombe", "Lumen", "Ashby",
			"Cobalt", "Ellery", "Thistle"],
		"post": ["Gallery", "Museum", "Collection", "Institute", "Archive", "Hall of Antiquities"],
		"signs": ["PLEASE DO NOT TOUCH", "NO FLASH PHOTOGRAPHY", "GIFT SHOP ->", "QUIET PLEASE", "PRICELESS. PROBABLY.",
			"MODERN ART (?)", "EXHIBIT CLOSED", "STAFF ONLY", "THIS WAY ->", "DO NOT FEED THE STATUES"],
		"rooms": ["gallery", "gallery", "archive", "workshop", "office"]},
	"casino": {"pre": ["Gilded Ace", "Lucky Seven", "Golden Fox", "Velvet Room", "Neon Palms", "Starlight", "Blue Baccarat",
			"Royal Flush", "Silver Dice", "Crimson Queen", "High Roller", "Moonlit Jack"],
		"post": ["Casino", "Card Club", "Resort", "Lounge", "Gaming Hall"],
		"signs": ["HOUSE ALWAYS WINS", "NO CARD COUNTING", "CASHIER ->", "HIGH STAKES", "BUFFET CLOSED", "LUCKY!",
			"STAFF ONLY", "PLAY NICE", "JACKPOT (SOON)", "NO REFUNDS"],
		"rooms": ["gaming", "gaming", "counting", "lounge", "office"]},
	"docks": {"pre": ["Saltmarsh", "Pier Nine", "Greywater", "Northbank", "Anchor Row", "Tidewell", "Rustgate", "Blackwharf",
			"Gull Point", "Harbourline", "Ropewalk", "Ferrybridge"],
		"post": ["Depot", "Customs House", "Bonded Warehouse", "Freight Yard", "Shipping Office"],
		"signs": ["MIND THE GAP", "DO NOT THROW KEYS", "FRAGILE", "THIS SIDE UP", "DOCK 7", "FORKLIFTS ONLY",
			"CAUTION: VERY DEEP HOLE", "STAFF ONLY", "NO SMOKING", "LOADING BAY ->"],
		"rooms": ["warehouse", "warehouse", "office", "cold", "lounge"]},
}
const STYLE_ORDER := ["bank", "museum", "casino", "docks"]

## Districts (design pass 2, docs/PROGRESSION.md "Districts"): every building style is a
## district that opens with Crew Rank and has one signature rule from Pro up (the device is
## forced into every job there). Casing keeps the lesson deck instead.
const DISTRICTS := {
	"bank": {"name": "Financial District", "rank": 1, "sig": "dualkey_vault",
		"rule": "Two-person rule: every vault takes two keys turned at once."},
	"museum": {"name": "Museum Quarter", "rank": 2, "sig": "scale_floor",
		"rule": "Display floors: the strongroom floor weighs whoever walks on it."},
	"docks": {"name": "The Docks", "rank": 4, "sig": "mail_chute",
		"rule": "Old freight lines: a mail belt runs from the strongroom to the front, and the loading crew's door is always there."},
	"casino": {"name": "Casino Strip", "rank": 6, "sig": "cryptex_vault",
		"rule": "Roulette vaults: the vault door wears spinning rings, one echo per ring."},
}
## Districts the host deals from (bit i = STYLE_ORDER[i]); Progression sets it from the
## Crew Rank. Seeds of other districts are skipped in deal() (no protocol change: clients
## just rebuild the seed they are sent).
static var district_mask := 15


## The district (style) a layout seed lands in, without building it.
static func style_of(t: int, sd: int) -> String:
	return STYLE_ORDER[Level.h3(sd & SEED_MASK, "style", clampi(t, 0, TIER_COUNT - 1)) % STYLE_ORDER.size()]


static func district_open(style_id: String, mask: int) -> bool:
	return (mask >> maxi(STYLE_ORDER.find(style_id), 0)) & 1 == 1

# map characters for legend entries (never the fixed ones: # . ~ X 1-4 K $ L c G J C)
const POOL := "abdefghijkmnopqrstuvwxyzABDEFHIMNOPQRSTUVWYZ56789!=_@%&*+?^<>;:"
const GOAL := "Get the $ LOOT out through the green EXIT"


# ---------------------------------------------------------------- registry

## Device registry: kind -> spec. Built-in kinds below; other scripts add theirs with
## register() (docs/LEVELGEN.md "Adding a device"). Spec keys:
##   "role"      "gate" (a corridor lock), "vault" (the strongroom door), "threat", "loot",
##               "shortcut" or "aid"
##   "min_tier"  first tier that deals it          "weight"  difficulty weight (metrics)
##   "hands"     bodies it ties up: an int, or "var" (the generator picks 1-4)
##   "sync"      extra bodies needed at one exact moment (dual keys: 2)
##   "needs"     placement constraints: "back_room", "wall_spot", "gate_wall"...
##   "place"     placement hook: method name on LevelGen, or [script path, static method]
##               called as hook(gen, ctx) -> instance Dictionary ({} = can't place here)
##   "solve"     solver hook: method name on LevelSolver, or [script path, static method]
##               called as hook(inst) -> Array of solver tasks (levelgen_solver.gd)
static var _extra := {}
const DEV_GEN := "res://scripts/devices_gen.gd"


static func registry() -> Dictionary:
	var r := {
		"plate_door": {"role": "gate", "min_tier": 0, "weight": 1.0, "hands": "var", "needs": ["gate_wall", "post_room"],
			"place": "place_plate_door", "solve": "solve_posts", "intel": "The inner doors open from floor plates somewhere close by."},
		"laser_plate": {"role": "gate", "min_tier": 1, "weight": 1.2, "hands": "var", "needs": ["gate_wall", "post_room"],
			"place": "place_laser_plate", "solve": "solve_posts", "intel": "One corridor is strung with beams. Something nearby keeps them quiet."},
		"deadman_door": {"role": "gate", "min_tier": 2, "weight": 1.6, "hands": 1, "needs": ["gate_wall", "post_room"],
			"place": "place_deadman_door", "solve": "solve_posts", "intel": "One plate doesn't forgive. Step off it and the whole place knows."},
		"keypad_door": {"role": "gate", "min_tier": 1, "weight": 1.1, "hands": 0, "needs": ["gate_wall", "wall_spot"],
			"place": "place_keypad_door", "solve": "solve_keypad", "intel": "Security never remembers the codes: half on a screen, half on a note."},
		"vent_lever": {"role": "gate", "min_tier": 2, "weight": 1.8, "hands": 2, "needs": ["gate_wall", "back_room"],
			"place": "place_vent_lever", "solve": "solve_vent", "intel": "There's a control room nobody walks into. Nobody said anything about climbing."},
		# Boost (two-person action): a waist-high wall seals a control room; one crouches, one
		# vaults over (an echo can be the one who crouches). Dealt from Pro up, now and then.
		"ledge_lever": {"role": "gate", "min_tier": 1, "weight": 1.6, "hands": 2, "needs": ["gate_wall", "back_room"],
			"odds": [0.0, 0.6, 0.5, 0.5], "place": "place_ledge_lever", "solve": "solve_vent",
			"intel": "The control room's doorway is bricked up to the waist. One of you crouches, one of you jumps."},
		# co-op unlock devices (scripts/devices.gd, docs/DEVICES.md); the solver works them
		# through Devices.plan_for
		"relay_door": {"role": "gate", "min_tier": 0, "weight": 1.4, "hands": "var", "needs": ["gate_wall", "wall_spot"],
			"place": "place_relay_door", "solve": "solve_relay", "intel": "An inner door opens from wall switches, pressed in order, far apart, quickly."},
		# shuttle switches (design pass 2): two switches far from the gate, each holds it open a few
		# seconds and they only work in turn, so one body (an echo) paces between them all loop
		"shuttle_door": {"role": "gate", "min_tier": 0, "weight": 1.3, "hands": 1, "needs": ["gate_wall", "wall_spot"],
			"place": "place_shuttle_door", "solve": "solve_shuttle", "move": true,
			"intel": "One inner door runs on two timer buttons that only work in turn. Somebody has to keep pacing between them. From the inside it just pushes open."},
		"breaker_laser": {"role": "gate", "min_tier": 2, "weight": 1.3, "hands": 1, "needs": ["gate_wall", "wall_spot"],
			"place": "place_breaker_laser", "solve": "solve_breaker", "intel": "The beams share a breaker. Somebody pinned the fuse map up nowhere near the box."},
		"tape_loop": {"role": "aid", "min_tier": 1, "weight": 0.6, "hands": 1, "needs": ["wall_spot"],
			"place": "", "solve": "", "intel": "An old terminal can feed the cameras yesterday's tape, if you hold your nerve."},
		# "odds": per-tier pick weight [casing, pro, mastermind, legend] next to the tier's own
		# kinds (see _offer); a kind without "odds" is dealt only through TIERS[...]["kinds"]
		"mirror_relay": {"role": "gate", "min_tier": 2, "weight": 1.5, "hands": 1, "needs": ["beam_room"], "odds": [0.0, 0.0, 0.7, 0.8],
			"place": "place_mirror_relay", "solve": "solve_mirror", "intel": "A beam runs along one wall. Turn its mirror, and keep everyone out of the line."},
		"twin_scanner": {"role": "gate", "min_tier": 1, "weight": 1.6, "hands": 2, "needs": ["wall_spot"], "odds": [0.0, 0.5, 0.6, 0.7],
			"place": "place_twin_scanner", "solve": "solve_twin", "intel": "Two palm scanners, one print. Nobody can be in two places at once. Nearly nobody."},
		"keycard_reader": {"role": "gate", "min_tier": 1, "weight": 1.7, "hands": 1, "needs": ["guard_post"], "odds": [0.0, 0.5, 0.6, 0.7],
			"place": "place_keycard_reader", "solve": "solve_keycard", "intel": "One guard keeps the door card clipped to his back. He never looks up from his screens."},
		"radio_lure": {"role": "aid", "min_tier": 2, "weight": 0.4, "hands": 0, "needs": ["smart_guard"], "odds": [0.0, 0.0, 0.5, 0.8],
			"place": "place_radio_lure", "solve": "", "intel": "Somebody left a radio on a shelf. The guards hate that song."},
		"plate_vault": {"role": "vault", "min_tier": 0, "weight": 1.0, "hands": "var", "needs": ["post_room"],
			"place": "place_plate_vault", "solve": "solve_posts", "intel": "The strongroom door is held shut by its own floor wiring."},
		"wheel_vault": {"role": "vault", "min_tier": 1, "weight": 1.5, "hands": "crew", "needs": ["ante"],
			"place": "place_wheel_vault", "solve": "solve_wheel", "intel": "The vault wheel is heavier than it looks."},
		"dualkey_vault": {"role": "vault", "min_tier": 1, "weight": 1.4, "hands": 0, "sync": 2, "needs": ["wall_spot"],
			"place": "place_dualkey_vault", "solve": "solve_dualkey", "intel": "The vault is on a two-person rule. Two keys, far apart, one moment."},
		"talk_guard": {"role": "threat", "min_tier": 2, "weight": 1.5, "hands": 1, "needs": ["strongroom"],
			"place": "place_talk_guard", "solve": "solve_talk", "intel": "The strongroom has a minder who never says no to a chat."},
		"patrol_guard": {"role": "threat", "min_tier": 0, "weight": 1.0, "hands": 0, "needs": ["crossing"],
			"place": "place_patrol_guard", "solve": "", "intel": ""},
		"room_guard": {"role": "threat", "min_tier": 1, "weight": 0.8, "hands": 0, "needs": ["side_room"],
			"place": "place_room_guard", "solve": "", "intel": ""},
		# guard archetypes (guards/guard_types.gd): each turns one placed guard into its type,
		# by a seeded roll per tier ("chance"); the solver reads them through GuardTypes
		"sleepy_guard": {"role": "guard_type", "min_tier": 0, "max_tier": 1, "tier_chance": [1.0, 0.4, 0.0, 0.0], "weight": -0.3, "hands": 0,
			"needs": ["patrol"], "place": ["res://scripts/guards/guard_types.gd", "gen_assign"], "solve": "",
			"intel": "One of the night patrol naps on his feet. Don't run past him."},
		"drone_guard": {"role": "guard_type", "min_tier": 1, "tier_chance": [0.0, 0.35, 0.5, 0.6], "weight": 0.5, "hands": 0,
			"needs": ["patrol"], "place": ["res://scripts/guards/guard_types.gd", "gen_assign"], "solve": "",
			"intel": "A lamp drone flies one of the routes. EMP pucks drop it."},
		"chief_guard": {"role": "guard_type", "min_tier": 1, "tier_chance": [0.0, 0.3, 0.5, 0.6], "weight": 0.6, "hands": 0,
			"needs": ["room_guard"], "place": ["res://scripts/guards/guard_types.gd", "gen_assign"], "solve": "",
			"intel": "The shift chief carries the radio. If he hears you, they all do."},
		# the Sniffer paces a side loot room (never a spine patrol): it only tracks crews who go
		# in after the extra loot, so the solver's main plan never crosses a nose
		"hound_guard": {"role": "guard_type", "min_tier": 2, "tier_chance": [0.0, 0.0, 0.45, 0.6], "weight": 0.8, "hands": 0,
			"needs": ["room_guard"], "place": ["res://scripts/guards/guard_types.gd", "gen_assign"], "solve": "",
			"intel": "A sniffer minds one of the side rooms. It follows footsteps, and your echoes leave them too."},
		"watcher_guard": {"role": "guard_type", "min_tier": 2, "tier_chance": [0.0, 0.0, 0.25, 0.45], "weight": 0.7, "hands": 0,
			"needs": ["room_guard"], "place": ["res://scripts/guards/guard_types.gd", "gen_assign"], "solve": "",
			"intel": "A night owl keeps watch over one room. It hates seeing double."},
		"camera": {"role": "threat", "min_tier": 0, "weight": 0.6, "hands": 0, "needs": ["corridor"],
			"place": "place_camera", "solve": "", "intel": ""},
		"laser_alcove": {"role": "loot", "min_tier": 1, "weight": 0.5, "hands": 0, "needs": ["side_room"],
			"place": "place_laser_alcove", "solve": "", "intel": ""},
		"crate": {"role": "loot", "min_tier": 1, "weight": 0.3, "hands": 0, "needs": ["side_room"],
			"place": "place_crate", "solve": "", "intel": ""},
		"key_room": {"role": "loot", "min_tier": 1, "weight": 0.3, "hands": 0, "needs": ["side_room"],
			"place": "place_key_room", "solve": "", "intel": ""},
		"secret_exit": {"role": "shortcut", "min_tier": 1, "weight": 0.2, "hands": 0, "needs": ["dock"],
			"place": "place_secret_exit", "solve": "", "intel": "The loading crew always clocked out early. Nobody ever saw them leave."},
		"terminal": {"role": "aid", "min_tier": 0, "weight": 0.0, "hands": 0, "needs": ["office"],
			"place": "", "solve": "", "intel": ""},
		"lockpick": {"role": "aid", "min_tier": 0, "weight": 0.0, "hands": 0, "needs": ["strongroom"],
			"place": "", "solve": "", "intel": ""},
		# cryptex rings, the strongroom floor scale and the mail chute (docs/DEVICES.md 8-10):
		# hooks in scripts/devices_gen.gd. "odds" = pick weight next to the tier's own kinds;
		# "chance" = dealt on top of the plan in that share of jobs (_place_extras)
		"cryptex_vault": {"role": "vault", "min_tier": 1, "weight": 1.6, "hands": "rings", "odds": 0.7, "needs": ["wall_spot", "ante"],
			"place": [DEV_GEN, "place_cryptex_vault"], "solve": [DEV_GEN, "solve_cryptex"],
			"intel": "The vault door wears rings that won't sit still. Only one window knows how they should sit."},
		"scale_floor": {"role": "threat", "min_tier": 1, "weight": 0.7, "hands": 0, "chance": 0.35, "excl": ["mail_chute"],
			"needs": ["strongroom"], "place": [DEV_GEN, "place_scale_floor"], "solve": [DEV_GEN, "solve_scale"],
			"intel": "The strongroom floor counts what walks on it."},
		"mail_chute": {"role": "aid", "min_tier": 1, "weight": 0.4, "hands": 0, "chance": 0.3, "excl": ["scale_floor"],
			"needs": ["strongroom", "corridor"], "place": [DEV_GEN, "place_mail_chute"], "solve": [DEV_GEN, "solve_chute"],
			"intel": "The old mail belt still runs from the strongroom to the front desk."},
	}
	for k in _extra:
		r[k] = _extra[k]
	return r


## Adds (or replaces) a device kind. Call it from your device script's static init, or
## before generating (tests). See docs/LEVELGEN.md for the contract.
static func register(kind: String, spec: Dictionary) -> void:
	_extra[kind] = spec
	_cache.clear()


static func unregister(kind: String) -> void:
	_extra.erase(kind)
	_cache.clear()


## Calls a hook given as a method name on `obj` or as [script path, static method].
static func call_hook(hook, obj: Object, args: Array) -> Variant:
	if hook is Array and (hook as Array).size() == 2:
		# a device script's static hook gets the generator (or the solver) first
		var s = load(str(hook[0]))
		return s.callv(str(hook[1]), [obj] + args)
	if hook is String and str(hook) != "" and obj.has_method(str(hook)):
		return obj.callv(str(hook), args)
	return null


# ---------------------------------------------------------------- public API

static func tier_of(job: int) -> int:
	return clampi(job - JOB0, 0, TIER_COUNT - 1)


static func is_dealt(job: int) -> bool:
	return job >= JOB0 and job < JOB0 + TIER_COUNT


static func tier_info(t: int) -> Dictionary:
	return TIERS[clampi(t, 0, TIER_COUNT - 1)]


## Most a crew can add to the money bag at a difficulty (gold, gems, a crate), for the cards.
static func extra_take(t: int) -> int:
	var T: Dictionary = tier_info(t)
	return int(T["gold"][1]) * int(Level.ITEMS["gold"]["value"]) + int(T["gems"][1]) * int(Level.ITEMS["gem"]["value"]) \
		+ (roundi(400 + 200 * t) if float(T["crate"]) > 0.0 else 0)


## Card accent of a difficulty.
static func tier_color(t: int) -> Color:
	return [Color(0.45, 0.8, 0.55), Color(0.4, 0.68, 0.95), Color(0.95, 0.66, 0.3), Color(0.92, 0.36, 0.42)][clampi(t, 0, 3)]


## Loops the reference plan needs for this crew (the "par").
static func par_loops(t: int, crew: int) -> int:
	var T: Dictionary = tier_info(t)
	return int(T["solo_loops"]) if crew <= 1 else int(T["loops"])


static var _cache := {}
static var _lock := Mutex.new()     # (the host proves jobs on a worker thread)
const SEED_BITS := 20
const SEED_MASK := (1 << 20) - 1
const TUNE_MASK := (1 << 14) - 1   # tuned clocks above the layout seed: loop 6 bits x 5 s, police 8 bits x 0.5 s
static var debug := false
var fail := ""
var fail_kind := ""


## The level dict for (tier, seed, crew). Pure and cached: every PC builds the same one.
## seed = 20 bits of layout seed + (optional) 12 bits of solver-tuned timers above them
## (see tune()): the host proves the job and tunes its clocks, the clients just rebuild it.
static func generate(t: int, seed: int, crew: int) -> Dictionary:
	var key := "%d:%d:%d" % [t, seed, crew]
	_lock.lock()
	var hit = _cache.get(key)
	_lock.unlock()
	if hit != null:
		return hit
	var base := _generate_base(t, seed & SEED_MASK, crew)
	var out := base
	var tn := (seed >> SEED_BITS) & TUNE_MASK
	var tw := Twists.of_seed(seed)     # a heist twist rides above the clocks (twists.gd)
	if tn != 0 and base.has("gen"):
		out = base.duplicate(true)
		# a hand-made / buggy host seed can't decode to an impossible clock (tune() only makes
		# loops of 40 s and more, and police clocks of 4 s and more)
		# LOOP_SCALE: the played loop is longer than the one the solver proved (room to explore
		# and plan; the proof stays the stricter clock). Decoded here, so every seed (saved ones
		# and the demo's too) gets it and every PC agrees.
		out["loop_seconds"] = maxi(int(ceil((tn & 63) * 5 * LOOP_SCALE / 5.0)) * 5, MIN_LOOP_S)
		out["police_seconds"] = maxf(float((tn >> 6) & 255) * 0.5, MIN_POLICE_S)
		out["gen"]["timers"] = "tuned"
		out["gen"]["seed"] = Twists.strip(seed)
		out["hash"] = def_hash(out)
	if tw != Twists.NONE and base.has("gen"):
		if is_same(out, base):
			out = base.duplicate(true)
		out = Twists.apply(out, tw, seed)
		out["hash"] = def_hash(out)
	_lock.lock()
	if _cache.size() > 64:
		_cache.clear()
	_cache[key] = out
	_lock.unlock()
	return out


static func _generate_base(t: int, seed: int, crew: int) -> Dictionary:
	var key := "base:%d:%d:%d" % [t, seed, crew]
	_lock.lock()
	var hit = _cache.get(key)
	_lock.unlock()
	if hit != null:
		return hit
	var out: Dictionary = {}
	for attempt in MAX_TRIES:
		var g := LevelGen.new()
		out = g._build(clampi(t, 0, TIER_COUNT - 1), seed, clampi(crew, 1, 4), attempt)
		if debug:
			print("  attempt %d: %s %s" % [attempt, "ok" if not out.is_empty() else g.fail, g.fail_kind])
		if not out.is_empty():
			break
	if out.is_empty():
		push_error("levelgen: no valid layout for %s" % key)
		out = Levels.all()[0].duplicate(true)
	_lock.lock()
	_cache[key] = out
	_lock.unlock()
	return out


## Stable hash of everything the simulation reads from a level dict (goes into the world hash).
static func def_hash(d: Dictionary) -> int:
	var s := "|".join(PackedStringArray(d.get("map", [])))
	s += var_to_str(d.get("legend", {})) + var_to_str(d.get("guards", [])) + var_to_str(d.get("cameras", []))
	s += str(d.get("police_seconds", 0)) + str(d.get("loop_seconds", 0)) + str(d.get("max_loops", 0))
	if d.has("twist"):
		s += var_to_str(d["twist"])      # (twists.gd: only twisted jobs; the others hash as before)
	return Level.h3(0, s.sha256_text(), 1)


## Now and then a deal is a landmark job: a hand-made heist instead (-1: not this time).
## Casing deals heist 2, Pro heist 3, Mastermind heist 4 (Legend: always a dealt job).
static func landmark_for(t: int, seed: int) -> int:
	if t >= 3 or Level.h3(seed, "landmark", t) % 10 != 0:
		return -1
	return t + 1


## The fairness gate. Runs the solver (levelgen_solver.gd) on the layout of `seed` with its
## generous first-guess clocks, as the HUMAN-MODEL bot (walks near guards, a beat before each
## device, cracks at a human's p90: design pass 2); if the crew can win it within the loop
## budget, sets the clocks from the solved run: loop = the bot's escape time (which already
## includes the tier's safe-crack wait) + 15 % of its moving time (human routes) + a pad,
## police = the bot's alarm-to-escape time (+ 15 % of moving) + the tier's police slack.
## Returns the full seed (layout | tuned clocks), or -1 if the job fails.
## mods: contract modifiers (Modes.M_*) the job will be played under: the bot plays with them.
## human = false tunes against the old frame-perfect bot (design probe comparisons).
static func tune(t: int, seed: int, crew: int, report := {}, mods := 0, human := true) -> int:
	var s := seed & SEED_MASK
	var d := generate(t, s, crew)
	if not d.has("gen"):
		return -1
	var opts := {"human": human}
	if mods != 0:
		opts["mods"] = mods
	var rep := LevelSolver.solve(d, crew, opts)
	report.merge(rep, true)
	if not rep.get("ok", false):
		return -1
	var T: Dictionary = tier_info(t)
	var route_k: float = LevelSolver.HUMAN_ROUTE if human else 0.0
	var e := float(rep["escape_tick"]) / 60.0 + route_k * float(rep.get("move_ticks", 0)) / 60.0
	var a := float(rep["alarm_tick"]) / 60.0 + route_k * float(int(rep.get("move_ticks", 0)) - int(rep.get("move_after", 0))) / 60.0
	var loop_q := int(ceil((e + float(T["loop_pad"])) / 5.0))
	var pol_q := int(ceil((e - a + float(T["police_slack"])) * 2.0))
	if loop_q < 8 or loop_q > 63 or pol_q > 255:
		report["ok"] = false
		report["reason"] = "clocks out of range (loop %d s, police %.1f s)" % [loop_q * 5, pol_q * 0.5]
		return -1
	pol_q = maxi(pol_q, 16)
	report["tuned_loop"] = loop_q * 5
	report["tuned_police"] = pol_q * 0.5
	var crack_wait := float(rep.get("crack_budget", 0.0)) - (float(rep["loop_ticks"]) - float(rep["escape_tick"])) / 60.0
	report["tuned_crack_budget"] = crack_wait + loop_q * 5 - e     # (the human route's 15 % is already spent)
	report["tuned_police_slack"] = pol_q * 0.5 - (e - a)
	return s | ((loop_q | (pol_q << 6)) << SEED_BITS)


## The host deals a job: the first layout seed from `seed` whose level passes the static
## extraction checks (ExtractCheck: loot and exit connected, exits clear, enough hands, clocks)
## and on which the solver wins (tune) under the job's modifiers. It keeps looking past
## `max_seeds` (up to DEAL_CAP seeds) rather than deal a job nobody proved. Returns the full
## seed to send, which every PC feeds to generate(). solve = false skips the solver (static
## checks only; tests, quick previews). last_deal_proven tells whether the answer was proven.
const DEAL_CAP := 64
static var last_deal_proven := true
static var prof = null      # (tests/playtest/deal_timing.gd: a Dictionary to fill; main thread only)
static func deal(t: int, crew: int, seed: int, solve := true, max_seeds := 8, mods := 0, districts := -1, twist := -1) -> int:
	var r := deal_ex(t, crew, seed, solve, max_seeds, mods, districts, twist)
	last_deal_proven = r[1]
	return r[0]


## Lowest decoded clocks of a tuned seed (see generate()).
const MIN_LOOP_S := 20
## Played loop = the solver-tuned loop x this, rounded up to 5 s (+40 %, 2026-12: loops felt
## too rushed). The police clock is not scaled: the alarm keeps its bite.
const LOOP_SCALE := 1.4
const MIN_POLICE_S := 2.0
static var _abort := false     # set when the game quits: running proofs give up at once


## Background proofs stop (the game is closing). Their answers are thrown away.
static func abort_deals() -> void:
	_abort = true


static func reset_abort() -> void:
	_abort = false


static func aborting() -> bool:
	return _abort


## deal() for worker threads: returns [full seed, proven] (no shared static state written).
## districts: bit mask of open districts (STYLE_ORDER); -1 = the crew's own (district_mask,
## read only). Seeds whose district is closed are skipped.
## twist: the heist twist rule (twists.gd, docs/LEVELGEN.md "Twists"): -1 none (the caller adds
## an unproven twist later, if any), TW_PICK a contract's (picked from each layout seed), or a
## fixed twist id (a mode's job: the Daily's is on the board ahead, so it is kept and only the
## layout changes). A twisted job is proved twisted too (fair_twist).
static func deal_ex(t: int, crew: int, seed: int, solve := true, max_seeds := 8, mods := 0, districts := -1, twist := -1) -> Array:
	var s := seed & SEED_MASK
	var first := s
	var mask := (district_mask if districts < 0 else districts) & 15
	if mask == 0:
		mask = 15
	for i in maxi(max_seeds, DEAL_CAP) * (2 if mask != 15 else 1):
		if _abort:
			return [first, false]
		if not district_open(style_of(t, s), mask):
			s = (s + 7919) & SEED_MASK      # (a district the crew hasn't opened yet)
			continue
		var u0 := Time.get_ticks_usec()
		var d := generate(t, s, crew)
		var u1 := Time.get_ticks_usec()
		var ok: bool = d.has("gen") and ExtractCheck.issues(d, crew, mods).is_empty()
		var u2 := Time.get_ticks_usec()
		if prof != null:
			prof["seeds"] = int(prof.get("seeds", 0)) + 1
			prof["gen_ms"] = int(prof.get("gen_ms", 0)) + (u1 - u0) / 1000
			prof["check_ms"] = int(prof.get("check_ms", 0)) + (u2 - u1) / 1000
			if not ok:
				prof["static_fail"] = int(prof.get("static_fail", 0)) + 1
		if ok:
			var tw := Twists.NONE if twist < 0 else (Twists.pick(t, s) if twist == TW_PICK else clampi(twist, 0, Twists.COUNT - 1))
			if not solve:
				return [s if tw == Twists.NONE else Twists.with_twist(s, tw), true]
			var full := tune(t, s, crew, {}, mods)
			if prof != null:
				prof["solve_ms"] = int(prof.get("solve_ms", 0)) + (Time.get_ticks_usec() - u2) / 1000
				if full < 0:
					prof["solve_fail"] = int(prof.get("solve_fail", 0)) + 1
			if full >= 0 and tw != Twists.NONE:
				full = fair_twist(t, crew, full, tw, mods, {}, twist == TW_PICK)
				if full < 0 or (Twists.dropped(full) and twist != TW_PICK):
					full = -1          # a mode's twist is promised: try the next layout instead
			if full >= 0:
				return [full, true]
		s = (s + 7919) & SEED_MASK
	if not _abort:
		push_warning("levelgen: no provable job from seed %d (tier %d, crew %d, mods %d)" % [first, t, crew, mods])
	return [first, false]


const TW_PICK := 8             # deal_ex twist rule: a contract's twist, picked from each layout seed


## The fairness gate for a heist twist (twists.gd). `full` is the proven plain job (its tuned
## clocks); the twist goes on top only if the bot also wins the TWISTED job (twist_proof), on
## the proof's strict clock, so the twist can't make a job harder than its clock allows:
##   1. the twist as dealt, on the plain job's clocks
##   2. else the twist at full strength with a clock bonus (loop + 20 %, police + 3 s, carried
##      in the tuned-clock bits): bots that plan round the guard pup lose time waiting for it
##   3. else a softened twist (a slower pup on a shorter beat, a safe that rolls a short way)
##      with the same clock bonus
##   4. else (a contract) the power cut instead, if that proves (a mode's twist is on its board:
##      deal_ex tries the next layout instead)
##   5. else no twist: the plain job, marked so nobody adds the twist again (Twists.dropped)
## Pure function of its arguments (the solver is deterministic): every host deals the same.
static func fair_twist(t: int, crew: int, full: int, tw: int, mods := 0, report := {}, contract := true) -> int:
	# A pup job always gets the clock bonus (a crew planning round its nose waits), so it skips
	# the strict-clock try: one solve fewer, and the deal is much quicker (the user's call)
	if tw != Twists.DOG:
		var f1 := Twists.with_twist(full, tw)
		var r1 := twist_proof(t, crew, f1, mods)
		report["first"] = r1.get("reason", "") if not r1.get("ok", false) else "ok"
		if r1.get("ok", false):
			report["result"] = "kept"
			return f1
	else:
		report["first"] = "skipped (pup: clock bonus first)"
	var tn := (Twists.strip(full) >> SEED_BITS) & TUNE_MASK
	var lq := tn & 63
	var pq := (tn >> 6) & 255
	lq = mini(63, lq + maxi(2, (lq + 4) / 5))
	pq = mini(255, pq + 6)
	var bonus := (full & SEED_MASK) | ((lq | (pq << 6)) << SEED_BITS)
	# the twist at full strength, with the clock bonus (a crew planning round the pup waits)
	var fb := Twists.with_twist(bonus, tw)
	var rb := twist_proof(t, crew, fb, mods)
	report["clock"] = rb.get("reason", "") if not rb.get("ok", false) else "ok"
	if rb.get("ok", false):
		report["result"] = "clock"
		return fb
	var f2 := Twists.with_twist(bonus, tw, true)
	var r2 := twist_proof(t, crew, f2, mods)
	report["soft"] = r2.get("reason", "") if not r2.get("ok", false) else "ok"
	if r2.get("ok", false):
		report["result"] = "soft"
		return f2
	if contract and tw != Twists.POWER:
		# a contract may swap it for the power cut (it only takes things away), if that proves
		var f3 := Twists.with_twist(full, Twists.POWER)
		var r3 := twist_proof(t, crew, f3, mods)
		report["power"] = r3.get("reason", "") if not r3.get("ok", false) else "ok"
		if r3.get("ok", false):
			report["result"] = "power"
			return f3
	report["result"] = "dropped"
	return Twists.drop(full)


## Solves the twisted job `full_tw` (with its twist bits) as the fairness gate does: the
## human-model bot on the proof's strict clock (the tuned loop before LOOP_SCALE; the twist's
## own ticks stay where the played level has them). The moving safe is proved already moved
## (at tick 0): the plain proof covers a crew that reaches it before it rolls (and it never
## rolls from under someone at it), this one a crew that comes later.
static func twist_proof(t: int, crew: int, full_tw: int, mods := 0) -> Dictionary:
	var d := generate(t, full_tw, crew)
	if not d.has("twist"):
		return {"ok": d.has("gen"), "reason": "no twist"}
	var p := d.duplicate(true)
	var tn := (Twists.strip(full_tw) >> SEED_BITS) & TUNE_MASK
	if tn != 0:
		p["loop_seconds"] = maxi((tn & 63) * 5, MIN_LOOP_S)
	if int(p["twist"].get("id", 0)) == Twists.MOVE:
		p["twist"]["at"] = 0
	var opts := {"human": true}
	if mods != 0:
		opts["mods"] = mods
	return LevelSolver.solve(p, crew, opts)


# ---------------------------------------------------------------- generator state

var tier := 0
var seed := 0
var crew := 1
var T: Dictionary
var _s := 1
var W := 0
var H := 0
var g: Array = []              # rows of single-character Strings
var wallish := {}              # mounted props and the wheel hub: block people like walls
var reserved := {}             # cells templates must leave alone (devices, routes, spawns)
var areas: Array = []
var legend := {}
var _legend_key := {}
var _pool_i := 0
var _next_ch := 1
var guards: Array = []
var cameras: Array = []
var devices: Array = []        # placed device instances (data for the solver)
var posts: Array = []          # cells a body must hold (protected from guard / camera sight)
var protect: Array = []        # more cells that must stay out of sight (spawns, consoles, wait spots)
var crossing_lines: Array = [] # guard routes (kept clear)
# layout
var K := 0
var dt := 1
var db := 1
var LW := 0
var col_w: Array = []
var xw: Array = []             # wall x of each column boundary (xw[0] = lobby | col 1)
var AW := 0
var SW := 0
var xs := 0                    # wall between the vault hall and the strongroom column
var yc0 := 0                   # top corridor row
var bands := {}                # band name -> [y0, y1]
var gate_b: Array = []         # boundaries with a gate (sorted)
var lobby: Dictionary
var ante: Dictionary
var strong: Dictionary
var office: Dictionary
var store: Dictionary
var dock: Dictionary = {}
var archive: Dictionary = {}
var spawn_cells: Array = []
var exit_cells: Array = []
var safe_cell := Vector2i.ZERO
var vault_door := Vector2i.ZERO
var style := "bank"
var intel_lines: Array = []
var decor := {}                # wall cell -> [prop kind, facing]: render-only furniture (Heist3D)


# ---------------------------------------------------------------- tiny deterministic RNG

func _rand() -> int:
	_s = (_s * 1103515245 + 12345) & 0x7fffffff
	return _s >> 7


func r(n: int) -> int:
	return _rand() % n if n > 0 else 0


func rr(a: Array) -> int:
	return int(a[0]) + r(int(a[1]) - int(a[0]) + 1)


func chance(p: float) -> bool:
	return r(1000) < int(p * 1000.0)


func pick(a: Array) -> Variant:
	return a[r(a.size())] if not a.is_empty() else null


func wpick(w: Dictionary) -> String:
	var total := 0
	for k in w:
		total += int(float(w[k]) * 100.0)
	var x := r(maxi(total, 1))
	for k in w:
		x -= int(float(w[k]) * 100.0)
		if x < 0:
			return str(k)
	return str(w.keys()[0])


func shuffle(a: Array) -> Array:
	var b := a.duplicate()
	for i in range(b.size() - 1, 0, -1):
		var j := r(i + 1)
		var t = b[i]
		b[i] = b[j]
		b[j] = t
	return b


# ---------------------------------------------------------------- grid helpers

func at(c: Vector2i) -> String:
	if c.x < 0 or c.y < 0 or c.x >= W or c.y >= H:
		return "#"
	return g[c.y][c.x]


func put(c: Vector2i, ch: String) -> void:
	g[c.y][c.x] = ch


func walk_ok(c: Vector2i) -> bool:
	var ch := at(c)
	return ch != "#" and ch != "~" and not wallish.has(c)


func is_floor(c: Vector2i) -> bool:
	return at(c) == "." and not wallish.has(c)


func carve(x0: int, y0: int, x1: int, y1: int) -> void:
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			g[y][x] = "."


func ch() -> int:
	_next_ch += 1
	return _next_ch - 1


## A legend character for this entry (the same entry always gets the same character).
func lg(info: Dictionary) -> String:
	var key := var_to_str(info)
	if _legend_key.has(key):
		return _legend_key[key]
	var c := POOL[_pool_i]
	_pool_i += 1
	legend[c] = info
	_legend_key[key] = c
	return c


func area(type: String, x0: int, y0: int, x1: int, y1: int, zone: int, extra := {}) -> Dictionary:
	var a := {"id": areas.size(), "type": type, "x0": x0, "y0": y0, "x1": x1, "y1": y1, "zone": zone,
		"posts": 0, "guard": false, "purpose": type, "sealed": false, "col": -1, "band": ""}
	for k in extra:
		a[k] = extra[k]
	areas.append(a)
	return a


func inside(a: Dictionary, c: Vector2i) -> bool:
	return c.x >= int(a["x0"]) and c.x <= int(a["x1"]) and c.y >= int(a["y0"]) and c.y <= int(a["y1"])


func center_of(a: Dictionary) -> Vector2i:
	return Vector2i((int(a["x0"]) + int(a["x1"])) / 2, (int(a["y0"]) + int(a["y1"])) / 2)


func cells_of(a: Dictionary, margin := 0) -> Array:
	var out: Array = []
	for y in range(int(a["y0"]) + margin, int(a["y1"]) - margin + 1):
		for x in range(int(a["x0"]) + margin, int(a["x1"]) - margin + 1):
			out.append(Vector2i(x, y))
	return out


## An opening (doorway) in the wall between two areas, on their shared edge, away from corners.
func open_between(a: Dictionary, b: Dictionary, width := 1, at_x := -1) -> Vector2i:
	# vertical neighbours (a above b or b above a)
	var lo := maxi(int(a["x0"]), int(b["x0"])) + 1
	var hi := mini(int(a["x1"]), int(b["x1"])) - 1
	if int(a["y1"]) + 2 == int(b["y0"]) or int(b["y1"]) + 2 == int(a["y0"]):
		var wy: int = int(a["y1"]) + 1 if int(a["y1"]) + 2 == int(b["y0"]) else int(b["y1"]) + 1
		if hi < lo:
			return Vector2i(-1, -1)
		var x := at_x if at_x >= lo and at_x <= hi else lo + r(hi - lo + 1)
		for k in width:
			if x + k <= hi + 1:
				put(Vector2i(x + k, wy), ".")
				reserved[Vector2i(x + k, wy - 1)] = true
				reserved[Vector2i(x + k, wy + 1)] = true
		return Vector2i(x, wy)
	var lo2 := maxi(int(a["y0"]), int(b["y0"])) + 1
	var hi2 := mini(int(a["y1"]), int(b["y1"])) - 1
	if int(a["x1"]) + 2 == int(b["x0"]) or int(b["x1"]) + 2 == int(a["x0"]):
		var wx: int = int(a["x1"]) + 1 if int(a["x1"]) + 2 == int(b["x0"]) else int(b["x1"]) + 1
		if hi2 < lo2:
			return Vector2i(-1, -1)
		var y := lo2 + r(hi2 - lo2 + 1)
		for k in width:
			if y + k <= hi2 + 1:
				put(Vector2i(wx, y + k), ".")
				reserved[Vector2i(wx - 1, y + k)] = true
				reserved[Vector2i(wx + 1, y + k)] = true
		return Vector2i(wx, y)
	return Vector2i(-1, -1)


## A wall cell on the area's edge where a wall-mounted prop fits: a straight wall line on
## both sides, floor in front, nothing reserved there. Returns [cell, front] or [].
func wall_spot(a: Dictionary, avoid: Array = []) -> Array:
	var cands: Array = []
	for x in range(int(a["x0"]) + 1, int(a["x1"])):
		cands.append([Vector2i(x, int(a["y0"]) - 1), Vector2i(0, 1)])
		cands.append([Vector2i(x, int(a["y1"]) + 1), Vector2i(0, -1)])
	for y in range(int(a["y0"]) + 1, int(a["y1"])):
		cands.append([Vector2i(int(a["x0"]) - 1, y), Vector2i(1, 0)])
		cands.append([Vector2i(int(a["x1"]) + 1, y), Vector2i(-1, 0)])
	for cnd in shuffle(cands):
		var c: Vector2i = cnd[0]
		var d: Vector2i = cnd[1]
		var side := Vector2i(d.y, d.x)
		if at(c) != "#" or wallish.has(c) or at(c + side) != "#" or at(c - side) != "#":
			continue
		if wallish.has(c + side) or wallish.has(c - side):
			continue
		if not is_floor(c + d) or reserved.has(c + d) or at(c - d) == ".":
			continue
		var bad := false
		for o in avoid:
			if Vector2(o).distance_to(Vector2(c)) < 2.5:
				bad = true
		if bad:
			continue
		return [c, c + d]
	return []


## A free interior floor cell of an area (not reserved, `margin` tiles from its walls).
func free_cell(a: Dictionary, margin := 1, avoid: Array = [], min_d := 2.0) -> Vector2i:
	for c in shuffle(cells_of(a, margin)):
		if not is_floor(c) or reserved.has(c):
			continue
		var ok := true
		for o in avoid:
			if Vector2(o).distance_to(Vector2(c)) < min_d:
				ok = false
		if ok:
			return c
	return Vector2i(-1, -1)


# ---------------------------------------------------------------- the build

func _build(t: int, sd: int, n: int, attempt: int) -> Dictionary:
	tier = t
	seed = sd
	crew = n
	T = TIERS[t]
	_s = Level.h3(sd, "levelgen:%d:%d" % [t, n], attempt) | 1
	style = STYLE_ORDER[Level.h3(sd, "style", t) % STYLE_ORDER.size()]
	_layout()
	if not _place_devices():
		fail = "devices"
		return {}
	_place_threats()
	_place_extras()
	_place_loot()
	_decorate()
	var d := _emit()
	if not _static_ok(d):
		return {}
	return d


func _layout() -> void:
	K = rr(T["cols"])
	var dp: Array = pick(T["depth"])
	dt = int(dp[0])
	db = int(dp[1])
	LW = rr(T["lobby_w"])
	col_w = []
	for j in K:
		# mostly ordinary columns, now and then a narrow one (closets) or a wide one (halls)
		var roll := r(10)
		col_w.append(5 + r(2) if roll < 2 else (12 + r(2) if roll < 4 else rr(T["col_w"])))
	AW = rr(T["ante_w"])
	SW = rr(T["strong_w"])
	var hf_t := rr(T["front_h"])
	var hf_b := rr(T["front_h"])
	var hb_t := rr(T["back_h"])
	var hb_b := rr(T["back_h"])
	# rows
	var y := 1
	if dt == 2:
		bands["back_t"] = [y, y + hb_t - 1]
		y += hb_t + 1
	bands["front_t"] = [y, y + hf_t - 1]
	y += hf_t + 1
	yc0 = y
	bands["corr"] = [y, y + CH - 1]
	y += CH + 1
	bands["front_b"] = [y, y + hf_b - 1]
	y += hf_b + 1
	if db == 2:
		bands["back_b"] = [y, y + hb_b - 1]
		y += hb_b + 1
	H = y
	# columns
	xw = [LW + 1]
	for j in K:
		xw.append(int(xw[j]) + int(col_w[j]) + 1)
	xs = int(xw[K]) + AW + 1
	W = xs + SW + 2
	g = []
	for yy in H:
		var row: Array = []
		row.resize(W)
		row.fill("#")
		g.append(row)
	# zones: gates on boundaries 1..K (boundary b sits between column b and b + 1; K = the vault hall)
	var bs: Array = range(1, K + 1)
	gate_b = shuffle(bs).slice(0, int(T["gates"]) - 1)
	gate_b.sort()
	var zone_of_col := [0]
	for j in range(1, K + 1):
		zone_of_col.append(_zone_at_boundary(j - 1))
	var z_ante := gate_b.size()
	var ft: Array = bands["front_t"]
	var fb: Array = bands["front_b"]
	# lobby hall: front bands + corridor, one big room
	carve(1, ft[0], LW, fb[1])
	lobby = area("lobby", 1, ft[0], LW, fb[1], 0, {"col": 0})
	# corridor spine (segments per column)
	var segs: Array = []
	for j in range(1, K + 1):
		var x0: int = int(xw[j - 1]) + 1
		var x1: int = int(xw[j]) - 1
		carve(x0, yc0, x1, yc0 + CH - 1)
		segs.append(area("corridor", x0, yc0, x1, yc0 + CH - 1, zone_of_col[j], {"col": j}))
	# vault hall (antechamber) + strongroom column
	var A0: int = int(xw[K]) + 1
	var A1: int = A0 + AW - 1
	carve(A0, ft[0], A1, fb[1])
	ante = area("ante", A0, ft[0], A1, fb[1], z_ante, {"col": K + 1})
	var S0 := xs + 1
	var S1 := xs + SW
	carve(S0, yc0 - 2, S1, yc0 + 4)
	strong = area("strong", S0, yc0 - 2, S1, yc0 + 4, z_ante + 1, {"col": K + 2})
	carve(S0, ft[0], S1, yc0 - 4)
	office = area("office", S0, ft[0], S1, yc0 - 4, z_ante, {"col": K + 2, "purpose": "security"})
	carve(S0, yc0 + 6, S1, fb[1])
	store = area("store", S0, yc0 + 6, S1, fb[1], z_ante, {"col": K + 2, "purpose": "store"})
	# boundaries along the spine: open unless gated
	for b in range(0, K + 1):
		if b in gate_b:
			continue
		var x: int = xw[b]
		for k in CH:
			put(Vector2i(x, yc0 + k), ".")
	# front rooms per column: one room, two rooms of different sizes, or a room with a
	# narrow service passage beside it running from the spine to the back band
	var fronts := {"front_t": [], "front_b": []}
	var back_of := {"front_t": "back_t", "front_b": "back_b"}
	var vary: float = [0.3, 0.4, 0.45, 0.5][tier]
	var passages: Array = []
	for j in range(1, K + 1):
		var x0: int = int(xw[j - 1]) + 1
		var x1: int = int(xw[j]) - 1
		var w := x1 - x0 + 1
		for band in ["front_t", "front_b"]:
			var by: Array = bands[band]
			var shape := "whole"
			if w >= 9 and chance(vary):
				shape = "passage" if bands.has(back_of[band]) and chance(0.4) else "split"
			if shape == "split":
				var wa := 3 + r(w - 6)
				if chance(0.5):
					wa = w - 1 - wa       # (the small room on either side)
				for part in [[x0, x0 + wa - 1], [x0 + wa + 1, x1]]:
					carve(int(part[0]), by[0], int(part[1]), by[1])
					var a := area("room", int(part[0]), by[0], int(part[1]), by[1], zone_of_col[j], {"col": j, "band": band, "split": true})
					fronts[band].append(a)
					open_between(a, segs[j - 1])
			elif shape == "passage":
				# the passage hugs the column's west wall: (x0, band rows), a wall, then the room
				carve(x0 + 2, by[0], x1, by[1])
				var a := area("room", x0 + 2, by[0], x1, by[1], zone_of_col[j], {"col": j, "band": band, "back_x0": x0, "nomerge": true})
				fronts[band].append(a)
				open_between(a, segs[j - 1])
				carve(x0, by[0], x0, by[1])
				var pa := area("passage", x0, by[0], x0, by[1], zone_of_col[j], {"col": j, "band": band})
				var to_spine := Vector2i(x0, by[1] + 1) if band == "front_t" else Vector2i(x0, by[0] - 1)
				put(to_spine, ".")
				passages.append({"area": pa, "band": band, "link": Vector2i(x0, by[0] - 1) if band == "front_t" else Vector2i(x0, by[1] + 1)})
				for c in cells_of(pa):
					reserved[c] = true
			else:
				carve(x0, by[0], x1, by[1])
				var a := area("room", x0, by[0], x1, by[1], zone_of_col[j], {"col": j, "band": band})
				fronts[band].append(a)
				open_between(a, segs[j - 1])
	# merge neighbouring same-zone front rooms into halls now and then
	for band in ["front_t", "front_b"]:
		var row: Array = fronts[band]
		for j in range(0, row.size() - 1):
			var a: Dictionary = row[j]
			var b: Dictionary = row[j + 1]
			if a.get("merged", false) or b.get("merged", false) or int(a["zone"]) != int(b["zone"]):
				continue
			if a.get("nomerge", false) or b.get("nomerge", false) or int(b["x0"]) != int(a["x1"]) + 2:
				continue
			if chance(0.3):
				var by: Array = bands[band]
				var wx: int = int(a["x1"]) + 1
				carve(wx, by[0], wx, by[1])
				a["x1"] = b["x1"]
				b["merged"] = true
				a["wide"] = true
	for band in ["front_t", "front_b"]:
		fronts[band] = (fronts[band] as Array).filter(func(a): return not a.get("merged", false))
	areas = areas.filter(func(a): return not a.get("merged", false))
	# shortcuts between same-zone neighbours in a band
	for band in ["front_t", "front_b"]:
		var row: Array = fronts[band]
		for j in range(0, row.size() - 1):
			if int(row[j]["zone"]) == int(row[j + 1]["zone"]) and int(row[j + 1]["x0"]) == int(row[j]["x1"]) + 2 and chance(0.35):
				open_between(row[j], row[j + 1])
	# back rooms
	var backs: Array = []
	for pair in [["back_t", "front_t"], ["back_b", "front_b"]]:
		if not bands.has(pair[0]):
			continue
		var by: Array = bands[pair[0]]
		# behind the lobby: cloak room / staff room, opens into the hall
		carve(1, by[0], LW, by[1])
		var lb := area("room", 1, by[0], LW, by[1], 0, {"col": 0, "band": pair[0], "back": true})
		open_between(lb, lobby)
		for a in fronts[pair[1]]:
			var bx0 := int(a.get("back_x0", a["x0"]))
			carve(bx0, by[0], int(a["x1"]), by[1])
			var bk := area("room", bx0, by[0], int(a["x1"]), by[1], int(a["zone"]),
				{"col": a["col"], "band": pair[0], "back": true, "front": a["id"]})
			if a.has("back_x0"):
				bk["multi"] = true          # (a second way in: the service passage)
			else:
				_shift_separator(bk, a, pair[0] == "back_t")
			open_between(bk, a)
			backs.append([bk, a, pair[0]])
		# behind the vault wing
		carve(A0, by[0], S1, by[1])
		if pair[0] == "back_t":
			archive = area("room", A0, by[0], S1, by[1], z_ante, {"col": K + 1, "band": "back_t", "back": true, "purpose": "archive"})
			open_between(archive, ante)
		else:
			dock = area("room", A0, by[0], S1, by[1], z_ante, {"col": K + 1, "band": "back_b", "back": true, "purpose": "dock"})
	for ps in passages:
		put(ps["link"], ".")
	# an atrium: a front room and the back room behind it become one tall hall
	var n_atria := 0
	for bkp in shuffle(backs):
		if n_atria >= [0, 1, 1, 2][tier] or not chance(0.6):
			continue
		var bk: Dictionary = bkp[0]
		var a: Dictionary = bkp[1]
		if bk.get("multi", false) or a.get("split", false) or int(a["x1"]) - int(a["x0"]) < 6 or int(a["col"]) == 0:
			continue
		var top: bool = bkp[2] == "back_t"
		var wy: int = int(bk["y1"]) + 1 if top else int(bk["y0"]) - 1
		carve(int(a["x0"]), wy, int(a["x1"]), wy)
		if top:
			a["y0"] = bk["y0"]
		else:
			a["y1"] = bk["y1"]
		bk["merged"] = true
		a["atrium"] = true
		a["purpose"] = "atrium"
		n_atria += 1
	areas = areas.filter(func(a): return not a.get("merged", false))
	# the vault wing's own doorways
	open_between(office, ante)
	open_between(store, ante)
	vault_door = Vector2i(xs, yc0 + 1)
	put(vault_door, ".")          # becomes the vault door (set by the vault device)
	reserved[vault_door + Vector2i(-1, 0)] = true
	reserved[vault_door + Vector2i(1, 0)] = true
	_ragged_edges()
	_notch_rooms()
	# purposes for side rooms (by style)
	var kinds: Array = STYLES[style]["rooms"]
	for a in areas:
		if a["type"] == "room" and a["purpose"] == "room":
			a["purpose"] = pick(kinds)
	# spawns + exit in the lobby
	var my := yc0 + 1
	exit_cells = [Vector2i(1, my - 1), Vector2i(1, my), Vector2i(1, my + 1)]
	for c in exit_cells:
		put(c, "X")
		reserved[c] = true
		reserved[c + Vector2i(1, 0)] = true
	spawn_cells = [Vector2i(3, my - 1), Vector2i(5, my - 1), Vector2i(3, my + 1), Vector2i(5, my + 1)]
	for i in 4:
		put(spawn_cells[i], str(i + 1))
		reserved[spawn_cells[i]] = true
		protect.append(spawn_cells[i])
	# keep the spine's middle row clear for walking
	for x in range(1, A1 + 1):
		reserved[Vector2i(x, yc0 + 1)] = true


## Moves the wall between a back room and its front room up or down a row (each keeps 4+
## rows), so neighbouring columns don't line up like a grid.
func _shift_separator(bk: Dictionary, a: Dictionary, top: bool) -> void:
	var s := r(3) - 1
	if s == 0:
		return
	var x0 := int(a["x0"])
	var x1 := int(a["x1"])
	# top: back room above (its y1), wall, front room (its y0). s = +1 moves the wall down.
	if not top:
		s = -s
	var hb := int(bk["y1"]) - int(bk["y0"]) + 1
	var hf := int(a["y1"]) - int(a["y0"]) + 1
	if top:
		if (s > 0 and hf <= 4) or (s < 0 and hb <= 4):
			return
		var wy := int(bk["y1"]) + 1
		if s > 0:
			carve(x0, wy, x1, wy)
			for x in range(x0, x1 + 1):
				put(Vector2i(x, wy + 1), "#")
			bk["y1"] = wy
			a["y0"] = wy + 2
		else:
			carve(x0, wy, x1, wy)
			for x in range(x0, x1 + 1):
				put(Vector2i(x, wy - 1), "#")
			bk["y1"] = wy - 2
			a["y0"] = wy
	else:
		# back room below: front y1, wall, back y0. s = +1 moves the wall up.
		if (s > 0 and hf <= 4) or (s < 0 and hb <= 4):
			return
		var wy := int(bk["y0"]) - 1
		if s > 0:
			carve(x0, wy, x1, wy)
			for x in range(x0, x1 + 1):
				put(Vector2i(x, wy - 1), "#")
			bk["y0"] = wy
			a["y1"] = wy - 2
		else:
			carve(x0, wy, x1, wy)
			for x in range(x0, x1 + 1):
				put(Vector2i(x, wy + 1), "#")
			bk["y0"] = wy + 2
			a["y1"] = wy


## The building's outline: rooms on its outer edge lose a row or two on the outside now and
## then, so the floor plan isn't one clean rectangle of equal rooms.
func _ragged_edges() -> void:
	var top_band := "back_t" if bands.has("back_t") else "front_t"
	var bot_band := "back_b" if bands.has("back_b") else "front_b"
	for a in areas:
		if a["type"] != "room" or int(a["col"]) <= 0 or int(a["col"]) > K or a.get("atrium", false):
			continue
		var band := str(a.get("band", ""))
		if band != top_band and band != bot_band:
			continue
		var s := r(3)
		var h := int(a["y1"]) - int(a["y0"]) + 1
		if s == 0 or h - s < 4:
			continue
		var top: bool = band == top_band
		var rows: Array = range(int(a["y0"]), int(a["y0"]) + s) if top else range(int(a["y1"]) - s + 1, int(a["y1"]) + 1)
		var ok := true
		for y in rows:
			for x in range(int(a["x0"]) - 1, int(a["x1"]) + 2):
				if reserved.has(Vector2i(x, y)) or (x >= int(a["x0"]) and x <= int(a["x1"]) and at(Vector2i(x, y)) != "."):
					ok = false
			# no doorway in the side walls along the rows we fill
			for x in [int(a["x0"]) - 1, int(a["x1"]) + 1]:
				if at(Vector2i(x, y)) != "#":
					ok = false
		if not ok:
			continue
		for y in rows:
			for x in range(int(a["x0"]), int(a["x1"]) + 1):
				put(Vector2i(x, y), "#")
		if top:
			a["y0"] = int(a["y0"]) + s
		else:
			a["y1"] = int(a["y1"]) - s


## L-shaped rooms: a corner block of some rooms becomes solid (a stair core, a riser, a
## lift shaft), away from every doorway. Undone if the room would fall apart.
func _notch_rooms() -> void:
	var p: float = [0.2, 0.3, 0.35, 0.4][tier]
	for a in areas:
		if a["type"] != "room" or int(a["col"]) <= 0 or int(a["col"]) > K or a.get("atrium", false):
			continue
		var w := int(a["x1"]) - int(a["x0"]) + 1
		var h := int(a["y1"]) - int(a["y0"]) + 1
		if w < 7 or h < 5 or not chance(p):
			continue
		var nw := 2 + r(mini(3, w / 2 - 2))
		var nh := 2 + r(maxi(1, mini(2, h / 2 - 1)))
		var right := r(2) == 1
		var bottom := r(2) == 1
		var cx0: int = int(a["x1"]) - nw + 1 if right else int(a["x0"])
		var cy0: int = int(a["y1"]) - nh + 1 if bottom else int(a["y0"])
		var cells: Array = []
		var ok := true
		for y in range(cy0, cy0 + nh):
			for x in range(cx0, cx0 + nw):
				var c := Vector2i(x, y)
				if at(c) != "." or reserved.has(c):
					ok = false
				cells.append(c)
		# the walls around that corner: no doorway in them
		var wx: int = int(a["x1"]) + 1 if right else int(a["x0"]) - 1
		var wy: int = int(a["y1"]) + 1 if bottom else int(a["y0"]) - 1
		for y in range(cy0 - 1, cy0 + nh + 1):
			if at(Vector2i(wx, y)) != "#":
				ok = false
		for x in range(cx0 - 1, cx0 + nw + 1):
			if at(Vector2i(x, wy)) != "#":
				ok = false
		if not ok:
			continue
		for c in cells:
			put(c, "#")
		if not _room_connected(a):
			for c in cells:
				put(c, ".")
			continue
		a["notch"] = [cx0, cy0, nw, nh]


func _zone_at_boundary(b: int) -> int:
	var z := 0
	for gb in gate_b:
		if int(gb) <= b:
			z += 1
	return z


## Rooms where a body can hold something for the gate at zone `zone_before` (its own zone or
## the one before): side rooms, never guard rooms, the lobby hall or the spine.
## The tier's pick weights for a role, plus registered device kinds (docs/LEVELGEN.md) that
## are dealt from this tier on ("odds": their pick weight, default 0.8).
func _offer(role: String, base: Dictionary) -> Dictionary:
	var w := base.duplicate()
	var reg := registry()
	var keys: Array = reg.keys()
	keys.sort()
	for k in keys:
		var sp: Dictionary = reg[k]
		if w.has(k) or str(sp.get("role", "")) != role or int(sp.get("min_tier", 0)) > tier:
			continue
		if not _extra.has(k) and not sp.has("odds"):
			continue          # built-in kinds without "odds" come from the tier table only
		var o := _odds(sp)
		if o > 0.0:
			w[k] = o
	return w


## A registry kind's pick weight at this tier: "odds" is a number or a per-tier list.
func _odds(sp: Dictionary) -> float:
	var o = sp.get("odds", 0.8)
	if o is Array:
		return float(o[clampi(tier, 0, (o as Array).size() - 1)]) if not (o as Array).is_empty() else 0.0
	return float(o)

## Registry kinds dealt now and then on top of the plan ("chance" per job from "min_tier" on,
## never next to a kind in "excl"): the strongroom floor scale, the mail chute.
func _place_extras() -> void:
	var reg := registry()
	var keys: Array = reg.keys()
	keys.sort()
	for k in keys:
		var sp: Dictionary = reg[k]
		if not sp.has("chance") or int(sp.get("min_tier", 99)) > tier:
			continue
		var forced: bool = tier >= 1 and str(DISTRICTS.get(style, {}).get("sig", "")) == k
		if not chance(1.0 if forced else float(sp["chance"])):
			continue
		var clash := false
		for dv in devices:
			if str(dv["kind"]) in sp.get("excl", []):
				clash = true
		if clash:
			continue
		var inst = call_hook(sp["place"], self, [{"spec": sp}])
		if inst is Dictionary and not (inst as Dictionary).is_empty():
			inst["kind"] = k
			inst["zone"] = gate_b.size()
			devices.append(inst)
			_intel(sp)


func post_rooms(zone_before: int) -> Array:
	var out: Array = []
	for a in areas:
		if a["type"] != "room" or a.get("sealed", false) or a.get("guard", false) or int(a["posts"]) >= 2:
			continue
		if a == dock:
			continue
		var z := int(a["zone"])
		if z <= zone_before and z >= zone_before - 1:
			out.append(a)
	if out.is_empty():
		for a in areas:
			if a["type"] == "room" and not a.get("sealed", false) and not a.get("guard", false) and int(a["zone"]) <= zone_before \
					and int(a["posts"]) < 3 and a != dock:
				out.append(a)
	return shuffle(out)


# ---------------------------------------------------------------- devices (gates + vault)

## Chooses gate kinds so the sustained hands add up to the tier's target for this crew,
## then places each through its registry hook.
func _place_devices() -> bool:
	var reg := registry()
	var S := crew * (int(T["loops"]) - 1) if crew >= 2 else int(T["solo_loops"]) - 1
	var vk := wpick(_offer("vault", T["vaults"]))
	var kinds: Array = []
	for i in gate_b.size():
		kinds.append(wpick(_offer("gate", T["kinds"])))
	var talk := chance(float(T["talk"])) and tier >= int(reg["talk_guard"]["min_tier"])
	# vents need a back room in a zone at or before the gate
	for i in kinds.size():
		if kinds[i] in ["vent_lever", "ledge_lever"] and _back_rooms_before(i).is_empty():
			kinds[i] = "plate_door"
		# a breaker's fuse banks need a wide stretch of spine wall on both sides of the gate
		var b: int = gate_b[i]
		var wl: int = int(col_w[b - 1])
		var wr: int = int(col_w[b]) if b < K else AW
		if kinds[i] == "breaker_laser" and mini(wl, wr) < (3 if tier < 3 else 4) + 5:
			kinds[i] = "laser_plate"
	# Casing's lesson deck: at least one gate is a device training taught (not a plate)
	var lesson: Array = T.get("lesson", [])
	if not lesson.is_empty() and not kinds.any(func(k): return k in lesson):
		kinds[r(kinds.size())] = lesson[r(lesson.size())]
	# echo-work mix (design pass 2): at most half the gates are "stand on it" kinds; the rest
	# become moving or timed echo work (shuttle switches, relays, twin scanners)
	var standy := ["plate_door", "laser_plate", "deadman_door"]
	var movers: Array = ["shuttle_door", "relay_door"] + (["twin_scanner"] if tier >= 1 else [])
	var ns: int = kinds.filter(func(k): return k in standy).size()
	var cap := int(ceil(kinds.size() / 2.0))
	for i in kinds.size():
		if ns <= cap:
			break
		if kinds[i] in standy:
			kinds[i] = movers[r(movers.size())]
			ns -= 1
	# the district's signature vault (Pro and up)
	var sig := str(DISTRICTS.get(style, {}).get("sig", ""))
	if tier >= 1 and str(reg.get(sig, {}).get("role", "")) == "vault":
		vk = sig
	var need_wheel: int = maxi(2, crew)
	var fixed := 0
	var hands_of := func(k: String) -> int:
		var hv = reg[k]["hands"]
		if hv is int:
			return hv
		if str(hv) == "crew":
			return need_wheel - 1
		if str(hv) == "rings":       # cryptex vault: a body per ring (devices_gen.gd)
			return 3 if tier >= 3 and not archive.is_empty() else 2
		return 0
	var all_kinds: Array = kinds + [vk]
	var vars := 0
	for k in all_kinds:
		fixed += hands_of.call(k)
		if str(reg[k]["hands"]) == "var":
			vars += 1
	if talk:
		fixed += 1
	# too many fixed hands: swap the dearest kinds for keypads (0 hands), drop the talk
	var guard_n := 0
	while fixed + vars > S and guard_n < 20:
		guard_n += 1
		if talk:
			talk = false
			fixed -= 1
			continue
		var best := -1
		for i in kinds.size():
			if hands_of.call(kinds[i]) > 0 and (best < 0 or hands_of.call(kinds[i]) > hands_of.call(kinds[best])):
				best = i
		if best >= 0:
			var hb: int = hands_of.call(kinds[best])
			if crew == 2 and hb > 1:
				# duos: a timed one-body device that still needs an echo, not a keypad (design pass 2)
				fixed -= hb - 1
				kinds[best] = "shuttle_door"
				continue
			fixed -= hb
			kinds[best] = "keypad_door" if tier >= 1 else "plate_door"
			if kinds[best] == "plate_door":
				vars += 1
			continue
		var vi := kinds.find("plate_door")
		if vi < 0:
			vi = kinds.find("laser_plate")
		if vi >= 0 and tier >= 1:
			kinds[vi] = "keypad_door"
			vars -= 1
			continue
		if vk == "wheel_vault" and need_wheel - 1 > 0:
			vk = "dualkey_vault"
			fixed -= need_wheel - 1
			continue
		break
	all_kinds = kinds + [vk]
	vars = 0
	for k in all_kinds:
		if str(reg[k]["hands"]) == "var":
			vars += 1
	var rest := S - fixed
	if vars == 0 and rest > 0:
		var ki := kinds.find("keypad_door")
		if ki < 0:
			ki = 0
		kinds[ki] = "plate_door"
		vars = 1
		all_kinds = kinds + [vk]
	if rest < vars:
		return false
	# share the rest out over the variable gates (1-4 plates each)
	var var_idx: Array = []
	for i in all_kinds.size():
		if str(reg[all_kinds[i]]["hands"]) == "var":
			var_idx.append(i)
	var plates := {}
	for i in var_idx:
		plates[i] = 1
	var left := rest - var_idx.size()
	var k2 := 0
	while left > 0 and not var_idx.is_empty():
		var i: int = var_idx[k2 % var_idx.size()]
		if int(plates[i]) < 4:
			plates[i] = int(plates[i]) + 1
			left -= 1
		k2 += 1
		if k2 > 64:
			return false
	# place the corridor gates in order, then the vault, then the talk guard
	for i in kinds.size():
		var b: int = gate_b[i]
		var z_before := _zone_at_boundary(b) - 1
		var ctx := {"index": i, "boundary": b, "x": xw[b], "zone_before": z_before, "hands": int(plates.get(i, 0)),
			"spec": reg[kinds[i]]}
		var inst = call_hook(reg[kinds[i]]["place"], self, [ctx])
		if not (inst is Dictionary) or (inst as Dictionary).is_empty():
			fail_kind = kinds[i]
			return false
		inst["kind"] = kinds[i]
		inst["zone"] = z_before
		devices.append(inst)
		_intel(reg[kinds[i]])
	if talk:
		var tinst = call_hook(reg["talk_guard"]["place"], self, [{"spec": reg["talk_guard"]}])
		if tinst is Dictionary and not (tinst as Dictionary).is_empty():
			tinst["kind"] = "talk_guard"
			tinst["zone"] = gate_b.size()
			devices.append(tinst)
			_intel(reg["talk_guard"])
		else:
			return false
	var vctx := {"index": kinds.size(), "zone_before": gate_b.size(), "hands": int(plates.get(kinds.size(), 0)),
		"need": need_wheel, "spec": reg[vk]}
	var vinst = call_hook(reg[vk]["place"], self, [vctx])
	if not (vinst is Dictionary) or (vinst as Dictionary).is_empty():
		fail_kind = vk
		return false
	vinst["kind"] = vk
	vinst["zone"] = gate_b.size()
	devices.insert(kinds.size(), vinst)
	_intel(reg[vk])
	return true


func _intel(spec: Dictionary) -> void:
	var s := str(spec.get("intel", ""))
	if s != "" and not intel_lines.has(s):
		intel_lines.append(s)


func _back_rooms_before(gi: int) -> Array:
	var z := _zone_at_boundary(gate_b[gi]) - 1
	return areas.filter(func(a): return a["type"] == "room" and a.get("back", false) and int(a["zone"]) <= z \
		and int(a["zone"]) >= 0 and not a.get("sealed", false) and int(a["posts"]) == 0 and a["col"] != 0 \
		and a != dock and a != archive and not a.get("multi", false))


## Gate wall cells across the spine at x: [top, middle, bottom].
func gate_cells(x: int) -> Array:
	return [Vector2i(x, yc0), Vector2i(x, yc0 + 1), Vector2i(x, yc0 + 2)]


## Plates for a gate: `n` cells in post rooms before it. Returns [cells, channels].
func make_plates(n: int, zone_before: int, kind := "plate") -> Array:
	var cells: Array = []
	var chs: Array = []
	for i in n:
		var placed := false
		for a in post_rooms(zone_before):
			var c := free_cell(a, 1, cells + posts, 3.0)
			if c.x < 0:
				continue
			var c_ := ch()
			var info := {"type": kind, "ch": c_}
			if kind == "deadman":
				info["grace"] = 0.3
			put(c, lg(info))
			reserved[c] = true
			cells.append(c)
			chs.append(c_)
			posts.append(c)
			a["posts"] = int(a["posts"]) + 1
			placed = true
			break
		if not placed:
			return [[], []]
	return [cells, chs]


func place_plate_door(ctx: Dictionary) -> Dictionary:
	var pl := make_plates(maxi(1, int(ctx["hands"])), int(ctx["zone_before"]))
	if (pl[0] as Array).is_empty():
		return {}
	var gc := gate_cells(int(ctx["x"]))
	put(gc[1], lg({"type": "door", "ch": pl[1]}))
	return {"door": gc[1], "posts": pl[0], "chs": pl[1]}


func place_laser_plate(ctx: Dictionary) -> Dictionary:
	var pl := make_plates(maxi(1, int(ctx["hands"])), int(ctx["zone_before"]))
	if (pl[0] as Array).is_empty():
		return {}
	var gc := gate_cells(int(ctx["x"]))
	var c := lg({"type": "laser", "ch": pl[1], "grid": true})
	for cell in gc:
		put(cell, c)
	return {"lasers": gc, "posts": pl[0], "chs": pl[1]}


func place_deadman_door(ctx: Dictionary) -> Dictionary:
	var pl := make_plates(1, int(ctx["zone_before"]), "deadman")
	if (pl[0] as Array).is_empty():
		return {}
	var gc := gate_cells(int(ctx["x"]))
	put(gc[1], lg({"type": "door", "ch": pl[1]}))
	return {"door": gc[1], "posts": pl[0], "chs": pl[1], "deadman": true}


func place_keypad_door(ctx: Dictionary) -> Dictionary:
	var x := int(ctx["x"])
	var gc := gate_cells(x)
	var zb := int(ctx["zone_before"])
	# the keypad sits in the spine's top wall just before the gate (or the bottom wall)
	var spots := [[Vector2i(x - 1, yc0 - 1), Vector2i(x - 1, yc0)], [Vector2i(x - 1, yc0 + CH), Vector2i(x - 1, yc0 + CH - 1)]]
	var spot: Array = []
	for s in spots:
		var c: Vector2i = s[0]
		if at(c) == "#" and at(c + Vector2i(-1, 0)) == "#" and at(c + Vector2i(1, 0)) == "#" and not wallish.has(c):
			spot = s
			break
	if spot.is_empty():
		return {}
	var code := "door%d" % int(ctx["index"])
	var c_ := ch()
	put(spot[0], lg({"type": "keypad", "code": code, "ch": c_, "len": 4, "strikes": 2}))
	wallish[spot[0]] = true
	reserved[spot[1]] = true
	protect.append(spot[1])
	put(gc[1], lg({"type": "door", "ch": c_, "latch": true}))
	# half the code on a screen, half on a sticky note, in two different rooms before the gate
	var rooms: Array = areas.filter(func(a): return a["type"] == "room" and int(a["zone"]) <= zb and not a.get("sealed", false))
	rooms = shuffle(rooms)
	var used: Array = []
	for info in [{"type": "monitor", "code": code, "digits": [0, 1]}, {"type": "note", "code": code, "digits": [2, 3]}]:
		var ok := false
		for a in rooms:
			if used.has(a["id"]):
				continue
			var ws := wall_spot(a)
			if ws.is_empty():
				continue
			put(ws[0], lg(info))
			wallish[ws[0]] = true
			reserved[ws[1]] = true
			used.append(a["id"])
			ok = true
			break
		if not ok:
			return {}
	return {"door": gc[1], "keypad": spot[0], "front": spot[1], "ch": c_, "code": code}


## Relay chain (docs/DEVICES.md 3): switches in rooms before the gate, pressed in order,
## each within `gap` s of the last; the chain latches the gate door. Far apart, so a body
## per switch (an echo for the early ones). More switches and a shorter gap at higher tiers.
func place_relay_door(ctx: Dictionary) -> Dictionary:
	var zb := int(ctx["zone_before"])
	var n := clampi(maxi(2, int(ctx["hands"])), 2, 3 if tier >= 2 else 2)
	var gap: float = [2.0, 1.8, 1.5, 1.3][tier]
	var rooms: Array = shuffle(areas.filter(func(a): return a["type"] == "room" and int(a["zone"]) <= zb and not a.get("sealed", false) \
		and not a.get("guard", false)))
	var spots: Array = []
	for a in rooms:
		if spots.size() >= n:
			break
		var far := true
		for sp in spots:
			if Vector2(sp[1]).distance_to(Vector2(a["x0"], a["y0"])) < 7.0:
				far = false
		if not far:
			continue
		var ws := wall_spot(a)
		if ws.is_empty():
			continue
		var ok := true
		for sp in spots:
			if Vector2(sp[1]).distance_to(Vector2(ws[1])) < 8.0:
				ok = false
		if ok:
			spots.append(ws)
			wallish[ws[0]] = true
			reserved[ws[1]] = true
	if spots.size() < n:
		return {}
	var c_ := ch()
	var cells: Array = []
	var fronts: Array = []
	for i in n:
		put(spots[i][0], lg({"type": "relay", "ch": c_, "order": i + 1, "gap": gap, "seconds": 0.0}))
		cells.append(spots[i][0])
		fronts.append(spots[i][1])
		protect.append(spots[i][1])
	put(gate_cells(int(ctx["x"]))[1], lg({"type": "door", "ch": c_}))
	return {"door": gate_cells(int(ctx["x"]))[1], "cells": cells, "fronts": fronts, "ch": c_, "gap": gap}


## Shuttle switches (design pass 2, docs/DEVICES.md 11): two timer switches 4-9 tiles apart in
## a room before the gate, each holding the gate open for `seconds`, pressable only in turn.
## `seconds` covers the walk between them (so one pacing body keeps the gate open), but
## nobody can press one and then reach the gate in time: an echo has to pace.
func place_shuttle_door(ctx: Dictionary) -> Dictionary:
	var x := int(ctx["x"])
	var zb := int(ctx["zone_before"])
	var gate_in := Vector2i(x - 1, yc0 + 1)
	var to_gate := _bfs(gate_in)
	var rooms: Array = shuffle(areas.filter(func(a): return a["type"] == "room" and int(a["zone"]) <= zb \
		and not a.get("sealed", false) and not a.get("guard", false) and a != dock))
	for a in rooms:
		var spots := wall_spots(a, _device_cells())
		for i in spots.size():
			for j in range(i + 1, spots.size()):
				var p: Array = spots[i]
				var q: Array = spots[j]
				var ab := absi(p[1].x - q[1].x) + absi(p[1].y - q[1].y)
				if ab < 4 or ab > 9:
					continue
				var secs := snappedf(float(ab) / 2.0 + 1.5, 0.5)      # walking pace (2 tiles / s) + a beat
				var reach := minf(secs, 3.0) * 3.0 + maxf(secs - 3.0, 0.0) * 2.0 + 3.0   # a sprint (3 s of stamina), then a walk
				if float(to_gate.get(p[1], 0)) < reach or float(to_gate.get(q[1], 0)) < reach:
					continue
				var c_ := ch()
				var cells: Array = []
				var fronts: Array = []
				for sp in [p, q]:
					put(sp[0], lg({"type": "button", "ch": c_, "seconds": secs, "shuttle": c_}))
					wallish[sp[0]] = true
					reserved[sp[1]] = true
					protect.append(sp[1])
					cells.append(sp[0])
					fronts.append(sp[1])
				var gc := gate_cells(x)
				put(gc[1], lg({"type": "door", "ch": c_}))
				return {"door": gc[1], "cells": cells, "fronts": fronts, "ch": c_, "seconds": secs}
	return {}


## Every wall spot of a room (wall_spot()'s rules), in a seeded order.
func wall_spots(a: Dictionary, avoid: Array = []) -> Array:
	var out: Array = []
	var cands: Array = []
	for x in range(int(a["x0"]) + 1, int(a["x1"])):
		cands.append([Vector2i(x, int(a["y0"]) - 1), Vector2i(0, 1)])
		cands.append([Vector2i(x, int(a["y1"]) + 1), Vector2i(0, -1)])
	for y in range(int(a["y0"]) + 1, int(a["y1"])):
		cands.append([Vector2i(int(a["x0"]) - 1, y), Vector2i(1, 0)])
		cands.append([Vector2i(int(a["x1"]) + 1, y), Vector2i(-1, 0)])
	for cnd in shuffle(cands):
		var c: Vector2i = cnd[0]
		var d: Vector2i = cnd[1]
		var side := Vector2i(d.y, d.x)
		if at(c) != "#" or wallish.has(c) or at(c + side) != "#" or at(c - side) != "#":
			continue
		if wallish.has(c + side) or wallish.has(c - side):
			continue
		if not is_floor(c + d) or reserved.has(c + d) or at(c - d) == ".":
			continue
		var bad := false
		for o in avoid:
			if Vector2(o).distance_to(Vector2(c)) < 2.5:
				bad = true
		if not bad:
			out.append([c, c + d])
	return out


## Breaker (docs/DEVICES.md 6): lasers across the gate, a fuse bank in the spine wall
## just before it and the fuse map in a room further back. The right fuses give a power cut
## of `cut` s; whoever reaches the beams flips them (the map pattern comes from the seed).
func place_breaker_laser(ctx: Dictionary) -> Dictionary:
	var x := int(ctx["x"])
	var zb := int(ctx["zone_before"])
	var nf := 3 if tier < 3 else 4
	# two banks on one channel: the outer one gets you in, the inner one (with its own
	# map further in) gets you back out after the power comes back on
	var banks: Array = []
	for side in [-1, 1]:
		var bank: Array = []
		for row in [[yc0 - 1, 1], [yc0 + CH, -1]]:
			var y: int = row[0]
			var ok := true
			var cells: Array = []
			for k in range(nf + 2):
				var c := Vector2i(x + side * (2 + k), y)
				if at(c) != "#" or wallish.has(c) or not is_floor(c + Vector2i(0, int(row[1]))) or reserved.has(c + Vector2i(0, int(row[1]))):
					ok = false
			if ok:
				for k in nf:
					cells.append(Vector2i(x + side * (3 + k), y))
				bank = [cells, int(row[1])]
				break
		if bank.is_empty():
			return {}
		banks.append(bank)
	var c_ := ch()
	var cut: float = [12.0, 11.0, 10.0, 9.0][tier]
	var fronts: Array = []
	var fuses: Array = []
	var groups: Array = []
	for bi in 2:
		var grp := "breaker%d%s" % [c_, "" if bi == 0 else "x"]
		groups.append(grp)
		for c in banks[bi][0]:
			put(c, lg({"type": "fuse", "group": grp, "ch": c_, "cut": cut}))
			wallish[c] = true
			var f: Vector2i = c + Vector2i(0, int(banks[bi][1]))
			reserved[f] = true
			protect.append(f)
			fronts.append(f)
			fuses.append(c)
		var rooms: Array = shuffle(areas.filter(func(a): return a["type"] == "room" and not a.get("sealed", false) \
			and (int(a["zone"]) <= zb if bi == 0 else int(a["zone"]) > zb)))
		var mapped := false
		for a in rooms:
			var ws := wall_spot(a)
			if ws.is_empty():
				continue
			put(ws[0], lg({"type": "fusemap", "group": grp}))
			wallish[ws[0]] = true
			reserved[ws[1]] = true
			mapped = true
			break
		if not mapped:
			# no room further in: the inner map hangs by its own bank
			var mc: Vector2i = banks[bi][0].back() + Vector2i(x - banks[bi][0].back().x, 0).sign() * -1
			if bi == 0 or at(mc) != "#" or wallish.has(mc):
				return {}
			put(mc, lg({"type": "fusemap", "group": grp}))
			wallish[mc] = true
	var gc := gate_cells(x)
	var lz := lg({"type": "laser", "ch": [c_], "invert": false, "grid": true})
	for cell in gc:
		put(cell, lz)
	return {"lasers": gc, "fuses": fuses, "fronts": fronts, "groups": groups, "ch": c_, "cut": cut}


## Twin palm scanner (docs/DEVICES.md 2): two panels in rooms before the gate, far apart,
## latching the gate door when ONE player palms both within `window` s: once in an early
## loop, once more (as the echo's partner) in a later one. Two bodies of one seat.
func place_twin_scanner(ctx: Dictionary) -> Dictionary:
	var zb := int(ctx["zone_before"])
	var rooms: Array = shuffle(areas.filter(func(a): return a["type"] == "room" and int(a["zone"]) <= zb \
		and int(a["zone"]) >= zb - 1 and not a.get("sealed", false) and not a.get("guard", false) and a != dock))
	var spots: Array = []
	var used := {}
	for a in rooms:
		if spots.size() >= 2:
			break
		if used.has(a["id"]):
			continue
		var ws := wall_spot(a, _device_cells())
		if ws.is_empty():
			continue
		if not spots.is_empty() and Vector2(spots[0][1]).distance_to(Vector2(ws[1])) < 9.0:
			continue
		spots.append(ws)
		used[a["id"]] = true
		wallish[ws[0]] = true
		reserved[ws[1]] = true
	if spots.size() < 2:
		return {}
	var c_ := ch()
	var window: float = [1.0, 0.9, 0.75, 0.6][tier]
	var cells: Array = []
	var fronts: Array = []
	for sp in spots:
		put(sp[0], lg({"type": "twin", "ch": c_, "window": window}))
		cells.append(sp[0])
		fronts.append(sp[1])
		protect.append(sp[1])
	var gc := gate_cells(int(ctx["x"]))
	put(gc[1], lg({"type": "door", "ch": c_}))
	return {"door": gc[1], "cells": cells, "fronts": fronts, "ch": c_, "window": window}


## Keycard pickpocket (docs/DEVICES.md 4): a guard glued to a bank of screens in a room
## before the gate, his back to the room, with the door card clipped to his belt. Lift it
## (hold E right behind him), carry it to the reader by the gate and swipe it: the gate
## latches for the loop. Smart (he hears a sprint) from Mastermind on.
func place_keycard_reader(ctx: Dictionary) -> Dictionary:
	var x := int(ctx["x"])
	var zb := int(ctx["zone_before"])
	var gc := gate_cells(x)
	# the reader sits in the spine wall just before the gate (like a keypad)
	var spot: Array = []
	for s in [[Vector2i(x - 1, yc0 - 1), Vector2i(x - 1, yc0)], [Vector2i(x - 1, yc0 + CH), Vector2i(x - 1, yc0 + CH - 1)],
			[Vector2i(x - 2, yc0 - 1), Vector2i(x - 2, yc0)], [Vector2i(x - 2, yc0 + CH), Vector2i(x - 2, yc0 + CH - 1)]]:
		var c: Vector2i = s[0]
		if at(c) == "#" and at(c + Vector2i(-1, 0)) == "#" and at(c + Vector2i(1, 0)) == "#" and not wallish.has(c) \
				and not wallish.has(c + Vector2i(-1, 0)) and not wallish.has(c + Vector2i(1, 0)):
			spot = s
			break
	if spot.is_empty():
		return {}
	# the guard's room: a side room before the gate nobody has to hold anything in
	var cands: Array = areas.filter(func(a): return a["type"] == "room" and int(a["zone"]) <= zb and int(a["zone"]) >= zb - 1 \
		and int(a["posts"]) == 0 and not a.get("guard", false) and not a.get("sealed", false) and a != dock and a != archive \
		and a["col"] != 0)
	for a in shuffle(cands):
		var post := _screen_post(a)
		if post.is_empty():
			continue
		var gcell: Vector2i = post[0]
		var face: Vector2i = post[1]
		var behind: Vector2i = gcell - face
		var c_ := ch()
		var valid: float = [24.0, 22.0, 18.0, 15.0][tier]
		var lift: float = [0.6, 0.6, 0.8, 1.0][tier]
		var dist := float(_bfs(behind).get(spot[1], 999))
		if dist > valid * 2.2 - 4.0:
			continue
		var gid := "card%d" % c_
		guards.append({"post": [gcell.x, gcell.y], "face": rad_to_deg(DMath.angle(Vector2(face))), "range": 3.0, "fov": 70.0,
			"smart": tier >= 2, "hear": 2.5, "card_id": gid})
		put(spot[0], lg({"type": "reader", "ch": c_, "guard": -1, "card_id": gid, "valid": valid, "lift": lift, "seconds": 2.0}))
		wallish[spot[0]] = true
		reserved[spot[1]] = true
		protect.append(spot[1])
		reserved[gcell] = true
		reserved[behind] = true
		protect.append(behind)
		for d in [Vector2i(1, 0), Vector2i(-1, 0)]:
			var sd: Vector2i = gcell + (d if face.y != 0 else Vector2i(d.y, d.x))
			reserved[sd] = true
		a["guard"] = true
		a["purpose"] = "monitors"
		decor[gcell + face] = ["screens", -face]
		put(gc[1], lg({"type": "door", "ch": c_, "latch": true}))
		return {"door": gc[1], "reader": spot[0], "front": spot[1], "ch": c_, "card_id": gid, "guard": -1,
			"post": gcell, "behind": behind, "room": a["id"], "valid": valid}
	return {}


## A cell where a posted guard faces a blank stretch of the room's outer wall from right
## next to it (he sees nothing but his screens), with floor behind him to lift from.
## Returns [cell, facing] or [].
func _screen_post(a: Dictionary) -> Array:
	var cands: Array = []
	for x in range(int(a["x0"]) + 1, int(a["x1"])):
		cands.append([Vector2i(x, int(a["y0"])), Vector2i(0, -1)])
		cands.append([Vector2i(x, int(a["y1"])), Vector2i(0, 1)])
	for y in range(int(a["y0"]) + 1, int(a["y1"])):
		cands.append([Vector2i(int(a["x0"]), y), Vector2i(-1, 0)])
		cands.append([Vector2i(int(a["x1"]), y), Vector2i(1, 0)])
	for cnd in shuffle(cands):
		var c: Vector2i = cnd[0]
		var f: Vector2i = cnd[1]
		var side := Vector2i(f.y, f.x)
		if not is_floor(c) or reserved.has(c) or not is_floor(c - f) or reserved.has(c - f) or not is_floor(c - 2 * f):
			continue
		var ok := true
		for k in [-1, 0, 1]:
			var w: Vector2i = c + f + side * k
			if at(w) != "#" or wallish.has(w) or decor.has(w):
				ok = false
		for k in [-1, 1]:
			if not is_floor(c + side * k) or not is_floor(c - f + side * k):
				ok = false      # (room to step round him)
		if ok:
			return [c, f]
	return []


## Mirror relay (docs/DEVICES.md 1): an emitter in a room's side wall shoots a beam along
## a blank wall; a spring mirror in that line turns it into a receiver in the wall while
## someone holds E next to it, and the receiver opens the gate. One hand for as long as
## the gate is needed; nobody may cross the beam (an echo walking through cuts it too).
func place_mirror_relay(ctx: Dictionary) -> Dictionary:
	var zb := int(ctx["zone_before"])
	var cands: Array = shuffle(areas.filter(func(a): return a["type"] == "room" and int(a["zone"]) <= zb and int(a["zone"]) >= zb - 1 \
		and int(a["posts"]) == 0 and not a.get("guard", false) and not a.get("sealed", false) and a != dock and a != archive \
		and int(a["x1"]) - int(a["x0"]) >= 4))
	for a in cands:
		var bl := _beam_line(a)
		if bl.is_empty():
			continue
		var c_ := ch()
		var em: Vector2i = bl["emitter"]
		var mi: Vector2i = bl["mirror"]
		var rc: Vector2i = bl["receiver"]
		put(em, lg({"type": "emitter", "dir": bl["dir"]}))
		wallish[em] = true
		put(mi, lg({"type": "mirror", "rest": "o", "held": bl["held"]}))
		wallish[mi] = true
		put(rc, lg({"type": "receiver", "ch": c_}))
		wallish[rc] = true
		for bc in bl["beam"]:
			reserved[bc] = true
		reserved[bl["stand"]] = true
		posts.append(bl["stand"])
		a["posts"] = 2           # (nobody else works in the beam room)
		a["beam"] = true
		var gc := gate_cells(int(ctx["x"]))
		put(gc[1], lg({"type": "door", "ch": c_}))
		return {"door": gc[1], "emitter": em, "mirror": mi, "receiver": rc, "stand": bl["stand"], "beam": bl["beam"],
			"ch": c_, "room": a["id"]}
	return {}


## A beam line along a doorless wall of the room: {emitter, mirror, receiver, stand, beam,
## dir, held} or {}. The beam runs in the row (column) next to that wall; the mirror turns
## it into the wall (the receiver); the holder stands on the room side of the mirror.
func _beam_line(a: Dictionary) -> Dictionary:
	var x0 := int(a["x0"])
	var x1 := int(a["x1"])
	var y0 := int(a["y0"])
	var y1 := int(a["y1"])
	var opts: Array = []
	# [wall side (toward the receiver), along axis]
	for side in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
		opts.append(side)
	for side in shuffle(opts):
		var horiz: bool = side.y != 0
		var line: int = (y0 if side.y < 0 else y1) if horiz else (x0 if side.x < 0 else x1)
		var lo: int = x0 if horiz else y0
		var hi: int = x1 if horiz else y1
		var cell_at := func(k: int, off: int) -> Vector2i:
			return Vector2i(k, line + off) if horiz else Vector2i(line + off, k)
		var wall_off: int = side.y if horiz else side.x
		# the wall behind the beam: no doorway, no mounted part; the beam line: plain floor
		var ok := true
		for k in range(lo - 1, hi + 2):
			var w: Vector2i = cell_at.call(k, wall_off)
			if at(w) != "#" or wallish.has(w):
				ok = false
				break
		if not ok:
			continue
		for k in range(lo, hi + 1):
			var b: Vector2i = cell_at.call(k, 0)
			if not is_floor(b) or reserved.has(b):
				ok = false
				break
		if not ok:
			continue
		# the two ends of the line: walls (the emitter's, and where the resting beam stops),
		# and no doorway beside the line's ends (nobody walks in along the beam)
		for k in [lo - 1, hi + 1]:
			for off in [0, -wall_off, -2 * wall_off]:
				var e: Vector2i = cell_at.call(k, off)
				if at(e) != "#" or wallish.has(e):
					ok = false
		if not ok:
			continue
		var from_lo := r(2) == 0
		var em: Vector2i = cell_at.call(lo - 1 if from_lo else hi + 1, 0)
		var dirv: Vector2i = (Vector2i(1, 0) if from_lo else Vector2i(-1, 0)) if horiz else (Vector2i(0, 1) if from_lo else Vector2i(0, -1))
		var span := hi - lo + 1
		var mk: int = (lo + span / 2 + r(maxi(1, span / 3))) if from_lo else (hi - span / 2 - r(maxi(1, span / 3)))
		mk = clampi(mk, lo + 2, hi - 1) if from_lo else clampi(mk, lo + 1, hi - 2)
		var mi: Vector2i = cell_at.call(mk, 0)
		var rc: Vector2i = cell_at.call(mk, wall_off)
		var stand: Vector2i = cell_at.call(mk, -wall_off)
		if not is_floor(stand) or reserved.has(stand) or not is_floor(cell_at.call(mk, -2 * wall_off)):
			continue
		# receiver in a straight wall line (mounted), emitter too
		var along := Vector2i(1, 0) if horiz else Vector2i(0, 1)
		if at(rc + along) != "#" or at(rc - along) != "#":
			continue
		var out_dir: Vector2i = side
		var held := "/"
		# beam travelling dirv must turn toward the wall (out_dir)
		for o in ["/", "\\"]:
			if Devices.reflect(dirv, o) == out_dir:
				held = o
		var beam: Array = []
		for k in range(lo, hi + 1):
			beam.append(cell_at.call(k, 0))
		var dname := "E" if dirv.x > 0 else ("W" if dirv.x < 0 else ("S" if dirv.y > 0 else "N"))
		return {"emitter": em, "mirror": mi, "receiver": rc, "stand": stand, "beam": beam, "dir": dname, "held": held}
	return {}


## A radio (docs/DEVICES.md 7): switched on, it pulls a smart guard over to switch it off.
## An optional tool: put in a room near a smart patrol's line, never in his own room and
## well away from every other button, so the radio is only played on purpose.
func place_radio_lure(_ctx: Dictionary) -> Dictionary:
	var smart_lines: Array = []
	for dv in devices:
		if dv["kind"] == "patrol_guard" and dv.get("smart", false):
			smart_lines.append(dv["line"])
	if smart_lines.is_empty():
		return {}
	var line: Array = pick(smart_lines)
	var mid := (Vector2(line[0]) + Vector2(line[1])) * 0.5
	var rooms: Array = shuffle(areas.filter(func(a): return a["type"] == "room" and not a.get("guard", false) \
		and not a.get("sealed", false) and not a.get("beam", false) and a != dock))
	var avoid := _device_cells()
	for a in rooms:
		var ws := wall_spot(a, avoid)
		if ws.is_empty():
			continue
		var d := Vector2(ws[1]).distance_to(mid)
		if d < 3.5 or d > 6.5:
			continue
		var near := false
		for o in avoid:
			if Vector2(o).distance_to(Vector2(ws[0])) < 3.5:
				near = true
		if near:
			continue
		put(ws[0], lg({"type": "radio", "range": 7.0, "play": [15.0, 15.0, 14.0, 12.0][tier]}))
		wallish[ws[0]] = true
		reserved[ws[1]] = true
		devices.append({"kind": "radio_lure", "cell": ws[0], "front": ws[1]})
		return {"cell": ws[0], "front": ws[1]}
	return {}


## Cells of everything interactive placed so far (buttons, mounted parts, plates...).
func _device_cells() -> Array:
	var out: Array = []
	for y in H:
		for x in W:
			var ch_ := String(g[y][x])
			if legend.has(ch_) or ch_ == "C" or ch_ == "K":
				out.append(Vector2i(x, y))
	return out


func place_vent_lever(ctx: Dictionary) -> Dictionary:
	return _place_climb_lever(ctx, false)


## Boost ledge (two-person action): the control room's doorway is walled up to waist height.
## One crewmate (or an echo) crouches at its foot, another vaults over and throws the lever.
## The solver plays it exactly like the vent (solve_vent: a bracer post, a climber).
func place_ledge_lever(ctx: Dictionary) -> Dictionary:
	return _place_climb_lever(ctx, true)


func _place_climb_lever(ctx: Dictionary, ledge: bool) -> Dictionary:
	var zb := int(ctx["zone_before"])
	var cands: Array = shuffle(areas.filter(func(a): return a["type"] == "room" and a.get("back", false) and int(a["zone"]) <= zb \
		and int(a["zone"]) >= maxi(0, zb - 1) and not a.get("sealed", false) and int(a["posts"]) == 0 and a["col"] != 0 \
		and a != dock and a != archive and not a.get("multi", false)))
	for bk in cands:
		var front: Dictionary = {}
		for a in areas:
			if a["id"] == bk.get("front", -1):
				front = a
		if front.is_empty() or front.get("guard", false):
			continue
		# seal the back room: wall up its doorway(s) into the front room
		var wy: int = int(bk["y1"]) + 1 if int(bk["y1"]) + 2 == int(front["y0"]) else int(bk["y0"]) - 1
		var up: bool = wy > int(bk["y1"])      # back room above the front room
		for x in range(int(bk["x0"]), int(bk["x1"]) + 1):
			if at(Vector2i(x, wy)) == ".":
				put(Vector2i(x, wy), "#")
		# a vent in that wall, away from the corners; a duct shaft (wall) right behind it
		var vx := int(bk["x0"]) + 1 + r(maxi(1, int(bk["x1"]) - int(bk["x0"]) - 1))
		var vc := Vector2i(vx, wy)
		var fdir := Vector2i(0, 1) if up else Vector2i(0, -1)    # toward the front room
		var front_cell := vc + fdir
		var behind := vc - fdir
		if not is_floor(front_cell) or reserved.has(front_cell):
			continue
		var to := behind
		if ledge:
			# Boost: a waist-high wall in the doorway line; you land right behind it
			if not is_floor(behind) or reserved.has(behind):
				continue
		else:
			put(behind, "#")
			to = behind + Vector2i(1, 0) if is_floor(behind + Vector2i(1, 0)) else behind + Vector2i(-1, 0)
		if not is_floor(to):
			continue
		var lever := free_cell(bk, 1, [to, behind], 1.5)
		if lever.x < 0:
			continue
		var c_ := ch()
		put(vc, lg({"type": "ledge" if ledge else "vent", "to": [to.x, to.y]}))
		wallish[vc] = true
		put(lever, lg({"type": "lever", "ch": c_}))
		reserved[lever] = true
		reserved[to] = true
		reserved[front_cell] = true
		bk["sealed"] = true
		bk["purpose"] = "control"
		front["posts"] = int(front["posts"]) + 1
		posts.append(front_cell)
		var gc := gate_cells(int(ctx["x"]))
		put(gc[1], lg({"type": "door", "ch": c_}))
		return {"door": gc[1], "vent": vc, "front": front_cell, "dir": [-fdir.x, -fdir.y], "to": to, "lever": lever, "ch": c_}
	return {}


func place_plate_vault(ctx: Dictionary) -> Dictionary:
	var pl := make_plates(maxi(1, int(ctx["hands"])), int(ctx["zone_before"]))
	if (pl[0] as Array).is_empty():
		return {}
	put(vault_door, lg({"type": "door", "ch": pl[1]}))
	return {"door": vault_door, "posts": pl[0], "chs": pl[1]}


func place_wheel_vault(ctx: Dictionary) -> Dictionary:
	var need := int(ctx["need"])
	var hub := vault_door + Vector2i(-3, 0)
	if hub.x - 1 < int(ante["x0"]):
		return {}
	var c_ := ch()
	var hands := {"1": 2, "2": 2, "3": 3, "4": 4}
	put(hub, lg({"type": "wheel_hub", "ch": c_, "spin_s": 4.0 + 0.5 * tier, "hands": hands}))
	wallish[hub] = true
	var spokes: Array = [hub + Vector2i(1, 0), hub + Vector2i(-1, 0), hub + Vector2i(0, -1), hub + Vector2i(0, 1)]
	var sc := lg({"type": "wheel_spoke"})
	for s in spokes:
		put(s, sc)
		reserved[s] = true
	for d in [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		reserved[hub + d] = true
	put(vault_door, lg({"type": "door", "ch": c_, "latch": true}))
	# ghosts hold every spoke but one: the robber takes the last
	var held: Array = spokes.slice(1, need) if need > 1 else []
	for s in held:
		posts.append(s)
	return {"door": vault_door, "hub": hub, "spokes": spokes, "held": held, "rob_spoke": spokes[0], "need": need, "ch": c_,
		"spin": 4.0 + 0.5 * tier}


func place_dualkey_vault(_ctx: Dictionary) -> Dictionary:
	var a := wall_spot(office)
	var b := wall_spot(store)
	if a.is_empty() or b.is_empty():
		return {}
	var c_ := ch()
	var info := lg({"type": "dualkey", "ch": c_, "window": 0.5})
	for s in [a, b]:
		put(s[0], info)
		wallish[s[0]] = true
		reserved[s[1]] = true
		protect.append(s[1])
	put(vault_door, lg({"type": "door", "ch": c_, "latch": true}))
	return {"door": vault_door, "keys": [a[0], b[0]], "fronts": [a[1], b[1]], "ch": c_}


## The strongroom minder: posted inside, watching the safe; a hatch in the strongroom's top
## wall lets someone in the security office above chat him up.
func place_talk_guard(_ctx: Dictionary) -> Dictionary:
	var hx := int(strong["x0"]) + 1
	var hatch := Vector2i(hx, int(strong["y0"]) - 1)
	var post := Vector2i(hx, int(strong["y0"]))
	var spot := Vector2i(hx, int(strong["y0"]) - 2)
	if at(hatch) != "#" or not is_floor(spot) or reserved.has(spot) or not is_floor(post):
		return {}
	var gi := guards.size()
	var face := rad_to_deg(DMath.angle(Vector2(safe_cell - post))) if safe_cell != Vector2i.ZERO else 60.0
	var patience := _patience()
	put(hatch, lg({"type": "talk", "guard": -1, "patience": patience}))   # guard index set in _emit
	wallish[hatch] = true
	reserved[spot] = true
	reserved[post] = true
	posts.append(spot)
	guards.append({"post": [post.x, post.y], "face": face, "range": 7.0, "fov": 80.0, "smart": false, "talk": true})
	return {"hatch": hatch, "spot": spot, "post": post, "face": [0, 1], "guard": gi, "patience": patience,
		"wait": vault_door + Vector2i(-1, 0)}


# ---------------------------------------------------------------- threats

func _place_threats() -> void:
	var reg := registry()
	# the safe goes in first (the minder watches it)
	_place_safe()
	for d in devices:
		if d["kind"] == "talk_guard":
			var gd: Dictionary = guards[d["guard"]]
			var post := Vector2i(int(gd["post"][0]), int(gd["post"][1]))
			gd["face"] = rad_to_deg(DMath.angle(Vector2(safe_cell - post)))
	var n := rr(T["guards"])
	for i in n:
		call_hook(reg["patrol_guard"]["place"], self, [{"index": i}])
	var rn := rr(T["room_guards"])
	for i in rn:
		call_hook(reg["room_guard"]["place"], self, [{"index": i}])
	var cn := rr(T["cams"])
	var sw := -1
	if chance(float(T["cam_switch"])):
		sw = _camera_switch()
	for i in cn:
		call_hook(reg["camera"]["place"], self, [{"index": i, "ch": sw if i == 0 else 0}])
	for k in reg:     # guard archetypes (registry role "guard_type")
		if str(reg[k].get("role", "")) == "guard_type" and tier >= int(reg[k]["min_tier"]) and tier <= int(reg[k].get("max_tier", 99)):
			call_hook(reg[k]["place"], self, [{"spec": reg[k], "kind": k}])
	# optional aids with their own odds (radio lure...): placed once the guards are known
	for k in reg:
		var sp: Dictionary = reg[k]
		if str(sp.get("role", "")) != "aid" or not sp.has("odds") or str(sp.get("place", "")) == "" \
				or int(sp.get("min_tier", 0)) > tier:
			continue
		if chance(minf(_odds(sp), 1.0)):
			var inst = call_hook(sp["place"], self, [{"spec": sp}])
			if inst is Dictionary and not (inst as Dictionary).is_empty():
				_intel(sp)


func _place_safe() -> void:
	var cands: Array = []
	for c in cells_of(strong, 1):
		if c.x >= int(strong["x0"]) + 3 and c.y >= int(strong["y0"]) + 3 and is_floor(c) and not reserved.has(c):
			cands.append(c)
	if cands.is_empty():
		cands = [Vector2i(int(strong["x1"]) - 1, int(strong["y1"]) - 1)]
	safe_cell = pick(cands)
	put(safe_cell, "$")
	reserved[safe_cell] = true


## A crossing patrol: up from a top front room, across the spine, into the bottom one and back.
func place_patrol_guard(ctx: Dictionary) -> Dictionary:
	var cols: Array = []
	for j in range(1, K + 1):
		var top := _front(j, "front_t")
		var bot := _front(j, "front_b")
		if top.is_empty() or bot.is_empty() or top.get("guard", false) or bot.get("guard", false):
			continue
		if int(top["posts"]) > 0 or int(bot["posts"]) > 0 or top.get("wide", false) or bot.get("wide", false):
			continue
		if tier >= 1 and int(top["zone"]) == 0 and K > 2:
			continue
		cols.append(j)
	if cols.is_empty():
		return {}
	var j: int = pick(cols)
	var top := _front(j, "front_t")
	var bot := _front(j, "front_b")
	var x := clampi(int((int(xw[j - 1]) + int(xw[j])) / 2) + r(3) - 1, maxi(int(top["x0"]), int(bot["x0"])) + 1,
		mini(int(top["x1"]), int(bot["x1"])) - 1)
	var y0 := int(top["y0"]) + 1
	var y1 := int(bot["y1"]) - 1
	for y in range(y0, y1 + 1):
		var c := Vector2i(x, y)
		if at(c) == "#" and not wallish.has(c):
			put(c, ".")      # doorways on the guard's line
		if not walk_ok(c):
			return {}
		reserved[c] = true
	top["guard"] = true
	bot["guard"] = true
	var smart := chance(float(T["smart"]))
	var gd := {"path": [[x, y0], [x, y1]], "speed": float(rr(T["guard_speed"])) / 10.0, "range": 4.0, "fov": 70.0,
		"offset": float(r(8)), "smart": smart}
	if smart:
		gd["hear"] = 3.0
	guards.insert(_patrol_count(), gd)
	crossing_lines.append([Vector2i(x, y0), Vector2i(x, y1)])
	devices.append({"kind": "patrol_guard", "line": [Vector2i(x, y0), Vector2i(x, y1)], "smart": smart})
	return gd


func _patrol_count() -> int:
	var n := 0
	for gd in guards:
		if not gd.get("talk", false):
			n += 1
	return n


## The front room of `band` over column j's middle (rooms may be split or merged).
func _front(j: int, band: String) -> Dictionary:
	var xm := (int(xw[j - 1]) + int(xw[j])) / 2
	for a in areas:
		if a["type"] == "room" and a.get("band", "") == band and int(a["x0"]) < xm and int(a["x1"]) > xm:
			return a
	return {}


## A guard pacing a side room with loot in it (never a room anyone must hold).
func place_room_guard(_ctx: Dictionary) -> Dictionary:
	var cands: Array = areas.filter(func(a): return a["type"] == "room" and int(a["posts"]) == 0 and not a.get("guard", false) \
		and not a.get("sealed", false) and a["col"] != 0 and int(a["x1"]) - int(a["x0"]) >= 6 and a != dock and a != archive)
	if cands.is_empty():
		return {}
	var a: Dictionary = pick(cands)
	var y := int(a["y0"]) + 1 + r(maxi(1, int(a["y1"]) - int(a["y0"]) - 1))
	var x0 := int(a["x0"]) + 1
	var x1 := int(a["x1"]) - 1
	for x in range(x0, x1 + 1):
		if not walk_ok(Vector2i(x, y)):
			return {}
		reserved[Vector2i(x, y)] = true
	a["guard"] = true
	var smart := chance(float(T["smart"]))
	var gd := {"path": [[x0, y], [x1, y]], "speed": float(rr(T["guard_speed"])) / 10.0, "range": 3.5, "fov": 70.0,
		"offset": float(r(6)), "smart": smart}
	if smart:
		gd["hear"] = 3.0
	guards.insert(_patrol_count(), gd)
	devices.append({"kind": "room_guard", "room": a["id"], "smart": smart})
	# something worth guarding
	var c := free_cell(a, 1, [], 1.0)
	if c.x >= 0:
		put(c, "G" if chance(0.5) else "J")
		reserved[c] = true
	return gd


## A lever that switches camera channel `ch` off, in a security-type room early on.
func _camera_switch() -> int:
	var cands: Array = areas.filter(func(a): return a["type"] == "room" and int(a["zone"]) <= 1 and not a.get("sealed", false) \
		and not a.get("guard", false) and a != dock)
	if cands.is_empty():
		return -1
	var a: Dictionary = pick(cands)
	if tier >= 1 and chance(0.5):
		# a tape-loop terminal (docs/DEVICES.md 5): hold E and the camera plays old footage
		var ws := wall_spot(a)
		if not ws.is_empty():
			var tc := ch()
			put(ws[0], lg({"type": "tape", "ch": tc, "hack": 2.0, "loop": [24.0, 20.0, 16.0, 14.0][tier]}))
			wallish[ws[0]] = true
			reserved[ws[1]] = true
			a["purpose"] = "security"
			devices.append({"kind": "tape_loop", "cell": ws[0], "front": ws[1], "ch": tc})
			_intel(registry()["tape_loop"])
			return tc
	var c := free_cell(a, 1, posts, 2.0)
	if c.x < 0:
		return -1
	var c_ := ch()
	put(c, lg({"type": "lever", "ch": c_}))
	reserved[c] = true
	a["purpose"] = "security"
	devices.append({"kind": "camera_switch", "lever": c, "ch": c_})
	return c_


## A sweeping camera on the spine (zone 1+), looking across it.
func place_camera(ctx: Dictionary) -> Dictionary:
	var cands: Array = []
	for j in range(1, K + 1):
		var x0: int = int(xw[j - 1]) + 2
		var x1: int = int(xw[j]) - 2
		for x in range(x0, x1 + 1):
			for top in [true, false]:
				var c := Vector2i(x, yc0 if top else yc0 + CH - 1)
				var wall := c + (Vector2i(0, -1) if top else Vector2i(0, 1))
				if at(wall) != "#" or wallish.has(wall) or reserved.has(c):
					continue
				var door_near := false
				for dx in range(-3, 4):
					var wc := wall + Vector2i(dx, 0)
					if at(wc) != "#":
						door_near = true
				if door_near:
					continue
				if tier >= 1 and _zone_at_boundary(j - 1) == 0:
					continue
				var near := false
				for cm in cameras:
					if Vector2(cm["cell"][0], cm["cell"][1]).distance_to(Vector2(c)) < 6.0:
						near = true
				if not near:
					cands.append([c, top])
	if cands.is_empty():
		return {}
	var p: Array = pick(cands)
	var c: Vector2i = p[0]
	var mid := 90.0 if p[1] else 270.0
	# it watches the near half of the spine: hug the far wall, or time it
	var cd := {"cell": [c.x, c.y], "from": mid - 55.0, "to": mid + 55.0, "period": 4.0 + float(r(3)), "range": 1.9, "fov": 50.0}
	if int(ctx.get("ch", 0)) > 0:
		cd["ch"] = int(ctx["ch"])
	reserved[c] = true
	cameras.append(cd)
	devices.append({"kind": "camera", "cell": c})
	return cd


# ---------------------------------------------------------------- loot, shortcuts, aids

func _place_loot() -> void:
	var reg := registry()
	# the strongroom: gold, diamonds and coins around the safe
	var vault_cells: Array = shuffle(cells_of(strong, 0).filter(func(c): return is_floor(c) and not reserved.has(c) \
		and c.x > int(strong["x0"]) + 1))
	var ng := rr(T["gold"])
	var nj := rr(T["gems"])
	for i in vault_cells.size():
		var c: Vector2i = vault_cells[i]
		if ng > 0:
			put(c, "G")
			ng -= 1
		elif nj > 0:
			put(c, "J")
			nj -= 1
		elif i < 10:
			put(c, "c")
		reserved[c] = true
		if i >= 10:
			break
	# coins around the building
	var nc := rr(T["coins"])
	var rooms: Array = areas.filter(func(a): return a["type"] == "room" and not a.get("sealed", false))
	for i in nc:
		var a: Dictionary = pick(rooms)
		var c := free_cell(a, 1, [], 1.0)
		if c.x >= 0:
			put(c, "c")
			reserved[c] = true
	# the spotter's terminal: in the security office above the strongroom
	var tc := free_cell(office, 0, posts + protect, 1.5)
	if tc.x >= 0:
		put(tc, "C")
		reserved[tc] = true
		protect.append(tc)
	for i in rr(T["laser_rooms"]):
		call_hook(reg["laser_alcove"]["place"], self, [{}])
	if chance(float(T["crate"])):
		call_hook(reg["crate"]["place"], self, [{}])
	if chance(float(T["key_room"])):
		call_hook(reg["key_room"]["place"], self, [{}])
	if chance(1.0 if style == "docks" else float(T["secret"])):
		call_hook(reg["secret_exit"]["place"], self, [{}])
	if not dock.is_empty() and devices.filter(func(dv): return dv["kind"] == "secret_exit").is_empty():
		open_between(dock, store)      # no hidden way out: just a back store
		dock["purpose"] = "warehouse"


## A beam line across a side room fencing off gold; a lever on the near side kills it.
func place_laser_alcove(_ctx: Dictionary) -> Dictionary:
	var cands: Array = areas.filter(func(a): return a["type"] == "room" and int(a["posts"]) == 0 and not a.get("guard", false) \
		and not a.get("sealed", false) and a["col"] != 0 and int(a["x1"]) - int(a["x0"]) >= 6 and a != dock and a != archive)
	for a in shuffle(cands):
		# beams across the room's far third (x), clear of its doorways
		var lx := int(a["x1"]) - 2
		var ok := true
		for y in range(int(a["y0"]), int(a["y1"]) + 1):
			var c := Vector2i(lx, y)
			if not is_floor(c) or reserved.has(c):
				ok = false
		if not ok or at(Vector2i(int(a["x1"]) + 1, int(a["y0"]) + 1)) == ".":
			continue
		var doorway := false
		for y in range(int(a["y0"]) - 1, int(a["y1"]) + 2):
			for x in range(lx, int(a["x1"]) + 2):
				if (y == int(a["y0"]) - 1 or y == int(a["y1"]) + 1 or x == int(a["x1"]) + 1) and at(Vector2i(x, y)) != "#":
					doorway = true
		if doorway:
			continue
		var lever := free_cell({"x0": a["x0"], "y0": a["y0"], "x1": lx - 2, "y1": a["y1"]}, 1, [], 1.0)
		if lever.x < 0:
			continue
		var c_ := ch()
		var lz := lg({"type": "laser", "ch": c_})
		for y in range(int(a["y0"]), int(a["y1"]) + 1):
			put(Vector2i(lx, y), lz)
			reserved[Vector2i(lx, y)] = true
		put(lever, lg({"type": "lever", "ch": c_}))
		reserved[lever] = true
		var gc := Vector2i(int(a["x1"]) - 1, center_of(a).y)
		put(gc, "G")
		reserved[gc] = true
		a["purpose"] = "display"
		devices.append({"kind": "laser_alcove", "room": a["id"], "lever": lever})
		return {"lever": lever}
	return {}


func place_crate(_ctx: Dictionary) -> Dictionary:
	var cands: Array = areas.filter(func(a): return a["type"] == "room" and not a.get("sealed", false) and int(a["posts"]) == 0 \
		and not a.get("guard", false) and a != dock and int(a["x1"]) - int(a["x0"]) >= 5 and int(a["y1"]) - int(a["y0"]) >= 4)
	for a in shuffle(cands):
		var c := free_cell(a, 2, [], 1.0)
		if c.x < 0:
			continue
		put(c, lg({"type": "crate", "value": 400 + 200 * tier}))
		reserved[c] = true
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			reserved[c + d] = true
		a["purpose"] = "warehouse" if style == "docks" else a["purpose"]
		devices.append({"kind": "crate", "cell": c})
		return {"cell": c}
	return {}


## A side room behind a locked door; its key lies in another room on the same side of the gates.
func place_key_room(_ctx: Dictionary) -> Dictionary:
	var cands: Array = areas.filter(func(a): return a["type"] == "room" and a.get("back", false) and not a.get("sealed", false) \
		and int(a["posts"]) == 0 and not a.get("guard", false) and a != dock and a != archive and a["col"] != 0)
	for a in shuffle(cands):
		# its single doorway becomes the lock
		var doors: Array = []
		for x in range(int(a["x0"]) - 1, int(a["x1"]) + 2):
			for y in [int(a["y0"]) - 1, int(a["y1"]) + 1]:
				if at(Vector2i(x, y)) == ".":
					doors.append(Vector2i(x, y))
		for y in range(int(a["y0"]), int(a["y1"]) + 1):
			for x in [int(a["x0"]) - 1, int(a["x1"]) + 1]:
				if at(Vector2i(x, y)) == ".":
					doors.append(Vector2i(x, y))
		if doors.size() != 1:
			continue
		var others: Array = areas.filter(func(b): return b["type"] == "room" and b != a and int(b["zone"]) <= int(a["zone"]) \
			and not b.get("sealed", false))
		if others.is_empty():
			continue
		var kr: Dictionary = pick(others)
		var kc := free_cell(kr, 1, [], 1.0)
		var gc := free_cell(a, 1, [], 1.0)
		if kc.x < 0 or gc.x < 0:
			continue
		put(doors[0], "L")
		put(kc, "K")
		put(gc, "G")
		reserved[kc] = true
		reserved[gc] = true
		var gc2 := free_cell(a, 1, [gc], 1.5)
		if gc2.x >= 0:
			put(gc2, "J")
			reserved[gc2] = true
		a["purpose"] = "locked"
		a["sealed_loot"] = true
		devices.append({"kind": "key_room", "lock": doors[0], "key": kc})
		return {"lock": doors[0]}
	return {}


## The loading dock: walled off except a hidden door from the store, with its own exit.
func place_secret_exit(_ctx: Dictionary) -> Dictionary:
	if dock.is_empty():
		return {}
	var wy := int(store["y1"]) + 1
	var x := int(store["x0"]) + 1 + r(maxi(1, int(store["x1"]) - int(store["x0"]) - 1))
	var door := Vector2i(x, wy)
	if at(door) != "#" or not is_floor(door + Vector2i(0, -1)) or not is_floor(door + Vector2i(0, 1)):
		return {}
	var c_ := ch()
	put(door, lg({"type": "door", "ch": c_, "latch": true, "secret": true, "tell": "seam"}))
	reserved[door + Vector2i(0, -1)] = true
	reserved[door + Vector2i(0, 1)] = true
	var ws := wall_spot(store, [door])
	if ws.is_empty():
		put(door, "#")
		return {}
	put(ws[0], lg({"type": "button", "ch": c_, "seconds": 1.0, "secret": true, "tell": "scratch"}))
	wallish[ws[0]] = true
	reserved[ws[1]] = true
	# the dock's own way out (an exit by its outer wall)
	var ex := Vector2i(int(dock["x1"]), int(dock["y1"]))
	put(ex, "X")
	put(ex + Vector2i(-1, 0), "X")
	dock["purpose"] = "dock"
	devices.append({"kind": "secret_exit", "door": door, "button": ws[0]})
	return {"door": door}


# ---------------------------------------------------------------- room dressing

## Interior templates per room purpose. They never touch a room's outer ring or reserved
## cells, and a connectivity check (in _static_ok) throws away any layout they'd break.
func _decorate() -> void:
	for a in areas:
		var snap: Array = []
		for c in cells_of(a, 0):
			snap.append([c, at(c)])
		_dress(a)
		if not _room_connected(a):
			for sc in snap:
				put(sc[0], sc[1])
				decor.erase(sc[0])


## Every walkable cell of the room (and its doorways) is still one piece.
func _room_connected(a: Dictionary) -> bool:
	var x0 := int(a["x0"]) - 1
	var x1 := int(a["x1"]) + 1
	var y0 := int(a["y0"]) - 1
	var y1 := int(a["y1"]) + 1
	var start := Vector2i(-1, -1)
	var total := 0
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if walk_ok(Vector2i(x, y)):
				total += 1
				if start.x < 0:
					start = Vector2i(x, y)
	if start.x < 0:
		return true
	var seen := {start: true}
	var q: Array = [start]
	var qi := 0
	while qi < q.size():
		var c: Vector2i = q[qi]
		qi += 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if n.x < x0 or n.x > x1 or n.y < y0 or n.y > y1 or seen.has(n) or not walk_ok(n):
				continue
			seen[n] = true
			q.append(n)
	return seen.size() == total


## Furniture per building style: the same template reads as a different room in a bank, a
## museum, a casino or a harbour depot. Every block is a wall to the sim; Heist3D draws it
## as the prop named here (decor), so it's cover you can see.
const PROPS := {
	"bank": {"pillar": "pillar", "counter": "counter", "racks": "files", "desks": "desk", "islands": "planter", "feature": "statue"},
	"museum": {"pillar": "pillar", "counter": "counter", "racks": "files", "desks": "desk", "islands": "plinth", "feature": "statue"},
	"casino": {"pillar": "pillar", "counter": "bar", "racks": "files", "desks": "desk", "islands": "slots", "feature": "bar"},
	"docks": {"pillar": "pillar", "counter": "counter", "racks": "shelf", "desks": "desk", "islands": "crates", "feature": "container"},
}


func _prop(role: String) -> String:
	return String(PROPS[style].get(role, ""))


func _dress(a: Dictionary) -> void:
	var p: String = a["purpose"]
	match a["type"]:
		"lobby":
			_stamp_pillars(a, 3, 3, _prop("pillar"))
		"ante", "passage":
			pass
		"room":
			if a.get("atrium", false):
				_dress_atrium(a)
				return
			var v := r(3)       # three takes on each room kind, so no two rooms look stamped
			match p:
				"tellers", "counting":
					_stamp_counter(a, _prop("counter"))
					if v == 0:
						_stamp_corners(a, "planter")
				"office", "security":
					if v == 2:
						_stamp_islands(a, Vector2i(2, 1), Vector2i(4, 3), "desk")
					else:
						_stamp_partitions(a, "desk")
				"records", "archive":
					if v == 1:
						_stamp_racks_h(a, _prop("racks"))
					else:
						_stamp_racks(a, _prop("racks"))
				"warehouse":
					if v == 0:
						_stamp_islands(a, Vector2i(3, 2), Vector2i(5, 4), "container")
					elif v == 1:
						_stamp_racks_h(a, "shelf")
					else:
						_stamp_racks(a, "shelf")
				"cold":
					_stamp_islands(a, Vector2i(2, 2), Vector2i(4, 4), "crates")
				"gallery", "display":
					if v == 0:
						_stamp_ring(a, "plinth")
					else:
						_stamp_plinths(a, "plinth")
				"gaming":
					if v == 0:
						_stamp_racks_h(a, "slots")
					elif v == 1:
						_stamp_islands(a, Vector2i(2, 2), Vector2i(4, 4), "bar")
					else:
						_stamp_tables(a, "slots")
				"lounge":
					if v == 0:
						_stamp_pillars(a, 3, 3, _prop("pillar"))
					else:
						_stamp_corners(a, "planter")
				"workshop":
					if v == 0:
						_stamp_racks(a, "shelf")
					else:
						_stamp_islands(a, Vector2i(2, 1), Vector2i(4, 3), "desk")
				"monitors":
					_stamp_corners(a, "files")
				"dock":
					_stamp_pit(a)


## An atrium: a centrepiece (a statue, a bar, a stack of containers) and a ring of columns.
func _dress_atrium(a: Dictionary) -> void:
	var c := center_of(a)
	_stamp([c, c + Vector2i(1, 0), c + Vector2i(0, 1), c + Vector2i(1, 1)], "#", _prop("feature"))
	for y in [int(a["y0"]) + 2, int(a["y1"]) - 2]:
		for x in range(int(a["x0"]) + 2, int(a["x1"]) - 1, 3):
			if absi(x - c.x) >= 2:
				_stamp([Vector2i(x, y)], "#", "pillar")


func _free_for_stamp(c: Vector2i) -> bool:
	if not is_floor(c) or reserved.has(c):
		return false
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if reserved.has(c + d) and at(c + d) != ".":
			return false
		var n := at(c + d)
		if n != "." and n != "#" and n != "c":
			return false
	return true


func _stamp(cells: Array, chr := "#", kind := "") -> bool:
	for c in cells:
		if not _free_for_stamp(c):
			return false
	for c in cells:
		put(c, chr)
		if kind != "" and chr == "#":
			decor[c] = [kind, Vector2i.ZERO]
	return true


func _stamp_pillars(a: Dictionary, sx: int, sy: int, kind := "pillar") -> void:
	var w := int(a["x1"]) - int(a["x0"])
	var h := int(a["y1"]) - int(a["y0"])
	if w < 6 or h < 5:
		return
	for y in range(int(a["y0"]) + 2, int(a["y1"]) - 1, sy):
		for x in range(int(a["x0"]) + 2, int(a["x1"]) - 1, sx):
			if y == yc0 + 1 or y == yc0 or y == yc0 + 2:
				continue
			_stamp([Vector2i(x, y)], "#", kind)


func _stamp_partitions(a: Dictionary, kind := "desk") -> void:
	for y in range(int(a["y0"]) + 2, int(a["y1"]) - 1, 2):
		var x := int(a["x0"]) + 2
		while x + 1 <= int(a["x1"]) - 2:
			_stamp([Vector2i(x, y), Vector2i(x + 1, y)], "#", kind)
			x += 4


func _stamp_racks(a: Dictionary, kind := "shelf") -> void:
	for x in range(int(a["x0"]) + 2, int(a["x1"]) - 1, 3):
		var cells: Array = []
		for y in range(int(a["y0"]) + 2, int(a["y1"]) - 1):
			cells.append(Vector2i(x, y))
		if cells.size() >= 2:
			_stamp(cells, "#", kind)


## Racks along the room's length (rows instead of columns).
func _stamp_racks_h(a: Dictionary, kind := "shelf") -> void:
	for y in range(int(a["y0"]) + 2, int(a["y1"]) - 1, 3):
		var cells: Array = []
		for x in range(int(a["x0"]) + 2, int(a["x1"]) - 1):
			cells.append(Vector2i(x, y))
		if cells.size() >= 3:
			cells.remove_at(cells.size() / 2)      # a gap to cut through
			var half := cells.size() / 2
			_stamp(cells.slice(0, half), "#", kind)
			_stamp(cells.slice(half), "#", kind)


## Blocks of `size` on a `step` grid (crates, slot islands, desks back to back).
func _stamp_islands(a: Dictionary, size: Vector2i, step: Vector2i, kind: String) -> void:
	for y in range(int(a["y0"]) + 2, int(a["y1"]) - size.y, step.y):
		for x in range(int(a["x0"]) + 2, int(a["x1"]) - size.x, step.x):
			var cells: Array = []
			for dy in size.y:
				for dx in size.x:
					cells.append(Vector2i(x + dx, y + dy))
			_stamp(cells, "#", kind)


## Something in each corner, a step in from the walls (planters, cabinets).
func _stamp_corners(a: Dictionary, kind: String) -> void:
	if int(a["x1"]) - int(a["x0"]) < 5 or int(a["y1"]) - int(a["y0"]) < 4:
		return
	for c in [Vector2i(int(a["x0"]) + 1, int(a["y0"]) + 1), Vector2i(int(a["x1"]) - 1, int(a["y0"]) + 1),
			Vector2i(int(a["x0"]) + 1, int(a["y1"]) - 1), Vector2i(int(a["x1"]) - 1, int(a["y1"]) - 1)]:
		_stamp([c], "#", kind)


## Display plinths in a ring round the middle of the room (a gallery walk).
func _stamp_ring(a: Dictionary, kind: String) -> void:
	var x0 := int(a["x0"]) + 2
	var x1 := int(a["x1"]) - 2
	var y0 := int(a["y0"]) + 2
	var y1 := int(a["y1"]) - 2
	if x1 - x0 < 2 or y1 - y0 < 2:
		_stamp_plinths(a, kind)
		return
	for x in range(x0, x1 + 1, 2):
		_stamp([Vector2i(x, y0)], "#", kind)
		_stamp([Vector2i(x, y1)], "#", kind)
	for y in range(y0 + 2, y1, 2):
		_stamp([Vector2i(x0, y)], "#", kind)
		_stamp([Vector2i(x1, y)], "#", kind)


func _stamp_plinths(a: Dictionary, kind := "plinth") -> void:
	for y in range(int(a["y0"]) + 2, int(a["y1"]) - 1, 3):
		for x in range(int(a["x0"]) + 2, int(a["x1"]) - 1, 3):
			_stamp([Vector2i(x, y)], "#", kind)


func _stamp_tables(a: Dictionary, kind := "slots") -> void:
	for y in range(int(a["y0"]) + 2, int(a["y1"]) - 1, 3):
		for x in range(int(a["x0"]) + 2, int(a["x1"]) - 2, 4):
			_stamp([Vector2i(x, y), Vector2i(x + 1, y)], "#", kind)


func _stamp_counter(a: Dictionary, kind := "counter") -> void:
	var y := int(a["y0"]) + 2
	var cells: Array = []
	for x in range(int(a["x0"]) + 2, int(a["x1"]) - 1):
		cells.append(Vector2i(x, y))
	if cells.size() >= 3:
		cells.remove_at(cells.size() / 2)   # a gap in the counter
		var half := cells.size() / 2
		_stamp(cells.slice(0, half), "#", kind)
		_stamp(cells.slice(half), "#", kind)


func _stamp_pit(a: Dictionary) -> void:
	var cells: Array = []
	for y in range(int(a["y0"]) + 2, int(a["y1"]) - 1):
		for x in range(int(a["x0"]) + 2, int(a["x1"]) - 2):
			cells.append(Vector2i(x, y))
	if cells.size() >= 4:
		_stamp(cells, "~")


# ---------------------------------------------------------------- output

func _patience() -> float:
	# the robber's time in the strongroom: in, crack, out, with a margin (s)
	return snappedf(clampf(float(T["crack"]) + 12.0 + SW * 1.2, 16.0, 45.0), 0.5)


func _emit() -> Dictionary:
	var rows: Array = []
	for y in H:
		rows.append("".join(PackedStringArray(g[y])))
	# talk hatches point at their guard's final index
	for d in devices:
		if d["kind"] == "talk_guard":
			var gi := -1
			for i in guards.size():
				if guards[i].get("talk", false):
					gi = i
			d["guard"] = gi
			var c: String = at(d["hatch"])
			legend[c]["guard"] = gi
	# keycard readers point at their card guard's final index
	var card_gi := {}
	for i in guards.size():
		if guards[i].has("card_id"):
			card_gi[guards[i]["card_id"]] = i
	for k in legend:
		if legend[k] is Dictionary and (legend[k] as Dictionary).has("card_id"):
			legend[k]["guard"] = int(card_gi.get(legend[k]["card_id"], 0))
	for d in devices:
		if d.has("card_id"):
			d["guard"] = int(card_gi.get(d["card_id"], 0))
	var gl: Array = []
	for gd in guards:
		var x: Dictionary = gd.duplicate(true)
		x.erase("talk")
		x.erase("card_id")
		gl.append(x)
	var st: Dictionary = STYLES[style]
	var name := "The %s %s" % [st["pre"][r(st["pre"].size())], st["post"][r(st["post"].size())]]
	var signs: Array = shuffle(st["signs"]).slice(0, 6)
	var par := par_loops(tier, crew)
	for d in devices:
		if d["kind"] == "dualkey_vault" and crew == 1:
			par += 1        # solo: a second key needs an echo of its own
	var timers := _timers()
	var hint := "Intel: " + "\n".join(PackedStringArray(intel_lines.slice(0, 3)))
	if hint == "Intel: ":
		hint = "Intel: a quiet building. The vault does the talking."
	var d := {
		"name": name, "hint": hint, "goal": GOAL, "theme": style, "signs": signs,
		"loop_seconds": timers[0], "police_seconds": timers[1],
		"max_loops": mini(par + int(T["spare"]), 1 + 12 / crew), "par": par, "par_solo": par, "grace": int(T.get("grace", 0)),
		"district": style,
		"map": rows, "legend": legend, "guards": gl, "cameras": cameras, "decor": _decor_list(),
		"gen": {"tier": tier, "seed": seed, "crew": crew, "loops": par, "devices": devices, "style": style,
			"rooms": areas.filter(func(a): return a["type"] == "room").size() + 3, "crack": float(T["crack"]),
			"police_min": float(T["police_min"]), "posts": posts.size(), "spawns": spawn_cells, "exits": exit_cells,
			"safe": safe_cell, "vault_door": vault_door, "w": W, "h": H, "gates": gate_b.size() + 1,
			"timers": timers, "spine": [2, int(xw[K]) + AW, yc0 + 1], "gate_x": gate_b.map(func(b): return int(xw[b]))},
	}
	d["hash"] = def_hash(d)
	return d


## Render-only furniture for Heist3D: [[x, y, kind, face_x, face_y], ...] (not hashed: the
## sim only reads the map, where every one of these cells is a wall).
func _decor_list() -> Array:
	var out: Array = []
	var all := decor.duplicate()
	all.merge(_wall_dressing())
	for c in all:
		if at(c) != "#":
			continue
		var f: Vector2i = all[c][1]
		out.append([c.x, c.y, String(all[c][0]), f.x, f.y])
	return out


## Wall-hugging set dressing per room purpose ("w:<kind>" decor: a Heist3D / PropLib wall
## prop on that wall face, sticking out less than a body's radius). Render only.
const WALL_DRESS := {
	"tellers": ["filing", "plant", "painting", "bench", "water", "atm", "clock", "filing"],
	"counting": ["filing", "cabinet", "atm", "lockers", "filing", "clock"],
	"office": ["filing", "cabinet", "plant", "painting", "water", "filing", "clock"],
	"security": ["lockers", "filing", "clock", "lockers", "extinguisher", "filing"],
	"records": ["filing", "filing", "cabinet", "lockers", "filing"],
	"archive": ["filing", "cabinet", "filing", "lockers", "cabinet"],
	"lounge": ["bench", "plant", "painting", "vending", "water", "plant", "painting"],
	"gallery": ["painting", "pedestal", "painting", "exhibit", "bench", "painting", "pedestal"],
	"display": ["pedestal", "painting", "pedestal", "painting", "exhibit"],
	"gaming": ["slot", "slot", "painting", "plant", "slot", "vending", "slot"],
	"warehouse": ["crate", "barrel", "pallet", "cylinders", "toolboard", "crate", "lockers", "pallet"],
	"store": ["crate", "barrel", "pallet", "filing", "crate"],
	"cold": ["crate", "barrel", "pallet", "crate"],
	"workshop": ["toolboard", "cylinders", "lockers", "crate", "toolboard", "barrel"],
	"monitors": ["filing", "lockers", "clock", "filing"],
	"control": ["filing", "lockers", "clock", "filing"],
	"dock": ["crate", "barrel", "pallet", "cylinders", "crate"],
}
const WALL_DRESS_STYLE := {
	"bank": ["plant", "painting", "bench", "filing", "clock", "water", "painting", "radiator"],
	"museum": ["painting", "pedestal", "bench", "painting", "plant", "cabinet", "painting"],
	"casino": ["slot", "painting", "plant", "bench", "slot", "painting", "vending"],
	"docks": ["crate", "barrel", "pallet", "lockers", "toolboard", "extinguisher", "crate"],
}
const WALL_DRESS_RATE := 74       # % of free wall faces dressed


## Every free inner wall face of every area (not a doorway, device, window or generated
## furniture) gets a prop most of the time. Coordinate-hashed, not drawn from the generator's
## random stream: the map, the solver and every other output stay exactly as they were.
func _wall_dressing() -> Dictionary:
	var out := {}
	for a in areas:
		if a["type"] == "passage":
			continue
		var kinds: Array = WALL_DRESS.get(String(a.get("purpose", "")), WALL_DRESS_STYLE.get(style, WALL_DRESS_STYLE["bank"]))
		var x0 := int(a["x0"])
		var x1 := int(a["x1"])
		var y0 := int(a["y0"])
		var y1 := int(a["y1"])
		var faces: Array = []
		for x in range(x0, x1 + 1):
			faces.append([Vector2i(x, y0 - 1), Vector2i(0, 1)])
			faces.append([Vector2i(x, y1 + 1), Vector2i(0, -1)])
		for y in range(y0, y1 + 1):
			faces.append([Vector2i(x0 - 1, y), Vector2i(1, 0)])
			faces.append([Vector2i(x1 + 1, y), Vector2i(-1, 0)])
		for fc in faces:
			var w: Vector2i = fc[0]
			var f: Vector2i = fc[1]
			if at(w) != "#" or decor.has(w) or wallish.has(w) or out.has(w) or not is_floor(w + f):
				continue
			var h := Level.h3(w.x * 4096 + w.y, "dress", seed & 0xffff) % 1000
			if h >= WALL_DRESS_RATE * 10:
				continue
			out[w] = ["w:" + String(kinds[h % kinds.size()]), f]
	return out


## Loop and police time from the floor plan: walking time along the routes at bot speed,
## stealth waits, the wheel and keypads, the tier's crack budget, and the tier's slack.
func _timers() -> Array:
	var dist := _bfs(spawn_cells[0])
	var v := 2.6           # tiles / s: a mix of sprinting and sneaking
	var vl := 1.9          # carrying the money bag
	var smart_n := 0
	for gd in guards:
		if gd.get("smart", false):
			smart_n += 1
	if smart_n > 0:
		v = 2.2
		vl = 1.6
	# when are the gates open? (ghosts walking to their posts)
	var t_open := 0.0
	for p in posts:
		t_open = maxf(t_open, float(dist.get(p, 40)) / v + 1.5)
	var d_safe := float(dist.get(safe_cell, 60))
	var t := maxf(d_safe / v, t_open + 4.0)
	for dv in devices:
		match str(dv["kind"]):
			"keypad_door": t += 4.0
			"shuttle_door": t += 4.0
			"twin_scanner": t += 6.0
			"keycard_reader": t += 8.0
			"mirror_relay": t += 2.0
			"wheel_vault": t += float(dv["spin"]) + 2.0
			"dualkey_vault": t += 5.0
			"talk_guard": t += 3.0
			"patrol_guard": t += 3.5
			"camera": t += 2.0
	var exit_d := float(_bfs(safe_cell).get(exit_cells[1], 60))
	var t_out := exit_d / vl
	for dv in devices:
		if dv["kind"] in ["patrol_guard", "camera"]:
			t_out += 2.5
	var crack := float(T["crack"])
	var loop := t + crack + 2.0 + t_out
	# (a generous first guess: the solver plays with these, then tune() sets the real clocks)
	var loop_s := int(ceil((loop * 1.6 + float(T["loop_slack"])) / 5.0) * 5.0)    # (x1.6: the human-model bot walks a lot)
	var police := snappedf(t_out * 2.0 + float(T["police_slack"]) + 8.0, 0.5)
	return [clampi(loop_s, 40, 315), clampf(police, 10.0, 127.5)]


## Walking distance (tiles) from a cell to every reachable cell, all doors open.
func _bfs(from: Vector2i) -> Dictionary:
	var dist := {from: 0}
	var q: Array = [from]
	var qi := 0
	while qi < q.size():
		var c: Vector2i = q[qi]
		qi += 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if dist.has(n) or not walk_ok(n):
				continue
			dist[n] = int(dist[c]) + 1
			q.append(n)
	return dist


# ---------------------------------------------------------------- static fairness checks

## Cheap checks every PC could run (the host also runs the solver, levelgen_solver.gd):
## everything needed is reachable, each gate really seals what lies behind it, and no
## post, spawn or console is ever in a guard's or camera's sight.
func _static_ok(d: Dictionary) -> bool:
	var lv := Level.new()
	lv.crew_size = crew
	lv.level_seed = seed
	lv.load_level(d)
	var ok := _check_reach(lv)
	if not ok:
		fail = "reach"
	if ok and not _check_gates(lv):
		ok = false
		fail = "gates"
	if ok and not _check_sight(lv):
		ok = false
		fail = "sight"
	if ok:
		# extraction (ExtractCheck): every valuable can be carried out, exits clear, hands, clocks.
		# (A room could lose its last doorway to later wall work and seal a bonus bar inside.)
		var ex: Array = ExtractCheck.check_level(lv)["issues"]
		if not ex.is_empty():
			ok = false
			fail = "extract"
			fail_kind = str(ex[0])
	lv.free()
	return ok


func _lv_bfs(lv: Level, from: Vector2i, blocked: Dictionary) -> Dictionary:
	var seen := {from: true}
	var q: Array = [from]
	var qi := 0
	while qi < q.size():
		var c: Vector2i = q[qi]
		qi += 1
		for dd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + dd
			if seen.has(n) or lv.tile_at(n) != Level.FLOOR or lv._solid.has(n) or blocked.has(n):
				continue
			seen[n] = true
			q.append(n)
	return seen


## The critical path's locks, in order (corridor gates, then the vault door).
func _gate_cells_all() -> Array:
	var out: Array = []
	var reg := registry()
	for dv in devices:
		if not str(reg.get(dv["kind"], {}).get("role", "")) in ["gate", "vault"]:
			continue
		if dv.has("door"):
			out.append([dv["door"]])
		elif dv.has("lasers"):
			out.append(dv["lasers"])
	return out


func _check_reach(lv: Level) -> bool:
	var blocked := {}
	for lk in lv.locks:
		blocked[lk["cell"]] = true       # key rooms are optional
	for dv in devices:
		if dv["kind"] == "secret_exit":
			blocked[dv["door"]] = true
	var seen := _lv_bfs(lv, spawn_cells[0], blocked)
	var need: Array = posts + protect + [safe_cell] + exit_cells
	for c in need:
		if not seen.has(c):
			return false
	for dv in devices:
		if dv.has("lever") and dv["kind"] in ["vent_lever", "ledge_lever"]:
			# the control room is only reachable through the vent
			if seen.has(dv["lever"]):
				return false
	return true


## Gate i closed (and every gate after it): nothing past it is reachable.
func _check_gates(lv: Level) -> bool:
	var gates := _gate_cells_all()
	for i in gates.size():
		var blocked := {}
		for j in range(i, gates.size()):
			for c in gates[j]:
				blocked[c] = true
		for lk in lv.locks:
			blocked[lk["cell"]] = true
		var seen := _lv_bfs(lv, spawn_cells[0], blocked)
		if seen.has(safe_cell):
			fail_kind = "leak@%d" % i
			return false
		# and every post that opens gate i is reachable with gates < i open
		var dv: Dictionary = devices[i] if i < devices.size() else {}
		for p in dv.get("posts", []):
			if not seen.has(p):
				fail_kind = "post@%d %s" % [i, dv["kind"]]
				return false
		for key in ["front", "stand", "behind"]:
			if dv.has(key) and not seen.has(dv[key]):
				fail_kind = "%s@%d %s" % [key, i, dv["kind"]]
				return false
	return true


func _check_sight(lv: Level) -> bool:
	for dr in lv.doors:
		dr["open"] = true
	var pts: Array = []
	for c in posts + protect:
		pts.append(Level.center(c))
	for dv in devices:
		if dv["kind"] == "talk_guard":
			pts.append(Level.center(dv["wait"]))
	for gi in lv.guards.size():
		var gd: Dictionary = lv.guards[gi]
		var cycle := int(2.0 * float(gd["total"]) / maxf(float(gd["speed"]), 0.01)) + 1
		if gd.has("sweep"):
			cycle = int(gd["period"]) + 1     # the Night Owl's gaze sweeps on its own clock
		var talk_guard := false
		for dv in devices:
			if dv["kind"] == "talk_guard" and int(dv["guard"]) == gi:
				talk_guard = true
		for k in range(0, maxi(cycle, 1), 5):
			var pose := lv.guard_pose(gd, k)
			for p in pts:
				# the minder may see the strongroom door's wait spot: that's what the chat is for
				if talk_guard and p == Level.center(_talk_wait()):
					continue
				if GuardTypes.sees(lv, gd, pose[0], DMath.angle(pose[1]), p, 0.15, 10.0):
					return false
	for cm in lv.cams:
		for k in 13:
			var ang := lerpf(float(cm["a0"]), float(cm["a1"]), k / 12.0)
			for p in pts:
				if lv._sees(cm["pos"], ang, float(cm["fov"]) + 0.1, float(cm["range"]) + 8.0, p):
					return false
	return true


func _talk_wait() -> Vector2i:
	return vault_door + Vector2i(-1, 0)
