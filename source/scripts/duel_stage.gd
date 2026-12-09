extends Control
# 비무 무대: 배경, 양쪽 초상, 체력, 그리고 한 합의 연출을 그린다.
# 이펙트는 art/fx 의 그림(tools/make_fx_tex.py 로 코드로 만든 것)을 입자로 뿌려 그린다.
# 층: 이 노드(배경·인물·먹) → 더하기 층(빛, 가산 혼합) → 글씨 층(무공 이름, 숫자).

var bg: Texture2D
var my_tex: Texture2D
var foe_tex: Texture2D
var my_name := ""
var foe_name := ""
var my_col := Color("#a3352a")
var foe_col := Color("#2a2420")
var hp_a := 100.0
var hp_b := 100.0
var ghost_a := 100.0   # 체력바의 흰 잔상
var ghost_b := 100.0
var f_title: Font
var f_bold: Font
var px := 1.0          # 글씨 배율
var speed := 1.0       # 눌러서 빨리 넘기면 작아진다
var crit_txt := "회심!"
var vs_txt := "對"

var fx := []
var flash_a := 0.0
var flash_b := 0.0
var shake := 0.0
var time := 0.0

const INK := Color("#2a2420")
const PAPER := Color(0.98, 0.94, 0.86)
const GOLD := Color("#e2b85a")
const RED := Color("#b8332a")


const FX_TEX := {
	"glow": preload("res://art/fx/glow.png"), "streak": preload("res://art/fx/streak.png"),
	"ink": preload("res://art/fx/ink.png"), "petal": preload("res://art/fx/petal.png"),
	"flare": preload("res://art/fx/flare.png"), "smoke": preload("res://art/fx/smoke.png"),
	"ring": preload("res://art/fx/ring.png"), "ray": preload("res://art/fx/ray.png"),
	"sun": preload("res://art/fx/sun.png"), "sword": preload("res://art/fx/sword.png"),
	"splat": preload("res://art/fx/splat.png"),
}

class Layer extends Control:
	var fn: Callable
	func _draw() -> void:
		if fn.is_valid():
			fn.call(self)

var parts := []          # 입자: 빛(add) 또는 먹(mix)
var add_layer: Layer
var top_layer: Layer
var ci: CanvasItem       # 지금 그리는 층
var off := Vector2.ZERO  # 화면 흔들림
var hitstop := 0.0       # 맞는 순간 아주 잠깐 멈춤
var tint := Color(0, 0, 0, 0)
var tint_target := Color(0, 0, 0, 0)
var flash := 0.0
var fx_on := true

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	ci = self
	add_layer = Layer.new()
	add_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m = CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	add_layer.material = m
	add_layer.fn = _draw_add
	add_child(add_layer)
	top_layer = Layer.new()
	top_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	top_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_layer.fn = _draw_top
	add_child(top_layer)

func _process(delta: float) -> void:
	time += delta
	var dt = delta / speed
	if hitstop > 0.0:
		hitstop -= delta
		dt *= 0.08
	for e in fx:
		var u0 = clampf(e.t / e.dur, 0.0, 1.0)
		e.t += dt
		var u1 = clampf(e.t / e.dur, 0.0, 1.0)
		if String(e.k).begins_with("art_"):
			call("_emit_" + String(e.k).substr(4), e, u0, u1)
	fx = fx.filter(func(e): return e.t < e.dur)
	for q in parts:
		q.t += dt
		q.v += q.acc * dt
		q.v *= maxf(0.0, 1.0 - q.drag * dt)
		q.p += q.v * dt
		q.rot += q.rv * dt
		q.s = maxf(0.0, q.s + q.sv * dt)
		if q.face:
			q.rot = q.v.angle()
	parts = parts.filter(func(q): return q.t < q.life)
	tint = tint.lerp(tint_target, clampf(dt * 5.0, 0.0, 1.0))
	flash = maxf(0.0, flash - dt * 4.0)
	flash_a = maxf(0.0, flash_a - delta * 3.0)
	flash_b = maxf(0.0, flash_b - delta * 3.0)
	shake = maxf(0.0, shake - delta * 40.0)
	ghost_a = move_toward(ghost_a, hp_a, delta * 45.0)
	ghost_b = move_toward(ghost_b, hp_b, delta * 45.0)
	queue_redraw()
	add_layer.queue_redraw()
	top_layer.queue_redraw()

# ---------------------------------------------------------------- 배치
func _P() -> float:
	return size.y * 0.6

func my_rect() -> Rect2:
	var p = _P()
	return Rect2(Vector2(size.x * 0.07, size.y * 0.08), Vector2(p, p))

func foe_rect() -> Rect2:
	var p = _P()
	return Rect2(Vector2(size.x * 0.93 - p, size.y * 0.08), Vector2(p, p))

# ---------------------------------------------------------------- 그리기
func _draw() -> void:
	ci = self
	off = Vector2(randf_range(-shake, shake), randf_range(-shake, shake))
	draw_set_transform(off)
	if bg:
		var ts = bg.get_size()
		var sc = maxf(size.x / ts.x, size.y / ts.y)
		var src = Rect2((ts - size / sc) / 2.0, size / sc)
		draw_texture_rect_region(bg, Rect2(Vector2(-8, -8), size + Vector2(16, 16)), src, Color(1, 1, 1, 0.95))
	draw_rect(Rect2(Vector2(0, size.y * 0.55), Vector2(size.x, size.y * 0.45)), Color(0.12, 0.08, 0.06, 0.35))
	if tint.a > 0.005:
		draw_rect(Rect2(Vector2(-10, -10), size + Vector2(20, 20)), tint)
	_text(vs_txt, size / 2.0 + Vector2(0, -size.y * 0.08), f_title, int(size.y * 0.22), Color(INK, 0.22), false)
	for e in fx:
		if e.k == "afterimage":
			_fx_afterimage(e, clampf(e.t / e.dur, 0.0, 1.0))
	_fighter(my_rect(), my_tex, my_name, my_col, hp_a, ghost_a, flash_a, true)
	_fighter(foe_rect(), foe_tex, foe_name, foe_col, hp_b, ghost_b, flash_b, false)
	for q in parts:
		if not q.add:
			_draw_part(self, q)
	for e in fx:
		if e.k == "orbit":
			_fx_orbit(self, e, clampf(e.t / e.dur, 0.0, 1.0))
	draw_set_transform(Vector2.ZERO)

func _draw_add(layer: CanvasItem) -> void:
	for q in parts:
		if q.add:
			_draw_part(layer, q)
	if flash > 0.0:
		layer.draw_set_transform(Vector2.ZERO)
		layer.draw_rect(Rect2(Vector2.ZERO, size), Color(1, 0.92, 0.8, flash * 0.6))

func _draw_top(layer: CanvasItem) -> void:
	ci = layer
	layer.draw_set_transform(off)
	for e in fx:
		var u = clampf(e.t / e.dur, 0.0, 1.0)
		match e.k:
			"num", "cutin", "bubble", "seal":
				call("_fx_" + e.k, e, u)
	for e in fx:
		if e.k == "call":
			_fx_call(e, clampf(e.t / e.dur, 0.0, 1.0))
	layer.draw_set_transform(Vector2.ZERO)
	ci = self

func _draw_part(layer: CanvasItem, q: Dictionary) -> void:
	var u = q.t / q.life
	var a = clampf(u / maxf(0.001, q.fin), 0.0, 1.0) * (1.0 - clampf((u - q.fout) / maxf(0.001, 1.0 - q.fout), 0.0, 1.0))
	if a <= 0.0 or q.s <= 0.0:
		return
	var tex: Texture2D = q.tex
	var ts = tex.get_size()
	var col: Color = q.col
	col.a *= a
	layer.draw_set_transform(q.p + off, q.rot, Vector2(q.s * q.sx, q.s))
	if q.reveal > 0.0:
		var r = clampf(u / q.reveal, 0.0, 1.0)
		r = 1.0 - pow(1.0 - r, 3.0)
		layer.draw_texture_rect_region(tex, Rect2(-ts / 2.0, Vector2(ts.x * r, ts.y)), Rect2(Vector2.ZERO, Vector2(ts.x * r, ts.y)), col)
	else:
		layer.draw_texture(tex, -ts / 2.0, col)

func _fighter(r: Rect2, tex: Texture2D, nm: String, col: Color, hp: float, ghost: float, flash: float, left: bool) -> void:
	# 테두리 그림자
	draw_rect(r.grow(4), Color(0, 0, 0, 0.25))
	draw_rect(r.grow(2), col)
	if tex:
		draw_texture_rect(tex, r, false, Color(1, 1, 1).lerp(Color(1.25, 0.85, 0.8), flash))
	else:
		draw_rect(r, Color("#3a302a"))
		_text(nm.substr(0, 1), r.get_center(), f_title, int(r.size.y * 0.5), Color(PAPER, 0.8), false)
	if flash > 0.0:
		draw_rect(r, Color(1, 0.85, 0.7, flash * 0.18))
	# 이름과 체력
	var bw = r.size.x * 1.25
	var bx = r.position.x - (bw - r.size.x) * (0.0 if left else 1.0)
	var by = r.end.y + size.y * 0.06
	_text(nm, Vector2(bx + (0.0 if left else bw), by), f_bold, int(18 * px), PAPER, true, HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_RIGHT)
	var bar = Rect2(Vector2(bx, by + 14 * px), Vector2(bw, 16 * px))
	draw_rect(bar.grow(2), Color(0, 0, 0, 0.45))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * ghost / 100.0, bar.size.y)), Color(1, 0.95, 0.85, 0.9))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * hp / 100.0, bar.size.y)), col.lightened(0.1))
	_text("%d" % int(round(hp)), bar.get_center() + Vector2(0, 1), f_bold, int(14 * px), Color.WHITE, true)

func _text(s: String, pos: Vector2, font: Font, sz: int, col: Color, outline := true, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	if font == null:
		font = ThemeDB.fallback_font
	var w = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	var x = pos.x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= w / 2.0
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= w
	var p = Vector2(x, pos.y + sz * 0.35)
	if outline:
		ci.draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, maxi(2, sz / 7), Color(0.12, 0.08, 0.06, col.a * 0.9))
	ci.draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)


func add(k: String, dur: float, data := {}) -> void:
	var e = {"k": k, "t": 0.0, "dur": dur}
	e.merge(data)
	fx.append(e)

# 입자 하나. size: 화면에서의 너비(px)
func spawn(tex: String, p: Vector2, size_px: float, col: Color, life: float, o := {}) -> Dictionary:
	var t: Texture2D = FX_TEX[tex]
	var q = {"tex": t, "p": p, "v": o.get("v", Vector2.ZERO), "acc": o.get("acc", Vector2.ZERO), "drag": o.get("drag", 0.0),
		"rot": o.get("rot", 0.0), "rv": o.get("rv", 0.0), "s": size_px / t.get_size().x, "sv": o.get("grow", 0.0) / t.get_size().x,
		"sx": o.get("sx", 1.0), "col": col, "t": -o.get("delay", 0.0), "life": life, "add": o.get("add", true),
		"fin": o.get("fin", 0.08), "fout": o.get("fout", 0.55), "reveal": o.get("reveal", 0.0), "face": o.get("face", false)}
	if q.t < 0.0:
		q.life += -q.t
		q.fin = (o.get("fin", 0.08) * life + -q.t) / q.life
		q.fout = 1.0 - (1.0 - o.get("fout", 0.55)) * life / q.life
	parts.append(q)
	return q

func _crossed(u0: float, u1: float, at: float) -> bool:
	return u0 <= at and u1 > at or (at == 0.0 and u0 == 0.0 and u1 > 0.0)

# 베기: 먹 붓질 위에 검기 빛
func slash(c: Vector2, length: float, ang: float, col: Color, thick := 1.0, ink := true) -> void:
	if ink:
		spawn("ink", c, length * 1.02, Color(1, 1, 1, 0.75), 0.75, {"add": false, "rot": ang, "reveal": 0.16, "sx": 1.0, "fout": 0.45})
	spawn("streak", c, length, col, 0.42, {"rot": ang, "reveal": 0.2, "sx": 1.0 / thick, "fout": 0.4})
	spawn("streak", c, length * 0.92, Color(1, 1, 1, 0.9), 0.3, {"rot": ang, "reveal": 0.25, "sx": 1.0 / thick, "fout": 0.3})

# 맞는 순간: 섬광, 고리, 불티, 먹 튐, 흔들림, 아주 잠깐 멈춤
func impact(c: Vector2, col: Color, power := 1.0, ink := true) -> void:
	var U = _P()
	spawn("flare", c, U * 0.9 * power, Color(1, 1, 0.95), 0.28, {"rot": randf() * TAU, "fout": 0.2})
	spawn("glow", c, U * 1.1 * power, Color(col, 0.9), 0.4, {"fout": 0.3})
	spawn("ring", c, U * 0.3, Color(col.lightened(0.3), 0.9), 0.45, {"grow": U * 2.2 * power, "fout": 0.2})
	for i in int(10 * power) + 6:
		var a = randf() * TAU
		var sp = U * randf_range(1.5, 4.0) * power
		spawn("glow", c, U * randf_range(0.05, 0.09), col.lightened(0.4), randf_range(0.25, 0.5),
			{"v": Vector2(cos(a), sin(a)) * sp, "drag": 5.0, "sx": 4.0, "face": true, "fout": 0.4})
	if ink:
		spawn("splat", c + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * U * 0.1, U * 0.8 * power, Color(1, 1, 1, 0.55), 0.9, {"add": false, "rot": randf() * TAU, "fin": 0.02, "fout": 0.5})
	shake = maxf(shake, 7.0 * power)
	hitstop = maxf(hitstop, 0.045 * power)

func petals(c: Vector2, n: int, spread: float, col: Color, o := {}) -> void:
	var U = _P()
	for i in n:
		var a = randf() * TAU
		var sp = spread * randf_range(0.3, 1.0)
		spawn("petal", c + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * U * o.get("jitter", 0.1), U * randf_range(0.08, 0.15), col, randf_range(1.0, 1.6),
			{"add": false, "v": Vector2(cos(a), sin(a)) * sp + o.get("v", Vector2.ZERO), "acc": Vector2(0, U * 0.6), "drag": 2.2,
			"rot": randf() * TAU, "rv": randf_range(-6, 6), "fin": 0.05, "fout": 0.6, "delay": randf() * o.get("stagger", 0.0)})

func _fx_num(e, u) -> void:
	var c: Vector2 = e.rect.get_center() + Vector2(0, -e.rect.size.y * (0.1 + 0.35 * u))
	var pop = 1.0 + 0.6 * (1.0 - clampf(u / 0.15, 0.0, 1.0))
	var a = 1.0 - clampf((u - 0.7) / 0.3, 0.0, 1.0)
	_text(e.text, c, f_title, int(e.sz * px * pop), Color(e.col, a))

func _fx_cutin(e, u) -> void:
	var y = size.y * 0.5
	var h = size.y * 0.26
	var slide = clampf(u / 0.18, 0.0, 1.0)
	var a = 1.0 - clampf((u - 0.75) / 0.25, 0.0, 1.0)
	var x = -size.x + size.x * (1.0 - pow(1.0 - slide, 3.0))
	ci.draw_rect(Rect2(Vector2(x, y - h / 2.0), Vector2(size.x, h)), Color(0.1, 0.06, 0.05, 0.78 * a))
	ci.draw_line(Vector2(x, y - h / 2.0), Vector2(x + size.x, y - h / 2.0), Color(e.col, a), 3.0)
	ci.draw_line(Vector2(x, y + h / 2.0), Vector2(x + size.x, y + h / 2.0), Color(e.col, a), 3.0)
	_text(e.text, Vector2(size.x / 2.0 + (x * 0.3), y), f_title, int(h * 0.62), Color(e.col, a))

func _fx_bubble(e, u) -> void:
	var r: Rect2 = e.rect
	var a = 1.0 - clampf((u - 0.75) / 0.25, 0.0, 1.0)
	var c = Vector2(r.get_center().x, r.position.y + r.size.y * 0.15)
	var font = f_bold if f_bold else ThemeDB.fallback_font
	var sz = int(15 * px)
	var w = font.get_string_size(e.text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x + 20 * px
	var box = Rect2(c - Vector2(w / 2.0, 16 * px), Vector2(w, 30 * px))
	ci.draw_rect(box, Color(PAPER, 0.92 * a))
	ci.draw_rect(box, Color(INK, 0.8 * a), false, 2.0)
	_text(e.text, box.get_center(), f_bold, sz, Color(INK, a), false)

func _fx_seal(e, u) -> void:
	var s = size.y * 0.42 * (1.0 + 1.2 * (1.0 - clampf(u / 0.15, 0.0, 1.0)))
	var c = size / 2.0
	var r = Rect2(c - Vector2(s, s) / 2.0, Vector2(s, s))
	var a = clampf(u / 0.1, 0.0, 1.0)
	ci.draw_rect(r, Color(e.col, 0.9 * a))
	ci.draw_rect(r.grow(-s * 0.06), Color(PAPER, 0.9 * a), false, maxf(2.0, s * 0.03))
	_text(e.text, c, f_title, int(s * 0.62), Color(PAPER, a), false)



# ---------------------------------------------------------------- 무공 이름 (2026-12-09 사용자 요청: 어떤 무공을 쓰는지 더 길게 보이게)
func _fx_call(e, u) -> void:
	var a = clampf(u / 0.1, 0.0, 1.0) * (1.0 - clampf((u - 0.8) / 0.2, 0.0, 1.0))
	var sz = int(size.y * 0.13)
	var font = f_title if f_title else ThemeDB.fallback_font
	var w = font.get_string_size(e.text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	var cy = size.y * 0.47
	var pop = 1.0 + 0.25 * (1.0 - clampf(u / 0.12, 0.0, 1.0))
	var cx = size.x * 0.5
	# 먹 붓질 띠 (그림)
	var ink: Texture2D = FX_TEX.ink
	var bw = w + sz * 1.6
	var reveal = clampf(u / 0.14, 0.0, 1.0)
	var its = ink.get_size()
	var dst = Rect2(Vector2(cx - bw / 2.0, cy - sz * 0.95), Vector2(bw * reveal, sz * 1.9))
	ci.draw_texture_rect_region(ink, dst, Rect2(Vector2.ZERO, Vector2(its.x * reveal, its.y)), Color(1, 1, 1, 0.92 * a))
	ci.draw_texture_rect_region(ink, dst.grow(-sz * 0.12), Rect2(Vector2.ZERO, Vector2(its.x * reveal, its.y)), Color(1, 1, 1, 0.6 * a))
	_text(e.text, Vector2(cx, cy - sz * 0.05), font, int(sz * pop), Color(e.fcol, a))
	if e.get("sub", "") != "":
		_text(e.sub, Vector2(cx - bw * 0.38, cy - sz * 0.78), f_bold, int(sz * 0.4), Color(e.col.lightened(0.45), a))

# ---------------------------------------------------------------- 무공별 연출 (art_<fx>): 시간에 맞춰 입자를 뿌린다
# 기본 검격
func _emit_plain(e, u0, u1) -> void:
	var r: Rect2 = e.rect
	if _crossed(u0, u1, 0.0):
		slash(r.get_center(), r.size.x * 1.3, -0.5, e.col)
	if _crossed(u0, u1, 0.22):
		impact(r.get_center(), e.col, 0.7)

# 화산검법: 빠른 2연격이 X자로 엇갈린다
func _emit_twin(e, u0, u1) -> void:
	var r: Rect2 = e.rect
	var c = r.get_center()
	if _crossed(u0, u1, 0.0):
		slash(c, r.size.x * 1.5, -0.65, e.col)
	if _crossed(u0, u1, 0.14):
		impact(c + Vector2(-r.size.x * 0.1, 0), e.col, 0.8)
	if _crossed(u0, u1, 0.24):
		slash(c, r.size.x * 1.5, 0.65, e.col)
	if _crossed(u0, u1, 0.38):
		impact(c + Vector2(r.size.x * 0.1, 0), e.col, 1.0)

# 낙매검: 매화 꽃잎이 흩날리며 네 번 벤다
func _emit_petal_rain(e, u0, u1) -> void:
	var r: Rect2 = e.rect
	var c = r.get_center()
	for k in 4:
		var t = k * 0.11
		if _crossed(u0, u1, t):
			var ang = [-0.5, 0.45, -0.15, 0.8][k]
			slash(c + Vector2(0, (k - 1.5) * r.size.y * 0.1), r.size.x * 1.4, ang, e.col, 1.2)
		if _crossed(u0, u1, t + 0.08):
			impact(c, e.col, 0.6)
			petals(c, 8, r.size.x * 2.2, Color(1, 1, 1))
	if _crossed(u0, u1, 0.45):
		petals(c + Vector2(0, -r.size.y * 0.6), 24, r.size.x * 1.0, Color(1, 1, 1), {"jitter": 1.0, "stagger": 0.4})

# 매화만개검: 화면이 어두워지고, 큰 매화 한 송이가 피어나며 사방을 벤다
func _emit_bloom(e, u0, u1) -> void:
	var r: Rect2 = e.rect
	var c = r.get_center()
	var U = r.size.x
	if _crossed(u0, u1, 0.0):
		tint_target = Color(0.18, 0.0, 0.06, 0.45)
		spawn("glow", c, U * 0.6, Color(e.col, 0.8), 0.9, {"grow": U * 2.0, "fout": 0.5})
		for i in 5:
			var a = TAU * i / 5.0 - PI / 2.0
			# 꽃잎 그림은 꼭지가 아래(+y)라서 바깥으로 향하게 +PI/2
			spawn("petal", c + Vector2(cos(a), sin(a)) * U * 0.25, U * 0.5, Color(1, 1, 1, 0.95), 0.75,
				{"add": false, "rot": a + PI / 2.0, "grow": U * 0.9, "v": Vector2(cos(a), sin(a)) * U * 0.5, "rv": 0.6, "fout": 0.55, "fin": 0.15})
	if _crossed(u0, u1, 0.18):
		for i in 12:
			var a = TAU * i / 12.0 + 0.13
			spawn("ray", c, U * 0.3, Color(e.col.lightened(0.5), 0.9), 0.6, {"rot": a, "grow": U * 5.0, "fout": 0.3, "sx": 1.0})
		spawn("flare", c, U * 1.4, Color(1, 0.95, 0.9), 0.5, {"rv": 1.0})
	for k in 6:
		if _crossed(u0, u1, 0.22 + k * 0.045):
			slash(c, U * 2.2, TAU * k / 6.0 + 0.3, e.col, 1.4, k % 2 == 0)
	if _crossed(u0, u1, 0.42):
		impact(c, e.col, 2.2)
		flash = 0.6
		petals(c, 60, U * 5.0, Color(1, 1, 1))
	if _crossed(u0, u1, 0.8):
		tint_target = Color(0, 0, 0, 0)

# 화산낙일검: 화면이 노을빛으로 물들고, 지는 해와 함께 단 한 번 내리긋는다
func _emit_sunset(e, u0, u1) -> void:
	var r: Rect2 = e.rect
	var c = r.get_center()
	var U = r.size.x
	if _crossed(u0, u1, 0.0):
		tint_target = Color(0.45, 0.12, 0.02, 0.5)
		spawn("sun", Vector2(c.x, -U * 0.4), U * 1.6, Color(1, 1, 1, 0.95), 1.2, {"v": Vector2(0, U * 0.9), "drag": 1.2, "fout": 0.7, "fin": 0.2})
		spawn("glow", Vector2(c.x, U * 0.1), U * 3.0, Color(1.0, 0.5, 0.15, 0.6), 1.2, {"fout": 0.6, "fin": 0.3})
	if u1 < 0.7 and int(u0 * 40) != int(u1 * 40):
		# 위로 오르는 불티
		spawn("glow", Vector2(randf_range(0, size.x), size.y + 10), U * randf_range(0.04, 0.08), Color(1, 0.6, 0.2), 1.0,
			{"v": Vector2(randf_range(-20, 20), -U * randf_range(0.8, 1.6)), "sx": 2.0, "face": true})
	if _crossed(u0, u1, 0.42):
		spawn("ink", Vector2(c.x, size.y * 0.5), size.y * 1.6, Color(1, 1, 1, 0.85), 1.0, {"add": false, "rot": PI / 2.0 + 0.08, "reveal": 0.08, "sx": 0.7, "fout": 0.5})
		spawn("streak", Vector2(c.x, size.y * 0.5), size.y * 1.7, Color(1.0, 0.6, 0.2), 0.7, {"rot": PI / 2.0 + 0.08, "reveal": 0.1, "sx": 0.55, "fout": 0.4})
		spawn("streak", Vector2(c.x, size.y * 0.5), size.y * 1.6, Color(1, 1, 0.9), 0.5, {"rot": PI / 2.0 + 0.08, "reveal": 0.12, "sx": 0.55, "fout": 0.35})
	if _crossed(u0, u1, 0.5):
		flash = 1.0
		impact(c, Color(1, 0.6, 0.2), 3.0)
		shake = 18.0
		hitstop = 0.14
	if _crossed(u0, u1, 0.85):
		tint_target = Color(0, 0, 0, 0)

# 자운심법: 보랏빛 기운이 소용돌이치며 몸으로 감겨 든다
func _emit_cloud(e, u0, u1) -> void:
	var r: Rect2 = e.rect
	var c = r.get_center()
	var U = r.size.x
	if _crossed(u0, u1, 0.0):
		spawn("glow", c, U * 0.4, Color(e.col, 0.7), 0.9, {"grow": U * 1.2, "fout": 0.5, "fin": 0.3})
	if u1 < 0.65 and int(u0 * 36) != int(u1 * 36):
		var a = randf() * TAU
		var p = c + Vector2(cos(a), sin(a)) * U * randf_range(0.7, 0.95)
		var tang = Vector2(-sin(a), cos(a))
		spawn("smoke", p, U * randf_range(0.4, 0.6), Color(e.col, 0.85), 0.7,
			{"v": (c - p) * 1.4 + tang * U * 1.2, "drag": 1.0, "grow": -U * 0.4, "rot": randf() * TAU, "rv": 3.0, "fin": 0.25})
	if _crossed(u0, u1, 0.62):
		spawn("flare", c, U * 0.9, Color(e.col.lightened(0.5)), 0.4, {"rv": 2.0})
		spawn("ring", c, U * 1.4, Color(e.col, 0.8), 0.4, {"grow": -U * 2.0, "fout": 0.5})

# 홍매신공: 붉은 기운이 불꽃처럼 솟구친다
func _emit_crimson(e, u0, u1) -> void:
	var r: Rect2 = e.rect
	var U = r.size.x
	if _crossed(u0, u1, 0.0):
		spawn("glow", r.get_center(), U * 1.8, Color(e.col, 0.7), 0.9, {"fout": 0.5, "fin": 0.25})
		spawn("glow", r.get_center(), U * 1.3, Color(0.45, 0.02, 0.0, 0.45), 0.9, {"add": false, "fout": 0.5, "fin": 0.25})
	if u1 < 0.7 and int(u0 * 70) != int(u1 * 70):
		var x = r.position.x + randf() * r.size.x
		var p = Vector2(x, r.end.y - randf() * r.size.y * 0.2)
		spawn("smoke", p, U * randf_range(0.35, 0.55), Color(1, randf_range(0.2, 0.45), 0.08, 0.9), randf_range(0.45, 0.7),
			{"v": Vector2(randf_range(-15, 15), -U * randf_range(1.3, 2.1)), "grow": -U * 0.45, "sx": 0.55, "fin": 0.12, "rot": randf_range(-0.2, 0.2)})
		spawn("glow", p, U * randf_range(0.06, 0.1), Color(1, 0.85, 0.5), randf_range(0.4, 0.6),
			{"v": Vector2(randf_range(-30, 30), -U * randf_range(1.8, 2.6)), "sx": 2.5, "face": true})
		if randf() < 0.3:
			spawn("smoke", p, U * 0.3, Color(1, 1, 1, 0.25), 0.8, {"add": false, "v": Vector2(0, -U * 0.8), "grow": U * 0.3})

# 매영신법: 매화빛 잔상을 남기며 비켜선다
func _emit_shadow(e, u0, u1) -> void:
	var r: Rect2 = e.rect
	var U = r.size.x
	if _crossed(u0, u1, 0.0):
		add("afterimage", 0.85, {"rect": r, "col": e.col})
		for i in 7:
			var y = r.position.y + r.size.y * (0.1 + 0.13 * i)
			spawn("ray", Vector2(r.end.x + U * 0.3, y), U * 1.2, Color(e.col, 0.7), 0.45, {"rot": PI, "v": Vector2(U * 1.5, 0), "delay": i * 0.02})
	if _crossed(u0, u1, 0.15):
		petals(r.get_center() + Vector2(U * 0.4, 0), 14, U * 1.2, Color(1, 1, 1), {"v": Vector2(U * 1.2, 0)})

func _fx_afterimage(e, u) -> void:
	var r: Rect2 = e.rect
	var f = 1.0 - clampf((u - 0.4) / 0.6, 0.0, 1.0)
	for k in 3:
		var o = Vector2(r.size.x * (0.25 + 0.22 * k) * (1.0 - pow(1.0 - clampf(u / 0.35, 0.0, 1.0), 3.0)), -r.size.y * 0.03 * k)
		if my_tex:
			draw_texture_rect(my_tex, Rect2(r.position + o, r.size), false, Color(e.col.r, e.col.g, e.col.b, 0.4 * f * (1.0 - k * 0.28)))

# 검심결: 금빛 검 여덟 자루가 몸을 돌다가 하나로 모인다
func _emit_sword_ring(e, u0, u1) -> void:
	var r: Rect2 = e.rect
	if _crossed(u0, u1, 0.0):
		add("orbit", e.dur, {"rect": r, "col": e.col})
		spawn("glow", r.get_center(), r.size.x * 1.4, Color(e.col, 0.45), e.dur, {"fout": 0.6, "fin": 0.3})
	if _crossed(u0, u1, 0.72):
		spawn("flare", r.get_center(), r.size.x * 1.3, Color(1, 0.95, 0.75), 0.45, {"rv": 2.0})
		spawn("ring", r.get_center(), r.size.x * 0.3, Color(e.col, 0.9), 0.4, {"grow": r.size.x * 2.5})

func _fx_orbit(layer: CanvasItem, e, u) -> void:
	var r: Rect2 = e.rect
	var c = r.get_center()
	var sw: Texture2D = FX_TEX.sword
	var ts = sw.get_size()
	var R = r.size.x * 0.72 * (1.0 - pow(1.0 - clampf(u / 0.25, 0.0, 1.0), 3.0)) * (1.0 - clampf((u - 0.6) / 0.15, 0.0, 1.0))
	var f = 1.0 - clampf((u - 0.7) / 0.1, 0.0, 1.0)
	for i in 8:
		for tr in 3:
			var a = TAU * i / 8.0 + (u - tr * 0.02) * 9.0
			var p = c + Vector2(cos(a), sin(a)) * R
			var sc = r.size.x * 0.55 / ts.x
			layer.draw_set_transform(p + off, a + PI / 2.0 + PI, Vector2(sc * 1.1, sc * 2.4))
			layer.draw_texture(sw, -ts / 2.0, Color(0.25, 0.12, 0.0, 0.5 * f * (1.0 - tr * 0.3)))
			layer.draw_set_transform(p + off, a + PI / 2.0 + PI, Vector2(sc, sc * 1.8))
			layer.draw_texture(sw, -ts / 2.0, Color(e.col.lightened(0.2), f * (1.0 - tr * 0.28)))
	layer.draw_set_transform(Vector2.ZERO)

# 상대의 공격: 먹빛과 붉은 빛
func enemy_hit(c: Vector2, power: float) -> void:
	var U = _P()
	slash(c, U * 1.4, randf_range(2.4, 2.8), Color(1.0, 0.25, 0.2), 1.0)
	await wait(0.16)
	impact(c, Color(1.0, 0.3, 0.2), power)

# ---------------------------------------------------------------- 한 합
func wait(t: float) -> void:
	await get_tree().create_timer(t * speed).timeout

# steps: [{type, grade_col, combo, read}] · out/in: 준·받은 피해(체력 %), crit, intent 문구, attack(상대가 공격했는가)
func play(steps: Array, out_dmg: float, in_dmg: float, crit: bool, intent_txt: String, attacked: bool, new_a: float, new_b: float) -> void:
	var me = my_rect()
	var foe = foe_rect()
	var n_atk = 0
	for st in steps:
		if st.type == "검법":
			n_atk += 1
	var per = out_dmg / maxf(1.0, n_atk)
	var shown = 0.0
	for i in steps.size():
		var st: Dictionary = steps[i]
		if st.combo != "":
			add("cutin", 0.9, {"text": st.combo, "col": Color("#e05a4a") if st.read else GOLD})
			await wait(0.32)
		var nm: String = st.get("name", "")
		var art: String = st.get("fx", "")
		var big = art in ["bloom", "sunset"]
		if nm != "":
			add("call", 1.5 if big else 1.25, {"text": nm, "left": true, "col": st.get("gcol", GOLD), "fcol": Color(1, 0.96, 0.88), "sub": String(st.get("grade", ""))})
		var attack = not (st.type in ["내공", "경공", "보조"])
		var dur = 1.3 if big else 0.85
		if art == "" or not has_method("_emit_" + art):
			art = {"내공": "cloud", "경공": "shadow", "보조": "sword_ring"}.get(st.type, "plain")
		if not art in ["bloom", "sunset"]:
			tint_target = Color(0.06, 0.03, 0.03, 0.3)
		add("art_" + art, dur, {"rect": foe if attack else me, "col": st.get("fxcol", Color(1, 0.95, 0.85))})
		if attack:
			# 베는 순간에 맞춰 피해가 들어간다
			await wait(dur * (0.5 if art == "sunset" else (0.42 if art == "bloom" else 0.3)))
			var hp_step = clampf(hp_b - per, new_b, 100.0)
			if per >= 0.5:
				shown += per
				add("num", 0.9, {"rect": foe, "text": "-%d" % int(round(per)), "col": Color("#ffe2a8"), "sz": 30 if big else 26})
			hp_b = hp_step
			flash_b = 1.0
			await wait(0.75 if big else 0.6)
		else:
			await wait(0.85)
	hp_b = new_b
	tint_target = Color(0, 0, 0, 0)
	if crit:
		impact(foe.get_center(), GOLD, 1.3)
		add("num", 1.0, {"rect": foe.grow(-foe.size.x * 0.1), "text": crit_txt, "col": Color("#ff6a50"), "sz": 40})
		shake = 10.0
		await wait(0.35)
	if out_dmg >= 0.5 and n_atk == 0:
		add("num", 0.9, {"rect": foe, "text": "-%d" % int(round(out_dmg)), "col": Color("#ffe2a8"), "sz": 26})
	await wait(0.25)
	# 상대의 수
	add("bubble", 1.0, {"rect": foe, "text": intent_txt})
	await wait(0.35)
	if attacked:
		await enemy_hit(me.get_center(), clampf(in_dmg / 12.0, 0.6, 1.6))
		hp_a = new_a
		flash_a = 1.0
		if in_dmg >= 0.5:
			add("num", 0.9, {"rect": me, "text": "-%d" % int(round(in_dmg)), "col": Color("#ff8a70"), "sz": 28})
		if in_dmg >= 15:
			shake = 8.0
	hp_a = new_a
	await wait(0.6)

func finish(won: bool, win_txt: String, lose_txt: String) -> void:
	add("seal", 1.6, {"text": win_txt if won else lose_txt, "col": RED if won else Color("#3a302a")})
	shake = 6.0
	await wait(1.1)
