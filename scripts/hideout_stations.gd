class_name HideoutStations
extends RefCounted
## The walkable hideout's stations (scripts/hideout_world.gd): where each one stands in the
## Print Shop, which hideout tab (scripts/hideout_ui.gd) it opens, and when it is unlocked.
## Presentation only: nothing here is read by the simulation.
##
## Coordinates are metres in the hideout's own world: X 0..16 (west -> east), Z 0..11
## (north wall -> south wall, the street door), Y up. "use" is where you stand to use it,
## "look" what the camera eases onto when its menu opens.

const HideoutUi := preload("res://scripts/hideout_ui.gd")
const EXIT := -2                  # the street door: starts the selected contract
const ROOM := Vector3(16.0, 3.6, 11.0)
const USE_RANGE := 1.3            # m from a station's use point
const SPAWN := Vector2(8.0, 8.4)  # just inside the street door, facing the boards

const LIST := [
	{"id": "contracts", "tab": HideoutUi.T_CONTRACTS, "name": "CONTRACTS", "verb": "Browse contracts",
		"use": Vector2(6.2, 1.55), "look": Vector3(6.2, 1.5, 0.0)},
	{"id": "jobs", "tab": HideoutUi.T_JOBS, "name": "JOB BOARD", "verb": "Daily, weekly and spree jobs",
		"use": Vector2(9.8, 1.55), "look": Vector3(9.8, 1.5, 0.0)},
	{"id": "intel", "tab": HideoutUi.T_INTEL, "name": "INTEL DESK", "verb": "Buy intel",
		"use": Vector2(8.0, 6.15), "look": Vector3(8.0, 0.78, 4.8)},
	{"id": "armory", "tab": HideoutUi.T_ARMORY, "name": "ARMORY", "verb": "Gadgets and loadout",
		"use": Vector2(1.45, 3.0), "look": Vector3(0.0, 1.25, 3.0)},
	{"id": "workshop", "tab": HideoutUi.T_WORKSHOP, "name": "WORKSHOP", "verb": "Tools and upgrades",
		"use": Vector2(1.75, 6.3), "look": Vector3(0.3, 1.0, 6.3)},
	{"id": "lab", "tab": HideoutUi.T_LAB, "name": "ECHO LAB", "verb": "Echo upgrades",
		"use": Vector2(13.0, 2.75), "look": Vector3(14.5, 1.15, 1.7)},
	{"id": "crew", "tab": HideoutUi.T_CREW, "name": "CREW BOARD", "verb": "Perks",
		"use": Vector2(14.55, 5.6), "look": Vector3(16.0, 1.5, 5.6)},
	{"id": "wardrobe", "tab": HideoutUi.T_WARDROBE, "name": "WARDROBE", "verb": "Try on looks",
		"use": Vector2(5.7, 9.65), "look": Vector3(5.7, 1.1, 11.0)},
	{"id": "fence", "tab": HideoutUi.T_FENCE, "name": "THE FENCE", "verb": "Sell gear",
		"use": Vector2(13.4, 8.05), "look": Vector3(13.4, 1.05, 9.6)},
	{"id": "exit", "tab": EXIT, "name": "STREET DOOR", "verb": "Start the heist",
		"use": Vector2(8.0, 10.05), "look": Vector3(8.0, 1.2, 11.0)},
]

## Furniture footprints (x0, z0, x1, z1) the player can't walk through.
const BLOCKS := [
	Rect2(0.0, 0.0, 2.9, 1.8),       # the old printing press
	Rect2(3.3, 0.0, 1.5, 0.62),      # type cases
	Rect2(6.62, 4.05, 2.76, 1.5),    # the intel table
	Rect2(0.0, 1.85, 0.58, 2.3),     # armory cabinet
	Rect2(0.0, 5.35, 0.98, 1.9),     # workshop bench
	Rect2(13.75, 0.75, 1.75, 1.85),  # the echo tank and its pipes
	Rect2(12.1, 8.85, 3.9, 2.15),    # the fence's counter and back room
	Rect2(1.3, 9.85, 2.7, 1.15),     # sofa
	Rect2(2.05, 8.35, 1.2, 0.75),    # coffee table
	Rect2(0.0, 7.85, 0.6, 1.5),      # record sideboard
	Rect2(4.4, 10.4, 2.6, 0.6),      # wardrobe rail + mirror
	Rect2(9.3, 10.55, 2.0, 0.45),    # trophy shelf
	Rect2(4.12, 4.62, 0.36, 0.36),   # columns
	Rect2(11.52, 4.62, 0.36, 0.36),
	Rect2(15.2, 9.6, 0.8, 1.4),
	Rect2(10.9, 0.0, 0.7, 0.55),     # paper pallet
	Rect2(0.0, 10.3, 0.9, 0.7),      # floor lamp + plant
	Rect2(15.3, 3.3, 0.7, 0.8),      # plant by the crew board
]


static func by_id(id: String) -> Dictionary:
	for s in LIST:
		if s["id"] == id:
			return s
	return {}


static func for_tab(tab: int) -> Dictionary:
	for s in LIST:
		if int(s["tab"]) == tab:
			return s
	return {}


## A station is locked exactly when its hideout tab is: the same rule the tab menu draws
## its locks with (hideout_ui.gd _draw_tabs / the Echo Lab page), so the world and the
## menu always agree. If progression data gains more tab gates, route both through here.
static func tab_locked(tab: int, prog) -> bool:
	return prog != null and tab == HideoutUi.T_LAB and prog.rank() < Progression.LAB_RANK


static func rank_needed(st: Dictionary) -> int:
	return Progression.LAB_RANK if int(st["tab"]) == HideoutUi.T_LAB else 0


static func locked(st: Dictionary, prog) -> bool:
	return tab_locked(int(st["tab"]), prog)


static func lock_text(st: Dictionary) -> String:
	return "Unlocks at Crew Rank %d" % rank_needed(st)


## The station whose use point is nearest `p` within USE_RANGE ({} if none).
static func nearest(p: Vector2) -> Dictionary:
	var best := {}
	var bd := USE_RANGE
	for s in LIST:
		var d := p.distance_to(s["use"])
		if d < bd:
			bd = d
			best = s
	return best


## Pushes a circle of radius r at p out of the walls and furniture.
static func collide(p: Vector2, r := 0.3) -> Vector2:
	for i in 2:
		for b: Rect2 in BLOCKS:
			var q := Vector2(clampf(p.x, b.position.x, b.end.x), clampf(p.y, b.position.y, b.end.y))
			var d := p - q
			var l := d.length()
			if l < r:
				if l > 0.0001:
					p = q + d / l * r
				else:
					# centre inside the box: out through the nearest side
					var outs := [p.x - b.position.x, b.end.x - p.x, p.y - b.position.y, b.end.y - p.y]
					var k := outs.find(outs.min())
					p = [Vector2(b.position.x - r, p.y), Vector2(b.end.x + r, p.y), Vector2(p.x, b.position.y - r),
						Vector2(p.x, b.end.y + r)][k]
		p = p.clamp(Vector2(r, r), Vector2(ROOM.x - r, ROOM.z - r))
	return p
