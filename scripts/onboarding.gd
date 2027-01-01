class_name Onboarding
extends RefCounted
## Onboarding content and the data hooks behind it (design pass 2, docs/CHANGELOG_DESIGN.md).
## Pure data + pure functions: nothing here touches the simulation, so it is safe online.
##   - COACH: a one-time coach card for every mechanic, guard type and gadget. new_cards()
##     lists the ones a briefing shows for the first time (Progression.coach_seen remembers).
##   - tutorial_beat(): the guided echo tutorial on training heist 1 (3-4 scripted beats).
##   - fail_info(): per-cause advice and the culprit's position for the fail card's
##     "show on map" marker.
##   - is_idle(): a loop that did nothing is not recorded as an echo (game._end_loop).
## The UI agent draws all of it (hud.gd / hideout_ui.gd); this file only provides the data.

## id -> {"title", "rule"}: one line each, plain words, in the game's voice.
const COACH := {
	# ---- devices
	"plate": {"title": "Pressure plate", "rule": "Opens its door only while someone stands on it. An echo counts."},
	"button": {"title": "Timer button", "rule": "Press it and its door stays open for a few seconds."},
	"lever": {"title": "Lever", "rule": "Flip it on and it stays on. A spring lever only works while held."},
	"shuttle": {"title": "Shuttle switches", "rule": "Two timer switches that only work in turn. Someone has to keep pacing between them."},
	"laser": {"title": "Laser beam", "rule": "Touch it and the alarm goes. Its switch, a plate or a breaker turns it off."},
	"grid_laser": {"title": "Laser grid", "rule": "A gate's full-height grid: no grapple over it, and EMP can't touch it. Find its switch."},
	"keypad": {"title": "Keypad", "rule": "The code is split: half on a screen, half on a sticky note. Two wrong codes call the police."},
	"dualkey": {"title": "Dual keys", "rule": "Both keys must turn within half a second. Turn one with your echo."},
	"wheel": {"title": "Vault wheel", "rule": "Needs several hands on its spokes at once, held until it latches."},
	"vent": {"title": "Leg-up vent", "rule": "One crewmate braces under it (hold E), the other climbs in. Inside, nobody sees you."},
	"ledge": {"title": "Boost ledge", "rule": "Too high to climb alone. One crouches at its foot (hold E), the other vaults over. An echo can crouch for you."},
	"deadman": {"title": "Dead-man plate", "rule": "Once someone stands on it, leaving it empty trips the alarm."},
	"talk": {"title": "Small talk", "rule": "Hold E at the hatch facing the guard: he chats and ignores you, until he gets bored."},
	"crate": {"title": "Heavy crate", "rule": "Two people hold E on opposite sides to carry it. It blocks sight."},
	"secret": {"title": "Something hidden", "rule": "A seam, a scratch or a draft in a wall hides a way through. Look closely."},
	"key": {"title": "Key and lock", "rule": "Carry the key to its door and press E. Keys can be thrown."},
	"terminal": {"title": "Security terminal", "rule": "While a crewmate stands here, the safe cracker sees the sweet spots."},
	"mirror": {"title": "Mirror relay", "rule": "Hold E by the spring mirror to bend the beam into its receiver. Keep out of the beam."},
	"twin": {"title": "Twin palm scanner", "rule": "The same person must palm both panels at once: you, and your echo."},
	"keycard": {"title": "Keycard reader", "rule": "The guard keeps the card on his back. Hold E right behind him to lift it."},
	"tape": {"title": "Tape loop", "rule": "Hold E at the terminal and its cameras replay old footage for a while."},
	"breaker": {"title": "Breaker", "rule": "Flip the fuses the fuse map lights up for a power cut. The map is never by the box."},
	"relay": {"title": "Relay chain", "rule": "Press the switches in order, each within a moment of the last. Far apart: bring echoes."},
	"radio": {"title": "Radio lure", "rule": "Switch it on and nearby guards walk over to turn it off."},
	"mail_chute": {"title": "Mail belt", "rule": "Drop the loot on the belt and it rides to the front desk."},
	"cryptex": {"title": "Cryptex vault", "rule": "Each ring must sit at its notch at once: one body per ring. The sight window shows the notches."},
	"scale": {"title": "Floor scale", "rule": "The strongroom floor weighs what walks on it. Too heavy and it calls the police."},
	"camera": {"title": "Camera", "rule": "Its cone fills a meter: '?' while it watches, '!' when it has you. Tape loops and switches blind it."},
	# ---- guards
	"guard": {"title": "Night guard", "rule": "Walks a fixed beat. Being seen fills his meter ('?'); full means cuffs ('!')."},
	"smart_guard": {"title": "Curious guard", "rule": "Comes to look at noises and at anyone he half-saw."},
	"sleepy": {"title": "Snoozer", "rule": "Naps on a timer where he stands. Running near him wakes him."},
	"hound": {"title": "Sniffer", "rule": "Follows fresh scent trails, your echoes' too. Smoke wipes them."},
	"pup": {"title": "Guard pup", "rule": "A quick little patroller. It hears noise and follows your fresh footsteps, not your echoes'. Smoke wipes the trail."},
	"chief": {"title": "Radio Chief", "rule": "Whatever he hears, his whole crew comes to look. Jam his radio."},
	"drone": {"title": "Lamp drone", "rule": "Flies a route and sees a pool of light ahead. Deaf. EMP drops it."},
	"watcher": {"title": "Night Owl", "rule": "A long sweeping gaze. Hates seeing double: you and your echo."},
	"cat": {"title": "Night Cat", "rule": "Only sees what moves: freeze in its gaze and it looks right past you. It chases any laser dot it sees."},
	# ---- gadget coach lines (the rest come from gadgets.gd)
	"laser_pointer": {"title": "Laser Pointer", "rule": "Point the red dot where a Night Cat can see it and steer it away by turning. Your echo points it again next loop, while you sneak past."},
	# ---- rules everyone meets
	"sprint": {"title": "Sprinting is loud", "rule": "Guards hear a sprint 4 tiles away. No sprinting with the money bag or gold. Stamina lasts 3 s."},
	"pass": {"title": "Pass and throw", "rule": "E hands what you carry to the crewmate in front of you. F throws it: a crewmate or an echo can catch it. Where it lands, curious guards hear it."},
	"door_shut": {"title": "Close doors", "rule": "Close doors behind you. Guards notice doors left open. Press E to shut it."},
	"rescue": {"title": "Rescue", "rule": "Caught with a crew, you wait in cuffs for 7 s. A crewmate (or an echo) holds E next to you for 1.5 s to free you."},
	"echo": {"title": "Your echoes", "rule": "Every loop you play becomes an echo that does exactly the same again. A loop where you did nothing isn't kept."},
}

## Gadget cards come from gadgets.gd (name + description), keyed by gadget id.
static func card(id: String) -> Dictionary:
	if COACH.has(id):
		return {"id": id, "title": COACH[id]["title"], "rule": COACH[id]["rule"]}
	if Gadgets.DEFS.has(id):
		var d: Dictionary = Gadgets.DEFS[id]
		return {"id": id, "title": String(d["name"]), "rule": String(d["desc"])}
	return {}


const LEGEND_IDS := {"plate": "plate", "button": "button", "lever": "lever", "laser": "laser", "dualkey": "dualkey",
	"keypad": "keypad", "monitor": "keypad", "note": "keypad", "wheel_hub": "wheel", "wheel_spoke": "wheel", "vent": "vent",
	"crawl": "vent", "ledge": "ledge", "deadman": "deadman", "talk": "talk", "crate": "crate", "emitter": "mirror", "mirror": "mirror",
	"receiver": "mirror", "twin": "twin", "reader": "keycard", "tape": "tape", "fuse": "breaker", "fusemap": "breaker",
	"relay": "relay", "radio": "radio", "belt": "mail_chute", "cryptex": "cryptex", "cryptex_sight": "cryptex", "scale": "scale"}


static func _info_id(info: Dictionary) -> String:
	var t := String(info.get("type", ""))
	if t == "button" and int(info.get("shuttle", 0)) != 0:
		return "shuttle"
	if t == "laser" and bool(info.get("grid", false)):
		return "grid_laser"
	return String(LEGEND_IDS.get(t, ""))


## Every coach id a level dict (hand-made or dealt) puts in front of the crew, in a stable order.
static func mechanics(d: Dictionary, crew := 4) -> Array:
	var found := {}
	var legend: Dictionary = d.get("legend", {})
	for row in d.get("map", []):
		for ch in String(row):
			match ch:
				"K", "L": found["key"] = true
				"C": found["terminal"] = true
				_:
					var info = legend.get(ch, null)
					if info is Dictionary:
						var cr: Array = info.get("crew", [1, 4])
						if crew < int(cr[0]) or crew > int(cr[1]):
							continue
						var id := _info_id(info)
						if id != "":
							found[id] = true
						if bool(info.get("secret", false)):
							found["secret"] = true
	var specs: Array = d.get("devices", []).duplicate()
	for inst in d.get("gen", {}).get("devices", []):
		specs.append_array(inst.get("specs", []))
	for spec in specs:
		for pc in Devices.spec_to_legend(spec):
			var id := _info_id(pc[1])
			if id != "":
				found[id] = true
	if not (d.get("cameras", []) as Array).is_empty():
		found["camera"] = true
	for gd in d.get("guards", []):
		var t := String(gd.get("type", "guard"))
		found[t] = true
		if t == "guard" and bool(gd.get("smart", gd.has("post"))):
			found["smart_guard"] = true
	found["echo"] = true
	if crew >= 2 and found.has("camera") or crew >= 2 and not (d.get("guards", []) as Array).is_empty():
		found["rescue"] = true       # co-op: a caught crewmate waits in cuffs to be freed
	if crew >= 2:
		found["pass"] = true         # co-op: hand-offs and catches (echoes replay their throws)
	if not (d.get("guards", []) as Array).is_empty():
		found["sprint"] = true
	var out: Array = []
	for id in COACH:          # (COACH order: stable on every PC)
		if found.has(id):
			out.append(id)
	return out


## The cards a briefing shows for the first time: the level's mechanics plus the gadgets in
## this player's kit, minus what `seen` (Progression.coach_seen) already holds.
static func new_cards(d: Dictionary, seen: Dictionary, gadgets: Array = [], crew := 4) -> Array:
	var out: Array = []
	for id in mechanics(d, crew) + gadgets:
		if String(id) != "" and not seen.has(id):
			var c := card(String(id))
			if not c.is_empty():
				out.append(c)
	return out


## Mechanics that appear in a level but have no coach card (should always be empty: every
## mechanic a dealt job can use must be taught the first time it shows up). Tests use it.
static func untaught(d: Dictionary) -> Array:
	var out: Array = []
	for id in mechanics(d):
		if not COACH.has(id):
			out.append(id)
	return out


# ---------------------------------------------------------------- guided echo tutorial

## Training heist 1 (job 0): a beat for the local player right now, or {} when there is
## nothing to say. {"id", "text", "cell" (Vector2i, or (-1, -1)), "loop"}. Beats:
##   1 "plate"  loop 1, the vault plate is empty: stand on it
##   2 "hold"   standing on it: stay until the loop ends (or press Enter to rewind)
##   3 "echo"   the briefing after loop 1: that was you; your echo will do it again
##   4 "walk"   a later loop, an echo holds the plate: walk through the door it holds
##   (+ "mirror": the airlock still needs its mirror held, crews of 1-2)
const T_PLATE := Vector2i(25, 13)
const T_MIRROR := Vector2i(2, 9)
const T_VAULT_DOOR := Vector2i(18, 6)
const T_AIRLOCK := Vector2i(18, 8)


static func tutorial_beat(g) -> Dictionary:
	if g != null and g.get("guide") != null and g.guide.active:
		return g.guide.beat()           # the guided first heist (tutorial.gd) has its own steps
	if g == null or g.level == null or g.level_index != 0 or g.levels.is_empty():
		return {}
	var lv: Level = g.level
	var me: Actor = null
	if g.has_method("local_view") and g.local_view() != null:
		me = g.local_view().actor
	var echo_on := func(c: Vector2i) -> bool:
		for a in g.ghosts:
			if a.cell() == c and not a.cuffed:
				return true
		return false
	var state: String = g.state_name()
	if state == "BRIEFING":
		if g.loop_no == 2 and not g.recordings.is_empty():
			return {"id": "echo", "text": "That was you. Your echo will do exactly the same again this loop.", "cell": Vector2i(-1, -1), "loop": g.loop_no}
		return {}
	if state != "PLAYING" or me == null:
		return {}
	var plate_held: bool = echo_on.call(T_PLATE)
	var mirror_held := false
	for a in g.ghosts:
		if a.cell() == T_MIRROR or a.position.distance_to(Level.center(T_MIRROR)) < 1.5 * Level.TILE:
			mirror_held = true
	# an echo on its way to a job counts: nobody is sent to redo it
	var last_on := func(at: Vector2i, reach: float) -> bool:
		return g.recordings.any(func(r):
			var path: PackedVector2Array = r["path"]
			return not path.is_empty() and path[-1].distance_to(Level.center(at)) < reach * Level.TILE)
	var coming: bool = not plate_held and last_on.call(T_PLATE, 0.6)
	plate_held = plate_held or coming
	mirror_held = mirror_held or last_on.call(Vector2i(2, 10), 1.5)
	if not plate_held:
		if me.cell() == T_PLATE:
			return {"id": "hold", "text": "Stay on the plate until the loop ends, or press Enter to rewind now.", "cell": T_PLATE, "loop": g.loop_no}
		return {"id": "plate", "text": ("Stand on the glowing plate. It holds the vault door open, but only while someone is on it."
			if g.fog == null or g.fog.is_seen(T_PLATE) else "First job: a floor plate that holds the vault door open. Follow the arrow."), "cell": T_PLATE, "stand": true, "loop": g.loop_no}
	if not lv._door_at.get(T_AIRLOCK, {}).get("open", false):
		# the beam stops at the first body: turning the mirror while standing in it does nothing
		for b in lv.dev.beams:
			if b["stop"] != "body":
				continue
			if b["cells"][-1] == me.cell():
				return {"id": "beam", "text": "You're standing in the light beam, so the airlock stays shut. Use the mirror from this side.", "cell": T_MIRROR, "stand": true, "loop": g.loop_no}
			if mirror_held and g.ghosts.any(func(a): return a.cell() == b["cells"][-1] and a.frame_i >= a.frames.size()):
				return {"id": "beam_echo", "text": "Your echo stands in the light beam. End this loop, undo that echo's loop on the plan screen, then hold the mirror from this side.", "cell": T_MIRROR, "stand": true, "loop": g.loop_no}
	if not mirror_held and not lv._door_at.get(T_AIRLOCK, {}).get("open", false):
		if me.position.distance_to(Level.center(T_MIRROR)) < 1.5 * Level.TILE:
			return {"id": "hold", "text": "Hold E until the mirror turns, and keep holding. Then press Enter to rewind: your next echo holds it for you.", "cell": T_MIRROR, "stand": true, "loop": g.loop_no}
		return {"id": "mirror", "text": ("Your echo is on its way to the plate. Your job now: the airlock door. " if coming else "Your echo holds the vault door. Now the airlock: ") + "Stand here and hold E to turn the mirror.", "cell": T_MIRROR, "stand": true, "loop": g.loop_no}
	# the last loop: each step has its own line, and the arrow goes with it
	for it in lv.items:
		if it["kind"] != "loot" or it["gone"]:
			continue
		if it["carrier"] == null and not it["locked"]:
			return {"id": "grab", "text": "The safe is open. Press E to grab the money bag. Taking it calls the police.", "cell": Level.cell_of(it["pos"]), "loop": g.loop_no}
		if it["carrier"] != null:
			var out: Vector2i = lv.exit_cells[0]
			for c in lv.exit_cells:
				if Level.center(c).distance_to(me.position) < Level.center(out).distance_to(me.position):
					out = c
			return {"id": "exit", "text": "Carry the bag out through the green exit, before the police get here.", "cell": out, "loop": g.loop_no}
		for row in [[T_AIRLOCK, Vector2i(2, 10), 1.5, "turns the mirror", "airlock"], [T_VAULT_DOOR, T_PLATE, 0.6, "reaches the plate", "vault"]]:
			if lv._door_at.get(row[0], {}).get("open", true):
				continue
			var eta := VaultEntry.echo_eta(lv, g.recordings, row[1], row[2])
			if eta > 0:
				return {"id": "wait_" + row[4], "text": "Wait by the %s door: your echo %s in %d s." % [row[4], row[3], eta], "cell": row[0], "loop": g.loop_no}
		var inside := me.position.distance_to(Level.center(Level.cell_of(it["pos"]))) < 3.0 * Level.TILE
		return {"id": "walk", "text": "Your echoes are holding the doors. Walk through and crack the safe: press E at it.",
			"cell": Level.cell_of(it["pos"]) if inside else T_VAULT_DOOR, "loop": g.loop_no}
	return {}


# ---------------------------------------------------------------- fail feedback

const ADVICE := {
	"laser": "Lasers never look away. Find what switches this one off: a plate, a breaker, a keycard or its switch.",
	"camera": "Cameras sweep on a timer. Wait for the cone to pass, blind it with a tape loop or its switch, or go round.",
	"guard": "Guards walk a fixed beat. Watch the '?' meter: back off while it fills, and stay out of his cone.",
	"sleepy": "The Snoozer wakes up to running. Walk past him, and only while he naps.",
	"hound": "The Sniffer follows fresh footsteps, your echoes' too. Take another way or wipe the trail with smoke.",
	"pup": "The guard pup is quick and follows your fresh footsteps (never your echoes'). Walk, don't run, and keep your trail away from its beat.",
	"chief": "The Radio Chief calls everyone over. Stay quiet near him, or jam his radio.",
	"drone": "The lamp drone sees a pool of light ahead of it. Let it pass, or drop it with an EMP puck.",
	"watcher": "The Night Owl hates seeing double: don't stand in its sweep next to your own echo.",
	"cat": "The Night Cat only sees what moves. Freeze while it looks your way, or lead it off with a laser pointer. Your echoes can't freeze for you: time their walk.",
	"cat_whisker": "It bumped right into you. Even frozen, keep off its beat and its walk home after the dot.",
	"police": "The police got here first. Lift the loot later in the loop, or plan a shorter way out.",
	"police_device": "A wrong code or a tripped device called the police. Find both halves of the code before you type it.",
	"police_theft": "Taking the loot calls the police. Get everything else ready first, then grab it and run.",
	"timer": "The loop ran out. Use your echoes for the setup and save the last loop for the job itself.",
	"loops": "Out of loops. Fewer, busier loops: every echo should hold or press something.",
	"held": "In a crew, a caught crewmate waits in cuffs. Someone has to get there and hold Use next to them before the guards take them.",
	"held_all": "Everyone was caught at once, so nobody could come. Keep one crewmate (or an echo) out of sight to do the rescuing.",
	"echo": "Your echo was caught replaying an old loop. The world changed since: undo that loop or plan around it.",
}


## The fail card's data: {"cause", "title", "advice", "pos" (world px, or Vector2.INF), "cell"}.
## catch: Level.last_catch. state: "FAILED" / "OUT_OF_TURNS". For the "show on map" marker
## the UI frames "pos" (the culprit: the laser, the camera, the guard, or where the alarm began).
static func fail_info(catch: Dictionary, state := "FAILED") -> Dictionary:
	if state == "OUT_OF_TURNS":
		return {"cause": "loops", "title": "Out of loops", "advice": ADVICE["loops"], "pos": Vector2.INF, "cell": Vector2i(-1, -1)}
	if catch.is_empty():
		return {"cause": "timer", "title": "Time's up", "advice": ADVICE["timer"], "pos": Vector2.INF, "cell": Vector2i(-1, -1)}
	var cause := String(catch.get("cause", "guard"))
	var key := cause
	var title := "Spotted"
	match cause:
		"laser":
			title = "Tripped a laser"
		"camera":
			title = "Seen by a camera"
		"guard":
			key = String(catch.get("type", "guard"))
			if key == "cat" and bool(catch.get("whisker", false)):
				key = "cat_whisker"      # frozen, but right in its way: it walked into you
			if not ADVICE.has(key):
				key = "guard"
			title = "Caught by %s" % String(catch.get("by", "the guard"))
		"police":
			title = "The police arrived"
			key = {"theft": "police_theft", "device": "police_device"}.get(String(catch.get("alarm", "")), "police")
			if bool(catch.get("whisker", false)):
				key = "cat_whisker"      # the Night Cat walked into a frozen crewmate and called them
	var advice: String = ADVICE.get(key, ADVICE["guard"])
	if catch.has("held_out"):        # co-op: held in cuffs and nobody came in time
		advice = ADVICE["held_all" if String(catch["held_out"]) == "all" else "held"]
		title = "Nobody came in time" if String(catch["held_out"]) != "all" else "The whole crew got caught"
	if bool(catch.get("ghost", false)) and cause != "police":
		advice = ADVICE["echo"] + " " + advice
	var p: Vector2 = catch.get("at", catch.get("pos", Vector2.INF))
	return {"cause": cause, "title": title, "advice": advice, "pos": p,
		"cell": Level.cell_of(p) if p != Vector2.INF else Vector2i(-1, -1), "tag": String(catch.get("tag", ""))}


# ---------------------------------------------------------------- idle loops

const IDLE_MOVE := 1.5 * 32.0        # px: never got further than this from where it started
const ACT_BITS := Actor.INTERACT | Actor.THROW | Actor.CRACK | Actor.USE_HELD | Actor.DIGIT_MASK | Gear.G_MASK


## Did this loop's recording do nothing at all (no action, never left the spawn)? Pure
## function of the recorded frames and path, so every PC agrees (lockstep-safe).
static func is_idle(frames: PackedInt32Array, path: PackedVector2Array) -> bool:
	for f in frames:
		if f & ACT_BITS and not (f & Actor.PING) and not ((f & ACT_BITS) == (f & Actor.DIGIT_MASK) and Actor.aim_step(f) != 0):
			return false       # (an aim nudge alone, the pointer's look down, is not doing something)
	if path.is_empty():
		return true
	var p0 := path[0]
	for p in path:
		if p.distance_to(p0) > IDLE_MOVE:
			return false
	return true
