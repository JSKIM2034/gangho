extends SceneTree
# 흑호채 외전 + 5부를 선택 조합별로 끝까지 돌려 보고, 나온 문장이 모두 번역되는지 본다
var locs = {}
var hangul: RegEx
var bad = []
func _chk(s):
	if typeof(s) != TYPE_STRING or s == "": return
	for l in locs:
		var r: String = locs[l].t(s)
		for para in r.split("\n"):
			if hangul.search(para) and not bad.has(para):
				bad.append(para)
func _init():
	hangul = RegEx.new(); hangul.compile("[가-힣]")
	for l in ["en", "zh"]:
		var lc = load("res://scripts/loc.gd").new(); lc.set_lang(l); locs[l] = lc
	var combos = [
		{"seed": 1, "pick": 0, "mem": {"truce": true, "zhongnan": "defended", "relief": true, "avenger": -1}},
		{"seed": 2, "pick": 1, "mem": {"zhongnan": "betrayed"}},
		{"seed": 3, "pick": 2, "mem": {"mediator": true, "relief_hands": true, "namgung": "returned"}},
		{"seed": 4, "pick": 1, "mem": {"truce": true, "relief": true, "avenger": 99}},
	]
	for cb in combos:
		seed(cb.seed)
		var g = load("res://scripts/game.gd").new()
		g.new_game()
		g.s.flags["debt_done"] = true
		g.s.year = 2; g.s.month = 1
		var pick: int = cb.pick
		print("\n===== 조합 ", pick, " =====")
		for i in 3:
			var c = g._make_candidate(2); g.accept_recruit(c)
		for d in g.s.disciples:
			d.realm = maxi(int(d.realm), 3); d.arts = {"자운심법": 90.0, "화산검법": 100.0, "매영신법": 80.0, "낙매검": 90.0}
		if cb.mem.get("avenger", -1) == 99:
			cb.mem["avenger"] = int(g.s.disciples[1].id)
		var months = 0
		var phase = 0
		while months < 150:
			months += 1
			if phase == 0 and g._step("tiger") >= 3:
				phase = 1
				for k in cb.mem: g._mem()[k] = cb.mem[k]
				g._story()["main2"] = 5; g._set_step("main3", 6); g._set_step("main4", 6)
				g._mem()["gwak_words"] = true
				for d in g.s.disciples:
					d.realm = 5 if not d.master else 6; d.arts = {"자운심법": 100.0, "화산검법": 100.0, "매영신법": 100.0, "낙매검": 100.0, "검심결": 100.0, "홍매신공": 100.0, "매화만개검": 100.0}
			if phase == 1 and g._step("finale") > 0:
				break
			if phase == 1 and g._step("main5") >= 6 and g._step("finale") == 0:
				g.s.disciples[0].realm = 7
			for d in g.s.disciples: d.injury = 0; d.seclude = 0
			var q: Array = g.end_month()
			while q.size() > 0:
				var p = q.pop_front()
				if p.kind == "event" and String(p.id).begins_with("st_"):
					var idx = mini(pick, p.choices.size() - 1)
					if p.id in ["st_t0", "st_t1", "st_p3", "st_p4f"]: idx = 0
					_chk(p.title); _chk(p.text)
					for c in p.choices: _chk(c)
					print(g.date_text(), " [", p.title, "] ", p.text.replace("\n", " ").left(100), "…  →선택: ", p.choices[idx])
					var r = g.resolve(p, idx)
					_chk(r.text)
					if r.text != "": print("   → ", r.text.replace("\n", " ").left(140))
					q = r.popups + q
				elif p.kind == "duel":
					var st = g.duel_start(p); var cards = g.duel_cards(g.find(p.id))
					while not g.duel_over(st): g.duel_play(st, g.duel_auto_pick(st, cards))
					_chk(p.title); _chk(p.enemy); _chk(p.get("intro", "")); _chk(g.SECT_AI[p.sect].trait)
					var r = g.finish_battle(p, g.duel_won(st))
					_chk(r.text)
					print("   [", p.title, "] ", p.name, "(", p.pow, ") vs ", p.enemy, "(", p.epow, ") ", "승" if g.duel_won(st) else "패", " → ", r.text.replace("\n", " ").left(80))
					q = r.popups + q
				elif p.kind == "story" and p.title == "자연경":
					pass
		print("엔딩: ", g._mem().get("ending", "-"))
		print("진행: ", g.story_lines())
		for l in g.story_lines(): _chk(l)
		for l in g._part5_lines():
			print("  ", l); _chk(l)
	print("\n번역 안 된 문장: ", bad.size())
	for b in bad: print("  ", b)
	quit()
