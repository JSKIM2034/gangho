extends SceneTree
# 비무대회 전체 흐름: 제자 셋으로 출전 → 대진표 → 콤보 전투 → 다음 출전자 → 보상 → 다음 목표
func _init():
	seed(7)
	var g = load("res://scripts/game.gd").new()
	g.new_game()
	g.s.flags["debt_done"] = true
	for i in 2:
		var c = g._make_candidate(2); c.realm = 3; c.arts = {"자운심법": 80.0, "화산검법": 90.0, "낙매검": 60.0}; g.accept_recruit(c)
	for d in g.s.disciples:
		if not d.master:
			d.realm = 3; d.prog = 50.0; d.arts = {"자운심법": 80.0, "화산검법": 90.0, "매영신법": 60.0, "낙매검": 70.0}
	g.s.year = 4; g.s.month = 11
	var q: Array = g.end_month()
	var steps = 0
	while q.size() > 0 and steps < 50:
		steps += 1
		var p = q.pop_front()
		match p.kind:
			"event":
				if p.id in ["tournament", "tour_next"]:
					print("[", p.title, "] 선택지: ", p.choices)
					var r = g.resolve(p, 0)
					if r.text != "": print("  → ", r.text.replace("\n", " "))
					for i in range(r.popups.size() - 1, -1, -1): q.push_front(r.popups[i])
			"bracket":
				print("[대진표] ", p.foes, " 단계 ", p.stage, " 결과 ", p.results)
			"duel":
				var d = g.find(p.id)
				var st = g.duel_start(p)
				var cards = g.duel_cards(d)
				while not g.duel_over(st):
					var seq = g.duel_auto_pick(st, cards)
					var lines = g.duel_play(st, seq)
				print("[비무] ", p.name, "(", p.pow, ") vs ", p.enemy, "(", p.epow, ") → ", "승" if g.duel_won(st) else "패", " 합 ", st.round)
				var res = g.finish_battle(p, g.duel_won(st))
				print("  → ", res.text.replace("\n", " "))
				for i in range(res.popups.size() - 1, -1, -1): q.push_front(res.popups[i])
			"story":
				print("[", p.title, "] ", p.text.replace("\n", " ").left(140))
			"recruit":
				print("[", p.title, "] 후보 등급: ", p.cands.map(func(c): return c.rarity))
	print("다음 대회 ", g.tour_year(), "년 예선 무력 ", g.tour_pow(0), " 기록 ", g.s.flags.get("tour_history"))
	quit()
