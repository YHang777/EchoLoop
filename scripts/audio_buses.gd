class_name AudioBuses
extends RefCounted
## The mix: Master (glue compressor + limiter) <- Music, SFX, Ambience; SFX <- UI, World, Voice.
## World and Voice carry the room reverb (set per heist theme, tight in vents).
## A bus may only send to a bus before it, hence the order. Built in code (no .tres) so the
## headless tests and the game share one layout. Presentation only: nothing here touches the sim.

const ORDER := ["Music", "SFX", "Ambience", "UI", "World", "Voice"]
const SEND := {"Music": "Master", "SFX": "Master", "Ambience": "Master", "UI": "SFX", "World": "SFX", "Voice": "SFX"}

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
	set_room("menu")


static func set_room(theme: String) -> void:
	var p: Array = ROOMS.get(theme, ROOMS["bank"])
	for b in ["World", "Voice"]:
		var i := AudioServer.get_bus_index(b)
		if i < 0 or AudioServer.get_bus_effect_count(i) == 0:
			continue
		var r := AudioServer.get_bus_effect(i, 0) as AudioEffectReverb
		r.room_size = p[0]
		r.damping = p[1]
		r.wet = p[2] * (0.6 if b == "Voice" else 1.0)
		r.predelay_msec = p[3]
