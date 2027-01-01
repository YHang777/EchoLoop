class_name QuickPlay
## "Find a crew" (quick play): the pure rules, so tests/quick_play_test.gd can check them with a
## fake transport. The flow itself is in scripts/online_rooms.gd; docs/ONLINE.md has the why.
##
## 1. Ask the platform's room service for public rooms: Epic lobbies on desktop (search by the
##    "pub" / "open" / "proto" attributes, scripts/eos_transport.gd), the room server's
##    directory in the browser (GET /list, tools/signal/protocol.mjs Directory).
## 2. pick(): only rooms waiting in their lobby with a free seat and our protocol; fuller crews
##    first (they start sooner), shuffled within the same size so strangers spread out. A
##    browser player only joins rooms whose host runs the free demo too ("demo"): a full-game
##    desktop host could deal it a job the demo doesn't have.
## 3. Try up to MAX_TRIES of them (a room can fill up or start between the search and the join).
## 4. None (or no answer within SEARCH_S): open a PUBLIC room of our own and wait in it
##    ("Waiting for crew… 1/4 · Start solo anytime"), with the code to invite a friend too.
## Rooms made with Host a room stay private unless the host flips Public on.

const SEARCH_S := 6.0             # s: the search gives up after this and opens a room instead
const MAX_TRIES := 3              # rooms tried before opening our own
const REFRESH_S := 30.0           # s: a public room waiting for a crew refreshes its listing


## The rooms worth trying, best first. rooms: [{code, n (seats taken), open (bool, optional),
## proto (int, optional), m ("demo" / "full", optional)}]. exclude: codes already tried or ours.
static func pick(rooms: Array, proto: int, web: bool, exclude: Array = [], rng: RandomNumberGenerator = null) -> Array:
	var ok: Array = []
	for r in rooms:
		if not (r is Dictionary):
			continue
		var code := RoomCode.normalize(str(r.get("code", "")))
		var n := int(r.get("n", 0)) if typeof(r.get("n")) in [TYPE_INT, TYPE_FLOAT] else 0
		if code.length() != RoomCode.LEN or code in exclude or n < 1 or n >= Net.MAX_SEATS:
			continue
		if r.has("open") and not bool(r["open"]):
			continue               # mid-heist (or the host closed it to strangers)
		if r.has("proto") and int(r["proto"]) != proto:
			continue               # another version of the game
		if web and str(r.get("m", "demo")) != "demo":
			continue               # the browser demo joins demo hosts only
		ok.append({"code": code, "n": n, "k": (rng.randf() if rng != null else randf())})
	ok.sort_custom(func(a, b): return a["n"] > b["n"] if a["n"] != b["n"] else a["k"] < b["k"])
	var out: Array = []
	for r in ok.slice(0, MAX_TRIES):
		out.append(r["code"])
	return out


## Is this room open to strangers right now? (Public on, in the lobby or at a briefing, a
## free seat.) Mid-heist rooms are hidden: a friend with the code can still drop in.
static func open_now(game, public: bool) -> bool:
	if not public or game == null or not game.net.active or not game.net.is_host:
		return false
	return game.state in [game.State.LOBBY, game.State.BRIEFING] and game.net.seat_count() < game.net.seats_open()


## "Waiting for crew… 1/4  ·  Start solo anytime" (the quick-play host's line).
static func waiting_line(n: int) -> String:
	if n <= 1:
		return "Waiting for crew… 1/%d  ·  Start solo anytime" % Net.MAX_SEATS
	return "%d/%d in the crew  ·  Start whenever you're ready" % [n, Net.MAX_SEATS]


## "demo" (the free browser demo's jobs only) or "full" (the full game).
static func mode() -> String:
	return "demo" if DemoMode.active() else "full"
