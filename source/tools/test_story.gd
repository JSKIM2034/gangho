extends SceneTree
# 이야기 줄기 전체를 자동으로 진행해 본다 (기억 있음/없음 두 판)
func _init():
	for variant in [true, false]:
		seed(11 if variant else 5)
		var g = load("res://scripts/game.gd").new()
		g.new_game()
		g.s.flags["debt_done"] = true
		g.s.flags["tour_count"] = 1; g.s.flags["tour_year"] = 7
		g.s.year = 5; g.s.month = 1
		if variant:
			g._mem()["old_master"] = true; g._mem()["spy"] = "released"; g.s.flags["rival_won"] = true
		for sec in ["멸문", "첩자"]:
			var c = g._make_candidate(2); c.secret = sec; g.accept_recruit(c); c.joined = 0
		for d in g.s.disciples:
			if not d.master:
				d.realm = 3; d.prog = 30.0; d.arts = {"자운심법": 90.0, "화산검법": 100.0, "매영신법": 80.0, "낙매검": 90.0, "검심결": 60.0}
		print("===== 기억 ", "있음" if variant else "없음", " =====")
		var months = 0
		while months < 30 and int(g._story().main2) < 5:
			months += 1
			for d in g.s.disciples: d.injury = 0
			var q: Array = g.end_month()
			while q.size() > 0:
				var p = q.pop_front()
				if p.kind == "event" and String(p.id).begins_with("st_"):
					print(g.date_text(), " [", p.title, "] ", p.text.replace("\n", " ").left(90), "…")
					var r = g.resolve(p, 0)
					if r.text != "": print("   → ", r.text.replace("\n", " ").left(110))
					q = r.popups + q
				elif p.kind == "duel":
					var st = g.duel_start(p); var cards = g.duel_cards(g.find(p.id))
					while not g.duel_over(st): g.duel_play(st, g.duel_auto_pick(st, cards))
					var r = g.finish_battle(p, g.duel_won(st))
					print("   [", p.title, "] ", p.name, " vs ", p.enemy, " ", "승" if g.duel_won(st) else "패", " → ", r.text.replace("\n", " ").left(90))
		print("진행: ", g.story_lines())
		print("장경각: ", g.s.library)
	quit()
