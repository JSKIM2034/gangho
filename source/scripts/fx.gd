extends Control
# 한 달 보내기의 행동 연출 (제자 얼굴 위). t 가 0→1 로 변하는 동안 그림 입자를 뿌린다.
# 그림은 art/fx (tools/make_fx_tex.py 로 코드로 만든 것). 2026-12-09 사용자 요청: 비무 이펙트처럼 입자로.
# 층: 이 노드(먹·색 입자, 보통 혼합) → 빛 층(더하기 혼합).

var kind := "sword"
var t := 0.0:
	set(v):
		_step(t, v)
		t = v

const RED := Color("#c0392b")
const INK := Color("#2a2420")
const GOLD := Color("#e2a83a")
const PLUM := Color("#7a3a62")
const JADE := Color("#4fa36a")
const SKY := Color("#5c95d6")

const TEX := {
	"glow": preload("res://art/fx/glow.png"), "streak": preload("res://art/fx/streak.png"),
	"ink": preload("res://art/fx/ink.png"), "petal": preload("res://art/fx/petal.png"),
	"flare": preload("res://art/fx/flare.png"), "smoke": preload("res://art/fx/smoke.png"),
	"ring": preload("res://art/fx/ring.png"), "ray": preload("res://art/fx/ray.png"),
	"sword": preload("res://art/fx/sword.png"), "splat": preload("res://art/fx/splat.png"),
}

class Layer extends Control:
	var fn: Callable
	func _draw() -> void:
		if fn.is_valid():
			fn.call(self)

var parts := []
var light: Layer
var spin := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	light = Layer.new()
	light.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	light.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m = CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	light.material = m
	light.fn = _draw_light
	add_child(light)

func _R() -> float:
	return minf(size.x, size.y) * 0.42

func _C() -> Vector2:
	return size / 2.0

func _process(delta: float) -> void:
	spin += delta
	for q in parts:
		q.t += delta
		q.v += q.acc * delta
		q.v *= maxf(0.0, 1.0 - q.drag * delta)
		q.p += q.v * delta
		q.rot += q.rv * delta
		q.s = maxf(0.0, q.s + q.sv * delta)
		if q.face:
			q.rot = q.v.angle()
	parts = parts.filter(func(q): return q.t < q.life)
	queue_redraw()
	light.queue_redraw()

func spawn(tex: String, p: Vector2, size_px: float, col: Color, life: float, o := {}) -> void:
	var tx: Texture2D = TEX[tex]
	parts.append({"tex": tx, "p": p, "v": o.get("v", Vector2.ZERO), "acc": o.get("acc", Vector2.ZERO), "drag": o.get("drag", 0.0),
		"rot": o.get("rot", 0.0), "rv": o.get("rv", 0.0), "s": size_px / tx.get_size().x, "sv": o.get("grow", 0.0) / tx.get_size().x,
		"sx": o.get("sx", 1.0), "col": col, "t": 0.0, "life": life, "add": o.get("add", false),
		"fin": o.get("fin", 0.1), "fout": o.get("fout", 0.55), "reveal": o.get("reveal", 0.0), "face": o.get("face", false)})

func _draw() -> void:
	_extra(self)
	for q in parts:
		if not q.add:
			_draw_part(self, q)
	draw_set_transform(Vector2.ZERO)

func _draw_light(layer: CanvasItem) -> void:
	for q in parts:
		if q.add:
			_draw_part(layer, q)
	layer.draw_set_transform(Vector2.ZERO)

func _draw_part(layer: CanvasItem, q: Dictionary) -> void:
	var u = q.t / q.life
	var a = clampf(u / maxf(0.001, q.fin), 0.0, 1.0) * (1.0 - clampf((u - q.fout) / maxf(0.001, 1.0 - q.fout), 0.0, 1.0))
	if a <= 0.0 or q.s <= 0.0:
		return
	var tx: Texture2D = q.tex
	var ts = tx.get_size()
	var col: Color = q.col
	col.a *= a
	layer.draw_set_transform(q.p, q.rot, Vector2(q.s * q.sx, q.s))
	if q.reveal > 0.0:
		var r = 1.0 - pow(1.0 - clampf(u / q.reveal, 0.0, 1.0), 3.0)
		layer.draw_texture_rect_region(tx, Rect2(-ts / 2.0, Vector2(ts.x * r, ts.y)), Rect2(Vector2.ZERO, Vector2(ts.x * r, ts.y)), col)
	else:
		layer.draw_texture(tx, -ts / 2.0, col)

func _x(t0: float, t1: float, at: float) -> bool:
	return t0 <= at and t1 > at

func _every(t0: float, t1: float, n: float, until := 1.0) -> int:
	# t0~t1 사이에 1/n 간격 눈금을 몇 번 지났는지
	if t1 > until:
		t1 = until
	return maxi(0, int(t1 * n) - int(t0 * n))

# ---------------------------------------------------------------- 행동마다
func _step(t0: float, t1: float) -> void:
	if not is_inside_tree() or t1 <= t0:
		return
	var c = _C()
	var r = _R()
	match kind:
		"sword":
			# 세 번의 검광이 먹 붓질과 함께 그어지고, 매화 꽃잎이 흩날린다
			for i in 3:
				var at = 0.04 + i * 0.2
				var ang = [-0.45, 0.4, -0.1][i]
				var p = c + Vector2(0, (i - 1) * r * 0.35)
				if _x(t0, t1, at):
					spawn("ink", p, r * 2.3, Color(1, 1, 1, 0.7), 0.8, {"rot": ang, "reveal": 0.18, "fout": 0.5})
					spawn("streak", p, r * 2.2, RED.lightened(0.2), 0.45, {"rot": ang, "reveal": 0.22, "add": true, "fout": 0.4})
					spawn("streak", p, r * 2.0, Color(1, 1, 0.95), 0.32, {"rot": ang, "reveal": 0.25, "add": true, "fout": 0.3})
				if _x(t0, t1, at + 0.07):
					spawn("flare", p + Vector2(r * 0.3, 0), r * 0.9, Color(1, 0.95, 0.85), 0.3, {"add": true, "rot": randf() * TAU, "fout": 0.2})
					for k in 7:
						var a = randf() * TAU
						spawn("glow", p + Vector2(r * 0.3, 0), r * 0.08, Color(1, 0.6, 0.4), 0.4, {"add": true, "v": Vector2(cos(a), sin(a)) * r * 3.0, "drag": 5.0, "sx": 4.0, "face": true})
			if _x(t0, t1, 0.6):
				for k in 14:
					var a = randf() * TAU
					spawn("petal", c, r * randf_range(0.14, 0.22), Color(1, 1, 1), randf_range(0.9, 1.3),
						{"v": Vector2(cos(a), sin(a)) * r * randf_range(0.8, 2.0), "acc": Vector2(0, r * 0.8), "drag": 2.0, "rot": randf() * TAU, "rv": randf_range(-5, 5)})
		"qi":
			# 금빛 기운이 소용돌이치며 단전으로 모이고, 마지막에 빛이 터진다
			for k in _every(t0, t1, 40, 0.7):
				var a = randf() * TAU
				var p = c + Vector2(cos(a), sin(a)) * r * randf_range(0.9, 1.15)
				var tang = Vector2(-sin(a), cos(a))
				spawn("smoke", p, r * randf_range(0.5, 0.75), Color(GOLD, 0.55), 0.7, {"v": (c - p) * 1.5 + tang * r * 1.6, "drag": 1.0, "grow": -r * 0.5, "rot": randf() * TAU, "rv": 3.0, "fin": 0.25})
				spawn("glow", p, r * 0.1, Color(1, 0.85, 0.5), 0.6, {"add": true, "v": (c - p) * 1.6 + tang * r * 1.6, "drag": 1.0})
			if _x(t0, t1, 0.0001) or _x(t0, t1, 0.05):
				spawn("glow", c, r * 0.6, Color(GOLD, 0.4), 1.4, {"add": true, "grow": r * 0.4, "fin": 0.3})
			if _x(t0, t1, 0.72):
				spawn("flare", c, r * 1.6, Color(1, 0.92, 0.7), 0.5, {"add": true, "rv": 2.0, "fout": 0.3})
				spawn("ring", c, r * 0.3, Color(GOLD, 0.9), 0.5, {"grow": r * 3.5, "fout": 0.2})
		"quest":
			# 먹으로 그은 산등성이를 따라 빛 하나가 내려가고, 흙먼지가 일어난다
			if _x(t0, t1, 0.0001) or _x(t0, t1, 0.02):
				spawn("ink", c + Vector2(-r * 0.4, -r * 0.05), r * 1.4, Color(1, 1, 1, 0.55), 1.6, {"rot": -0.9, "reveal": 0.12, "fout": 0.8})
				spawn("ink", c + Vector2(r * 0.35, -r * 0.05), r * 1.6, Color(1, 1, 1, 0.55), 1.6, {"rot": 0.75, "reveal": 0.15, "fout": 0.8})
			var m2 = c + Vector2(-r * 0.15, -r * 0.6)
			var m3 = c + Vector2(r * 0.95, r * 0.6)
			for k in _every(t0, t1, 30, 0.9):
				var q = clampf(t1 / 0.9, 0.0, 1.0)
				var pos = m2.lerp(m3, q)
				spawn("smoke", pos + Vector2(0, r * 0.08), r * randf_range(0.25, 0.4), Color(0.55, 0.45, 0.35, 0.45), 0.8, {"v": Vector2(-r * 0.5, -r * 0.3), "grow": r * 0.4, "rot": randf() * TAU})
				spawn("glow", pos, r * 0.45, Color(RED.lightened(0.3), 0.7), 0.25, {"add": true})
				spawn("glow", pos, r * 0.16, Color(1, 0.9, 0.8), 0.2, {"add": true})
		"rest":
			# 따뜻한 빛 속에서 찻김이 천천히 피어오르고 잎이 떨어진다
			if _x(t0, t1, 0.0001) or _x(t0, t1, 0.02):
				spawn("glow", c + Vector2(0, r * 0.3), r * 1.8, Color(1, 0.75, 0.45, 0.22), 1.6, {"add": true, "fin": 0.3, "fout": 0.7})
				spawn("splat", c + Vector2(0, r * 0.45), r * 0.6, Color(1, 1, 1, 0.35), 1.6, {"fout": 0.8})
			for k in _every(t0, t1, 18, 0.85):
				var x = c.x + randf_range(-0.25, 0.25) * r
				spawn("smoke", Vector2(x, c.y + r * 0.3), r * randf_range(0.35, 0.5), Color(SKY.lightened(0.5), 0.55), 1.0,
					{"v": Vector2(randf_range(-10, 10), -r * 0.9), "grow": r * 0.5, "rot": randf() * TAU, "rv": randf_range(-1, 1), "fin": 0.3})
			for k in _every(t0, t1, 5, 0.8):
				spawn("petal", c + Vector2(randf_range(-1, 1) * r, -r * 0.9), r * 0.16, Color(1, 0.95, 0.85), 1.4,
					{"v": Vector2(r * 0.2, r * 0.5), "rot": randf() * TAU, "rv": 2.0})
		"teach":
			# 스승의 붉은 기운이 금빛 줄기를 타고 제자에게 건너간다
			var a = c + Vector2(-r * 0.6, 0)
			var b = c + Vector2(r * 0.6, r * 0.1)
			var mid = (a + b) / 2.0 + Vector2(0, -r * 0.8)
			if _x(t0, t1, 0.0001) or _x(t0, t1, 0.02):
				spawn("glow", a, r * 0.9, Color(RED, 0.7), 1.5, {"add": true, "fin": 0.2, "fout": 0.6})
			for k in _every(t0, t1, 40, 0.75):
				for j in 2:
					var q = clampf(t1 / 0.75 - j * 0.1, 0.0, 1.0)
					var p = a.lerp(mid, q).lerp(mid.lerp(b, q), q)
					spawn("glow", p, r * 0.2, Color(GOLD.lightened(0.2), 0.9), 0.5, {"add": true, "grow": -r * 0.3})
					spawn("smoke", p, r * 0.3, Color(GOLD, 0.3), 0.6, {"grow": r * 0.2, "rot": randf() * TAU})
			if _x(t0, t1, 0.76):
				spawn("flare", b, r * 1.3, Color(1, 0.92, 0.7), 0.5, {"add": true, "rv": 2.0})
				spawn("ring", b, r * 0.2, Color(GOLD, 0.9), 0.5, {"grow": r * 2.5})
		"seclude":
			# 석문이 닫히고, 안쪽에서 보랏빛 기운이 새어 나오다가 금빛 인장이 찍힌다
			for k in _every(t0, t1, 24, 0.65):
				var side = -1.0 if randf() < 0.5 else 1.0
				spawn("smoke", c + Vector2(side * r * 0.1, randf_range(-0.6, 0.6) * r), r * 0.45, Color(PLUM.lightened(0.2), 0.5), 0.8,
					{"v": Vector2(side * r * 0.8, -r * 0.2), "grow": r * 0.4, "rot": randf() * TAU})
			if _x(t0, t1, 0.72):
				spawn("flare", c, r * 1.4, Color(1, 0.9, 0.6), 0.6, {"add": true, "rv": 1.5})
				spawn("glow", c, r * 0.9, Color(GOLD, 0.8), 0.8, {"add": true})
				spawn("ring", c, r * 0.2, Color(GOLD, 0.9), 0.5, {"grow": r * 2.0})
		"injured":
			# 약초의 푸른 기운이 감싸며 상처를 아물게 한다
			if _x(t0, t1, 0.0001) or _x(t0, t1, 0.02):
				spawn("glow", c, r * 1.6, Color(JADE, 0.3), 1.5, {"add": true, "fin": 0.3, "fout": 0.7})
			for k in _every(t0, t1, 36, 0.8):
				var a = randf() * TAU
				var p = c + Vector2(cos(a) * r * 0.8, r * randf_range(0.2, 0.8))
				spawn("glow", p, r * randf_range(0.1, 0.16), Color(0.4, 0.9, 0.5, 0.8), 0.8, {"add": true, "v": Vector2(sin(a) * r * 0.4, -r * 1.2), "grow": -r * 0.1})
				if k % 2 == 0:
					spawn("petal", p, r * 0.14, Color(0.7, 1.0, 0.75), 0.9, {"v": Vector2(0, -r * 0.8), "rot": randf() * TAU, "rv": 3.0})
			if _x(t0, t1, 0.75):
				spawn("flare", c, r * 1.2, Color(0.8, 1.0, 0.85), 0.5, {"add": true})
		"skip":
			# 졸음: 푸른 비눗방울 같은 기운이 둥실 떠오른다
			for k in _every(t0, t1, 10, 0.8):
				var p = c + Vector2(randf_range(-0.4, 0.4) * r, r * 0.4)
				spawn("ring", p, r * randf_range(0.18, 0.3), Color(SKY.lightened(0.3), 0.8), 1.2, {"v": Vector2(randf_range(-10, 10), -r * 0.7), "grow": r * 0.1})
				spawn("glow", p, r * 0.25, Color(SKY, 0.5), 1.2, {"add": true, "v": Vector2(0, -r * 0.7)})

# 입자로 표현하기 어려운 모양(석문, 졸음의 Z)
func _extra(ci: CanvasItem) -> void:
	var c = _C()
	var r = _R()
	match kind:
		"seclude":
			var w = r * 0.9
			var h = r * 1.6
			var top = c + Vector2(-w, -h / 2.0)
			var close = 1.0 - pow(1.0 - clampf(t * 1.5, 0.0, 1.0), 3.0)
			var ink: Texture2D = TEX.ink
			for side in [0, 1]:
				var rr = Rect2(top, Vector2(w * close, h)) if side == 0 else Rect2(c + Vector2(w - w * close, -h / 2.0), Vector2(w * close, h))
				ci.draw_rect(rr, Color(0.3, 0.2, 0.25, 0.85))
				ci.draw_texture_rect(ink, rr, false, Color(1, 1, 1, 0.5))
				ci.draw_rect(rr, Color(0.1, 0.06, 0.08, 0.9), false, maxf(1.5, r * 0.03))
		"skip":
			for i in 3:
				var q = clampf(t * 1.3 - i * 0.25, 0.0, 1.0)
				if q <= 0.0:
					continue
				var p = c + Vector2(r * (-0.3 + i * 0.3), r * (0.4 - q * 0.9 - i * 0.15))
				var z = r * (0.12 + i * 0.05)
				var pts = PackedVector2Array([p + Vector2(-z, -z), p + Vector2(z, -z), p + Vector2(-z, z), p + Vector2(z, z)])
				ci.draw_polyline(pts, Color(1, 1, 1, 0.8 * (1.0 - q * 0.6)), maxf(4.0, r * 0.09), true)
				ci.draw_polyline(pts, Color(SKY, 1.0 - q * 0.6), maxf(2.0, r * 0.05), true)
