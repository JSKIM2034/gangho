extends SceneTree
# 자동으로 20년을 진행하며 나오는 모든 문장을 영어/중국어로 바꿔 보고, 한글이 남는 것을 모은다
var g
var locs = {}
var bad = {}
var hangul: RegEx
func _init():
	hangul = RegEx.new(); hangul.compile("[가-힣]")
	for l in ["en", "zh"]:
		var lc = load("res://scripts/loc.gd").new(); lc.set_lang(l); locs[l] = lc
	var sim = load("res://tools/sim_long.gd")
	for seed_i in 3:
		seed(seed_i * 31 + 7)
		g = load("res://scripts/game.gd").new()
		var q: Array = g.new_game()
		var n = 0
		while g.t() <= 12 * 22 and not g.s.over:
			_drain(q)
			_plan()
			q = g.end_month()
			for line in g.story_lines(): _chk(line)
			_chk(g.date_text())
			for d in g.s.disciples:
				_chk(d.name)
		for l in g.s.log: _chk(l)
	var keys = bad.keys()
	print("한글이 남은 문장: ", keys.size())
	for k in keys.slice(0, 60):
		print("  ", k.replace("\n", "⏎").left(150), "  →  ", bad[k].replace("\n", "⏎").left(120))
	quit()

func _chk(s):
	if typeof(s) != TYPE_STRING or s == "": return
	for l in locs:
		var r = locs[l].t(s)
		if hangul.search(r) != null:
			bad[s] = r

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
		_chk(p.get("title", "")); _chk(p.get("text", ""))
		match p.kind:
			"report":
				for l in p.lines: _chk(l.text); _chk(l.who)
			"event":
				for c in p.choices: _chk(c)
				var idx = randi() % p.choices.size()
				if String(p.choices[0]).contains("무력") and randf() < 0.7:
					idx = _strongest_idx(p.choices)
				var r = g.resolve(p, idx)
				_chk(r.text)
				q = r.popups + q
			"recruit":
				for c in p.cands: _chk(c.name); _chk(c.trait)
				g.accept_recruit(p.cands[randi() % p.cands.size()])
			"bracket":
				for f in p.foes: _chk(f); _chk("%s 대표" % f)
			"battle", "duel":
				_chk(p.name); _chk(p.enemy)
				var won = randf() < 0.6
				if p.kind == "duel":
					var st = g.duel_start(p); var cards = g.duel_cards(g.find(p.id))
					for c in cards: _chk(c.name); _chk(c.desc); _chk("%s\n내공 %d · %s" % [c.name, int(c.cost), c.desc])
					_chk(st.intent); _chk(g.INTENT_DESC.get(st.intent, ""))
					while not g.duel_over(st):
						var seq = g.duel_auto_pick(st, cards)
						for cn in g.combo_names(seq): _chk(cn)
						for l in g.duel_play(st, seq): _chk(l)
					won = g.duel_won(st)
				else:
					var st = {"hp_a": 100.0, "hp_b": 100.0, "pa": max(1, p.pow), "pb": p.epow, "round": 0}
					while st.hp_a > 0 and st.hp_b > 0 and st.round < 10:
						for l in g.duel_step(st, randi() % 3): _chk(l)
					won = st.hp_b <= 0
				var r = g.finish_battle(p, won)
				_chk(r.text)
				q = r.popups + q
			"story", "ending":
				pass

func _plan():
	for d in g.s.disciples:
		if g.can_break(d):
			_chk(g.break_block_reason(d))
			if g.break_block_reason(d) == "":
				var r = g.try_break(d, g.s.elixir > 0); _chk(r.title); _chk(r.text)
		var acts = g.allowed_actions(d)
		d.action = acts[randi() % acts.size()]
		if d.action == "seclude" and randf() < 0.7: d.action = "sword"
		if not g.s.flags.get("debt_done", false) and d.master: d.action = "quest"
	if g.can_open_gate() == "" and g.s.money > 70 and g.disciple_count() < g.capacity():
		var p = g.open_gate()
		_chk(p.title); _chk(p.text)
		g.accept_recruit(p.cands[0])
	for f in ["연무장", "숙소", "장경각", "약방"]:
		_chk(g.fac_text(f, int(g.s.fac[f])))
		if g.s.flags.get("debt_done", false) and int(g.s.fac[f]) < 10 and g.s.money > g.fac_cost(f) + 120:
			var m = g.upgrade(f); _chk(m)
