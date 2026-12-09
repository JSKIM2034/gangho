extends Control
# 비무 무대: 배경, 양쪽 초상, 체력, 그리고 한 합의 연출을 그린다.
# 그림 파일 없이 붓 느낌의 선과 글씨로 그린다.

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

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true

func _process(delta: float) -> void:
	time += delta
	for e in fx:
		e.t += delta / speed
	fx = fx.filter(func(e): return e.t < e.dur)
	flash_a = maxf(0.0, flash_a - delta * 3.0)
	flash_b = maxf(0.0, flash_b - delta * 3.0)
	shake = maxf(0.0, shake - delta * 40.0)
	ghost_a = move_toward(ghost_a, hp_a, delta * 45.0)
	ghost_b = move_toward(ghost_b, hp_b, delta * 45.0)
	queue_redraw()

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
	var off = Vector2(randf_range(-shake, shake), randf_range(-shake, shake))
	draw_set_transform(off)
	# 배경
	if bg:
		var ts = bg.get_size()
		var sc = maxf(size.x / ts.x, size.y / ts.y)
		var src = Rect2((ts - size / sc) / 2.0, size / sc)
		draw_texture_rect_region(bg, Rect2(Vector2(-8, -8), size + Vector2(16, 16)), src, Color(1, 1, 1, 0.95))
	draw_rect(Rect2(Vector2(0, size.y * 0.55), Vector2(size.x, size.y * 0.45)), Color(0.12, 0.08, 0.06, 0.35))
	# 가운데 먹 글씨
	_text(vs_txt, size / 2.0 + Vector2(0, -size.y * 0.08), f_title, int(size.y * 0.22), Color(INK, 0.22), false)
	_fighter(my_rect(), my_tex, my_name, my_col, hp_a, ghost_a, flash_a, true)
	_fighter(foe_rect(), foe_tex, foe_name, foe_col, hp_b, ghost_b, flash_b, false)
	for e in fx:
		if e.k != "call":
			call("_fx_" + e.k, e, clampf(e.t / e.dur, 0.0, 1.0))
	# 무공 이름은 이펙트 위에 그려서 가려지지 않게
	for e in fx:
		if e.k == "call":
			_fx_call(e, clampf(e.t / e.dur, 0.0, 1.0))
	draw_set_transform(Vector2.ZERO)

func _fighter(r: Rect2, tex: Texture2D, nm: String, col: Color, hp: float, ghost: float, flash: float, left: bool) -> void:
	# 테두리 그림자
	draw_rect(r.grow(4), Color(0, 0, 0, 0.25))
	draw_rect(r.grow(2), col)
	if tex:
		draw_texture_rect(tex, r, false, Color(1, 1, 1).lerp(Color(1.6, 0.6, 0.5), flash))
	else:
		draw_rect(r, Color("#3a302a"))
		_text(nm.substr(0, 1), r.get_center(), f_title, int(r.size.y * 0.5), Color(PAPER, 0.8), false)
	if flash > 0.0:
		draw_rect(r, Color(1, 0.3, 0.2, flash * 0.35))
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
		draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, maxi(2, sz / 7), Color(0.12, 0.08, 0.06, col.a * 0.9))
	draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)

# ---------------------------------------------------------------- 연출 조각
func add(k: String, dur: float, data := {}) -> void:
	var e = {"k": k, "t": 0.0, "dur": dur}
	e.merge(data)
	fx.append(e)

func _fx_slash(e, u) -> void:
	var r: Rect2 = e.rect
	var c = r.get_center()
	var L = r.size.x * 0.75
	var ang: float = e.ang
	var dir = Vector2(cos(ang), sin(ang))
	var nrm = Vector2(-dir.y, dir.x)
	var grow = clampf(u / 0.35, 0.0, 1.0)
	var fade = 1.0 - clampf((u - 0.35) / 0.65, 0.0, 1.0)
	var pts = PackedVector2Array()
	var n = 14
	for i in n + 1:
		var s = float(i) / n
		if s > grow:
			break
		var bend = sin(s * PI) * L * 0.12
		pts.append(c + dir * (s - 0.5) * L + nrm * bend)
	if pts.size() >= 2:
		for i in pts.size() - 1:
			var s = float(i) / n
			var w = sin(s * PI) * r.size.x * 0.07 + 2.0
			draw_line(pts[i], pts[i + 1], Color(e.col, 0.9 * fade), w, true)
			draw_line(pts[i], pts[i + 1], Color(1, 0.98, 0.9, fade), w * 0.35, true)

func _fx_qi(e, u) -> void:
	var c: Vector2 = e.rect.get_center()
	var R = e.rect.size.x * 0.75
	for i in 14:
		var a = TAU * i / 14.0 + u * 2.0
		var rr = R * (1.0 - u)
		draw_circle(c + Vector2(cos(a), sin(a)) * rr, 3.0 + 3.0 * u, Color(e.col, 0.8 * (1.0 - u * 0.5)))
	draw_arc(c, R * 0.35 * u + 4.0, 0, TAU, 48, Color(e.col, 0.7 * (1.0 - u)), 4.0, true)

func _fx_dash(e, u) -> void:
	var r: Rect2 = e.rect
	for i in 6:
		var y = r.position.y + r.size.y * (0.15 + 0.14 * i)
		var x0 = r.position.x - r.size.x * 0.2 + r.size.x * 1.6 * u
		draw_line(Vector2(x0 - r.size.x * 0.5, y), Vector2(x0, y), Color(PAPER, 0.6 * (1.0 - u)), 3.0, true)
	draw_rect(Rect2(r.position + Vector2(r.size.x * 0.25 * u, 0), r.size), Color(PAPER, 0.18 * (1.0 - u)))

func _fx_spark(e, u) -> void:
	var c: Vector2 = e.rect.get_center()
	var R = e.rect.size.x * 0.55
	for i in 10:
		var a = TAU * i / 10.0
		var d = Vector2(cos(a), sin(a))
		draw_line(c + d * R * u * 0.4, c + d * R * (0.2 + u * 0.8), Color(e.col, 1.0 - u), 3.0, true)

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
	draw_rect(Rect2(Vector2(x, y - h / 2.0), Vector2(size.x, h)), Color(0.1, 0.06, 0.05, 0.78 * a))
	draw_line(Vector2(x, y - h / 2.0), Vector2(x + size.x, y - h / 2.0), Color(e.col, a), 3.0)
	draw_line(Vector2(x, y + h / 2.0), Vector2(x + size.x, y + h / 2.0), Color(e.col, a), 3.0)
	_text(e.text, Vector2(size.x / 2.0 + (x * 0.3), y), f_title, int(h * 0.62), Color(e.col, a))

func _fx_bubble(e, u) -> void:
	var r: Rect2 = e.rect
	var a = 1.0 - clampf((u - 0.75) / 0.25, 0.0, 1.0)
	var c = Vector2(r.get_center().x, r.position.y + r.size.y * 0.15)
	var font = f_bold if f_bold else ThemeDB.fallback_font
	var sz = int(15 * px)
	var w = font.get_string_size(e.text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x + 20 * px
	var box = Rect2(c - Vector2(w / 2.0, 16 * px), Vector2(w, 30 * px))
	draw_rect(box, Color(PAPER, 0.92 * a))
	draw_rect(box, Color(INK, 0.8 * a), false, 2.0)
	_text(e.text, box.get_center(), f_bold, sz, Color(INK, a), false)

func _fx_seal(e, u) -> void:
	var s = size.y * 0.42 * (1.0 + 1.2 * (1.0 - clampf(u / 0.15, 0.0, 1.0)))
	var c = size / 2.0
	var r = Rect2(c - Vector2(s, s) / 2.0, Vector2(s, s))
	var a = clampf(u / 0.1, 0.0, 1.0)
	draw_rect(r, Color(e.col, 0.9 * a))
	draw_rect(r.grow(-s * 0.06), Color(PAPER, 0.9 * a), false, maxf(2.0, s * 0.03))
	_text(e.text, c, f_title, int(s * 0.62), Color(PAPER, a), false)


# ---------------------------------------------------------------- 무공 이름 (2026-12-09 사용자 요청: 어떤 무공을 쓰는지 더 길게 보이게)
func _fx_call(e, u) -> void:
	var left: bool = e.left
	var a = clampf(u / 0.1, 0.0, 1.0) * (1.0 - clampf((u - 0.8) / 0.2, 0.0, 1.0))
	var sz = int(size.y * 0.13)
	var font = f_title if f_title else ThemeDB.fallback_font
	var w = font.get_string_size(e.text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	var cy = size.y * 0.47
	var pop = 1.0 + 0.25 * (1.0 - clampf(u / 0.12, 0.0, 1.0))
	var cx = size.x * 0.5 + (-1.0 if left else 1.0) * size.x * 0.02 * (1.0 - clampf(u / 0.12, 0.0, 1.0))
	# 먹 붓질 띠
	var bw = w + sz * 1.2
	var brush = Rect2(Vector2(cx - bw / 2.0, cy - sz * 0.62), Vector2(bw * clampf(u / 0.14, 0.0, 1.0), sz * 1.24))
	draw_rect(brush, Color(0.08, 0.05, 0.04, 0.72 * a))
	draw_rect(Rect2(brush.position + Vector2(0, brush.size.y - 4), Vector2(brush.size.x, 4)), Color(e.col, a))
	_text(e.text, Vector2(cx, cy - sz * 0.05), font, int(sz * pop), Color(e.fcol, a))
	if e.get("sub", "") != "":
		_text(e.sub, Vector2(cx, cy - sz * 0.95), f_bold, int(sz * 0.42), Color(e.col.lightened(0.45), a))

func _petal(c: Vector2, L: float, ang: float, col: Color) -> void:
	var pts = PackedVector2Array()
	var d = Vector2(cos(ang), sin(ang))
	var n = Vector2(-d.y, d.x)
	for i in 9:
		var t = float(i) / 8.0
		pts.append(c + d * L * t + n * sin(t * PI) * L * 0.32 * (1.0 - t * 0.35))
	for i in range(8, -1, -1):
		var t = float(i) / 8.0
		pts.append(c + d * L * t - n * sin(t * PI) * L * 0.32 * (1.0 - t * 0.35))
	draw_colored_polygon(pts, col)

func _ease_out(x: float) -> float:
	return 1.0 - pow(1.0 - clampf(x, 0.0, 1.0), 3.0)

func _fade(u: float, start := 0.6) -> float:
	return 1.0 - clampf((u - start) / (1.0 - start), 0.0, 1.0)

# 자운심법: 보랏빛 구름 기운이 몸으로 감겨 들어온다
func _fx_art_cloud(e, u) -> void:
	var c: Vector2 = e.rect.get_center()
	var R = e.rect.size.x * 0.85
	var f = _fade(u, 0.55)
	for k in 3:
		var rr = R * (1.0 - u) * (0.6 + 0.2 * k)
		var pts = PackedVector2Array()
		for i in 25:
			var a = TAU * i / 24.0 * 0.8 + u * 5.0 + k * 2.1
			pts.append(c + Vector2(cos(a), sin(a) * 0.7) * (rr + sin(i * 0.9) * R * 0.05))
		draw_polyline(pts, Color(e.col, 0.75 * f), 5.0 - k, true)
	for i in 10:
		var a = TAU * i / 10.0 + time * 1.5
		var h = e.rect.size.y * (0.2 + 0.6 * fmod(u * 1.5 + i * 0.13, 1.0))
		draw_circle(c + Vector2(cos(a) * R * 0.35, e.rect.size.y * 0.4 - h), 3.0 + 2.0 * sin(i), Color(e.col.lightened(0.3), 0.7 * f))
	draw_circle(c, R * 0.3 * _ease_out(u / 0.7), Color(e.col, 0.18 * f))

# 홍매신공: 붉은 불꽃 기운이 몸에서 솟구친다
func _fx_art_crimson(e, u) -> void:
	var r: Rect2 = e.rect
	var f = _fade(u, 0.6)
	draw_rect(r.grow(r.size.x * 0.08 * _ease_out(u / 0.3)), Color(e.col, 0.22 * f), false, 10.0)
	for i in 9:
		var x = r.position.x + r.size.x * (0.05 + 0.9 * i / 8.0)
		var hh = r.size.y * (0.35 + 0.35 * abs(sin(i * 1.7 + time * 6.0))) * _ease_out(u / 0.35)
		var base = Vector2(x, r.end.y)
		var tip = base + Vector2(sin(time * 8.0 + i) * 8.0, -hh)
		var wdt = r.size.x * 0.06
		draw_colored_polygon(PackedVector2Array([base + Vector2(-wdt, 0), tip, base + Vector2(wdt, 0)]), Color(e.col, 0.55 * f))
		draw_colored_polygon(PackedVector2Array([base + Vector2(-wdt * 0.45, 0), base.lerp(tip, 0.7), base + Vector2(wdt * 0.45, 0)]), Color(1, 0.85, 0.5, 0.6 * f))

# 매영신법: 매화 빛 잔상이 셋 남는다
func _fx_art_shadow(e, u) -> void:
	var r: Rect2 = e.rect
	var f = _fade(u, 0.5)
	for k in 3:
		var off = Vector2(r.size.x * (0.22 + 0.2 * k) * _ease_out(u / 0.4), -r.size.y * 0.04 * k)
		var rr = Rect2(r.position + off, r.size)
		if my_tex:
			draw_texture_rect(my_tex, rr, false, Color(e.col.r, e.col.g, e.col.b, 0.35 * f * (1.0 - k * 0.25)))
		else:
			draw_rect(rr, Color(e.col, 0.25 * f))
	for i in 8:
		var p = r.get_center() + Vector2(r.size.x * (1.2 * u + 0.1 * i), sin(i * 2.3) * r.size.y * 0.4)
		_petal(p, r.size.x * 0.08, time * 3.0 + i, Color(e.col, 0.8 * f))

# 검심결: 금빛 작은 검 여덟 자루가 몸 둘레를 돈다
func _fx_art_sword_ring(e, u) -> void:
	var c: Vector2 = e.rect.get_center()
	var R = e.rect.size.x * 0.62 * _ease_out(u / 0.3)
	var f = _fade(u, 0.65)
	draw_arc(c, R, 0, TAU, 64, Color(e.col, 0.35 * f), 2.0, true)
	for i in 8:
		var a = TAU * i / 8.0 + u * 4.0
		var p = c + Vector2(cos(a), sin(a)) * R
		var d = Vector2(cos(a + PI / 2.0), sin(a + PI / 2.0))
		var L = e.rect.size.x * 0.16
		draw_line(p - d * L * 0.5, p + d * L * 0.5, Color(e.col, f), 4.0, true)
		draw_line(p - d * L * 0.25 + d.orthogonal() * 5.0, p - d * L * 0.25 - d.orthogonal() * 5.0, Color(e.col, f), 3.0, true)
	if u > 0.75:
		draw_circle(c, e.rect.size.x * 0.5, Color(1, 0.95, 0.7, 0.35 * (1.0 - (u - 0.75) / 0.25)))

func _slash_line(c: Vector2, L: float, ang: float, prog: float, wid: float, col: Color, a: float) -> void:
	var dir = Vector2(cos(ang), sin(ang))
	var nrm = dir.orthogonal()
	var pts = PackedVector2Array()
	var n = 14
	for i in n + 1:
		var t = float(i) / n
		if t > prog:
			break
		pts.append(c + dir * (t - 0.5) * L + nrm * sin(t * PI) * L * 0.1)
	for i in pts.size() - 1:
		var t = float(i) / n
		var w = sin(t * PI) * wid + 2.0
		draw_line(pts[i], pts[i + 1], Color(col, 0.9 * a), w, true)
		draw_line(pts[i], pts[i + 1], Color(1, 0.98, 0.92, a), w * 0.35, true)

# 화산검법: 빠른 2연격이 X자로 엇갈린다
func _fx_art_twin(e, u) -> void:
	var r: Rect2 = e.rect
	var c = r.get_center()
	var L = r.size.x * 0.9
	_slash_line(c, L, -0.7, _ease_out(u / 0.25), r.size.x * 0.06, e.col, _fade(u, 0.45))
	if u > 0.2:
		_slash_line(c, L, 0.7, _ease_out((u - 0.2) / 0.25), r.size.x * 0.06, e.col, _fade(u, 0.6))

# 낙매검: 매화 꽃잎이 흩날리며 여러 번 벤다
func _fx_art_petal_rain(e, u) -> void:
	var r: Rect2 = e.rect
	var c = r.get_center()
	var f = _fade(u, 0.6)
	for k in 4:
		var st = k * 0.12
		if u > st:
			_slash_line(c + Vector2(0, (k - 1.5) * r.size.y * 0.12), r.size.x * 0.95, -0.4 + k * 0.27, _ease_out((u - st) / 0.2), r.size.x * 0.045, e.col, f)
	for i in 18:
		var x = r.position.x - r.size.x * 0.2 + r.size.x * 1.4 * fmod(i * 0.37, 1.0)
		var y = r.position.y - r.size.y * 0.2 + r.size.y * 1.3 * fmod(u * 0.9 + i * 0.11, 1.0)
		_petal(Vector2(x, y), r.size.x * 0.07, time * 2.0 + i, Color(e.col.lightened(0.15), 0.85 * f))

# 매화만개검: 큰 매화 한 송이가 활짝 피며 사방을 벤다
func _fx_art_bloom(e, u) -> void:
	var r: Rect2 = e.rect
	var c = r.get_center()
	var f = _fade(u, 0.7)
	var open = _ease_out(u / 0.35)
	var R = r.size.x * 0.75 * open
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.3, 0.02, 0.08, 0.25 * f))
	for i in 5:
		var a = TAU * i / 5.0 - PI / 2.0 + u * 0.6
		_petal(c, R, a, Color(e.col, 0.75 * f))
		_petal(c, R * 0.7, a, Color(1, 0.86, 0.9, 0.55 * f))
	draw_circle(c, R * 0.16, Color(1, 0.85, 0.35, f))
	for i in 12:
		var a = TAU * i / 12.0 + 0.2
		var d = Vector2(cos(a), sin(a))
		var p0 = c + d * R * 0.2
		var p1 = c + d * (R * 0.6 + size.x * 0.5 * _ease_out((u - 0.2) / 0.4))
		if u > 0.2:
			draw_line(p0, p1, Color(1, 0.95, 0.95, 0.8 * f), 2.0, true)
	for i in 24:
		var a = TAU * i / 24.0 + i
		var dist = size.x * 0.6 * _ease_out((u - 0.25) / 0.6) * (0.4 + fmod(i * 0.41, 0.6))
		if u > 0.25:
			_petal(c + Vector2(cos(a), sin(a)) * dist, r.size.x * 0.06, a + time * 3.0, Color(e.col.lightened(0.2), 0.9 * f))

# 화산낙일검: 화면이 노을로 물들고 지는 해처럼 단 한 번 내리긋는다
func _fx_art_sunset(e, u) -> void:
	var r: Rect2 = e.rect
	var f = _fade(u, 0.75)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.55, 0.18, 0.05, 0.45 * _ease_out(u / 0.3) * f))
	var sun_y = lerpf(size.y * 0.05, size.y * 0.55, _ease_out(u / 0.6))
	var sc = Vector2(r.get_center().x, sun_y)
	draw_circle(sc, size.y * 0.32, Color(1.0, 0.55, 0.2, 0.35 * f))
	draw_circle(sc, size.y * 0.22, Color(1.0, 0.75, 0.35, 0.75 * f))
	if u > 0.45:
		var p = _ease_out((u - 0.45) / 0.15)
		var x = r.get_center().x
		var top = Vector2(x - r.size.x * 0.1, -10)
		var bot = top.lerp(Vector2(x + r.size.x * 0.1, size.y + 10), p)
		draw_line(top, bot, Color(1, 0.6, 0.2, 0.9 * f), r.size.x * 0.18, true)
		draw_line(top, bot, Color(1, 1, 0.92, f), r.size.x * 0.06, true)
		if u > 0.6 and u < 0.7:
			draw_rect(Rect2(Vector2.ZERO, size), Color(1, 0.97, 0.9, 0.7 * (1.0 - (u - 0.6) / 0.1)))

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
		if art != "" and has_method("_fx_art_" + art):
			add("art_" + art, dur, {"rect": foe if attack else me, "col": st.get("fxcol", st.col)})
		else:
			match st.type:
				"내공":
					add("qi", 0.7, {"rect": me, "col": Color("#5f8a5a")})
				"경공":
					add("dash", 0.6, {"rect": me})
				"보조":
					add("spark", 0.65, {"rect": me, "col": GOLD})
				_:
					add("slash", 0.6, {"rect": foe, "col": st.col, "ang": randf_range(-0.9, -0.3) if i % 2 == 0 else randf_range(0.3, 0.9)})
		if attack:
			# 베는 순간에 맞춰 피해가 들어간다
			await wait(0.75 if art == "sunset" else 0.28)
			if art == "sunset":
				shake = 16.0
			elif big:
				shake = 9.0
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
	if crit:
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
		add("slash", 0.5, {"rect": me, "col": RED, "ang": randf_range(2.3, 2.8)})
		await wait(0.18)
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
