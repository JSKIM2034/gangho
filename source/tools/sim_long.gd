extends SceneTree
# 긴 자동 플레이: 각 부가 언제 끝나는지, 경지는 언제 오르는지
var g
var releases = 0
func _init():
	for seed_i in 4:
		seed(seed_i * 977 + 13)
		g = load("res://scripts/game.gd").new()
		releases = 0
		var q: Array = g.new_game()
		var marks = {}
		var realm_year = {}
		while g.t() <= 12 * 30 and not g.s.over:
			_drain(q)
			_plan()
			q = g.end_month()
			var st = g._story()
			for k in ["tiger", "main2", "main3", "main4", "main5", "finale"]:
				var done = {"tiger": 3, "main2": 5, "main3": 6, "main4": 6, "main5": 6, "finale": 1}[k]
				if int(st.get(k, 0)) >= done and not marks.has(k):
					marks[k] = g.t()
			if g.s.flags.get("debt_done", false) and not marks.has("debt"):
				marks["debt"] = g.t()
			var m = g.master()
			var best = 0
			for d in g.s.disciples:
				if not d.master: best = max(best, int(d.realm))
			for r in range(2, 8):
				if int(m.realm) >= r and not realm_year.has("문주" + str(r)): realm_year["문주" + str(r)] = g.t()
				if best >= r and not realm_year.has("제자" + str(r)): realm_year["제자" + str(r)] = g.t()
			if marks.has("finale"):
				break
		var out = []
		for k in ["debt", "tiger", "main2", "main3", "main4", "main5", "finale"]:
			out.append("%s:%s" % [k, ("%.1f년" % (marks[k] / 12.0)) if marks.has(k) else "-"])
		var rr = []
		for k in ["문주3", "문주5", "문주6", "문주7", "제자3", "제자5", "제자6", "제자7"]:
			rr.append("%s:%s" % [k, ("%.1f" % (realm_year[k] / 12.0)) if realm_year.has(k) else "-"])
		print("seed", seed_i, " over=", g.s.over, " | ", ", ".join(out), " | ", ", ".join(rr), " | 대회 ", g.s.flags.get("tour_history", []), " 제자수 ", g.disciple_count(), " 하산 ", releases)
	quit()

func _strongest_idx(choices: Array) -> int:
	var best = 0; var bp = -1
	for i in choices.size():
		var c: String = choices[i]
		var a = c.find("무력 ")
		if a >= 0:
			var p = int(c.substr(a + 3).to_int())
			if p > bp: bp = p; best = i
	return best

func _drain(q: Array):
	var guard = 0
	while q.size() > 0 and guard < 80:
		guard += 1
		var p = q.pop_front()
		match p.kind:
			"event":
				var idx = 0
				if p.choices.size() > 1 and String(p.choices[0]).contains("무력"):
					idx = _strongest_idx(p.choices)
				var r = g.resolve(p, idx)
				q = r.popups + q
			"recruit":
				var best = p.cands[0]
				for c in p.cands:
					if int(c.rarity) > int(best.rarity): best = c
				g.accept_recruit(best)
			"battle":
				var st = {"hp_a": 100.0, "hp_b": 100.0, "pa": max(1, p.pow), "pb": p.epow, "round": 0}
				while st.hp_a > 0 and st.hp_b > 0 and st.round < 10:
					g.duel_step(st, randi() % 3)
				var r = g.finish_battle(p, st.hp_b <= 0 or (st.round >= 10 and st.hp_a > st.hp_b))
				q = r.popups + q
			"duel":
				var st = g.duel_start(p); var cards = g.duel_cards(g.find(p.id))
				while not g.duel_over(st): g.duel_play(st, g.duel_auto_pick(st, cards))
				var r = g.finish_battle(p, g.duel_won(st))
				q = r.popups + q

func _plan():
	var m = g.master()
	var debt_done = g.s.flags.get("debt_done", false)
	for d in g.s.disciples:
		if g.can_break(d) and g.break_block_reason(d) == "":
			g.try_break(d, g.s.elixir > 0)
	var questers = 0
	for d in g.s.disciples:
		if d.master:
			if not debt_done or g.s.money < 60:
				d.action = "quest"
			elif int(d.realm) >= 2 and not d.enlightened and float(d.prog) >= 60:
				d.action = "seclude"
			else:
				d.action = "teach"
			continue
		if float(d.fatigue) > 60 or float(d.mind) > 55:
			d.action = "rest"
		elif (g.s.money < 80 or not debt_done) and questers < 1 and g.t() > 3:
			d.action = "quest"; questers += 1
		elif int(d.realm) >= 2 and not d.enlightened and float(d.prog) >= 70 and int(d.seclude) == 0:
			d.action = "seclude"
		else:
			d.action = "sword" if float(d.mind) > 30 else "qi"
	# 그릇의 끝에 닿은 제자가 있으면 더 큰 그릇의 아이를 받으려고 산문을 연다 (자리가 차 있으면 하산시키고 받기)
	var stuck = {}
	for d in g.s.disciples:
		if not d.master and not d.get("heir", false) and g.at_cap(d) and (stuck.is_empty() or g.cap_of(d) < g.cap_of(stuck)):
			stuck = d
	var full = g.disciple_count() >= g.capacity()
	if g.can_open_gate() == "" and g.s.money > 70 and g.t() > 4 and (not full or not stuck.is_empty()):
		var p = g.open_gate()
		var best = p.cands[0]
		for c in p.cands:
			if int(c.rarity) > int(best.rarity): best = c
		if not full:
			g.accept_recruit(best)
		elif g.cap_of(best) > g.cap_of(stuck):
			g.release_and_accept(int(stuck.id), best)
			releases += 1
	if debt_done:
		for f in ["연무장", "숙소", "장경각", "약방"]:
			if int(g.s.fac[f]) < 10 and g.s.money > g.fac_cost(f) + 120:
				g.upgrade(f)
