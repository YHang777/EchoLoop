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
## Progression / Results / Cosmetics, art_kit.gd / cute.gd -> Heist3D): keep them that way, or
## a group swallows the next one again (tools/web/boot_check.mjs shows the steps' long tasks).

## One group a frame. Settings (an autoload) already compiled the lowest layer (settings, ui,
## gfx, palette, art) inside the engine's start.
const STEPS := [
	"res://scripts/level.gd",              # the simulation: level, actor, devices, gear, levelgen, modes...
	"res://scripts/cute.gd",               # the figures and the 3D kit (cute, art kit)
	"res://scripts/props/prop_parts.gd",   # props
	"res://scripts/gadget_models.gd",
	"res://scripts/heist3d.gd",            # the 3D view, HUD, menus, progression
	"res://scripts/game.gd",               # the game itself, hideout, cinematic, tutorial
]
const MAIN := "res://scenes/main.tscn"

var _held: Array = []     # (keeps the compiled scripts alive until the game holds them itself)
var _i := 0
var _warm: Array = []    # Callables, one a frame


func _ready() -> void:
	WebBoot.step("scripts")


func _process(_delta: float) -> void:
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
		_held.append((_warm.pop_front() as Callable).call())
		if _warm.is_empty():
			WebBoot.step("shaders")
		return
	set_process(false)
	get_tree().change_scene_to_file(MAIN)


func _exit_tree() -> void:
	for x in _held:
		if x is Node and is_instance_valid(x) and not (x as Node).is_inside_tree():
			(x as Node).free()     # (the warm-up's stand-alone quads: their shaders stay compiled)
	_held.clear()
