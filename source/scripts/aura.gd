extends Control
# 초상 뒤의 기운. 절정부터 보이고, 경지가 높을수록 짙어진다.

var col := Color("#3f7fc4")
var level := 1   # 1 절정 · 2 초절정 · 3 화경 · 4 현경 · 5 자연경
var time := 0.0
var motes := []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	time = randf() * 10.0
	for i in (0 if level < 3 else level * 3):
		motes.append({"x": randf(), "p": randf(), "v": randf_range(0.15, 0.35), "s": randf_range(0.6, 1.2)})

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	time += delta
	queue_redraw()

func _draw() -> void:
	var pad = minf(size.x, size.y) * 0.08
	var inner = Rect2(Vector2(pad, pad), size - Vector2(pad, pad) * 2)
	var pulse = 0.6 + 0.4 * sin(time * (1.6 + level * 0.2))
	var layers = 2 + level
	for i in layers:
		var g = pad * (float(i + 1) / layers)
		var r = inner.grow(g)
		var sb = StyleBoxFlat.new()
		sb.bg_color = Color(col, (0.13 + 0.05 * level) * pulse * (1.0 - float(i) / layers))
		sb.set_corner_radius_all(int(10 + g))
		draw_style_box(sb, r)
	# 맥동하는 테
	var ring = StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = Color(col.lightened(0.2), 0.35 + 0.35 * pulse)
	ring.set_border_width_all(int(maxf(2.0, pad * 0.18)))
	ring.set_corner_radius_all(12)
	draw_style_box(ring, inner.grow(pad * 0.35))
	# 피어오르는 기운 (화경 이상)
	for m in motes:
		var k: float = fmod(m.p + time * m.v, 1.0)
		var x: float = inner.position.x - pad * 0.5 + m.x * (inner.size.x + pad)
		var y: float = inner.end.y + pad * 0.4 - k * (inner.size.y + pad * 1.4)
		var a = sin(k * PI)
		draw_circle(Vector2(x, y), pad * 0.13 * m.s, Color(col.lightened(0.35), 0.7 * a))
