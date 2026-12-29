class_name GameSettings
extends Node
## Client-side settings (autoload "Settings"): graphics, audio, input mapping and
## accessibility, saved in user://settings.cfg (separate from the save file).
##
## NOTHING here may touch the simulation (actor.gd / level.gd / game.gd sim_tick,
## world_hash). Graphics and audio only change how things look and sound; input
## settings only change how the local player's input frame is produced, and those
## frames are what lockstep sends, so every PC still simulates the same thing.
##
## Settings reach the renderer without editing the renderer: 3D SubViewports,
## WorldEnvironments, lights and particles are picked up as they enter the tree
## (SceneTree.node_added) and configured a frame later.

signal changed(key: String)

const PATH := "user://settings.cfg"
const LEGACY_SAVE := "user://echo_loop_save.cfg"
## COMFORT (tab 4): colour-blind palettes, camera shake, sound captions, hold or toggle.
## (a phone or tablet adds TOUCH: its on-screen controls, tab 5)
var TABS: Array = ["GRAPHICS", "AUDIO", "CONTROLS", "GAMEPLAY", "COMFORT"] + (["TOUCH"] if Touch.on else [])
const COMFORT_TAB := 4
const TOUCH_TAB := 5
const BUSES := ["Music", "SFX", "Ambience", "UI", "World", "Voice"]
const REVERT_SECONDS := 15.0
const DISPLAY_KEYS := ["display_mode", "monitor", "resolution"]
const MIN_WINDOW := Vector2i(640, 360)     # the HUD and menus need at least this much room
const PRESET_KEYS := ["shadows", "shadow_distance", "ssao", "glow", "vol_fog", "particles", "reflections", "gi"]
## Quality presets (Low, Medium, High, Ultra) for every PRESET_KEYS option.
const PRESETS := {
	"shadows": [1, 2, 2, 4],        # High = the shipped look (2048 atlas); Ultra spends more
	"shadow_distance": [20.0, 35.0, 60.0, 100.0],
	"ssao": [0, 0, 0, 3],          # SSAO needs the normal buffer + MSAA resolves: ~1.5 ms at 1080p, Ultra only
	"glow": [false, true, true, true],
	"vol_fog": [0, 0, 1, 2],
	"particles": [0, 1, 2, 2],
	"reflections": [0, 1, 1, 2],   # 1: reflection probes (baked once per heist), 2: + screen-space reflections
	"gi": [0, 0, 0, 2],            # 1: SSIL bounce light, 2: + SDFGI
}
const SHADOW_ATLAS := [0, 1024, 2048, 4096, 8192]
const SHADOW_FILTER := [0, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW,
	RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH]
const SSAO_Q := [0, RenderingServer.ENV_SSAO_QUALITY_LOW, RenderingServer.ENV_SSAO_QUALITY_MEDIUM,
	RenderingServer.ENV_SSAO_QUALITY_HIGH, RenderingServer.ENV_SSAO_QUALITY_ULTRA]
const PARTICLE_K := [0.35, 0.65, 1.0]
const FPS_CAPS := [30, 60, 120, 144, 165, 240, 0]
const RESOLUTIONS := [Vector2i(1152, 648), Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1366, 768),
	Vector2i(1440, 900), Vector2i(1600, 900), Vector2i(1680, 1050), Vector2i(1920, 1080), Vector2i(1920, 1200),
	Vector2i(2560, 1080), Vector2i(2560, 1440), Vector2i(2560, 1600), Vector2i(3440, 1440), Vector2i(3840, 2160)]

## Rebindable gameplay actions: [action, label]. Each has 3 slots: key, alternate key, gamepad.
const ACTIONS := [
	["p1_up", "Move forward"], ["p1_down", "Move back"], ["p1_left", "Strafe left"], ["p1_right", "Strafe right"],
	["p1_sprint", "Sprint"], ["p1_use", "Use / interact"], ["p1_throw", "Throw / shove"],
	["p1_ping", "Ping (hold: wheel)"], ["p1_note", "Echo note (hold: pick)"], ["p1_emote", "Emote (hold: wheel)"], ["p1_tablet", "Planning tablet"], ["p1_done", "I'm done (end loop)"],
	["p1_camera", "Switch camera view"], ["p1_gadget1", "Gadget: kit slot 1"], ["p1_gadget2", "Gadget: kit slot 2"],
	["p1_gadget3", "Gadget: kit slot 3"],
]
const DEFAULT_BINDS := {
	"p1_up": ["k:%d" % KEY_W, "k:%d" % KEY_UP, ""], "p1_down": ["k:%d" % KEY_S, "k:%d" % KEY_DOWN, ""],
	"p1_left": ["k:%d" % KEY_A, "k:%d" % KEY_LEFT, ""], "p1_right": ["k:%d" % KEY_D, "k:%d" % KEY_RIGHT, ""],
	"p1_sprint": ["k:%d" % KEY_SHIFT, "", "ja:%d:1" % JOY_AXIS_TRIGGER_LEFT],
	"p1_use": ["k:%d" % KEY_E, "", "jb:%d" % JOY_BUTTON_A], "p1_throw": ["k:%d" % KEY_F, "", "jb:%d" % JOY_BUTTON_X],
	"p1_ping": ["k:%d" % KEY_Q, "m:%d" % MOUSE_BUTTON_MIDDLE, "jb:%d" % JOY_BUTTON_Y],
	# an echo note for your next loops (scripts/echo_marks.gd): LB is free in a loop (the briefing uses it for tabs)
	"p1_note": ["k:%d" % KEY_Z, "", "jb:%d" % JOY_BUTTON_LEFT_SHOULDER],
	# D-pad up is gadget slot 1, so the emote wheel's pad button is D-pad left (free in a loop)
	"p1_emote": ["k:%d" % KEY_T, "", "jb:%d" % JOY_BUTTON_DPAD_LEFT],
	"p1_tablet": ["k:%d" % KEY_TAB, "", "jb:%d" % JOY_BUTTON_BACK],
	# not Enter: Enter confirms every menu (and starts the loop), so it would end loops by accident
	"p1_done": ["k:%d" % KEY_G, "", "jb:%d" % JOY_BUTTON_RIGHT_SHOULDER],
	"p1_camera": ["k:%d" % KEY_V, "", "jb:%d" % JOY_BUTTON_RIGHT_STICK],
	"p1_gadget1": ["k:%d" % KEY_1, "", "jb:%d" % JOY_BUTTON_DPAD_UP],
	"p1_gadget2": ["k:%d" % KEY_2, "", "jb:%d" % JOY_BUTTON_DPAD_DOWN],
	"p1_gadget3": ["k:%d" % KEY_3, "", "jb:%d" % JOY_BUTTON_DPAD_RIGHT],
}
## Keys the menus need; they can't be bound to a gameplay action.
const RESERVED_KEYS := [KEY_ESCAPE]

## Colour-blind palettes (Off, Deuteranopia, Protanopia, Tritanopia): scripts/palette.gd.
const PALETTES := Palette.SETS
## settings.cfg's palette numbering: 1 had one red-green set and 2 was Tritanopia; version 2
## splits red-green into Deuteranopia (1) and Protanopia (2), so Tritanopia moved to 3.
const PALETTE_V := 2

static var _inst: GameSettings

var path := PATH
var persist := true            # false with `-- --no-save` (tests, bots, shots): never read or write the file
var load_msg := ""             # for the title: settings.cfg was damaged (restored from its backup / defaults)
var values := {}
var player_name := ""          # the name the crew sees online (online_rooms.gd), [profile] name in settings.cfg
var binds := {}                # action -> [3 serialized events]
var schema: Array = []         # rows, see _build_schema()
var using_pad := false         # the last input came from a gamepad (HUD glyphs follow it)
var game: Node                 # game.gd, when one is running (vibration, ui callbacks)
var ui: Control                # settings_ui.gd
var revert_until := -1.0       # a display change waits to be kept (Time in s), or -1
var _revert_vals := {}
var _toggled := {}             # hold/toggle actions: action -> latched on
var _was_pressed := {}
var use_toggle := HoldToggle.new()   # Settings > Comfort > Hold actions: tap to toggle (USE held)
var _vp: Array = []            # weakrefs: 3D SubViewports
var _envs: Array = []          # weakrefs: WorldEnvironments
var _pending: Array = []       # nodes that entered the tree this frame (configured next frame)
var _fps_ui: Control
var _rumble_seen := {}
var _focus_muted := false


static func inst() -> GameSettings:
	if _inst == null or not is_instance_valid(_inst):
		var s := GameSettings.new()
		s.name = "Settings"
		var tree := Engine.get_main_loop() as SceneTree
		_inst = s
		s._setup()
		if tree != null and tree.root != null:
			tree.root.add_child.call_deferred(s)
	return _inst


func _init() -> void:
	if _inst == null:
		_inst = self


func _enter_tree() -> void:
	if _inst == null or not is_instance_valid(_inst):
		_inst = self
	if schema.is_empty():
		_setup()


func _setup() -> void:
	persist = not ("--no-save" in OS.get_cmdline_user_args())
	_build_schema()
	reset_all(false)
	_ensure_buses()
	if persist:
		load_file()
	apply_bindings()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_on_node_added)
	var layer := CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	_fps_ui = Control.new()
	_fps_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fps_ui.draw.connect(_draw_fps)
	layer.add_child(_fps_ui)
	load("res://scripts/bug_log.gd").install(self)     # the bug report's recent log lines and frame times (memory only)
	ui = load("res://scripts/settings_ui.gd").new()
	ui.settings = self
	layer.add_child(ui)
	apply_all(persist and DisplayServer.get_name() != "headless")
	_smooth_start()


# ---------------------------------------------------------------- schema

## Browser defaults: a browser tab shares one CPU thread with the page, so the demo starts at
## 60 fps and the Medium preset (the player can still raise either).
## The browser page's frame pacing on a high-refresh screen (packaging/web/shell.html echoPace):
## the even frame rate it runs the game at, or 0 when the game's own cap paces it.
static func web_pace() -> int:
	if not OS.has_feature("web"):
		return 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--web-pace="):
			return clampi(int(a.get_slice("=", 1)), 0, 400)
	return 0


## The phone tier's version (load_file): bumped when WEB_TOUCH's graphics change.
const PHONE_V := 2
## Phones: 1 = the walkable hideout became their default (load_file moves an older file once).
const HIDEOUT_V := 1
## (fps_limit 6 "Unlimited": in a browser that is the screen's own refresh rate, one frame per
## requestAnimationFrame, so a 144 Hz screen gets 144 when the frame fits, not a 60 cap)
const WEB_DEFAULTS := {"fps_limit": 6, "preset": 1, "aa": 1}
## ...and on a built-in (integrated) GPU, as the page reports it (--web-gpu=integrated,
## packaging/web/shell.html): no MSAA, shadows and glow off and a lower 3D resolution, measured
## to hold 60 fps in a heist on an Intel UHD at 1080p. Only first-run defaults: the player's own
## Settings choices are kept.
const WEB_INTEGRATED := {"fps_limit": 6, "preset": 4, "aa": 0, "shadows": 0, "shadow_distance": 20.0, "glow": false,
	"particles": 0, "reflections": 0, "render_scale": 60.0}
## ...and on a phone or tablet (--web-touch, scripts/touch.gd): the built-in GPU level with the
## 3D view at half resolution (the HUD stays sharp) and no frame cap: the game follows the
## screen's refresh (60, 90 or 120 Hz; Settings can cap it at 30 to save battery). The hideout
## is the walkable room (and online, the walkable waiting lobby) like a PC's: it takes touch
## (stick, drag-to-look, Use / Menu buttons), and its programs are in the phone pack's shader
## prelink list ("hideout" group, packaging/web/shaders_phone.txt), so its first entry no longer
## compiles them. Settings > Gameplay > Hideout: Menu keeps the tap-friendly menu.
const WEB_TOUCH := {"fps_limit": 6, "preset": 4, "aa": 0, "shadows": 0, "shadow_distance": 20.0, "glow": false,
	"particles": 0, "reflections": 0, "render_scale": 50.0, "hideout_mode": 0,
	"sprint_mode": 1, "tablet_mode": 1}


func _row(id: String, tab: int, section: String, label: String, type: String, def, extra := {}) -> void:
	if OS.has_feature("web") and id in PRESET_KEYS:
		def = PRESETS[id][int(WEB_DEFAULTS["preset"])]     # the web preset's real values, not only its label
	if OS.has_feature("web") and WEB_DEFAULTS.has(id):
		def = WEB_DEFAULTS[id]
	if OS.has_feature("web") and "--web-gpu=integrated" in OS.get_cmdline_user_args() and WEB_INTEGRATED.has(id):
		def = WEB_INTEGRATED[id]
	if Touch.on and WEB_TOUCH.has(id):
		def = WEB_TOUCH[id]
	var r := {"id": id, "tab": tab, "section": section, "label": label, "type": type, "default": def}
	r.merge(extra)
	schema.append(r)
	_defaults[id] = def


func _build_schema() -> void:
	schema.clear()
	var G := 0
	var A := 1
	var C := 2
	var P := 3
	# ---- graphics
	_row("display_mode", G, "DISPLAY", "Display mode", "choice", 0, {"opts": ["Windowed", "Borderless fullscreen", "Exclusive fullscreen"],
		"desc": "Windowed; Borderless (covers the monitor, quick to alt-tab); or Fullscreen (exclusive: lowest latency, slower to alt-tab)."})
	_row("monitor", G, "DISPLAY", "Monitor", "list", 0,
		{"desc": "Which monitor the game opens on."})
	_row("resolution", G, "DISPLAY", "Resolution", "list", "1600x900",
		{"desc": "Window size. Fullscreen modes always use the monitor's own resolution: use Render scale to render fewer pixels."})
	_row("vsync", G, "DISPLAY", "VSync", "choice", 1, {"opts": ["Off", "On", "Adaptive", "Mailbox"],
		"desc": "On: no tearing. Adaptive: tears only when the frame rate drops below the refresh rate. Mailbox: no tearing with lower latency (if the driver supports it)."})
	_row("smooth_mode", G, "DISPLAY", "Smooth mode", "choice", 0, {"opts": ["Auto", "Off"],
		"desc": "Auto: on a slower phone or computer the game lowers its 3D resolution and a few effects by itself to keep play smooth, and says so once. It never changes a setting you picked yourself. Off: your settings exactly as they are."})
	_row("smooth_on", G, "", "", "data", 0)     # (0: not on; 1: on from the device's hints; 2: on from the frame rate measured in play)
	_row("smooth_picked", G, "", "", "data", "")     # (the SMOOTH_KEYS the player set themselves, comma-separated: smooth mode leaves them alone)
	_row("fps_limit", G, "DISPLAY", "Frame rate limit", "choice", 6, {"opts": ["30", "60", "120", "144", "165", "240", "Unlimited"],
		"desc": "Caps rendered frames per second. The game itself always runs at 60 ticks per second."})
	_row("render_scale", G, "DISPLAY", "Render scale", "slider", 100.0, {"min": 50.0, "max": 100.0, "step": 5.0, "fmt": "%d%%",
		"desc": "Renders the 3D scene at a lower resolution and upscales it. The HUD stays sharp."})
	_row("upscaler", G, "DISPLAY", "Upscaler", "choice", 0, {"opts": ["Bilinear", "AMD FSR 1.0", "AMD FSR 2.2"],
		"desc": "How a reduced render scale is upscaled. FSR 2.2 is temporal: it also anti-aliases and replaces TAA/MSAA."})
	_row("aa", G, "DISPLAY", "Anti-aliasing", "choice", 5, {"opts": ["Off", "FXAA", "SMAA", "TAA", "MSAA 2x", "MSAA 4x", "MSAA 8x"],
		"desc": "MSAA smooths geometry edges. FXAA / SMAA are cheap post filters. TAA is smoothest in motion but slightly soft."})
	_row("preset", G, "QUALITY", "Quality preset", "choice", 2, {"opts": ["Low", "Medium", "High", "Ultra", "Custom"],
		"desc": "Sets every option below at once. Changing any of them switches to Custom."})
	_row("shadows", G, "QUALITY", "Shadow quality", "choice", 2, {"opts": ["Off", "Low", "Medium", "High", "Ultra"],
		"desc": "Shadow map resolution and softness for ceiling lamps and guard flashlights."})
	_row("shadow_distance", G, "QUALITY", "Shadow distance", "slider", 60.0, {"min": 10.0, "max": 100.0, "step": 5.0, "fmt": "%d m",
		"desc": "Lamps farther away than this stop casting shadows."})
	_row("ssao", G, "QUALITY", "Ambient occlusion", "choice", 0, {"opts": ["Off", "Low", "Medium", "High", "Ultra"],
		"desc": "Screen-space ambient occlusion: soft contact shadows in corners and under props."})
	_row("glow", G, "QUALITY", "Glow / bloom", "toggle", true, {"desc": "Light bleeding from lamps, lasers, screens and loot."})
	_row("vol_fog", G, "QUALITY", "Volumetric fog", "choice", 1, {"opts": ["Off", "Low", "High"],
		"desc": "Hazy air that catches flashlight beams and lamps. High uses a finer fog volume."})
	_row("particles", G, "QUALITY", "Particle density", "choice", 2, {"opts": ["Low", "Medium", "High"],
		"desc": "How many particles effects such as air drafts and dust emit."})
	_row("reflections", G, "QUALITY", "Reflections", "choice", 1, {"opts": ["Off", "Probes", "Probes + screen space"],
		"desc": "Polished floors, glass and steel reflect the room. Screen-space reflections add sharp reflections of lamps and people."})
	_row("gi", G, "QUALITY", "Global illumination", "choice", 0, {"opts": ["Off", "Screen-space bounce", "Bounce + SDFGI"],
		"desc": "Light bouncing off floors and walls into the shadows. SDFGI is the most expensive option."})
	_row("fov", G, "CAMERA", "Field of view", "slider", 100.0, {"min": 70.0, "max": 110.0, "step": 1.0, "fmt": "%d°",
		"desc": "Horizontal field of view in first person (measured at 16:9). Third person uses a little less."})
	_row("film_grain", G, "CAMERA", "Film grain", "toggle", true, {"desc": "A fine film grain over the 3D view."})
	_row("brightness", G, "CAMERA", "Brightness", "slider", 100.0, {"min": 50.0, "max": 150.0, "step": 5.0, "fmt": "%d%%",
		"desc": "Overall brightness of the 3D scene."})
	_row("fps_counter", G, "CAMERA", "Performance overlay", "choice", 0, {"opts": ["Off", "FPS", "FPS + frame time"],
		"desc": "A small counter in the top-left corner."})
	# ---- audio
	_row("vol_master", A, "VOLUME", "Master volume", "slider", 100.0, {"min": 0.0, "max": 100.0, "step": 5.0, "fmt": "%d%%",
		"desc": "Scales every sound in the game: music, effects, ambience, interface and voices."})
	_row("vol_music", A, "VOLUME", "Music", "slider", 100.0, {"min": 0.0, "max": 100.0, "step": 5.0, "fmt": "%d%%",
		"desc": "The score: menu and hideout themes, the heist music that builds when you are spotted, and the stingers."})
	_row("vol_sfx", A, "VOLUME", "Sound effects", "slider", 100.0, {"min": 0.0, "max": 100.0, "step": 5.0, "fmt": "%d%%",
		"desc": "Footsteps, doors, alarms, sirens and the rest of the heist."})
	_row("vol_ambience", A, "VOLUME", "Ambience", "slider", 100.0, {"min": 0.0, "max": 100.0, "step": 5.0, "fmt": "%d%%",
		"desc": "The room you are in: gallery air, bank air-con, casino murmur, water at the docks."})
	_row("vol_ui", A, "VOLUME", "Interface", "slider", 100.0, {"min": 0.0, "max": 100.0, "step": 5.0, "fmt": "%d%%",
		"desc": "Menu clicks in the hideout and here."})
	_row("vol_voice", A, "VOLUME", "Voices", "slider", 100.0, {"min": 0.0, "max": 100.0, "step": 5.0, "fmt": "%d%%",
		"desc": "Crew squeaks, guard chatter, radio calls and their \"huh?\"."})
	_row("dyn_music", A, "MUSIC", "Dynamic music", "toggle", true,
		{"desc": "The heist score follows the action: drums when a guard is near, a groove while you carry loot, a clock in the last ten seconds. Off: three plain layers (calm, tension, chase)."})
	_row("echo_ghosts", A, "MUSIC", "Echo ghost sounds", "toggle", true,
		{"desc": "Your echoes' footsteps, doors and grabs play as faint ghostly sounds, so you can hear the timeline around you."})
	_row("output_device", A, "DEVICE", "Output device", "list", "Default",
		{"desc": "Where sound plays. Default follows the Windows default device."})
	_row("mute_unfocused", A, "DEVICE", "Mute when in background", "toggle", true,
		{"desc": "Silence the game while another window has focus."})
	_row("captions", A, "CAPTIONS", "Intro captions", "choice", 0, {"opts": ["All", "Story only", "Off"],
		"desc": "Text in the intro film. Story only hides the sound-effect captions (KRSSH!)."})
	# ---- controls
	for a in ACTIONS:
		_row(a[0], C, "KEY BINDINGS", a[1], "bind", null, {"desc": "Choose a slot (ENTER, A or a click), then press a key, mouse button or gamepad button. BACKSPACE (or X) clears a slot."})
	_row("reset_binds", C, "KEY BINDINGS", "Reset bindings to defaults", "button", null, {"desc": "Puts every key and button back where it started."})
	_row("mouse_sens", C, "MOUSE", "Mouse sensitivity", "slider", 1.0, {"min": 0.1, "max": 3.0, "step": 0.05, "fmt": "%.2f×",
		"desc": "How far the camera turns per mouse movement."})
	_row("mouse_invert", C, "MOUSE", "Invert mouse Y", "toggle", false, {"desc": "Push the mouse forward to look down."})
	# ---- touch (a phone or tablet only: the TOUCH tab; scripts/touch_layout.gd)
	var T := TOUCH_TAB
	_row("touch_preset", T, "LAYOUT", "Layout", "choice", 0, {"opts": ["Default", "Left-handed", "Compact"],
		"desc": "Default: move on the left, buttons on the right. Left-handed: mirrored. Compact: smaller buttons, more view."})
	_row("touch_edit", T, "LAYOUT", "Edit layout", "button", null,
		{"desc": "Drag the buttons where your thumbs want them, pinch to resize. Saved for this layout."})
	_row("touch_size", T, "BUTTONS", "Button size", "slider", 100.0, {"min": 70.0, "max": 140.0, "step": 5.0, "fmt": "%d%%",
		"desc": "The size of the on-screen buttons. They shrink by themselves if the screen is too small for them."})
	_row("touch_opacity", T, "BUTTONS", "Button opacity", "slider", 85.0, {"min": 30.0, "max": 100.0, "step": 5.0, "fmt": "%d%%",
		"desc": "How solid the buttons look. Lower shows more of the heist behind them."})
	_row("touch_stick", T, "MOVE STICK", "Move stick", "choice", 0, {"opts": ["Floating", "Fixed"],
		"desc": "Floating: the stick appears wherever your thumb lands on its side of the screen. Fixed: it stays in one place."})
	_row("touch_stick_size", T, "MOVE STICK", "Stick size", "slider", 100.0, {"min": 70.0, "max": 140.0, "step": 5.0, "fmt": "%d%%",
		"desc": "How big the move stick is, and how far your thumb travels for full speed."})
	_row("touch_sens", T, "LOOK", "Touch look speed", "slider", 1.0, {"min": 0.3, "max": 3.0, "step": 0.1, "fmt": "%.1f×",
		"desc": "How far the camera turns when you drag on the free part of the screen."})
	_row("touch_layout", T, "", "", "data", "")
	_row("pad_sens", C, "GAMEPAD", "Look sensitivity", "slider", 1.0, {"min": 0.2, "max": 3.0, "step": 0.1, "fmt": "%.2f×",
		"desc": "Right stick turning speed. The left stick moves."})
	_row("pad_invert", C, "GAMEPAD", "Invert stick Y", "toggle", false, {"desc": "Push the right stick up to look down."})
	_row("deadzone", C, "GAMEPAD", "Stick dead zone", "slider", 25.0, {"min": 5.0, "max": 50.0, "step": 1.0, "fmt": "%d%%",
		"desc": "Stick movement smaller than this is ignored (raise it if your stick drifts)."})
	_row("vibration", C, "GAMEPAD", "Vibration", "toggle", true, {"desc": "Rumble when you're spotted, cuffed, or the alarm goes off."})
	_row("glyphs", C, "GAMEPAD", "Button prompts", "choice", 0, {"opts": ["Auto", "Xbox", "PlayStation"],
		"desc": "Which button names the HUD shows when you play with a gamepad."})
	# ---- gameplay / accessibility
	_row("hud_scale", P, "INTERFACE", "HUD size", "slider", 100.0, {"min": 75.0, "max": 100.0, "step": 5.0, "fmt": "%d%%",
		"desc": "Shrinks the in-heist HUD towards the centre of the screen (a safe area for TVs and wide screens)."})
	_row("hideout_mode", P, "INTERFACE", "Hideout", "choice", 0, {"opts": ["Walkable", "Menu"],
		"desc": "Walk around the Print Shop and use its stations, or open the hideout straight as a menu. Tab opens the menu from the walkable hideout too."})
	_row("guided_labels", P, "INTERFACE", "Guided labels", "toggle", false,
		{"desc": "Spell actions out (\"open the door\") instead of showing a key and an icon."})
	_row("third_person", P, "CAMERA", "Start in third person", "toggle", false,
		{"desc": "Use the over-the-shoulder camera by default. You can still switch any time."})
	_row("upnp", P, "ONLINE", "Open port automatically (UPnP)", "toggle", true,
		{"desc": "When you host by direct IP, ask your own router to open UDP port 24680, and close it again when you stop. Nothing is sent anywhere else."})
	_row("bug_report", P, "HELP", "Copy bug report", "button", null,
		{"desc": "Something went wrong? A short report (version, device, recent log) to paste to the developer. No names or codes; nothing is sent."})
	# ---- comfort (accessibility: only on this screen, never in the simulation)
	var K := COMFORT_TAB
	_row("colorblind", K, "VISION", "Colour-blind mode", "choice", 0, {"opts": Palette.MODES,
		"desc": "Recolours the crew, echoes, pings, guard vision cones, lasers, loot, noise rings and danger / safe signals for your eyes. Only on your screen."})
	_row("reduce_flashing", K, "VISION", "Reduce flashing", "toggle", false,
		{"desc": "Alarm lights and police lights pulse slowly instead of strobing, and the spotted flash is softer."})
	_row("camera_shake", K, "MOTION", "Screen shake", "toggle", true, {"desc": "The camera jolts when you're spotted, and the safe's dial jumps on a miss."})
	_row("shake_amount", K, "MOTION", "Shake strength", "slider", 100.0, {"min": 0.0, "max": 100.0, "step": 10.0, "fmt": "%d%%",
		"desc": "How hard every screen shake hits. 0% keeps the camera perfectly still."})
	_row("head_bob", K, "MOTION", "Head bob", "toggle", true, {"desc": "The first-person camera bobs a little with each step."})
	_row("reduce_motion", K, "MOTION", "Reduce motion", "toggle", false,
		{"desc": "Menus and the HUD fade instead of bouncing, shaking or sliding, and loot sparkles stay put."})
	_row("sound_captions", K, "SOUND", "Sound captions", "toggle", false,
		{"desc": "Small captions in a heist for sounds that matter (a guard's \"!\", the alarm, footsteps nearby, doors, lasers, loot, crew pings, the rewind), with an arrow to where each came from."})
	_row("use_mode", K, "HOLD OR TOGGLE", "Hold actions", "choice", 0, {"opts": ["Hold", "Tap to toggle"],
		"desc": "Hold Use for held actions (a spring lever, the vault wheel, a keycard, a chat, a crate), or tap once to start holding and tap again to let go."})
	_row("sprint_mode", K, "HOLD OR TOGGLE", "Sprint", "choice", 0, {"opts": ["Hold", "Toggle"],
		"desc": "Hold the key to sprint, or press it once to start and again to stop."})
	_row("tablet_mode", K, "HOLD OR TOGGLE", "Planning tablet", "choice", 0, {"opts": ["Hold", "Toggle"],
		"desc": "Hold to look at the tablet, or press once to open and again to close."})
	_row("palette_v", K, "", "", "data", PALETTE_V)


# ---------------------------------------------------------------- smooth mode
# The browser only (docs/WEB_DEMO.md "Smooth mode"): a slower phone or computer gets a lighter
# graphics level by itself, once, with a one-line notice ("Smooth mode on · Settings > Graphics > Smooth mode").
# Decided from the device (WebGL renderer, CPU cores, memory: device_tier) or, when those don't
# tell, from the frame rate measured over the first seconds of real play (the walkable hideout or a
# heist: should_step). It is an overlay: get_v() gives the lighter value only for a setting still at
# its default, so a player's own choice always wins, and the saved values never change; Graphics >
# Smooth mode: Off removes it and it never comes back by itself. A strong device (a recent Adreno or
# Mali, any NVIDIA / AMD / Intel Arc card) is never stepped down. Render only: nothing here touches
# the simulation.

## The settings smooth mode may lighten (each only while still at its default).
const SMOOTH_KEYS := ["render_scale", "fps_limit", "film_grain", "glow", "particles", "shadows", "aa"]
const SMOOTH_TOAST := "Smooth mode on · Settings > Graphics > Smooth mode"
const SMOOTH_NAMES := {"render_scale": "render scale", "fps_limit": "frame rate limit", "film_grain": "film grain",
	"glow": "glow", "particles": "particles", "shadows": "shadows", "aa": "anti-aliasing"}
const SMOOTH_SKIP_S := 2.5      # play time ignored before measuring (the first frames of a scene)
const SMOOTH_SAMPLE_S := 8.0    # play time measured
var smooth := false             # the overlay is on (smooth_refresh)
var _defaults := {}             # id -> its default (get_v's quick check)
var _tier := ""                 # this device: "low", "mid", "high" ("" not asked; never on the desktop)
var _smooth_t := 0.0            # play time seen so far this session
var _smooth_ft: PackedFloat32Array = []
var _smooth_done := false       # decided for this session (stepped, fine, strong, or Off)


## The lighter value for `id` while smooth mode is on (null: unchanged).
func smooth_value(id: String):
	match id:
		"render_scale":
			var d := float(_defaults.get(id, 100.0))
			return maxf(40.0, d - 10.0) if Touch.on else maxf(50.0, snappedf(d * 0.8, 5.0))
		"fps_limit":
			# a phone that measured under ~40 fps: an even 30 (steadier, cooler) instead of an uneven 35
			return 0 if Touch.on and int(values.get("smooth_on", 0)) == 2 else null
		"film_grain", "glow":
			return false
		"particles", "shadows", "aa":
			return 0
	return null


## True when the player set `id` themselves (smooth mode then never lowers it).
func smooth_picked(id: String) -> bool:
	return id in String(values.get("smooth_picked", "")).split(",", false)


func _mark_picked(id: String, on := true) -> void:
	var l := Array(String(values.get("smooth_picked", "")).split(",", false))
	if on and not l.has(id):
		l.append(id)
	elif not on:
		l.erase(id)
	values["smooth_picked"] = ",".join(PackedStringArray(l))


## True while smooth mode shows a lighter value for `id` than the saved one (the row's "Smooth" tag).
func smooth_lowered(id: String) -> bool:
	if not smooth or not SMOOTH_KEYS.has(id) or smooth_picked(id):
		return false
	var v = values.get(id, row(id).get("default"))
	if v != _defaults.get(id):
		return false
	var o = smooth_value(id)
	return o != null and o != v


## The rows smooth mode lowers right now, in words ("render scale, glow, shadows").
func smooth_lowered_text() -> String:
	var out: Array = []
	for k in SMOOTH_KEYS:
		if smooth_lowered(k):
			out.append(SMOOTH_NAMES.get(k, k))
	return ", ".join(PackedStringArray(out))


## A row's description, with what smooth mode lowered (the Smooth mode row) or that it lowered this one.
## short: a phone's two-line header (what smooth mode did comes first there).
func row_desc(id: String, short := false) -> String:
	var d := String(row(id).get("desc", ""))
	var note := ""
	if id == "smooth_mode" and smooth:
		var l := smooth_lowered_text()
		if l != "":
			note = "Lowered: " + l + ". Change any of them and your choice stays."
	elif smooth_lowered(id):
		note = "Smooth mode lowered this. Change it and your choice stays."
	if note == "":
		return d
	return (note + " " + d) if short else (d + "\n" + note)


## Recomputes `smooth` from the saved state (after a load, a reset or a change of either).
func smooth_refresh() -> void:
	smooth = int(values.get("smooth_mode", 0)) == 0 and int(values.get("smooth_on", 0)) > 0 \
		and (OS.has_feature("web") or _smooth_any)


var _smooth_any := false        # (tests: smooth mode outside a browser)


## The device's class from what the browser tells: "low" (step down at once), "high" (never), or
## "mid" (measure). gpu: the WebGL renderer string; cores: navigator.hardwareConcurrency; mem_gb:
## navigator.deviceMemory (0 when the browser doesn't say).
static func device_tier(gpu: String, cores: int, mem_gb: float, touch: bool) -> String:
	var g := gpu.to_lower()
	var re := RegEx.new()
	if g.contains("swiftshader") or g.contains("llvmpipe") or g.contains("softpipe") or g.contains("microsoft basic"):
		return "low"
	if re.compile("nvidia|geforce|quadro|radeon rx|radeon pro|radeon \\d{3,4}m|arc\\(tm\\) a|intel\\(r\\) arc|\\barc a\\d|apple m\\d") == OK and re.search(g) != null:
		return "high"
	re.compile("adreno[^0-9]*(\\d{3})")
	var m := re.search(g)
	if m != null:
		var n := int(m.get_string(1))
		if (n >= 640 and n < 700) or n >= 720:
			return "high"      # Snapdragon 855 and later flagships (Adreno 640-690, 720+)
		if n < 620 or (n >= 700 and n < 710):
			return "low"       # budget and old phones (Adreno 3xx-6[01]x, 702)
	re.compile("mali-g(\\d+)")
	m = re.search(g)
	if m != null:
		var k := int(m.get_string(1))
		if k >= 610 or g.contains("immortalis"):
			return "high"      # Mali-G610 / G710 and later
		if k <= 68:
			return "low"       # Mali-G31 .. G68 (G7x: measure)
	if g.contains("immortalis"):
		return "high"
	if re.compile("mali-t|mali-4|powervr|img bxm|rogue|intel\\(r\\) hd graphics|intel hd graphics") == OK and re.search(g) != null:
		return "low"
	if cores > 0 and cores <= 4:
		return "low"
	if mem_gb > 0.0 and mem_gb <= 3.0:
		return "low"
	return "mid"


## True when frames measured in play (ms each) show the device can't keep near its frame-rate
## target (the median under 2/3 of it: under 40 fps for 60). cap_fps: the frame cap (0 none).
static func should_step(frame_ms: PackedFloat32Array, cap_fps: int) -> bool:
	var target := 60.0 if cap_fps <= 0 else minf(float(cap_fps), 60.0)
	if target < 50.0:
		return false      # (the player capped it at 30 themselves)
	var f: Array = []
	for x in frame_ms:
		if x > 0.0 and x < 250.0:      # (a hitch or a hidden tab isn't the device's pace)
			f.append(x)
	if f.size() < 20:
		return true      # (fewer than 20 usable frames in the whole window: plainly too slow)
	f.sort()
	var med: float = f[f.size() / 2]
	return 1000.0 / med < target * 2.0 / 3.0


## Turns smooth mode on (once): the lighter values reach the renderer now, the choice is saved, and
## the page shows the notice (behind the start screen it waits for it).
func smooth_engage(why: int, note := "") -> void:
	if int(values.get("smooth_mode", 0)) != 0 or int(values.get("smooth_on", 0)) > 0:
		return
	values["smooth_on"] = why
	smooth_refresh()
	_smooth_done = true
	print("[lowend] smooth mode on (%s)%s" % ["the device" if why == 1 else "frame rate in play", (": " + note) if note != "" else ""])
	apply_all(false)
	save_file()
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.echoToast && window.echoToast(%s, 6)" % JSON.stringify(SMOOTH_TOAST), true)


## The browser at start-up: the device's class decides now, or play will measure.
func _smooth_start() -> void:
	if not OS.has_feature("web") or DisplayServer.get_name() == "headless":
		_smooth_done = true
		return
	var forced := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--web-tier="):
			forced = a.get_slice("=", 1)
	var gpu = JavaScriptBridge.eval("window.echoGpu ? window.echoGpu().name : ''", true)
	var cores = JavaScriptBridge.eval("navigator.hardwareConcurrency || 0", true)
	var mem = JavaScriptBridge.eval("navigator.deviceMemory || 0", true)
	_tier = forced if forced in ["low", "mid", "high"] else device_tier(str(gpu if gpu != null else ""), int(cores if cores != null else 0),
		float(mem if mem != null else 0), Touch.on)
	print("[lowend] device: %s (%s, %d cores, %s GB)%s; smooth mode %s" % [_tier, str(gpu), int(cores if cores != null else 0), str(mem),
		" (forced)" if forced != "" else "", ["Auto", "Off"][clampi(int(values.get("smooth_mode", 0)), 0, 1)] + (", on" if smooth else "")])
	if int(values.get("smooth_mode", 0)) != 0 or int(values.get("smooth_on", 0)) > 0 or _tier == "high":
		_smooth_done = true
	elif _tier == "low":
		smooth_engage(1, _tier)


## Each frame in the browser: frame times while the player is really playing (game.smooth_sample_ok).
func _smooth_tick(delta: float) -> void:
	if _smooth_done or game == null or not is_instance_valid(game) or not game.has_method("smooth_sample_ok"):
		return
	if menu_open() or not game.smooth_sample_ok():
		return
	_smooth_t += delta
	if _smooth_t < SMOOTH_SKIP_S:
		return
	_smooth_ft.append(delta * 1000.0)
	if _smooth_t < SMOOTH_SKIP_S + SMOOTH_SAMPLE_S:
		return
	_smooth_done = true
	var cap := int(FPS_CAPS[clampi(int(values.get("fps_limit", 6)), 0, FPS_CAPS.size() - 1)])
	var f := _smooth_ft.duplicate()
	f.sort()
	var med: float = f[f.size() / 2] if f.size() > 0 else 0.0
	print("[lowend] measured in play: median %.1f ms (%.0f fps) over %d frames" % [med, 1000.0 / maxf(med, 0.1), f.size()])
	if should_step(_smooth_ft, cap):
		smooth_engage(2, "median %.0f fps" % (1000.0 / maxf(med, 0.1)))


func row(id: String) -> Dictionary:
	for r in schema:
		if r["id"] == id:
			return r
	return {}


func rows_in(tab: int) -> Array:
	return schema.filter(func(r: Dictionary) -> bool: return r["tab"] == tab and visible_row(r))


## Rows a browser build hides: the browser owns the window, the display and the audio device;
## online is not in the demo (docs/WEB_DEMO.md).
const WEB_HIDDEN := ["display_mode", "monitor", "resolution", "vsync", "upscaler", "output_device", "upnp"]
## Forward+-only effects: nothing to switch under the Compatibility renderer.
const FORWARD_ONLY := ["ssao", "vol_fog", "reflections", "gi"]


## DemoMode.active() by path (scripts/web_loader.gd: Settings stays light at engine start).
static func _demo() -> bool:
	return load("res://scripts/demo_mode.gd").active()


func visible_row(r: Dictionary) -> bool:
	if (OS.has_feature("web") or _demo()) and r["id"] in WEB_HIDDEN:
		return false
	if r["tab"] == TOUCH_TAB and not Touch.on:
		return false      # the on-screen controls exist on a phone or tablet only
	if r["type"] == "data":
		return false      # (stored, never a row: the edited touch layout)
	if r["id"] == "smooth_mode" and not (OS.has_feature("web") or _smooth_any):
		return false      # (the browser only: a desktop build has its own Graphics settings and no tab budget)
	if Touch.on and (r["type"] == "bind" or r["id"] in ["reset_binds", "mouse_sens", "mouse_invert"]):
		return false      # a phone: no keys or mouse to set up (the Touch and Gamepad rows stay)
	if r["id"] in FORWARD_ONLY and RenderingServer.get_current_rendering_method() == "gl_compatibility" \
			and DisplayServer.get_name() != "headless":
		return false
	match r["id"]:
		"monitor":
			return _screen_count() > 1
		"upscaler":
			return _scaling_ok()
	return true


## Why a row can't be changed right now ("" = it can).
func disabled_reason(id: String) -> String:
	match id:
		"resolution":
			if int(values.get("display_mode", 0)) != 0:
				return "Fullscreen uses the monitor's resolution"
		"shake_amount":
			if not bool(values.get("camera_shake", true)):
				return "Screen shake is off"
		"upscaler":
			if float(values.get("render_scale", 100.0)) >= 100.0 and int(values.get("upscaler", 0)) != 2:
				return "Only used below 100% render scale"
		"aa":
			if int(values.get("upscaler", 0)) == 2 and _scaling_ok():
				return "FSR 2.2 anti-aliases by itself"
		"reflections", "gi":
			if not _scaling_ok():
				return "Needs the Vulkan / Direct3D 12 renderer"
	return ""


# ---------------------------------------------------------------- values

func get_v(id: String):
	if smooth and SMOOTH_KEYS.has(id):
		var v = values.get(id, row(id).get("default"))
		if v == _defaults.get(id) and not smooth_picked(id):     # (a setting the player picked themselves is never overridden)
			var o = smooth_value(id)
			if o != null:
				return o
		return v
	return values.get(id, row(id).get("default"))


func get_f(id: String) -> float:
	return float(get_v(id))


func get_b(id: String) -> bool:
	return bool(get_v(id))


func get_i(id: String) -> int:
	return int(get_v(id))


## Options shown for a "choice" / "list" row: [labels, values].
func options(id: String) -> Array:
	var r := row(id)
	if r.has("opts"):
		var vals := []
		for i in r["opts"].size():
			vals.append(i)
		return [r["opts"], vals]
	match id:
		"monitor":
			var labels := []
			var vals := []
			for i in _screen_count():
				var sz := DisplayServer.screen_get_size(i)
				labels.append("Monitor %d  (%d×%d)" % [i + 1, sz.x, sz.y])
				vals.append(i)
			return [labels, vals]
		"resolution":
			var labels := []
			var vals := []
			for res in resolutions():
				labels.append("%d×%d" % [res.x, res.y])     # shown with a true ×; the stored value keeps "x"
				vals.append("%dx%d" % [res.x, res.y])
			return [labels, vals]
		"output_device":
			var devs: Array = Array(AudioServer.get_output_device_list())
			if devs.is_empty():
				devs = ["Default"]
			return [devs, devs.duplicate()]
	return [[], []]


func resolutions() -> Array:
	var scr := _screen_size()
	var out: Array = []
	for r: Vector2i in RESOLUTIONS:
		if r.x <= scr.x and r.y <= scr.y:
			out.append(r)
	var cur := _parse_res(String(values.get("resolution", "")))
	if cur != Vector2i.ZERO and not out.has(cur):
		out.append(cur)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x * a.y < b.x * b.y or (a.x * a.y == b.x * b.y and a.x < b.x))
	return out


## Label for a row's current value.
func value_text(id: String) -> String:
	var r := row(id)
	var v = get_v(id)
	if id == "smooth_mode" and int(v) == 0 and (OS.has_feature("web") or _smooth_any):
		return "Auto · on now" if smooth else "Auto · off"
	match r["type"]:
		"toggle":
			return "On" if v else "Off"
		"slider":
			return r["fmt"] % (roundi(v) if String(r["fmt"]).contains("%d") else v)
		"choice", "list":
			if id == "resolution" and int(values["display_mode"]) != 0:
				var s := _screen_size()
				return "Native  %d×%d" % [s.x, s.y]
			var o := options(id)
			var i: int = o[1].find(v)
			return String(o[0][i]) if i >= 0 else str(v)
	return ""


## Steps a choice / list / slider / toggle by dir.
func step(id: String, dir: int) -> void:
	var r := row(id)
	match r["type"]:
		"toggle":
			set_value(id, not get_b(id))
		"slider":
			set_value(id, clampf(snappedf(get_f(id) + r["step"] * dir, r["step"]), r["min"], r["max"]))
		"choice", "list":
			var o := options(id)
			var n: int = o[1].size()
			if n == 0:
				return
			var i: int = o[1].find(get_v(id))
			i = clampi(i + dir, 0, n - 1) if id in ["resolution", "fps_limit", "monitor"] else posmod(i + dir, n)
			set_value(id, o[1][i])


func set_value(id: String, v, save := true) -> void:
	if disabled_reason(id) != "" and id != "upscaler":
		return
	var r := row(id)
	if r.get("type") == "slider":
		v = clampf(float(v), r["min"], r["max"])
	# a row smooth mode lowered: the player's change wins from now on, even one back to the
	# saved value (the glow toggle shown Off, the saved value On: "On" must mean On)
	var lowered := smooth_lowered(id)
	if SMOOTH_KEYS.has(id) and (lowered or values.get(id) != v):
		_mark_picked(id)
	if values.get(id) == v and not lowered:
		return
	if id in DISPLAY_KEYS and revert_until < 0.0:
		for k in DISPLAY_KEYS:
			_revert_vals[k] = values[k]
	values[id] = v
	if id == "smooth_mode":
		var was := smooth
		smooth_refresh()
		if int(v) != 0:
			_smooth_done = true     # (Off: never again by itself)
		if was != smooth:
			apply_all(false)
	if id == "preset" and int(v) < 4:
		for k in PRESET_KEYS:
			values[k] = PRESETS[k][int(v)]
			if SMOOTH_KEYS.has(k):
				_mark_picked(k)      # (a preset picked by hand is the player's choice too)
			changed.emit(k)
	elif id in PRESET_KEYS:
		var matches := -1
		for p in 4:
			var same := true
			for k in PRESET_KEYS:
				if values[k] != PRESETS[k][p]:
					same = false
			if same:
				matches = p
		values["preset"] = matches if matches >= 0 else 4
	apply_key(id)
	if id in DISPLAY_KEYS and DisplayServer.get_name() != "headless":
		revert_until = Gfx.now() + REVERT_SECONDS
	changed.emit(id)
	if save:
		save_file()


func keep_display() -> void:
	revert_until = -1.0
	_revert_vals.clear()
	save_file()


func revert_display() -> void:
	revert_until = -1.0
	for k in _revert_vals:
		values[k] = _revert_vals[k]
	_revert_vals.clear()
	_apply_display()
	for k in DISPLAY_KEYS:
		changed.emit(k)
	save_file()


func reset_all(apply := true) -> void:
	values.clear()
	for r in schema:
		if r["type"] in ["choice", "list", "slider", "toggle", "data"]:
			values[r["id"]] = r["default"]
	values["resolution"] = _default_resolution()
	values["monitor"] = 0
	smooth_refresh()
	binds.clear()
	for a in DEFAULT_BINDS:
		binds[a] = DEFAULT_BINDS[a].duplicate()
	if apply:
		apply_bindings()
		apply_all(true)        # (the display too: "reset" must undo a broken window size)


## Restores one tab's defaults.
func reset_tab(tab: int) -> void:
	for r in schema:
		if r["tab"] != tab:
			continue
		if r["id"] in DISPLAY_KEYS:
			# through set_value: applied at once, with the usual "keep these display settings?" countdown
			set_value(r["id"], _default_resolution() if r["id"] == "resolution" else r["default"], false)
			continue
		if r["type"] in ["choice", "list", "slider", "toggle"]:
			values[r["id"]] = r["default"]
			_mark_picked(r["id"], false)     # (back to defaults: smooth mode may lighten it again)
			changed.emit(r["id"])
	if tab == 2:
		reset_binds()
	apply_all(false)
	save_file()


func reset_binds() -> void:
	for a in DEFAULT_BINDS:
		binds[a] = DEFAULT_BINDS[a].duplicate()
	apply_bindings()
	changed.emit("binds")
	save_file()


# ---------------------------------------------------------------- file

func load_file() -> bool:
	var c := ConfigFile.new()
	load_msg = ""
	if not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".tmp") and not FileAccess.file_exists(path + ".bak"):
		_migrate_legacy()
		return false
	# a damaged file is backed up, then its .tmp or last good .bak is loaded (SaveIO.load_safe)
	load_msg = SaveIO.load_safe(c, path, persist, ["settings", "input"], "settings file")
	if c.get_sections().is_empty():
		return false      # nothing readable: defaults this run (the damaged file was kept)
	player_name = Net.clean_name(str(c.get_value("profile", "name", "")))
	for r in schema:
		var id: String = r["id"]
		if values.has(id) and c.has_section_key("settings", id):
			var v = c.get_value("settings", id)
			if typeof(v) == typeof(values[id]) or (typeof(v) in [TYPE_INT, TYPE_FLOAT] and typeof(values[id]) in [TYPE_INT, TYPE_FLOAT]):
				values[id] = float(v) if r["type"] == "slider" else v
			# a hand-edited file: out-of-range sliders are clamped, unknown choices fall back (docs/SECURITY.md)
			if r["type"] == "slider":
				values[id] = clampf(float(values[id]), r["min"], r["max"]) if is_finite(float(values[id])) else float(r["default"])
			elif r["type"] == "choice" and not options(id)[1].has(values[id]):
				values[id] = r["default"]
	# an older file's colour-blind numbering: its 2 (Tritanopia) is 3 now (PALETTE_V)
	if not c.has_section_key("settings", "palette_v") and int(values.get("colorblind", 0)) == 2:
		values["colorblind"] = 3
	values["palette_v"] = PALETTE_V
	# a phone's file from before the phone tier was re-tuned (PHONE_V): its graphics and frame
	# cap go back to the phone defaults (the old ones capped every phone at 30 fps)
	if Touch.on and int(c.get_value("settings", "phone_v", 0)) < PHONE_V:
		for r in schema:
			if WEB_TOUCH.has(r["id"]) and r["tab"] == 0:
				values[r["id"]] = r["default"]
	if Touch.on:
		values["phone_v"] = PHONE_V
	# a phone's file from when phones defaulted to the menu hideout: the walkable one once
	# (HIDEOUT_V; a player who picks Menu after this keeps it)
	if Touch.on and int(c.get_value("settings", "hideout_v", 0)) < HIDEOUT_V:
		values["hideout_mode"] = 0
	if Touch.on:
		values["hideout_v"] = HIDEOUT_V
	# a named preset means its current values: re-tuned presets reach existing configs
	var pr := int(values.get("preset", 4))
	if pr >= 0 and pr < 4:
		for k in PRESET_KEYS:
			values[k] = PRESETS[k][pr]
	_validate_lists()
	smooth_refresh()
	# key bindings: a damaged entry (wrong type, wrong size, junk codes) keeps that action's defaults
	for a in DEFAULT_BINDS:
		if c.has_section_key("input", a):
			var arr = c.get_value("input", a)
			if arr is Array and arr.size() == 3 and arr.all(func(x): return x is String and (x == "" or parse_event(x) != null)):
				binds[a] = arr.duplicate()
			else:
				binds[a] = DEFAULT_BINDS[a].duplicate()
	# "I'm done" used to default to Enter (the menus' confirm key): move an untouched old default
	if binds.get("p1_done") == ["k:%d" % KEY_ENTER, "k:%d" % KEY_KP_ENTER, "jb:%d" % JOY_BUTTON_RIGHT_SHOULDER]:
		var g_used := false
		for a in binds:
			if a != "p1_done" and binds[a].has("k:%d" % KEY_G):
				g_used = true
		if not g_used:
			binds["p1_done"] = DEFAULT_BINDS["p1_done"].duplicate()
	return true


## The list settings from a file: a resolution that isn't one of ours (or doesn't fit the
## screen), a monitor that doesn't exist or an unknown output device fall back.
func _validate_lists() -> void:
	var res := _parse_res(str(values.get("resolution", "")))
	var scr := _screen_size_of(0)
	var ok_res := res.x >= MIN_WINDOW.x and res.y >= MIN_WINDOW.y and res.x <= maxi(scr.x, 1920) and res.y <= maxi(scr.y, 1080) \
		and (RESOLUTIONS.has(res) or "%dx%d" % [res.x, res.y] == _default_resolution())
	if not ok_res:
		values["resolution"] = _default_resolution()
	var mon = values.get("monitor", 0)
	values["monitor"] = clampi(int(mon), 0, maxi(_screen_count() - 1, 0)) if typeof(mon) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(mon)) else 0
	var dev = values.get("output_device", "Default")
	if not (dev is String) or (dev != "Default" and not Array(AudioServer.get_output_device_list()).has(dev)):
		values["output_device"] = "Default"


func _screen_size_of(i: int) -> Vector2i:
	if DisplayServer.get_name() == "headless":
		return Vector2i(1920, 1080)
	return DisplayServer.screen_get_size(clampi(i, 0, maxi(_screen_count() - 1, 0)))


func save_file() -> void:
	if not persist:
		return
	var c := ConfigFile.new()
	for id in values:
		c.set_value("settings", id, values[id])
	for a in binds:
		c.set_value("input", a, binds[a])
	if player_name != "":
		c.set_value("profile", "name", player_name)
	if Touch.on:
		c.set_value("settings", "hideout_v", HIDEOUT_V)     # (a new file too: a later Menu choice sticks)
	SaveIO.save_atomic(c, path, false)


## First run: carry over the old in-game settings from the save file.
func _migrate_legacy() -> void:
	var c := ConfigFile.new()
	if c.load(LEGACY_SAVE) != OK:
		return
	values["mouse_sens"] = clampf(float(c.get_value("settings", "sensitivity", 1.0)), 0.1, 3.0)
	values["pad_sens"] = clampf(float(c.get_value("settings", "sensitivity", 1.0)), 0.2, 3.0)
	values["mouse_invert"] = bool(c.get_value("settings", "invert_y", false))
	values["pad_invert"] = values["mouse_invert"]
	values["guided_labels"] = bool(c.get_value("settings", "guided_labels", false))
	if c.has_section_key("settings", "fov"):
		values["fov"] = clampf(roundf(horizontal_fov(float(c.get_value("settings", "fov")))), 70.0, 110.0)


# ---------------------------------------------------------------- apply

func apply_all(display := true) -> void:
	if display:
		_apply_display()
	for id in ["vsync", "fps_limit", "colorblind", "reduce_flashing", "reduce_motion", "vol_master", "output_device"]:
		apply_key(id)
	_apply_render_globals()
	_apply_viewports()
	_apply_envs()
	_apply_audio()
	for k in values:
		changed.emit(k)


func apply_key(id: String) -> void:
	match id:
		"display_mode", "monitor", "resolution":
			_apply_display()
		"vsync":
			if DisplayServer.get_name() != "headless" and not OS.has_feature("web"):
				DisplayServer.window_set_vsync_mode([DisplayServer.VSYNC_DISABLED, DisplayServer.VSYNC_ENABLED,
					DisplayServer.VSYNC_ADAPTIVE, DisplayServer.VSYNC_MAILBOX][get_i("vsync")])
		"fps_limit":
			Engine.max_fps = FPS_CAPS[get_i("fps_limit")]
			if FPS_CAPS[get_i("fps_limit")] == 60 and web_pace() > 0:
				Engine.max_fps = 0      # the page runs the game every Nth refresh: an even web_pace() fps
		"render_scale", "upscaler", "aa":
			_apply_viewports()
		"preset", "shadows", "shadow_distance", "ssao", "glow", "vol_fog", "particles", "reflections", "gi":
			_apply_render_globals()
			_apply_viewports()
			_apply_envs()
		"brightness":
			_apply_envs()
		"vol_master", "vol_music", "vol_sfx", "vol_ui", "vol_voice", "vol_ambience", "mute_unfocused":
			_apply_audio()
		"output_device":
			var d := String(get_v("output_device"))
			if d in Array(AudioServer.get_output_device_list()):
				AudioServer.output_device = d
		"colorblind":
			Palette.apply(get_i("colorblind"))     # every meaning-carrying colour at once (scripts/palette.gd)
		"use_mode":
			use_toggle.reset()
		"reduce_flashing":
			Gfx.calm_fx = get_b("reduce_flashing")
		"reduce_motion":
			Ui.calm_motion = get_b("reduce_motion")
		"fps_counter":
			if _fps_ui:
				_fps_ui.queue_redraw()


func _screen_count() -> int:
	return DisplayServer.get_screen_count() if DisplayServer.get_name() != "headless" else 1


func _screen_size() -> Vector2i:
	if DisplayServer.get_name() == "headless":
		return Vector2i(1920, 1080)
	var i := clampi(get_i("monitor"), 0, maxi(_screen_count() - 1, 0))
	return DisplayServer.screen_get_size(i)


func _scaling_ok() -> bool:
	return RenderingServer.get_current_rendering_method() != "gl_compatibility" or DisplayServer.get_name() == "headless"


static func _parse_res(s: String) -> Vector2i:
	var p := s.split("x")
	if p.size() != 2 or not p[0].is_valid_int() or not p[1].is_valid_int():
		return Vector2i.ZERO
	return Vector2i(int(p[0]), int(p[1]))


func _default_resolution() -> String:
	var w := int(ProjectSettings.get_setting("display/window/size/window_width_override", 1600))
	var h := int(ProjectSettings.get_setting("display/window/size/window_height_override", 900))
	return "%dx%d" % [w, h]


func _apply_display() -> void:
	if DisplayServer.get_name() == "headless" or OS.has_feature("web"):     # (web: the page's fullscreen button)
		return
	var win := get_window() if is_inside_tree() else null
	if win == null:
		return
	var scr := clampi(get_i("monitor"), 0, _screen_count() - 1)
	var mode: int = [Window.MODE_WINDOWED, Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN][get_i("display_mode")]
	if win.mode != Window.MODE_WINDOWED and (mode == Window.MODE_WINDOWED or win.current_screen != scr):
		win.mode = Window.MODE_WINDOWED
	if win.current_screen != scr:
		win.current_screen = scr
	if mode == Window.MODE_WINDOWED:
		var res := _parse_res(str(get_v("resolution")))
		var ss := DisplayServer.screen_get_size(scr)
		if res.x < MIN_WINDOW.x or res.y < MIN_WINDOW.y:
			res = _parse_res(_default_resolution())
		res = Vector2i(clampi(res.x, MIN_WINDOW.x, maxi(ss.x, MIN_WINDOW.x)), clampi(res.y, MIN_WINDOW.y, maxi(ss.y, MIN_WINDOW.y)))
		win.min_size = MIN_WINDOW
		win.borderless = false
		win.size = res
		win.position = DisplayServer.screen_get_position(scr) + (ss - res) / 2
	else:
		win.mode = mode


func _apply_render_globals() -> void:
	var sh := get_i("shadows")
	if sh > 0:
		RenderingServer.positional_soft_shadow_filter_set_quality(SHADOW_FILTER[sh])
		RenderingServer.directional_soft_shadow_filter_set_quality(SHADOW_FILTER[sh])
	# bicubic glow upscaling costs ~0.3 ms at 1080p: only with the High / Ultra shadow tiers
	RenderingServer.environment_glow_set_use_bicubic_upscale(sh >= 3)
	var q := get_i("ssao")
	if q > 0:
		RenderingServer.environment_set_ssao_quality(SSAO_Q[q], q <= 2, 0.5, 2, 50.0, 300.0)
	var f := get_i("vol_fog")
	if f > 0:
		# High (1): a 48^3 froxel grid, ~0.15 ms cheaper than 64^3 at 1080p and the shafts still read
		RenderingServer.environment_set_volumetric_fog_volume_size(48 if f == 1 else 128, 48 if f == 1 else 128)
		RenderingServer.environment_set_volumetric_fog_filter_active(f == 2)


func _live(list: Array) -> Array:
	var out: Array = []
	for w: WeakRef in list:
		var n = w.get_ref()
		if n != null and is_instance_valid(n):
			out.append(n)
	list.assign(out.map(func(n): return weakref(n)))
	return out


## The 3D look settings on one viewport (render scale, upscaler, AA, shadow atlas).
func apply_viewport(vp: Viewport) -> void:
	var aa := get_i("aa")
	var up := get_i("upscaler") if _scaling_ok() else 0
	var scale := get_f("render_scale") / 100.0
	if up == 2:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
	elif scale < 0.999:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if up == 1 else Viewport.SCALING_3D_MODE_BILINEAR
	else:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = scale
	var fsr2 := up == 2
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_8X][aa - 3] if aa >= 4 and not fsr2 \
		else Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if aa == 1 and not fsr2 else \
		(Viewport.SCREEN_SPACE_AA_SMAA if aa == 2 and not fsr2 else Viewport.SCREEN_SPACE_AA_DISABLED)
	vp.use_taa = aa == 3 and not fsr2
	vp.positional_shadow_atlas_size = SHADOW_ATLAS[get_i("shadows")]


func _apply_viewports() -> void:
	for vp in _live(_vp):
		apply_viewport(vp)
	_apply_lights_and_particles(get_tree().root if is_inside_tree() else null)


func apply_env(we: WorldEnvironment) -> void:
	var env := we.environment
	if env == null:
		return
	if not env.has_meta("base"):
		env.set_meta("base", {"ssao": env.ssao_enabled, "glow": env.glow_enabled, "fog": env.volumetric_fog_enabled,
			"adj": env.adjustment_enabled, "bright": env.adjustment_brightness})
	var base: Dictionary = env.get_meta("base")
	env.ssao_enabled = base["ssao"] and get_i("ssao") > 0
	env.glow_enabled = base["glow"] and get_b("glow")
	env.volumetric_fog_enabled = base["fog"] and get_i("vol_fog") > 0
	if env.get_meta("look", false):
		# the heist's cinematic extras (heist3d.gd): Forward+ only
		var fwd := RenderingServer.get_current_rendering_method() == "forward_plus"
		env.ssr_enabled = fwd and get_i("reflections") >= 2
		env.ssil_enabled = fwd and get_i("gi") >= 1
		env.sdfgi_enabled = fwd and get_i("gi") >= 2
	var b := get_f("brightness") / 100.0
	env.adjustment_enabled = base["adj"] or absf(b - 1.0) > 0.001
	env.adjustment_brightness = float(base["bright"]) * b


func _apply_envs() -> void:
	for we in _live(_envs):
		apply_env(we)


func apply_light(l: Light3D) -> void:
	if l is DirectionalLight3D or not l.shadow_enabled:
		return
	if not l.has_meta("fade0"):
		l.set_meta("fade0", [l.distance_fade_enabled, l.distance_fade_begin, l.distance_fade_shadow])
	var f0: Array = l.get_meta("fade0")
	var d := get_f("shadow_distance")
	if f0[0]:
		l.distance_fade_shadow = minf(float(f0[2]), d)
	else:
		l.distance_fade_enabled = true
		l.distance_fade_begin = 4096.0       # the light itself never fades
		l.distance_fade_length = 10.0
		l.distance_fade_shadow = d


func apply_particles(p: Node) -> void:
	if not ("amount" in p):
		return
	if not p.has_meta("amount0"):
		p.set_meta("amount0", p.amount)
	var want := maxi(1, roundi(int(p.get_meta("amount0")) * PARTICLE_K[get_i("particles")]))
	if p.amount != want:
		p.amount = want


func _apply_lights_and_particles(root: Node) -> void:
	if root == null:
		return
	for l in root.find_children("*", "Light3D", true, false):
		apply_light(l)
	for p in root.find_children("*", "CPUParticles3D", true, false) + root.find_children("*", "GPUParticles3D", true, false):
		apply_particles(p)


func _on_node_added(n: Node) -> void:
	if n is SubViewport or n is WorldEnvironment or n is Light3D or n is CPUParticles3D or n is GPUParticles3D:
		if _pending.is_empty():
			_flush_pending.call_deferred()
		_pending.append(weakref(n))


## Configured a frame after entering the tree, so the creator's own property sets come first.
func _flush_pending() -> void:
	for w: WeakRef in _pending:
		var n = w.get_ref()
		if n == null or not is_instance_valid(n) or not n.is_inside_tree():
			continue
		if n is SubViewport:
			if not n.disable_3d:
				_vp.append(weakref(n))
				apply_viewport(n)
		elif n is WorldEnvironment:
			_envs.append(weakref(n))
			apply_env(n)
		elif n is Light3D:
			apply_light(n)
		else:
			apply_particles(n)
	_pending.clear()


# ---------------------------------------------------------------- audio

func _ensure_buses() -> void:
	AudioBuses.setup()     # Master > Music, SFX (> UI, World, Voice), Ambience (scripts/audio_buses.gd)


func _apply_audio() -> void:
	var map := {"Master": "vol_master", "Music": "vol_music", "SFX": "vol_sfx", "UI": "vol_ui", "Voice": "vol_voice",
		"Ambience": "vol_ambience"}
	for b in map:
		var i := AudioServer.get_bus_index(b)
		if i < 0:
			continue
		var v := get_f(map[b]) / 100.0
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
		AudioServer.set_bus_mute(i, v <= 0.0 or (b == "Master" and _focus_muted))
	if OS.has_feature("web") and not values.is_empty():
		# the page suspends its audio while hidden (packaging/web/shell.html) unless this is off
		JavaScriptBridge.eval("window.echoBgMute = %s" % ("true" if get_b("mute_unfocused") else "false"), true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focus_muted = get_b("mute_unfocused") if not values.is_empty() else false
		_apply_audio()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focus_muted = false
		_apply_audio()


# ---------------------------------------------------------------- input map

static func parse_event(code) -> InputEvent:
	if not (code is String):
		return null           # a damaged settings.cfg: never abort apply_bindings()
	var s: String = code
	var p := s.split(":")
	if p.size() < 2:
		return null
	match p[0]:
		"k":
			var e := InputEventKey.new()
			e.physical_keycode = int(p[1]) as Key
			return e
		"m":
			var e := InputEventMouseButton.new()
			e.button_index = int(p[1]) as MouseButton
			return e
		"jb":
			var e := InputEventJoypadButton.new()
			e.button_index = int(p[1]) as JoyButton
			e.device = -1
			return e
		"ja":
			var e := InputEventJoypadMotion.new()
			e.axis = int(p[1]) as JoyAxis
			e.axis_value = 1.0 if p.size() < 3 or int(p[2]) >= 0 else -1.0
			e.device = -1
			return e
	return null


## Serializes a key / mouse button / gamepad press for binding ("" = can't be bound).
static func event_code(e: InputEvent) -> String:
	if e is InputEventKey:
		var k: int = e.physical_keycode if e.physical_keycode != 0 else e.keycode
		return "" if k == 0 else "k:%d" % k
	if e is InputEventMouseButton:
		return "m:%d" % e.button_index
	if e is InputEventJoypadButton:
		return "jb:%d" % e.button_index
	if e is InputEventJoypadMotion:
		# only the triggers: the sticks move and look
		if e.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT] and absf(e.axis_value) > 0.6:
			return "ja:%d:1" % e.axis
	return ""


static func is_pad_code(c: String) -> bool:
	return c.begins_with("j")


func apply_bindings() -> void:
	for a in ACTIONS:
		var act: String = a[0]
		if not InputMap.has_action(act):
			InputMap.add_action(act, 0.5)
		InputMap.action_erase_events(act)
		InputMap.action_set_deadzone(act, 0.5)
		var list = binds.get(act, [])
		for c in (list if list is Array else []):
			var e := parse_event(c)
			if e != null:
				InputMap.action_add_event(act, e)


## Binds a slot (0 key, 1 alternate, 2 gamepad). Returns the action the event was
## taken from ("" if none): one event drives one action only.
func bind(action: String, slot: int, code: String) -> String:
	var taken := ""
	if code != "":
		for a in binds:
			for s in 3:
				if binds[a][s] == code and not (a == action and s == slot):
					binds[a][s] = ""
					taken = a
	binds[action][slot] = code
	apply_bindings()
	changed.emit("binds")
	save_file()
	return taken


func action_label(action: String) -> String:
	for a in ACTIONS:
		if a[0] == action:
			return a[1]
	return action


## Gameplay actions bound to the same input as another (for the UI's warning).
func conflicts() -> Array:
	var seen := {}
	var out: Array = []
	for a in binds:
		for c in binds[a]:
			if c == "":
				continue
			if seen.has(c) and seen[c] != a:
				out.append([c, seen[c], a])
			seen[c] = a
	return out


## Held state with the hold / toggle setting applied (sprint, tablet). Call once per input frame.
func held(action: String) -> bool:
	var down := Input.is_action_pressed(action)
	var mode_key: String = {"p1_sprint": "sprint_mode", "p1_tablet": "tablet_mode"}.get(action, "")
	if mode_key == "" or get_i(mode_key) == 0:
		_toggled.erase(action)
		return down
	var was: bool = _was_pressed.get(action, false)
	_was_pressed[action] = down
	if down and not was:
		_toggled[action] = not _toggled.get(action, false)
	return _toggled.get(action, false)


## Whether a hold-or-toggle action is on now, without counting a press (the on-screen Run
## button lights while sprinting is toggled on).
func held_state(action: String) -> bool:
	var mode_key: String = {"p1_sprint": "sprint_mode", "p1_tablet": "tablet_mode"}.get(action, "")
	if mode_key != "" and get_i(mode_key) != 0:
		return _toggled.get(action, false)
	return Input.is_action_pressed(action)


func clear_toggles() -> void:
	_toggled.clear()
	use_toggle.reset()


## Use / interact for this input frame, with Settings > Comfort > Hold actions applied:
## [pressed this frame, held]. Tap to toggle turns taps into the very frames a held key
## gives (pressed on the first tap, held until the second, which only lets go), so the
## simulation receives exactly what it would from holding (scripts/hold_toggle.gd).
## `can_latch`: whether a tap starts a held action (what Use would do is a "(hold)" one).
## `cancel`: hands busy or cuffed: let go.
func use_input(down: bool, can_latch: bool, cancel := false) -> Array:
	use_toggle.toggle = get_i("use_mode") == 1
	return use_toggle.step(down, can_latch, cancel)


## The camera's jolt `since` seconds after a hit (spotted), scaled by shake_scale(): a
## decaying random offset, Vector3.ZERO once it's over or with the shake off. Render-only.
func camera_shake(since: float, dur := 0.4, amp := 0.12) -> Vector3:
	var k := shake_scale()
	if k <= 0.0 or since < 0.0 or since >= dur:
		return Vector3.ZERO
	var a := amp * (1.0 - since / dur) * k
	return Vector3(randf_range(-a, a), randf_range(-a, a), randf_range(-a, a))


## Screen shake strength, 0 (off) .. 1 (Settings > Comfort > Screen shake / Shake strength).
## Every camera shake is multiplied by this.
func shake_scale() -> float:
	if not get_b("camera_shake"):
		return 0.0
	return clampf(get_f("shake_amount") / 100.0, 0.0, 1.0)


# ---------------------------------------------------------------- labels (HUD hints follow the bindings)

const KEY_NAMES := {KEY_SHIFT: "SHIFT", KEY_CTRL: "CTRL", KEY_ALT: "ALT", KEY_TAB: "TAB", KEY_ENTER: "ENTER",
	KEY_KP_ENTER: "NUM ENTER", KEY_SPACE: "SPACE", KEY_BACKSPACE: "BACKSPACE", KEY_UP: "↑", KEY_DOWN: "↓",
	KEY_LEFT: "←", KEY_RIGHT: "→", KEY_CAPSLOCK: "CAPS"}
const XBOX := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_LEFT_SHOULDER: "LB",
	JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_LEFT_STICK: "LS", JOY_BUTTON_RIGHT_STICK: "RS", JOY_BUTTON_BACK: "VIEW",
	JOY_BUTTON_START: "MENU", JOY_BUTTON_DPAD_UP: "D-PAD ↑", JOY_BUTTON_DPAD_DOWN: "D-PAD ↓", JOY_BUTTON_DPAD_LEFT: "D-PAD ←",
	JOY_BUTTON_DPAD_RIGHT: "D-PAD →", JOY_BUTTON_GUIDE: "XBOX", JOY_BUTTON_MISC1: "SHARE"}
const PLAYSTATION := {JOY_BUTTON_A: "×", JOY_BUTTON_B: "○", JOY_BUTTON_X: "□", JOY_BUTTON_Y: "△", JOY_BUTTON_LEFT_SHOULDER: "L1",
	JOY_BUTTON_RIGHT_SHOULDER: "R1", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_BACK: "CREATE",
	JOY_BUTTON_START: "OPTIONS", JOY_BUTTON_DPAD_UP: "D-PAD ↑", JOY_BUTTON_DPAD_DOWN: "D-PAD ↓", JOY_BUTTON_DPAD_LEFT: "D-PAD ←",
	JOY_BUTTON_DPAD_RIGHT: "D-PAD →", JOY_BUTTON_GUIDE: "PS", JOY_BUTTON_MISC1: "MUTE", JOY_BUTTON_TOUCHPAD: "TOUCHPAD"}


func playstation() -> bool:
	var g := get_i("glyphs")
	if g != 0:
		return g == 2
	for d in Input.get_connected_joypads():
		var n := Input.get_joy_name(d).to_lower()
		if n.contains("ps") or n.contains("dualshock") or n.contains("dualsense") or n.contains("sony") or n.contains("playstation"):
			return true
	return false


func code_label(c: String) -> String:
	if c == "":
		return ""
	var p := c.split(":")
	var n := int(p[1]) if p.size() > 1 else 0
	match p[0]:
		"k":
			if KEY_NAMES.has(n):
				return KEY_NAMES[n]
			var kc := DisplayServer.keyboard_get_keycode_from_physical(n as Key) if DisplayServer.get_name() != "headless" and not OS.has_feature("web") else n    # (web: no layout query)
			var s := OS.get_keycode_string(kc if kc != 0 else n)
			return s.to_upper().replace("KP ", "NUM ")
		"m":
			return {MOUSE_BUTTON_LEFT: "LMB", MOUSE_BUTTON_RIGHT: "RMB", MOUSE_BUTTON_MIDDLE: "MMB", MOUSE_BUTTON_XBUTTON1: "MOUSE 4",
				MOUSE_BUTTON_XBUTTON2: "MOUSE 5", MOUSE_BUTTON_WHEEL_UP: "WHEEL ↑", MOUSE_BUTTON_WHEEL_DOWN: "WHEEL ↓"}.get(n, "MOUSE %d" % n)
		"jb":
			return (PLAYSTATION if playstation() else XBOX).get(n, "BUTTON %d" % n)
		"ja":
			if n == JOY_AXIS_TRIGGER_LEFT:
				return "L2" if playstation() else "LT"
			if n == JOY_AXIS_TRIGGER_RIGHT:
				return "R2" if playstation() else "RT"
			return "AXIS %d" % n
	return c


## The key / button to show in a HUD hint for an action (follows the bindings and
## the last device used).
func hint(action: String) -> String:
	if Touch.label(action) != "":
		return Touch.label(action)      # a phone: the on-screen button's name (scripts/touch.gd)
	var b: Array = binds.get(action, ["", "", ""])
	if using_pad and b[2] != "":
		return code_label(b[2])
	return code_label(b[0] if b[0] != "" else b[1])


func move_hint() -> String:
	if Touch.on and Touch.last:
		return "STICK"
	if using_pad:
		return "L-STICK" if not playstation() else "L STICK"
	var parts: Array = []
	for a in ["p1_up", "p1_left", "p1_down", "p1_right"]:
		parts.append(code_label(binds[a][0]))
	var short := parts.all(func(s: String) -> bool: return s.length() == 1)
	return "".join(parts) if short else " ".join(parts)


## "How do I walk?" in words a newcomer reads at a glance (the guide's first step), for the
## device in their hands: a phone's on-screen stick, a gamepad's stick, the keyboard's keys.
func walk_phrase() -> String:
	if Touch.on and Touch.last:
		var side := "right" if TouchLayout.left_handed(TouchLayout.opts_from(self)) else "left"
		return "Drag the %s stick to walk" % side
	if using_pad:
		return "Push the left stick to walk"
	return "Walk with %s" % move_hint()


func look_hint() -> String:
	if Touch.on and Touch.last:
		return "DRAG"
	return ("R STICK" if playstation() else "R-STICK") if using_pad else "MOUSE"


## Menu key hints are written for the keyboard ("ENTER", "ESC", "W / S"...). With a gamepad
## they show the button that does the same thing in every menu (Game._pad_key, the settings
## and hideout menus): A confirm, B back, X clear / undo, Y reset / restart, LB / RB tabs,
## the D-pad to move, MENU for the pause menu (which holds Settings and the Hideout).
func menu_glyph(key: String) -> String:
	if Touch.on and Touch.last and key in ["ENTER", "SPACE"]:
		return "TAP"
	if not using_pad:
		return {"TAB_PREV": "Q", "TAB_NEXT": "E"}.get(key, key)
	var b := JOY_BUTTON_A
	match key:
		"ENTER", "SPACE": b = JOY_BUTTON_A
		"ESC": b = JOY_BUTTON_B
		"BACKSPACE": b = JOY_BUTTON_X
		"R": b = JOY_BUTTON_Y
		"H", "O": b = JOY_BUTTON_START
		"T": b = JOY_BUTTON_LEFT_STICK
		"TAB_PREV": b = JOY_BUTTON_LEFT_SHOULDER
		"TAB_NEXT": b = JOY_BUTTON_RIGHT_SHOULDER
		"Q / E", "[ ]": return code_label("jb:%d" % JOY_BUTTON_LEFT_SHOULDER) + " / " + code_label("jb:%d" % JOY_BUTTON_RIGHT_SHOULDER)
		"W / S": return "D-PAD ↑↓"
		"A / D": return "D-PAD ←→"
		"W A S D": return "D-PAD"
		_: return key
	return code_label("jb:%d" % b)


func _input(e: InputEvent) -> void:
	Touch.note(e)
	if e is InputEventScreenTouch:
		using_pad = false
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5):
		using_pad = true
	elif e is InputEventKey or e is InputEventMouseButton or (e is InputEventMouseMotion and e.relative.length() > 4.0):
		using_pad = false


# ---------------------------------------------------------------- camera / gameplay helpers

## Horizontal FOV (at 16:9) -> the camera's vertical FOV.
static func vertical_fov(h_deg: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(h_deg) / 2.0) * 9.0 / 16.0))


static func horizontal_fov(v_deg: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(v_deg) / 2.0) * 16.0 / 9.0))


func hud_scale() -> float:
	return get_f("hud_scale") / 100.0


func rumble(weak: float, strong: float, sec: float) -> void:
	if not get_b("vibration"):
		return
	for d in Input.get_connected_joypads():
		Input.start_joy_vibration(d, weak, strong, sec)


## Vibration watches the game from outside (no hooks in the simulation): alarm,
## the local player being spotted or cuffed.
func _watch_rumble() -> void:
	if game == null or not is_instance_valid(game) or game.get("level") == null or Input.get_connected_joypads().is_empty():
		return
	if game.state_name() != "PLAYING":
		_rumble_seen.clear()
		return
	var alarm: bool = game.level.alarm
	var me = game.local_view().actor
	var cuffed: bool = me != null and me.cuffed
	var spotted: float = game.fx_spotted_at
	if alarm and not _rumble_seen.get("alarm", false):
		rumble(0.5, 0.8, 0.6)
	if cuffed and not _rumble_seen.get("cuffed", false):
		rumble(0.9, 1.0, 0.45)
	if spotted != _rumble_seen.get("spotted", spotted) :
		rumble(0.3, 0.6, 0.25)
	_rumble_seen = {"alarm": alarm, "cuffed": cuffed, "spotted": spotted}


func _process(_delta: float) -> void:
	if revert_until >= 0.0 and Gfx.now() > revert_until:
		revert_display()
	if not _smooth_done:
		_smooth_tick(_delta)
	_watch_rumble()
	if get_i("fps_counter") > 0 and _fps_ui:
		_fps_ui.queue_redraw()


func _draw_fps() -> void:
	var mode := get_i("fps_counter")
	if mode == 0:
		return
	var fps := Engine.get_frames_per_second()
	var s := "%d FPS" % fps
	if mode == 2:
		s += "   %.1f ms" % (1000.0 / maxf(fps, 1.0))
		s += "   CPU %.1f ms" % (Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	var f := Gfx.bold()
	var w := Gfx.text_w(f, s, 11) + 16
	var x := _fps_ui.size.x - w - 8.0      # top right, under the HUD's top bar
	Gfx.rrect(_fps_ui, Rect2(x, 42, w, 20), Color(0, 0, 0, 0.6), 4)
	var col := Gfx.GOOD if fps >= 55 else (Gfx.GOLD if fps >= 30 else Gfx.DANGER)
	_fps_ui.draw_string(f, Vector2(x + 8, 56), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)


# ---------------------------------------------------------------- menu

## Opens the settings menu. on_close runs when it closes.
func open_menu(on_close := Callable(), tab := -1) -> void:
	if ui == null:
		if on_close.is_valid():
			on_close.call()
		return
	ui.open(on_close, tab)


func menu_open() -> bool:
	return ui != null and ui.visible
