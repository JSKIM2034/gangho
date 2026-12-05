extends SceneTree
# 언어별 화면 캡처 + 화면에 남은 한글 찾기
var main
var hangul: RegEx
var left = {}
func _init():
	hangul = RegEx.new(); hangul.compile("[가-힣]")
	var a := OS.get_cmdline_user_args()
	var w := int(a[0]); var h := int(a[1]); var lang: String = a[2]
	DisplayServer.window_set_size(Vector2i(w, h)); root.size = Vector2i(w, h)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 6: await process_frame
	main.g.delete_save()
	main.set_language(lang)
	for i in 10: await process_frame
	await _shot("title", lang)
	seed(3)
	main._start_new(); await _settle(); await _shot("intro", lang)
	main.queue.clear(); main.close_modal(); main.render(); await _settle()
	await _shot("main", lang)
	main._go_side("library"); main._go_tab("library"); await _settle(); await _shot("library", lang)
	main._go_side("log"); main._go_tab("log"); await _settle(); await _shot("log", lang)
	main._go_side("sect"); main._go_tab("sect"); await _settle(); await _shot("sect", lang)
	main._go_tab("disciples"); main.render(); await _settle()
	main._show_detail(main.g.master()); await _settle(); await _shot("detail", lang)
	main.close_modal()
	var d = main.g.s.disciples[1]; d.prog = 100.0; main.render(); await _settle()
	main._show_break(d); await _settle(); await _shot("break", lang)
	main.close_modal()
	main._end_month(); await create_timer(0.8).timeout; await _shot("anim", lang)
	await create_timer(1.5).timeout; await _settle(); await _shot("report", lang)
	main.queue.clear(); main.close_modal()
	main.queue = [main.g._recruit_popup("첫 입문자", "간판이 다시 걸렸다는 소문에 산문 앞에 아이들이 찾아왔다. 한 명을 받아들일 수 있다.\n\n(카드를 눌러 뒤집어 보세요)", 3, 2)]
	main._next_popup(); await _settle(); main._open_all(); await _settle(); await _shot("recruit", lang)
	main.close_modal(); main.queue.clear()
	main.g.s.flags["debt_done"] = true
	d.realm = 3; d.arts = {"자운심법": 80.0, "화산검법": 90.0, "매영신법": 60.0, "낙매검": 70.0, "검심결": 40.0}
	main._show_bracket(main.g._bracket(0)); await _settle(); await _shot("bracket", lang)
	main._start_duel(main.g._duel(d, "무당파", 85, "tour2")); await _settle()
	main._duel_add(main.duel_cards[1]); main._duel_add(main.duel_cards[4]); main._duel_go(); await _settle(); await _shot("duel", lang)
	main._duel_add(main.duel_cards[1]); main._duel_add(main.duel_cards[4]); await _settle(); await _shot("duel2", lang)
	main.close_modal()
	var bb = main.g._battle(d, "", 60, "bandit"); bb.sect = "흑호채 졸개떼"; bb.enemy = "흑호채 졸개떼"
	main._start_duel(bb); await _settle()
	main._duel_add(main.duel_cards[2]); main._duel_add(main.duel_cards[1]); main._duel_go(); await _settle(); await _shot("battle", lang)
	main.close_modal()
	var gg = main.g
	var mm = gg._mem(); mm["old_master"] = true; mm["relief"] = true; mm["truce"] = true; mm["mediator"] = true; mm["zhongnan"] = "defended"; mm["retired_name"] = "윤청"
	d.realm = 7; gg._story()["main4"] = 6; gg._story()["main3"] = 6; gg._story()["main2"] = 5
	gg._set_step("main4", 6); gg._set_step("main5", 6)
	main.queue = [gg._finale_beat()]; main._next_popup(); await _settle(); await _shot("finale", lang)
	main.close_modal(); main.queue.clear()
	while gg.disciple_count() < gg.capacity():
		gg.accept_recruit(gg._make_candidate(0))
	main.queue = [gg._recruit_popup("우승의 명성", "우승 소식이 퍼지자 천하의 인재들이 산문을 두드렸다. 한 명을 받아들일 수 있다.", 3, 3)]
	main._next_popup(); await _settle(); main._open_all(); await _settle(); await _shot("recruit_full", lang)
	main.recruit_release = main.recruit.cands[0]; main._build_recruit(); await _settle(); await _shot("release", lang)
	main.close_modal(); main.queue.clear()
	main._show_endings(); await _settle(); await _shot("endings", lang)
	print("화면에 남은 한글 (", lang, "): ", left.size())
	for k in left: print("  ", k.replace("\n", "⏎").left(120), "   @", left[k])
	quit()

func _settle():
	for i in 8: await process_frame

func _shot(n, lang):
	_scan(root, n)
	root.get_texture().get_image().save_png("/tmp/i18n_%s_%s_%dx%d.png" % [lang, n, root.size.x, root.size.y])

func _scan(node, where):
	if node is Label or node is Button:
		var t: String = node.text
		if hangul.search(t) != null and node.is_visible_in_tree():
			left[t] = where
	for c in node.get_children():
		_scan(c, where)
