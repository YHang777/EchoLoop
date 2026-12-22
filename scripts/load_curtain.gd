class_name LoadCurtain
extends CanvasLayer
## Hides the level-load hitch (client-side, visual only; never touches the sim).
##
## Building a heist (Heist3D.build) is a long synchronous step, and the frame after it pays
## for the engine work the build deferred (primitive meshes, material shaders, ~3000 render
## instances: ~100-150 ms on a Legend map, even with the level hidden). Instead of a frozen
## frame of the menu / briefing followed by a stutter, the curtain is put on screen *before*
## the build (`RenderingServer.force_draw`), stays up, opaque, while the first frames of the
## new level settle, then fades out over the briefing overview and hides itself entirely.

const HOLD_FRAMES := 4      # frames after the build kept fully covered (the deferred work + first draws)
const HOLD_MIN := 0.12      # s
const FADE := 0.3           # s

var _rect: ColorRect
var _label: Label
var _frames := 0
var _t := 0.0
var _up := false
var _drawn_at := 0
var _last_us := 0


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS     # fades out even while the tree is paused
	_rect = ColorRect.new()
	_rect.color = Color(0.02, 0.022, 0.03)
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)
	_label = Label.new()
	_label.text = "CASING THE JOINT..."
	_label.add_theme_color_override("font_color", Color(Gfx.GOLD, 0.8))
	_label.add_theme_font_size_override("font_size", 18)
	_label.set_anchors_preset(Control.PRESET_CENTER)
	_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_label.grow_vertical = Control.GROW_DIRECTION_BOTH
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rect.add_child(_label)
	# kept drawn (recorded) but transparent, so showing it is just a modulate change that
	# force_draw can present on the spot
	_rect.modulate.a = 0.0
	_drawn_at = Engine.get_process_frames() + 2


## Covers the screen right now (presents one frame with the curtain) before a heavy build.
func cover() -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	_frames = HOLD_FRAMES
	_t = 0.0
	_up = true
	_rect.visible = true
	_label.visible = true
	_rect.modulate.a = 1.0
	RenderingServer.force_draw(true)


## True while the curtain covers (or is still fading off) the screen.
func is_up() -> bool:
	return _up


func _process(_delta: float) -> void:
	if not _up:
		if _rect.visible and Engine.get_process_frames() > _drawn_at:
			_hide()      # (drawn once: its commands stay recorded while hidden)
		return
	var now := Time.get_ticks_usec()
	if _frames > 0:
		_frames -= 1
		_last_us = now
		return
	# wall-clock time (each step capped), not the frame delta: a long build frame or a
	# time-scaled tree must not leave a half-faded curtain and its label over the level
	_t += clampf((now - _last_us) / 1e6, 0.0, 0.05)
	_last_us = now
	if _t < HOLD_MIN:
		return
	var k := clampf((_t - HOLD_MIN) / FADE, 0.0, 1.0)
	_rect.modulate.a = 1.0 - k * k * (3.0 - 2.0 * k)
	_label.visible = k < 0.6       # the text goes first: never a faint caption over the scene
	if k >= 1.0:
		_up = false
		_hide()


func _hide() -> void:
	_rect.modulate.a = 0.0
	_rect.visible = false
	_label.visible = false
