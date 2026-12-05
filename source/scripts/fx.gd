extends Control
# 행동 연출: 그림 없이 붓 느낌의 선으로 그린다. t가 0→1로 변하며 움직인다.

var kind := "sword"
var t := 0.0:
	set(v):
		t = v
		queue_redraw()

const RED := Color("#a3352a")
const INK := Color("#2a2420")
const GOLD := Color("#c08a2e")
const PLUM := Color("#6e3352")
const JADE := Color("#5f8a5a")
const SKY := Color("#3f7fc4")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var s := size
	var c := s / 2.0
	var r := minf(s.x, s.y) * 0.42
	match kind:
		"sword":
			# 세 번의 검광이 차례로 그어진다
			for i in 3:
				var st := i * 0.22
				var p := clampf((t - st) / 0.3, 0.0, 1.0)
				if p <= 0.0:
					continue
				var fade := 1.0 - clampf((t - st - 0.3) / 0.5, 0.0, 1.0) * 0.7
				var off := Vector2(0, (i - 1) * r * 0.45)
				var a := c + off + Vector2(-r, r * 0.35)
				var b := c + off + Vector2(r, -r * 0.35)
				var e := a.lerp(b, p)
				draw_line(a, e, Color(RED, fade), maxf(2.0, r * 0.08), true)
				draw_line(a, e, Color(1, 0.97, 0.9, fade * 0.9), maxf(1.0, r * 0.025), true)
		"qi":
			# 단전으로 모이는 기운의 소용돌이
			for i in 4:
				var rr := r * (1.0 - i * 0.2) * (1.0 - t * 0.3)
				var start := t * TAU * (1.2 + i * 0.4) + i
				draw_arc(c, rr, start, start + PI * 1.2, 32, Color(GOLD, 0.85 - i * 0.15), maxf(2.0, r * 0.06), true)
			draw_circle(c, r * 0.12 * (0.6 + 0.4 * sin(t * TAU * 2.0)), Color(GOLD, 0.9))
		"quest":
			# 산길을 따라 내려가는 발걸음
			var m1 := c + Vector2(-r, r * 0.6)
			var m2 := c + Vector2(-r * 0.2, -r * 0.6)
			var m3 := c + Vector2(r, r * 0.6)
			draw_polyline(PackedVector2Array([m1, m2, m3]), Color(INK, 0.5), maxf(2.0, r * 0.05), true)
			var p := t
			var pos := m2.lerp(m3, p) if p > 0.0 else m2
			for k in 4:
				var q := clampf(p - k * 0.08, 0.0, 1.0)
				draw_circle(m2.lerp(m3, q) + Vector2(0, -r * 0.08), r * 0.05, Color(RED, 0.25 + 0.2 * k))
			draw_circle(pos + Vector2(0, -r * 0.12), r * 0.1, RED)
		"rest":
			# 찻잔에서 피어오르는 김
			var cup := Rect2(c + Vector2(-r * 0.35, r * 0.1), Vector2(r * 0.7, r * 0.45))
			draw_rect(cup, Color(INK, 0.8), false, maxf(2.0, r * 0.05))
			for i in 3:
				var x0 := c.x + (i - 1) * r * 0.22
				var pts := PackedVector2Array()
				for j in 12:
					var y := c.y - j * r * 0.07 - t * r * 0.2
					pts.append(Vector2(x0 + sin(j * 0.8 + t * 8.0 + i) * r * 0.08, y))
				draw_polyline(pts, Color(SKY, 0.6 * (1.0 - t * 0.5)), maxf(1.5, r * 0.03), true)
		"teach":
			# 스승과 제자, 그 사이를 잇는 기운
			var a := c + Vector2(-r * 0.55, 0)
			var b := c + Vector2(r * 0.55, r * 0.15)
			draw_circle(a, r * 0.22, Color(RED, 0.9))
			draw_circle(b, r * 0.15, Color(INK, 0.8))
			var mid := (a + b) / 2.0 + Vector2(0, -r * 0.5)
			var pts := PackedVector2Array()
			for j in 17:
				var q := j / 16.0 * t
				pts.append(a.lerp(mid, q).lerp(mid.lerp(b, q), q))
			draw_polyline(pts, Color(GOLD, 0.9), maxf(2.0, r * 0.05), true)
		"seclude":
			# 석문이 닫힌다
			var w := r * 0.9
			var h := r * 1.5
			var top := c + Vector2(-w, -h / 2.0)
			draw_rect(Rect2(top, Vector2(w * 2, h)), Color(INK, 0.15))
			var close := clampf(t * 1.4, 0.0, 1.0)
			draw_rect(Rect2(top, Vector2(w * close, h)), Color(PLUM, 0.85))
			draw_rect(Rect2(c + Vector2(w - w * close, -h / 2.0), Vector2(w * close, h)), Color(PLUM, 0.85))
			if close >= 1.0:
				draw_circle(c, r * 0.08, Color(GOLD, (t - 0.7) / 0.3))
		"injured":
			var pulse := 0.7 + 0.3 * sin(t * TAU * 2.0)
			draw_rect(Rect2(c - Vector2(r * 0.12, r * 0.45) * pulse, Vector2(r * 0.24, r * 0.9) * pulse), Color(RED, 0.85))
			draw_rect(Rect2(c - Vector2(r * 0.45, r * 0.12) * pulse, Vector2(r * 0.9, r * 0.24) * pulse), Color(RED, 0.85))
		"skip":
			# 졸음: Z가 떠오른다
			for i in 3:
				var q := clampf(t * 1.3 - i * 0.25, 0.0, 1.0)
				if q <= 0.0:
					continue
				var p := c + Vector2(r * (-0.3 + i * 0.3), r * (0.4 - q * 0.9 - i * 0.15))
				var z := r * (0.12 + i * 0.05)
				draw_polyline(PackedVector2Array([p + Vector2(-z, -z), p + Vector2(z, -z), p + Vector2(-z, z), p + Vector2(z, z)]), Color(SKY, 1.0 - q * 0.6), maxf(2.0, r * 0.04), true)
