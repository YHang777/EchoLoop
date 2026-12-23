class_name SaveIO
extends RefCounted
## Crash-safe save files and the save-integrity policy (docs/SECURITY.md).
##
## - Writes are atomic: the file is written to "<path>.tmp", read back, then renamed over
##   the real file. A crash or Alt-F4 mid-write leaves the old save (or the finished .tmp,
##   which load_safe() picks up), never a half-written file.
## - A file that can't be parsed (garbage, truncated, zero-filled) is never silently
##   overwritten: it is copied to a uniquely named "<path>.corrupt-<unix ms>", then the
##   interrupted-write .tmp or the last good backup (.bak, rotated on every save) is loaded,
##   and the player is told. Only with no readable backup does a fresh save start.
## - A signature over the progression + stars sections detects casual hand edits. An edited
##   save is NOT punished: values are clamped to sane ranges on load (Progression.load_from)
##   and the edit is only noted. This is an offline / co-op game; the save is the player's own.

const SIG_SECTION := "integrity"
const SIG_KEY := "sig"
const SIGNED := ["progression", "stars", "modes"]
## Sections a real game save has (at least one): anything else is treated as damaged.
const SAVE_SECTIONS := ["progression", "stars", "modes", "settings", "progress", "integrity"]
const _SALT := "echo-loop/save/v1"


## Saves cfg to path through a temp file + rename. `sign`: refresh the integrity signature.
## The previous file, if it was a valid one, is kept as "<path>.bak" (the last good save):
## load_safe() falls back to it when the main file is damaged.
static func save_atomic(cfg: ConfigFile, path: String, sign := true, expect: Array = []) -> Error:
	if sign:
		cfg.set_value(SIG_SECTION, SIG_KEY, signature(cfg))
	var tmp := path + ".tmp"
	var err := cfg.save(tmp)
	if err != OK:
		return err
	if not valid_file(tmp, expect):
		DirAccess.remove_absolute(_abs(tmp))
		return ERR_FILE_CORRUPT
	if FileAccess.file_exists(path) and valid_file(path, expect):
		# rotate: the current (good) file becomes the backup, then the temp file takes its place.
		# A crash between the two renames leaves .bak + .tmp, both good (load_safe tries both).
		var bak := path + ".bak"
		if FileAccess.file_exists(bak):
			DirAccess.remove_absolute(_abs(bak))
		DirAccess.rename_absolute(_abs(path), _abs(bak))
	err = DirAccess.rename_absolute(_abs(tmp), _abs(path))
	if err != OK and FileAccess.file_exists(path):
		# some platforms won't rename over an existing file: replace it (the .tmp stays valid meanwhile)
		DirAccess.remove_absolute(_abs(path))
		err = DirAccess.rename_absolute(_abs(tmp), _abs(path))
	return err


## True if path holds a well-formed config: not empty, no NUL bytes (a zero-filled file after a
## power cut parses as an empty config), parses, has at least one section and, when `expect`
## is given, at least one of those sections.
static func valid_file(path: String, expect: Array = [], cfg: ConfigFile = null) -> bool:
	var raw := FileAccess.get_file_as_bytes(path)
	if raw.is_empty() or raw.has(0):
		return false
	var c := cfg if cfg != null else ConfigFile.new()
	c.clear()
	if c.parse(raw.get_string_from_utf8()) != OK:
		c.clear()
		return false
	var secs := c.get_sections()
	var ok := not secs.is_empty() and (expect.is_empty() or Array(secs).any(func(x): return x in expect))
	if not ok:
		c.clear()
	return ok


## Loads path into cfg. Returns "" (loaded, recovered from an interrupted write, or no file
## yet) or a message for the player when the file was damaged. A damaged file is never
## silently replaced: it is copied to a uniquely named "<path>.corrupt-<time>" first, then the
## interrupted-write temp file or the last good backup (.bak) is loaded. `backup`: false when
## this run must not write anything (`--no-save`). `what`: "save file" / "settings file".
static func load_safe(cfg: ConfigFile, path: String, backup := true, expect: Array = [], what := "save file") -> String:
	cfg.clear()
	var tmp := path + ".tmp"
	var bak := path + ".bak"
	if not FileAccess.file_exists(path):
		if FileAccess.file_exists(tmp) and valid_file(tmp, expect, cfg):
			return ""          # crashed between writing the temp file and the rename
		if FileAccess.file_exists(bak) and valid_file(bak, expect, cfg):
			return ""          # crashed between the two renames of the rotation
		cfg.clear()
		return ""
	if valid_file(path, expect, cfg):
		return ""
	var kept := ""
	if backup:
		kept = backup_copy(path)
		push_warning("%s %s could not be read; kept a copy as %s." % [what.capitalize(), path, kept])
	var kept_txt := (" A copy of the damaged file was kept (%s)." % kept.get_file()) if kept != "" else ""
	if FileAccess.file_exists(tmp) and valid_file(tmp, expect, cfg):
		return ""              # the main file was the one being replaced: the finished temp file is newer
	if FileAccess.file_exists(bak) and valid_file(bak, expect, cfg):
		if backup:
			DirAccess.copy_absolute(_abs(bak), _abs(path))     # the restored file is the main one again
		return "Your %s was damaged. The last good backup was restored.%s" % [what, kept_txt]
	cfg.clear()
	return "Your %s was damaged and no backup could be read. Starting fresh.%s" % [what, kept_txt]


## Copies path to "<path>.corrupt-<unix ms>[-n]", never over an existing file. Returns the copy's path.
static func backup_copy(path: String) -> String:
	var base := "%s.corrupt-%d" % [path, int(Time.get_unix_time_from_system() * 1000.0)]
	var out := base
	var n := 1
	while FileAccess.file_exists(out):
		out = "%s-%d" % [base, n]
		n += 1
	DirAccess.copy_absolute(_abs(path), _abs(out))
	return out


## 1: signature matches, 0: no signature (older save / fresh), -1: edited by hand.
static func verify(cfg: ConfigFile) -> int:
	if not cfg.has_section_key(SIG_SECTION, SIG_KEY):
		return 0
	return 1 if str(cfg.get_value(SIG_SECTION, SIG_KEY)) == signature(cfg) else -1


static func signature(cfg: ConfigFile) -> String:
	var parts := PackedStringArray([_SALT])
	for sec in SIGNED:
		if not cfg.has_section(sec):
			continue
		var keys := cfg.get_section_keys(sec)
		keys.sort()
		for k in keys:
			parts.append("%s/%s=%s" % [sec, k, var_to_str(cfg.get_value(sec, k))])
	return "\n".join(parts).sha256_text()


## A number from a save file: ints and finite floats are clamped to [lo, hi]; anything else
## (strings, arrays, NaN...) gives the default.
static func num(v, def: int, lo: int, hi: int) -> int:
	if typeof(v) == TYPE_INT:
		return clampi(v, lo, hi)
	if typeof(v) == TYPE_FLOAT and is_finite(v):
		return clampi(int(clampf(v, float(lo), float(hi))), lo, hi)
	return clampi(def, lo, hi)


static func _abs(p: String) -> String:
	return ProjectSettings.globalize_path(p)
