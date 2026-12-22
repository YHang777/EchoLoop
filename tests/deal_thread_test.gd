extends SceneTree
## Threaded / pre-dealt jobs (scripts/predeal.gd) are the jobs a synchronous deal gives, and the
## main thread never stalls while the solver proves them.
##   godot --headless --path . -s res://tests/deal_thread_test.gd -- --no-save
## 1. every case dealt synchronously (LevelGen.deal on this thread);
## 2. caches cleared, all cases proved at once on worker threads (Predeal.start / poll), while
##    this thread keeps ticking frames: the full seeds must match, no frame gap over 50 ms.

const CASES := [
	[0, 1, 4242, 0], [0, 2, 777, Modes.M_TIGHT | Modes.M_GLASS], [1, 2, 31899, 0],
	[1, 3, 1031, Modes.M_PATROLS], [2, 2, 16496, Modes.M_GREEDY], [3, 2, 1093, 0],
]
var failures := 0


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var want: Array = []
	for c in CASES:
		LevelGen._cache.clear()
		want.append(LevelGen.deal(c[0], c[1], c[2], true, 8, c[3]))
	LevelGen._cache.clear()
	var pd := Predeal.new()
	for c in CASES:
		pd.start(c[0], c[1], c[2], c[3], false)
	var got := {}
	var worst := 0
	var frames := 0
	var last := Time.get_ticks_usec()
	var t0 := last
	while got.size() < CASES.size():
		await process_frame
		var now := Time.get_ticks_usec()
		if frames > 1:
			worst = maxi(worst, now - last)
		last = now
		frames += 1
		for tk in pd.poll():
			got["%d:%d:%d:%d" % [tk["t"], tk["crew"], tk["sd"], tk["mods"]]] = tk["full"]
		if now - t0 > 120_000_000:
			break
	for i in CASES.size():
		var c: Array = CASES[i]
		var k := "%d:%d:%d:%d" % c
		var ok: bool = got.has(k) and int(got[k]) == int(want[i])
		print("%s  tier %d crew %d seed %d mods %d: sync %d threaded %s" % ["ok  " if ok else "FAIL", c[0], c[1], c[2], c[3], want[i], got.get(k, "-")])
		if not ok:
			failures += 1
	print("main thread: %d frames over %.1f s while proving, worst gap %.1f ms" % [frames, (last - t0) / 1e6, worst / 1000.0])
	if worst > 50_000:
		print("FAIL  main thread stalled over 50 ms")
		failures += 1
	print("deal_thread_test: %d failures" % failures)
	quit(1 if failures > 0 else 0)
