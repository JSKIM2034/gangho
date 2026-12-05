extends Control
# 돌파 연출: 기운이 모였다가 터진다. t가 0→1로 변한다. 경지(tier)가 높을수록 크고 화려하다.
# ok=false면 모였던 기운이 흩어지고 금이 간다.

var tier := 1
var ok := true
var col := Color("#c08a2e")
var t := 0.0:
	set(v):
		t = v
		queue_redraw()

const BURST := 0.45
var parts := []
var petals := []
var cracks := []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng = RandomNumberGenerator.new()
	rng.seed = 7 + tier
	var n = [0, 14, 18, 26, 34, 44, 56, 70][clampi(tier, 0, 7)]
	for i in n:
		parts.append({"a": rng.randf() * TAU, "r": rng.randf_range(0.75, 1.25), "s": rng.randf_range(0.6, 1.4), "d": rng.randf_range(0.0, 0.25)})
	var np = 0 if tier < 3 else [0, 0, 0, 18, 24, 32, 40, 60][clampi(tier, 0, 7)]
	for i in np:
		petals.append({"a": rng.randf() * TAU, "v": rng.randf_range(0.5, 1.2), "rot": rng.randf() * TAU, "spin": rng.randf_range(-6.0, 6.0), "s": rng.randf_range(0.7, 1.3)})
	for i in 5:
		var pts = [Vector2.ZERO]
		var ang = rng.randf() * TAU
		var p = Vector2.ZERO
		for j in 6:
			ang += rng.randf_range(-0.6, 0.6)
			p += Vector2(cos(ang), sin(ang)) * rng.randf_range(0.05, 0.09)
			pts.append(p)
		cracks.append(pts)

func _draw() -> void:
	var c = size / 2.0
	var R := minf(size.x, size.y) * 0.5
	var big = tier >= 3
	var gather = clampf(t / BURST, 0.0, 1.0)
	var after = clampf((t - BURST) / (1.0 - BURST), 0.0, 1.0)
	var pcol = Color("#2a2420") if tier <= 4 else col.lightened(0.2)
	if tier >= 7:
		pcol = Color(1, 0.97, 0.88)
	# 1) 기운이 모인다
	if t < BURST + 0.05:
		for p in parts:
			var k = clampf((gather - p.d) / (1.0 - p.d), 0.0, 1.0)
			var e = k * k
			var rr: float = R * 1.1 * p.r * (1.0 - e)
			var ang: float = p.a + e * 2.2
			var pos = c + Vector2(cos(ang), sin(ang)) * rr
			var rad: float = R * 0.018 * p.s * (1.0 + (1.0 - e) * 1.5)
			draw_circle(pos, rad, Color(pcol, 0.25 + 0.6 * k))
			# 꼬리
			var tail = c + Vector2(cos(ang - 0.25), sin(ang - 0.25)) * (rr + R * 0.08)
			draw_line(tail, pos, Color(pcol, 0.25 * k), maxf(1.0, rad * 0.8), true)
		# 가운데 맺히는 기운
		draw_circle(c, R * 0.06 * gather * (1.5 if big else 1.0), Color(col, 0.35 * gather))
	if after <= 0.0:
		return
	if not ok:
		_draw_fail(c, R, after)
		return
	# 2) 터진다: 고리
	var rings = 1 if tier <= 2 else (2 if tier <= 4 else 3)
	for i in rings:
		var k = clampf(after * 1.6 - i * 0.18, 0.0, 1.0)
		if k <= 0.0:
			continue
		var rad = R * (0.15 + k * (0.9 + 0.25 * i))
		var w = R * 0.05 * (1.0 - k) + 1.0
		draw_arc(c, rad, 0, TAU, 96, Color(col if i == 0 else Color(1, 0.95, 0.8), 0.8 * (1.0 - k)), w, true)
	# 3) 금빛 원광 (화경 이상)
	if tier >= 5:
		var k2 = clampf(after * 1.2, 0.0, 1.0)
		var nray = 16 if tier == 5 else (24 if tier == 6 else 36)
		for i in nray:
			var ang = TAU * i / nray + after * 0.4
			var l0 = R * 0.22
			var l1 = R * (0.4 + 0.55 * k2) * (1.0 if i % 2 == 0 else 0.75)
			draw_line(c + Vector2(cos(ang), sin(ang)) * l0, c + Vector2(cos(ang), sin(ang)) * l1, Color(Color("#e8c46a"), 0.45 * (1.0 - after * 0.7)), R * 0.012 + 1.0, true)
		draw_circle(c, R * 0.3 * k2, Color(Color("#f3dc9a"), 0.18 * (1.0 - after)))
	# 4) 터져 나가는 기운 알갱이
	for p in parts:
		var k3 = clampf(after * 1.3, 0.0, 1.0)
		var e3 = 1.0 - pow(1.0 - k3, 3.0)
		var pos = c + Vector2(cos(p.a), sin(p.a)) * R * (0.1 + e3 * 0.95 * p.r)
		draw_circle(pos, R * 0.012 * p.s * (1.0 - k3 * 0.6), Color(col.lightened(0.3), 0.8 * (1.0 - k3)))
	# 5) 매화잎 (절정 이상)
	for p in petals:
		var k4 = clampf(after * 1.1, 0.0, 1.0)
		var dist: float = R * (0.2 + k4 * 1.1 * p.v)
		var pos = c + Vector2(cos(p.a), sin(p.a)) * dist + Vector2(0, k4 * k4 * R * 0.35)
		var a = 1.0 - clampf((k4 - 0.6) / 0.4, 0.0, 1.0)
		_petal(pos, R * 0.03 * p.s, p.rot + p.spin * after, a)

func _petal(pos: Vector2, s: float, rot: float, a: float) -> void:
	var pts = PackedVector2Array()
	for i in 10:
		var ang = TAU * i / 10.0
		var r = s * (1.0 if i % 2 == 0 else 0.55)
		pts.append(pos + Vector2(cos(ang + rot) * r, sin(ang + rot) * r * 0.7))
	draw_colored_polygon(pts, Color(Color("#d9536a"), 0.85 * a))
	draw_circle(pos, s * 0.25, Color(Color("#f6d27a"), 0.9 * a))

func _draw_fail(c: Vector2, R: float, after: float) -> void:
	# 흩어지는 기운
	for p in parts:
		var k = clampf(after * 1.5, 0.0, 1.0)
		var ang: float = p.a * 1.7 + 0.8
		var pos = c + Vector2(cos(ang), sin(ang)) * R * (0.05 + k * 0.6 * p.r) + Vector2(0, k * k * R * 0.3)
		draw_circle(pos, R * 0.014 * p.s, Color(Color("#2a2420"), 0.7 * (1.0 - k)))
	# 붉은 먹 번짐
	var k2 = clampf(after * 1.2, 0.0, 1.0)
	draw_circle(c, R * 0.5 * k2, Color(Color("#a3352a"), 0.18 * (1.0 - after * 0.5)))
	draw_circle(c + Vector2(R * 0.12, R * 0.08), R * 0.3 * k2, Color(Color("#7a1f18"), 0.15))
	# 금이 간다
	var k3 = clampf(after * 2.0, 0.0, 1.0)
	for pts in cracks:
		var n = int(round(k3 * (pts.size() - 1)))
		for i in n:
			draw_line(c + pts[i] * R * 3.0, c + pts[i + 1] * R * 3.0, Color(Color("#1a1412"), 0.85), maxf(1.5, R * 0.008), true)
