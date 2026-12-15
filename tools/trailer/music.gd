extends SceneTree
## The trailer score: an original heist groove (lo-fi house / synth-funk, 112.5 BPM, D minor),
## synthesised offline here, sample by sample, and laid against the cue sheet (sheet.gd) so
## every section change, hit and riser lands on the picture's cuts. The game's own synthesised
## SFX (scripts/sfx.gd: rewind, alarm, lockpick clicks, footsteps...) are mixed in underneath.
## No third-party audio. Output: a stereo 48 kHz 16-bit WAV, the beat / cut grid (CSV), the
## .srt of the on-screen text, and a numeric report (peak / RMS per section, spectrum, clicks).
## Run (headless is fine):
##   godot --headless --path . --script res://tools/trailer/music.gd -- --no-save
## Writes packaging/trailer/work/score.wav, beats.csv, cuts.csv, music_report.txt and
## packaging/trailer/EchoLoop_Trailer.srt

const Sheet := preload("res://tools/trailer/sheet.gd")
const SR := 48000
const BPM := Sheet.BPM
const BEAT := 60.0 / BPM
const SWING := 0.57                 # 16th swing: the off 16th lands at 57 % of the 8th
const OUT_DIR := "res://packaging/trailer/work/"
const SRT_PATH := "res://packaging/trailer/EchoLoop_Trailer.srt"

# D minor: i - VI - iv - V (Dm9, Bbmaj9, Gm9, A7)
const PADS := [[53, 57, 60, 64], [50, 53, 57, 60], [50, 53, 57, 58], [52, 55, 61, 64]]
const ROOTS := [38, 34, 31, 33]
const ARP := [[62, 65, 69, 72, 76], [58, 62, 65, 69, 72], [55, 58, 62, 65, 69], [57, 61, 64, 67, 69]]
## The hook: a 4-bar call and answer in 8th notes (-1 = rest).
const MOTIF := [
	[69, -1, 74, 77, -1, 76, 74, -1],
	[72, -1, -1, 69, -1, -1, 67, 69],
	[69, -1, 74, 77, -1, 79, 77, -1],
	[76, -1, -1, 73, -1, -1, 69, -1],
]

var N := 0
# buses (stereo, interleaved as two arrays)
var drL := PackedFloat32Array()
var drR := PackedFloat32Array()
var bsL := PackedFloat32Array()     # bass (sidechained)
var bsR := PackedFloat32Array()
var muL := PackedFloat32Array()     # pads (sidechained)
var muR := PackedFloat32Array()
var ldL := PackedFloat32Array()     # plucks / keys / arps (sidechained)
var ldR := PackedFloat32Array()
var fxL := PackedFloat32Array()     # risers, impacts, sweeps
var fxR := PackedFloat32Array()
var sfL := PackedFloat32Array()     # game sounds
var sfR := PackedFloat32Array()
var rvL := PackedFloat32Array()     # reverb send
var rvR := PackedFloat32Array()
var dlL := PackedFloat32Array()     # delay send
var dlR := PackedFloat32Array()
var duck := PackedFloat32Array()    # sidechain gain (1 = no duck)
var rng := RandomNumberGenerator.new()
var sfx: Sfx
var kicks: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	rng.seed = 20261215
	N = int(Sheet.END_BEAT * BEAT * SR)
	for a in [drL, drR, bsL, bsR, muL, muR, ldL, ldR, fxL, fxR, sfL, sfR, rvL, rvR, dlL, dlR, duck]:
		a.resize(N)
		a.fill(0.0)
	duck.fill(1.0)
	sfx = Sfx.new()
	root.add_child(sfx)
	await process_frame
	sfx.build_intro(true)
	var cap := 0
	while not sfx.intro_ready() and cap < 600:
		cap += 1
		await process_frame
	_compose()
	print("composed in %d ms" % (Time.get_ticks_msec() - t0))
	_lay_sfx()
	print("sfx in %d ms" % (Time.get_ticks_msec() - t0))
	var mix := _mixdown()
	print("mixed in %d ms" % (Time.get_ticks_msec() - t0))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_write_wav(OUT_DIR + "score.wav", mix[0], mix[1])
	_write_grid()
	_write_srt()
	_report(mix[0], mix[1])
	print("done in %d ms" % (Time.get_ticks_msec() - t0))
	quit()


# ------------------------------------------------------------------ time helpers

func bt(b: float) -> float:
	return b * BEAT


func bs(b: float) -> int:
	return int(round(b * BEAT * SR))


## Swung 16th position inside a beat: step 0..3 -> beat fraction.
func sw(step: int) -> float:
	var pair := step / 2
	var off := step % 2
	return pair * 0.5 + (SWING * 0.5 if off == 1 else 0.0)


func mtof(m: float) -> float:
	return 440.0 * pow(2.0, (m - 69.0) / 12.0)


func section(bar: int) -> String:
	for s in Sheet.SECTIONS:
		if bar >= int(s[1]) and bar < int(s[1]) + int(s[2]):
			return s[0]
	return "end"


# ------------------------------------------------------------------ instruments

func _pan(p: float) -> Vector2:
	var a := (clampf(p, -1.0, 1.0) + 1.0) * PI / 4.0
	return Vector2(cos(a), sin(a))


func kick(b: float, vel := 1.0, duck_depth := 0.55) -> void:
	var s0 := bs(b)
	var n := int(0.42 * SR)
	var ph := 0.0
	for i in n:
		var j := s0 + i
		if j >= N:
			break
		var t := float(i) / SR
		var f := 46.0 + 105.0 * exp(-t * 32.0)
		ph += f / SR
		var env := exp(-t * 7.5) * minf(1.0, t * 2000.0)
		var v := sin(TAU * ph) * env
		v += sin(TAU * ph * 2.0) * env * 0.12 * exp(-t * 20.0)
		if i < 160:
			v += (rng.randf() * 2.0 - 1.0) * 0.25 * (1.0 - i / 160.0)
		v = tanh(v * 1.4) * 0.46 * vel * minf(1.0, float(n - i) / 480.0)
		drL[j] += v
		drR[j] += v
	kicks.append([s0, duck_depth * vel])


func clap(b: float, vel := 1.0, verb := 0.25) -> void:
	var s0 := bs(b)
	var n := int(0.3 * SR)
	var lp := 0.0
	var hp := 0.0
	for i in n:
		var j := s0 + i
		if j >= N:
			break
		var t := float(i) / SR
		var e := 0.0
		for k in 3:
			var tk := t - k * 0.011
			if tk >= 0.0:
				e = maxf(e, exp(-tk * 180.0))
		e = maxf(e, 0.55 * exp(-maxf(t - 0.022, 0.0) * 16.0) * (1.0 if t > 0.022 else 0.0))
		var nz := rng.randf() * 2.0 - 1.0
		lp += (nz - lp) * 0.38
		hp = lp - hp * 0.0
		var body := sin(TAU * 185.0 * t) * exp(-t * 40.0) * 0.35
		var v := (hp * e + body) * 0.85 * vel
		drL[j] += v * 0.95
		drR[j] += v
		rvL[j] += v * verb
		rvR[j] += v * verb


func rim(b: float, vel := 0.5, pan := 0.2) -> void:
	var s0 := bs(b)
	var pp := _pan(pan)
	for i in int(0.08 * SR):
		var j := s0 + i
		if j >= N:
			break
		var t := float(i) / SR
		var v := (sin(TAU * 1700.0 * t) * 0.6 + sin(TAU * 820.0 * t) * 0.4) * exp(-t * 90.0) * vel * 0.4
		drL[j] += v * pp.x
		drR[j] += v * pp.y
		rvL[j] += v * 0.15
		rvR[j] += v * 0.15


func hat(b: float, vel := 0.5, open := false, pan := 0.0) -> void:
	var s0 := bs(b)
	var dec := 9.0 if open else 55.0
	var n := int((0.35 if open else 0.07) * SR)
	var pp := _pan(pan)
	var x1 := 0.0
	var y1 := 0.0
	for i in n:
		var j := s0 + i
		if j >= N:
			break
		var t := float(i) / SR
		var nz := rng.randf() * 2.0 - 1.0
		var y := 0.9 * (y1 + nz - x1)       # one-pole high-pass
		x1 = nz
		y1 = y
		var v := y * exp(-t * dec) * minf(1.0, t * 3000.0) * vel * 0.4
		drL[j] += v * pp.x
		drR[j] += v * pp.y


func shaker(b: float, vel := 0.3) -> void:
	var s0 := bs(b)
	var x1 := 0.0
	var y1 := 0.0
	for i in int(0.09 * SR):
		var j := s0 + i
		if j >= N:
			break
		var t := float(i) / SR
		var nz := rng.randf() * 2.0 - 1.0
		var y := 0.8 * (y1 + nz - x1)
		x1 = nz
		y1 = y
		var env := sin(clampf(t / 0.09, 0.0, 1.0) * PI) * exp(-t * 18.0)
		var v := y * env * vel * 0.3
		drL[j] += v * 0.7
		drR[j] += v * 1.0


func crash(b: float, vel := 0.8) -> void:
	var s0 := bs(b)
	var n := int(2.6 * SR)
	var x1 := 0.0
	var y1 := 0.0
	var x2 := 0.0
	var y2 := 0.0
	for i in n:
		var j := s0 + i
		if j >= N:
			break
		var t := float(i) / SR
		var a := rng.randf() * 2.0 - 1.0
		var b2 := rng.randf() * 2.0 - 1.0
		var ya := 0.85 * (y1 + a - x1)
		x1 = a
		y1 = ya
		var yb := 0.85 * (y2 + b2 - x2)
		x2 = b2
		y2 = yb
		var env := exp(-t * 1.6) * minf(1.0, t * 4000.0) * vel * 0.2
		fxL[j] += ya * env
		fxR[j] += yb * env
		rvL[j] += (ya + yb) * env * 0.15
		rvR[j] += (ya + yb) * env * 0.15


## Reverse cymbal: a swell that ends exactly at beat `end_b`.
func rev_cymbal(end_b: float, beats := 4.0, vel := 0.8) -> void:
	var s1 := bs(end_b)
	var n := int(bt(beats) * SR)
	var s0 := s1 - n
	var x1 := 0.0
	var y1 := 0.0
	var x2 := 0.0
	var y2 := 0.0
	for i in n:
		var j := s0 + i
		if j < 0 or j >= N:
			continue
		var k := float(i) / n
		var a := rng.randf() * 2.0 - 1.0
		var b2 := rng.randf() * 2.0 - 1.0
		var ya := 0.9 * (y1 + a - x1)
		x1 = a
		y1 = ya
		var yb := 0.9 * (y2 + b2 - x2)
		x2 = b2
		y2 = yb
		var env := pow(k, 3.2) * vel * 0.32 * (1.0 if i < n - 24 else float(n - i) / 24.0)
		fxL[j] += ya * env
		fxR[j] += yb * env
		rvL[j] += (ya + yb) * env * 0.2
		rvR[j] += (ya + yb) * env * 0.2


## Riser: filtered noise sweeping up plus a rising tone, ending at `end_b`.
func riser(end_b: float, beats: float, vel := 0.7) -> void:
	var n := int(bt(beats) * SR)
	var s0 := bs(end_b) - n
	var ic1 := 0.0
	var ic2 := 0.0
	var ph := 0.0
	var g := 0.0
	var k := 1.0 / 3.0
	for i in n:
		var j := s0 + i
		if j < 0 or j >= N:
			continue
		var u := float(i) / n
		if i % 32 == 0:
			g = tan(PI * minf(200.0 * pow(40.0, u), 15000.0) / SR)
		var a1 := 1.0 / (1.0 + g * (g + k))
		var a2 := g * a1
		var a3 := g * a2
		var v0 := rng.randf() * 2.0 - 1.0
		var v3 := v0 - ic2
		var v1 := a1 * ic1 + a2 * v3
		var v2 := ic2 + a2 * ic1 + a3 * v3
		ic1 = 2.0 * v1 - ic1
		ic2 = 2.0 * v2 - ic2
		ph += (110.0 * pow(8.0, u)) / SR
		var tone := (fmod(ph, 1.0) * 2.0 - 1.0) * 0.12
		var env := pow(u, 2.0) * vel * 0.5 * (1.0 if i < n - 48 else float(n - i) / 48.0)
		var v := (v1 * 1.4 + tone) * env
		var sp := sin(u * 40.0) * 0.4
		fxL[j] += v * (1.0 - sp * 0.5)
		fxR[j] += v * (1.0 + sp * 0.5)
		rvL[j] += v * 0.3
		rvR[j] += v * 0.3


## Down-sweep (for the rewind and the end).
func downer(b: float, beats: float, vel := 0.6) -> void:
	var s0 := bs(b)
	var n := int(bt(beats) * SR)
	var ph := 0.0
	for i in n:
		var j := s0 + i
		if j >= N:
			break
		var u := float(i) / n
		ph += (900.0 * pow(0.05, u)) / SR
		var v := sin(TAU * ph) * (1.0 - u) * (1.0 - u) * vel * 0.25 * minf(1.0, u * 200.0)
		fxL[j] += v
		fxR[j] += v
		rvL[j] += v * 0.4
		rvR[j] += v * 0.4


## Sub boom + noise body (impacts on the big cuts).
func impact(b: float, vel := 1.0) -> void:
	var s0 := bs(b)
	var n := int(2.2 * SR)
	var ph := 0.0
	var lp := 0.0
	for i in n:
		var j := s0 + i
		if j >= N:
			break
		var t := float(i) / SR
		ph += (38.0 + 70.0 * exp(-t * 9.0)) / SR
		var sub := sin(TAU * ph) * exp(-t * 2.2)
		lp += ((rng.randf() * 2.0 - 1.0) - lp) * 0.08
		var nz := lp * exp(-t * 7.0) * 1.6
		var v := tanh((sub * 0.9 + nz) * 1.3) * 0.62 * vel * minf(1.0, t * 3000.0)
		fxL[j] += v
		fxR[j] += v
		rvL[j] += nz * 0.25 * vel
		rvR[j] += nz * 0.25 * vel
	kicks.append([s0, 0.75 * vel])


## The round bass: sine + soft triangle, a little drive, short glide-free notes.
func bass(b: float, beats: float, m: int, vel := 1.0, lp_hz := 900.0) -> void:
	var s0 := bs(b)
	var n := int(bt(beats) * SR)
	var f := mtof(m)
	var ph := 0.0
	var lp := 0.0
	var a := 1.0 - exp(-TAU * lp_hz / SR)
	var rel := int(0.03 * SR)
	for i in n + rel:
		var j := s0 + i
		if j >= N:
			break
		var t := float(i) / SR
		ph += f / SR
		var p := fmod(ph, 1.0)
		var tri := 1.0 - 4.0 * absf(p - 0.5)
		var x := sin(TAU * p) * 0.8 + tri * 0.35 + sin(TAU * p * 2.0) * 0.12
		x = tanh(x * 1.6)
		lp += (x - lp) * a
		var env := minf(1.0, t * 600.0) * (0.75 + 0.25 * exp(-t * 6.0))
		if i >= n:
			env *= 1.0 - float(i - n) / rel
		var v := lp * env * vel * 0.22
		bsL[j] += v
		bsR[j] += v


## Warm wide pad: two detuned polyBLEP saws per note through a low-pass, slow attack.
func pad(b: float, beats: float, notes: Array, vel := 1.0, cutoff := 1400.0, cut_to := -1.0) -> void:
	var s0 := bs(b)
	var n := int(bt(beats) * SR)
	var att := 0.35 * SR
	var rel := int(0.8 * SR)
	if cut_to < 0.0:
		cut_to = cutoff
	for vi in notes.size():
		var m: int = notes[vi]
		var pan := -0.6 + 1.2 * vi / maxf(notes.size() - 1, 1)
		var pp := _pan(pan)
		for d in [-1.0, 1.0]:
			var f := mtof(m) * pow(2.0, d * 8.0 / 1200.0)
			var dt := f / SR
			var ph := rng.randf()
			var ic1 := 0.0
			var ic2 := 0.0
			var g := 0.0
			var kq := 1.0 / 0.9
			var gl := 0.6 if d < 0 else 1.0
			var gr := 1.0 if d < 0 else 0.6
			for i in n + rel:
				var j := s0 + i
				if j >= N:
					break
				if i % 64 == 0:
					var u := clampf(float(i) / n, 0.0, 1.0)
					var fc := lerpf(cutoff, cut_to, u) * (1.0 + 0.12 * sin(TAU * 0.13 * (j / float(SR)) + vi))
					g = tan(PI * minf(fc, 16000.0) / SR)
				ph += dt
				if ph >= 1.0:
					ph -= 1.0
				var s := 2.0 * ph - 1.0
				if ph < dt:
					var q := ph / dt
					s -= q + q - q * q - 1.0
				elif ph > 1.0 - dt:
					var q := (ph - 1.0) / dt
					s -= q * q + q + q + 1.0
				var a1 := 1.0 / (1.0 + g * (g + kq))
				var a2 := g * a1
				var a3 := g * a2
				var v3 := s - ic2
				var v1 := a1 * ic1 + a2 * v3
				var v2 := ic2 + a2 * ic1 + a3 * v3
				ic1 = 2.0 * v1 - ic1
				ic2 = 2.0 * v2 - ic2
				var env := minf(1.0, i / att)
				if i >= n:
					env *= exp(-float(i - n) / (0.25 * SR))
				var v := v2 * env * vel * 0.11
				muL[j] += v * pp.x * gl
				muR[j] += v * pp.y * gr
				rvL[j] += v * 0.35 * pp.x
				rvR[j] += v * 0.35 * pp.y


## Plucky lead: saw + square through a fast filter envelope; goes to the delay.
func pluck(b: float, beats: float, m: int, vel := 1.0, bright := 1.0, pan := 0.1, verb := 0.2, delay := 0.35) -> void:
	var s0 := bs(b)
	var f := mtof(m)
	var dt := f / SR
	var n := int(minf(bt(beats), 0.9) * SR) + int(0.25 * SR)
	var ph := 0.0
	var ic1 := 0.0
	var ic2 := 0.0
	var g := 0.0
	var kq := 1.0 / 2.2
	var pp := _pan(pan)
	var hold := int(bt(beats) * SR)
	for i in n:
		var j := s0 + i
		if j >= N:
			break
		var t := float(i) / SR
		if i % 16 == 0:
			var fc := (1000.0 + 6500.0 * bright * exp(-t * 12.0)) * (0.8 + 0.2 * vel)
			g = tan(PI * minf(fc, 16000.0) / SR)
		ph += dt
		if ph >= 1.0:
			ph -= 1.0
		var saw := 2.0 * ph - 1.0
		var sq := 1.0 if ph < 0.5 else -1.0
		var x := saw * 0.6 + sq * 0.4
		var a1 := 1.0 / (1.0 + g * (g + kq))
		var a2 := g * a1
		var a3 := g * a2
		var v3 := x - ic2
		var v1 := a1 * ic1 + a2 * v3
		var v2 := ic2 + a2 * ic1 + a3 * v3
		ic1 = 2.0 * v1 - ic1
		ic2 = 2.0 * v2 - ic2
		var env := minf(1.0, t * 1500.0) * exp(-t * 5.0)
		if i > hold:
			env *= exp(-float(i - hold) / (0.04 * SR))
		var v := v2 * env * vel * 0.36
		ldL[j] += v * pp.x
		ldR[j] += v * pp.y
		rvL[j] += v * verb
		rvR[j] += v * verb
		dlL[j] += v * delay
		dlR[j] += v * delay


## Soft keys (FM-ish electric piano / music box) for the breakdown and the hideout.
func keys(b: float, beats: float, m: int, vel := 1.0, pan := 0.0, verb := 0.45, bell := 1.0) -> void:
	var s0 := bs(b)
	var f := mtof(m)
	var n := int((bt(beats) + 1.2) * SR)
	var pp := _pan(pan)
	for i in n:
		var j := s0 + i
		if j >= N:
			break
		var t := float(i) / SR
		var mod := sin(TAU * f * 2.0 * t) * (1.6 * bell * exp(-t * 8.0) + 0.2)
		var v := sin(TAU * f * t + mod) * exp(-t * 2.6) * minf(1.0, t * 800.0) * minf(1.0, float(n - i) / 960.0) * vel * 0.2
		ldL[j] += v * pp.x
		ldR[j] += v * pp.y
		rvL[j] += v * verb
		rvR[j] += v * verb
		dlL[j] += v * 0.15
		dlR[j] += v * 0.15


## A short bright chord stab.
func stab(b: float, notes: Array, vel := 1.0, beats := 0.5) -> void:
	for m in notes:
		pluck(b, beats, m, vel * 0.6, 1.4, rng.randf_range(-0.5, 0.5), 0.3, 0.25)


## Vinyl crackle + hiss (lo-fi bed) between beats a and b.
func crackle(a: float, b: float, vel := 0.5) -> void:
	var s0 := bs(a)
	var s1 := mini(bs(b), N)
	var lp := 0.0
	for j in range(s0, s1):
		lp += ((rng.randf() * 2.0 - 1.0) - lp) * 0.2
		var v := lp * 0.006 * vel
		if rng.randf() < 0.00035 * vel:
			v += (rng.randf() * 2.0 - 1.0) * 0.08 * vel
		drL[j] += v
		drR[j] += v


## A glittery high shimmer (echo arrivals).
func glitter(b: float, beats: float, vel := 0.5) -> void:
	for k in 10:
		var m: int = [86, 88, 93, 89, 91, 96, 86, 93, 98, 88][k]
		keys(b + k * beats / 10.0, 0.2, m, vel * (1.0 - k * 0.06), rng.randf_range(-0.7, 0.7), 0.6, 0.6)


# ------------------------------------------------------------------ the arrangement

func _drums_bar(bar: int, style: String) -> void:
	var b0 := bar * 4.0
	match style:
		"half":
			kick(b0, 0.95)
			kick(b0 + 1.75, 0.55, 0.3)
			kick(b0 + 2.5, 0.8)
			rim(b0 + 1.0, 0.55)
			clap(b0 + 3.0, 0.7, 0.3)
			for k in 8:
				hat(b0 + k * 0.5 + (SWING - 0.5) * 0.5 * (k % 2), 0.45 if k % 2 == 0 else 0.3, false, 0.25)
		"full", "big":
			for k in 4:
				kick(b0 + k, 1.0)
			clap(b0 + 1.0, 0.95)
			clap(b0 + 3.0, 0.95)
			for k in 16:
				var beat_i := k / 4
				var st := k % 4
				var pos := b0 + beat_i + sw(st)
				var v: float = [0.55, 0.28, 0.42, 0.3][st]
				if style == "big":
					v *= 1.1
				hat(pos, v, false, 0.3 if st % 2 == 0 else -0.2)
			for k in 4:
				hat(b0 + k + 0.5, 0.35, true, -0.15)
			if style == "big":
				for k in 4:
					rim(b0 + k + 0.75, 0.3, -0.4)
		"lofi":
			kick(b0, 0.75, 0.4)
			kick(b0 + 1.5, 0.45, 0.2)
			kick(b0 + 2.0, 0.7, 0.4)
			kick(b0 + 2.75, 0.4, 0.2)
			clap(b0 + 1.0, 0.55, 0.35)
			clap(b0 + 3.0, 0.55, 0.35)
			for k in 8:
				hat(b0 + k * 0.5 + (SWING - 0.5) * 0.5 * (k % 2), 0.32 if k % 2 == 0 else 0.2, false, 0.2)


func _fill(bar: int, vel := 0.7) -> void:
	# a snare / rim fill on the last beat of a bar
	var b0 := bar * 4.0 + 3.0
	for k in 4:
		rim(b0 + k * 0.25, vel * (0.5 + 0.15 * k), -0.3 + 0.2 * k)
	clap(b0 + 0.75, vel * 0.6, 0.2)


func _bass_bar(bar: int, ci: int, style: String) -> void:
	var b0 := bar * 4.0
	var r: int = ROOTS[ci]
	match style:
		"house":
			# off-beat pumps with a little run at the end of the bar
			for k in 4:
				bass(b0 + k + 0.5, 0.42, r, 1.0)
			bass(b0 + 3.75, 0.2, r + 12, 0.7)
		"funk":
			bass(b0, 0.4, r, 1.0)
			bass(b0 + 0.75, 0.2, r, 0.6)
			bass(b0 + 1.5, 0.4, r + 12, 0.8)
			bass(b0 + 2.25, 0.25, r, 0.8)
			bass(b0 + 2.5, 0.4, r + 7, 0.8)
			bass(b0 + 3.5, 0.3, r + 10 if ci != 3 else r + 11, 0.75)
		"sub":
			bass(b0, 3.9, r, 0.8, 300.0)
		"verse":
			bass(b0, 0.9, r, 0.9)
			bass(b0 + 1.5, 0.4, r, 0.6)
			bass(b0 + 2.5, 0.9, r + 7, 0.7)
			bass(b0 + 3.5, 0.4, r + 12, 0.6)


func _motif_bar(bar: int, mi: int, transpose := 0, vel := 1.0, bright := 1.0, inst := "pluck") -> void:
	var b0 := bar * 4.0
	var line: Array = MOTIF[mi]
	for k in 8:
		var m: int = line[k]
		if m < 0:
			continue
		var length := 0.5
		var j := k + 1
		while j < 8 and line[j] < 0:
			length += 0.5
			j += 1
		var pos := b0 + k * 0.5 + (SWING - 0.5) * 0.5 * (k % 2) * 0.0
		if inst == "pluck":
			pluck(pos, minf(length, 1.0) * 0.9, m + transpose, vel, bright)
		else:
			keys(pos, length * 0.9, m + transpose, vel, 0.15, 0.5)


func _arp_bar(bar: int, ci: int, vel := 0.6, bright := 0.6, up := 0) -> void:
	var b0 := bar * 4.0
	var notes: Array = ARP[ci]
	var order := [0, 2, 1, 3, 2, 4, 3, 1, 0, 2, 1, 3, 4, 3, 2, 1]
	for k in 16:
		var m: int = notes[order[k]] + up
		pluck(b0 + (k / 4) + sw(k % 4), 0.22, m, vel * (1.0 if k % 4 == 0 else 0.7), bright, 0.35 if k % 2 == 0 else -0.35, 0.15, 0.2)


func _compose() -> void:
	var total_bars := int(ceil(Sheet.END_BEAT / 4.0))
	for bar in total_bars:
		var sec := section(bar)
		var ci := bar % 4
		var b0 := bar * 4.0
		match sec:
			"intro":
				pad(b0, 4.0, PADS[ci], 0.75, 650.0 + bar * 120.0, 800.0 + bar * 140.0)
				if bar >= 1:
					_motif_bar(bar, (bar - 1) % 4, 0, 0.5, 0.25, "keys")
				bass(b0, 3.9, ROOTS[ci], 0.35, 220.0)
			"title":
				pad(b0, 4.0, PADS[0] if bar == 5 else PADS[3], 0.9, 1100.0, 2400.0)
				_arp_bar(bar, 0 if bar == 5 else 3, 0.45, 0.35 + 0.3 * (bar - 5), 0)
				bass(b0, 3.9, ROOTS[0] if bar == 5 else ROOTS[3], 0.6, 260.0)
			"verse":
				_drums_bar(bar, "half")
				_bass_bar(bar, ci, "verse")
				pad(b0, 4.0, PADS[ci], 0.85, 1300.0, 1500.0)
				_motif_bar(bar, ci, 0, 0.7, 0.55)
			"rewind":
				pad(b0, 0.6, PADS[3], 0.6, 1600.0, 300.0)
			"drop1":
				_drums_bar(bar, "full")
				_bass_bar(bar, ci, "house")
				pad(b0, 4.0, PADS[ci], 0.8, 1700.0, 2000.0)
				_motif_bar(bar, ci, 0, 1.0, 1.0)
				if bar == 14:
					_fill(bar, 0.8)
			"montage":
				_drums_bar(bar, "full")
				for k in 16:
					shaker(b0 + (k / 4) + sw(k % 4), 0.25 + 0.15 * float(k % 2 == 1))
				_bass_bar(bar, ci, "funk" if bar >= 19 else "house")
				pad(b0, 4.0, PADS[ci], 0.7, 1800.0, 2200.0)
				if bar < 19:
					_motif_bar(bar, ci, 12 if bar >= 17 else 0, 0.9, 1.0)
				else:
					_arp_bar(bar, ci, 0.55, 0.9, 0)
					if ci == 0 or ci == 2:
						stab(b0 + 2.5, PADS[ci], 0.5)
				if bar == 18 or bar == 22:
					_fill(bar, 0.7)
			"breakdown":
				var chords := [PADS[1], PADS[3]]
				pad(b0, 4.0, chords[bar - 23], 0.85, 900.0, 600.0)
				bass(b0, 3.9, ROOTS[1] if bar == 23 else ROOTS[3], 0.55, 200.0)
				_motif_bar(bar, 2 if bar == 23 else 3, 0, 0.75, 1.0, "keys")
				for k in 8:
					hat(b0 + k * 0.5, 0.12, false, 0.3)
			"build":
				pad(b0, 4.0, PADS[0] if bar == 25 else PADS[3], 0.8, 700.0 + (bar - 25) * 1500.0, 2200.0 + (bar - 25) * 2500.0)
				_arp_bar(bar, 0 if bar == 25 else 3, 0.45, 0.4 + 0.5 * (bar - 25), 0)
				bass(b0, 3.9, ROOTS[0] if bar == 25 else ROOTS[3], 0.6, 300.0)
				# snare roll: 8ths, then 16ths, then 32nds, louder and louder
				var steps := 8 if bar == 25 else 16
				for k in steps:
					var pos := b0 + k * 4.0 / steps
					if bar == 26 and pos >= b0 + 3.0:
						break
					clap(pos, 0.25 + 0.5 * (float(bar - 25) * 0.5 + 0.5 * k / steps), 0.15)
				if bar == 26:
					for k in 8:
						clap(b0 + 3.0 + k * 0.0625 * 0.9, 0.5 + k * 0.05, 0.1)
					for k in 3:
						kick(b0 + k, 0.8)
			"drop2":
				_drums_bar(bar, "big")
				_bass_bar(bar, ci, "funk")
				pad(b0, 4.0, PADS[ci], 0.85, 2200.0, 2600.0)
				_motif_bar(bar, ci, 12, 1.0, 1.2)
				_motif_bar(bar, ci, 0, 0.55, 0.8)
				stab(b0, PADS[ci], 0.55)
				if bar == 30:
					_fill(bar, 0.9)
			"hideout":
				_drums_bar(bar, "lofi")
				_bass_bar(bar, ci, "verse")
				pad(b0, 4.0, PADS[ci], 0.75, 1000.0, 1100.0)
				_motif_bar(bar, ci, 12, 0.8, 1.0, "keys")
			"players":
				_drums_bar(bar, "full")
				_bass_bar(bar, ci, "house")
				pad(b0, 4.0, PADS[ci], 0.8, 1700.0, 2400.0)
				_arp_bar(bar, ci, 0.5, 0.8, 12 if bar == 35 else 0)
				if bar == 35:
					_fill(bar, 0.9)
			"end":
				if bar == 36:
					pad(b0, 10.0, [50, 53, 57, 60, 64, 69], 1.0, 2600.0, 500.0)
					bass(b0, 6.0, 38, 0.9, 400.0)
					stab(b0, [62, 65, 69, 72, 76], 0.8, 1.0)
					keys(b0 + 2.0, 1.0, 74, 0.5, -0.3, 0.7)
					keys(b0 + 2.5, 1.0, 77, 0.45, 0.3, 0.7)
					keys(b0 + 3.0, 2.0, 81, 0.4, 0.0, 0.8)
				if bar == 38:
					keys(b0, 3.0, 69, 0.3, -0.2, 0.9)
					keys(b0 + 0.5, 3.0, 74, 0.25, 0.2, 0.9)
	# ---- hits, risers and sweeps on the cue sheet
	crackle(0.0, 28.0, 0.8)
	crackle(124.0, 136.0, 0.6)
	rev_cymbal(20.0, 4.0, 0.7)
	impact(20.0, 1.0)
	crash(20.0, 0.6)
	glitter(21.0, 2.0, 0.35)
	_fill(6, 0.7)
	crash(28.0, 0.45)
	downer(40.0, 3.0, 0.8)
	rev_cymbal(44.0, 4.0, 1.0)
	glitter(40.5, 3.0, 0.4)
	impact(44.0, 0.85)
	crash(44.0, 0.9)
	crash(60.0, 0.6)
	crash(76.0, 0.5)
	rev_cymbal(92.0, 2.0, 0.5)
	crash(92.0, 0.4)
	riser(107.75, 7.75, 0.9)
	impact(102.0, 0.6)
	rev_cymbal(108.0, 4.0, 0.9)
	impact(108.0, 1.0)
	crash(108.0, 1.0)
	impact(120.0, 0.7)
	crash(120.0, 0.8)
	crash(124.0, 0.5)
	riser(144.0, 4.0, 0.6)
	impact(144.0, 1.1)
	crash(144.0, 0.9)
	glitter(144.5, 3.0, 0.4)
	# sidechain envelope from every kick / impact
	for kk in kicks:
		var s0: int = kk[0]
		var depth: float = kk[1]
		for i in int(0.32 * SR):
			var j: int = s0 + i
			if j >= N:
				break
			var t := float(i) / SR
			var g := 1.0 - depth * (minf(1.0, t * 400.0)) * exp(-t * 11.0)
			if g < duck[j]:
				duck[j] = g


# ------------------------------------------------------------------ the game's sound effects

func _stream_data(name: String) -> PackedFloat32Array:
	var s: AudioStreamWAV = sfx.stream(name)
	var out := PackedFloat32Array()
	if s == null:
		push_warning("no sfx " + name)
		return out
	var d := s.data
	var n := d.size() / 2
	var ratio := float(s.mix_rate) / SR
	var m := int(n / ratio)
	out.resize(m)
	for i in m:
		var x := i * ratio
		var a := int(x)
		var f := x - a
		var v0 := d.decode_s16(a * 2) / 32768.0
		var v1 := d.decode_s16(mini(a + 1, n - 1) * 2) / 32768.0 if a + 1 < n else v0
		out[i] = lerpf(v0, v1, f)
	# soft edges (no clicks) and no DC
	var mean := 0.0
	for v in out:
		mean += v
	mean /= maxf(out.size(), 1)
	var fade := mini(96, out.size() / 4)
	for i in out.size():
		var g := 1.0
		if i < 24:
			g = i / 24.0
		elif i > out.size() - fade:
			g = float(out.size() - i) / fade
		out[i] = (out[i] - mean) * g
	return out


var _cache := {}


func place(name: String, at_s: float, db: float, pan := 0.0, verb := 0.15, rate := 1.0) -> void:
	if not _cache.has(name):
		_cache[name] = _stream_data(name)
	var d: PackedFloat32Array = _cache[name]
	if d.is_empty():
		return
	var g := db_to_linear(db)
	var pp := _pan(pan)
	var s0 := int(at_s * SR)
	var n := int(d.size() / rate)
	for i in n:
		var j := s0 + i
		if j < 0 or j >= N:
			continue
		var x := i * rate
		var a := int(x)
		var v: float = d[mini(a, d.size() - 1)] * g
		sfL[j] += v * pp.x
		sfR[j] += v * pp.y
		rvL[j] += v * verb
		rvR[j] += v * verb


func _lay_sfx() -> void:
	# the cue sheet's sounds
	for sh in Sheet.SHOTS:
		for q in sh.get("sfx", []):
			var at: float = bt(float(sh["b"]) + float(q[0]))
			place(q[1], at, float(q[2]) - 4.0, rng.randf_range(-0.2, 0.2))
	# the intro film's own cues that fall inside each story window
	for sh in Sheet.SHOTS:
		if sh["act"] != "story":
			continue
		var film: Array = sh["film"]
		var fs := 0.0
		for k in Cinematic.SHOTS.size():
			if Cinematic.SHOTS[k]["id"] == film[0]:
				for q in Cinematic.SHOTS[k].get("sfx", []):
					var ft: float = q[0]
					var lt: float = (ft - float(film[1])) / float(film[2])
					if lt >= 0.0 and lt < bt(float(sh["n"])) - 0.1:
						place(q[1], bt(float(sh["b"])) + lt, float(q[2]) - 8.0, 0.0, 0.25)
	# rain under the city, the shop's quiet
	_loop_place("rain", 0.0, bt(5.0), -16.0)
	_loop_place("rain", bt(5.0), bt(20.0), -28.0)
	# title boom from the intro
	place("boom", bt(20.0), -6.0, 0.0, 0.1)
	# the rewind: the game's rewind sweep, stretched
	place("rewind", bt(40.0) + 0.05, -6.0, 0.0, 0.3, 0.7)
	place("rewind", bt(41.5), -12.0, 0.3, 0.3, 0.55)
	# the wheel creaks while it turns
	for k in 6:
		place("creak", bt(48.0 + k * 0.5), -16.0, 0.2, 0.1)
	# footsteps on the chase, on the 8ths
	for k in 24:
		var b := 108.0 + k * 0.5
		place("step", bt(b), -14.0 if k % 2 == 0 else -17.0, -0.15 if k % 2 == 0 else 0.15, 0.05, rng.randf_range(0.95, 1.08))
	for k in 8:
		place("step", bt(104.0 + k * 0.5), -18.0, 0.0, 0.05, 1.0)
	# far sirens under the escape
	_loop_place("siren", bt(104.0), bt(120.0), -24.0)


func _loop_place(name: String, a: float, b: float, db: float) -> void:
	if not _cache.has(name):
		_cache[name] = _stream_data(name)
	var d: PackedFloat32Array = _cache[name]
	if d.is_empty():
		return
	var len := d.size() / float(SR)
	var t := a
	while t < b:
		place(name, t, db, 0.0, 0.1)
		t += len * 0.98
	# fade the tail of the last copy into b with the bus envelope
	var s1 := int(b * SR)
	for i in range(s1, mini(s1 + int(len * SR), N)):
		sfL[i] *= maxf(0.0, 1.0 - float(i - s1) / (0.08 * SR))
		sfR[i] *= maxf(0.0, 1.0 - float(i - s1) / (0.08 * SR))


# ------------------------------------------------------------------ effects and mixdown

func _reverb(inL: PackedFloat32Array, inR: PackedFloat32Array) -> Array:
	var outL := PackedFloat32Array()
	var outR := PackedFloat32Array()
	outL.resize(N)
	outR.resize(N)
	var k := SR / 44100.0
	var comb_l := [1116, 1188, 1277, 1356, 1422, 1491]
	var ap_l := [556, 441, 341]
	var pre := int(0.022 * SR)
	for ch in 2:
		var src: PackedFloat32Array = inL if ch == 0 else inR
		var dst: PackedFloat32Array = outL if ch == 0 else outR
		var spread := 0 if ch == 0 else 23
		var bufs: Array = []
		var idx: Array = []
		var lens: Array = []
		var filt: Array = []
		for c in comb_l:
			var L := int((c + spread) * k)
			var b := PackedFloat32Array()
			b.resize(L)
			b.fill(0.0)
			bufs.append(b)
			lens.append(L)
			idx.append(0)
			filt.append(0.0)
		var abufs: Array = []
		var aidx: Array = []
		var alens: Array = []
		for c in ap_l:
			var L := int((c + spread) * k)
			var b := PackedFloat32Array()
			b.resize(L)
			b.fill(0.0)
			abufs.append(b)
			alens.append(L)
			aidx.append(0)
		var fb := 0.84
		var damp := 0.32
		var nc := comb_l.size()
		var c0: PackedFloat32Array = bufs[0]
		var c1: PackedFloat32Array = bufs[1]
		var c2: PackedFloat32Array = bufs[2]
		var c3: PackedFloat32Array = bufs[3]
		var c4: PackedFloat32Array = bufs[4]
		var c5: PackedFloat32Array = bufs[5]
		var L0: int = lens[0]
		var L1: int = lens[1]
		var L2: int = lens[2]
		var L3: int = lens[3]
		var L4: int = lens[4]
		var L5: int = lens[5]
		var i0 := 0
		var i1 := 0
		var i2 := 0
		var i3 := 0
		var i4 := 0
		var i5 := 0
		var f0 := 0.0
		var f1 := 0.0
		var f2 := 0.0
		var f3 := 0.0
		var f4 := 0.0
		var f5 := 0.0
		var a0: PackedFloat32Array = abufs[0]
		var a1: PackedFloat32Array = abufs[1]
		var a2: PackedFloat32Array = abufs[2]
		var A0: int = alens[0]
		var A1: int = alens[1]
		var A2: int = alens[2]
		var j0 := 0
		var j1 := 0
		var j2 := 0
		for i in N:
			var x: float = src[i - pre] * 0.12 if i >= pre else 0.0
			var y := 0.0
			var o := c0[i0]
			f0 = o * (1.0 - damp) + f0 * damp
			c0[i0] = x + f0 * fb
			i0 += 1
			if i0 >= L0:
				i0 = 0
			y += o
			o = c1[i1]
			f1 = o * (1.0 - damp) + f1 * damp
			c1[i1] = x + f1 * fb
			i1 += 1
			if i1 >= L1:
				i1 = 0
			y += o
			o = c2[i2]
			f2 = o * (1.0 - damp) + f2 * damp
			c2[i2] = x + f2 * fb
			i2 += 1
			if i2 >= L2:
				i2 = 0
			y += o
			o = c3[i3]
			f3 = o * (1.0 - damp) + f3 * damp
			c3[i3] = x + f3 * fb
			i3 += 1
			if i3 >= L3:
				i3 = 0
			y += o
			o = c4[i4]
			f4 = o * (1.0 - damp) + f4 * damp
			c4[i4] = x + f4 * fb
			i4 += 1
			if i4 >= L4:
				i4 = 0
			y += o
			o = c5[i5]
			f5 = o * (1.0 - damp) + f5 * damp
			c5[i5] = x + f5 * fb
			i5 += 1
			if i5 >= L5:
				i5 = 0
			y += o
			var bo := a0[j0]
			var z := -y + bo
			a0[j0] = y + bo * 0.5
			j0 += 1
			if j0 >= A0:
				j0 = 0
			bo = a1[j1]
			var z2 := -z + bo
			a1[j1] = z + bo * 0.5
			j1 += 1
			if j1 >= A1:
				j1 = 0
			bo = a2[j2]
			var z3 := -z2 + bo
			a2[j2] = z2 + bo * 0.5
			j2 += 1
			if j2 >= A2:
				j2 = 0
			dst[i] = z3
		if nc < 0:
			pass
	# high-pass the return (keep the lows dry and clean)
	_hp(outL, 180.0)
	_hp(outR, 180.0)
	return [outL, outR]


func _delay(inL: PackedFloat32Array, inR: PackedFloat32Array) -> Array:
	var outL := PackedFloat32Array()
	var outR := PackedFloat32Array()
	outL.resize(N)
	outR.resize(N)
	var d := int(bt(0.75) * SR)            # dotted 8th, ping-pong
	var fb := 0.38
	var lpL := 0.0
	var lpR := 0.0
	for i in N:
		var inl := inL[i]
		var inr := inR[i]
		var tl := outR[i - d] if i >= d else 0.0
		var tr := outL[i - d] if i >= d else 0.0
		lpL += (tl - lpL) * 0.35
		lpR += (tr - lpR) * 0.35
		outL[i] = (inl + inr) * 0.5 + lpL * fb
		outR[i] = lpR * fb
	return [outL, outR]


func _hp(a: PackedFloat32Array, hz: float) -> void:
	var rc := 1.0 / (TAU * hz)
	var dt := 1.0 / SR
	var al := rc / (rc + dt)
	var y := 0.0
	var xp := 0.0
	for i in a.size():
		var x := a[i]
		y = al * (y + x - xp)
		xp = x
		a[i] = y


func _lp(a: PackedFloat32Array, hz: float) -> void:
	var k := 1.0 - exp(-TAU * hz / SR)
	var y := 0.0
	for i in a.size():
		y += (a[i] - y) * k
		a[i] = y


func _lp_section(aL: PackedFloat32Array, aR: PackedFloat32Array, b0: float, b1: float, hz: float) -> void:
	# low-pass a stretch of a bus (lo-fi drums in the hideout), crossfaded at the edges
	var s0 := bs(b0)
	var s1 := mini(bs(b1), N)
	var a := 1.0 - exp(-TAU * hz / SR)
	var l := 0.0
	var r := 0.0
	var xf := int(0.05 * SR)
	for j in range(s0, s1):
		l += (aL[j] - l) * a
		r += (aR[j] - r) * a
		var w := clampf(minf(float(j - s0) / xf, float(s1 - j) / xf), 0.0, 1.0)
		aL[j] = lerpf(aL[j], l, w)
		aR[j] = lerpf(aR[j], r, w)


func _mixdown() -> Array:
	_lp_section(drL, drR, 124.0, 136.0, 1600.0)
	var dly := _delay(dlL, dlR)
	var dL: PackedFloat32Array = dly[0]
	var dR: PackedFloat32Array = dly[1]
	for i in N:
		rvL[i] += dL[i] * 0.3
		rvR[i] += dR[i] * 0.3
	var rv := _reverb(rvL, rvR)
	var rL: PackedFloat32Array = rv[0]
	var rR: PackedFloat32Array = rv[1]
	var L := PackedFloat32Array()
	var R := PackedFloat32Array()
	L.resize(N)
	R.resize(N)
	for i in N:
		var g := duck[i]
		var l := drL[i] * 0.9 + (bsL[i] + muL[i] + ldL[i]) * g + fxL[i] * 0.85 + sfL[i] + dL[i] * 0.55 * g + rL[i] * 0.9
		var r := drR[i] * 0.9 + (bsR[i] + muR[i] + ldR[i]) * g + fxR[i] * 0.85 + sfR[i] + dR[i] * 0.55 * g + rR[i] * 0.9
		L[i] = l
		R[i] = r
	_hp(L, 22.0)
	_hp(R, 22.0)
	_lp(L, 16500.0)
	_lp(R, 16500.0)
	# gentle glue drive, then a look-ahead peak limiter to -1 dBFS
	var pre := 1.25
	for i in N:
		L[i] *= 1.2
		R[i] *= 1.2
		L[i] = tanh(L[i] * pre) / pre * 1.0
		R[i] = tanh(R[i] * pre) / pre * 1.0
	_limit(L, R, db_to_linear(-1.6))
	# fades: in (no click), out to silence by the end of the film
	var fi := int(0.01 * SR)
	for i in fi:
		L[i] *= float(i) / fi
		R[i] *= float(i) / fi
	var fo0 := bs(Sheet.END_BEAT - 6.0)
	for i in range(fo0, N):
		var k := 1.0 - float(i - fo0) / (N - fo0)
		L[i] *= k * k
		R[i] *= k * k
	return [L, R]


func _limit(L: PackedFloat32Array, R: PackedFloat32Array, thr: float) -> void:
	var blk := 96
	var nb := int(ceil(float(N) / blk))
	var peaks := PackedFloat32Array()
	peaks.resize(nb)
	for b in nb:
		var p := 0.0
		for i in range(b * blk, mini((b + 1) * blk, N)):
			p = maxf(p, maxf(absf(L[i]), absf(R[i])))
		peaks[b] = p
	var gains := PackedFloat32Array()
	gains.resize(nb + 1)
	var g := 1.0
	var rel := 1.0 - exp(-float(blk) / (0.09 * SR))
	for b in nb:
		var p := maxf(peaks[b], peaks[mini(b + 1, nb - 1)])
		var want := minf(1.0, thr / maxf(p, 1e-9))
		if want < g:
			g = want
		else:
			g += (want - g) * rel
		gains[b] = g
	gains[nb] = g
	for b in nb:
		var g0 := gains[maxi(b - 1, 0)] if b > 0 else gains[0]
		g0 = minf(g0, gains[b])
		var g1 := gains[b]
		for i in range(b * blk, mini((b + 1) * blk, N)):
			var u := float(i - b * blk) / blk
			var gg := minf(lerpf(g0, g1, u), g1 if u > 0.5 else g0)
			L[i] *= gg
			R[i] *= gg
	var over := 0
	for i in N:
		if absf(L[i]) > thr:
			L[i] = thr * signf(L[i])
			over += 1
		if absf(R[i]) > thr:
			R[i] = thr * signf(R[i])
			over += 1
	print("limiter: %d samples clamped" % over)


# ------------------------------------------------------------------ output

func _write_wav(path: String, L: PackedFloat32Array, R: PackedFloat32Array) -> void:
	var data := PackedByteArray()
	data.resize(N * 4)
	for i in N:
		data.encode_s16(i * 4, clampi(int(round(L[i] * 32767.0)), -32768, 32767))
		data.encode_s16(i * 4 + 2, clampi(int(round(R[i] * 32767.0)), -32768, 32767))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer("RIFF".to_ascii_buffer())
	f.store_32(36 + data.size())
	f.store_buffer("WAVE".to_ascii_buffer())
	f.store_buffer("fmt ".to_ascii_buffer())
	f.store_32(16)
	f.store_16(1)
	f.store_16(2)
	f.store_32(SR)
	f.store_32(SR * 4)
	f.store_16(4)
	f.store_16(16)
	f.store_buffer("data".to_ascii_buffer())
	f.store_32(data.size())
	f.store_buffer(data)
	f.close()
	print("wrote ", path, " (", N / float(SR), " s)")


func _write_grid() -> void:
	var f := FileAccess.open(OUT_DIR + "beats.csv", FileAccess.WRITE)
	f.store_line("beat,bar,time_s,frame60")
	for b in Sheet.END_BEAT + 1:
		f.store_line("%d,%d,%.6f,%d" % [b, b / 4, bt(b), b * Sheet.BEAT_F])
	f.close()
	f = FileAccess.open(OUT_DIR + "cuts.csv", FileAccess.WRITE)
	f.store_line("shot,beat,time_s,frame60,transition")
	for sh in Sheet.SHOTS:
		f.store_line("%s,%d,%.6f,%d,%s" % [sh["id"], sh["b"], bt(float(sh["b"])), int(sh["b"]) * Sheet.BEAT_F, sh.get("in", "cut")])
	f.close()


func _srt_time(t: float) -> String:
	var ms := int(round(t * 1000.0))
	return "%02d:%02d:%02d,%03d" % [ms / 3600000, (ms / 60000) % 60, (ms / 1000) % 60, ms % 1000]


func _write_srt() -> void:
	var f := FileAccess.open(SRT_PATH, FileAccess.WRITE)
	var n := 1
	for ln in Sheet.subtitle_lines():
		f.store_line(str(n))
		f.store_line("%s --> %s" % [_srt_time(ln[0]), _srt_time(ln[1])])
		f.store_line(ln[2])
		f.store_line("")
		n += 1
	f.close()


# ------------------------------------------------------------------ numbers (we can't listen)

func _report(L: PackedFloat32Array, R: PackedFloat32Array) -> void:
	var lines: Array = []
	lines.append("section      bars    peak dBFS   RMS dBFS   low%%  mid%%  high%%")
	for s in Sheet.SECTIONS:
		var a := bs(float(s[1]) * 4.0)
		var b := mini(bs((float(s[1]) + float(s[2])) * 4.0), N)
		var pk := 0.0
		var sq := 0.0
		var lo := 0.0
		var mid := 0.0
		var hi := 0.0
		var l1 := 0.0
		var l2 := 0.0
		var a_lo := 1.0 - exp(-TAU * 200.0 / SR)
		var a_mid := 1.0 - exp(-TAU * 2000.0 / SR)
		for i in range(a, b):
			var m := (L[i] + R[i]) * 0.5
			pk = maxf(pk, maxf(absf(L[i]), absf(R[i])))
			sq += m * m
			l1 += (m - l1) * a_lo
			l2 += (m - l2) * a_mid
			lo += l1 * l1
			mid += (l2 - l1) * (l2 - l1)
			hi += (m - l2) * (m - l2)
		var tot := maxf(lo + mid + hi, 1e-12)
		lines.append("%-11s %3d-%-3d  %8.2f  %8.2f   %4.0f  %4.0f  %4.0f" % [s[0], s[1], int(s[1]) + int(s[2]) - 1,
			linear_to_db(maxf(pk, 1e-9)), linear_to_db(maxf(sqrt(sq / maxf(b - a, 1)), 1e-9)), lo / tot * 100.0, mid / tot * 100.0, hi / tot * 100.0])
	# DC and clicks: a click is a sample-to-sample jump far above the local signal slope
	var dcl := 0.0
	var dcr := 0.0
	for i in N:
		dcl += L[i]
		dcr += R[i]
	lines.append("DC offset: L %.6f  R %.6f" % [dcl / N, dcr / N])
	var clicks: Array = []
	var win := 480
	var tonal := []
	for ch in 2:
		var t := PackedFloat32Array()
		t.resize(N)
		var mu: PackedFloat32Array = muL if ch == 0 else muR
		var bb: PackedFloat32Array = bsL if ch == 0 else bsR
		var ss: PackedFloat32Array = sfL if ch == 0 else sfR
		for i in N:
			t[i] = (mu[i] + bb[i]) * duck[i] + ss[i]
		tonal.append(t)
	for ch in 2:
		var x: PackedFloat32Array = tonal[ch]
		# a click is an isolated spike in the curvature: far above the 10 ms before AND after it
		# (a cymbal or noise onset stays rough afterwards, so it is not counted)
		var d2a := PackedFloat32Array()
		d2a.resize(N)
		for i in range(2, N):
			d2a[i] = absf(x[i] - 2.0 * x[i - 1] + x[i - 2])
		var pre := PackedFloat32Array()
		pre.resize(N)
		var avg := 0.0
		for i in N:
			pre[i] = avg
			avg += (d2a[i] - avg) / win
		avg = 0.0
		for i in range(N - 1, -1, -1):
			var d2 := d2a[i]
			if d2 > 0.05 and d2 > pre[i] * 12.0 and d2 > avg * 12.0 and clicks.size() < 30:
				clicks.append("%s %.3f s = beat %.2f (%.3f)" % ["L" if ch == 0 else "R", float(i) / SR, float(i) / SR / BEAT, d2])
			avg += (d2 - avg) / win
	lines.append("click candidates (pads + bass + game sfx): %d %s" % [clicks.size(), str(clicks.slice(0, 12))])
	var pk_all := 0.0
	var clip := 0
	for i in N:
		var p := maxf(absf(L[i]), absf(R[i]))
		pk_all = maxf(pk_all, p)
		if p >= 0.999:
			clip += 1
	lines.append("overall peak %.2f dBFS, clipped samples %d" % [linear_to_db(pk_all), clip])
	var txt := "\n".join(lines)
	print(txt)
	var f := FileAccess.open(OUT_DIR + "music_report.txt", FileAccess.WRITE)
	f.store_string(txt + "\n")
	f.close()
