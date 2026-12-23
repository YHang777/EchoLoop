extends SceneTree
## Side-by-side before / after sheets from art_shots.gd output (headless is fine):
##   godot --headless --path . --script res://tests/playtest/art_compare.gd -- a=before b=after views=docks_fp,docks_tp,...
## Writes shots/art_cmp_<view>.png: the two frames at half size, left / right.


func _initialize() -> void:
	var a := "before"
	var b := "after"
	var views: Array = []
	var pre := "cmp"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("a="):
			a = arg.substr(2)
		elif arg.begins_with("b="):
			b = arg.substr(2)
		elif arg.begins_with("out="):
			pre = arg.substr(4)
		elif arg.begins_with("views="):
			views = Array(arg.substr(6).split(","))
	for v in views:
		var ia := Image.load_from_file(ProjectSettings.globalize_path("res://shots/art_%s_%s.png" % [a, v]))
		var ib := Image.load_from_file(ProjectSettings.globalize_path("res://shots/art_%s_%s.png" % [b, v]))
		if ia == null or ib == null:
			print("missing ", v)
			continue
		var w := ia.get_width() / 2
		var h := ia.get_height() / 2
		ia.convert(Image.FORMAT_RGB8)
		ib.convert(Image.FORMAT_RGB8)
		ia.resize(w, h, Image.INTERPOLATE_LANCZOS)
		ib.resize(w, h, Image.INTERPOLATE_LANCZOS)
		var out := Image.create(w * 2 + 8, h, false, Image.FORMAT_RGB8)
		out.fill(Color(0.02, 0.02, 0.03))
		out.blit_rect(ia, Rect2i(0, 0, w, h), Vector2i(0, 0))
		out.blit_rect(ib, Rect2i(0, 0, w, h), Vector2i(w + 8, 0))
		out.save_png(ProjectSettings.globalize_path("res://shots/art_%s_%s.png" % [pre, v]))
		print("cmp ", v)
	quit()
