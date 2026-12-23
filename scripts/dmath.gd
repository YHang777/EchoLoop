class_name DMath
## Deterministic maths for the lockstep sim (docs/WEB_ONLINE.md "Cross-play").
## The engine's sin / cos / atan2 (and Vector2.from_angle / angle / rotated, which use them) come
## from the platform's C library, and those differ in the last bit between Windows (MSVC CRT),
## the browser (Emscripten musl) and glibc / Apple libm. Lockstep peers must agree bit for bit,
## so everything the sim does with angles goes through here: only +, -, *, /, sqrt and floor,
## which IEEE 754 makes exact (correctly rounded) on every platform, evaluated one step at a time
## by GDScript (no fused multiply-add). Accuracy: about 1e-15 (tests/dmath_lint_test.gd).
## Presentation code (drawing, 3D, UI) keeps the engine functions.

# Cody-Waite split of pi/2 (fdlibm's): _P1 and _P2 have 33 significant bits, so k * _P1 and
# k * _P2 are exact for |k| < 2^20 (angles up to ~1.6 million radians).
# Written as integer / 2^k so they are exact whatever the number parser does (bit patterns
# 0x3FF921FB54400000, 0x3DD0B4611A600000, 0x3BA3198A2E037073; checked by the test).
const _2_32 := 4294967296.0
const _P1 := 1686629713 / 1073741824.0
const _P2 := 2242054355 / _2_32 / 8589934592.0
const _P3 := 5376105825661043 / _2_32 / _2_32 / _2_32 / 33554432.0
const _INV_PIO2 := 2.0 / PI
const _BIG := 1.0e9

# Taylor coefficients on |r| <= pi/4 (truncation error < 1e-16)
const _S1 := -1.0 / 6.0
const _S2 := 1.0 / 120.0
const _S3 := -1.0 / 5040.0
const _S4 := 1.0 / 362880.0
const _S5 := -1.0 / 39916800.0
const _S6 := 1.0 / 6227020800.0
const _S7 := -1.0 / 1307674368000.0
const _C1 := -0.5
const _C2 := 1.0 / 24.0
const _C3 := -1.0 / 720.0
const _C4 := 1.0 / 40320.0
const _C5 := -1.0 / 3628800.0
const _C6 := 1.0 / 479001600.0
const _C7 := -1.0 / 87178291200.0
const _C8 := 1.0 / 20922789888000.0

# atan series on |u| <= tan(pi/16) (truncation error < 1e-15)
const _A1 := -1.0 / 3.0
const _A2 := 1.0 / 5.0
const _A3 := -1.0 / 7.0
const _A4 := 1.0 / 9.0
const _A5 := -1.0 / 11.0
const _A6 := 1.0 / 13.0
const _A7 := -1.0 / 15.0
const _A8 := 1.0 / 17.0
const _A9 := -1.0 / 19.0
const _A10 := 1.0 / 21.0
const _TAN_PI8 := 0.4142135623730950     # ~tan(pi/8): only picks a branch (any fixed value works)
const _PIO4 := PI / 4.0
const _PIO2 := PI / 2.0


static func _reduce_safe(x: float) -> float:
	if is_nan(x) or is_inf(x):
		return 0.0
	return fmod(x, TAU)      # fmod is exact (no rounding) in every C library


static func sin(x: float) -> float:
	if not (absf(x) <= _BIG):
		x = _reduce_safe(x)
	var k := floorf(x * _INV_PIO2 + 0.5)
	var r := ((x - k * _P1) - k * _P2) - k * _P3
	var z := r * r
	var q := int(k) & 3
	var v: float
	if q & 1 == 0:
		v = r + r * z * (_S1 + z * (_S2 + z * (_S3 + z * (_S4 + z * (_S5 + z * (_S6 + z * _S7))))))
	else:
		v = 1.0 + z * (_C1 + z * (_C2 + z * (_C3 + z * (_C4 + z * (_C5 + z * (_C6 + z * (_C7 + z * _C8)))))))
	return -v if q >= 2 else v


static func cos(x: float) -> float:
	if not (absf(x) <= _BIG):
		x = _reduce_safe(x)
	var k := floorf(x * _INV_PIO2 + 0.5)
	var r := ((x - k * _P1) - k * _P2) - k * _P3
	var z := r * r
	var q := (int(k) + 1) & 3       # cos(x) = sin(x + pi/2)
	var v: float
	if q & 1 == 0:
		v = r + r * z * (_S1 + z * (_S2 + z * (_S3 + z * (_S4 + z * (_S5 + z * (_S6 + z * _S7))))))
	else:
		v = 1.0 + z * (_C1 + z * (_C2 + z * (_C3 + z * (_C4 + z * (_C5 + z * (_C6 + z * (_C7 + z * _C8)))))))
	return -v if q >= 2 else v


## Vector2(cos(a), sin(a)) with one range reduction (replaces Vector2.from_angle).
static func from_angle(a: float) -> Vector2:
	if not (absf(a) <= _BIG):
		a = _reduce_safe(a)
	var k := floorf(a * _INV_PIO2 + 0.5)
	var r := ((a - k * _P1) - k * _P2) - k * _P3
	var z := r * r
	var s := r + r * z * (_S1 + z * (_S2 + z * (_S3 + z * (_S4 + z * (_S5 + z * (_S6 + z * _S7))))))
	var c := 1.0 + z * (_C1 + z * (_C2 + z * (_C3 + z * (_C4 + z * (_C5 + z * (_C6 + z * (_C7 + z * _C8)))))))
	match int(k) & 3:
		0:
			return Vector2(c, s)
		1:
			return Vector2(-s, c)
		2:
			return Vector2(-c, -s)
	return Vector2(s, -c)


static func atan2(y: float, x: float) -> float:
	var ax := absf(x)
	var ay := absf(y)
	if ax == 0.0 and ay == 0.0:
		return 0.0
	if is_nan(ax) or is_nan(ay):
		return 0.0
	var swap := ay > ax
	var t := ax / ay if swap else ay / ax          # [0, 1] (inf / inf -> nan, handled below)
	if is_nan(t):
		t = 1.0
	var base := 0.0
	if t > _TAN_PI8:
		t = (t - 1.0) / (t + 1.0)                  # atan(t) = pi/4 + atan((t - 1) / (t + 1))
		base = _PIO4
	var u := t / (1.0 + sqrt(1.0 + t * t))         # half angle: |u| <= tan(pi/16)
	var z := u * u
	var a := base + 2.0 * (u + u * z * (_A1 + z * (_A2 + z * (_A3 + z * (_A4 + z * (_A5 + z * (_A6
		+ z * (_A7 + z * (_A8 + z * (_A9 + z * _A10))))))))))
	if swap:
		a = _PIO2 - a
	if x < 0.0:
		a = PI - a
	return -a if y < 0.0 else a


static func atan(x: float) -> float:
	return DMath.atan2(x, 1.0)


## Vector2.angle() (atan2(y, x)).
static func angle(v: Vector2) -> float:
	return DMath.atan2(v.y, v.x)


## Vector2.rotated(a).
static func rotated(v: Vector2, a: float) -> Vector2:
	var u := DMath.from_angle(a)
	return Vector2(v.x * u.x - v.y * u.y, v.x * u.y + v.y * u.x)


## The shortest signed turn from angle a to angle b, in [-PI, PI) (angle_difference()).
static func angle_difference(a: float, b: float) -> float:
	var d := b - a
	if not (absf(d) <= _BIG):
		d = _reduce_safe(d)
	return d - TAU * floorf((d + PI) / TAU)


## A digest of DMath's outputs over fixed inputs (their exact bits): the same number on every
## platform (tests/dmath_lint_test.gd; the cross-play check prints it on desktop and in the browser).
static func digest() -> int:
	var v := PackedFloat64Array()
	for i in 4000:
		var x := (i - 2000) * 0.0137 + i * 1.0e-7
		v.append(DMath.sin(x))
		v.append(DMath.cos(x))
		var u := DMath.from_angle(x)
		v.append(u.x)
		v.append(u.y)
		v.append(DMath.atan2(float((i * 7919) % 2001 - 1000) * 0.0031, float((i * 104729) % 1999 - 999) * 0.0017))
		v.append(DMath.angle_difference(x, x * 0.7 + 1.0))
	v.append(DMath.cos(TAU * 780.0 / 300.0))
	v.append(DMath.sin(1.0e7))
	v.append(DMath.atan2(1.0, 0.0))
	v.append(DMath.atan2(-0.0, -1.0))
	return hash(v.to_byte_array())
