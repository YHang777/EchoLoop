extends Node
## The browser's start-up scene (project.godot `run/main_scene.web`; the desktop starts straight
## on scenes/main.tscn). Never touches the simulation: it only decides WHEN scripts compile.
##
## A browser runs the game on the page's own thread, and nothing paints while one engine call
## runs. Opening scenes/main.tscn directly compiled all ~90 GDScript files in one go (game.gd
## reaches every script; GDScript compiles a script's whole dependency group at once) inside
## the engine's start-up task: ~2.3 s of compiling on top of ~1.6 s of engine start, a 4-5 s
## freeze after "Click to start" (Chrome's "Page unresponsive" was near). Here the engine's
## first frame only shows this empty scene; then each frame compiles one group of scripts
## (STEPS, lowest layer first, so a group never pulls in a later one), and last the game's
## scene opens. The page's loading bar keeps moving between the steps.
##
## The groups exist because a few cross-layer calls go by path instead of by class name
## (palette.gd -> ArtKit, settings.gd -> DemoMode, level.gd -> GadgetIcons, modes.gd ->
## Progression / Results / Cosmetics, art_kit.gd / cute.gd -> Heist3D, echo_marks / ping /
## label_layout / gear_hud / results / twists_hud -> Hud, heist3d / stealth_fx / payout_ui ->
## HudFx; docs/WEB_DEMO.md): keep them that way, or a group swallows the next one again
## (tools/web/boot_check.mjs shows the steps' long tasks, the console the [boot] scripts lines).
## Then the title floor's shader is drawn once on a tiny quad (Heist3D.web_warm_steps), behind
## the page's loading screen, so it doesn't compile in the title map's first frame.

## One group a frame. Settings (an autoload) already compiled the lowest layer (settings, ui,
## gfx, palette, art) inside the engine's start.
const STEPS := [
	"res://scripts/level.gd",              # the simulation: level, actor, devices, gear, levelgen, modes...
	"res://scripts/cute.gd",               # the figures and the 3D kit (cute, art kit)
	"res://scripts/props/prop_parts.gd",   # props
	"res://scripts/gadget_models.gd",
	"res://scripts/heist3d.gd",            # the 3D view and its effects, sound
	"res://scripts/progression.gd",        # progression, the hideout's menus, results, payout
	"res://scripts/game.gd",               # the HUD, net, the game itself, hideout, film, tutorial
]
const MAIN := "res://scenes/main.tscn"

var _held: Array = []     # (keeps the compiled scripts alive until the game holds them itself)
var _i := 0
var _frames := 0
var _warm: Array = []    # Callables, one a frame
var _cam: Camera3D


func _ready() -> void:
	WebBoot.step("scripts")


func _process(_delta: float) -> void:
	_frames += 1
	if _frames == 1:
		return     # (the engine's first frame runs inside its start-up task: nothing more in it)
	if _i < STEPS.size():
		var t := Time.get_ticks_msec()
		_held.append(load(STEPS[_i]))
		print("[boot] scripts %d/%d %s %d ms" % [_i + 1, STEPS.size(), STEPS[_i].get_file(), Time.get_ticks_msec() - t])
		_i += 1
		if _i == STEPS.size():
			_warm = load("res://scripts/heist3d.gd").web_warm_steps()
			WebBoot.step("scripts_done")
		return
	if not _warm.is_empty():
		# the title map's heaviest shaders, one a frame: each compiles at the end of this frame
		# (Heist3D.web_warm_steps), not all together in the frame that builds the map
		var r = (_warm.pop_front() as Callable).call()
		var mi := r as MeshInstance3D
		if mi == null:     # a material: on a tiny quad in front of a camera (a material's programs
			mi = MeshInstance3D.new()     # compile the first time something draws with it)
			var q := QuadMesh.new()
			q.size = Vector2(0.01, 0.01)
			mi.mesh = q
			mi.material_override = r
		if _cam == null:     # (drawn behind the page's loading screen: the canvas isn't shown yet)
			_cam = Camera3D.new()
			add_child(_cam)
			_cam.make_current()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(0, 0, -1)
		add_child(mi)
		if _warm.is_empty():
			WebBoot.step("shaders")
		return
	set_process(false)
	get_tree().change_scene_to_file(MAIN)
