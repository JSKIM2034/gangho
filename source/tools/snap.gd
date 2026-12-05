extends SceneTree
# 화면 캡처: xvfb-run godot -s tools/snap.gd -- W H 시나리오
var main
func _init():
	var args := OS.get_cmdline_user_args()
	var w := int(args[0]); var h := int(args[1]); var sc: String = args[2]
	DisplayServer.window_set_size(Vector2i(w, h))
	root.size = Vector2i(w, h)
	main = load("res://main.tscn").instantiate()
	if main.get_script() == null or not main.has_method("_start_new"):
		quit(1)
		return
	root.add_child(main)
	await process_frame
	await process_frame
	seed(42)
	main._start_new()
	await _settle()
	match sc:
		"main":
			main.queue.clear(); main.close_modal(); main.render()
			await _settle(); _save("main")
			main._go_tab("sect"); main._go_side("library"); await _settle(); _save("library")
		"report":
			main.queue.clear(); main.close_modal()
			main._end_month(); await _settle(); _save("report")
		"recruit":
			main.queue.clear(); main.close_modal()
			main.queue = [main.g._recruit_popup("첫 입문자", "간판이 다시 걸렸다는 소문에 산문 앞에 아이들이 찾아왔다. 한 명을 받아들일 수 있다.\n\n(카드를 눌러 뒤집어 보세요)", 3, 2)]
			main._next_popup(); await _settle(); _save("recruit_b")
			main._open_all(); await _settle(); _save("recruit_c")
		"battle":
			main.queue.clear(); main.close_modal()
			var d = main.g.master()
			main._start_battle(main.g._battle(d, "흑풍문 소문주 위철산", 46, "rival")); await _settle(); _save("battle_a")
			main._battle_step(0); await _settle(); main._battle_step(2); await _settle(); _save("battle_b")
		"play":
			for seed_i in 1:
				seed(seed_i * 101 + 5)
				main.g.delete_save(); main.queue.clear(); main.close_modal(); main._start_new(); await _settle()
				var n := 0
				while main.g.t() <= 49 and not main.g.s.over and n < 400:
					if main.g.s.month == 1: printerr("t=", main.g.t(), " money=", main.g.s.money)
					n += 1
					await _drain()
					for d in main.g.s.disciples:
						if d.master:
							d.action = "quest" if not main.g.s.flags.get("debt_done", false) else ("seclude" if int(d.realm) >= 2 and not d.enlightened and int(d.seclude) == 0 else "teach")
						else:
							d.action = ["sword", "qi", "quest", "rest"][(main.g.t() + int(d.id)) % 4]
						if main.g.can_break(d) and main.g.break_block_reason(d) == "":
							main._do_break(d, false); await _wait(1.6); main.close_modal()
					if main.g.can_open_gate() == "" and main.g.s.money > 80 and main.g.disciple_count() < main.g.capacity():
						main._open_gate(); await _settle(); await _drain()
					for f in ["숙소", "연무장", "장경각", "약방"]:
						if main.g.s.flags.get("debt_done", false) and main.g.s.money > 200:
							main._upgrade(f); main.close_modal()
					main._end_month(); await _settle()
				await _drain()
				var m = main.g.master()
				print("seed%d t=%d over=%s debt=%s champ=%s money=%d rep=%d n=%d master=%s lib=%s" % [seed_i, main.g.t(), main.g.s.over, main.g.s.flags.get("debt_done", false), main.g.s.flags.get("champion", false), main.g.s.money, main.g.s.rep, main.g.disciple_count(), main.g.D.REALMS[int(m.realm)], ",".join(main.g.s.library)])
			_save("play_end")
		"duel":
			main.queue.clear(); main.close_modal()
			main.g.s.flags["debt_done"] = true
			var d = main.g.s.disciples[1]
			d.realm = 3; d.arts = {"자운심법": 80.0, "화산검법": 90.0, "매영신법": 60.0, "낙매검": 70.0, "검심결": 40.0}
			main._show_bracket(main.g._bracket(0)); await _settle(); _save("bracket")
			main._start_duel(main.g._duel(d, "무당파", 85, "tour2")); await _settle(); _save("duel_a")
			main._duel_add(main.duel_cards[1]); main._duel_add(main.duel_cards[4]); await _settle(); _save("duel_b")
			main._duel_go(); await _settle(); _save("duel_c")
		"story":
			main.queue.clear(); main.close_modal()
			var gg = main.g
			gg.s.flags["debt_done"] = true; gg.s.flags["tour_count"] = 1; gg.s.flags["tour_year"] = 7; gg.s.year = 5
			gg._mem()["old_master"] = true
			var c = gg._make_candidate(2); c.secret = "멸문"; gg.accept_recruit(c); c.realm = 3
			var p = gg._main2_beat()
			main.queue = [p]; main._next_popup(); await _settle(); _save("story_a")
			main._choose(p, 0); await _settle(); _save("story_b")
			main.close_modal(); main.queue.clear()
			var sb = gg._secret_beat()
			main.queue = [sb]; main._next_popup(); await _settle(); _save("story_c")
			main._choose(sb, 0); main.close_modal(); main.queue.clear()
			main._go_side("log"); main._go_tab("log"); await _settle(); _save("story_log")
			main._start_duel(gg._duel(c, "혈사련", 120, "st_m3", "혈사련 간부 독수 사여홍", "협곡의 독수")); await _settle(); _save("story_duel")
		"finale":
			main.queue.clear(); main.close_modal()
			var gg = main.g
			var mm = gg._mem()
			mm["old_master"] = true; mm["relief"] = true; mm["truce"] = true; mm["mediator"] = true; mm["zhongnan"] = "defended"; mm["retired_name"] = "윤청"
			var d = gg.s.disciples[2]; d.realm = 7; gg._story()["main4"] = 6; gg._story()["main3"] = 6; gg._story()["main2"] = 5
			mm["heir"] = int(d.id)
			var p = gg._finale_beat()
			main.queue = [p]; main._next_popup(); await _settle(); _save("finale")
			var p2 = gg._main4_beat()
			gg._story()["main4"] = 1; gg._story()["main4_t"] = -99
			var p3 = gg._main4_beat()
			main.queue = [p3]; main._next_popup(); await _settle(); _save("famine")
		"break":
			main.queue.clear(); main.close_modal()
			var d = main.g.s.disciples[1]; d.prog = 100.0; main.render(); await _settle(); _save("break_a")
			main._show_break(d); await _settle(); _save("break_b")
	quit()
func _wait(sec):
	await create_timer(sec).timeout
func _drain():
	var guard := 0
	while not main.cur.is_empty() and guard < 60:
		guard += 1
		var p = main.cur
		match p.kind:
			"report", "story":
				main._next_popup()
			"event":
				main._choose(p, 0); await _settle()
				if main.cur == p: main._next_popup()
			"recruit":
				main._accept(p.cands[0]); await _settle(); main._next_popup()
			"battle":
				while not main.battle_done:
					main._battle_step(randi() % 3)
				main._end_battle(); await _settle(); main._next_popup()
			"bracket":
				main._next_popup()
			"duel":
				while not main.duel_done:
					for cd in main.g.duel_auto_pick(main.duel_st, main.duel_cards):
						main._duel_add(cd)
					main._duel_go()
				main._end_duel(); await _settle(); main._next_popup()
			"ending":
				return
		await _settle()
func _settle():
	for i in 8: await process_frame
func _save(n):
	var img = root.get_texture().get_image()
	img.save_png("/tmp/snap_%s_%dx%d.png" % [n, root.size.x, root.size.y])
