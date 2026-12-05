extends SceneTree
# 자동 플레이로 밸런스 점검: godot --headless -s tools/sim.gd

func _init():
	var results := []
	if load("res://scripts/game.gd") == null:
		quit()
		return
	for seed_i in 20:
		seed(seed_i * 7919 + 3)
		var g = load("res://scripts/game.gd").new()
		var pops: Array = g.new_game()
		var breaks := []
		while g.t() <= 24 and not g.s.over:
			_handle(g, pops, breaks)
			# 행동 정하기
			for d in g.s.disciples:
				if d.master:
					d.action = "quest"
					if g.s.flags.get("debt_done", false) and int(d.realm) == 2 and not d.enlightened:
						d.action = "seclude"
				elif float(d.fatigue) > 60:
					d.action = "rest"
				elif float(d.mind) > 50:
					d.action = "sword"
				else:
					d.action = "sword" if g.t() % 2 == 0 else "qi"
				if g.can_break(d) and g.break_block_reason(d) == "":
					var r = g.try_break(d, g.s.elixir > 0)
					breaks.append("%d:%s %s->%s" % [g.t(), d.name, "ok" if r.ok else "fail", g.D.REALMS[int(d.realm)]])
			if g.t() >= 3 and g.can_open_gate() == "" and g.s.money > 60 and g.disciple_count() < g.capacity() and g.t() > 6:
				var p = g.open_gate()
				g.accept_recruit(p.cands[0])
			if g.t() == 12 and g.s.money < g.s.debt:
				pass
			pops = g.end_month()
		var m = g.master()
		var best = 0
		for d in g.s.disciples:
			if not d.master:
				best = max(best, int(d.realm))
		results.append("seed%d over=%s debt_done=%s money=%d rep=%d n=%d master=%s best_disc=%s | %s" % [seed_i, g.s.over, g.s.flags.get("debt_done", false), g.s.money, g.s.rep, g.disciple_count(), g.D.REALMS[int(m.realm)], g.D.REALMS[best], ", ".join(breaks)])
	for r in results:
		print(r)
	quit()

func _handle(g, pops: Array, breaks: Array):
	var q := pops.duplicate()
	while q.size() > 0:
		var p = q.pop_front()
		match p.kind:
			"event":
				var res = g.resolve(p, 0)
				q.append_array(res.popups)
			"recruit":
				var best = p.cands[0]
				for c in p.cands:
					if int(c.rarity) > int(best.rarity):
						best = c
				g.accept_recruit(best)
			"battle":
				var st = {"hp_a": 100.0, "hp_b": 100.0, "pa": p.pow, "pb": p.epow, "round": 0}
				while st.hp_a > 0 and st.hp_b > 0 and st.round < 12:
					g.duel_step(st, randi() % 3)
				var won = st.hp_b <= 0 or (st.round >= 12 and st.hp_a > st.hp_b)
				breaks.append("%d:battle %s %d vs %d %s" % [g.t(), p.tag, p.pow, p.epow, "W" if won else "L"])
				var res = g.finish_battle(p, won)
				q.append_array(res.popups)
