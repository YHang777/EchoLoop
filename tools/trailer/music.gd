extends SceneTree
## The trailer's sound: the score (an original caper in D minor at 112.5 BPM, played on recorded
## CC0 instruments and written note by note against the cue sheet; tools/audio/trailer_score.py
## renders it to build/trailer/work/score_music.f32) with the game's own sounds laid on top
## at the cue sheet's beats: the intro film's cues, lockpick clicks, keypad, alarm, footsteps...
## No third-party audio beyond the CC0 samples (docs/ASSETS.md). Output: a stereo 48 kHz 16-bit
## WAV, the beat / cut grid (CSV), the .srt of the on-screen text, and a numeric report (peak /
## RMS per section, spectrum, clicks). Needs ffmpeg on PATH (it decodes the game's .ogg sounds).
## Run (headless is fine), after the score:
##   python tools/audio/trailer_score.py
##   godot --headless --path . --script res://tools/trailer/music.gd -- --no-save
## Writes build/trailer/work/score.wav, beats.csv, cuts.csv, music_report.txt and
## build/trailer/EchoLoop_Trailer.srt

const Sheet := preload("res://tools/trailer/sheet.gd")
const SR := 48000
const BPM := Sheet.BPM
const BEAT := 60.0 / BPM
const OUT_DIR := "res://build/trailer/work/"
const SRT_PATH := "res://build/trailer/EchoLoop_Trailer.srt"
const SCORE := "res://build/trailer/work/score_music.f32"
const GAME_DB := 8.0                # the game's sfx/ files sit at -20 LUFS: lift them to the sheet's levels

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
var _joins: Array = []              # every game sound's first and last sample (the report checks them for steps)
var sfR := PackedFloat32Array()
var rvL := PackedFloat32Array()     # reverb send
var rvR := PackedFloat32Array()
var dlL := PackedFloat32Array()     # delay send
var dlR := PackedFloat32Array()
var duck := PackedFloat32Array()    # sidechain gain (1 = no duck)
var rng := RandomNumberGenerator.new()
var sfx: Sfx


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
	if not _load_score():
		push_error("no score: run python tools/audio/trailer_score.py first")
		quit(1)
		return
	print("score loaded in %d ms" % (Time.get_ticks_msec() - t0))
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


# ------------------------------------------------------------------ the score

func _pan(p: float) -> Vector2:
	var a := (clampf(p, -1.0, 1.0) + 1.0) * PI / 4.0
	return Vector2(cos(a), sin(a))


## The recorded score, rendered by tools/audio/trailer_score.py: 48 kHz stereo float32, exactly
## the film's length. It goes on the "pads" bus (nothing ducks it any more).
func _load_score() -> bool:
	if not FileAccess.file_exists(SCORE):
		return false
	var f := FileAccess.get_file_as_bytes(SCORE).to_float32_array()
	for i in mini(N, f.size() / 2):
		muL[i] = f[i * 2]
		muR[i] = f[i * 2 + 1]
	return true


# ------------------------------------------------------------------ the game's sound effects

## The game's .ogg for a sound name (an Sfx.EVENTS entry, or a file of that name), or "".
func _file_for(name: String) -> String:
	var cands: Array = [name]
	if Sfx.EVENTS.has(name):
		cands.push_front(String(Sfx.EVENTS[name][0]))
	if name == "step":
		cands.push_front("step_wood")
	for f in cands:
		var base: String = "res://assets/audio/" + (f if "/" in f else "sfx/" + f)
		for p in [base + ".ogg", base + "_1.ogg"]:
			if ResourceLoader.exists(p):
				return p
	return ""


## An .ogg decoded to mono float at SR by ffmpeg (Godot has no Vorbis-to-PCM call).
func _decode(path: String) -> PackedFloat32Array:
	var tmp := ProjectSettings.globalize_path(OUT_DIR + "_decode.f32")
	var args := ["-v", "error", "-y", "-i", ProjectSettings.globalize_path(path), "-f", "f32le", "-ac", "1",
		"-ar", str(SR), tmp]
	var code := OS.execute("ffmpeg", args)
	if code != 0:
		code = OS.execute("C:/Users/User/AppData/Local/Microsoft/WinGet/Links/ffmpeg.exe", args)
	if code != 0 or not FileAccess.file_exists(tmp):
		push_warning("ffmpeg could not decode " + path)
		return PackedFloat32Array()
	var out := FileAccess.get_file_as_bytes(tmp).to_float32_array()
	DirAccess.remove_absolute(tmp)
	return out


func _stream_data(name: String) -> PackedFloat32Array:
	var st: AudioStream = sfx.stream(name)
	var out := PackedFloat32Array()
	if not st is AudioStreamWAV:
		var path: String = st.resource_path if st != null else _file_for(name)
		if path == "":
			push_warning("no sfx " + name)
			return out
		var x := _decode(path)
		var g := db_to_linear(GAME_DB if st == null and "/sfx/" in path else 0.0)
		for i in x.size():
			x[i] *= g
		return _soft_edges(x)
	var s := st as AudioStreamWAV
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
	return _soft_edges(out)


## Soft edges (no clicks) and no DC.
func _soft_edges(out: PackedFloat32Array) -> PackedFloat32Array:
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
	_joins.append([s0, name])
	_joins.append([s0 + n, name])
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


func _mixdown() -> Array:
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
	# the recorded score is mixed and mastered already: only a look-ahead peak limiter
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
	# clicks in the tonal parts (pads + bass, after the sidechain): a click there is a fault (a sample
	# join or an envelope step). The game sounds are left out: a creak is a run of stick-slip
	# pulses and a clunk an impact, and the detector flagged exactly those (beats 49-51, the wheel's
	# creaks) as ~30 "clicks". The game sounds' own joins are checked on their own below.
	var clicks: Array = []
	var win := 480
	var tonal := []
	for ch in 2:
		var t := PackedFloat32Array()
		t.resize(N)
		var mu: PackedFloat32Array = muL if ch == 0 else muR
		var bb: PackedFloat32Array = bsL if ch == 0 else bsR
		for i in N:
			t[i] = (mu[i] + bb[i]) * duck[i]
		tonal.append(t)
	var n_clicks := 0
	for ch in 2:
		var x: PackedFloat32Array = tonal[ch]
		# a click is an isolated spike in the curvature: far above the 10 ms before AND after it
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
			if d2 > 0.05 and d2 > pre[i] * 12.0 and d2 > avg * 12.0:
				n_clicks += 1
				if clicks.size() < 30:
					clicks.append("%s %.3f s = beat %.2f (%.3f)" % ["L" if ch == 0 else "R", float(i) / SR, float(i) / SR / BEAT, d2])
			avg += (d2 - avg) / win
	lines.append("click candidates (pads + bass): %d %s" % [n_clicks, str(clicks.slice(0, 12))])
	# the game sounds' joins: the step from the sample before a sound starts (or ends) to the one
	# after it, against the sound bus's own sample-to-sample motion around it (soft edges: none)
	var steps: Array = []
	for jn in _joins:
		var j: int = jn[0]
		if j < 64 or j >= N - 64:
			continue
		for ch in 2:
			var x: PackedFloat32Array = sfL if ch == 0 else sfR
			var jump := absf(x[j] - x[j - 1]) + absf(x[j + 1] - x[j])
			var loc := 0.0
			for i in range(j - 48, j + 48):
				loc += absf(x[i + 1] - x[i])
			loc /= 96.0
			if jump > 0.02 and jump > loc * 8.0:
				steps.append("%s %s %.3f s = beat %.2f (%.3f)" % [jn[1], "L" if ch == 0 else "R", float(j) / SR, float(j) / SR / BEAT, jump])
	lines.append("game sound joins: %d, with a step: %d %s" % [_joins.size(), steps.size(), str(steps.slice(0, 12))])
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
