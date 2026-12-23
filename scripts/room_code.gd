class_name RoomCode
extends RefCounted
## Room codes for online play (Epic Online Services, docs/EOS_PLAN.md) and the EOS
## credentials. Safe to load in every build: nothing here touches the EOS plugin, so a
## build without the plugin or without credentials still runs (direct IP only).
##
## A code is 6 characters of Crockford base 32 (digits + letters without I, L, O and U),
## shown as "K7Q-4MX": about a billion codes. Typing is forgiving: case, spaces and dashes
## are ignored, and the left-out letters are read as what they look like (O -> 0, I / L -> 1,
## U -> V), so a misread code still works.

const ALPHABET := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
const LEN := 6
const CRED_FILE := "eos_credentials.cfg"
const CRED_KEYS := ["product_id", "sandbox_id", "deployment_id", "client_id", "client_secret"]
## Typed look-alikes -> the code character they mean.
const _ALIKE := {"O": "0", "I": "1", "L": "1", "U": "V"}

static var _creds_cache = null


## A fresh random code (not from the simulation's RNG: codes never touch the lockstep).
static func generate() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var s := ""
	for i in LEN:
		s += ALPHABET[rng.randi_range(0, ALPHABET.length() - 1)]
	return s


## "k7q 4mx" / "K7Q-4MX" -> "K7Q4MX". Characters that can't be in a code are dropped.
static func normalize(raw: String) -> String:
	var out := ""
	for ch in raw.to_upper():
		if ALPHABET.contains(ch):
			out += ch
		elif _ALIKE.has(ch):
			out += _ALIKE[ch]
		if out.length() >= LEN:
			break
	return out


## The code in pasted text: a bare code ("k7q4mx", "K7Q-4MX"), or the "ABC-DEF" word in an
## invite ("... Join with code > K7Q-4MX"). "" if there is none.
static func from_text(text: String) -> String:
	var words := text.strip_edges().split(" ", false)
	if words.size() == 1:
		var c := normalize(words[0])
		return c if c.length() == LEN else ""
	for i in range(words.size() - 1, -1, -1):
		var w := words[i].strip_edges().trim_suffix(".").trim_suffix("!")
		if w.length() == LEN + 1 and w[3] == "-" and normalize(w).length() == LEN:
			return normalize(w)
	return ""


static func is_valid(code: String) -> bool:
	return code.length() == LEN and normalize(code) == code


## "K7Q4MX" -> "K7Q-4MX" (partial codes too, for the entry box).
static func pretty(code: String) -> String:
	return code if code.length() <= 3 else code.left(3) + "-" + code.substr(3)


# ---------------------------------------------------------------- credentials

## The EOS credentials, or {} when there are none. Looked up, first found wins:
## 1. next to the game's exe (packaged builds: packaging/build_msix.ps1 copies it there),
## 2. the project folder (development; the file is gitignored, never commit it),
## 3. user://eos_credentials.cfg.
## Format: eos_credentials.example.cfg. Secrets are never logged.
static func credentials() -> Dictionary:
	if _creds_cache != null:
		return _creds_cache
	_creds_cache = {}
	var paths := [OS.get_executable_path().get_base_dir().path_join(CRED_FILE), "res://" + CRED_FILE, "user://" + CRED_FILE]
	for p in paths:
		if not FileAccess.file_exists(p):
			continue
		var cf := ConfigFile.new()
		if cf.load(p) != OK:
			continue
		var d := {}
		for k in CRED_KEYS:
			var v = cf.get_value("eos", k, "")
			d[k] = String(v).strip_edges() if v is String else ""
		if d.values().all(func(v: String) -> bool: return v != "" and not v.begins_with("PUT_")):
			_creds_cache = d
			break
	return _creds_cache


static func plugin_loaded() -> bool:
	return ClassDB.class_exists(&"EOSGMultiplayerPeer") and Engine.has_singleton(&"IEOS")


## Room codes work in this build (plugin + credentials present). Tests can force "off".
## Tests set this to exercise the no-credentials paths on a PC that has credentials.
static var force_off := false


static func available() -> bool:
	if force_off or "--no-eos" in OS.get_cmdline_user_args():
		return false
	return plugin_loaded() and not credentials().is_empty()


## Why room codes are off, for the player ("" when they are on).
static func unavailable_reason() -> String:
	if available():
		return ""
	if not plugin_loaded():
		return "Online rooms unavailable in this build: the Epic online plugin is missing."
	return "Online rooms unavailable in this build: no Epic Online Services credentials. Use Direct IP instead."
