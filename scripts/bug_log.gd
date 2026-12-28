class_name BugLog
extends Node
## What a bug report (scripts/bug_report.gd, Settings > Gameplay > Help > Copy bug report)
## needs from the moments before the player pressed it, kept in memory only:
##   - the last LINES lines the engine logged (print, push_warning, push_error, script and
##     shader errors), through an engine Logger (OS.add_logger);
##   - the last FRAMES frame times (the report's average and 1 % low frame rate);
##   - the names and room codes seen this session, so a line logged while a crewmate was in
##     the room still has their name taken out after they left (BugReport.scrub).
## Nothing here is written to disk or sent anywhere. Settings (an autoload) adds one at start
## (by path: this script stays in the lowest layer, scripts/web_loader.gd).
## Presentation only: the simulation never reads any of it.

const LINES := 40          # log lines kept (the report shows them all)
const LINE_MAX := 300      # characters kept of one line
const FRAMES := 600        # frame times kept (10 s at 60 fps)

static var _lines := PackedStringArray()
static var _mx := Mutex.new()
static var _ft := PackedFloat32Array()
static var _ft_i := 0
static var _ft_n := 0
static var _secrets := {}      # text -> tag ("<name>" / "<room>"), every one seen this session
static var _logger: Tap = null
static var _node: BugLog = null
var _scan_t := 0.0


## The engine's log, line by line (any thread: the mutex).
class Tap extends Logger:
	const KINDS := ["ERROR", "WARNING", "SCRIPT ERROR", "SHADER ERROR"]

	func _log_message(message: String, error: bool) -> void:
		BugLog.note(message, "ERR " if error else "")

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool,
			error_type: int, script_backtrace: Array[ScriptBacktrace]) -> void:
		var what := code
		if rationale != "":
			what = rationale if code == "" else "%s: %s" % [code, rationale]
		var at := "%s:%d" % [file, line]
		var fn := function
		for bt in script_backtrace:      # a script's own line beats the engine's (push_error's C++ file)
			if bt != null and bt.get_frame_count() > 0:
				at = "%s:%d" % [bt.get_frame_file(0), bt.get_frame_line(0)]
				fn = bt.get_frame_function(0)
				break
		var kind: String = KINDS[error_type] if error_type >= 0 and error_type < KINDS.size() else "ERROR"
		BugLog.note("%s: %s (%s in %s)" % [kind, what, at, fn])


## Starts listening (once per run). `parent`: where the frame sampler lives (Settings).
static func install(parent: Node) -> void:
	if _logger == null:
		_logger = Tap.new()
		OS.add_logger(_logger)
	if (_node == null or not is_instance_valid(_node)) and parent != null:
		_node = BugLog.new()
		_node.name = "BugLog"
		parent.add_child(_node)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	add_frame(delta * 1000.0)
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = 1.0
		remember_secrets(GameSettings.inst().game if GameSettings.inst() != null else null)


func _exit_tree() -> void:
	if _node == self:
		_node = null


## One logged message (it may hold several lines): each line goes into the ring.
static func note(message: String, prefix := "") -> void:
	var parts := message.strip_edges(false, true).split("\n")
	_mx.lock()
	for p in parts:
		var s := String(p).strip_edges(false, true)
		if s == "":
			continue
		if s.length() > LINE_MAX:
			s = s.left(LINE_MAX) + "…"
		_lines.append(prefix + s)
	if _lines.size() > LINES:
		_lines = _lines.slice(_lines.size() - LINES)
	_mx.unlock()


## The kept lines, oldest first (a copy).
static func lines() -> PackedStringArray:
	_mx.lock()
	var out := _lines.duplicate()
	_mx.unlock()
	return out


static func clear() -> void:
	_mx.lock()
	_lines.clear()
	_mx.unlock()
	_ft.clear()
	_ft_i = 0
	_ft_n = 0


static func add_frame(ms: float) -> void:
	if _ft.size() != FRAMES:
		_ft.resize(FRAMES)
		_ft_i = 0
		_ft_n = 0
	_ft[_ft_i] = ms
	_ft_i = (_ft_i + 1) % FRAMES
	_ft_n = mini(_ft_n + 1, FRAMES)


## {"avg": fps, "low": the 1 % low fps (the 99th percentile frame), "secs": span} of the kept
## frames, or {} before there are enough of them.
static func fps() -> Dictionary:
	if _ft_n < 30:
		return {}
	var v := PackedFloat32Array()
	var sum := 0.0
	for i in _ft_n:
		var ms: float = _ft[(_ft_i - 1 - i + FRAMES) % FRAMES]
		v.append(ms)
		sum += ms
	v.sort()
	var worst: float = v[mini(v.size() - 1, int(floor(v.size() * 0.99)))]
	return {"avg": 1000.0 * _ft_n / maxf(sum, 0.001), "low": 1000.0 / maxf(worst, 0.001), "secs": sum / 1000.0}


## Notes the player's name, the crew's names and the room code now on screen (scrubbed from
## every report this session, even after they are gone).
static func remember_secrets(g) -> void:
	var gs = GameSettings.inst()
	if gs != null:
		add_secret(String(gs.player_name), "<name>")
	if g == null or not is_instance_valid(g):
		return
	var n = g.get("net")
	if n != null:
		add_secret(String(n.my_name), "<name>")
		for s in n.seat_name:
			add_secret(String(s), "<name>")
	var o = g.get("online_ui")
	if o != null and is_instance_valid(o):
		for k in ["room", "entry"]:
			var c = o.get(k)
			if c is String:
				add_secret(c, "<room>")


static func add_secret(s: String, tag: String) -> void:
	s = s.strip_edges()
	if s.length() < 2 or s in ["Host", "You"] or (s.begins_with("Player ") and s.length() == 8):
		return      # (the placeholders the game itself gives a seat say nothing about anyone)
	_secrets[s] = tag
	if tag == "<room>" and s.length() == 6:
		_secrets[s.left(3) + "-" + s.right(3)] = tag      # RoomCode.pretty


static func secrets() -> Dictionary:
	return _secrets
