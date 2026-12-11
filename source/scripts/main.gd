extends Control
# 화면 전체. 상태가 바뀌면 render()로 다시 그린다.
# PC(가로)와 모바일(세로) 둘 다: 폭이 넓으면 2단, 좁으면 아래 탭 방식.

const D = preload("res://scripts/data.gd")
const Game = preload("res://scripts/game.gd")
const Loc = preload("res://scripts/loc.gd")
const SETTINGS_PATH := "user://settings.json"

const C_BG := Color("#ece2cc")
const C_PANEL := Color("#f8f2e3")
const C_PANEL2 := Color("#f1e8d4")
const C_INK := Color("#2a2420")
const C_SUB := Color("#7a6d60")
const C_RED := Color("#a3352a")
const C_PLUM := Color("#6e3352")
const C_GOLD := Color("#b8832a")
const C_LINE := Color("#d6c8ad")
const C_GOOD := Color("#3b7448")
const C_BAD := Color("#a3352a")
const REALM_COLORS := ["#8b8f94", "#5f8a5a", "#3f7fc4", "#6e57c9", "#9a4fd6", "#c0558a", "#d9922b", "#b8332a"]

var g = Game.new()
var loc = Loc.new()
var wide = true
var k = 1.0  # 글자 배율 (모바일에서 크게)
var tab = "disciples"
var side_tab = "sect"
var queue: Array = []
var scroll_mem = {}
var on_title = true
var cur = {}  # 지금 보이는 팝업 (자동 테스트용)
var ck_popup = {}  # 저장할 때 "아직 끝나지 않은 팝업"으로 함께 넣을 것 (페이지가 다시 열리면 여기서부터)

var f_body: FontFile
var f_bold: FontFile
var f_title: FontFile

var bg: ColorRect
var bg_art: TextureRect
var watermark: Label
var screen: Control
var overlay: Control
var modal_builder: Callable = Callable()
var toast_box: VBoxContainer

# 비무 상태
var battle = {}
var battle_st = {}
var battle_lines: Array = []
var battle_done = false
# 입문자 뽑기 상태
var recruit = {}
var recruit_open = []
var recruit_msg = ""
var recruit_release = {}
var modal_face := ""

func _pending_str() -> String:
	if on_title:
		return ""
	var arr: Array = []
	if not ck_popup.is_empty():
		arr.append(ck_popup)
	arr.append_array(queue)
	return var_to_str(arr.duplicate(true)) if not arr.is_empty() else ""

# 팝업을 보여 주기 직전: 이 팝업과 남은 팝업을 저장해 둔다
func _checkpoint(p: Dictionary) -> void:
	ck_popup = p
	g.save()
	ck_popup = {}

# 저장 안의 남은 팝업을 다시 꺼낸다 (이어하기)
func _restore_pending() -> bool:
	var txt: String = String(g.s.get("pending", ""))
	if txt == "":
		return false
	var arr = str_to_var(txt)
	if not (arr is Array) or arr.is_empty():
		return false
	queue.clear()
	for x in arr:
		if x is Dictionary:
			queue.append(x)
	return not queue.is_empty()

func _ready() -> void:
	g.pending_fn = _pending_str
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loc.set_lang(_saved_lang())
	_load_fonts()
	bg = ColorRect.new()
	bg.color = C_BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	bg_art = TextureRect.new()
	bg_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg_art.modulate = Color(1, 1, 1, 0.55)
	add_child(bg_art)
	watermark = Label.new()
	watermark.text = "門"
	watermark.add_theme_font_override("font", f_title)
	watermark.add_theme_color_override("font_color", Color(0.45, 0.3, 0.2, 0.06))
	watermark.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	watermark.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	watermark.grow_vertical = Control.GROW_DIRECTION_BEGIN
	watermark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(watermark)
	screen = Control.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(screen)
	overlay = Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay)
	toast_box = VBoxContainer.new()
	toast_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toast_box)
	get_viewport().size_changed.connect(_on_resize)
	_on_resize(true)

func _on_resize(force := false) -> void:
	# 창 비율에 따라 기준(논리) 크기를 정한다.
	# 가로가 긴 PC: 높이 720 기준 / 정사각형에 가까운 폴드·태블릿: 너비 1200 기준 / 세로 폰: 너비 720 기준
	var ws = Vector2(DisplayServer.window_get_size())
	if get_tree().root.size.x > 0:
		ws = Vector2(get_tree().root.size)
	var aspect = ws.x / maxf(1.0, ws.y)
	var w = aspect >= 0.9
	var base: Vector2i
	if not w:
		base = Vector2i(720, int(720.0 / aspect))
	elif aspect >= 1.6:
		base = Vector2i(int(720.0 * aspect), 720)
	else:
		base = Vector2i(1200, int(1200.0 / aspect))
	if get_tree().root.content_scale_size != base:
		get_tree().root.content_scale_size = base
		await get_tree().process_frame
		force = true
	var sz = get_viewport_rect().size
	if w == wide and not force:
		if on_title:
			render()
		return
	wide = w
	k = 1.0 if wide else 1.3
	theme = _make_theme()
	watermark.add_theme_font_size_override("font_size", int(sz.y * 0.42))
	render()
	if modal_builder.is_valid():
		modal_builder.call()

# ---------------------------------------------------------------- 테마와 작은 부품

func fs(x: float) -> int:
	return int(round(x * k))

func _box(c: Color, border: Color = C_LINE, bw := 2, r := 12, pad := 14) -> StyleBoxFlat:
	var sb = StyleBoxFlat.new()
	sb.bg_color = c
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(r)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad * 0.6
	sb.content_margin_bottom = pad * 0.6
	return sb

func _make_theme() -> Theme:
	var th = Theme.new()
	th.default_font = f_body
	th.default_font_size = fs(21)
	th.set_color("font_color", "Label", C_INK)
	th.set_color("font_color", "Button", C_INK)
	th.set_color("font_hover_color", "Button", C_INK)
	th.set_color("font_pressed_color", "Button", C_INK)
	th.set_color("font_focus_color", "Button", C_INK)
	th.set_color("font_disabled_color", "Button", Color(C_SUB, 0.6))
	th.set_stylebox("normal", "Button", _box(C_PANEL, C_LINE, 2, 10, 14))
	th.set_stylebox("hover", "Button", _box(Color("#fffaf0"), Color("#c4b393"), 2, 10, 14))
	th.set_stylebox("pressed", "Button", _box(C_LINE, Color("#c4b393"), 2, 10, 14))
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_stylebox("disabled", "Button", _box(Color(C_PANEL, 0.5), Color(C_LINE, 0.5), 2, 10, 14))
	th.set_stylebox("panel", "PanelContainer", _box(C_PANEL, C_LINE, 2, 14, 16))
	var bgsb = _box(Color("#e2d6bc"), Color("#e2d6bc"), 0, 6, 0)
	bgsb.content_margin_top = 0
	bgsb.content_margin_bottom = 0
	th.set_stylebox("background", "ProgressBar", bgsb)
	var fill = _box(C_RED, C_RED, 0, 6, 0)
	th.set_stylebox("fill", "ProgressBar", fill)
	th.set_constant("separation", "VBoxContainer", fs(10))
	th.set_constant("separation", "HBoxContainer", fs(10))
	th.set_constant("h_separation", "HFlowContainer", fs(8))
	th.set_constant("v_separation", "HFlowContainer", fs(8))
	var sb_v = StyleBoxFlat.new()
	sb_v.bg_color = Color(0, 0, 0, 0)
	th.set_stylebox("scroll", "VScrollBar", sb_v)
	var grab = _box(Color(C_SUB, 0.35), Color(0, 0, 0, 0), 0, 4, 0)
	grab.content_margin_left = 3
	grab.content_margin_right = 3
	th.set_stylebox("grabber", "VScrollBar", grab)
	th.set_stylebox("grabber_highlight", "VScrollBar", grab)
	th.set_stylebox("grabber_pressed", "VScrollBar", grab)
	return th

func L(text: String, size := 21.0, color: Color = C_INK, font: FontFile = null, wrap := true) -> Label:
	var l = Label.new()
	l.text = tr_ui(text)
	l.add_theme_font_size_override("font_size", fs(size))
	l.add_theme_color_override("font_color", color)
	if font:
		l.add_theme_font_override("font", font)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

func B(text: String, cb: Callable, style := "normal", size := 21.0) -> Button:
	var b = Button.new()
	b.text = tr_ui(text)
	b.add_theme_font_size_override("font_size", fs(size))
	b.custom_minimum_size.y = fs(52)
	b.focus_mode = Control.FOCUS_NONE
	match style:
		"primary":
			b.add_theme_stylebox_override("normal", _box(C_RED, Color("#7e241b"), 2, 10, 16))
			b.add_theme_stylebox_override("hover", _box(Color("#b8443a"), Color("#7e241b"), 2, 10, 16))
			b.add_theme_stylebox_override("pressed", _box(Color("#7e241b"), Color("#7e241b"), 2, 10, 16))
			for c in ["font_color", "font_hover_color", "font_pressed_color"]:
				b.add_theme_color_override(c, Color.WHITE)
			b.add_theme_font_override("font", f_bold)
		"plum":
			b.add_theme_stylebox_override("normal", _box(C_PLUM, Color("#4d2238"), 2, 10, 16))
			b.add_theme_stylebox_override("hover", _box(Color("#844467"), Color("#4d2238"), 2, 10, 16))
			b.add_theme_stylebox_override("pressed", _box(Color("#4d2238"), Color("#4d2238"), 2, 10, 16))
			for c in ["font_color", "font_hover_color", "font_pressed_color"]:
				b.add_theme_color_override(c, Color.WHITE)
			b.add_theme_font_override("font", f_bold)
		"selected":
			b.add_theme_stylebox_override("normal", _box(C_INK, C_INK, 2, 10, 12))
			b.add_theme_stylebox_override("hover", _box(C_INK, C_INK, 2, 10, 12))
			b.add_theme_stylebox_override("pressed", _box(C_INK, C_INK, 2, 10, 12))
			for c in ["font_color", "font_hover_color", "font_pressed_color"]:
				b.add_theme_color_override(c, Color("#f8f2e3"))
		"small":
			b.custom_minimum_size.y = fs(46)
	b.pressed.connect(cb)
	return b

# 경지 낙관: 도장처럼 각진 붉은 테. 높은 경지일수록 테가 금빛이고 굵다.
func seal(realm: int, size := 19.0) -> PanelContainer:
	var col = Color(REALM_COLORS[realm])
	var p = PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	var edge = col.darkened(0.35)
	var bw = 2
	if realm >= 5:
		edge = Color("#e2b85a")
		bw = 3
	var sb = _box(col, edge, bw, 4, 10)
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	if realm >= 5:
		sb.shadow_color = Color(Color("#e2b85a"), 0.45)
		sb.shadow_size = int(fs(6))
	p.add_theme_stylebox_override("panel", sb)
	var l = L(D.REALMS[realm], size, Color.WHITE, f_title, false)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.25))
	l.add_theme_constant_override("shadow_offset_y", 1)
	p.add_child(l)
	return p

func chip(text: String, col: Color, filled := false, size := 17.0) -> PanelContainer:
	var p = PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	var sb = _box(col if filled else Color(col, 0.10), Color(col, 0.55), 1, 8, 8)
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	p.add_theme_stylebox_override("panel", sb)
	var l = L(text, size, Color.WHITE if filled else col.darkened(0.15), f_bold, false)
	p.add_child(l)
	return p

func bar(v: float, col: Color, h := 12.0) -> ProgressBar:
	var b = ProgressBar.new()
	b.max_value = 100
	b.value = v
	b.show_percentage = false
	b.custom_minimum_size.y = fs(h)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_stylebox_override("fill", _box(col, col, 0, 6, 0))
	return b

func panel(pad := 16, col: Color = C_PANEL, border: Color = C_LINE) -> PanelContainer:
	var p = PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	p.add_theme_stylebox_override("panel", _box(col, border, 2, 14, fs(pad)))
	return p

func vbox(sep := 10) -> VBoxContainer:
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", fs(sep))
	return v

func hbox(sep := 10) -> HBoxContainer:
	var h = HBoxContainer.new()
	h.add_theme_constant_override("separation", fs(sep))
	return h

func spacer() -> Control:
	var c = Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c

func scroll(key: String, child: Control) -> ScrollContainer:
	var sc = ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(child)
	sc.add_to_group("drag_scroll")
	var v: int = scroll_mem.get(key, 0)
	sc.ready.connect(func():
		await get_tree().process_frame
		if is_instance_valid(sc):
			sc.scroll_vertical = v)
	sc.get_v_scroll_bar().value_changed.connect(func(x): scroll_mem[key] = int(x))
	return sc

func margin(child: Control, m: float) -> MarginContainer:
	var mc = MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + side, fs(m))
	mc.add_child(child)
	return mc

func toast(text: String, col: Color = C_INK) -> void:
	var p = panel(12, Color(C_INK, 0.92), C_INK)
	var l = L(text, 19, Color("#f8f2e3"), f_bold, false)
	p.add_child(l)
	toast_box.add_child(p)
	toast_box.position.y = fs(16)
	var tw = create_tween()
	tw.tween_interval(1.8)
	tw.tween_property(p, "modulate:a", 0.0, 0.4)
	tw.tween_callback(p.queue_free)

# ---------------------------------------------------------------- 그리기

func render() -> void:
	for c in screen.get_children():
		c.queue_free()
	watermark.visible = false
	bg_art.visible = not on_title
	bg_art.texture = load("res://art/bg_wide.jpg" if wide else "res://art/bg_tall.jpg")
	if on_title:
		_render_title()
		return
	var root = vbox(12)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mc = margin(root, 18 if wide else 14)
	mc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(mc)
	root.add_child(_top_bar())
	if wide:
		var body = hbox(16)
		body.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var left = vbox(10)
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left.size_flags_stretch_ratio = 1.25
		left.add_child(_section_title("제자", "%d/%d명 · 문주 포함 %d명" % [g.disciple_count(), g.capacity(), g.s.disciples.size()]))
		left.add_child(scroll("disc", _disciples_list()))
		left.add_child(_month_button())
		body.add_child(left)
		var right = vbox(10)
		right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tabs = hbox(8)
		for tb in [["sect", "문파"], ["library", "장경각"], ["log", "기록"]]:
			var id: String = tb[0]
			var b = B(tb[1], _go_side.bind(id), "selected" if side_tab == id else "normal")
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			tabs.add_child(b)
		right.add_child(tabs)
		right.add_child(scroll("side_" + side_tab, _tab_content(side_tab)))
		body.add_child(right)
		root.add_child(body)
	else:
		var content = scroll("n_" + tab, _tab_content(tab))
		root.add_child(content)
		if tab == "disciples":
			root.add_child(_month_button())
		var nav = hbox(8)
		for tb in [["disciples", "제자"], ["sect", "문파"], ["library", "장경각"], ["log", "기록"]]:
			var id: String = tb[0]
			var b = B(tb[1], _go_tab.bind(id), "selected" if tab == id else "normal", 20)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.custom_minimum_size.x = 0
			nav.add_child(b)
		root.add_child(nav)

func _tab_content(id: String) -> Control:
	match id:
		"disciples":
			var v = vbox(10)
			v.add_child(_section_title("제자", "%d/%d명" % [g.disciple_count(), g.capacity()]))
			v.add_child(_disciples_list())
			return v
		"sect":
			return _sect_view()
		"library":
			return _library_view()
		"log":
			return _log_view()
	return Control.new()

func _section_title(t: String, sub := "") -> Control:
	var h = hbox(10)
	h.add_child(L(t, 26, C_INK, f_title, false))
	if sub != "":
		var s = L(sub, 18, C_SUB, null, false)
		s.size_flags_vertical = Control.SIZE_SHRINK_END
		h.add_child(s)
	return h

func _top_bar() -> Control:
	var p = panel(12, C_PANEL2)
	var flow = HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", fs(16))
	flow.add_theme_constant_override("v_separation", fs(6))
	p.add_child(flow)
	var title = L("華山派", 28, C_RED, f_title, false)
	flow.add_child(title)
	flow.add_child(_stat("", g.date_text(), C_INK))
	flow.add_child(_stat("은자", "%d냥" % g.s.money, C_GOLD if g.s.money >= 0 else C_BAD))
	if not g.s.flags.get("debt_done", false):
		var left = 12 - g.s.month + (1 if g.s.year == 1 else 0)
		flow.add_child(_stat("빚", "%d냥 · %d개월 남음" % [g.s.debt, maxi(0, left)], C_BAD))
	else:
		var champ = int(g.s.flags.get("champion_count", 0))
		flow.add_child(_stat("목표", "%d년 12월 비무대회" % g.tour_year() + (" · 우승 %d회" % champ if champ > 0 else ""), C_PLUM))
	flow.add_child(_stat("명성", str(g.s.rep), C_PLUM))
	flow.add_child(_stat("영약", str(g.s.elixir), C_GOOD))
	return p

func _stat(label: String, val: String, col: Color) -> Control:
	var h = hbox(6)
	if label != "":
		var l = L(label, 17, C_SUB, null, false)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(l)
	var v = L(val, 21, col, f_bold, false)
	h.add_child(v)
	return h

func _month_button() -> Control:
	var b = B("한 달 보내기", _end_month, "primary", 24)
	b.custom_minimum_size.y = fs(64)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b

# ---------------------------------------------------------------- 제자

func _disciples_list() -> Control:
	var v = vbox(12)
	for d in g.s.disciples:
		v.add_child(_disciple_card(d))
	if g.disciple_count() < g.capacity():
		var hint = L("산문을 열어 새 제자를 받을 수 있다. (문파 탭)", 17, C_SUB)
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(hint)
	return v

# 경지별 카드 테두리: 나무 → 청동 → 은 → 금 → 빛나는 금
const FRAME := [["#c9b48f", 1, 0], ["#b69a6a", 2, 0], ["#a8743a", 2, 0], ["#8e9aa6", 3, 0], ["#aab6c2", 3, 4], ["#c9a03a", 3, 8], ["#e0b54a", 4, 12], ["#f0c860", 4, 18]]

func _disciple_card(d: Dictionary) -> Control:
	var rcol = Color(D.RARITY[int(d.rarity)].color)
	var p = panel(14, C_PANEL, C_LINE)
	var fr: Array = FRAME[int(d.realm)]
	var fsb: StyleBoxFlat = p.get_theme_stylebox("panel").duplicate()
	fsb.border_color = Color(fr[0])
	fsb.set_border_width_all(int(fr[1]))
	if int(fr[2]) > 0:
		fsb.shadow_color = Color(Color(fr[0]), 0.35 if int(d.realm) < 7 else 0.5)
		fsb.shadow_size = int(fs(fr[2]))
	p.add_theme_stylebox_override("panel", fsb)
	var v = vbox(8)
	p.add_child(v)
	var head = hbox(14)
	head.add_child(_portrait(d, 84 if wide else 96))
	var info = vbox(8)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(info)
	v.add_child(head)
	# 이름 줄
	var top = hbox(8)
	var name_btn = Button.new()
	name_btn.text = tr_ui(d.name) + (("  " + tr_ui("문주")) if d.master and loc.lang == "ko" else "")
	name_btn.flat = true
	name_btn.focus_mode = Control.FOCUS_NONE
	name_btn.add_theme_font_override("font", f_title)
	name_btn.add_theme_font_size_override("font_size", fs(25))
	name_btn.add_theme_color_override("font_color", C_RED if d.master else C_INK)
	name_btn.add_theme_color_override("font_hover_color", C_RED)
	for st in ["normal", "hover", "pressed"]:
		name_btn.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	name_btn.pressed.connect(func(): _show_detail(d))
	top.add_child(name_btn)
	top.add_child(spacer())
	top.add_child(seal(int(d.realm), 19))
	info.add_child(top)
	# 정보 줄
	var flow = HFlowContainer.new()
	if not d.master:
		flow.add_child(chip(D.RARITY[int(d.rarity)].name, rcol))
		flow.add_child(chip("그릇 · %s" % D.REALMS[g.cap_of(d)], rcol, g.at_cap(d)))
	elif loc.lang != "ko":
		flow.add_child(chip("문주", C_RED, true))
	if d.trait != "":
		flow.add_child(chip(d.trait, C_SUB))
	flow.add_child(chip("무력 %d" % g.power(d), C_INK))
	flow.add_child(_sword_button(d))  # 검 그림이 단계마다 달라서 이름 칩은 상세 화면에만
	if float(d.fatigue) >= 30:
		flow.add_child(chip("피로 %d" % int(d.fatigue), C_BAD if float(d.fatigue) >= 70 else C_GOLD))
	if float(d.mind) >= 30:
		flow.add_child(chip("심마 %d" % int(d.mind), C_BAD if float(d.mind) >= 60 else C_PLUM))
	if int(d.injury) > 0:
		flow.add_child(chip("부상 %d개월" % int(d.injury), C_BAD, true))
	if d.enlightened:
		flow.add_child(chip("깨달음", C_GOOD, true))
	if d.get("secret_known", false):
		flow.add_child(chip(Game.SECRETS[d.secret], C_PLUM, true))
	if d.get("heir", false):
		flow.add_child(chip("소문주", C_RED, true))
	info.add_child(flow)
	# 수련도
	var ph = hbox(10)
	ph.add_child(L("수련도", 17, C_SUB, null, false))
	var full = float(d.prog) >= 100.0
	var capped: bool = g.at_cap(d) and full
	ph.add_child(bar(float(d.prog), C_SUB if capped else (C_GOLD if full else C_RED), 12))
	if capped:
		ph.add_child(L("그릇의 끝", 17, rcol.darkened(0.15), f_bold, false))
	else:
		ph.add_child(L("%d%%" % int(d.prog), 17, C_GOLD if full else C_SUB, f_bold, false))
	info.add_child(ph)
	# 돌파
	if g.can_break(d):
		var nb = B("%s 돌파 도전" % D.REALMS[int(d.realm) + 1], func(): _show_break(d), "plum")
		nb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(nb)
	# 행동
	if int(d.seclude) > 0:
		v.add_child(L("폐관 수련 중 · %d개월 남음" % int(d.seclude), 19, C_PLUM, f_bold))
	elif int(d.injury) > 0:
		v.add_child(L("부상 치료 중이라 이번 달은 쉰다.", 19, C_BAD))
	else:
		var acts = hbox(6)
		for a in g.allowed_actions(d):
			var aid: String = a
			var b = B(D.ACTIONS[aid].name, func(): _set_action(d, aid), "selected" if d.action == aid else "small", 16 if loc.lang == "en" and not wide else 19)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.custom_minimum_size.x = 0
			b.tooltip_text = tr_ui(D.ACTIONS[aid].desc)
			acts.add_child(b)
		v.add_child(acts)
		v.add_child(L(D.ACTIONS[d.action].desc if g.allowed_actions(d).has(d.action) else "", 16, C_SUB))
	return p

# 등급별 그릇 한 줄: "그릇 · 평범 일류 · 무가 절정 · 기재 화경 · 천골 자연경"
func cap_line() -> String:
	var parts = []
	for r in D.RARITY:
		parts.append("%s %s" % [r.id, D.REALMS[int(r.cap)]])
	return "그릇 · " + " · ".join(parts)

func _set_action(d: Dictionary, a: String) -> void:
	if a == "seclude":
		modal("폐관 수련", "%s이(가) 3개월 동안 폐관에 들어간다.\n\n그동안 의뢰나 지도를 할 수 없다. 폐관을 마치면 깨달음을 얻어, 다음 경지의 벽을 넘을 수 있다." % d.name,
			[["폐관에 든다", _confirm_seclude.bind(d), "plum"], ["그만둔다", close_modal, "normal"]])
		return
	d.action = a
	render()

func _show_detail(d: Dictionary) -> void:
	var c = vbox(8)
	var pt = _portrait(d, 200, true)
	pt.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	c.add_child(pt)
	var info = HFlowContainer.new()
	info.add_child(seal(int(d.realm), 17))
	if not d.master:
		info.add_child(chip(D.RARITY[int(d.rarity)].name, Color(D.RARITY[int(d.rarity)].color)))
		info.add_child(chip("그릇 · %s" % D.REALMS[g.cap_of(d)], Color(D.RARITY[int(d.rarity)].color), g.at_cap(d)))
	info.add_child(chip("%d세" % int(d.age), C_SUB))
	info.add_child(chip("무력 %d" % g.power(d), C_INK))
	c.add_child(info)
	c.add_child(_weapon_box(d))
	c.add_child(_stat_row("근골", int(d.bone), "검법 수련 속도"))
	c.add_child(_stat_row("오성", int(d.wit), "운기 속도, 깨달음, 돌파 확률"))
	if d.trait != "":
		c.add_child(L("성격 · %s: %s" % [d.trait, D.TRAITS[d.trait].desc], 18, C_INK))
	if d.get("secret_known", false):
		c.add_child(L("사연 · %s" % Game.SECRETS[d.secret], 18, C_PLUM, f_bold))
	elif d.get("secret", "") != "":
		c.add_child(L("사연 · 어딘가 숨기는 것이 있는 듯하다…", 17, C_SUB))
	if not d.master:
		if g.at_cap(d):
			c.add_child(L("그릇의 끝에 닿았다. 타고난 그릇은 %s까지라, 수련을 해도 경지가 더 오르지 않는다. 무공 숙련은 계속 오른다." % D.REALMS[g.cap_of(d)], 17, C_BAD))
		else:
			c.add_child(L("타고난 그릇 · %s까지 오를 수 있다." % D.REALMS[g.cap_of(d)], 17, C_SUB))
	c.add_child(L("피로 %d · 심마 %d · 수련도 %d%%" % [int(d.fatigue), int(d.mind), int(d.prog)], 18, C_SUB))
	c.add_child(L("익힌 무공", 21, C_INK, f_bold))
	if d.arts.is_empty():
		c.add_child(L("아직 없다. 검법이나 운기 수련을 하면 장경각의 무공을 익힌다.", 17, C_SUB))
	for a in D.ART_ORDER:
		if d.arts.has(a):
			var h = hbox(8)
			var nl = L(a, 18, C_INK, f_bold, false)
			nl.custom_minimum_size.x = fs(110)
			h.add_child(nl)
			h.add_child(chip(D.ARTS[a].grade, Color(D.GRADE_COLOR[D.ARTS[a].grade])))
			h.add_child(bar(float(d.arts[a]), Color(D.GRADE_COLOR[D.ARTS[a].grade]), 10))
			h.add_child(L("%d" % int(d.arts[a]), 17, C_SUB, null, false))
			c.add_child(h)
	var btns = [["닫기", close_modal, "normal"]]
	if not d.master:
		var why: String = g.release_block(d)
		if why == "":
			btns = [["하산시키기", _ask_send_down.bind(d), "small"], ["파문", _ask_expel.bind(d), "small"], ["닫기", close_modal, "normal"]]
		elif not d.get("heir", false):
			c.add_child(L(why, 16, C_SUB))
	modal(d.name, "", btns, c)

# 내보내기 두 갈래: 하산(외문 제자로 정 있게) / 파문(바로 내쫓음)
func _ask_send_down(d: Dictionary) -> void:
	var job: Array = g.outer_job(int(d.realm))
	var txt = "%s을(를) 하산시킨다.\n\n산을 내려가 %s 일을 하며 외문 제자로 남는다. 매달 은자 %d냥과 가끔 명성을 보내온다. (외문 제자는 %d명까지 소식을 보내온다)\n\n한번 내려간 제자는 다시 돌아오지 않는다." % [d.name, job[1], int(D.OUTER_MONEY[int(d.realm)]), D.OUTER_MAX]
	modal("하산", txt, [["하산시킨다", _do_send_down.bind(d), "primary"], ["그만둔다", _show_detail.bind(d), "normal"]])

func _do_send_down(d: Dictionary) -> void:
	var err: String = g.send_down(int(d.id))
	if err != "":
		toast(err)
		close_modal()
		return
	render()
	modal_face = String(d.get("face", ""))
	modal("하산", "%s이(가) 화산에 세 번 절을 올리고 산을 내려갔다.\n\n「어디에 있든 화산의 제자입니다.」\n\n(외문 제자 · %s)" % [d.name, g.outer_job(int(d.realm))[1]], [["잘 가거라", close_modal, "primary"]], null, false, null)

func _ask_expel(d: Dictionary) -> void:
	var txt = "%s을(를) 파문한다.\n\n자리는 바로 비지만, 명성이 %d 깎이고 남은 제자들의 마음이 흔들린다(심마 +%d).\n\n파문당한 제자는 화산을 원망하며 떠난다. 언젠가 다른 모습으로 다시 마주칠지도 모른다." % [d.name, D.EXPEL_REP, int(D.EXPEL_MIND)]
	modal("파문", txt, [["파문한다", _do_expel.bind(d), "plum"], ["그만둔다", _show_detail.bind(d), "normal"]])

func _do_expel(d: Dictionary) -> void:
	var err: String = g.expel(int(d.id))
	if err != "":
		toast(err)
		close_modal()
		return
	render()
	_flash(Color(0.6, 0.1, 0.08, 0.35))
	modal_face = String(d.get("face", ""))
	modal("파문", "%s의 이름이 화산의 명부에서 지워졌다.\n\n산문을 나서던 그가 한 번 돌아보았다. 눈빛이 차가웠다." % d.name, [["확인", close_modal, "normal"]])

# 시설 화면: 하산한 외문 제자 목록과 파문한 제자
func _outer_panel() -> Control:
	var op = panel(14, C_PANEL, Color(C_GOOD, 0.45))
	var ov = vbox(6)
	op.add_child(ov)
	var th = hbox(8)
	th.add_child(L("외문 제자", 23, C_GOOD, f_title, false))
	th.add_child(L("매달 은자 +%d" % g.outer_income(), 17, C_SUB))
	ov.add_child(th)
	ov.add_child(L("하산한 제자들이 산 아래에서 일하며 소식을 보내온다. (%d/%d명)" % [g.outer().size(), D.OUTER_MAX], 16, C_SUB))
	for i in range(g.outer().size() - 1, -1, -1):
		var o: Dictionary = g.outer()[i]
		var h = hbox(8)
		if String(o.get("face", "")) != "":
			h.add_child(_face_rect(o.face, 44, Color(D.RARITY[int(o.rarity)].color)))
		var nv = vbox(2)
		nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nv.add_child(L("%s · %s" % [tr_ui(o.name), tr_ui(D.REALMS[int(o.realm)])], 18, C_INK, f_bold))
		nv.add_child(L("%s · 매달 은자 %d냥 · 지금까지 %d냥" % [o.job, g.outer_money(o), int(o.get("sent", 0))], 15, C_SUB))
		h.add_child(nv)
		ov.add_child(h)
	if not g.expelled().is_empty():
		var names = []
		for e in g.expelled():
			names.append(tr_ui(e.name))
		ov.add_child(L("파문한 제자 · %s" % ", ".join(names), 15, C_BAD))
	return op

func _forge(d: Dictionary) -> void:
	var err: String = g.forge(d)
	if err != "":
		toast(err)
		return
	render()
	var w := int(d.weapon)
	var c = vbox(8)
	var holder = Control.new()
	holder.custom_minimum_size = Vector2(0, fs(150))
	var sr = _sword_rect(w, 150)
	sr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(sr)
	c.add_child(holder)
	c.add_child(L("%s · 무력 +%d%%" % [Game.WEAPONS[w].name, int(round((float(Game.WEAPONS[w].mult) - 1.0) * 100))], 21, C_GOLD, f_bold))
	modal("검을 벼렸다", "%s의 검이 「%s」으로 다시 태어났다." % [d.name, Game.WEAPONS[w].name], [["확인", func(): _show_detail(d), "primary"]], c)
	_flash(Color(1.0, 0.85, 0.5, 0.35))
	# 새 검이 빛나며 들어온다
	sr.pivot_offset = Vector2(fs(360), fs(75))
	sr.modulate = Color(2.2, 2.0, 1.6, 0.0)
	sr.scale = Vector2(0.85, 0.85)
	var tw = create_tween().set_parallel(true)
	tw.tween_property(sr, "modulate", Color.WHITE, 0.9).set_trans(Tween.TRANS_SINE)
	tw.tween_property(sr, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

# 병기 그림 (art/weapons/w0~5.webp, 2026-12-10 사용자가 뽑아 준 그림)
func _sword_rect(i: int, h: float, dim := false) -> TextureRect:
	var tr = TextureRect.new()
	tr.texture = load("res://art/weapons/w%d.webp" % clampi(i, 0, Game.WEAPONS.size() - 1))
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(0, fs(h))
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if dim:
		tr.modulate = Color(1, 1, 1, 0.45)
	return tr

# 제자 카드의 작은 검: 누르면 상세(병기)로
func _sword_button(d: Dictionary) -> Control:
	var b = Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.custom_minimum_size = Vector2(fs(92), fs(26))
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.tooltip_text = tr_ui(Game.WEAPONS[int(d.get("weapon", 0))].name)
	var tr = _sword_rect(int(d.get("weapon", 0)), 26)
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(tr)
	b.pressed.connect(func(): _show_detail(d))
	return b

# 상세 화면의 병기 칸: 지금 검 그림, 다음 검(흐리게)과 벼리기 버튼
func _weapon_box(d: Dictionary) -> Control:
	var w := int(d.get("weapon", 0))
	var p = panel(12, C_PANEL2, Color(C_GOLD, 0.6))
	var v = vbox(6)
	p.add_child(v)
	var top = hbox(8)
	top.add_child(L("병기", 20, C_INK, f_bold, false))
	top.add_child(chip(Game.WEAPONS[w].name, C_GOLD))
	top.add_child(spacer())
	if w > 0:
		top.add_child(L("무력 +%d%%" % int(round((float(Game.WEAPONS[w].mult) - 1.0) * 100)), 17, C_GOLD, f_bold, false))
	v.add_child(top)
	v.add_child(_sword_rect(w, 64))
	var nx: Dictionary = g.forge_info(d)
	if nx.is_empty():
		v.add_child(L("더 벼릴 수 없다.", 15, C_SUB))
		return p
	var nh = hbox(8)
	nh.add_child(L("다음 검", 15, C_SUB, null, false))
	var nr = _sword_rect(w + 1, 40, true)
	nr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nh.add_child(nr)
	v.add_child(nh)
	var lbl = "검을 벼린다 → %s (무력 +%d%%) · %d냥" % [nx.name, int(round((float(nx.mult) - 1.0) * 100)), int(nx.cost)]
	if int(nx.ore) > 0:
		lbl = tr_ui(lbl) + " " + tr_ui("· 현철 %d" % int(nx.ore))
	var fb = B(lbl, func(): _forge(d), "small", 16)
	fb.disabled = g.s.money < int(nx.cost) or int(g.s.get("ore", 0)) < int(nx.ore)
	v.add_child(fb)
	v.add_child(L("가진 현철 %d개 · 일류 이상 제자가 의뢰를 하면 가끔 얻는다." % int(g.s.get("ore", 0)), 15, C_SUB))
	return p

func _brew() -> void:
	var err: String = g.brew()
	if err != "":
		toast(err)
		return
	render()
	toast("영약 한 알을 지었다. (영약 %d)" % g.s.elixir)

func _stat_row(nm: String, v: int, desc: String) -> Control:
	var h = hbox(8)
	var l = L(nm, 19, C_INK, f_bold, false)
	l.custom_minimum_size.x = fs(56)
	h.add_child(l)
	var dots = ""
	for i in 10:
		dots += "●" if i < v else "○"
	h.add_child(L(dots, 17, C_RED, null, false))
	h.add_child(L(desc, 15, C_SUB))
	return h

# ---------------------------------------------------------------- 돌파

func _show_break(d: Dictionary) -> void:
	var next: String = D.REALMS[int(d.realm) + 1]
	var reason: String = g.break_block_reason(d)
	if reason != "":
		modal("%s의 벽" % next, reason, [["알겠다", close_modal, "normal"]])
		return
	var c1 = g.break_chance(d, false)
	var text = "%s이(가) %s의 벽 앞에 섰다.\n\n성공 확률 %d%%\n(오성이 높을수록 오르고, 심마와 피로가 쌓이면 내려간다)\n\n실패하면 수련도가 60으로 떨어지고, 주화입마에 빠질 수 있다." % [d.name, next, int(c1 * 100)]
	var btns = [["돌파한다", func(): _do_break(d, false), "plum"]]
	if g.s.elixir > 0:
		var c2 = g.break_chance(d, true)
		btns.append(["영약을 쓰고 돌파 (%d%%)" % int(c2 * 100), func(): _do_break(d, true), "primary"])
	btns.append(["다음에", close_modal, "normal"])
	modal("%s 돌파" % next, text, btns)

func _do_break(d: Dictionary, elixir: bool) -> void:
	var target = int(d.realm) + 1
	var r: Dictionary = g.try_break(d, elixir)
	await _break_cinematic(d, target, r.ok)
	render()
	modal_face = _portrait_key(d)
	modal(r.title, r.text, [["확인", close_modal, "primary"]])

const BreakFX = preload("res://scripts/break_fx.gd")
const BREAK_DUR := [0.0, 1.3, 1.5, 2.0, 2.6, 3.2, 3.8, 5.6]
const BREAK_LINE := {5: "늙은 몸에 봄이 돌아온다.", 6: "검이 손이 아니라 마음에서 나간다.", 7: "쥐지 않으니, 모든 것이 손안에 있다."}
var break_skip := false

func _break_cinematic(d: Dictionary, tier: int, ok: bool) -> void:
	break_skip = false
	tier = clampi(tier, 1, 7)
	for ch in overlay.get_children():
		ch.queue_free()
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var sz = get_viewport_rect().size
	var rc = Color(REALM_COLORS[tier])
	# 자연경: 색이 빠졌다가 돌아온다
	var desat: ColorRect = null
	if tier >= 7:
		desat = ColorRect.new()
		desat.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var sh = Shader.new()
		sh.code = "shader_type canvas_item;\nuniform sampler2D screen_tex : hint_screen_texture, filter_linear;\nuniform float amount = 0.0;\nvoid fragment(){ vec4 c = texture(screen_tex, SCREEN_UV); float g = dot(c.rgb, vec3(0.299,0.587,0.114)); COLOR = vec4(mix(c.rgb, vec3(g) * vec3(1.02, 0.98, 0.92), amount), 1.0); }"
		var mat = ShaderMaterial.new()
		mat.shader = sh
		desat.material = mat
		overlay.add_child(desat)
	var dim = ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim_a = 0.3 if tier <= 2 else (0.62 if tier <= 4 else (0.78 if tier <= 6 else 0.62))
	dim.color = Color(0.1, 0.07, 0.05, 0.0)
	overlay.add_child(dim)
	# 초상
	var psize = minf(sz.x, sz.y) * (0.2 if tier <= 2 else 0.34)
	var holder = Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(holder)
	var face = _face_rect(_portrait_key(d), psize / k, rc)
	face.size = Vector2(psize, psize)
	face.position = sz / 2.0 - Vector2(psize, psize) / 2.0 - Vector2(0, psize * 0.25)
	face.pivot_offset = Vector2(psize, psize) / 2.0
	face.scale = Vector2(0.7, 0.7)
	face.modulate.a = 0.0
	holder.add_child(face)
	var fxn = BreakFX.new()
	fxn.tier = tier
	fxn.ok = ok
	fxn.col = rc
	var fsz = minf(sz.x, sz.y) * (0.75 if tier <= 2 else 1.1)
	fxn.size = Vector2(fsz, fsz)
	fxn.position = face.position + Vector2(psize, psize) / 2.0 - Vector2(fsz, fsz) / 2.0
	holder.add_child(fxn)
	# 경지 이름
	var title = L(D.REALMS[tier] if ok else "돌파 실패", [0, 54, 60, 72, 80, 92, 100, 112][tier] if ok else 60, rc if ok else C_BAD, f_title, false)
	title.add_theme_color_override("font_outline_color", Color(0.98, 0.94, 0.86))
	title.add_theme_constant_override("outline_size", fs(8))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size = Vector2(sz.x, fs(140))
	title.position = Vector2(0, face.position.y + psize + fs(16))
	title.pivot_offset = title.size / 2.0
	title.modulate.a = 0.0
	holder.add_child(title)
	var sub: Label = null
	if ok and BREAK_LINE.has(tier):
		sub = L(BREAK_LINE[tier], 26, Color(0.98, 0.94, 0.86), f_title, false)
		sub.add_theme_color_override("font_outline_color", Color(0.16, 0.1, 0.07, 0.9))
		sub.add_theme_constant_override("outline_size", fs(8))
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub.size = Vector2(sz.x, fs(50))
		sub.position = Vector2(0, title.position.y + fs(130))
		sub.modulate.a = 0.0
		holder.add_child(sub)
	var who = L("%s, %s의 벽 앞에 서다" % [d.name, D.REALMS[tier]], 22, Color(0.98, 0.94, 0.86), f_bold, false)
	who.add_theme_color_override("font_outline_color", Color(0.16, 0.1, 0.07, 0.9))
	who.add_theme_constant_override("outline_size", fs(8))
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	who.size = Vector2(sz.x, fs(40))
	who.position = Vector2(0, face.position.y - fs(60))
	who.modulate.a = 0.0
	holder.add_child(who)
	var skip = Button.new()
	skip.flat = true
	skip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for st in ["normal", "hover", "pressed", "focus"]:
		skip.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	skip.pressed.connect(func(): break_skip = true)
	overlay.add_child(skip)
	var dur: float = BREAK_DUR[tier]
	var t := 0.0
	var burst_done := false
	while t < dur and not break_skip:
		await get_tree().process_frame
		t += get_process_delta_time()
		var u := clampf(t / dur, 0.0, 1.0)
		fxn.t = u
		dim.color.a = dim_a * clampf(u / 0.15, 0.0, 1.0)
		face.modulate.a = clampf(u / 0.12, 0.0, 1.0)
		who.modulate.a = clampf(u / 0.12, 0.0, 1.0) * (1.0 - clampf((u - BreakFX.BURST) / 0.1, 0.0, 1.0))
		if u < BreakFX.BURST:
			var s0 = 0.7 + 0.3 * u / BreakFX.BURST
			face.scale = Vector2(s0, s0)
		if desat:
			var amt = clampf(u / 0.35, 0.0, 1.0) * (1.0 - clampf((u - 0.55) / 0.4, 0.0, 1.0))
			(desat.material as ShaderMaterial).set_shader_parameter("amount", amt)
		if u >= BreakFX.BURST and not burst_done:
			burst_done = true
			_flash(Color(rc.lightened(0.4), 0.55) if ok else Color(C_BAD, 0.4))
			if ok:
				face.scale = Vector2(1.12, 1.12)
				create_tween().tween_property(face, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			else:
				var gray = create_tween()
				gray.tween_property(face, "modulate", Color(0.75, 0.55, 0.5, 1.0), 0.4)
			title.scale = Vector2(2.2, 2.2)
			var tw = create_tween().set_parallel()
			tw.tween_property(title, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
			tw.tween_property(title, "modulate:a", 1.0, 0.15)
			if sub:
				create_tween().tween_property(sub, "modulate:a", 1.0, 0.6).set_delay(0.5)
			if tier >= 5 or not ok:
				_shake(holder, fs(10) if ok else fs(6))
	if desat:
		(desat.material as ShaderMaterial).set_shader_parameter("amount", 0.0)
	if break_skip and not burst_done:
		_flash(Color(rc.lightened(0.4), 0.5) if ok else Color(C_BAD, 0.4))
	elif not break_skip:
		await get_tree().create_timer(0.35).timeout
	for ch in overlay.get_children():
		ch.queue_free()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _shake(n: Control, amp: float) -> void:
	var base = n.position
	var tw = create_tween()
	for i in 7:
		var a = amp * (1.0 - i / 7.0)
		tw.tween_property(n, "position", base + Vector2(randf_range(-a, a), randf_range(-a, a)), 0.04)
	tw.tween_property(n, "position", base, 0.05)

func _flash(col: Color) -> void:
	var f = ColorRect.new()
	f.color = col
	f.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(f)
	var tw = create_tween()
	tw.tween_property(f, "modulate:a", 0.0, 0.7)
	tw.tween_callback(f.queue_free)

# ---------------------------------------------------------------- 문파

func _sect_view() -> Control:
	var v = vbox(14)
	if not g.s.flags.get("debt_done", false):
		var p = panel(14)
		var pv = vbox(8)
		p.add_child(pv)
		pv.add_child(L("빚 문서", 23, C_BAD, f_title))
		pv.add_child(L("남은 빚 %d냥 · 기한 1년 12월 말\n기한까지 못 갚으면 문파가 문을 닫는다. 12월이 끝날 때 가진 은자로 자동으로 갚는다." % g.s.debt, 18, C_INK))
		var h = hbox(8)
		var b1 = B("50냥 갚기", func(): _pay(50), "small")
		var b2 = B("가진 만큼 갚기", func(): _pay(99999), "small")
		b1.disabled = g.s.money <= 0
		b2.disabled = g.s.money <= 0
		b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(b1)
		h.add_child(b2)
		pv.add_child(h)
		v.add_child(p)
	# 산문 개방
	var gp = panel(14, C_PANEL, Color(C_PLUM, 0.5))
	var gv = vbox(8)
	gp.add_child(gv)
	gv.add_child(L("산문 개방 · 입문자 뽑기", 23, C_PLUM, f_title))
	var rates: Array = g.rarity_rates()
	var rt = ""
	for i in 4:
		rt += "%s %d%%   " % [D.RARITY[i].id, int(round(rates[i] * 100))]
	gv.add_child(L("은자 %d냥 · 한 달에 한 번 · 후보 셋 중 한 명을 받는다.\n명성이 높을수록 좋은 아이가 찾아온다." % D.RECRUIT_COST, 17, C_SUB))
	gv.add_child(L(rt, 17, C_INK, f_bold))
	gv.add_child(L(cap_line(), 15, C_SUB))
	var ih = hbox(8)
	ih.add_child(L("인연", 17, C_SUB, null, false))
	ih.add_child(bar(float(g.s.pity) / D.PITY_MAX * 100.0, C_PLUM, 10))
	ih.add_child(L("%d/%d" % [g.s.pity, D.PITY_MAX], 17, C_PLUM, f_bold, false))
	gv.add_child(ih)
	gv.add_child(L("인연이 가득 차면 기재 이상이 반드시 찾아온다.", 15, C_SUB))
	var why: String = g.can_open_gate()
	var room = g.disciple_count() < g.capacity()
	var gb = B("산문 열기 (%d냥)" % D.RECRUIT_COST if why == "" else why, _open_gate, "plum")
	gb.disabled = why != ""
	gv.add_child(gb)
	if not room:
		gv.add_child(L("숙소가 가득 찼다 (%d/%d). 숙소를 늘려야 받을 수 있다." % [g.disciple_count(), g.capacity()], 16, C_BAD))
	for wc in g.waiting():
		gv.add_child(L("객잔에서 기다리는 아이 · %s (%s) · %d개월 남음" % [wc.name, D.RARITY[int(wc.rarity)].name, maxi(0, int(wc.until) - g.t())], 16, C_PLUM))
	v.add_child(gp)
	if not g.outer().is_empty() or not g.expelled().is_empty():
		v.add_child(_outer_panel())
	# 시설
	v.add_child(_section_title("시설", "매달 유지비 %d냥 (녹봉 포함)" % g.upkeep()))
	for name in D.FACILITY_ORDER:
		var lv = int(g.s.fac[name])
		var fp = panel(12)
		var fv = vbox(6)
		fp.add_child(fv)
		var th = hbox(8)
		th.add_child(L(name, 21, C_INK, f_bold, false))
		th.add_child(L(g.fac_text(name, lv), 17, C_SUB))
		fv.add_child(th)
		fv.add_child(L(D.FACILITIES[name].desc, 16, C_SUB))
		fv.add_child(bar(lv * 100.0 / D.FAC_MAX, C_GOLD, 8))
		if lv < D.FAC_MAX:
			var cost: int = g.fac_cost(name)
			var nm: String = name
			var ub = B("확장 · %d냥 → %s" % [cost, g.fac_text(name, lv + 1)], func(): _upgrade(nm), "small", 18)
			ub.disabled = g.s.money < cost
			fv.add_child(ub)
		else:
			fv.add_child(L("최고 단계", 16, C_GOOD, f_bold))
		if name == "약방" and lv >= 3:
			var brew_why: String = g.can_brew()
			var bb = B("영약 조제 · %d냥 (한 달에 한 번)" % g.elixir_cost(), _brew, "plum", 17)
			bb.disabled = brew_why != ""
			fv.add_child(bb)
		v.add_child(fp)
	return v

func _pay(n: int) -> void:
	var err: String = g.pay_debt(n)
	if err != "":
		toast(err)
	else:
		toast("빚을 갚았다. 남은 빚 %d냥" % g.s.debt)
	render()

func _upgrade(name: String) -> void:
	var msg: String = g.upgrade(name)
	render()
	if msg != "":
		modal("장경각", msg, [["좋다", close_modal, "primary"]])
	else:
		toast("%s 공사를 마쳤다." % name)

func _open_gate() -> void:
	var p: Dictionary = g.open_gate()
	render()
	queue.push_front(p)
	_next_popup()

# ---------------------------------------------------------------- 장경각과 기록

func _library_view() -> Control:
	var v = vbox(12)
	v.add_child(_section_title("장경각", "화산파 무공"))
	v.add_child(L("제자들은 검법·운기 수련을 하다가 자기 경지에 맞는 무공을 익힌다. 장경각을 넓히면 잃어버린 비급을 되살린다.", 17, C_SUB))
	for a in D.ART_ORDER:
		var info: Dictionary = D.ARTS[a]
		var gcol = Color(D.GRADE_COLOR[info.grade])
		var known: bool = g.s.library.has(a)
		var p = panel(12, C_PANEL if known else C_PANEL2, Color(gcol, 0.5) if known else C_LINE)
		var pv = vbox(6)
		p.add_child(pv)
		var h = hbox(8)
		h.add_child(L(a if known else "잃어버린 비급", 21, C_INK if known else C_SUB, f_bold, false))
		h.add_child(chip(info.grade, gcol))
		h.add_child(chip(info.type, C_SUB))
		h.add_child(spacer())
		h.add_child(L("%s 이상" % D.REALMS[info.req], 16, C_SUB, null, false))
		pv.add_child(h)
		if known:
			pv.add_child(L(info.desc, 17, C_INK))
			var who = []
			for d in g.s.disciples:
				if d.arts.has(a):
					who.append("%s %d" % [tr_ui(d.name), int(d.arts[a])])
			pv.add_child(L("익힌 사람: %s" % (", ".join(who) if who.size() > 0 else "없음"), 16, C_SUB))
		else:
			pv.add_child(L("아직 찾지 못했다.", 16, C_SUB))
		v.add_child(p)
	return v

func _log_view() -> Control:
	var v = vbox(6)
	v.add_child(_section_title("이야기"))
	var sp = panel(12, C_PANEL, Color(C_PLUM, 0.5))
	var sv = vbox(6)
	sp.add_child(sv)
	for line in g.story_lines():
		sv.add_child(L(line, 17, C_PLUM if line.contains("부 ·") else C_INK, f_bold if line.contains("부 ·") else null))
	v.add_child(sp)
	v.add_child(_section_title("기록"))
	var n = 0
	for i in range(g.s.log.size() - 1, -1, -1):
		v.add_child(L(g.s.log[i], 17, C_INK))
		n += 1
		if n >= 80:
			break
	if n == 0:
		v.add_child(L("아직 기록이 없다.", 17, C_SUB))
	return v

# ---------------------------------------------------------------- 한 달 진행과 팝업

func _end_month() -> void:
	if g.s.over:
		return
	var plan := []
	for d in g.s.disciples:
		var kind: String = d.action
		if int(d.seclude) > 0:
			kind = "seclude"
		elif int(d.injury) > 0:
			kind = "injured"
		plan.append({"d": d.duplicate(true), "kind": kind})
	var title: String = g.date_text()
	var pops: Array = g.end_month()
	await _play_month(title, plan)
	render()
	queue.append_array(pops)
	_next_popup()

func _next_popup() -> void:
	if queue.is_empty():
		cur = {}
		if not on_title and String(g.s.get("pending", "")) != "":
			g.save()
		close_modal()
		render()
		return
	var p: Dictionary = queue.pop_front()
	if p.is_empty() or not p.has("kind"):
		_next_popup()
		return
	cur = p
	_checkpoint(p)
	match p.kind:
		"report":
			_show_report(p)
		"story":
			modal_face = _popup_face(p)
			modal(p.title, p.text, [["계속", _next_popup, "primary"]])
		"event":
			_show_event(p)
		"recruit":
			recruit = p
			recruit_open = [false, false, false]
			recruit_release = {}
			recruit_msg = ""
			modal_builder = _build_recruit
			_build_recruit()
		"battle":
			_start_battle(p)
		"bracket":
			_show_bracket(p)
		"duel":
			_start_duel(p)
		"ending":
			modal(p.title, p.text, [["처음부터 다시", _restart, "primary"]])

func _show_report(p: Dictionary) -> void:
	var c = vbox(8)
	for l in p.lines:
		var h = hbox(8)
		var col = C_INK
		match l.kind:
			"good": col = C_GOOD
			"bad": col = C_BAD
			"great": col = C_GOLD
		var who = L(l.who, 17, C_RED if l.who == g.master().get("name", "") else C_INK, f_bold, false)
		who.custom_minimum_size.x = fs(84)
		h.add_child(who)
		h.add_child(L(l.text, 17, col))
		c.add_child(h)
	var sep = HSeparator.new()
	c.add_child(sep)
	var sum = "수입 +%d냥 · 녹봉과 유지비 -%d냥 · 명성 %+d" % [int(p.income), int(p.cost), int(p.rep)]
	c.add_child(L(sum, 18, C_INK, f_bold))
	modal(p.title, "", [["확인", _next_popup, "primary"]], c)

func _show_event(p: Dictionary) -> void:
	var btns = []
	for i in p.choices.size():
		var idx: int = i
		btns.append([p.choices[i], func(): _choose(p, idx), "primary" if i == 0 else "normal"])
	modal_face = _popup_face(p)
	modal(p.title, p.text, btns)

func _choose(p: Dictionary, idx: int) -> void:
	var res: Dictionary = g.resolve(p, idx)
	render()
	for i in range(res.popups.size() - 1, -1, -1):
		queue.push_front(res.popups[i])
	g.save()  # 결과와 이어질 팝업을 바로 저장
	if res.text != "":
		modal_face = _popup_face(p)
		modal(p.title, res.text, [["확인", _next_popup, "primary"]])
	else:
		_next_popup()

func _restart() -> void:
	g.delete_save()
	queue.clear()
	close_modal()
	_start_new()

# ---------------------------------------------------------------- 입문자 뽑기 화면

func _build_recruit() -> void:
	if recruit.is_empty():
		return
	var c = vbox(12)
	c.add_child(L(recruit.text, 19, C_INK))
	var row: BoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", fs(10))
	var room = g.disciple_count() < g.capacity()
	for i in recruit.cands.size():
		var cd: Dictionary = recruit.cands[i]
		var idx: int = i
		row.add_child(_recruit_card(cd, idx, room))
	c.add_child(row)
	if recruit_msg != "":
		c.add_child(L(recruit_msg, 17, C_BAD))
	var btns = []
	if not recruit_release.is_empty():
		c = vbox(10)
		c.add_child(L("%s을(를) 받으려면 누군가 산을 내려가야 한다. 누구를 하산시키겠는가? (하산한 제자는 돌아오지 않지만, 외문 제자가 되어 매달 은자를 보내온다)" % recruit_release.name, 18, C_INK))
		for d in g.s.disciples:
			if d.master or d.get("heir", false):
				continue
			var dd: Dictionary = d
			var rl = tr_ui("%s (%s, 무력 %d) 하산시키기" % [dd.name, D.REALMS[int(dd.realm)], g.power(dd)])
			if g.at_cap(dd):
				rl += " · " + tr_ui("그릇의 끝")
			c.add_child(B(rl, func(): _release(dd), "normal", 17))
		btns.append(["취소", func(): recruit_release = {}; _build_recruit(), "normal"])
		modal(recruit.title, "", btns, c, true)
		return
	if not room and g.waiting().size() > 0:
		c.add_child(L("객잔에서 기다리는 아이: %d/2명" % g.waiting().size(), 16, C_SUB))
	btns.append(["모두 돌려보낸다", _decline_all, "normal"])
	modal(recruit.title, "", btns, c, true)

func _recruit_card(cd: Dictionary, idx: int, room: bool) -> Control:
	var info: Dictionary = D.RARITY[int(cd.rarity)]
	var rcol = Color(info.color)
	var opened: bool = recruit_open[idx]
	var p: PanelContainer
	if not opened:
		p = PanelContainer.new()
		p.add_theme_stylebox_override("panel", _box(C_PLUM, Color("#b8832a"), 2, 10, 0))
		p.clip_contents = true
	else:
		p = panel(12, C_PANEL, rcol)
		var sb: StyleBoxFlat = p.get_theme_stylebox("panel").duplicate()
		sb.set_border_width_all(4 if int(cd.rarity) >= 2 else 2)
		p.add_theme_stylebox_override("panel", sb)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.custom_minimum_size = Vector2(0, fs(270) if wide else fs(250))
	var v = vbox(6)
	p.add_child(v)
	if not opened:
		var art = TextureRect.new()
		art.texture = load("res://art/card_back.jpg")
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.move_child(v, 0)
		p.add_child(art)
		p.move_child(art, 0)
		v.alignment = BoxContainer.ALIGNMENT_END
		var t = L("눌러서 보기", 16, Color("#f3dfc6"), f_bold)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
		t.add_theme_constant_override("shadow_offset_y", 2)
		var tm = MarginContainer.new()
		tm.add_theme_constant_override("margin_bottom", fs(10))
		tm.add_child(t)
		v.add_child(tm)
		var btn = Button.new()
		btn.flat = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for st in ["normal", "hover", "pressed"]:
			btn.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		btn.pressed.connect(func(): _flip(p, idx))
		p.add_child(btn)
		return p
	var top = hbox(6)
	var sm = 1.0 if wide else 0.72
	top.add_child(chip(info.name, rcol, int(cd.rarity) >= 2, 17 * sm))
	v.add_child(top)
	v.add_child(chip("그릇 · %s" % D.REALMS[g.cap_of(cd)], rcol, false, 15 * sm))
	if cd.get("face", "") != "":
		var fr = _face_rect(cd.face, 120 if wide else 92, rcol)
		fr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(fr)
	v.add_child(L("%s (%d세)" % [cd.name, int(cd.age)], 22 * sm, C_INK, f_title))
	v.add_child(L("근골 %d · 오성 %d" % [int(cd.bone), int(cd.wit)], 18 * sm, C_INK, f_bold))
	v.add_child(L("%s: %s" % [cd.trait, D.TRAITS[cd.trait].desc], 15 * sm, C_SUB))
	if room:
		v.add_child(B("받아들인다", func(): _accept(cd), "primary", 18 if wide else 14))
	else:
		v.add_child(L("숙소에 자리가 없다", 14 * (1.0 if wide else 0.9), C_BAD))
		var wb = B("객잔에서 기다리게", func(): _wait(cd), "plum", 16 if wide else 13)
		wb.disabled = g.waiting().size() >= 2
		v.add_child(wb)
		v.add_child(B("자리를 만든다", func(): recruit_release = cd; _build_recruit(), "normal", 16 if wide else 13))
	return p

func _wait(cd: Dictionary) -> void:
	var err: String = g.wait_recruit(cd)
	if err != "":
		recruit_msg = err
		_build_recruit()
		return
	modal_builder = Callable()
	render()
	modal("객잔", "%s은(는) 산 아래 객잔에 머물기로 했다.\n\n6개월 안에 숙소에 자리가 나면 스스로 산문을 두드릴 것이다. (숙소를 늘리거나 제자가 떠나면 자리가 난다)" % cd.name,
		[["확인", _next_popup, "primary"]])

func _release(d: Dictionary) -> void:
	var cd = recruit_release
	recruit_release = {}
	var err: String = g.release_and_accept(int(d.id), cd)
	if err != "":
		recruit_msg = err
		_build_recruit()
		return
	modal_builder = Callable()
	render()
	modal("하산과 입문", "%s이(가) 화산에 절을 올리고 산을 내려갔다. 외문 제자가 되어 %s 일을 하며 소식을 보내올 것이다.\n\n그 자리에 %s이(가) 들어왔다. %s · 근골 %d · 오성 %d · %s" % [d.name, g.outer_job(int(d.realm))[1], cd.name, D.RARITY[int(cd.rarity)].name, int(cd.bone), int(cd.wit), cd.trait],
		[["환영한다", _next_popup, "primary"]])

func _flip(p: Control, idx: int) -> void:
	p.pivot_offset = p.size / 2
	var tw = create_tween()
	tw.tween_property(p, "scale:x", 0.0, 0.15)
	await tw.finished
	recruit_open[idx] = true
	_build_recruit()
	var r: int = int(recruit.cands[idx].rarity)
	if r >= 2:
		_flash(Color(D.RARITY[r].color, 0.35))
		toast("%s 등장!" % D.RARITY[r].name)

func _accept(cd: Dictionary) -> void:
	var err: String = g.accept_recruit(cd)
	if err != "":
		recruit_msg = err
		_build_recruit()
		return
	modal_builder = Callable()
	render()
	modal("입문", "%s이(가) 화산의 제자가 되었다.\n\n%s · 근골 %d · 오성 %d · %s" % [cd.name, D.RARITY[int(cd.rarity)].name, int(cd.bone), int(cd.wit), cd.trait],
		[["환영한다", _next_popup, "primary"]])

# ---------------------------------------------------------------- 비무 화면

func _start_battle(p: Dictionary) -> void:
	battle = p
	battle_st = {"hp_a": 100.0, "hp_b": 100.0, "pa": maxi(1, int(p.pow)), "pb": int(p.epow), "round": 0}
	battle_lines = ["%s과(와) %s이(가) 마주 섰다. 바람이 멎는다." % [p.name, p.enemy]]
	battle_done = false
	modal_builder = _build_battle
	_build_battle()

func _build_battle() -> void:
	var c = vbox(10)
	c.add_child(_fighter_row(battle.name, int(battle.pow), float(battle_st.hp_a), C_RED))
	c.add_child(_fighter_row(battle.enemy, int(battle.epow), float(battle_st.hp_b), C_INK))
	var lp = panel(10, C_PANEL2)
	var lv = vbox(4)
	lp.add_child(lv)
	var start = maxi(0, battle_lines.size() - 6)
	for i in range(start, battle_lines.size()):
		lv.add_child(L(battle_lines[i], 17, C_INK if i == battle_lines.size() - 1 else C_SUB))
	c.add_child(lp)
	var btns = []
	if battle_done:
		var won = _battle_won()
		c.add_child(L("승리!" if won else "패배…", 30, C_GOOD if won else C_BAD, f_title))
		btns.append(["확인", _end_battle, "primary"])
	else:
		c.add_child(L("%d합째 · 어떻게 싸울까?" % (int(battle_st.round) + 1), 18, C_SUB, f_bold))
		var tips = ["세게 치지만 많이 맞는다", "덜 맞지만 덜 친다", "40% 확률로 두 배 피해"]
		for i in 3:
			var idx: int = i
			btns.append(["%s (%s)" % [Game.TACTICS[i], tips[i]], func(): _battle_step(idx), "primary" if i == 0 else "normal"])
	var ratio = float(battle.pow) / float(battle.epow)
	var odds = "유리" if ratio > 1.15 else ("팽팽" if ratio > 0.87 else "불리")
	modal("비무 · %s" % odds, "", btns, c, false, load("res://art/bg_duel.jpg"))

func _fighter_row(nm: String, pw: int, hp: float, col: Color, face := "") -> Control:
	var v = vbox(4)
	if face != "":
		var outer = hbox(10)
		var inner = _fighter_row(nm, pw, hp, col)
		inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inner.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		outer.add_child(_face_rect(face, 64, col))
		outer.add_child(inner)
		return outer
	var h = hbox(8)
	h.add_child(L(nm, 21, col, f_bold, false))
	h.add_child(spacer())
	h.add_child(L("무력 %d" % pw, 17, C_SUB, null, false))
	v.add_child(h)
	v.add_child(bar(hp, col, 16))
	return v

func _battle_step(tactic: int) -> void:
	var lines: Array = g.duel_step(battle_st, tactic)
	battle_lines.append_array(lines)
	if float(battle_st.hp_a) <= 0.0 or float(battle_st.hp_b) <= 0.0 or int(battle_st.round) >= 10:
		battle_done = true
		if int(battle_st.round) >= 10 and float(battle_st.hp_a) > 0 and float(battle_st.hp_b) > 0:
			battle_lines.append("열 합이 지나도록 승부가 나지 않았다. 심판이 남은 기세로 판정한다.")
	_build_battle()

func _battle_won() -> bool:
	var a = float(battle_st.hp_a)
	var b = float(battle_st.hp_b)
	if b <= 0.0 and a > 0.0:
		return true
	if a <= 0.0 and b > 0.0:
		return false
	return a >= b

func _end_battle() -> void:
	modal_builder = Callable()
	var res: Dictionary = g.finish_battle(battle, _battle_won())
	render()
	for i in range(res.popups.size() - 1, -1, -1):
		queue.push_front(res.popups[i])
	g.save()  # 결과와 이어질 팝업을 바로 저장
	modal("비무 결과", res.text, [["확인", _next_popup, "primary"]])

# ---------------------------------------------------------------- 모달

func modal(title: String, text: String, buttons: Array, content: Control = null, keep_builder := false, bgtex: Texture2D = null) -> void:
	if not keep_builder and modal_builder.is_valid() and modal_builder != _build_recruit and modal_builder != _build_battle and modal_builder != _build_duel:
		modal_builder = Callable()
	for c in overlay.get_children():
		c.queue_free()
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim = ColorRect.new()
	dim.color = Color(0.12, 0.08, 0.06, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if bgtex:
		var art = TextureRect.new()
		art.texture = bgtex
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		overlay.add_child(art)
		dim.color = Color(0.12, 0.08, 0.06, 0.15)
	overlay.add_child(dim)
	var sz = get_viewport_rect().size
	var w = minf(sz.x - fs(32), fs(720) if not wide else 760.0)
	var p = panel(22, C_PANEL, Color("#b9a582"))
	p.custom_minimum_size.x = w
	var v = vbox(12)
	p.add_child(v)
	var tl = L(title, 30, C_RED, f_title)
	if modal_face != "":
		var th = hbox(14)
		th.add_child(_face_rect(modal_face, 96 if wide else 110, C_GOLD))
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		th.add_child(tl)
		v.add_child(th)
		modal_face = ""
	else:
		v.add_child(tl)
	if text != "":
		v.add_child(L(text, 20, C_INK))
	if content:
		v.add_child(content)
	if buttons.size() > 0:
		var bv = vbox(8)
		for bd in buttons:
			var b = B(bd[0], bd[1], bd[2] if bd.size() > 2 else "normal")
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bv.add_child(b)
		v.add_child(bv)
	var sc = ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.add_child(p)
	overlay.add_child(sc)
	# 가운데 정렬 (내용이 길면 스크롤)
	await get_tree().process_frame
	if not is_instance_valid(sc):
		return
	var ph = p.get_combined_minimum_size().y
	var maxh = sz.y - fs(32)
	var h = minf(ph, maxh)
	sc.size = Vector2(w, h)
	sc.position = Vector2((sz.x - w) / 2.0, (sz.y - h) / 2.0)

func _scroll_modal_top() -> void:
	for ch in overlay.get_children():
		if ch is ScrollContainer and not ch.is_queued_for_deletion() and ch.scroll_vertical > 0:
			var tw = create_tween()
			tw.tween_property(ch, "scroll_vertical", 0, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			await tw.finished
			return

func close_modal() -> void:
	for c in overlay.get_children():
		c.queue_free()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE

# ---------------------------------------------------------------- 타이틀

func _render_title() -> void:
	var sz = get_viewport_rect().size
	# 배경 그림: 화면을 꽉 채우고, 세로 화면에서는 산문(오른쪽)이 보이게 맞춘다
	var tex: Texture2D = load("res://art/title_wide.jpg" if wide else "res://art/title_tall.jpg")
	var clip = Control.new()
	clip.clip_contents = true
	clip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(clip)
	var tr = TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	var ts = tex.get_size()
	var sc = maxf(sz.x / ts.x, sz.y / ts.y)
	tr.size = ts * sc
	var focus_x = 0.5
	tr.position = Vector2((sz.x - tr.size.x) * focus_x, (sz.y - tr.size.y) * 0.5)
	clip.add_child(tr)
	# 글자 쪽을 살짝 밝혀서 잘 읽히게
	var veil = TextureRect.new()
	var grad = Gradient.new()
	grad.set_color(0, Color(0.93, 0.89, 0.8, 0.88))
	grad.set_color(1, Color(0.93, 0.89, 0.8, 0.0))
	grad.add_point(0.55, Color(0.93, 0.89, 0.8, 0.78))
	var gt = GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 0) if not wide else Vector2(0, 0.5)
	gt.fill_to = Vector2(0, 1) if not wide else Vector2(1, 0.5)
	veil.texture = gt
	veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	veil.stretch_mode = TextureRect.STRETCH_SCALE
	if wide:
		veil.position = Vector2.ZERO
		veil.size = Vector2(sz.x * 0.55, sz.y)
	else:
		veil.position = Vector2.ZERO
		veil.size = Vector2(sz.x, sz.y * 0.5)
	clip.add_child(veil)
	# 제목과 버튼
	var v = vbox(10)
	screen.add_child(v)
	var col_w = minf(sz.x * 0.4, 560.0) if wide else sz.x - fs(64)
	v.custom_minimum_size.x = col_w
	var big = L("江湖門主", 104 if wide else 82, C_INK, f_title, false)
	var kor = L("강호문주", 38, C_RED, f_title, false)
	var sub = L("몰락한 문파를 다시 일으켜라", 21, C_SUB, null, false)
	var proto = L("프로토타입", 15, Color(C_SUB, 0.8), null, false)
	for l in [big, kor, sub, proto]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if wide else HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	var gap = Control.new()
	gap.custom_minimum_size.y = fs(22)
	v.add_child(gap)
	var bw = minf(col_w, fs(380))
	var btns = vbox(10)
	btns.custom_minimum_size.x = bw
	btns.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if wide else Control.SIZE_SHRINK_CENTER
	if g.has_save():
		btns.add_child(B("이어하기", _continue, "primary", 24))
		btns.add_child(B("새로 시작", _ask_new, "normal", 22))
	else:
		btns.add_child(B("시작하기", _start_new, "primary", 24))
	var langs = hbox(6)
	for lg in [["ko", "한국어"], ["en", "English"], ["zh", "中文"]]:
		var code: String = lg[0]
		var lb = Button.new()
		lb.text = lg[1]
		lb.focus_mode = Control.FOCUS_NONE
		lb.add_theme_font_size_override("font_size", fs(17))
		lb.custom_minimum_size.y = fs(42)
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var st = "selected" if loc.lang == code else "normal"
		if st == "selected":
			for k2 in ["normal", "hover", "pressed"]:
				lb.add_theme_stylebox_override(k2, _box(C_INK, C_INK, 2, 10, 8))
			for c in ["font_color", "font_hover_color", "font_pressed_color"]:
				lb.add_theme_color_override(c, Color("#f8f2e3"))
		lb.pressed.connect(func(): set_language(code))
		langs.add_child(lb)
	btns.add_child(langs)
	var fe: Array = g.found_endings()
	btns.add_child(B("엔딩 도감 %d/%d" % [fe.size(), Game.ENDING_ORDER.size()], _show_endings, "normal", 17))
	v.add_child(btns)
	await get_tree().process_frame
	if not is_instance_valid(v):
		return
	var h = v.get_combined_minimum_size().y
	if wide:
		v.position = Vector2(sz.x * 0.07, (sz.y - h) * 0.42)
	else:
		v.position = Vector2((sz.x - col_w) / 2.0, sz.y * 0.07)
	v.modulate.a = 0.0
	var tw = create_tween()
	tw.tween_property(v, "modulate:a", 1.0, 0.6)

func _start_new() -> void:
	on_title = false
	var pops: Array = g.new_game()
	g.save()
	tab = "disciples"
	render()
	queue.append_array(pops)
	_next_popup()

func _continue() -> void:
	if not g.load_game():
		toast("저장을 불러오지 못했다.")
		return
	on_title = false
	render()
	if _restore_pending():
		_next_popup()
		return
	if g.s.over:
		queue.append({"kind": "ending", "title": "화산, 문을 닫다", "text": "지난 이야기는 끝났다. 다시 시작하겠는가?"})
		_next_popup()

# ---------------------------------------------------------------- 작은 콜백

func _go_side(id: String) -> void:
	side_tab = id
	render()

func _go_tab(id: String) -> void:
	tab = id
	render()

func _confirm_seclude(d: Dictionary) -> void:
	d.action = "seclude"
	close_modal()
	render()

func _show_endings() -> void:
	var c = vbox(8)
	var fe: Array = g.found_endings()
	for id in Game.ENDING_ORDER:
		var info: Dictionary = Game.ENDINGS[id]
		var p = panel(10, C_PANEL if fe.has(id) else C_PANEL2)
		var pv = vbox(2)
		p.add_child(pv)
		if fe.has(id):
			pv.add_child(L(info.name, 19, C_RED, f_bold))
			pv.add_child(L(info.hint, 15, C_SUB))
		else:
			pv.add_child(L("???", 19, C_SUB, f_bold))
			pv.add_child(L("아직 보지 못한 엔딩", 15, C_SUB))
		c.add_child(p)
	c.add_child(L("엔딩은 5부의 마지막 선택과, 그동안 누구의 손을 잡았는지에 따라 달라진다.", 15, C_SUB))
	modal("엔딩 도감", "", [["닫기", close_modal, "normal"]], c)

func _ask_new() -> void:
	modal("새로 시작", "지금까지의 진행이 지워진다. 괜찮은가?", [["새로 시작", _new_confirmed, "primary"], ["취소", close_modal, "normal"]])

func _new_confirmed() -> void:
	close_modal()
	_start_new()

func _open_all() -> void:
	for i in recruit_open.size():
		recruit_open[i] = true
	_build_recruit()

func _decline_all() -> void:
	modal_builder = Callable()
	_next_popup()

# "윤청이(가)" → "윤청이", "백무진은(는)" → "백무진은" 처럼 받침에 맞춰 조사를 고른다
const JOSA := [["이(가)", "이", "가"], ["은(는)", "은", "는"], ["을(를)", "을", "를"], ["과(와)", "과", "와"], ["와(과)", "과", "와"]]
static func josa(t: String) -> String:
	for pat in JOSA:
		var i := t.find(pat[0])
		while i > 0:
			var j := i - 1
			while j > 0 and "」』)\"'".contains(t[j]):
				j -= 1
			var c := t.unicode_at(j)
			var has := c >= 0xAC00 and c <= 0xD7A3 and (c - 0xAC00) % 28 != 0
			t = t.substr(0, i) + (pat[1] if has else pat[2]) + t.substr(i + pat[0].length())
			i = t.find(pat[0], i)
	return t

# 초상: 그림이 있으면 그림, 없으면 이름 첫 글자를 먹 글씨로
const FACE_KEYS := ["master", "d_yunqing", "d_baek", "d_m1", "d_m2", "d_m3", "d_m4", "d_m5", "d_m6", "d_f1", "d_f2", "d_f3", "d_f4", "d_f5", "d_f6",
	"n_sabu", "n_gwak", "n_chief", "n_namgung", "n_wi", "n_hyeolma", "n_macheon", "n_gwakpyo", "n_jongni", "n_cultlord",
	"n_zhongnan", "n_wudang", "n_shaolin", "n_beggar", "n_assassin", "n_commander"]
var PORTRAITS := {}
func _portrait_key(d: Dictionary) -> String:
	if PORTRAITS.is_empty():
		for k in FACE_KEYS:
			PORTRAITS[k] = "res://art/portraits/p_%s_face.jpg" % k
	if d.get("master", false):
		return "master"
	return d.get("face", "")

# 이야기 장면·비무 상대의 얼굴
const EVENT_FACE := {"bandit": "n_chief", "rival": "n_wi", "st_m0": "n_gwak", "st_m1": "n_wi", "st_m1_free": "n_wi",
	"st_m2": "n_assassin", "st_m3": "n_assassin", "st_m4": "n_sabu", "st_w0": "n_jongni", "st_w1": "n_assassin", "st_w2": "n_assassin",
	"st_w3": "n_hyeolma", "st_w4": "n_jongni", "st_g0": "n_gwak", "st_g1": "n_chief", "st_g2": "n_cultlord", "st_g4": "n_cultlord",
	"st_t0": "n_gwakpyo", "st_t1": "n_macheon", "st_t2": "n_macheon", "st_p0": "n_jongni", "st_p1": "n_chief", "st_p2": "n_jongni",
	"st_p3": "n_commander", "st_p4": "n_jongni", "st_p4f": "n_jongni", "tournament": "n_jongni"}
const STORY_FACE := {"화산의 마지막 등불": "n_sabu"}
const SECT_FACE := {"무당파": "n_wudang", "소림사": "n_shaolin", "개방": "n_beggar", "종남파": "n_zhongnan", "흑풍문": "n_wi",
	"혈사련": "n_assassin", "혈마": "n_hyeolma", "마교": "n_cultlord", "흑호채 부두목": "n_gwakpyo", "흑호채 두목": "n_macheon",
	"무림맹 토벌대": "n_commander", "무림맹주": "n_jongni"}

func _popup_face(p: Dictionary) -> String:
	if p.has("face"):
		return String(p.face)
	if p.get("kind", "") == "story":
		return STORY_FACE.get(p.get("title", ""), "")
	var id: String = p.get("id", "")
	if id == "st_p5" and p.get("ctx", {}).get("kind", "") == "offer":
		return "n_zhongnan"
	return EVENT_FACE.get(id, "")

func _face_rect(key: String, size: float, col: Color) -> Control:
	var p = PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(C_PANEL2, Color(col, 0.8), 2, 10, 0))
	p.custom_minimum_size = Vector2(fs(size), fs(size))
	p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.clip_contents = true
	var tr = TextureRect.new()
	tr.texture = load("res://art/portraits/p_%s_face.jpg" % key)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	p.add_child(tr)
	return p

const Aura = preload("res://scripts/aura.gd")

func _portrait(d: Dictionary, size: float, full := false) -> Control:
	var inner = _portrait_inner(d, size, full)
	var r = int(d.get("realm", 0))
	if full or r < 3:
		return inner
	var wrap = Control.new()
	wrap.custom_minimum_size = inner.custom_minimum_size
	wrap.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var au = Aura.new()
	au.col = Color(REALM_COLORS[r])
	au.level = r - 2
	au.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var g0 = fs(size) * 0.22
	au.offset_left = -g0; au.offset_top = -g0; au.offset_right = g0; au.offset_bottom = g0
	wrap.add_child(au)
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wrap.add_child(inner)
	return wrap

func _portrait_inner(d: Dictionary, size: float, full := false) -> Control:
	var rcol = Color(D.RARITY[int(d.rarity)].color) if not d.master else C_GOLD
	if int(d.get("realm", 0)) >= 3:
		rcol = Color(REALM_COLORS[int(d.realm)])
	var p = PanelContainer.new()
	var sb = _box(C_PANEL2, Color(rcol, 0.8), 2, 10, 0)
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(fs(size), fs(size))
	p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	p.clip_contents = true
	var key = _portrait_key(d)
	if PORTRAITS.has(key):
		var path: String = PORTRAITS[key]
		if full:
			path = path.replace("_face", "")
		var tr = TextureRect.new()
		tr.texture = load(path)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		p.add_child(tr)
	else:
		var l = L(tr_ui(String(d.name)).substr(0, 1), size * 0.5, Color(C_INK, 0.75), f_title, false)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		p.add_child(l)
	return p

# ---------------------------------------------------------------- 끌어서 스크롤
# 카드 위에서 끌어도 목록이 움직이게 한다. 끌기가 시작되면 눌려 있던 버튼은 취소한다.
var drag := {}
var _fake_release := false

func _input(e: InputEvent) -> void:
	if _fake_release:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			drag = {}
			if overlay.mouse_filter != Control.MOUSE_FILTER_IGNORE:
				return
			for sc in get_tree().get_nodes_in_group("drag_scroll"):
				if is_instance_valid(sc) and sc.is_visible_in_tree() and sc.get_global_rect().has_point(e.position):
					drag = {"sc": sc, "start": e.position, "last": e.position, "on": false}
					break
		else:
			if drag.get("on", false):
				get_viewport().set_input_as_handled()
			drag = {}
	elif e is InputEventMouseMotion and not drag.is_empty() and (e.button_mask & MOUSE_BUTTON_MASK_LEFT):
		var sc = drag.sc
		if not is_instance_valid(sc):
			drag = {}
			return
		if not drag.on and absf(e.position.y - drag.start.y) > fs(12):
			drag.on = true
			# 눌려 있던 버튼을 화면 밖 놓기로 취소
			var rel = InputEventMouseButton.new()
			rel.button_index = MOUSE_BUTTON_LEFT
			rel.pressed = false
			rel.position = Vector2(-99999, -99999)
			rel.global_position = rel.position
			_fake_release = true
			get_viewport().push_input(rel)
			_fake_release = false
		if drag.on:
			sc.scroll_vertical -= int(e.position.y - drag.last.y)
			drag.last = e.position
			get_viewport().set_input_as_handled()

# ---------------------------------------------------------------- 한 달 연출
const FX = preload("res://scripts/fx.gd")
var month_skip := false

func _play_month(title: String, plan: Array) -> void:
	month_skip = false
	for c in overlay.get_children():
		c.queue_free()
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim = ColorRect.new()
	dim.color = Color(0.12, 0.08, 0.06, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var sz = get_viewport_rect().size
	var box = vbox(14)
	var head = L(title, 30, C_RED, f_title, false)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(head)
	var grid = HFlowContainer.new()
	grid.alignment = FlowContainer.ALIGNMENT_CENTER
	grid.add_theme_constant_override("h_separation", fs(12))
	grid.add_theme_constant_override("v_separation", fs(12))
	var tile_w = fs(150)
	var fxs := []
	for item in plan:
		var d: Dictionary = item.d
		var kind: String = item.kind
		var tp = panel(10, C_PANEL2, C_LINE)
		tp.custom_minimum_size = Vector2(tile_w, 0)
		var tv = vbox(6)
		tp.add_child(tv)
		var stage = Control.new()
		stage.custom_minimum_size = Vector2(tile_w - fs(20), tile_w - fs(20))
		var pt = _portrait(d, (tile_w - fs(20)) / k * 0.62)
		pt.modulate.a = 0.6
		pt.position = Vector2((tile_w - fs(20)) * 0.19, (tile_w - fs(20)) * 0.19)
		stage.add_child(pt)
		var fx = FX.new()
		fx.kind = kind
		fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		stage.add_child(fx)
		fxs.append(fx)
		tv.add_child(stage)
		var nm = L(d.name, 18, C_INK, f_bold, false)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tv.add_child(nm)
		var act_name = {"injured": "부상 치료", "seclude": "폐관 수련", "skip": "뒷산에서 낮잠"}.get(kind, D.ACTIONS[kind].long if D.ACTIONS.has(kind) else kind)
		var al = L(act_name, 16, C_SUB, null, false)
		al.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tv.add_child(al)
		grid.add_child(tp)
	box.add_child(grid)
	var hint = L("눌러서 넘기기", 16, C_SUB, null, false)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)
	var holder = MarginContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var cc = CenterContainer.new()
	var frame = panel(20, C_PANEL, Color("#b9a582"))
	frame.add_child(box)
	cc.add_child(frame)
	box.custom_minimum_size.x = minf(sz.x - fs(72), tile_w * 4 + fs(60))
	holder.add_child(cc)
	overlay.add_child(holder)
	var skip_btn = Button.new()
	skip_btn.flat = true
	skip_btn.focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "pressed"]:
		skip_btn.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	skip_btn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	skip_btn.pressed.connect(func(): month_skip = true)
	overlay.add_child(skip_btn)
	frame.modulate.a = 0.0
	var tw = create_tween()
	tw.tween_property(frame, "modulate:a", 1.0, 0.2)
	var dur := 1.5
	var tw2 = create_tween().set_parallel(true)
	for i in fxs.size():
		tw2.tween_property(fxs[i], "t", 1.0, dur).set_delay(i * 0.08).set_trans(Tween.TRANS_SINE)
	var waited := 0.0
	while waited < dur + 0.5 and not month_skip:
		await get_tree().process_frame
		waited += get_process_delta_time()
	tw2.kill()
	close_modal()

# ---------------------------------------------------------------- 비무대회: 대진표
const STAGE_NAMES := ["예선", "준결승", "결승"]

func _show_bracket(p: Dictionary) -> void:
	var c = vbox(10)
	for i in 3:
		var sect: String = p.foes[i]
		var row = panel(12, C_PANEL2 if i != int(p.stage) else C_PANEL, C_PLUM if i == int(p.stage) else C_LINE)
		var rv = vbox(4)
		row.add_child(rv)
		var h = hbox(8)
		var st_l = L(STAGE_NAMES[i], 19, C_SUB, f_bold, false)
		st_l.custom_minimum_size.x = fs(70)
		h.add_child(st_l)
		h.add_child(L("%s 대표" % sect, 21, C_INK, f_title, false))
		h.add_child(spacer())
		var res: Array = p.results
		if i < res.size():
			var r: String = res[i]
			h.add_child(chip(r, C_GOOD if r == "승" else C_BAD, true, 17))
		elif i == int(p.stage):
			h.add_child(chip("다음 상대", C_PLUM, true, 17))
		else:
			h.add_child(chip("대기", C_SUB, false, 17))
		rv.add_child(h)
		if i >= res.size():
			rv.add_child(L("무력 약 %d · %s" % [g.tour_pow(i), Game.SECT_AI[sect].trait], 16, C_SUB))
		c.add_child(row)
	modal("제%d회 무림맹 비무대회 · %d년" % [int(p.no), int(p.year)], "", [["비무대에 오른다", _next_popup, "primary"]], c, false, load("res://art/bg_duel.jpg"))

# ---------------------------------------------------------------- 비무대회: 초식 연계 전투
var duel := {}
var duel_st := {}
var duel_cards := []
var duel_seq := []
var duel_lines := []
var duel_done := false

func _start_duel(p: Dictionary) -> void:
	duel = p
	duel_st = g.duel_start(p)
	duel_cards = g.duel_cards(g.find(p.id))
	duel_seq = []
	if p.has("intro"):
		duel_lines = [p.intro]
	elif String(p.tag).begins_with("tour"):
		duel_lines = ["%s과(와) %s이(가) 비무대에 올랐다. 관중석이 조용해진다." % [p.name, p.enemy]]
	else:
		duel_lines = ["%s과(와) %s이(가) 마주 섰다. 숨소리마저 멎는다." % [p.name, p.enemy]]
	duel_done = false
	modal_builder = _build_duel
	_build_duel()

func _qi_left() -> int:
	var used = 0
	for c in duel_seq:
		used += int(c.cost)
	return int(duel_st.qi) - used

const DuelStage = preload("res://scripts/duel_stage.gd")
var duel_stage: Control
var duel_anim := false
# 장소별 전투 배경 (그림이 있으면 쓰고, 없으면 비무대)
const BATTLE_BG := {"bandit": "village", "st_t0": "village", "st_t1": "fort", "rival": "gate", "st_p3": "gate",
	"st_w3": "castle", "st_w1": "river", "st_w2": "gate", "st_p4d": "summit", "st_m3": "canyon", "tour3": "final",
	"st_m1": "gate", "st_m2": "village", "st_g4t": "river", "st_g4w": "canyon"}

func _duel_bg() -> Texture2D:
	var key: String = BATTLE_BG.get(String(duel.tag), "")
	if key != "":
		var path = "res://art/bg_battle_%s.jpg" % key
		if ResourceLoader.exists(path):
			return load(path)
	return load("res://art/bg_duel.jpg")

func _face_tex(key: String) -> Texture2D:
	if key == "":
		return null
	var path = "res://art/portraits/p_%s.jpg" % key
	if not ResourceLoader.exists(path):
		path = "res://art/portraits/p_%s_face.jpg" % key
	return load(path) if ResourceLoader.exists(path) else null

func _build_duel() -> void:
	var c = vbox(10)
	var me: Dictionary = g.find(duel.id)
	var my_face = _portrait_key(me) if not me.is_empty() else ""
	duel_stage = DuelStage.new()
	duel_stage.bg = _duel_bg()
	duel_stage.my_tex = _face_tex(my_face)
	duel_stage.foe_tex = _face_tex(duel.get("foe_face", "") if duel.get("foe_face", "") != "" else SECT_FACE.get(duel.get("sect", ""), ""))
	duel_stage.my_name = "%s · %s" % [tr_ui(duel.name), tr_ui("무력 %d" % int(duel.pow))]
	duel_stage.foe_name = "%s · %s" % [tr_ui(duel.enemy), tr_ui("무력 %d" % int(duel.epow))]
	duel_stage.hp_a = float(duel_st.hp_a)
	duel_stage.hp_b = float(duel_st.hp_b)
	duel_stage.ghost_a = duel_stage.hp_a
	duel_stage.ghost_b = duel_stage.hp_b
	duel_stage.f_title = f_title
	duel_stage.f_bold = f_bold
	duel_stage.px = k
	duel_stage.crit_txt = tr_ui("회심!")
	duel_stage.vs_txt = "对" if loc.lang == "zh" else "對"
	duel_stage.custom_minimum_size = Vector2(0, fs(250 if wide else 280))
	duel_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.add_child(duel_stage)
	var foe_trait: String = Game.SECT_AI.get(duel.get("sect", ""), {}).get("trait", "")
	if foe_trait != "" and not String(duel.tag).begins_with("tour"):
		c.add_child(L(foe_trait, 15, C_SUB))
	# 상대의 다음 수
	if not duel_done:
		var ip = panel(10, Color("#f3e6e2"), Color(C_BAD, 0.5))
		var iv = vbox(2)
		ip.add_child(iv)
		var it: String = duel_st.intent
		iv.add_child(L("상대의 다음 수: %s" % it, 19, C_BAD, f_bold))
		iv.add_child(L(Game.INTENT_DESC.get(it, ""), 16, C_INK))
		c.add_child(ip)
	# 기록
	var lp = panel(10, C_PANEL2)
	var lv = vbox(3)
	lp.add_child(lv)
	var start = maxi(0, duel_lines.size() - 5)
	for i in range(start, duel_lines.size()):
		lv.add_child(L(duel_lines[i], 16, C_INK if i >= duel_lines.size() - 2 else C_SUB))
	c.add_child(lp)
	var btns = []
	if duel_done:
		var won = g.duel_won(duel_st)
		c.add_child(L("승리!" if won else "패배…", 30, C_GOOD if won else C_BAD, f_title))
		btns.append(["확인", _end_duel, "primary"])
	else:
		# 내공과 연계
		var qh = hbox(8)
		qh.add_child(L("%d합 · 내공" % (int(duel_st.round) + 1), 18, C_SUB, f_bold, false))
		var dots = ""
		for i in int(duel_st.qi):
			dots += "●" if i < _qi_left() else "○"
		qh.add_child(L(dots, 20, C_GOLD, null, false))
		c.add_child(qh)
		var seq_row = HFlowContainer.new()
		if duel_seq.is_empty():
			seq_row.add_child(L("아래 무공을 눌러 초식을 이어 보세요. 같은 연계를 연달아 쓰면 간파당해 약해지고, 이번 비무에서 처음 터뜨린 연계는 더 강해요.", 15, C_SUB))
		else:
			for i in duel_seq.size():
				if i > 0:
					seq_row.add_child(L("→", 18, C_SUB, null, false))
				var cd: Dictionary = duel_seq[i]
				seq_row.add_child(chip(cd.name, Color(D.GRADE_COLOR[cd.grade]), true, 16))
			for cn in g.combo_names(duel_seq):
				var fresh = Game.ALL_COMBOS.has(cn) and not duel_st.get("combos", []).has(cn)
				var rmv: float = g.read_mult(duel_st, cn)
				if rmv < 1.0:
					seq_row.add_child(chip("%s · 간파당함 -%d%%" % [cn, int(round((1.0 - rmv) * 100))], C_BAD, true, 16))
				elif fresh:
					seq_row.add_child(chip("%s! 첫 연계" % cn, C_GOOD, true, 16))
				else:
					seq_row.add_child(chip(cn + "!", C_GOLD, false, 16))
		# 연계 도감 (이번 비무)
		var got: Array = duel_st.get("combos", [])
		var dots2 = ""
		for cn in Game.ALL_COMBOS:
			dots2 += ("●" if got.has(cn) else "○")
		c.add_child(L("이번 비무에서 터뜨린 연계 %s" % dots2, 14, C_SUB))
		c.add_child(L("기검합일(내공→검) 보법검(경공→검) 검기종횡(보조→검) 허실(기본 검격→검) 연환검(검→다른 검)", 14, C_SUB))
		c.add_child(seq_row)
		var hand = HFlowContainer.new()
		hand.add_theme_constant_override("h_separation", fs(8))
		hand.add_theme_constant_override("v_separation", fs(8))
		var left = _qi_left()
		for cd in duel_cards:
			var card: Dictionary = cd
			var used = false
			for x in duel_seq:
				if x.id == card.id:
					used = true
			var b = Button.new()
			b.text = tr_ui("%s\n내공 %d · %s" % [card.name, int(card.cost), card.desc])
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(fs(150) if wide else fs(160), fs(72))
			b.add_theme_font_size_override("font_size", fs(15))
			var gcol = Color(D.GRADE_COLOR[card.grade])
			b.add_theme_stylebox_override("normal", _box(C_PANEL, gcol, 2, 10, 8))
			b.add_theme_stylebox_override("hover", _box(Color("#fffaf0"), gcol, 2, 10, 8))
			b.add_theme_stylebox_override("pressed", _box(C_LINE, gcol, 2, 10, 8))
			b.add_theme_stylebox_override("disabled", _box(Color(C_PANEL, 0.4), Color(gcol, 0.3), 2, 10, 8))
			b.disabled = used or int(card.cost) > left
			b.pressed.connect(func(): _duel_add(card))
			hand.add_child(b)
		c.add_child(hand)
		btns.append(["출수!" if not duel_seq.is_empty() else "지켜본다 (받는 피해 감소)", _duel_go, "primary"])
		if not duel_seq.is_empty():
			btns.append(["되돌리기", _duel_undo, "normal"])
	var stage_name = {"tour1": "예선", "tour2": "준결승", "tour3": "결승"}.get(duel.tag, "")
	var ttl: String = duel.get("title", "")
	modal(ttl if ttl != "" else "비무대회 %s" % stage_name, "", btns, c, false, load("res://art/bg_duel.jpg"))

func _duel_add(card: Dictionary) -> void:
	if int(card.cost) > _qi_left():
		return
	duel_seq.append(card)
	_build_duel()

func _duel_undo() -> void:
	if not duel_seq.is_empty():
		duel_seq.pop_back()
	_build_duel()

func _duel_go() -> void:
	if duel_anim:
		return
	var hp_before = float(duel_st.hp_a)
	var hpb_before = float(duel_st.hp_b)
	var combos = g.combo_names(duel_seq)
	var intent_before: String = duel_st.intent
	# 무대 연출용 단계
	var steps = []
	for i in duel_seq.size():
		var cd: Dictionary = duel_seq[i]
		var cn = ""
		var read = false
		if i > 0:
			cn = g._combo_of(duel_seq[i - 1], cd)[0]
			if cn != "":
				read = g.read_mult(duel_st, cn) < 1.0
				var fresh = not duel_st.get("combos", []).has(cn)
				cn = tr_ui(cn) + (" · " + tr_ui("간파당함") if read else ("! " + tr_ui("첫 연계") if fresh else "!"))
		var tp = "검법" if g._is_attack(cd) else String(cd.type)
		var ainfo: Dictionary = D.ARTS.get(String(cd.id), {})
		steps.append({"type": tp, "col": Color(D.GRADE_COLOR[cd.grade]).lightened(0.25), "combo": cn, "read": read,
			"name": tr_ui(String(cd.name)), "grade": tr_ui(String(cd.grade)), "gcol": Color(D.GRADE_COLOR[cd.grade]),
			"fx": String(ainfo.get("fx", "")), "fxcol": Color(String(ainfo.get("fxcol", "#f2e6d0")))})
	var lines: Array = g.duel_play(duel_st, duel_seq)
	duel_lines.append("— %d합 —" % int(duel_st.round))
	duel_lines.append_array(lines)
	duel_seq = []
	if g.duel_over(duel_st):
		duel_done = true
		if int(duel_st.round) >= Game.DUEL_ROUNDS and float(duel_st.hp_a) > 0 and float(duel_st.hp_b) > 0:
			duel_lines.append("열두 합이 지나도록 승부가 나지 않았다. 남은 기세로 판정한다.")
	var crit = false
	for ln in lines:
		if String(ln).contains("회심"):
			crit = true
	if is_instance_valid(duel_stage) and duel_stage.is_inside_tree():
		duel_anim = true
		var blocker = Button.new()
		blocker.flat = true
		blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for st in ["normal", "hover", "pressed", "focus"]:
			blocker.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		var stg = duel_stage
		blocker.pressed.connect(func(): stg.speed = 0.3)
		overlay.add_child(blocker)
		overlay.mouse_filter = Control.MOUSE_FILTER_STOP
		# 출수하면 전투 무대가 보이게 맨 위로 부드럽게 올린다 (아래 무공 카드를 누르다 보면 무대가 화면 밖에 있음)
		await _scroll_modal_top()
		var dealt = hpb_before - float(duel_st.hp_b)
		var taken = hp_before - float(duel_st.hp_a)
		await stg.play(steps, dealt, taken, crit, tr_ui(intent_before), taken >= 0.5, float(duel_st.hp_a), float(duel_st.hp_b))
		if duel_done:
			await stg.finish(g.duel_won(duel_st), tr_ui("勝"), tr_ui("敗"))
		blocker.queue_free()
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		duel_anim = false
	_build_duel()

func _end_duel() -> void:
	modal_builder = Callable()
	var res: Dictionary = g.finish_battle(duel, g.duel_won(duel_st))
	render()
	for i in range(res.popups.size() - 1, -1, -1):
		queue.push_front(res.popups[i])
	g.save()  # 결과와 이어질 팝업을 바로 저장
	modal("비무 결과", res.text, [["확인", _next_popup, "primary"]])

# ---------------------------------------------------------------- 언어
# 한국어는 조사만 맞추고, 다른 언어는 번역표로 바꾼다
func tr_ui(text: String) -> String:
	if loc.lang == "ko":
		return josa(text)
	return loc.t(text)

func _saved_lang() -> String:
	if FileAccess.file_exists(SETTINGS_PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
		if typeof(d) == TYPE_DICTIONARY and d.has("lang"):
			return d.lang
	var os_lang = OS.get_locale_language()
	if os_lang == "ko":
		return "ko"
	if os_lang == "zh":
		return "zh"
	return "en"

func _load_fonts() -> void:
	# 중국어는 간체 글꼴, 한국어·영어는 한국어 글꼴(라틴 문자 포함)
	var pre = "zh_" if loc.lang == "zh" else ""
	f_body = load("res://fonts/%sbody.otf" % pre)
	f_bold = load("res://fonts/%sbold.otf" % pre)
	f_title = load("res://fonts/%stitle.otf" % pre)

func set_language(l: String) -> void:
	loc.set_lang(l)
	var f = FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"lang": l}))
	_load_fonts()
	_on_resize(true)
