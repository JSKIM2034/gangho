extends SceneTree
# 내보내기 두 갈래 점검: godot --headless -s tools/test_release.gd
# 1) 하산하면 외문 제자가 되어 매달 은자를 보내오는지  2) 파문하면 명성·심마가 바뀌고 기록되는지
# 3) 문주·소문주는 못 내보내는지  4) 파문 제자가 산문 사건·비무대회에 다시 나오는지  5) 저장·불러오기
var fails := 0

func check(ok: bool, what: String) -> void:
	print(("통과 " if ok else "실패 ") + what)
	if not ok:
		fails += 1

func _init():
	seed(7)
	var g = load("res://scripts/game.gd").new()
	var D = g.D
	g.new_game()
	var yun = g.find_by_name("윤청")
	var baek = g.find_by_name("백무진")
	check(g.release_block(g.master()) != "", "문주는 내보낼 수 없음")
	check(g.send_down(int(g.master().id)) != "", "문주 하산 거부")
	# 하산
	yun.realm = 2
	var n0: int = g.disciple_count()
	check(g.send_down(int(yun.id)) == "", "윤청 하산")
	check(g.disciple_count() == n0 - 1, "자리가 하나 빔")
	check(g.outer().size() == 1 and g.outer()[0].name == "윤청", "외문 제자 목록에 윤청")
	check(g.outer()[0].job == "표국 호위", "일류는 표국 호위 (%s)" % g.outer()[0].job)
	var lines = []
	var m0: int = g.s.money
	g._outer_month(lines)
	check(g.s.money - m0 == D.OUTER_MONEY[2], "매달 은자 +%d" % (g.s.money - m0))
	check(lines.size() == 1 and String(lines[0].text).contains("윤청"), "보고에 외문 제자 소식")
	# 한 달 보내기 전체에도 들어가는지
	g.s.money = 1000
	var pops = g.end_month()
	var found = false
	for l in pops[0].lines:
		if l.who == "외문":
			found = true
	check(found, "한 달 보고서에 외문 줄")
	# 파문
	var c = g._make_candidate(1)
	g.accept_recruit(c)
	var rep0: int = g.s.rep
	baek.mind = 0.0
	check(g.expel(int(c.id)) == "", "새 제자 파문")
	check(g.s.rep == maxi(0, rep0 - D.EXPEL_REP), "명성 -%d" % D.EXPEL_REP)
	check(float(baek.mind) >= D.EXPEL_MIND, "남은 제자 심마 상승")
	check(g.expelled().size() == 1, "파문 명부에 기록")
	check(g.find(int(c.id)).is_empty(), "파문한 제자는 문파에서 사라짐")
	# 소문주는 못 내보냄
	baek["heir"] = true
	check(g.expel(int(baek.id)) != "", "소문주 파문 거부")
	baek.erase("heir")
	# 외문 제자 수 제한
	for i in 8:
		var k = g._make_candidate(0)
		g.accept_recruit(k)
		g.send_down(int(k.id))
	check(g.outer().size() == D.OUTER_MAX, "외문 제자는 %d명까지" % D.OUTER_MAX)
	# 파문 제자 사건: 1년 뒤 산문에 나타남
	check(g._exile_candidate().is_empty(), "파문 직후엔 안 나타남")
	g.s.year += 1
	g.s.month = 6
	var e: Dictionary = g._exile_candidate()
	check(not e.is_empty(), "1년 뒤 파문 제자 사건 후보")
	var ev: Dictionary = g._ev_exile(e)
	check(ev.ctx.name == c.name and int(ev.ctx.epow) > 0, "사건에 이름과 무력 (%d)" % int(ev.ctx.epow))
	var out = g.resolve(ev, 0)
	check(out.popups.size() == 1 and out.popups[0].kind == "duel" and out.popups[0].tag == "exile", "싸우기를 고르면 비무")
	var r1 = g.finish_battle(out.popups[0], true)
	check(String(r1.text).contains(c.name), "이기면 결과에 이름")
	check(g._exile_candidate().is_empty(), "한 번 나온 뒤 2년 동안은 안 나옴")
	var ev2 = g._ev_exile(e)
	var money_b: int = g.s.money
	g.resolve(ev2, ev2.choices.size() - 1)
	check(g.s.money < money_b, "은자로 돌려보내기")
	# 비무대회: 파문 제자가 다른 문파 대표로
	g.s.flags["debt_done"] = true
	var picked = false
	for i in 20:
		g._pick_tour_exile()
		if g.s.flags.has("tour_exile"):
			picked = true
			break
	check(picked, "비무대회 상대로 파문 제자가 뽑힘")
	var st := int(g.s.flags.tour_exile.stage)
	var arr: Array = g._tour_duel(g.find_by_name("백무진"), st, ["tour1", "tour2", "tour3"][st])
	check(arr.size() == 2 and arr[0].kind == "story" and String(arr[1].enemy).contains(c.name), "대회 대진에 낯익은 이름 (%s)" % arr[1].enemy)
	var other := (st + 1) % 3
	check(g._tour_duel(g.find_by_name("백무진"), other, "tour1").size() == 1, "다른 판은 그대로")
	# 저장과 불러오기
	g.s["saved_at"] = 0
	g.save()
	var g2 = load("res://scripts/game.gd").new()
	check(g2.load_game(), "불러오기")
	check(g2.outer().size() == D.OUTER_MAX and g2.expelled().size() == 1, "외문·파문 명부가 저장됨")
	check(g2.outer_income() > 0, "불러온 뒤에도 매달 은자 (%d)" % g2.outer_income())
	# 예전 저장(명부 없음)도 그대로 열림
	var old = g.s.duplicate(true)
	old.erase("outer")
	old.erase("expelled")
	var f = FileAccess.open("user://save.json", FileAccess.WRITE)
	old["saved_at"] = Time.get_unix_time_from_system() + 100000
	f.store_string(JSON.stringify(old))
	f.close()
	var g3 = load("res://scripts/game.gd").new()
	check(g3.load_game() and g3.outer().is_empty() and g3.expelled().is_empty(), "예전 저장은 빈 명부로 열림")
	var lines3 = []
	g3._outer_month(lines3)
	check(lines3.is_empty() and g3._exile_candidate().is_empty(), "예전 저장에 아무 일 없음")
	g3.delete_save()
	print("실패 %d" % fails)
	quit(1 if fails > 0 else 0)
