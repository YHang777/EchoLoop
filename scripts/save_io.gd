class_name SaveIO
extends RefCounted
## Crash-safe save files and the save-integrity policy (docs/SECURITY.md).
##
## - Writes are atomic: the file is written to "<path>.tmp", read back, then renamed over
##   the real file. A crash or Alt-F4 mid-write leaves the old save (or the finished .tmp,
##   which load_safe() picks up), never a half-written file.
## - A file that can't be parsed is never silently overwritten: it is copied to
##   "<path>.corrupt-<unix time>" and the game starts fresh with a message.
## - A signature over the progression + stars sections detects casual hand edits. An edited
##   save is NOT punished: values are clamped to sane ranges on load (Progression.load_from)
##   and the edit is only noted. This is an offline / co-op game; the save is the player's own.

const SIG_SECTION := "integrity"
const SIG_KEY := "sig"
const SIGNED := ["progression", "stars", "modes"]
const _SALT := "echo-loop/save/v1"


## Saves cfg to path through a temp file + rename. `sign`: refresh the integrity signature.
static func save_atomic(cfg: ConfigFile, path: String, sign := true) -> Error:
	if sign:
		cfg.set_value(SIG_SECTION, SIG_KEY, signature(cfg))
	var tmp := path + ".tmp"
	var err := cfg.save(tmp)
	if err != OK:
		return err
	var check := ConfigFile.new()
	if check.load(tmp) != OK:
		DirAccess.remove_absolute(_abs(tmp))
		return ERR_FILE_CORRUPT
	err = DirAccess.rename_absolute(_abs(tmp), _abs(path))
	if err != OK and FileAccess.file_exists(path):
		# some platforms won't rename over an existing file: replace it (the .tmp stays valid meanwhile)
		DirAccess.remove_absolute(_abs(path))
		err = DirAccess.rename_absolute(_abs(tmp), _abs(path))
	return err


## Loads path into cfg. Returns "" (loaded, recovered from an interrupted write, or no file
## yet) or a message for the player when the file was garbage (it is backed up first).
static func load_safe(cfg: ConfigFile, path: String) -> String:
	cfg.clear()
	var tmp := path + ".tmp"
	if not FileAccess.file_exists(path):
		if FileAccess.file_exists(tmp) and cfg.load(tmp) == OK:
			return ""          # crashed between writing the temp file and the rename
		cfg.clear()
		return ""
	if cfg.load(path) == OK:
		return ""
	cfg.clear()
	if FileAccess.file_exists(tmp) and cfg.load(tmp) == OK:
		return ""
	cfg.clear()
	var bak := "%s.corrupt-%d" % [path, int(Time.get_unix_time_from_system())]
	DirAccess.copy_absolute(_abs(path), _abs(bak))
	push_warning("Save file %s could not be read; kept a copy as %s and started fresh." % [path, bak])
	return "Your save file was damaged and couldn't be read. A copy was kept (%s) and a fresh save was started." % bak.get_file()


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
