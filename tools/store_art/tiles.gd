extends "res://tools/make_icons.gd"
## Store app tile icons (1:1) from the same crew render and tile design as the app icon
## (tools/make_icons.gd), full-bleed so the Store's own rounding/plating looks right.
## Run: godot --path . --script res://tools/store_art/tiles.gd -- --no-save
## Writes packaging/store_assets/tiles/app_tile_{300x300,150x150,71x71}.png (does not touch icon.png).

const TILE_OUT := "res://packaging/store_assets/tiles/"


func _run() -> void:
	root.transparent_bg = true
	await _frames(2)
	_fig_tex = ImageTexture.create_from_image(await _render_figure())
	_vp2d = SubViewport.new()
	_vp2d.transparent_bg = true
	_vp2d.disable_3d = true
	_vp2d.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp2d)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TILE_OUT))
	for px in [300, 150, 71]:
		var img: Image = await _compose(Vector2i(px, px), "tile")
		img.convert(Image.FORMAT_RGB8)    # opaque: the tile is full-bleed
		_save(img, TILE_OUT + "app_tile_%dx%d.png" % [px, px])
		print("tile ", px)
	quit()
