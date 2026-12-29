@tool
extends EditorExportPlugin
## Browser demo export only (feature tag `demo`, docs/WEB_DEMO.md): every mipmapped (3D)
## texture larger than MAX_SIZE goes into the pack at MAX_SIZE, still S3TC / RGTC
## compressed (a PortableCompressedTexture2D behind the same res:// path), roughly a quarter
## of the download. UI and other non-mipmapped textures, and every other preset, are
## untouched. Music and ambience loops are re-encoded at Vorbis quality OGG_QUALITY
## (~96 kbps, from ~166) when ffmpeg is on the PATH; without it they ship as they are. Converted textures are cached in .godot/web_demo_cache (rebuilt when the
## imported texture changes).

const MAX_SIZE := 512
## The phone pack ("Web Demo Phone", feature tag `phone`, loaded by the page on a touch
## device): every mipmapped texture at PHONE_MAX px at most, as ETC2 (phone GPUs have it;
## most have no S3TC, and a format the browser lacks is unpacked to plain RGBA in memory).
## ECHO_PHONE_TEX=s3tc keeps S3TC (to compare, docs/WEB_DEMO.md).
const PHONE_MAX := 256
var _max := MAX_SIZE
var _mode := PortableCompressedTexture2D.COMPRESSION_MODE_S3TC
const CACHE := "res://.godot/web_demo_cache"
const OGG_QUALITY := 2
const OGG_DIRS := ["res://assets/audio/music/", "res://assets/audio/amb/"]
var _ffmpeg := -1          # -1 unknown, 0 missing, 1 found

var _on := false
var _path := ""
var _phone := false
var _web := false
## The shader prelink list (packaging/web/shell.html, window.echoPrelink; built by
## tools/web/shader_manifest.mjs): copied next to the export as <name>.shaders.txt, e.g.
## index.shaders.txt beside index.html, index-phone.shaders.txt beside index-phone.pck.
const SHADER_LISTS := {false: "res://packaging/web/shaders_desktop.txt", true: "res://packaging/web/shaders_phone.txt"}
var stats := {"n": 0, "before": 0, "after": 0}
## The heist music pack (docs/WEB_DEMO.md "First load"): the heist themes' score stems and their
## ambience beds (~17 MB of the phone pack's 42) are left out of the main pack and written to
## <name>.music.pck beside it (index.music.pck, shared by the desktop and phone packs: the same
## files). The page downloads it after the main pack, once the game is starting, and the game
## mounts it (ProjectSettings.load_resource_pack, scripts/web_boot.gd) long before a heist
## needs it; the title, the hideout, the briefing, the intro and the stings stay in the main pack.
const SIDE_MUSIC := ["res://assets/audio/music/bank_", "res://assets/audio/music/casino_", "res://assets/audio/music/docks_",
	"res://assets/audio/music/museum_", "res://assets/audio/amb/amb_bank", "res://assets/audio/amb/amb_casino",
	"res://assets/audio/amb/amb_docks", "res://assets/audio/amb/amb_museum", "res://assets/audio/amb/amb_vent",
	"res://assets/audio/amb/amb_room_", "res://assets/audio/amb/amb_city"]
var _side: Array = []          # [pack path, source file (absolute)] for the music pack


func _get_name() -> String:
	return "EchoWebDemoTextures"


func _export_begin(features: PackedStringArray, _is_debug: bool, path: String, _flags: int) -> void:
	_on = "demo" in features
	_path = path
	_phone = "phone" in features
	_web = "web" in features
	_max = PHONE_MAX if "phone" in features else MAX_SIZE
	_mode = PortableCompressedTexture2D.COMPRESSION_MODE_ETC2 if "phone" in features and OS.get_environment("ECHO_PHONE_TEX") != "s3tc" \
		else PortableCompressedTexture2D.COMPRESSION_MODE_S3TC
	stats = {"n": 0, "before": 0, "after": 0}
	_side.clear()
	var sha := _commit()
	if sha != "":      # every export: the bug report names the build (scripts/bug_report.gd)
		add_file("res://build_commit.txt", sha.to_utf8_buffer(), false)
	if _on:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE))
		PortableCompressedTexture2D.set_keep_all_compressed_buffers(true)


## The commit being exported, short ("1a2b3c4"): GitHub Actions' GITHUB_SHA, else git, else "".
static func _commit() -> String:
	var sha := OS.get_environment("GITHUB_SHA").strip_edges()
	if sha == "":
		var out: Array = []
		if OS.execute("git", ["-C", ProjectSettings.globalize_path("res://"), "rev-parse", "HEAD"], out) == 0 and not out.is_empty():
			sha = String(out[0]).strip_edges()
	return sha.left(7) if sha.length() >= 7 and sha.is_valid_hex_number() else ""


func _export_end() -> void:
	if _on and _web and _path != "":
		var src := ProjectSettings.globalize_path(String(SHADER_LISTS[_phone]))
		var dst := _path.get_base_dir().path_join(_path.get_file().get_basename() + ".shaders.txt")
		if not dst.is_absolute_path():
			dst = ProjectSettings.globalize_path("res://").path_join(dst)
		if FileAccess.file_exists(src):
			print("web demo shader list: %s -> %s (%s)" % [src.get_file(), dst, "ok" if DirAccess.copy_absolute(src, dst) == OK else "FAILED"])
		else:
			print("web demo shader list: %s missing, no prelink" % src)
	if _on and _web and _path != "" and not _side.is_empty():
		_write_music_pack()
	if _on:
		PortableCompressedTexture2D.set_keep_all_compressed_buffers(false)
		print("web demo textures: %d downsized to %d px, %.1f MB -> %.1f MB" % [stats["n"], _max,
			stats["before"] / 1048576.0, stats["after"] / 1048576.0])
		print("web demo audio: %d loops re-encoded at q%d, %.1f MB -> %.1f MB" % [int(stats.get("n_ogg", 0)), OGG_QUALITY,
			int(stats.get("ogg_before", 0)) / 1048576.0, int(stats.get("ogg_after", 0)) / 1048576.0])
	_on = false


func _export_file(path: String, type: String, _features: PackedStringArray) -> void:
	if not _on:
		return
	if type == "AudioStreamOggVorbis":
		_export_ogg(path)
		return
	if type != "CompressedTexture2D":
		return
	var imp := ConfigFile.new()
	if imp.load(path + ".import") != OK:
		return
	var src_ctex := String(imp.get_value("remap", "path.s3tc", imp.get_value("remap", "path", "")))
	if src_ctex == "" or not bool(imp.get_value("params", "mipmaps/generate", false)):
		return
	var tex := load(path) as Texture2D
	var etc2 := _mode == PortableCompressedTexture2D.COMPRESSION_MODE_ETC2
	if tex == null or (maxi(tex.get_width(), tex.get_height()) <= _max and not etc2):
		return      # (the phone pack converts the small ones too: ETC2 throughout)
	var normal := int(imp.get_value("params", "compress/normal_map", 0)) == 1
	var key := "%s-%d%s.res" % [src_ctex.get_file().get_basename(), _max, "-etc2" if _mode == PortableCompressedTexture2D.COMPRESSION_MODE_ETC2 else ""]
	var cached := CACHE + "/" + key
	var src_time := FileAccess.get_modified_time(src_ctex)
	if not FileAccess.file_exists(cached) or FileAccess.get_modified_time(cached) < src_time:
		var img := tex.get_image()
		if img == null:
			return
		if img.is_compressed():
			img.decompress()
		img.clear_mipmaps()
		var k := minf(float(_max) / maxi(img.get_width(), img.get_height()), 1.0)
		# (block-compressed: both sides a multiple of 4)
		img.resize(maxi(4, roundi(img.get_width() * k / 4.0) * 4), maxi(4, roundi(img.get_height() * k / 4.0) * 4), Image.INTERPOLATE_LANCZOS)
		img.generate_mipmaps(normal)
		var pt := PortableCompressedTexture2D.new()
		pt.create_from_image(img, _mode, normal)
		if ResourceSaver.save(pt, cached) != OK:
			return
	var data := FileAccess.get_file_as_bytes(cached)
	if data.is_empty():
		return
	var target := "res://.godot/imported/" + key
	var remap := "[remap]\n\nimporter=\"texture\"\ntype=\"PortableCompressedTexture2D\"\npath=\"%s\"\n" % target
	skip()
	add_file(path + ".import", remap.to_utf8_buffer(), false)
	add_file(target, data, false)
	stats["n"] += 1
	stats["before"] += FileAccess.get_file_as_bytes(src_ctex).size()
	stats["after"] += data.size()


## <dir>/<name>.music.pck from _side (the phone pack's name loses its "-phone": one shared file).
func _write_music_pack() -> void:
	var base := _path.get_file().get_basename().trim_suffix("-phone")
	var dst := _path.get_base_dir().path_join(base + ".music.pck")
	if not dst.is_absolute_path():
		dst = ProjectSettings.globalize_path("res://").path_join(dst)
	var pk := PCKPacker.new()
	var err := pk.pck_start(dst)
	for e: Array in _side:
		if err == OK:
			err = pk.add_file(String(e[0]), String(e[1]))
	if err == OK:
		err = pk.flush(false)
	print("web demo music pack: %d loops -> %s (%s)" % [int(stats.get("n_side", 0)), dst, "ok" if err == OK else "FAILED %d" % err])


func _has_ffmpeg() -> bool:
	if _ffmpeg < 0:
		_ffmpeg = 1 if OS.execute("ffmpeg", ["-hide_banner", "-version"], [], false) == 0 else 0
		if _ffmpeg == 0:
			print("web demo audio: ffmpeg not found; music ships at full quality")
	return _ffmpeg == 1


func _export_ogg(path: String) -> void:
	if not OGG_DIRS.any(func(d: String) -> bool: return path.begins_with(d)) or not _has_ffmpeg():
		return
	var imp := ConfigFile.new()
	if imp.load(path + ".import") != OK:
		return
	var src_imp := String(imp.get_value("remap", "path", ""))
	var key := "%s-q%d.res" % [path.get_file().get_basename() + "-" + str(path.hash()), OGG_QUALITY]
	var cached := CACHE + "/" + key
	if not FileAccess.file_exists(cached) or FileAccess.get_modified_time(cached) < FileAccess.get_modified_time(path + ".import"):
		var tmp := ProjectSettings.globalize_path(CACHE + "/tmp.ogg")
		var err := OS.execute("ffmpeg", ["-hide_banner", "-loglevel", "error", "-y", "-i", ProjectSettings.globalize_path(path),
			"-c:a", "libvorbis", "-q:a", str(OGG_QUALITY), tmp], [], false)
		if err != 0:
			return
		var orig := load(path) as AudioStreamOggVorbis
		var st := AudioStreamOggVorbis.load_from_file(tmp)
		if st == null or orig == null:
			return
		for prop in ["loop", "loop_offset", "bpm", "beat_count", "bar_beats"]:
			st.set(prop, orig.get(prop))
		if ResourceSaver.save(st, cached) != OK:
			return
	var data := FileAccess.get_file_as_bytes(cached)
	if data.is_empty():
		return
	var target := "res://.godot/imported/" + key
	skip()
	if _web and SIDE_MUSIC.any(func(d: String) -> bool: return path.begins_with(d)):
		var imp_file := CACHE + "/" + key + ".import"
		var f := FileAccess.open(imp_file, FileAccess.WRITE)
		if f != null:
			f.store_string("[remap]\n\nimporter=\"oggvorbisstr\"\ntype=\"AudioStreamOggVorbis\"\npath=\"%s\"\n" % target)
			f.close()
			_side.append([path + ".import", ProjectSettings.globalize_path(imp_file)])
			_side.append([target, ProjectSettings.globalize_path(cached)])
			stats["n_side"] = int(stats.get("n_side", 0)) + 1
			stats["n_ogg"] = int(stats.get("n_ogg", 0)) + 1
			stats["ogg_before"] = int(stats.get("ogg_before", 0)) + FileAccess.get_file_as_bytes(src_imp).size()
			stats["ogg_after"] = int(stats.get("ogg_after", 0)) + data.size()
			return
	add_file(path + ".import", ("[remap]\n\nimporter=\"oggvorbisstr\"\ntype=\"AudioStreamOggVorbis\"\npath=\"%s\"\n" % target).to_utf8_buffer(), false)
	add_file(target, data, false)
	stats["n_ogg"] = int(stats.get("n_ogg", 0)) + 1
	stats["ogg_before"] = int(stats.get("ogg_before", 0)) + FileAccess.get_file_as_bytes(src_imp).size()
	stats["ogg_after"] = int(stats.get("ogg_after", 0)) + data.size()
