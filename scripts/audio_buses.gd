class_name AudioBuses
extends RefCounted
## The mix: Master (glue compressor + limiter) <- Music, SFX, Ambience; SFX <- UI, World, Voice.
## World and Voice carry the room reverb (set per heist theme, tight in vents, scaled by how open
## the space around the listener is). Occ1 / Occ2 muffle sounds behind one / two+ walls (low-pass,
## then into World's reverb); Ghost is the echoes' timeline (long tail, softened, a slap delay).
## Music, World and Ambience end in a low-pass the director sweeps (vents, tablet, pause).
## A bus may only send to a bus before it, hence the order. Built in code (no .tres) so the
## headless tests and the game share one layout. Presentation only: nothing here touches the sim.

const ORDER := ["Music", "SFX", "Ambience", "UI", "World", "Voice", "Occ1", "Occ2", "Ghost"]
const SEND := {"Music": "Master", "SFX": "Master", "Ambience": "Master", "UI": "SFX", "World": "SFX", "Voice": "SFX",
	"Occ1": "World", "Occ2": "World", "Ghost": "SFX"}
const OCC_HZ := {"Occ1": 1900.0, "Occ2": 750.0}
const SWEEP := ["Music", "World", "Ambience"]      # buses with the director's low-pass (last effect)

## Room per theme: [room_size, damping, wet, predelay ms]
const ROOMS := {
	"museum": [0.78, 0.35, 0.2, 28.0],     # a tall stone gallery
	"bank": [0.5, 0.5, 0.13, 16.0],        # marble lobby, low ceiling
	"casino": [0.45, 0.75, 0.09, 12.0],    # carpet and drapes swallow it
	"docks": [0.62, 0.45, 0.12, 22.0],     # a tin warehouse
	"vent": [0.12, 0.15, 0.3, 2.0],        # a tight metal duct
	"menu": [0.35, 0.6, 0.06, 8.0],
}


static func setup() -> void:
	for b in ORDER:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
	# put them in order right after Master (index 0)
	for want in ORDER.size():
		var i := AudioServer.get_bus_index(ORDER[want])
		if i != want + 1:
			AudioServer.move_bus(i, want + 1)
	for b in ORDER:
		AudioServer.set_bus_send(AudioServer.get_bus_index(b), SEND[b])
	# no sound output at all (a browser without Web Audio: the engine falls back to its silent
	# driver, whose mix rate is 0): an effect sized from that rate (the limiter) asked for the
	# whole heap and the game never started (WebKit on Windows has no Web Audio). The buses stay;
	# set_room / set_cutoff skip buses without effects.
	if AudioServer.get_mix_rate() <= 0.0:
		return
	var m := 0
	if AudioServer.get_bus_effect_count(m) == 0:
		var c := AudioEffectCompressor.new()     # gentle glue: only the loudest moments
		c.threshold = -10.0
		c.ratio = 2.5
		c.attack_us = 15000.0
		c.release_ms = 180.0
		AudioServer.add_bus_effect(m, c)
		var l := AudioEffectHardLimiter.new()    # never clip, however many echoes pile in
		l.ceiling_db = -1.0
		l.release = 0.12
		AudioServer.add_bus_effect(m, l)
	for b in ["World", "Voice"]:
		var i := AudioServer.get_bus_index(b)
		if AudioServer.get_bus_effect_count(i) == 0:
			var r := AudioEffectReverb.new()
			r.dry = 1.0
			r.hipass = 0.15
			AudioServer.add_bus_effect(i, r)
	for b in OCC_HZ:
		var i := AudioServer.get_bus_index(b)
		if AudioServer.get_bus_effect_count(i) == 0:
			var f := AudioEffectLowPassFilter.new()
			f.cutoff_hz = OCC_HZ[b]
			f.db = AudioEffectFilter.FILTER_12DB
			AudioServer.add_bus_effect(i, f)
	var gi := AudioServer.get_bus_index("Ghost")
	if AudioServer.get_bus_effect_count(gi) == 0:
		var hp := AudioEffectHighPassFilter.new()     # thin, airy: the past has no body
		hp.cutoff_hz = 280.0
		AudioServer.add_bus_effect(gi, hp)
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 5200.0
		AudioServer.add_bus_effect(gi, lp)
		var d := AudioEffectDelay.new()               # the echo motif's dotted slap
		d.dry = 1.0
		d.tap1_active = true
		d.tap1_delay_ms = 190.0
		d.tap1_level_db = -9.0
		d.tap1_pan = -0.3
		d.tap2_active = true
		d.tap2_delay_ms = 380.0
		d.tap2_level_db = -15.0
		d.tap2_pan = 0.3
		d.feedback_active = false
		AudioServer.add_bus_effect(gi, d)
		var r := AudioEffectReverb.new()
		r.room_size = 0.85
		r.damping = 0.3
		r.wet = 0.45
		r.dry = 0.7
		r.spread = 1.0
		r.predelay_msec = 40.0
		AudioServer.add_bus_effect(gi, r)
	for b in SWEEP:
		var i := AudioServer.get_bus_index(b)
		var has := false
		for k in AudioServer.get_bus_effect_count(i):
			has = has or AudioServer.get_bus_effect(i, k) is AudioEffectLowPassFilter
		if not has:
			var f := AudioEffectLowPassFilter.new()
			f.cutoff_hz = 20000.0
			AudioServer.add_bus_effect(i, f)
			AudioServer.set_bus_effect_enabled(i, AudioServer.get_bus_effect_count(i) - 1, false)
	if OS.has_feature("web"):
		_web_trim()
	set_room("menu")


## The browser: short sounds are Web Audio samples, played by the browser, and bus effects don't
## apply to samples. Only streams go through the engine's mixer here (the score, and on a phone
## the ambience beds: Music and Ambience), on the page's thread. Measured on a mid-range phone
## (4x CPU throttle, docs/WEB_DEMO.md): the reverbs and the slap delay on the other buses ran on
## silence (a reverb keeps processing to ring out its tail), ~7 % of the thread; Master's glue
## compressor and limiter ~5 %, for the score alone (it sits near -21 LUFS, its peaks well under
## their thresholds there). All off in the browser; the director's low-pass on Music / Ambience
## stays (set_cutoff turns it on only while it sweeps).
const WEB_FX_BUSES := ["Music", "Ambience"]


static func _web_trim() -> void:
	for i in AudioServer.bus_count:
		if AudioServer.get_bus_name(i) in WEB_FX_BUSES:
			continue
		for k in AudioServer.get_bus_effect_count(i):
			if not AudioServer.get_bus_effect(i, k) is AudioEffectLowPassFilter:     # (set_cutoff owns those)
				AudioServer.set_bus_effect_enabled(i, k, false)


static var _room_key := ""


## The room reverb for a theme; `open` 0..1 (a duct .. a great hall) scales size and wet, so an
## alarm rings out in the vault hall and stays tight in a back office.
static func set_room(theme: String, open := 0.5) -> void:
	var key := "%s%.1f" % [theme, open]
	if key == _room_key:
		return
	_room_key = key
	var p: Array = ROOMS.get(theme, ROOMS["bank"])
	var k := lerpf(0.75, 1.2, clampf(open, 0.0, 1.0)) if theme != "vent" and theme != "menu" else 1.0
	for b in ["World", "Voice"]:
		var i := AudioServer.get_bus_index(b)
		if i < 0 or AudioServer.get_bus_effect_count(i) == 0:
			continue
		var r := AudioServer.get_bus_effect(i, 0) as AudioEffectReverb
		r.room_size = clampf(p[0] * k, 0.05, 0.95)
		r.damping = p[1]
		r.wet = p[2] * k * (0.6 if b == "Voice" else 1.0)
		r.predelay_msec = p[3] * k


static var _cut := {}


## The director's low-pass on a bus (20 kHz = off: the effect is disabled, no CPU).
static func set_cutoff(bus: String, hz: float) -> void:
	if absf(float(_cut.get(bus, 20000.0)) - hz) < 1.0:
		return
	_cut[bus] = hz
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		return
	for k in AudioServer.get_bus_effect_count(i):
		var f := AudioServer.get_bus_effect(i, k)
		if f is AudioEffectLowPassFilter:
			(f as AudioEffectLowPassFilter).cutoff_hz = hz
			AudioServer.set_bus_effect_enabled(i, k, hz < 19500.0)
			return
