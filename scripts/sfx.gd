class_name Sfx
extends Node
## Every sound is synthesised at startup: no audio files needed.

const RATE := 22050

var _players: Array = []
var _streams := {}
var _music: AudioStreamPlayer
var muted := false


func _ready() -> void:
	for i in 12:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.volume_db = -13.0
	_music.bus = "Music"
	add_child(_music)
	_build()


## Audio buses (created by settings.gd): Music, SFX, UI, Voice (guard chatter and radio).
const VOICE := ["huh", "chat", "radio", "snore", "sniff", "hoot"]


func play(name: String, vol_db := 0.0, pitch := 1.0, bus := "") -> void:
	if muted or not _streams.has(name):
		return
	for p in _players:
		if not p.playing:
			p.bus = bus if bus != "" else ("Voice" if name in VOICE else "SFX")
			p.stream = _streams[name]
			p.volume_db = vol_db
			p.pitch_scale = pitch
			p.play()
			return


func music(on: bool) -> void:
	if on and not muted and not _music.playing:
		_music.play()
	elif (not on or muted) and _music.playing:
		_music.stop()


func toggle_mute() -> void:
	muted = not muted
	music(not muted)


# ---------------------------------------------------------------- synthesis

func _wav(s: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i in s.size():
		data.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = s.size()
	return w


static func _osc(wave: String, ph: float) -> float:
	match wave:
		"square": return 1.0 if fmod(ph, 1.0) < 0.5 else -1.0
		"tri": return 4.0 * absf(fmod(ph, 1.0) - 0.5) - 1.0
		"saw": return 2.0 * fmod(ph, 1.0) - 1.0
	return sin(ph * TAU)


## A note with a sliding pitch and a simple attack/decay envelope, mixed into buf.
func _note(buf: PackedFloat32Array, start: float, dur: float, f0: float, f1: float, wave := "sine",
		vol := 0.5, attack := 0.005, decay_pow := 1.5) -> void:
	var n := int(dur * RATE)
	var s0 := int(start * RATE)
	var ph := 0.0
	for i in n:
		var k := float(i) / n
		var env := minf(1.0, i / (attack * RATE + 1.0)) * pow(1.0 - k, decay_pow)
		ph += lerpf(f0, f1, k) / RATE
		var idx := s0 + i
		if idx < buf.size():
			buf[idx] += _osc(wave, ph) * env * vol


func _noise(buf: PackedFloat32Array, start: float, dur: float, vol := 0.4, smooth0 := 0.5, smooth1 := 0.5,
		decay_pow := 2.0) -> void:
	var n := int(dur * RATE)
	var s0 := int(start * RATE)
	var y := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(start * 1000) + n
	for i in n:
		var k := float(i) / n
		var a := lerpf(smooth0, smooth1, k)
		y = lerpf(y, rng.randf_range(-1.0, 1.0), a)
		var idx := s0 + i
		if idx < buf.size():
			buf[idx] += y * vol * pow(1.0 - k, decay_pow) * minf(1.0, i / 40.0)


func _buf(sec: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(sec * RATE))
	return b


func _build() -> void:
	var b: PackedFloat32Array

	b = _buf(0.08); _noise(b, 0, 0.08, 0.5, 0.18, 0.05, 3.0); _streams["step"] = _wav(b)
	b = _buf(0.22); _note(b, 0, 0.07, 880, 880, "square", 0.18); _note(b, 0.07, 0.15, 1320, 1320, "square", 0.18)
	_streams["grab"] = _wav(b)
	b = _buf(0.35); _note(b, 0, 0.08, 988, 988, "square", 0.16); _note(b, 0.08, 0.27, 1319, 1319, "square", 0.16)
	_streams["coin"] = _wav(b)
	b = _buf(0.15); _note(b, 0, 0.12, 520, 480, "sine", 0.5); _noise(b, 0, 0.02, 0.4, 0.9, 0.9)
	_streams["button"] = _wav(b)
	b = _buf(0.2); _noise(b, 0, 0.03, 0.6, 0.9, 0.9); _note(b, 0.02, 0.15, 180, 120, "tri", 0.5)
	_streams["lever"] = _wav(b)
	b = _buf(0.45); _noise(b, 0, 0.45, 0.35, 0.03, 0.25, 1.2); _note(b, 0, 0.4, 90, 60, "sine", 0.3)
	_streams["door"] = _wav(b)
	b = _buf(0.5)
	for i in 3:
		_note(b, i * 0.08, 0.3, [660, 880, 1175][i], [660, 880, 1175][i], "tri", 0.3)
	_streams["unlock"] = _wav(b)
	b = _buf(0.3); _noise(b, 0, 0.3, 0.35, 0.02, 0.3, 1.0); _streams["throw"] = _wav(b)
	b = _buf(0.1); _note(b, 0, 0.08, 500, 950, "sine", 0.5); _streams["catch"] = _wav(b)
	b = _buf(0.12); _note(b, 0, 0.1, 300, 200, "tri", 0.4); _noise(b, 0, 0.05, 0.3, 0.3, 0.1)
	_streams["drop"] = _wav(b)
	b = _buf(0.6); _note(b, 0, 0.6, 400, 80, "saw", 0.25, 0.01, 1.0); _streams["fall"] = _wav(b)
	b = _buf(0.5); _note(b, 0, 0.5, 1320, 1320, "sine", 0.35, 0.002, 2.5); _note(b, 0, 0.5, 1980, 1980, "sine", 0.12, 0.002, 3.0)
	_streams["ping"] = _wav(b)
	b = _buf(0.3); _note(b, 0, 0.28, 260, 470, "tri", 0.4, 0.02, 0.6); _streams["huh"] = _wav(b)
	# small talk: two cheerful "mm-hm" blips; radio: a squelch of static and a beep
	b = _buf(0.4); _note(b, 0, 0.14, 330, 420, "tri", 0.3, 0.02, 0.5); _note(b, 0.18, 0.18, 420, 300, "tri", 0.3, 0.02, 0.5)
	_streams["chat"] = _wav(b)
	b = _buf(0.45); _noise(b, 0, 0.3, 0.22, 0.01, 0.2, 0.6); _note(b, 0.3, 0.12, 1400, 1400, "square", 0.12, 0.005, 0.4)
	_streams["radio"] = _wav(b)
	b = _buf(1.0)
	for i in 4:
		_note(b, i * 0.25, 0.25, 700 if i % 2 == 0 else 950, 700 if i % 2 == 0 else 950, "square", 0.17, 0.01, 0.3)
	_streams["alarm"] = _wav(b)
	b = _buf(2.0)
	for i in 2:
		_note(b, i * 1.0, 1.0, 620, 920, "tri", 0.22, 0.05, 0.2)
	_streams["siren"] = _wav(b)
	b = _buf(1.1)
	for i in 3:
		_note(b, i * 0.28, 0.3, [392, 370, 349][i], [392, 370, 349][i] * 0.97, "saw", 0.2, 0.02, 0.8)
	_note(b, 0.84, 0.26, 330, 250, "saw", 0.22, 0.02, 0.5)
	_streams["paradox"] = _wav(b)
	b = _buf(0.8); _note(b, 0, 0.8, 1400, 140, "saw", 0.18, 0.01, 0.8); _noise(b, 0, 0.8, 0.12, 0.1, 0.4, 1.0)
	_streams["rewind"] = _wav(b)
	b = _buf(0.7)
	_note(b, 0, 0.12, 660, 660, "square", 0.15); _note(b, 0.18, 0.12, 660, 660, "square", 0.15)
	_note(b, 0.36, 0.3, 990, 990, "square", 0.17)
	_streams["go"] = _wav(b)
	b = _buf(1.6)
	var arp := [523, 659, 784, 1047]
	for i in 4:
		_note(b, i * 0.1, 0.25, arp[i], arp[i], "square", 0.14)
	for f in [523, 659, 784]:
		_note(b, 0.45, 1.1, f, f, "tri", 0.16, 0.01, 1.2)
	_streams["win"] = _wav(b)
	# co-op props
	b = _buf(0.22); _noise(b, 0, 0.025, 0.5, 0.9, 0.9); _note(b, 0.02, 0.18, 240, 180, "tri", 0.45); _noise(b, 0.1, 0.03, 0.4, 0.9, 0.9)
	_streams["keyturn"] = _wav(b)
	b = _buf(0.09); _note(b, 0, 0.08, 1760, 1760, "square", 0.12, 0.002, 0.8); _streams["beep"] = _wav(b)
	b = _buf(0.4); _note(b, 0, 0.1, 1175, 1175, "square", 0.13); _note(b, 0.1, 0.25, 1568, 1568, "square", 0.13)
	_streams["code_ok"] = _wav(b)
	b = _buf(0.45); _note(b, 0, 0.18, 220, 220, "square", 0.17, 0.002, 0.3); _note(b, 0.2, 0.22, 165, 165, "square", 0.17, 0.002, 0.3)
	_streams["code_bad"] = _wav(b)
	b = _buf(0.7); _noise(b, 0, 0.7, 0.25, 0.02, 0.06, 0.8); _note(b, 0, 0.7, 70, 110, "saw", 0.12, 0.05, 0.6)
	_streams["creak"] = _wav(b)
	b = _buf(0.35); _noise(b, 0, 0.06, 0.7, 0.6, 0.2); _note(b, 0, 0.3, 110, 55, "sine", 0.6, 0.002, 2.0)
	_streams["clunk"] = _wav(b)
	b = _buf(0.5); _noise(b, 0, 0.15, 0.3, 0.2, 0.1, 2.0); _noise(b, 0.25, 0.2, 0.35, 0.3, 0.1, 2.0); _note(b, 0, 0.45, 200, 420, "tri", 0.2, 0.02, 1.0)
	_streams["climb"] = _wav(b)
	b = _buf(0.25); _note(b, 0, 0.1, 660, 990, "sine", 0.35); _note(b, 0.08, 0.15, 990, 990, "sine", 0.25)
	_streams["give"] = _wav(b)
	b = _buf(0.04); _noise(b, 0, 0.012, 0.5, 0.95, 0.95, 4.0); _note(b, 0, 0.03, 2600, 2400, "sine", 0.2, 0.001, 4.0)
	_streams["click"] = _wav(b)
	b = _buf(0.3)
	for i in 4:
		_noise(b, i * 0.06, 0.03, 0.45, 0.85, 0.85, 3.0)
	_streams["rattle"] = _wav(b)
	b = _buf(1.2); _note(b, 0, 1.2, 58, 58, "sine", 0.35, 0.3, 0.4); _note(b, 0, 1.2, 116, 117, "sine", 0.12, 0.3, 0.4)
	_noise(b, 0, 1.2, 0.08, 0.02, 0.02, 0.4)
	_streams["hum"] = _wav(b)
	# unlock devices (docs/DEVICES.md)
	b = _buf(0.3); _note(b, 0, 0.28, 1200, 1800, "sine", 0.18, 0.01, 1.2); _note(b, 0.02, 0.25, 2400, 3600, "sine", 0.06, 0.01, 1.5)
	_streams["mirror"] = _wav(b)          # a glassy swish as the mirror turns
	b = _buf(0.35); _note(b, 0, 0.3, 880, 1320, "sine", 0.2, 0.03, 0.8); _note(b, 0.05, 0.28, 1760, 1760, "sine", 0.08, 0.02, 1.5)
	_streams["palm"] = _wav(b)            # a soft rising scan chime
	b = _buf(0.22); _noise(b, 0, 0.12, 0.3, 0.5, 0.15, 1.5); _note(b, 0.1, 0.1, 1568, 1568, "square", 0.1, 0.003, 0.8)
	_streams["swipe"] = _wav(b)           # card through the slot, then a beep
	b = _buf(0.6)
	for i in 6:
		_note(b, i * 0.07, 0.08, 520 + i * 60, 560 + i * 60, "square", 0.07, 0.003, 0.6)
	_noise(b, 0, 0.6, 0.06, 0.05, 0.05, 0.6)
	_streams["tape"] = _wav(b)            # a tape deck chattering into its loop
	b = _buf(0.5); _note(b, 0, 0.45, 600, 200, "tri", 0.22, 0.01, 1.0); _noise(b, 0, 0.05, 0.3, 0.8, 0.8)
	_streams["tape_end"] = _wav(b)        # the loop runs out: the tape winds down
	b = _buf(0.12); _noise(b, 0, 0.02, 0.6, 0.95, 0.95, 3.0); _note(b, 0.01, 0.1, 300, 240, "square", 0.12, 0.002, 2.0)
	_streams["fuse"] = _wav(b)            # a chunky toggle
	b = _buf(1.0); _note(b, 0, 0.9, 120, 30, "saw", 0.25, 0.005, 1.2); _noise(b, 0, 0.15, 0.4, 0.7, 0.2, 2.0)
	_streams["power_off"] = _wav(b)       # everything spins down
	b = _buf(0.9); _note(b, 0, 0.85, 40, 140, "saw", 0.16, 0.2, 0.6); _note(b, 0.6, 0.25, 1760, 1760, "sine", 0.08, 0.005, 2.0)
	_streams["power_on"] = _wav(b)
	b = _buf(0.18); _noise(b, 0, 0.02, 0.5, 0.9, 0.9); _note(b, 0.01, 0.15, 740, 740, "tri", 0.25, 0.005, 1.0)
	_streams["relay"] = _wav(b)           # a relay clacks in
	b = _buf(0.45); _note(b, 0, 0.12, 784, 784, "tri", 0.22); _note(b, 0.1, 0.12, 988, 988, "tri", 0.22); _note(b, 0.2, 0.22, 1319, 1319, "tri", 0.22)
	_streams["relay_ok"] = _wav(b)
	b = _buf(0.4); _note(b, 0, 0.35, 330, 160, "square", 0.12, 0.005, 0.8); _noise(b, 0, 0.04, 0.3, 0.8, 0.8)
	_streams["relay_fail"] = _wav(b)      # the chain drops out
	b = _buf(1.2)
	for i in 8:
		var f: float = [523.0, 659.0, 784.0, 659.0, 587.0, 698.0, 880.0, 698.0][i]
		_note(b, i * 0.14, 0.16, f, f, "tri", 0.16, 0.005, 1.0)
		_note(b, i * 0.14, 0.05, 110.0 if i % 2 == 0 else 165.0, 110.0, "sine", 0.18, 0.002, 2.0)
	_noise(b, 0, 0.1, 0.15, 0.1, 0.4, 1.0)
	_streams["radio_on"] = _wav(b)        # static, then a bright little jingle
	b = _buf(0.3); _noise(b, 0, 0.12, 0.25, 0.1, 0.3, 1.0); _note(b, 0.1, 0.15, 900, 300, "sine", 0.12, 0.005, 1.5)
	_streams["radio_off"] = _wav(b)
	b = _buf(0.16); _noise(b, 0, 0.03, 0.45, 0.9, 0.9, 3.0); _note(b, 0.0, 0.12, 1046, 1046, "tri", 0.16, 0.002, 2.5)
	_note(b, 0.0, 0.08, 2093, 2093, "sine", 0.05, 0.002, 3.0)
	_streams["ring"] = _wav(b)            # a brass ring clicks round one notch
	b = _buf(0.5)
	for i in 5:
		_note(b, i * 0.07, 0.06, 900 - i * 90, 880 - i * 90, "tri", 0.1, 0.002, 2.5)
	_streams["ring_back"] = _wav(b)       # the spring ratchets it back to rest
	b = _buf(0.5); _noise(b, 0, 0.08, 0.35, 0.4, 0.2, 2.0); _note(b, 0.08, 0.35, 1568, 1568, "sine", 0.14, 0.004, 1.6)
	_note(b, 0.08, 0.3, 2349, 2349, "sine", 0.05, 0.004, 2.0)
	_streams["chute"] = _wav(b)           # something lands in the tray: a soft thump and a bell
	b = _buf(0.45); _note(b, 0, 0.42, 95, 80, "saw", 0.12, 0.05, 0.6); _noise(b, 0, 0.4, 0.08, 0.05, 0.08, 0.8)
	_streams["scale_creak"] = _wav(b)     # the plates groan under too much weight
	b = _buf(0.9); _noise(b, 0, 0.06, 0.6, 0.9, 0.6, 2.0); _note(b, 0.02, 0.5, 220, 110, "square", 0.14, 0.003, 1.2)
	_note(b, 0.1, 0.7, 1400, 1380, "sine", 0.1, 0.002, 0.7)
	_streams["scale_tip"] = _wav(b)       # the needle slams over: a clank and a bell
	GadgetSfx.build(self)     # gadgets and guard archetypes (gadget_sfx.gd)
	_build_music()


## A sneaky 4-bar heist loop: plucked bass in A minor, finger snaps, soft hi-hats.
func _build_music() -> void:
	var bpm := 108.0
	var beat := 60.0 / bpm
	var bars := 4
	var b := _buf(bars * 4 * beat)
	# bass line in eighth notes (0 = rest), as MIDI notes
	var line := [45, 0, 48, 0, 52, 0, 50, 48,   45, 0, 48, 0, 53, 52, 50, 0,
		45, 0, 48, 0, 52, 0, 55, 53,   52, 0, 50, 0, 47, 0, 44, 0]
	for i in line.size():
		var n: int = line[i]
		if n == 0:
			continue
		var f := 440.0 * pow(2.0, (n - 69) / 12.0)
		_note(b, i * beat / 2.0, beat * 0.45, f, f, "tri", 0.55, 0.004, 2.2)
		_note(b, i * beat / 2.0, beat * 0.3, f * 2.0, f * 2.0, "sine", 0.12, 0.004, 3.0)
	for i in bars * 8:
		_noise(b, i * beat / 2.0, 0.04, 0.12 if i % 2 == 0 else 0.07, 0.95, 0.95, 4.0)   # hi-hat
	for i in bars * 4:
		if i % 2 == 1:
			_noise(b, i * beat, 0.07, 0.35, 0.7, 0.4, 3.0)   # finger snap on 2 and 4
	# little vibraphone motif on top in bar 2 and 4
	var mel := [[1.0, 76], [1.5, 79], [2.0, 81], [3.5, 79], [9.0, 76], [9.5, 74], [10.0, 72], [11.0, 71]]
	for m in mel:
		var f := 440.0 * pow(2.0, (m[1] - 69) / 12.0)
		_note(b, (4.0 + m[0]) * beat, beat * 0.9, f, f, "sine", 0.1, 0.005, 1.8)
	_streams["music"] = _wav(b, true)
	_music.stream = _streams["music"]


# ---------------------------------------------------------------- story intro (built on demand)

var _intro_task := -1
var _intro_built := {}


## Builds the intro's music and sound effects on a worker thread (the game never needs
## them, so they cost nothing at startup). `wait` blocks until they are ready.
func build_intro(wait := false) -> void:
	if _streams.has("intro_music"):
		return
	if _intro_task < 0:
		_intro_task = WorkerThreadPool.add_task(_build_intro)
	if wait:
		_finish_intro()


## Non-blocking: true once the intro's streams are built (merges them on first success).
func intro_ready() -> bool:
	if _streams.has("intro_music"):
		return true
	if _intro_task < 0 or not WorkerThreadPool.is_task_completed(_intro_task):
		return false
	_finish_intro()
	return true


## Joins the worker task exactly once (a task ID is invalid after its first wait, which
## used to log "Invalid Task ID") and publishes what it built.
func _finish_intro() -> void:
	if _intro_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_intro_task)
		_intro_task = -1
	_streams.merge(_intro_built)


func stream(name: String) -> AudioStream:
	return _streams.get(name)


func _build_intro() -> void:
	var d := {}
	var b: PackedFloat32Array
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# rain: soft hiss + scattered droplets (loop)
	b = _buf(3.0)
	_noise(b, 0, 3.0, 0.2, 0.45, 0.45, 0.0)
	_noise(b, 0, 3.0, 0.1, 0.06, 0.06, 0.0)
	for i in 70:
		_noise(b, rng.randf_range(0.0, 2.95), 0.03, rng.randf_range(0.05, 0.16), 0.85, 0.6, 3.0)
	d["rain"] = _wav(b, true)
	# police drone rotor buzz (loop)
	b = _buf(2.0)
	_note(b, 0, 2.0, 118, 118, "saw", 0.08, 0.01, 0.0)
	_note(b, 0, 2.0, 236.5, 236.5, "square", 0.025, 0.01, 0.0)
	_noise(b, 0, 2.0, 0.08, 0.3, 0.3, 0.0)
	d["drone"] = _wav(b, true)
	# far sirens, two-tone wail (loop)
	b = _buf(4.0)
	_note(b, 0, 2.0, 560, 840, "tri", 0.2, 0.25, 0.0)
	_note(b, 2.0, 2.0, 840, 560, "tri", 0.2, 0.25, 0.0)
	_note(b, 0.5, 2.0, 700, 1000, "tri", 0.08, 0.3, 0.0)
	_note(b, 2.5, 1.5, 1000, 760, "tri", 0.08, 0.3, 0.0)
	d["sirens"] = _wav(b, true)
	# skylight crash: glass burst + tinkles
	b = _buf(1.6)
	_noise(b, 0, 0.55, 0.55, 0.95, 0.6, 2.2)
	for i in 22:
		var f := rng.randf_range(2400.0, 6200.0)
		_note(b, rng.randf_range(0.0, 1.0), 0.3, f, f * 0.98, "sine", 0.07, 0.001, 3.0)
	d["glass"] = _wav(b)
	b = _buf(1.0); _note(b, 0, 0.9, 95, 30, "sine", 0.9, 0.002, 1.6); _noise(b, 0, 0.25, 0.55, 0.3, 0.05, 2.0)
	d["impact"] = _wav(b)
	# title boom
	b = _buf(3.2)
	_note(b, 0, 3.2, 58, 27, "sine", 0.85, 0.003, 1.2)
	_note(b, 0, 2.6, 116, 54, "tri", 0.22, 0.003, 2.0)
	_noise(b, 0, 1.4, 0.3, 0.07, 0.01, 1.4)
	for f in [440.0, 554.4, 659.3, 880.0]:
		_note(b, 0.02, 3.0, f, f, "sine", 0.05, 0.01, 1.6)
	d["boom"] = _wav(b)
	# swell (reversed noise) into a hit
	b = _buf(1.2); _noise(b, 0, 1.2, 0.4, 0.04, 0.45, 1.4); b.reverse()
	d["whoosh"] = _wav(b)
	# tape rewind: falling saws + chirps
	b = _buf(2.6)
	_note(b, 0, 2.6, 1700, 120, "saw", 0.12, 0.01, 0.3)
	_note(b, 0, 2.6, 850, 60, "square", 0.05, 0.01, 0.3)
	_noise(b, 0, 2.6, 0.14, 0.3, 0.05, 0.4)
	for i in 10:
		_note(b, i * 0.24, 0.2, 2600, 700, "sine", 0.07, 0.002, 1.5)
	d["rewind_long"] = _wav(b)
	b = _buf(0.7); _noise(b, 0, 0.7, 0.22, 0.4, 0.12, 0.8); d["paper"] = _wav(b)
	b = _buf(0.6)
	_note(b, 0, 0.05, 2600, 2600, "square", 0.1, 0.001, 1.0)
	_noise(b, 0.02, 0.45, 0.2, 0.9, 0.7, 2.0)
	_note(b, 0.05, 0.5, 60, 60, "sine", 0.25, 0.01, 1.0)
	d["tv_on"] = _wav(b)
	# device clamps on: click + rising cyan chime
	b = _buf(1.5)
	_noise(b, 0, 0.03, 0.5, 0.9, 0.9)
	_note(b, 0, 0.08, 1400, 900, "tri", 0.3)
	for i in 3:
		var f: float = [660.0, 990.0, 1320.0][i]
		_note(b, 0.08 + i * 0.08, 1.2, f, f, "sine", 0.2, 0.01, 2.0)
	d["clamp"] = _wav(b)
	b = _buf(0.5); _note(b, 0, 0.4, 2300, 2300, "sine", 0.25, 0.001, 3.0); _note(b, 0, 0.3, 3460, 3460, "sine", 0.12, 0.001, 3.0)
	d["clink"] = _wav(b)
	b = _buf(0.9)
	_noise(b, 0, 0.3, 0.45, 0.9, 0.5, 2.0)
	for i in 9:
		var f := rng.randf_range(1800.0, 4200.0)
		_note(b, rng.randf_range(0.0, 0.4), 0.25, f, f, "sine", 0.08, 0.001, 3.0)
	d["shatter"] = _wav(b)
	# freeze-frame stinger
	b = _buf(1.3)
	_noise(b, 0, 0.08, 0.45, 0.6, 0.2, 2.0)
	for f in [220.0, 261.6, 329.6]:
		_note(b, 0, 1.2, f, f, "saw", 0.07, 0.002, 2.2)
	_note(b, 0, 0.35, 110, 55, "sine", 0.55, 0.002, 2.0)
	d["stinger"] = _wav(b)
	# echo shimmer
	b = _buf(2.4)
	var sh := [880.0, 1108.7, 1318.5, 1760.0]
	for i in sh.size():
		_note(b, i * 0.09, 2.2, sh[i], sh[i] * 1.003, "sine", 0.06, 0.35, 1.3)
	d["shimmer"] = _wav(b)
	d["intro_music"] = _intro_music()
	_intro_built = d


## Moody synth loop: Am9 - Fmaj7 - Cmaj7 - Em7 pads, a soft pulsing bass, a sparse
## echoing bell arpeggio and quiet ticks. 8 bars at 76 bpm (~25 s), loops seamlessly.
func _intro_music() -> AudioStreamWAV:
	var beat := 60.0 / 76.0
	var bar := beat * 4.0
	var n := int(bar * 8.0 * RATE)
	var b := PackedFloat32Array()
	b.resize(n)
	var chords := [[57, 64, 67, 71], [53, 57, 60, 64], [48, 55, 59, 64], [52, 55, 59, 62]]
	var roots := [45, 41, 48, 40]
	var tail := int(0.8 * RATE)
	for ci in 4:
		var s0 := int(ci * 2.0 * bar * RATE)
		var ln := int(2.0 * bar * RATE)
		for midi in chords[ci]:
			var f := 440.0 * pow(2.0, (midi - 69) / 12.0)
			var d1 := f / RATE * 1.004
			var d2 := f / RATE * 0.996
			var p1 := 0.0
			var p2 := 0.37
			for i in ln + tail:
				var env := minf(1.0, i / (1.1 * RATE))
				if i >= ln:
					env *= 1.0 - float(i - ln) / tail
				p1 += d1
				p2 += d2
				var lfo := 0.8 + 0.2 * sin(float(i) / RATE * 1.3)
				b[(s0 + i) % n] += (sin(p1 * TAU) + sin(p2 * TAU) * 0.8) * 0.03 * env * lfo
		# bass pulse on every beat (accent on 1)
		var fr := 440.0 * pow(2.0, (int(roots[ci]) - 69) / 12.0)
		for k in 8:
			_note(b, ci * 2.0 * bar + k * beat, beat * 0.95, fr, fr, "sine", 0.32 if k % 4 == 0 else 0.2, 0.02, 1.8)
			_note(b, ci * 2.0 * bar + k * beat, beat * 0.5, fr * 2.0, fr * 2.0, "tri", 0.04, 0.01, 2.5)
		# bell arpeggio in eighths (sparse), with a dotted-eighth echo
		var notes: Array = chords[ci]
		for k in 16:
			if k % 3 == 2:
				continue
			var m: int = notes[(k * 2 + ci) % 4] + 12
			var f := 440.0 * pow(2.0, (m - 69) / 12.0)
			var st := ci * 2.0 * bar + k * beat / 2.0
			if st + 0.6 + beat * 0.75 < bar * 8.0:
				_note(b, st, 0.6, f, f, "sine", 0.05, 0.003, 3.0)
				_note(b, st + beat * 0.75, 0.6, f, f, "sine", 0.022, 0.003, 3.0)
	for k in 64:
		_noise(b, k * beat / 2.0 + beat / 4.0, 0.03, 0.035 if k % 2 == 1 else 0.02, 0.95, 0.95, 4.0)
	return _wav(b, true)
