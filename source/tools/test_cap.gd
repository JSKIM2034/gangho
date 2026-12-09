extends SceneTree
# 등급별 그릇 점검: godot --headless -s tools/test_cap.gd
# 1) 등급마다 그릇이 맞게 정해지는지  2) 그릇에 닿으면 수련도가 멈추고 돌파가 막히는지
# 3) 그릇 도입 전 저장을 불러오면 이미 높이 오른 제자는 지금 경지가 그릇이 되는지
var fails := 0

func check(ok: bool, what: String) -> void:
	print(("통과 " if ok else "실패 ") + what)
	if not ok:
		fails += 1

func _init():
	seed(11)
	var g = load("res://scripts/game.gd").new()
	var D = g.D
	g.new_game()
	check(g.cap_of(g.master()) == D.MASTER_CAP, "문주 그릇 = 자연경")
	var yun = g.find_by_name("윤청")
	var baek = g.find_by_name("백무진")
	check(g.cap_of(yun) == 2, "윤청(평범한 아이) 그릇 = 일류")
	check(g.cap_of(baek) == 3, "백무진(무가의 자제) 그릇 = 절정")
	for r in 4:
		var c = g._make_candidate(r)
		check(g.cap_of(c) == int(D.RARITY[r].cap), "%s 후보 그릇 = %s" % [D.RARITY[r].id, D.REALMS[g.cap_of(c)]])
	# 그릇에 닿은 제자
	yun.realm = 2
	yun.prog = 95.0
	yun.injury = 0
	yun.action = "qi"
	var lines = []
	for i in 6:
		yun.fatigue = 0.0
		g._act(yun, false, lines)
	check(float(yun.prog) <= 100.0, "그릇에 닿으면 수련도는 100에서 멈춤 (%d)" % int(yun.prog))
	check(not g.can_break(yun), "그릇에 닿으면 돌파 버튼이 없음")
	var told = false
	for l in lines:
		if String(l.text).begins_with("그릇의 끝에 닿았다"):
			told = true
	check(told, "그릇의 끝 안내가 나옴")
	# 그릇 아래인 제자는 그대로 돌파 가능
	baek.realm = 2
	baek.prog = 100.0
	baek.seclude = 0
	check(g.can_break(baek), "그릇이 남은 제자는 돌파 가능")
	# 예전 저장 옮기기
	var old = g.s.duplicate(true)
	for d in old.disciples:
		d.erase("cap")
	old.disciples[1]["realm"] = 4  # 평범한 아이가 이미 초절정
	var f = FileAccess.open("user://save.json", FileAccess.WRITE)
	old["saved_at"] = Time.get_unix_time_from_system() + 100000
	f.store_string(JSON.stringify(old))
	f.close()
	var g2 = load("res://scripts/game.gd").new()
	check(g2.load_game(), "예전 저장 불러오기")
	check(g2.cap_of(g2.s.disciples[1]) == 4, "그릇보다 높이 오른 제자는 지금 경지(초절정)가 그릇")
	check(g2.cap_of(g2.s.disciples[2]) == 3, "나머지는 등급대로 (무가 = 절정)")
	check(g2.cap_of(g2.master()) == D.MASTER_CAP, "예전 저장의 문주 그릇 = 자연경")
	g2.delete_save()
	print("실패 %d" % fails)
	quit(1 if fails > 0 else 0)
