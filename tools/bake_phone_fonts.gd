extends SceneTree
## Bakes the phone's distance-field fonts (docs/WEB_DEMO.md, "Phone fonts baked"): each UI face
## set up exactly as Gfx._file sets it up on a phone (multichannel SDF, pixel range 32), with the
## glyphs the UI uses already generated (plain and tabular figures), saved with its glyph cache
## to assets/fonts/msdf/*.res. The phone pack loads these instead of the .ttf, so no glyph is
## generated at run time (each one cost ~45 ms on the dev laptop's browser, several times that
## on a phone: the title's first frame spent ~1.2 s on them, the briefing's another ~1.2 s).
## Only the "Web Demo Phone" preset ships them (export_presets.cfg excludes them elsewhere).
## Run after changing a font or Gfx._file's phone settings:
##   godot --headless --path . -s res://tools/bake_phone_fonts.gd -- --no-save

const FACES := ["Inter-Regular.ttf", "Inter-SemiBold.ttf", "Inter-Bold.ttf", "BarlowCondensed-SemiBold.ttf", "BarlowCondensed-Bold.ttf"]
const OUT := "res://assets/fonts/msdf/"
## Letters, figures and plain punctuation always (plain and tabular figures), plus the glyphs a
## played session made (tools/phone_glyphs.txt: the `[stats] glyphs` line of a phone run with
## `?stats&hide=glyphs`, built without these baked files). Not every glyph of every face: each is
## a 112 x 112 RGBA image in the phone's memory and on its GPU (~50 KB), ~30 MB for all of them.
const GLYPHS := " !\"%&'()+,-./0123456789:?ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
const GLYPHS_CAPS := " !%&'()+,-./0123456789:?ABCDEFGHIJKLMNOPQRSTUVWXYZ"     # (the condensed faces: headings, figures)
const USED := "res://tools/phone_glyphs.txt"


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for face: String in FACES:
		var t := Time.get_ticks_msec()
		var src: FontFile = load("res://assets/fonts/" + face)
		var ff := FontFile.new()
		ff.data = src.data
		Gfx.phone_font_setup(ff)
		ff.set_meta(&"echo_baked", true)
		var v := FontVariation.new()      # (tabular figures are other glyphs: Gfx._var turns them on)
		v.base_font = ff
		v.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
		var used: PackedStringArray = _used().get(face, PackedStringArray())
		if face.begins_with("Inter-Bold") and used.is_empty():
			print("skipped %s (no glyph used: only a fallback)" % face)
			continue
		var base: String = GLYPHS_CAPS if face.begins_with("Barlow") else GLYPHS
		ff.get_string_size(base, HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
		v.get_string_size(base, HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
		var sz: Vector2i = ff.get_size_cache_list(0)[0]
		for g in used:
			ff.render_glyph(0, sz, int(g))
		_repack(ff, sz)
		var path: String = OUT + face.get_basename() + ".res"
		var err := ResourceSaver.save(ff, path, ResourceSaver.FLAG_COMPRESS)
		print("baked %s: %d glyphs (%d made in the session), %d ms, %s, %d KB" % [face, ff.get_glyph_list(0, sz).size(), used.size(),
			Time.get_ticks_msec() - t, error_string(err),
			FileAccess.get_file_as_bytes(path).size() / 1024])
	quit()


## tools/phone_glyphs.txt: "Inter-Regular.ttf: 3 4 5 ...; BarlowCondensed-Bold.ttf: ..." -> file -> glyph indices
func _used() -> Dictionary:
	var out := {}
	if not FileAccess.file_exists(USED):
		return out
	for part in FileAccess.get_file_as_string(USED).strip_edges().split(";"):
		var kv := part.split(":")
		if kv.size() == 2:
			out[kv[0].strip_edges()] = kv[1].strip_edges().split(" ", false)
	return out


## All of a face's glyphs onto one texture. The engine puts glyphs on 512 x 512 pages in the order
## they were made; text whose letters sit on different pages breaks the 2D batch at every page
## change (the baked faces span 4-5 pages each: a heist's canvas draws went 91 -> ~150). Shelf
## packed, tallest first, 1 px apart as the engine packs them; the shelves' free space is kept as
## the texture's packing offsets, so a glyph made at run time goes into a gap or a new page.
const ATLAS_W := 2048


func _repack(ff: FontFile, sz: Vector2i) -> void:
	var glyphs: Array = []
	for g in ff.get_glyph_list(0, sz):
		var ti := ff.get_glyph_texture_idx(0, sz, g)
		var uv := ff.get_glyph_uv_rect(0, sz, g)
		if ti >= 0 and uv.size.x > 0 and uv.size.y > 0:
			glyphs.append([g, ti, uv])
	glyphs.sort_custom(func(a, b): return a[2].size.y > b[2].size.y)
	var pages: Array = []
	for i in ff.get_texture_count(0, sz):
		pages.append(ff.get_texture_image(0, sz, i))
	var fmt: int = (pages[0] as Image).get_format()
	# shelves: [x, y, h]
	var x := 1
	var y := 1
	var shelf_h := 0
	var shelves: Array = []
	var place := {}
	for e in glyphs:
		var r: Rect2 = e[2]
		var w := int(r.size.x)
		var h := int(r.size.y)
		if x + w + 1 > ATLAS_W:
			shelves.append([x, y, shelf_h])
			y += shelf_h + 1
			x = 1
			shelf_h = 0
		place[e[0]] = Vector2i(x, y)
		x += w + 1
		shelf_h = maxi(shelf_h, h)
	shelves.append([x, y, shelf_h])
	var used_h := y + shelf_h + 1
	var atlas_h := (used_h + 3) / 4 * 4     # (not a power of two: WebGL 2 takes any size, and a 1024 page would be half empty)
	var atlas := Image.create_empty(ATLAS_W, atlas_h, false, fmt)
	for e in glyphs:
		var r: Rect2 = e[2]
		atlas.blit_rect(pages[e[1]], Rect2i(r), place[e[0]])
	for i in range(ff.get_texture_count(0, sz) - 1, -1, -1):
		ff.remove_texture(0, sz, i)
	ff.set_texture_image(0, sz, 0, atlas)
	for e in glyphs:
		var r: Rect2 = e[2]
		ff.set_glyph_texture_idx(0, sz, e[0], 0)
		ff.set_glyph_uv_rect(0, sz, e[0], Rect2(Vector2(place[e[0]]), r.size))
	var offs := PackedInt32Array()
	for sh in shelves:
		offs.append_array([sh[0], sh[1], ATLAS_W - sh[0], sh[2]])
	var bottom: int = used_h
	if bottom < atlas_h:
		offs.append_array([0, bottom, ATLAS_W, atlas_h - bottom])     # (free rows below: a shelf of their own)
	ff.set_texture_offsets(0, sz, 0, offs)
	print("  repacked %d glyphs from %d pages into %d x %d" % [glyphs.size(), pages.size(), ATLAS_W, atlas_h])
