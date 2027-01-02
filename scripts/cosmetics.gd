class_name Cosmetics
extends RefCounted
## Wardrobe items (bought with your Personal Cut) and who wears what.
##
## Visual only: nothing here is ever read by the simulation or folded into the world
## hash. Each player's equipped outfit travels to the other PCs in the lobby / seats info
## (Net.seat_style), never in a sim command. Your ghosts wear your outfit.
##
## An outfit is a Dictionary slot -> item id: {"color", "body", "hat", "mask", "mitt", "back", "trail"}.
## Loaf.build() (through Cute.thief()) reads the resolved look (outfit_look()). The colour is the
## player's own choice (free) and is theirs everywhere: body, name, markers (apply_colours()). The
## plain clothes are in that colour; the fancy outfits bring their own.

const SLOTS := ["color", "body", "hat", "mask", "mitt", "back", "trail"]
const SLOT_NAMES := {"color": "COLOUR", "hat": "HATS", "mask": "FACE", "body": "OUTFITS", "mitt": "PAWS", "back": "BACK", "trail": "TRAIL"}
const DEFAULT := {"color": "color_any", "hat": "beanie", "mask": "band", "body": "stripes", "mitt": "mitt_classic", "back": "back_none", "trail": "trail_echo"}

## Trophy hats ("trophy": a trophies.gd id) are owned while that trophy is on the hideout's
## shelf (Progression.owns_cosmetic); they are never sold.
## price 0 = everyone owns it. "col": the swatch (and the item's main colour); "col2": its accent.
## "kind" picks the builder in Cute (hats / masks / patterns / mittens / back accessories).
const ITEMS := [
	# ---- your colour (free; "any": whichever your seat in the crew has)
	{"id": "color_any", "slot": "color", "name": "Surprise Me", "price": 0, "kind": "any", "col": Color(0, 0, 0, 0),
		"desc": "The crew hands you a colour nobody else has."},
	{"id": "color_red", "slot": "color", "name": "Ketchup", "price": 0, "kind": "color", "col": Color(0.93, 0.27, 0.27), "desc": "Red. Hides the evidence of lunch."},
	{"id": "color_orange", "slot": "color", "name": "Traffic Cone", "price": 0, "kind": "color", "col": Color(0.98, 0.55, 0.2), "desc": "Orange. People walk around you."},
	{"id": "color_yellow", "slot": "color", "name": "Mustard", "price": 0, "kind": "color", "col": Color(0.96, 0.8, 0.22), "desc": "Yellow. Goes with Ketchup."},
	{"id": "color_lime", "slot": "color", "name": "Slime", "price": 0, "kind": "color", "col": Color(0.62, 0.85, 0.25), "desc": "Lime green. Do not touch."},
	{"id": "color_green", "slot": "color", "name": "Pickle", "price": 0, "kind": "color", "col": Color(0.2, 0.66, 0.38), "desc": "Green. Slightly sour."},
	{"id": "color_teal", "slot": "color", "name": "Toothpaste", "price": 0, "kind": "color", "col": Color(0.25, 0.8, 0.78), "desc": "Teal. Minty fresh."},
	{"id": "color_blue", "slot": "color", "name": "Jeans", "price": 0, "kind": "color", "col": Color(0.25, 0.5, 0.95), "desc": "Blue. Works with everything."},
	{"id": "color_purple", "slot": "color", "name": "Grape Soda", "price": 0, "kind": "color", "col": Color(0.58, 0.38, 0.93), "desc": "Purple. A bit fizzy."},
	{"id": "color_pink", "slot": "color", "name": "Bubblegum", "price": 0, "kind": "color", "col": Color(0.98, 0.5, 0.74), "desc": "Pink. Sticks to shoes."},
	{"id": "color_brown", "slot": "color", "name": "Gravy", "price": 0, "kind": "color", "col": Color(0.6, 0.4, 0.26), "desc": "Brown. Warm and filling."},
	{"id": "color_white", "slot": "color", "name": "Mayo", "price": 0, "kind": "color", "col": Color(0.93, 0.92, 0.88), "desc": "White. Stains at once."},
	{"id": "color_black", "slot": "color", "name": "Burnt Toast", "price": 0, "kind": "color", "col": Color(0.3, 0.3, 0.35), "desc": "Nearly black. Very sneaky, in theory."},
	# ---- hats
	{"id": "beanie", "slot": "hat", "name": "Crew Beanie", "price": 0, "kind": "beanie", "col": Color(0, 0, 0, 0),
		"desc": "The ribbed knit beanie in your crew colour, with the little pompom."},
	{"id": "beanie_cherry", "slot": "hat", "name": "Beanie: Cherry", "price": 220, "kind": "beanie",
		"col": Color(0.86, 0.2, 0.25), "col2": Color(0.98, 0.93, 0.88), "desc": "A cherry-red knit with a cream cuff."},
	{"id": "beanie_mint", "slot": "hat", "name": "Beanie: Mint", "price": 220, "kind": "beanie",
		"col": Color(0.5, 0.86, 0.72), "col2": Color(0.98, 0.97, 0.92), "desc": "Fresh mint knit, cream cuff."},
	{"id": "beanie_lemon", "slot": "hat", "name": "Beanie: Lemon", "price": 220, "kind": "beanie",
		"col": Color(1.0, 0.84, 0.3), "col2": Color(0.98, 0.95, 0.86), "desc": "A sunny yellow knit for daylight jobs."},
	{"id": "beanie_midnight", "slot": "hat", "name": "Beanie: Midnight", "price": 260, "kind": "beanie",
		"col": Color(0.16, 0.18, 0.3), "col2": Color(0.36, 0.4, 0.62), "desc": "Navy knit, periwinkle cuff. Very quiet."},
	{"id": "beret", "slot": "hat", "name": "Beret", "price": 380, "kind": "beret",
		"col": Color(0.13, 0.12, 0.15), "col2": Color(0.09, 0.08, 0.1), "desc": "Worn at an angle. For the crew's art lover."},
	{"id": "bucket_hat", "slot": "hat", "name": "Bucket Hat", "price": 420, "kind": "bucket",
		"col": Color(0.78, 0.7, 0.52), "col2": Color(0.55, 0.47, 0.33), "desc": "Soft canvas, sloping brim, sand colour."},
	{"id": "cap", "slot": "hat", "name": "Ball Cap", "price": 360, "kind": "cap",
		"col": Color(0.2, 0.36, 0.74), "col2": Color(0.97, 0.95, 0.9), "desc": "Six panels, a curved bill and a cream button."},
	{"id": "cat_beanie", "slot": "hat", "name": "Cat-Ear Beanie", "price": 560, "kind": "cat",
		"col": Color(0.25, 0.24, 0.3), "col2": Color(1.0, 0.68, 0.74), "desc": "Two more ears, in case the first two miss something."},
	{"id": "headphones", "slot": "hat", "name": "Headphones", "price": 620, "kind": "phones",
		"col": Color(0.98, 0.6, 0.3), "col2": Color(0.2, 0.2, 0.24), "desc": "Chunky tangerine cans over your beanie. Heist playlist on."},
	{"id": "cone", "slot": "hat", "name": "Traffic Cone", "price": 0, "kind": "cone",
		"col": Color(1.0, 0.42, 0.08), "col2": Color(0.97, 0.97, 0.97), "desc": "Found it. It's yours now."},
	{"id": "pot", "slot": "hat", "name": "Cooking Pot", "price": 400, "kind": "pot",
		"col": Color(0.62, 0.66, 0.72), "col2": Color(0.12, 0.12, 0.15), "desc": "A helmet, if nobody asks about the soup."},
	{"id": "bow", "slot": "hat", "name": "Enormous Bow", "price": 320, "kind": "bow",
		"col": Color(0.96, 0.25, 0.5), "col2": Color(0.75, 0.12, 0.34), "desc": "You are a present."},
	# ---- masks
	{"id": "band", "slot": "mask", "name": "Just My Face", "price": 0, "kind": "band", "col": Color(0.2, 0.16, 0.21),
		"desc": "Raccoons are born with the mask on. Handy."},
	{"id": "domino", "slot": "mask", "name": "Domino Mask", "price": 340, "kind": "domino",
		"col": Color(0.1, 0.09, 0.12), "col2": Color(0.62, 0.2, 0.42), "desc": "Your mask, but plum with a ribbon edge. Mysterious."},
	{"id": "bandana", "slot": "mask", "name": "Bandana Mask", "price": 300, "kind": "bandana",
		"col": Color(0.8, 0.16, 0.2), "col2": Color(0.98, 0.94, 0.88), "desc": "Polka-dot cotton with big floppy tails."},
	{"id": "visor", "slot": "mask", "name": "Tech Visor", "price": 480, "kind": "visor",
		"col": Color(0.88, 0.9, 0.95), "col2": Color(0.35, 0.95, 1.0), "desc": "Pearl-white band, a glowing brow light, tiny side pods."},
	{"id": "shades", "slot": "mask", "name": "Shades", "price": 300, "kind": "shades",
		"col": Color(0.05, 0.05, 0.07), "desc": "Dark glasses. Nobody can tell where you look. Nor can you."},
	{"id": "disguise", "slot": "mask", "name": "Foolproof Disguise", "price": 0, "kind": "disguise",
		"col": Color(0.2, 0.12, 0.08), "col2": Color(0.05, 0.05, 0.07), "desc": "Glasses, a big nose and a moustache. Who is this raccoon?"},
	{"id": "eyepatch", "slot": "mask", "name": "Eye Patch", "price": 260, "kind": "patch",
		"col": Color(0.07, 0.06, 0.08), "desc": "The eye is fine. It just looked the wrong way."},
	# ---- clothes: these are in your colour...
	{"id": "stripes", "slot": "body", "name": "Stripes", "price": 0, "kind": "stripes", "col": Color(0.96, 0.94, 0.88),
		"desc": "Bold cream stripes. A classic."},
	{"id": "pinstripe", "slot": "body", "name": "Pinstripe", "price": 280, "kind": "pinstripe", "col": Color(0.96, 0.94, 0.88),
		"desc": "Twice the stripes, half the width. Tailored."},
	{"id": "dots", "slot": "body", "name": "Polka Dots", "price": 320, "kind": "dots", "col": Color(0.96, 0.94, 0.88),
		"desc": "Cream dots all over. Impossible to take seriously."},
	{"id": "solid", "slot": "body", "name": "Solid Vinyl", "price": 240, "kind": "solid", "col": Color(0.6, 0.6, 0.66),
		"desc": "One glossy colour. The designer-toy look."},
	{"id": "camo", "slot": "body", "name": "Camo", "price": 400, "kind": "camo", "col": Color(0.3, 0.32, 0.24),
		"desc": "Soft blobs in three shades of your colour."},
	{"id": "box", "slot": "body", "name": "Cardboard Box", "price": 0, "kind": "box", "own": true, "col": Color(0.74, 0.56, 0.36), "col2": Color(0.45, 0.32, 0.18),
		"desc": "It says NOT A THIEF on it. What more do they want?"},
	# ...and these bring their own colours
	{"id": "holiday", "slot": "body", "name": "Holiday Shirt", "price": 300, "kind": "holiday", "own": true, "col": Color(0.05, 0.62, 0.66), "col2": Color(1.0, 0.45, 0.5),
		"desc": "Flowers everywhere. On holiday from what?"},
	{"id": "suit", "slot": "body", "name": "Very Good Suit", "price": 520, "kind": "suit", "own": true, "col": Color(0.13, 0.15, 0.24), "col2": Color(0.8, 0.1, 0.15),
		"desc": "The tie is too short. Nobody has told you."},
	{"id": "hivis", "slot": "body", "name": "Hi-Vis Vest", "price": 340, "kind": "hivis", "own": true, "col": Color(0.3, 0.33, 0.42), "col2": Color(0.8, 1.0, 0.1),
		"desc": "Walk in like you work here. Nobody questions a vest."},
	{"id": "prison", "slot": "body", "name": "Prison Stripes", "price": 280, "kind": "prison", "own": true, "col": Color(0.92, 0.92, 0.92), "col2": Color(1.0, 0.55, 0.15),
		"desc": "From last time. Still fits."},
	{"id": "dungarees", "slot": "body", "name": "Dungarees", "price": 360, "kind": "dungarees", "own": true, "col": Color(0.9, 0.25, 0.25), "col2": Color(0.16, 0.3, 0.6),
		"desc": "A big pocket for a small brain."},
	{"id": "pyjamas", "slot": "body", "name": "Moon Pyjamas", "price": 320, "kind": "pyjamas", "own": true, "col": Color(0.42, 0.36, 0.78), "col2": Color(1.0, 0.92, 0.55),
		"desc": "The job was late. You came as you were."},
	{"id": "hero", "slot": "body", "name": "Hero Suit", "price": 540, "kind": "hero", "own": true, "col": Color(0.16, 0.36, 0.86), "col2": Color(1.0, 0.8, 0.15),
		"desc": "Steals from everybody, gives to yourself."},
	{"id": "banana", "slot": "body", "name": "Banana", "price": 640, "kind": "banana", "own": true, "col": Color(1.0, 0.82, 0.14), "col2": Color(0.8, 0.55, 0.08),
		"desc": "A whole banana. Comes with its own hat."},
	{"id": "shark", "slot": "body", "name": "Shark", "price": 680, "kind": "shark", "own": true, "col": Color(0.33, 0.47, 0.62), "col2": Color(0.95, 0.96, 0.97),
		"desc": "Being eaten by a shark, all day long. Comes with its own fin."},
	# ---- mittens
	{"id": "mitt_classic", "slot": "mitt", "name": "Bare Paws", "price": 0, "kind": "mitt", "col": Color(0.2, 0.16, 0.21),
		"desc": "Your own two paws. Prints everywhere."},
	{"id": "mitt_knit", "slot": "mitt", "name": "Knit Mittens", "price": 260, "kind": "knit", "col": Color(0.86, 0.3, 0.32),
		"col2": Color(0.98, 0.94, 0.88), "desc": "Ribbed red knit with a cream cuff."},
	{"id": "mitt_jet", "slot": "mitt", "name": "Jet Mittens", "price": 240, "kind": "jet", "col": Color(0.035, 0.035, 0.045),
		"col2": Color(0.95, 0.74, 0.34), "desc": "Glossy jet black with a polished gold cuff. Leaves no prints."},
	{"id": "mitt_lemon", "slot": "mitt", "name": "Lemon Mittens", "price": 200, "kind": "mitt", "col": Color(1.0, 0.86, 0.36),
		"desc": "Bright yellow, so your crew sees you wave."},
	{"id": "boxing", "slot": "mitt", "name": "Boxing Gloves", "price": 420, "kind": "boxing", "col": Color(0.9, 0.12, 0.14),
		"desc": "Much too big to steal with. Great for shoving."},
	# ---- back accessory
	{"id": "back_none", "slot": "back", "name": "Nothing", "price": 0, "kind": "none", "col": Color(0, 0, 0, 0),
		"desc": "Travel light."},
	{"id": "duffel", "slot": "back", "name": "Mini Duffel", "price": 450, "kind": "duffel",
		"col": Color(0.24, 0.3, 0.42), "col2": Color(0.95, 0.78, 0.36), "desc": "A tiny navy duffel with gold trim. Room for one sandwich."},
	{"id": "jetpack", "slot": "back", "name": "Toy Jetpack", "price": 650, "kind": "jetpack",
		"col": Color(0.96, 0.95, 0.92), "col2": Color(0.92, 0.3, 0.3), "desc": "Two candy-red tanks and plastic flames. Does not fly."},
	{"id": "cape", "slot": "back", "name": "Red Cape", "price": 480, "kind": "cape",
		"col": Color(0.88, 0.12, 0.16), "col2": Color(1.0, 0.8, 0.25), "desc": "Does not fly either."},
	{"id": "duck", "slot": "back", "name": "Duck Ring", "price": 560, "kind": "duck",
		"col": Color(1.0, 0.8, 0.14), "col2": Color(1.0, 0.45, 0.1), "desc": "In case the vault floods."},
	# ---- echo trail (your ghosts' glow and path)
	{"id": "trail_echo", "slot": "trail", "name": "Echo Blue", "price": 0, "kind": "trail", "col": Color(0.55, 0.85, 1.0),
		"desc": "The standard time-echo shimmer."},
	{"id": "trail_amber", "slot": "trail", "name": "Amber Echo", "price": 260, "kind": "trail", "col": Color(1.0, 0.72, 0.3),
		"desc": "Your echoes glow warm gold."},
	{"id": "trail_rose", "slot": "trail", "name": "Rose Echo", "price": 260, "kind": "trail", "col": Color(1.0, 0.5, 0.72),
		"desc": "A soft pink shimmer."},
	{"id": "trail_lime", "slot": "trail", "name": "Lime Echo", "price": 260, "kind": "trail", "col": Color(0.62, 1.0, 0.42),
		"desc": "Radioactive. Very visible on the tablet."},
	# ---- earned in the game modes, never sold (modes.gd EARNED: mastery stars, dailies, weeklies, sprees)
	{"id": "beanie_gold", "slot": "hat", "name": "Gold Beanie", "price": 1, "earn": true, "kind": "beanie",
		"col": Color(0.98, 0.76, 0.28), "col2": Color(0.55, 0.36, 0.1), "desc": "For crews who master their jobs (6 mastery stars)."},
	{"id": "domino_master", "slot": "mask", "name": "Mastermind Domino", "price": 1, "earn": true, "kind": "domino",
		"col": Color(0.95, 0.74, 0.3), "col2": Color(0.18, 0.12, 0.05), "desc": "Gold leaf. 15 mastery stars."},
	{"id": "trail_gold", "slot": "trail", "name": "Daily Gold Echo", "price": 1, "earn": true, "kind": "trail",
		"col": Color(1.0, 0.86, 0.4), "desc": "Your echoes shine gold. Clear 3 Daily Jobs."},
	{"id": "duffel_weekly", "slot": "back", "name": "Weekly Duffel", "price": 1, "earn": true, "kind": "duffel",
		"col": Color(0.5, 0.3, 0.72), "col2": Color(0.98, 0.84, 0.4), "desc": "A violet duffel. Crack a Weekly Heist."},
	{"id": "mitt_spree", "slot": "mitt", "name": "Spree Mittens", "price": 1, "earn": true, "kind": "knit",
		"col": Color(0.95, 0.42, 0.42), "col2": Color(0.2, 0.2, 0.24), "desc": "Red knit with a black cuff. Finish a Crime Spree."},
	{"id": "trail_violet", "slot": "trail", "name": "Violet Echo", "price": 300, "kind": "trail", "col": Color(0.7, 0.5, 1.0),
		"desc": "Deep violet, like a paradox."},
	# ---- trophy hats: unlocked by a trophy on the hideout's shelf (trophies.gd), never sold
	{"id": "hat_party", "slot": "hat", "name": "Party Cone", "price": 1, "earn": true, "trophy": "first_score", "kind": "party",
		"col": Color(0.98, 0.45, 0.6), "col2": Color(1.0, 0.86, 0.36), "desc": "Striped paper cone, fluffy pompom. Party time!"},
	{"id": "hat_antenna", "slot": "hat", "name": "Boppers", "price": 1, "earn": true, "trophy": "graduate", "kind": "antenna",
		"col": Color(0.3, 0.3, 0.36), "col2": Color(0.55, 1.0, 0.6), "desc": "Two springy boppers with glowing tips."},
	{"id": "hat_propeller", "slot": "hat", "name": "Propeller Cap", "price": 1, "earn": true, "trophy": "casing", "kind": "propeller",
		"col": Color(0.3, 0.6, 0.95), "col2": Color(1.0, 0.82, 0.3), "desc": "A little propeller that whirrs as you run."},
	{"id": "hat_chef", "slot": "hat", "name": "Chef Hat", "price": 1, "earn": true, "trophy": "pro", "kind": "chef",
		"col": Color(0.98, 0.97, 0.95), "col2": Color(0.9, 0.9, 0.92), "desc": "A puffy white toque. Now you're cooking."},
	{"id": "hat_top", "slot": "hat", "name": "Top Hat", "price": 1, "earn": true, "trophy": "mastermind", "kind": "top",
		"col": Color(0.12, 0.11, 0.14), "col2": Color(0.86, 0.28, 0.36), "desc": "A small velvet top hat with a ruby band."},
	{"id": "hat_crown", "slot": "hat", "name": "Crown", "price": 1, "earn": true, "trophy": "legend", "kind": "crown",
		"col": Color(1.0, 0.78, 0.3), "col2": Color(0.92, 0.25, 0.35), "desc": "A tiny gold crown with jewels. Legendary."},
	{"id": "hat_flower", "slot": "hat", "name": "Flower Crown", "price": 1, "earn": true, "trophy": "first_star", "kind": "flower",
		"col": Color(1.0, 0.62, 0.74), "col2": Color(0.5, 0.78, 0.42), "desc": "A ring of little blossoms. Superstar."},
	{"id": "hat_halo", "slot": "hat", "name": "Halo", "price": 1, "earn": true, "trophy": "silent", "kind": "halo",
		"col": Color(1.0, 0.88, 0.5), "col2": Color(1.0, 0.95, 0.75), "desc": "A soft glowing ring. Innocent, obviously."},
]

## Who wears what this session: seat letter -> outfit (set by Progression from the save
## and from the seats info). Read by the 3D view only.
static var seat_outfits := {}


static func item(id: String) -> Dictionary:
	for it in ITEMS:
		if it["id"] == id:
			return it
	return {}


static func items_in(slot: String) -> Array:
	return ITEMS.filter(func(it): return it["slot"] == slot).map(func(it): return item(it["id"]))


## Purchasable items (the defaults are free and always owned).
static func for_sale() -> Array:
	return ITEMS.filter(func(it): return int(it["price"]) > 0 and not it.get("earn", false))


## A clean outfit: every slot present, unknown ids (or ids in the wrong slot) replaced by
## the default. `owned` (optional) also drops items not owned.
static func sanitize(o, owned = null) -> Dictionary:
	var out := DEFAULT.duplicate()
	if not (o is Dictionary):
		return out
	for s in SLOTS:
		var id = o.get(s, "")
		if not (id is String):
			continue
		var it := item(id)
		if it.is_empty() or it["slot"] != s:
			continue
		if owned is Dictionary and int(it["price"]) > 0 and not owned.has(id):
			continue
		out[s] = id
	return out


## The resolved look for Cute.thief(): slot -> the item's builder kind and colours.
static func outfit_look(o: Dictionary) -> Dictionary:
	var clean := sanitize(o)
	var look := {}
	for s in SLOTS:
		var it := item(clean[s])
		look[s] = it["kind"]
		look[s + "_col"] = it.get("col", Color(0, 0, 0, 0))
		look[s + "_col2"] = it.get("col2", Color(0, 0, 0, 0))
	look["trail"] = item(clean["trail"])["col"]
	return look


static func is_default(o: Dictionary) -> bool:
	return sanitize(o) == DEFAULT


## The look for a seat this session ({} = the classic look).
static func look_of(player: String) -> Dictionary:
	var o = seat_outfits.get(player, {})
	if o.is_empty() or is_default(o):
		return {}
	return outfit_look(o)


## Everybody's chosen colour, everywhere the seat's colour shows (Gfx.PLAYER over the palette's).
static func apply_colours() -> void:
	var base: Dictionary = Palette.set_for(Palette.mode)["PLAYER"]
	for s in base:
		var it := item(sanitize(seat_outfits.get(s, {}))["color"])
		Gfx.PLAYER[s] = it["col"] if it["kind"] == "color" else base[s]


## The colour of a seat's echoes on the tablet and their dotted paths (`fallback` if default).
static func trail_of(player: String, fallback: Color) -> Color:
	var o = seat_outfits.get(player, {})
	var id: String = sanitize(o)["trail"]
	if id == DEFAULT["trail"]:
		return fallback
	return Gfx.PLAYER.get(player, Color.WHITE).lerp(item(id)["col"], 0.7)
