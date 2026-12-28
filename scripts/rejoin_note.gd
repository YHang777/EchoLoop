class_name RejoinNote
## A note of the crew we're sitting in (as a joiner), so a game that crashed or a phone tab that
## was reloaded can get back into the same seat: user://rejoin.cfg holds the transport, the
## room code or address, our seat's rejoin key (net.gd) and when it was last refreshed. The
## Play online page offers "Rejoin your crew" while the note is fresh (the host holds a dropped
## seat for Net.HOLD_MS). Refreshed every few seconds while seated; removed on a clean leave.
## Never written in tests, bots or with `-- --no-save` (enabled false). Holds no address of
## anyone else: only what the player typed or the room's code.

const PATH := "user://rejoin.cfg"
const FRESH_S := 40               # s since the last refresh: older notes are ignored

static var enabled := false       # game.gd: persist_save
static var path := PATH           # tests: a temp file
static var _last := {}


## Writes the note (kind "enet" / "eos" / "webrtc", target = "ip:port" or a room code).
static func write(kind: String, target: String, key: int, seat: int) -> void:
	if not enabled or key == 0 or target == "":
		return
	var cf := ConfigFile.new()
	cf.set_value("rejoin", "kind", kind)
	cf.set_value("rejoin", "target", target)
	cf.set_value("rejoin", "key", key)
	cf.set_value("rejoin", "seat", seat)
	cf.set_value("rejoin", "t", int(Time.get_unix_time_from_system()))
	cf.save(path)


static func clear() -> void:
	if enabled and FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path) if path.begins_with("user://") else path)


## The fresh note, or {} (kind, target, key, seat, age).
static func read() -> Dictionary:
	if not enabled or not FileAccess.file_exists(path):
		return {}
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return {}
	var age := int(Time.get_unix_time_from_system()) - int(cf.get_value("rejoin", "t", 0))
	var kind := str(cf.get_value("rejoin", "kind", ""))
	var key := int(cf.get_value("rejoin", "key", 0))
	var target := str(cf.get_value("rejoin", "target", "")).left(64)
	if age < 0 or age > FRESH_S or key == 0 or target == "" or not kind in ["enet", "eos", "webrtc"]:
		return {}
	return {"kind": kind, "target": target, "key": key, "seat": int(cf.get_value("rejoin", "seat", 1)), "age": age}
