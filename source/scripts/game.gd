extends RefCounted
# 게임 규칙과 상태. 화면(UI)과 분리되어 있어서 자동 시뮬레이션으로도 돌릴 수 있다.

const D = preload("res://scripts/data.gd")
const SAVE_PATH := "user://save.json"

var s: Dictionary = {}

# ---------------------------------------------------------------- 시작 / 저장

func new_game() -> Array:
	s = {
		"year": 1, "month": 1,
		"money": D.START_MONEY, "debt": D.DEBT, "rep": 5, "elixir": 0, "pity": 0,
		"library": ["자운심법", "화산검법", "매영신법"],
		"fac": {"연무장": 0, "장경각": 0, "약방": 0, "숙소": 0},
		"disciples": [], "log": [], "flags": {}, "next_id": 1, "gate_t": 0,
		"over": false,
	}
	var m = _blank("진청운", 28)
	m["master"] = true
	m["realm"] = 2
	m["prog"] = 20.0
	m["bone"] = 7
	m["wit"] = 6
	m["trait"] = ""
	m["arts"] = {"자운심법": 60.0, "화산검법": 80.0, "매영신법": 40.0}
	m["action"] = "quest"
	m["rarity"] = 3
	m["cap"] = D.MASTER_CAP
	s.disciples.append(m)
	var a = _blank("윤청", 16)
	a["face"] = "d_yunqing"
	a["trait"] = "성실"
	a["bone"] = 4
	a["wit"] = 5
	a["prog"] = 35.0
	a["arts"] = {"자운심법": 20.0, "화산검법": 30.0}
	a["rarity"] = 0
	a["cap"] = cap_of(a)
	s.disciples.append(a)
	var b = _blank("백무진", 15)
	b["face"] = "d_baek"
	b["trait"] = "게으름"
	b["bone"] = 8
	b["wit"] = 4
	b["prog"] = 10.0
	b["arts"] = {"화산검법": 15.0}
	b["rarity"] = 1
	b["secret"] = "혈통"
	b["cap"] = cap_of(b)
	s.disciples.append(b)
	return _month_start_popups()

func _blank(nm: String, age: int) -> Dictionary:
	var d = {
		"id": s.next_id, "name": nm, "age": age, "master": false,
		"realm": 0, "prog": 0.0, "bone": 5, "wit": 5, "trait": "성실",
		"fatigue": 0.0, "mind": 0.0, "injury": 0, "seclude": 0, "enlightened": false,
		"arts": {}, "action": "sword", "rarity": 0, "ready_told": false,
	}
	s.next_id += 1
	return d

# 웹: 파일(user://)은 브라우저 IndexedDB에 조금 늦게 옮겨 적혀서, 그 사이 창이 꺼지거나
# 휴대폰 브라우저가 페이지를 다시 불러오면 저장이 사라질 수 있다(2026-12-06 사용자가 겪음).
# 그래서 같은 내용을 localStorage에도 바로 적어 두고, 불러올 때 둘 중 더 최근(saved_at) 것을 쓴다.
const LS_SAVE := "gangho_save"
const LS_ENDINGS := "gangho_endings"

static func ls_get(key: String) -> String:
	if not OS.has_feature("web"):
		return ""
	var t = JavaScriptBridge.eval("(function(){try{return localStorage.getItem('%s')||''}catch(e){return ''}})()" % key, true)
	return t if t is String else ""

static func ls_set(key: String, txt: String) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("(function(){try{localStorage.setItem('%s', %s)}catch(e){}})()" % [key, JSON.stringify(txt)], true)

static func ls_remove(key: String) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("(function(){try{localStorage.removeItem('%s')}catch(e){}})()" % key, true)

# 화면 쪽(main.gd)이 아직 못 본 팝업(비무대회, 사건 등)을 저장에 함께 넣어,
# 도중에 페이지가 다시 열려도 그 자리부터 이어 하게 한다. var_to_str 문자열.
var pending_fn: Callable = Callable()

func save() -> void:
	s["saved_at"] = Time.get_unix_time_from_system()
	if pending_fn.is_valid():
		s["pending"] = pending_fn.call()
	var txt := JSON.stringify(s)
	var f = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(txt)
		f.close()
	ls_set(LS_SAVE, txt)

func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH) or ls_get(LS_SAVE) != ""

func _read_save_file() -> Variant:
	if not FileAccess.file_exists(SAVE_PATH):
		return null
	var f = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not f:
		return null
	return JSON.parse_string(f.get_as_text())

func load_game() -> bool:
	var a = _read_save_file()
	var t := ls_get(LS_SAVE)
	var b = JSON.parse_string(t) if t != "" else null
	var data = null
	if typeof(a) == TYPE_DICTIONARY and typeof(b) == TYPE_DICTIONARY:
		data = a if float(a.get("saved_at", 0)) >= float(b.get("saved_at", 0)) else b
	elif typeof(a) == TYPE_DICTIONARY:
		data = a
	elif typeof(b) == TYPE_DICTIONARY:
		data = b
	if data == null:
		return false
	s = data
	# JSON은 정수를 실수로 바꾸므로 되돌린다
	for k in ["year", "month", "money", "debt", "rep", "elixir", "pity", "next_id", "gate_t"]:
		s[k] = int(s[k])
	for k in s.fac:
		s.fac[k] = int(s.fac[k])
	for d in s.disciples:
		for k in ["id", "age", "realm", "bone", "wit", "injury", "seclude", "rarity"]:
			d[k] = int(d[k])
		# 2026-12-10 그릇 도입 전 저장: 등급으로 그릇을 정하되, 이미 그보다 높이 오른 제자는 지금 경지를 그릇으로
		if not d.has("cap"):
			d["cap"] = maxi(cap_of(d), int(d.realm))
		d["cap"] = int(d.cap)
	for w in s.get("waiting", []):
		if not w.has("cap"):
			w["cap"] = cap_of(w)
		w["cap"] = int(w.cap)
	_fix_tour_schedule()
	_ensure_faces()
	return true

func delete_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
	ls_remove(LS_SAVE)

# ---------------------------------------------------------------- 조회

func t() -> int:
	return (s.year - 1) * 12 + s.month

func date_text() -> String:
	return "%d년 %d월 (%s)" % [s.year, s.month, D.SEASONS[s.month - 1]]

func master() -> Dictionary:
	for d in s.disciples:
		if d.master:
			return d
	return {}

func disciple_count() -> int:
	var n = 0
	for d in s.disciples:
		if not d.master:
			n += 1
	return n

func capacity() -> int:
	return 4 + int(s.fac["숙소"])

func upkeep() -> int:
	var c = disciple_count() * D.UPKEEP_PER_DISCIPLE
	for k in s.fac:
		c += int(s.fac[k])
	return c

func power(d: Dictionary) -> int:
	var r = int(d.realm)
	var p: float = D.REALM_POWER[r] * (1.0 + float(d.prog) / 300.0)
	for a in d.arts:
		p += D.ARTS[a].pow * float(d.arts[a]) / 100.0 * (1.0 + r * 0.25)
	p *= _trait(d, "fight", 1.0)
	p *= float(WEAPONS[int(d.get("weapon", 0))].mult)
	p *= 1.0 - float(d.fatigue) / 300.0
	if int(d.injury) > 0:
		p *= 0.5
	return int(round(p))

func _trait(d: Dictionary, key: String, default):
	var tr: String = d.trait
	if tr == "" or not D.TRAITS.has(tr):
		return default
	return D.TRAITS[tr].get(key, default)

func allowed_actions(d: Dictionary) -> Array:
	if int(d.seclude) > 0:
		return ["seclude"]
	var acts = ["sword", "qi", "quest", "rest"]
	if d.master:
		acts.append("teach")
	if int(d.realm) >= 2:
		acts.append("seclude")
	return acts

func can_break(d: Dictionary) -> bool:
	return float(d.prog) >= 100.0 and int(d.realm) < D.REALMS.size() - 1 and int(d.seclude) == 0 and not at_cap(d)

# 그릇: 이 제자가 오를 수 있는 마지막 경지 번호
func cap_of(d: Dictionary) -> int:
	if d.has("cap"):
		return int(d.cap)
	if d.get("master", false):
		return D.MASTER_CAP
	return int(D.RARITY[clampi(int(d.get("rarity", 0)), 0, D.RARITY.size() - 1)].cap)

# 그릇의 끝에 닿았는가 (자연경은 원래 끝이라 따로 셈하지 않는다)
func at_cap(d: Dictionary) -> bool:
	return int(d.realm) >= cap_of(d) and int(d.realm) < D.REALMS.size() - 1

func break_block_reason(d: Dictionary) -> String:
	if int(d.injury) > 0:
		return "다친 몸으로는 돌파할 수 없다."
	if int(d.realm) == 6 and not _mem().get("gwak_words", false):
		return "자연경은 수련으로 닿는 경지가 아니다. 무언가를 아직 깨닫지 못했다. 그것이 무엇인지조차 모른다."
	if int(d.realm) >= 2 and not d.enlightened:
		return "%s의 벽은 수련만으로 넘을 수 없다. 폐관 수련으로 깨달음을 얻어야 한다." % D.REALMS[int(d.realm) + 1]
	return ""

func break_chance(d: Dictionary, elixir: bool) -> float:
	var c: float = D.BREAK_BASE[int(d.realm)]
	c += (int(d.wit) - 5) * 0.03
	c -= float(d.mind) / 250.0
	c -= float(d.fatigue) / 400.0
	if elixir:
		c += 0.15
	if int(d.realm) == 6 and _step("main5") >= 6:
		c += 0.12
	if not s.flags.has("first_break"):
		c = maxf(c, 0.95)
	return clampf(c, 0.05, 0.97)

func fac_mult(name: String) -> float:
	var lv = int(s.fac[name])
	if name == "연무장":
		return 0.8 + 0.07 * lv
	if name == "장경각":
		return 1.0 + 0.15 * lv
	return 1.0

# ---------------------------------------------------------------- 한 달 보내기

func end_month() -> Array:
	var lines: Array = []
	var money_before: int = s.money
	var rep_before: int = s.rep
	var teaching = false
	for d in s.disciples:
		if d.master and d.action == "teach" and int(d.injury) == 0 and int(d.seclude) == 0:
			teaching = true
	for d in s.disciples:
		_act(d, teaching, lines)
	_process_waiting(lines)
	_outer_month(lines)
	# 녹봉과 유지비
	var cost = upkeep()
	s.money -= cost
	if s.money < 0:
		s.rep = maxi(0, s.rep - 2)
		for d in s.disciples:
			d.mind = minf(100.0, float(d.mind) + 6.0)
		lines.append({"who": "문파", "text": "녹봉을 다 주지 못했다. 제자들이 웅성거린다. (명성 -2)", "kind": "bad"})
	# 약방 영약
	if int(s.fac["약방"]) >= 2 and randf() < 0.06 * (int(s.fac["약방"]) - 1):
		s.elixir += 1
		lines.append({"who": "약방", "text": "약방에서 영약 한 알을 빚었다.", "kind": "good"})
	var report = {
		"kind": "report", "title": "%d년 %d월 보고" % [s.year, s.month], "lines": lines,
		"income": s.money - money_before + cost, "cost": cost, "rep": s.rep - rep_before,
	}
	for l in lines:
		s.log.append("%d년 %d월 · %s: %s" % [s.year, s.month, l.who, l.text])
	while s.log.size() > 150:
		s.log.pop_front()
	# 날짜 넘기기
	s.month += 1
	if s.month > 12:
		s.month = 1
		s.year += 1
		for d in s.disciples:
			d.age = int(d.age) + 1
	var pops: Array = [report]
	pops.append_array(_month_start_popups())
	save()
	return pops

func _act(d: Dictionary, teaching: bool, lines: Array) -> void:
	var act: String = d.action
	if not allowed_actions(d).has(act):
		act = "sword"
	if int(d.seclude) > 0:
		act = "seclude"
	if int(d.injury) > 0 and act != "seclude":
		act = "injured"
	var mind_mult: float = _trait(d, "mind", 1.0)
	if (act == "sword" or act == "qi") and randf() < _trait(d, "skip", 0.0):
		act = "skip"
	var who: String = d.name
	match act:
		"sword":
			var g = _gain(d, "sword", teaching)
			d.prog = float(d.prog) + g
			_train_arts(d, ["검법", "경공", "보조", "절기"], int(d.bone))
			d.fatigue = float(d.fatigue) + 18.0
			d.mind = float(d.mind) + 2.0 * mind_mult
			lines.append({"who": who, "text": "검법 수련. 수련도 +%d" % int(round(g)), "kind": "neutral"})
			_maybe_learn(d, lines)
		"qi":
			var g = _gain(d, "qi", teaching)
			d.prog = float(d.prog) + g
			_train_arts(d, ["내공"], int(d.wit))
			d.fatigue = float(d.fatigue) + 8.0
			d.mind = float(d.mind) + 8.0 * mind_mult
			lines.append({"who": who, "text": "내공 운기. 수련도 +%d" % int(round(g)), "kind": "neutral"})
			_maybe_learn(d, lines)
		"quest":
			_quest(d, lines)
		"rest":
			d.fatigue = float(d.fatigue) - 40.0
			d.mind = float(d.mind) - 20.0
			lines.append({"who": who, "text": "푹 쉬었다. 피로와 심마가 줄었다.", "kind": "neutral"})
		"teach":
			d.fatigue = float(d.fatigue) + 8.0
			d.mind = float(d.mind) - 5.0
			d.prog = float(d.prog) + _gain(d, "qi", false) * 0.3
			lines.append({"who": who, "text": "제자들을 직접 지도했다. (제자 수련 +25%)", "kind": "good"})
		"seclude":
			if int(d.seclude) == 0:
				d.seclude = 3
			var g = _gain(d, "seclude", false)
			d.prog = float(d.prog) + g
			d.mind = float(d.mind) - 10.0
			d.fatigue = float(d.fatigue) + 5.0
			d.seclude = int(d.seclude) - 1
			if int(d.seclude) == 0:
				d.enlightened = true
				d.action = "sword"
				lines.append({"who": who, "text": "폐관을 마치고 나왔다. 눈빛이 달라졌다. (깨달음을 얻음)", "kind": "good"})
			else:
				lines.append({"who": who, "text": "폐관 수련 중. 수련도 +%d (남은 기간 %d개월)" % [int(round(g)), int(d.seclude)], "kind": "neutral"})
		"injured":
			var heal = 1
			if int(s.fac["약방"]) >= 1 and randf() < 0.3 + 0.07 * int(s.fac["약방"]):
				heal += 1
			d.injury = maxi(0, int(d.injury) - heal)
			d.fatigue = float(d.fatigue) - 30.0
			d.mind = float(d.mind) - 5.0
			if int(d.injury) == 0:
				lines.append({"who": who, "text": "부상에서 회복했다.", "kind": "good"})
			else:
				lines.append({"who": who, "text": "부상 치료 중. (남은 기간 %d개월)" % int(d.injury), "kind": "bad"})
		"skip":
			d.fatigue = float(d.fatigue) - 10.0
			d.prog = float(d.prog) + _gain(d, "sword", teaching) * 0.25
			lines.append({"who": who, "text": "수련을 빼먹고 뒷산에서 낮잠을 잤다.", "kind": "bad"})
	# 깨달음
	if act in ["sword", "qi", "seclude"]:
		var ch: float = 0.04 * (float(d.wit) / 5.0) * _trait(d, "insight", 1.0)
		if randf() < ch:
			d.prog = float(d.prog) + 25.0
			lines.append({"who": who, "text": "떨어지는 꽃잎을 보다 깨달음을 얻었다! 수련도 +25", "kind": "good"})
	# 자연 회복과 한계
	d.fatigue = clampf(float(d.fatigue) - 5.0, 0.0, 100.0)
	d.mind = clampf(float(d.mind) - 2.0, 0.0, 100.0)
	if float(d.fatigue) >= 85.0 and int(d.injury) == 0 and randf() < 0.35:
		d.injury = 1
		lines.append({"who": who, "text": "무리하다 쓰러졌다. 한 달 쉬어야 한다.", "kind": "bad"})
	if int(d.realm) >= D.REALMS.size() - 1:
		d.prog = minf(float(d.prog), 100.0)
	elif at_cap(d):
		d.prog = minf(float(d.prog), 100.0)
		if float(d.prog) >= 100.0 and not d.ready_told:
			d.ready_told = true
			lines.append({"who": who, "text": "그릇의 끝에 닿았다. %s의 그릇은 %s까지다. 수련을 더 해도 경지는 오르지 않는다." % [d.name, D.REALMS[cap_of(d)]], "kind": "bad"})
			s.log.append("%d년 %d월 · %s: 그릇의 끝(%s)에 닿았다" % [s.year, s.month, d.name, D.REALMS[cap_of(d)]])
	elif float(d.prog) >= 100.0:
		d.prog = 100.0
		if not d.ready_told:
			d.ready_told = true
			lines.append({"who": who, "text": "%s의 벽에 닿았다. 돌파할 수 있다!" % D.REALMS[int(d.realm) + 1], "kind": "great"})

func _gain(d: Dictionary, kind: String, teaching: bool) -> float:
	var base: float = {"sword": 20.0, "qi": 24.0, "seclude": 45.0}[kind]
	var stat: float = float(d.bone) if kind == "sword" else float(d.wit)
	if kind == "seclude":
		stat = (float(d.bone) + float(d.wit)) / 2.0
	var g: float = base * (0.55 + stat * 0.09)
	g *= _trait(d, "train", 1.0)
	if _trait(d, "late", false):
		g *= 0.75 if int(d.realm) < 2 else 1.45
	if kind == "sword":
		g *= fac_mult("연무장")
	if teaching and not d.master:
		g *= 1.25
	if d.get("heir", false):
		g *= 1.15
	g *= 1.0 - float(d.fatigue) / 200.0
	g /= D.REALM_TRAIN_COST[int(d.realm)]
	return g * randf_range(0.85, 1.15)

func _train_arts(d: Dictionary, types: Array, stat: int) -> void:
	var best = ""
	var best_pow = -1
	for a in d.arts:
		if types.has(D.ARTS[a].type) and float(d.arts[a]) < 100.0 and D.ARTS[a].pow > best_pow:
			best = a
			best_pow = D.ARTS[a].pow
	var mult = fac_mult("장경각") * (0.6 + stat * 0.08)
	for a in d.arts:
		if not types.has(D.ARTS[a].type):
			continue
		var add = 14.0 * mult if a == best else 3.0 * mult
		d.arts[a] = minf(100.0, float(d.arts[a]) + add)

func _maybe_learn(d: Dictionary, lines: Array) -> void:
	if randf() > 0.4:
		return
	for a in D.ART_ORDER:
		if s.library.has(a) and not d.arts.has(a) and D.ARTS[a].req <= int(d.realm):
			d.arts[a] = 5.0
			lines.append({"who": d.name, "text": "「%s」을(를) 익히기 시작했다." % a, "kind": "good"})
			return

const QUESTS := ["표국 호위", "산적 소탕", "약초꾼 호위", "마을 순찰", "도둑 추적", "상단 경호", "흉가 소문 조사", "잃어버린 소 찾기"]

# ---------------------------------------------------------------- 병기 단조 · 영약 조제 (후반 은자 쓸 곳)
const WEAPONS := [
	{"name": "무명검", "mult": 1.0, "cost": 0, "ore": 0},
	{"name": "정강검", "mult": 1.06, "cost": 120, "ore": 0},
	{"name": "한철검", "mult": 1.12, "cost": 350, "ore": 0},
	{"name": "현철검", "mult": 1.19, "cost": 900, "ore": 1},
	{"name": "매화명검", "mult": 1.27, "cost": 2200, "ore": 2},
	{"name": "암향신검", "mult": 1.36, "cost": 5000, "ore": 4},
]

func forge_info(d: Dictionary) -> Dictionary:
	var w = int(d.get("weapon", 0))
	if w >= WEAPONS.size() - 1:
		return {}
	return WEAPONS[w + 1]

func forge(d: Dictionary) -> String:
	var nx = forge_info(d)
	if nx.is_empty():
		return "더 벼릴 수 없다."
	if s.money < int(nx.cost):
		return "은자가 모자란다."
	if int(s.get("ore", 0)) < int(nx.ore):
		return "현철이 모자란다. (고수에게 의뢰를 맡기면 가끔 얻는다)"
	s.money -= int(nx.cost)
	s["ore"] = int(s.get("ore", 0)) - int(nx.ore)
	d["weapon"] = int(d.get("weapon", 0)) + 1
	s.log.append("%d년 %d월 · %s의 검을 「%s」으로 벼렸다." % [s.year, s.month, d.name, nx.name])
	save()
	return ""

func elixir_cost() -> int:
	return 80 + 20 * int(s.get("elixir_bought", 0))

func can_brew() -> String:
	if int(s.fac["약방"]) < 3:
		return "약방 3단계부터 영약을 지을 수 있다."
	if int(s.get("brew_t", -1)) == t():
		return "이번 달에는 이미 영약을 지었다."
	if s.money < elixir_cost():
		return "은자가 모자란다."
	return ""

func brew() -> String:
	var why = can_brew()
	if why != "":
		return why
	s.money -= elixir_cost()
	s["elixir_bought"] = int(s.get("elixir_bought", 0)) + 1
	s["brew_t"] = t()
	s.elixir += 1
	save()
	return ""

func _quest(d: Dictionary, lines: Array) -> void:
	var pw = power(d)
	var threat = randf_range(8.0, 20.0) * (1.0 + t() * 0.05)
	var name: String = QUESTS.pick_random()
	var inj_mult: float = _trait(d, "injury", 1.0)
	d.fatigue = float(d.fatigue) + 15.0
	if pw * randf_range(0.85, 1.15) >= threat:
		var reward = int(8 + pw * 0.55 * randf_range(0.85, 1.15))
		var rep = 1 + (1 if pw > 35 else 0)
		s.money += reward
		s.rep += rep
		d.mind = float(d.mind) + 2.0
		var txt = "%s 의뢰 성공. 은자 +%d, 명성 +%d" % [name, reward, rep]
		if randf() < 0.06 * inj_mult:
			d.injury = 1
			txt = "%s 의뢰 성공. 은자 +%d, 명성 +%d (가벼운 부상)" % [name, reward, rep]
		lines.append({"who": d.name, "text": txt, "kind": "good"})
		# 고수에게만 오는 귀한 의뢰
		var r = int(d.realm)
		if r >= 3 and randf() < 0.08 + 0.04 * (r - 3):
			s["ore"] = int(s.get("ore", 0)) + 1
			lines.append({"who": d.name, "text": "의뢰인이 사례로 현철 한 덩이를 내놓았다. 명검을 벼릴 수 있는 쇠다. (현철 +1)", "kind": "good"})
		elif r >= 4 and randf() < 0.07:
			s.elixir += 1
			lines.append({"who": d.name, "text": "깊은 산의 의뢰에서 천년 묵은 영초를 얻었다. (영약 +1)", "kind": "good"})
		elif r >= 5 and randf() < 0.1:
			s.rep += 8
			lines.append({"who": d.name, "text": "고수가 직접 나섰다는 소문이 강호에 퍼졌다. (명성 +8)", "kind": "good"})
	else:
		var reward = int((8 + pw * 0.55) * 0.3)
		s.money += reward
		d.mind = float(d.mind) + 8.0
		var txt = "%s 의뢰에서 고전했다. 은자 +%d" % [name, reward]
		if randf() < 0.5 * inj_mult:
			d.injury = randi_range(1, 2)
			txt = "%s 의뢰에서 고전했다. 은자 +%d, 부상 %d개월" % [name, reward, int(d.injury)]
		lines.append({"who": d.name, "text": txt, "kind": "bad"})

# ---------------------------------------------------------------- 돌파

func try_break(d: Dictionary, use_elixir: bool) -> Dictionary:
	var elixir = use_elixir and s.elixir > 0
	var chance = break_chance(d, elixir)
	if elixir:
		s.elixir -= 1
	s.flags["first_break"] = true
	var old_name: String = D.REALMS[int(d.realm)]
	if randf() < chance:
		d.realm = int(d.realm) + 1
		d.prog = 0.0
		d.mind = maxf(0.0, float(d.mind) - 10.0)
		d.ready_told = false
		if int(d.realm) >= 3:
			d.enlightened = false
		var gain = 3 * int(d.realm)
		s.rep += gain
		var nm: String = D.REALMS[int(d.realm)]
		var txt = "%s이(가) %s의 벽을 넘어 %s에 올랐다!\n\n%s\n\n명성 +%d" % [d.name, old_name, nm, _break_flavor(int(d.realm)), gain]
		s.log.append("%d년 %d월 · %s: %s 돌파 성공!" % [s.year, s.month, d.name, nm])
		save()
		return {"ok": true, "title": "%s 돌파!" % nm, "text": txt}
	d.prog = 60.0
	d.mind = minf(100.0, float(d.mind) + 20.0)
	d.fatigue = minf(100.0, float(d.fatigue) + 20.0)
	d.ready_told = false
	var txt = "기운이 엉키며 돌파에 실패했다. 수련도가 60으로 떨어지고 심마가 쌓였다."
	if randf() < 0.3 + float(d.mind) / 250.0:
		d.injury = 2
		txt += "\n\n역류한 내력에 내상을 입었다. 주화입마! (부상 2개월)"
	s.log.append("%d년 %d월 · %s: %s 돌파 실패" % [s.year, s.month, d.name, D.REALMS[int(d.realm) + 1]])
	save()
	return {"ok": false, "title": "돌파 실패", "text": txt}

func _break_flavor(r: int) -> String:
	match r:
		1: return "몸이 가벼워지고 검끝이 흔들리지 않는다."
		2: return "단전의 내력이 온몸을 막힘없이 돈다. 이제 어디 가서도 고수 소리를 듣는다."
		3: return "검끝에서 푸른 검기가 피어올랐다. 절정의 고수다."
		4: return "검기가 단단히 맺혀 검강이 되었다. 강호에 이름이 퍼지기 시작한다."
		5: return "늙은 몸에 봄이 돌아온다. 반로환동의 경지, 화경."
		6: return "검을 들지 않아도 검이 있다. 현경."
		7: return "바람과 물과 산이 모두 그의 무공이다. 자연경."
	return ""

# ---------------------------------------------------------------- 입문자 뽑기

func can_open_gate() -> String:
	if s.gate_t == t():
		return "이번 달에는 이미 산문을 열었다."
	if s.money < D.RECRUIT_COST:
		return "은자가 부족하다."
	return ""

func open_gate() -> Dictionary:
	s.money -= D.RECRUIT_COST
	s.gate_t = t()
	return _recruit_popup("산문 개방", "산문 앞에 입문을 청하는 이들이 모였다. 한 명을 골라 받아들일 수 있다.", 3, -1)

func _recruit_popup(title: String, text: String, n: int, guarantee: int) -> Dictionary:
	s.pity += 1
	var cands: Array = []
	var forced = guarantee
	if s.pity >= D.PITY_MAX and forced < 2:
		forced = 2
	for i in n:
		var r = _roll_rarity()
		if i == 0 and forced >= 0:
			r = maxi(r, forced)
			if s.pity >= D.PITY_MAX and r == 2 and randf() < D.PITY_HEAVEN:
				r = 3
		cands.append(_make_candidate(r))
	for c in cands:
		if int(c.rarity) >= 2:
			s.pity = 0
	save()
	return {"kind": "recruit", "title": title, "text": text, "cands": cands}

func _roll_rarity() -> int:
	var rep = float(s.rep)
	var w = [maxf(30.0, D.RARITY[0].w - rep * 0.15), D.RARITY[1].w, D.RARITY[2].w + rep * 0.1, D.RARITY[3].w + rep * 0.03]
	var total = 0.0
	for x in w:
		total += x
	var roll = randf() * total
	for i in w.size():
		roll -= w[i]
		if roll <= 0.0:
			return i
	return 0

func rarity_rates() -> Array:
	var rep = float(s.rep)
	var w = [maxf(30.0, D.RARITY[0].w - rep * 0.15), D.RARITY[1].w, D.RARITY[2].w + rep * 0.1, D.RARITY[3].w + rep * 0.03]
	var total = 0.0
	for x in w:
		total += x
	var out = []
	for x in w:
		out.append(x / total)
	return out

func _make_candidate(r: int) -> Dictionary:
	var used = []
	for d in s.disciples:
		used.append(d.name)
	var nm = ""
	for i in 30:
		nm = D.SURNAMES.pick_random() + D.GIVEN.pick_random()
		if not used.has(nm):
			break
	var d = _blank(nm, randi_range(10, 17))
	var info: Dictionary = D.RARITY[r]
	d["rarity"] = r
	d["cap"] = int(info.cap)
	d["bone"] = randi_range(info.lo, info.hi)
	d["wit"] = randi_range(info.lo, info.hi)
	d["trait"] = D.TRAITS.keys().pick_random()
	d["prog"] = float(randi_range(0, 20) + (25 if r == 3 else 0))
	d["face"] = pick_face(nm, r, int(d.age))
	if randf() < [0.08, 0.15, 0.35, 0.6][r]:
		var roll = randf()
		d["secret"] = "멸문" if roll < 0.4 else ("첩자" if roll < 0.7 else "혈통")
	return d

# ---------------------------------------------------------------- 얼굴
const FEMALE_GIVEN := ["설아", "하령", "연화", "초희", "매향", "소월"]
const FACES_M := [["d_m1", "d_m5", "d_m6"], ["d_m2", "d_m6", "d_m5"], ["d_m3", "d_m4"], ["d_m4", "d_m3"]]
const FACES_F := [["d_f1", "d_f5"], ["d_f2", "d_f6"], ["d_f3", "d_f6"], ["d_f4", "d_f3"]]

func is_female_name(nm: String) -> bool:
	for gname in FEMALE_GIVEN:
		if nm.ends_with(gname):
			return true
	return false

const OLDER_FACES := ["d_m6", "d_m4", "d_f6", "d_f4"]
const YOUNGER_FACES := ["d_m1", "d_m5", "d_f1", "d_f5"]

func pick_face(nm: String, r: int, age := 14) -> String:
	var pool: Array = (FACES_F if is_female_name(nm) else FACES_M)[clampi(r, 0, 3)]
	var fit = pool.filter(func(f): return not (age <= 13 and OLDER_FACES.has(f)) and not (age >= 16 and YOUNGER_FACES.has(f)))
	if not fit.is_empty():
		pool = fit
	var used = []
	for d in s.disciples:
		used.append(d.get("face", ""))
	for w in s.get("waiting", []):
		used.append(w.get("face", ""))
	var free = pool.filter(func(f): return not used.has(f))
	if free.is_empty():
		return pool.pick_random()
	return free.pick_random()

func _ensure_faces() -> void:
	for d in s.disciples:
		if d.master or d.get("face", "") != "":
			continue
		if d.name == "윤청":
			d["face"] = "d_yunqing"
		elif d.name == "백무진":
			d["face"] = "d_baek"
		else:
			d["face"] = pick_face(d.name, int(d.rarity), int(d.age))

func waiting() -> Array:
	if not s.has("waiting"):
		s["waiting"] = []
	return s.waiting

func wait_recruit(c: Dictionary) -> String:
	if waiting().size() >= 2:
		return "객잔에는 두 명까지만 머물 수 있다."
	c["until"] = t() + 6
	waiting().append(c)
	save()
	return ""

# 자리가 없을 때 누군가 하산시키고 새 아이를 받는다 (하산한 제자는 외문 제자가 된다)
func release_and_accept(rid: int, c: Dictionary) -> String:
	var err := send_down(rid)
	if err != "":
		return err
	return accept_recruit(c)

# ---------------------------------------------------------------- 내보내기: 하산(외문 제자) / 파문
# 2026-12-09 사용자 결정. 하산한 제자는 외문 제자가 되어 매달 은자와 가끔 명성을 보내오고,
# 파문한 제자는 가끔 사파나 다른 문파 사람이 되어 산문 앞이나 비무대회에서 다시 마주친다.
func outer() -> Array:
	if not s.has("outer"):
		s["outer"] = []
	return s.outer

func expelled() -> Array:
	if not s.has("expelled"):
		s["expelled"] = []
	return s.expelled

func release_block(d: Dictionary) -> String:
	if d.is_empty():
		return "그 제자는 내보낼 수 없다."
	if d.master:
		return "문주는 산을 떠날 수 없다."
	if d.get("heir", false) or int(d.id) == int(_mem().get("heir", -1)):
		return "소문주는 내보낼 수 없다."
	if int(d.id) == int(_mem().get("avenger", -1)):
		return "이 제자에게는 아직 풀지 못한 원한이 있다. 지금은 내보낼 수 없다."
	if int(d.seclude) > 0:
		return "폐관 중인 제자는 내보낼 수 없다."
	return ""

func outer_job(realm: int) -> Array:
	var job: Array = D.OUTER_JOBS[0]
	for j in D.OUTER_JOBS:
		if realm >= int(j[0]):
			job = j
	return job

func outer_money(o: Dictionary) -> int:
	return int(D.OUTER_MONEY[clampi(int(o.realm), 0, D.OUTER_MONEY.size() - 1)])

# 매달 외문 제자가 보내오는 은자 합계 (화면 표시용)
func outer_income() -> int:
	var n := 0
	for o in outer():
		n += outer_money(o)
	return n

func send_down(id: int) -> String:
	var d = find(id)
	var why := release_block(d)
	if why != "":
		return why
	s.disciples.erase(d)
	var job: Array = outer_job(int(d.realm))
	outer().append({"name": d.name, "realm": int(d.realm), "rarity": int(d.rarity), "face": d.get("face", ""), "job": job[1], "since": t(), "sent": 0})
	s.log.append("%d년 %d월 · %s이(가) 하산해 외문 제자가 되었다. (%s)" % [s.year, s.month, d.name, job[1]])
	while outer().size() > D.OUTER_MAX:
		var old: Dictionary = outer().pop_front()
		s.log.append("%d년 %d월 · 외문 제자 %s의 소식이 끊겼다. 멀리 떠났다고 한다." % [s.year, s.month, old.name])
	save()
	return ""

func expel(id: int) -> String:
	var d = find(id)
	var why := release_block(d)
	if why != "":
		return why
	s.disciples.erase(d)
	expelled().append({"name": d.name, "realm": int(d.realm), "rarity": int(d.rarity), "face": d.get("face", ""), "t": t(), "seen": 0, "last": t()})
	s.rep = maxi(0, int(s.rep) - D.EXPEL_REP)
	for o in s.disciples:
		if not o.master:
			o.mind = minf(100.0, float(o.mind) + D.EXPEL_MIND)
	s.log.append("%d년 %d월 · %s을(를) 파문했다. (명성 -%d)" % [s.year, s.month, d.name, D.EXPEL_REP])
	save()
	return ""

func _outer_month(lines: Array) -> void:
	if outer().is_empty():
		return
	var money := 0
	var rep := 0
	for o in outer():
		var m := outer_money(o)
		money += m
		o["sent"] = int(o.get("sent", 0)) + m
		var job: Array = outer_job(int(o.realm))
		if randf() < float(job[2]):
			rep += int(job[3])
	s.money += money
	s.rep += rep
	var txt: String
	if outer().size() == 1:
		txt = "%s(%s)이(가) 은자 %d냥을 보내왔다." % [outer()[0].name, outer()[0].job, money]
	else:
		txt = "외문 제자 %d명이 은자 %d냥을 보내왔다." % [outer().size(), money]
	if rep > 0:
		txt += " (명성 +%d)" % rep
	lines.append({"who": "외문", "text": txt, "kind": "good"})

# 파문한 제자가 사파 사람이 되어 돌아온다. 떠난 지 1년이 지났고, 2년에 한 번까지, 한 사람당 두 번까지
func _exile_candidate() -> Dictionary:
	var best = {}
	for e in expelled():
		if int(e.seen) < 2 and t() - int(e.last) >= 12 and (int(e.seen) == 0 or t() - int(e.last) >= 24):
			best = e
	return best

func exile_pow(e: Dictionary) -> int:
	# 떠난 뒤로도 사파에서 실력을 키웠다 (한 경지 위 + 세월)
	var r := mini(int(e.realm) + 1, D.REALMS.size() - 1)
	return int(D.REALM_POWER[r] * 1.25 + (t() - int(e.t)) * 0.4)

func _ev_exile(e: Dictionary) -> Dictionary:
	var pay := 20 + int(e.realm) * 10
	var txt: String
	if int(e.seen) == 0:
		txt = "산문 앞에 낯익은 얼굴이 나타났다. %d년 전 파문한 %s이다. 사파의 검은 옷을 입고, 낯선 무리를 거느렸다.\n\n「화산이 나를 버렸으니, 나도 화산을 버렸소. 오늘은 그동안의 빚을 받으러 왔지.」" % [maxi(1, int((t() - int(e.t)) / 12)), e.name]
	else:
		txt = "%s이(가) 또 나타났다. 이번에는 혼자다. 지난번보다 눈빛이 더 어둡다.\n\n「아직 끝나지 않았소.」" % e.name
	var ev = _ev("exile", "파문 제자", txt, _fighter_choices() + ["은자 %d냥을 쥐여 돌려보낸다" % pay], {"name": e.name, "epow": exile_pow(e), "pay": pay})
	if String(e.get("face", "")) != "":
		ev["face"] = e.face
	return ev

func _resolve_exile(ctx: Dictionary, idx: int, out: Dictionary) -> void:
	var e = {}
	for x in expelled():
		if x.name == ctx.name:
			e = x
	if not e.is_empty():
		e["seen"] = int(e.seen) + 1
		e["last"] = t()
	var fs = _fighters()
	if idx < fs.size():
		var b = _duel(fs[idx], "혈사련", int(ctx.epow), "exile", "파문 제자 %s" % ctx.name, "파문 제자")
		b["foe_face"] = e.get("face", "")
		b["exile"] = ctx.name
		b.intro = "%s과(와) %s이(가) 산문 앞에서 마주 섰다. 같은 연무장에서 땀 흘리던 사이였다." % [fs[idx].name, ctx.name]
		out.popups.append(b)
	else:
		var pay := mini(int(ctx.pay), maxi(0, int(s.money)))
		s.money -= pay
		s.rep = maxi(0, int(s.rep) - 1)
		out.text = "%s은(는) 은자 주머니를 받아 들고 한참 산문을 올려다보다 내려갔다. (은자 -%d, 명성 -1)" % [ctx.name, pay]

# 비무대회 상대 중 한 자리에 파문 제자가 다른 문파 대표로 나선다
func _pick_tour_exile() -> void:
	s.flags.erase("tour_exile")
	var pool = []
	for e in expelled():
		if t() - int(e.t) >= 6:
			pool.append(e)
	if pool.is_empty() or randf() >= D.EXILE_TOUR_CHANCE:
		return
	var e: Dictionary = pool.pick_random()
	s.flags["tour_exile"] = {"name": e.name, "stage": randi_range(0, 2), "face": e.get("face", "")}

func _tour_duel(d: Dictionary, stage: int, tag: String) -> Array:
	var foe: String = tour_foes()[stage]
	var b = _duel(d, foe, tour_pow(stage), tag)
	var ex: Dictionary = s.flags.get("tour_exile", {})
	if ex.is_empty() or int(ex.stage) != stage:
		return [b]
	b.enemy = "%s 대표 %s" % [foe, ex.name]
	b["foe_face"] = ex.get("face", "")
	b["exile"] = ex.name
	var pre = {"kind": "story", "title": "낯익은 이름", "face": ex.get("face", ""), "text": "대진표에 낯익은 이름이 있었다. %s 대표, %s.\n\n화산에서 파문당한 그 아이가 다른 문파의 옷을 입고 비무대에 올랐다. 관중석에서 수군거리는 소리가 들린다.\n\n「화산에서 쫓겨난 놈이라던데…」" % [foe, ex.name]}
	return [pre, b]

func _process_waiting(lines: Array) -> void:
	for c in waiting().duplicate():
		if disciple_count() < capacity():
			waiting().erase(c)
			c.erase("until")
			accept_recruit(c)
			lines.append({"who": "산문", "text": "객잔에서 기다리던 %s이(가) 드디어 입문했다." % c.name, "kind": "good"})
		elif t() >= int(c.until):
			waiting().erase(c)
			lines.append({"who": "산문", "text": "객잔에서 기다리던 %s은(는) 끝내 다른 문파로 떠났다." % c.name, "kind": "bad"})

func accept_recruit(c: Dictionary) -> String:
	if disciple_count() >= capacity():
		return "숙소가 가득 찼다. 숙소를 늘려야 제자를 더 받을 수 있다."
	c.action = "sword"
	c["joined"] = t()
	s.disciples.append(c)
	s.log.append("%d년 %d월 · %s이(가) 입문했다. (%s)" % [s.year, s.month, c.name, D.RARITY[int(c.rarity)].name])
	save()
	return ""

# ---------------------------------------------------------------- 문파 운영

func fac_cost(name: String) -> int:
	var lv = int(s.fac[name])
	return int(round(D.FACILITIES[name].base * pow(1.5, lv) / 5.0)) * 5

func fac_text(name: String, lv: int) -> String:
	if lv == 0:
		return D.FACILITIES[name].zero
	match name:
		"연무장":
			return "%d단계 · 검법 효율 %+d%%" % [lv, int(round((0.8 + 0.07 * lv - 1.0) * 100))]
		"장경각":
			return "%d단계 · 숙련 +%d%%" % [lv, int(round(15 * lv))]
		"약방":
			if lv >= 2:
				return "%d단계 · 치료 확률 %d%%, 영약 %d%%" % [lv, int(round((0.3 + 0.07 * lv) * 100)), int(round(6 * (lv - 1)))]
			return "%d단계 · 치료 확률 %d%%" % [lv, int(round((0.3 + 0.07 * lv) * 100))]
		"숙소":
			return "%d단계 · 제자 %d명" % [lv, 4 + lv]
	return "%d단계" % lv

func upgrade(name: String) -> String:
	var lv = int(s.fac[name])
	if lv >= D.FAC_MAX:
		return "더 올릴 수 없다."
	var cost = fac_cost(name)
	if s.money < cost:
		return "은자가 부족하다."
	s.money -= cost
	s.fac[name] = lv + 1
	s.log.append("%d년 %d월 · %s %d단계 공사를 마쳤다." % [s.year, s.month, name, lv + 1])
	if name == "장경각" and (lv + 1) % 2 == 0:
		var found = ""
		for a in D.ART_ORDER:
			if not s.library.has(a) and (D.ARTS[a].grade != "절기" or lv + 1 >= 10):
				found = a
				break
		if found != "":
			s.library.append(found)
			save()
			return "장경각을 넓히며 옛 비급을 정리하다 「%s」을(를) 되살렸다!" % found
	save()
	return ""

func pay_debt(amount: int) -> String:
	amount = mini(amount, mini(s.money, s.debt))
	if amount <= 0:
		return "갚을 은자가 없다."
	s.money -= amount
	s.debt -= amount
	s.log.append("%d년 %d월 · 빚 %d냥을 갚았다." % [s.year, s.month, amount])
	save()
	return ""

# ---------------------------------------------------------------- 이벤트

func _month_start_popups() -> Array:
	var p: Array = []
	var tt = t()
	if tt == 1:
		p.append({"kind": "story", "title": "화산의 마지막 등불", "text": "「청운아… 화산을… 부탁한다.」\n\n사부는 그 말을 끝으로 눈을 감았다.\n\n한때 구파일방의 한 자리를 차지했던 화산파. 지금 남은 것은 무너진 연무장, 먼지 쌓인 서고, 제자 둘, 그리고 은자 300냥짜리 빚 문서 한 장이다."})
		p.append({"kind": "story", "title": "문주 진청운", "text": "당신은 이제 막 일류에 오른 젊은 문주다.\n\n첫 목표: 올해 12월 말까지 빚 300냥을 갚아 문파를 지킨다.\n\n제자마다 이번 달 할 일을 정하고 [한 달 보내기]를 누르세요.\n· 의뢰: 은자와 명성을 번다\n· 검법·운기: 수련도를 채운다\n· 수련도가 가득 차면 경지 돌파에 도전할 수 있다"})
		return p
	if s.flags.get("debt_done", false) == false and tt == 13:
		if s.money >= s.debt:
			s.money -= s.debt
			s.debt = 0
			s.flags["debt_done"] = true
			p.append({"kind": "story", "title": "빚을 갚다", "text": "빚쟁이가 빚 문서를 내밀자, 당신은 묵묵히 은자 주머니를 올려놓았다.\n\n「…허, 정말 갚을 줄은 몰랐소.」\n\n화산은 아직 살아 있다."})
			p.append(_tournament_letter())
		else:
			s.over = true
			p.append({"kind": "ending", "title": "화산, 문을 닫다", "text": "약속한 날이 지났지만 빚을 다 갚지 못했다. (남은 빚 %d냥)\n\n빚쟁이들이 도장을 차지했고, 제자들은 뿔뿔이 흩어졌다.\n\n하지만 화산의 검은 아직 당신 손에 있다. 다시 시작하겠는가?" % (s.debt - maxi(0, s.money))})
		save()
		return p
	if tt == 3:
		if not s.library.has("낙매검"):
			s.library.append("낙매검")
		p.append({"kind": "story", "title": "간판을 다시 걸다", "text": "먼지를 털어낸 「華山」 현판을 산문에 다시 걸었다.\n\n장경각을 청소하던 윤청이 구석에서 낡은 비급 한 권을 들고 뛰어왔다.\n\n「문주님! 낙매검의 비급입니다!」\n\n(장경각에 낙매검이 추가되었다. 일류 이상만 익힐 수 있다.)"})
		p.append(_recruit_popup("첫 입문자", "간판이 다시 걸렸다는 소문에 산문 앞에 아이들이 찾아왔다. 한 명을 받아들일 수 있다.\n\n(카드를 눌러 뒤집어 보세요)", 3, 2))
		return p
	if tt == 6:
		p.append(_rival_challenge())
		return p
	if tt == 4 or tt == 9:
		p.append(_ev_creditor())
		return p
	if s.flags.get("debt_done", false) and tt == tour_t():
		p.append(_tournament_start())
		return p
	var beat = _story_beat()
	if not beat.is_empty():
		p.append(beat)
		return p
	if randf() < 0.7:
		var ev = _random_event()
		if not ev.is_empty():
			p.append(ev)
	return p

func _pick(cond: Callable) -> Dictionary:
	var c = []
	for d in s.disciples:
		if cond.call(d):
			c.append(d)
	return c.pick_random() if c.size() > 0 else {}

func find(id) -> Dictionary:
	for d in s.disciples:
		if int(d.id) == int(id):
			return d
	return {}

func _random_event() -> Dictionary:
	var pool = []  # [weight, Callable]
	var lazy = _pick(func(d): return d.trait == "게으름" and not d.master and int(d.injury) == 0)
	if not lazy.is_empty():
		pool.append([2.0, func(): return _ev_lazy(lazy)])
	if disciple_count() >= 2:
		pool.append([2.0, _ev_quarrel])
	if s.money >= 35:
		pool.append([1.5, _ev_merchant])
	var ex = _exile_candidate()
	if not ex.is_empty():
		pool.append([D.EXILE_EVENT_W, func(): return _ev_exile(ex)])
	pool.append([1.5, _ev_old_master])
	pool.append([2.0, _ev_bandit])
	var troubled = _pick(func(d): return float(d.mind) >= 60.0 and int(d.injury) == 0)
	if not troubled.is_empty():
		pool.append([4.0, func(): return _ev_deviation(troubled)])
	pool.append([0.6, _ev_fortune])
	if disciple_count() < capacity():
		pool.append([1.0, _ev_orphan])
	pool.append([1.0, _ev_festival])
	pool.append([1.0, _ev_spy])
	var total = 0.0
	for e in pool:
		total += e[0]
	var roll = randf() * total
	for e in pool:
		roll -= e[0]
		if roll <= 0.0:
			return e[1].call()
	return {}

func _ev(id: String, title: String, text: String, choices: Array, ctx := {}) -> Dictionary:
	return {"kind": "event", "id": id, "title": title, "text": text, "choices": choices, "ctx": ctx}

func _ev_lazy(d: Dictionary) -> Dictionary:
	return _ev("lazy", "뒷산의 낮잠", "수련 시간에 %s이(가) 보이지 않는다. 뒷산 소나무 아래에서 코를 골며 자고 있었다." % d.name,
		["호되게 혼낸다", "못 본 척한다"], {"id": d.id})

func _ev_quarrel() -> Dictionary:
	var a = _pick(func(d): return not d.master)
	var b = _pick(func(d): return not d.master and d.id != a.id)
	if b.is_empty():
		return {}
	return _ev("quarrel", "사형제 다툼", "%s와(과) %s이(가) 누가 먼저 연무장을 쓰느냐로 멱살을 잡았다." % [a.name, b.name],
		["대련으로 결판을 내게 한다", "둘 다 벌을 준다"], {"a": a.id, "b": b.id})

func _ev_merchant() -> Dictionary:
	return _ev("merchant", "떠돌이 약상", "보따리를 멘 약상이 산문을 두드렸다.\n\n「돌파에 좋은 영약이 있소. 단돈 35냥!」\n\n(영약: 돌파 성공률 +15%)", ["산다 (35냥)", "돌려보낸다"])

func _ev_old_master() -> Dictionary:
	return _ev("old_master", "하룻밤 묵을 노인", "백발의 노인이 하룻밤 재워 달라고 청한다. 걸음걸이가 범상치 않다.", ["정성껏 대접한다 (10냥)", "정중히 거절한다"])

func _ev_bandit() -> Dictionary:
	var txt = "산 아래 마을 이장이 찾아왔다.\n\n「흑호채 산적들이 또 내려왔습니다. 화산파에서 좀 도와주십시오. 사례는 하겠습니다.」"
	if _step("tiger") >= 3:
		txt = "산 아래 마을 이장이 찾아왔다.\n\n「흑호채가 무너진 뒤 흩어진 잔당들이 또 산채를 꾸렸습니다. 한 번만 더 도와주십시오.」"
	return _ev("bandit", "마을 이장의 부탁", txt,
		_fighter_choices() + ["거절한다"], {"threat": int(16 + t() * 1.6)})

func _ev_deviation(d: Dictionary) -> Dictionary:
	var ch = ["스스로 다스리게 둔다"]
	if int(s.fac["약방"]) >= 1:
		ch.push_front("약방에서 치료한다 (10냥)")
	else:
		ch.push_front("문주가 내력으로 다스려 준다")
	return _ev("deviation", "주화입마의 조짐", "운기하던 %s의 얼굴이 붉게 달아오르고 손이 떨린다. 심마가 너무 쌓였다." % d.name, ch, {"id": d.id})

func _ev_fortune() -> Dictionary:
	var d = _pick(func(x): return int(x.injury) == 0)
	if d.is_empty():
		return _ev_festival()
	return _ev("fortune", "기연", "약초를 캐러 갔던 %s이(가) 절벽에서 미끄러졌다. 정신을 차려 보니 이끼 낀 동굴 안이다. 석벽에 검흔이 가득하다." % d.name,
		["석벽의 검흔을 따라 수련한다", "동굴 안을 뒤져 본다"], {"id": d.id})

func _ev_orphan() -> Dictionary:
	return {"kind": "event", "id": "orphan", "title": "산문 앞의 아이", "text": "눈 내린 새벽, 산문 앞에 아이 하나가 웅크리고 있었다. 갈 곳이 없다고 한다.", "choices": ["거두어 준다", "마을로 돌려보낸다"], "ctx": {}}

func _ev_festival() -> Dictionary:
	return _ev("festival", "마을 잔치", "산 아래 마을에서 추수 잔치에 화산파를 초대했다.", ["제자들과 함께 간다 (선물 10냥)", "수련이 바빠 사양한다"])

func _ev_spy() -> Dictionary:
	return _ev("spy", "담 넘은 손님", "한밤중에 연무장을 훔쳐보던 사내를 붙잡았다. 종남파 옷을 입고 있다.", ["점잖게 돌려보낸다", "한 수 겨뤄 보고 보낸다"])

func _ev_creditor() -> Dictionary:
	return _ev("creditor", "빚쟁이 방문", "빚쟁이가 덩치 둘을 데리고 산문에 나타났다.\n\n「문주님, 기한까지 갚으실 수 있는 거요? 성의라도 좀 보이시지.」\n\n(남은 빚 %d냥, 기한 1년 12월 말)" % s.debt,
		["30냥을 먼저 갚는다", "기한까지 기다리라고 한다"])

func _fighter_choices(no_master := false, exclude := []) -> Array:
	var out = []
	for d in _fighters(no_master, exclude):
		out.append("%s 보내기 (무력 %d)" % [d.name, power(d)])
	return out

func _fighters(no_master := false, exclude := []) -> Array:
	var out = []
	var ex = []
	for e in exclude:
		ex.append(int(e))
	for d in s.disciples:
		if int(d.injury) == 0 and int(d.seclude) == 0 and not (no_master and d.master) and not ex.has(int(d.id)):
			out.append(d)
	return out

func _rival_challenge() -> Dictionary:
	return _ev("rival", "흑풍문의 도전장", "산 너머 흑풍문이 도전장을 보내왔다.\n\n「화산의 땅을 걸고 비무를 청한다. 이기면 은자 40냥을 주겠다. 지면 그 땅은 우리 것이다.」\n\n흑풍문 소문주 위철산은 일류 고수라는 소문이다.",
		_fighter_choices(), {"enemy": "흑풍문 소문주 위철산", "epow": 46})

func _tournament_letter() -> Dictionary:
	return {"kind": "story", "title": "무림맹의 서신", "text": "무림맹에서 서신이 왔다.\n\n「삼 년 뒤(%d년 12월), 무림맹 비무대회를 연다. 구파일방은 대표 제자를 보내라.」\n\n새 목표: %d년 12월 비무대회 우승\n\n힌트: 일류에서 절정으로 가려면 폐관 수련으로 깨달음을 얻어야 한다. 문주가 3개월 폐관하는 동안 문파는 제자들에게 맡겨야 한다." % [tour_year(), tour_year()]}

func _tournament_start() -> Dictionary:
	var ch = _fighter_choices(true)
	var txt = "드디어 비무대회 날이다. 구파일방의 대표들이 모였다.\n\n[대회 규칙]\n· 문주는 나갈 수 없다. 제자만 출전한다.\n· 예선, 준결승, 결승에 매번 다른 제자가 나간다. 끝까지 가려면 제자 셋이 필요하다.\n· 익힌 무공을 초식으로 이어 싸운다.\n\n예선에 누구를 내보내겠는가?"
	if ch.is_empty():
		txt = "드디어 비무대회 날이다. 그런데 출전할 수 있는 제자가 없다. (문주는 출전할 수 없다)"
		ch = ["이번 대회는 불참한다"]
	return _ev("tournament", "무림맹 비무대회", txt, ch, {})

# 이벤트 선택 처리 → {"text": 결과, "popups": [후속 팝업]}
func resolve(ev: Dictionary, idx: int) -> Dictionary:
	var ctx: Dictionary = ev.get("ctx", {})
	var out = {"text": "", "popups": []}
	if String(ev.id).begins_with("st_"):
		_story_resolve(ev, idx, out)
		save()
		return out
	match ev.id:
		"exile":
			_resolve_exile(ctx, idx, out)
		"lazy":
			var d = find(ctx.id)
			if idx == 0:
				d.mind = minf(100.0, float(d.mind) + 10.0)
				d.prog = minf(100.0, float(d.prog) + 8.0)
				out.text = "%s은(는) 벌로 연무장 백 바퀴를 돌았다. 투덜대면서도 검을 다시 잡았다. (수련도 +8, 심마 +10)" % d.name
			else:
				d.mind = maxf(0.0, float(d.mind) - 15.0)
				out.text = "모른 척 지나갔다. 깨어난 %s이(가) 멋쩍게 웃는다. (심마 -15)" % d.name
		"quarrel":
			var a = find(ctx.a)
			var b = find(ctx.b)
			if idx == 0:
				a.prog = minf(100.0, float(a.prog) + 8.0)
				b.prog = minf(100.0, float(b.prog) + 8.0)
				out.text = "치열한 대련 끝에 둘 다 한 수씩 배웠다. (둘 다 수련도 +8)"
				if randf() < 0.3:
					var hurt: Dictionary = [a, b].pick_random()
					hurt.injury = 1
					out.text += "\n하지만 %s이(가) 팔을 삐었다. (부상 1개월)" % hurt.name
			else:
				a.mind = minf(100.0, float(a.mind) + 8.0)
				b.mind = minf(100.0, float(b.mind) + 8.0)
				s.rep += 1
				out.text = "둘 다 하루 동안 무릎을 꿇고 반성했다. 문파의 기강이 섰다. (명성 +1, 둘 다 심마 +8)"
		"merchant":
			if idx == 0 and s.money >= 35:
				s.money -= 35
				s.elixir += 1
				out.text = "영약을 샀다. 향긋한 냄새가 난다. (영약 +1)"
			else:
				out.text = "약상은 어깨를 으쓱하고 산을 내려갔다."
		"old_master":
			if idx == 0:
				s.money -= 10
				_mem()["old_master"] = true
				if randf() < 0.35 and not s.library.has("검심결"):
					s.library.append("검심결")
					out.text = "다음 날 아침, 노인은 사라지고 방에는 얇은 책 한 권이 남아 있었다.\n\n「검심결」 (장경각에 추가)"
				else:
					var d = _pick(func(x): return not x.master)
					if d.is_empty():
						d = master()
					d.prog = minf(100.0, float(d.prog) + 20.0)
					d.mind = maxf(0.0, float(d.mind) - 10.0)
					out.text = "노인은 떠나기 전 %s의 검을 잠시 봐 주었다. 한마디 한마디가 금과 같았다. (수련도 +20)" % d.name
			else:
				out.text = "노인은 웃으며 돌아섰다. 어쩐지 아쉽다."
		"bandit":
			var fs = _fighters()
			if idx >= fs.size():
				s.rep = maxi(0, s.rep - 1)
				out.text = "이장은 실망한 얼굴로 돌아갔다. (명성 -1)"
			else:
				out.popups.append(_battle(fs[idx], "흑호채 두목", int(ctx.threat), "bandit"))
		"deviation":
			var d = find(ctx.id)
			if idx == 0:
				if int(s.fac["약방"]) >= 1:
					s.money -= 10
				else:
					var m = master()
					m.fatigue = minf(100.0, float(m.fatigue) + 25.0)
				d.mind = maxf(0.0, float(d.mind) - 40.0)
				out.text = "기혈을 바로잡았다. %s의 얼굴에 핏기가 돌아온다. (심마 -40)" % d.name
			else:
				if randf() < 0.5:
					d.mind = maxf(0.0, float(d.mind) - 30.0)
					d.prog = minf(100.0, float(d.prog) + 15.0)
					out.text = "%s은(는) 스스로 고비를 넘기며 한 단계 깊어졌다. (심마 -30, 수련도 +15)" % d.name
				else:
					d.injury = 2
					d.prog = maxf(0.0, float(d.prog) - 20.0)
					out.text = "피를 토하며 쓰러졌다. 주화입마다. (부상 2개월, 수련도 -20)"
		"fortune":
			var d = find(ctx.id)
			if idx == 0:
				d.prog = minf(100.0, float(d.prog) + 40.0)
				out.text = "석벽의 검흔을 따라 사흘 밤낮을 수련했다. (수련도 +40)"
			else:
				s.elixir += 2
				out.text = "동굴 깊은 곳에서 오래된 호리병을 찾았다. 영약 두 알이 들어 있다. (영약 +2)"
		"orphan":
			if idx == 0:
				var c = _make_candidate(_roll_rarity())
				var err = accept_recruit(c)
				if err != "":
					out.text = err
				else:
					out.text = "아이의 이름은 %s. 씻기고 보니 눈빛이 맑다.\n\n%s · 근골 %d · 오성 %d · %s" % [c.name, D.RARITY[int(c.rarity)].name, c.bone, c.wit, c.trait]
			else:
				out.text = "아이를 마을 객잔에 맡기고 돌아왔다."
		"festival":
			if idx == 0:
				s.money -= 10
				s.rep += 3
				for d in s.disciples:
					d.mind = maxf(0.0, float(d.mind) - 10.0)
				out.text = "제자들이 오랜만에 웃었다. 마을 사람들의 인심도 얻었다. (명성 +3, 모두 심마 -10)"
			else:
				out.text = "제자들이 아쉬운 눈으로 산 아래를 내려다보았다."
		"spy":
			_mem()["spy"] = "released" if idx == 0 else "fought"
			if idx == 0:
				s.rep += 2
				out.text = "「화산은 손님을 해치지 않소.」 소문이 퍼졌다. (명성 +2)"
			else:
				var best = _strongest()
				best.prog = minf(100.0, float(best.prog) + 10.0)
				out.text = "%s이(가) 한 수 겨뤄 손쉽게 제압했다. 상대의 검로에서 배운 것도 있다. (수련도 +10)" % best.name
		"creditor":
			if idx == 0 and s.money >= 30:
				pay_debt(30)
				out.text = "빚쟁이가 은자를 세어 보더니 고개를 끄덕였다. (남은 빚 %d냥)" % s.debt
			else:
				s.rep = maxi(0, s.rep - 2)
				out.text = "빚쟁이가 침을 뱉고 돌아갔다. 산 아래에 소문이 돈다. (명성 -2)"
		"rival":
			var fs = _fighters()
			out.popups.append(_battle(fs[idx], ctx.enemy, int(ctx.epow), "rival"))
		"tournament":
			var fs = _fighters(true)
			s.flags["tour_results"] = []
			s.flags["tour_used"] = []
			if fs.is_empty():
				out.text = "화산은 이번 대회에 나가지 못했다."
				_tour_end(out, "불참")
			else:
				s.flags["tour_used"] = [int(fs[idx].id)]
				_pick_tour_exile()
				out.popups.append(_bracket(0))
				out.popups.append_array(_tour_duel(fs[idx], 0, "tour1"))
		"tour_next":
			var stage = int(ctx.stage)
			var fs = _fighters(true, s.flags.get("tour_used", []))
			if idx >= fs.size():
				_tour_result("기권")
				out.text = "내보낼 제자가 없어 기권했다."
				_tour_end(out, "4강" if stage == 1 else "준우승")
			else:
				var used: Array = s.flags.get("tour_used", [])
				used.append(int(fs[idx].id))
				s.flags["tour_used"] = used
				out.popups.append_array(_tour_duel(fs[idx], stage, "tour2" if stage == 1 else "tour3"))
	save()
	return out

func _strongest() -> Dictionary:
	var best = {}
	for d in s.disciples:
		if best.is_empty() or power(d) > power(best):
			best = d
	return best

# ---------------------------------------------------------------- 비무

func _battle(d: Dictionary, enemy: String, epow: int, tag: String) -> Dictionary:
	if tag == "bandit":
		var foe: String = ["흑호채 졸개떼", "흑호채 도끼잡이", "흑호채 암기수"].pick_random()
		var b = _duel(d, foe, epow, tag, foe, "흑호채 토벌")
		b.intro = "%s이(가) 산적들 앞에 섰다. 마을 사람들이 문틈으로 숨죽여 지켜본다." % d.name
		return b
	var r = _duel(d, "흑풍문", epow, tag, enemy, "흑풍문의 도전")
	r.intro = "%s과(와) %s이(가) 화산의 땅을 걸고 마주 섰다." % [d.name, enemy]
	return r

const TACTICS := ["몰아친다", "받아넘긴다", "빈틈을 노린다"]

func duel_step(st: Dictionary, tactic: int) -> Array:
	# st: {hp_a, hp_b, pa, pb, round}
	var lines = []
	st.round = int(st.round) + 1
	var atk_mult = 1.0
	var def_mult = 1.0
	match tactic:
		0:
			atk_mult = 1.3
			def_mult = 1.2
		1:
			atk_mult = 0.9
			def_mult = 0.65
		2:
			atk_mult = 2.0 if randf() < 0.4 else 0.7
	var ratio = float(st.pa) / float(st.pb)
	var dmg_a = 14.0 * pow(ratio, 0.9) * randf_range(0.75, 1.25) * atk_mult
	var dmg_b = 14.0 * pow(1.0 / ratio, 0.9) * randf_range(0.75, 1.25) * def_mult
	st.hp_b = maxf(0.0, float(st.hp_b) - dmg_a)
	st.hp_a = maxf(0.0, float(st.hp_a) - dmg_b)
	var a_moves = ["매화 검로가 펼쳐진다", "검끝이 세 번 떨린다", "한 걸음 파고들며 찌른다", "검을 비틀어 빈틈을 연다", "옷자락이 갈라진다"]
	var b_moves = ["묵직한 도가 내리친다", "옆구리를 파고든다", "장력이 가슴을 때린다", "발이 하체를 쓸어온다"]
	if tactic == 2 and atk_mult > 1.5:
		lines.append("빈틈을 꿰뚫었다! 회심의 일격! (-%d)" % int(dmg_a))
	elif tactic == 2:
		lines.append("빈틈을 노렸지만 헛쳤다. (-%d)" % int(dmg_a))
	else:
		lines.append("%s (-%d)" % [a_moves.pick_random(), int(dmg_a)])
	lines.append("상대의 반격, %s (-%d)" % [b_moves.pick_random(), int(dmg_b)])
	return lines

func finish_battle(b: Dictionary, won: bool) -> Dictionary:
	if String(b.tag).begins_with("st_"):
		return _story_battle(b, won)
	var d = find(b.id)
	var out = {"text": "", "popups": []}
	match b.tag:
		"exile":
			if won:
				s.rep += 6
				out.text = "%s이(가) 검을 떨어뜨렸다.\n\n「…화산의 검은 여전하군.」\n\n그는 뒤돌아보지 않고 산을 내려갔다. (명성 +6)" % b.exile
			else:
				d.injury = 2
				var lost := mini(30, maxi(0, int(s.money)))
				s.money -= lost
				s.rep = maxi(0, int(s.rep) - 3)
				out.text = "%s이(가) 크게 다쳤다. %s은(는) 창고에서 은자를 챙겨 웃으며 사라졌다. (부상 2개월, 은자 -%d, 명성 -3)" % [d.name, b.exile, lost]
		"bandit":
			if won:
				s.money += 35
				s.rep += 4
				s.flags["bandit_won"] = int(s.flags.get("bandit_won", 0)) + 1
				out.text = "산적들이 혼비백산 달아났다. 이장이 사례금을 건넸다. (은자 +35, 명성 +4)"
			else:
				d.injury = 2
				s.rep = maxi(0, s.rep - 1)
				out.text = "%s이(가) 크게 다쳐 업혀 돌아왔다. (부상 2개월, 명성 -1)" % d.name
		"rival":
			if won:
				s.money += 40
				s.rep += 15
				out.text = "위철산이 검을 떨어뜨렸다.\n\n「…화산이 아직 죽지 않았군.」\n\n(은자 +40, 명성 +15)"
				s.flags["rival_won"] = true
			else:
				s.debt += 50
				s.rep = maxi(0, s.rep - 10)
				d.injury = 1
				out.text = "패배했다. 흑풍문이 산 아래 밭을 가져갔고, 그 땅값만큼 빚이 늘었다.\n\n(빚 +50, 명성 -10)\n\n언젠가 갚아 주리라."
		"tour1", "tour2":
			if won:
				var next = "tour2" if b.tag == "tour1" else "tour3"
				var stage = 1 if b.tag == "tour1" else 2
				var en = "%s 대표" % tour_foes()[stage]
				var ep = tour_pow(stage)
				s.rep += 10
				_tour_result("승")
				out.text = "승리! 다음 상대는 %s다. (명성 +10)" % en
				out.popups.append(_bracket(stage))
				var ch = _fighter_choices(true, s.flags.get("tour_used", []))
				var t2 = "%s에 누구를 내보내겠는가? (이미 나간 제자는 나갈 수 없다)" % ("준결승" if stage == 1 else "결승")
				if ch.is_empty():
					t2 = "더 내보낼 제자가 없다."
				ch.append("기권한다")
				out.popups.append(_ev("tour_next", "다음 출전자", t2, ch, {"stage": stage}))
			else:
				s.rep += 3
				_tour_result("패")
				out.text = "%s에서 아쉽게 패했다. 하지만 화산의 이름은 다시 강호에 오르내리기 시작했다. (명성 +3)" % ("예선" if b.tag == "tour1" else "준결승")
				_tour_end(out, "예선 탈락" if b.tag == "tour1" else "4강")
		"tour3":
			if won:
				s.rep += 50
				s.flags["champion"] = true
				s.flags["champion_count"] = int(s.flags.get("champion_count", 0)) + 1
				_tour_result("승")
				out.text = "결승에서 이겼다!\n\n관중석이 술렁이다가, 누군가 외쳤다.\n「화산이 돌아왔다!」\n\n(명성 +50)"
				_tour_end(out, "우승")
			else:
				s.rep += 15
				_tour_result("패")
				out.text = "결승에서 졌다. 그래도 준우승이다. 화산의 이름이 천하에 다시 알려졌다. (명성 +15)"
				_tour_end(out, "준우승")
	if String(b.tag).begins_with("tour") and b.has("exile"):
		if won:
			out.text += "\n\n비무대를 내려가던 %s이(가) 걸음을 멈추고, 화산 쪽을 향해 짧게 고개를 숙였다." % b.exile
		else:
			out.text += "\n\n%s은(는) 화산 쪽을 돌아보지도 않고 비무대를 내려갔다." % b.exile
	save()
	return out

# ---------------------------------------------------------------- 비무대회 일정
# 첫 대회는 4년 12월, 그 뒤로 3년마다 열린다. 대회가 거듭될수록 상대가 강해진다.
const TOUR_BASE := [60, 85, 115]
const TOUR_SECTS := ["곤륜파", "아미파", "무당파", "소림사", "점창파", "청성파", "종남파", "공동파", "개방"]

func tour_year() -> int:
	return int(s.flags.get("tour_year", 4))

func tour_t() -> int:
	return (tour_year() - 1) * 12 + 12

func tour_count() -> int:
	return int(s.flags.get("tour_count", 0))

func tour_pow(stage: int) -> int:
	return int(TOUR_BASE[stage] * pow(1.6, tour_count()))

func tour_foes() -> Array:
	# 대회마다 상대 문파 셋이 바뀐다
	var n = TOUR_SECTS.size()
	var i0 = (tour_count() * 3) % n
	return [TOUR_SECTS[i0], TOUR_SECTS[(i0 + 1) % n], TOUR_SECTS[(i0 + 2) % n]]

func _tour_end(out: Dictionary, place: String) -> void:
	s.flags.erase("tour_exile")
	var hist: Array = s.flags.get("tour_history", [])
	hist.append("%d년 %s" % [tour_year(), place])
	s.flags["tour_history"] = hist
	s.flags["tour_count"] = tour_count() + 1
	s.flags["tour_year"] = tour_year() + 3
	var champ = int(s.flags.get("champion_count", 0))
	var reward = _tour_reward(place, out)
	if reward != "":
		out.text += "\n\n" + reward
	var txt = "무림맹이 다음 비무대회를 공표했다.\n\n「%d년 12월, 제%d회 무림맹 비무대회를 연다.」\n\n새 목표: %d년 12월 비무대회 우승\n상대는 지난 대회보다 강해진다. (예선 상대 무력 약 %d)" % [tour_year(), tour_count() + 1, tour_year(), tour_pow(0)]
	if champ > 0:
		txt += "\n\n지금까지 우승 %d회." % champ
	txt += "\n\n힌트: 경지가 높을수록 무력이 크게 오른다. 절정 이상은 폐관으로 깨달음을 얻은 뒤 돌파할 수 있다."
	out.popups.append({"kind": "story", "title": "다음 목표", "text": txt})

func _fix_tour_schedule() -> void:
	# 예전 저장: 대회가 이미 지났는데 일정이 없으면 다음 대회를 잡는다
	if not s.flags.get("debt_done", false) or s.flags.has("tour_year"):
		return
	var y = 4
	var n = 0
	while (y - 1) * 12 + 12 < t():
		y += 3
		n += 1
	s.flags["tour_year"] = y
	s.flags["tour_count"] = n

func _tour_result(r: String) -> void:
	var res: Array = s.flags.get("tour_results", [])
	res.append(r)
	s.flags["tour_results"] = res

func _bracket(stage: int) -> Dictionary:
	return {"kind": "bracket", "foes": tour_foes(), "stage": stage, "results": s.flags.get("tour_results", []).duplicate(), "year": tour_year(), "no": tour_count() + 1}

func _tour_reward(place: String, out: Dictionary) -> String:
	var m = 1.0 + 0.5 * tour_count()
	match place:
		"우승":
			var money = int(200 * m)
			s.money += money
			s.elixir += 3
			var art = ""
			for a in D.ART_ORDER:
				if not s.library.has(a):
					art = a
					break
			var t = "[우승 보상] 은자 +%d, 영약 +3" % money
			if art != "":
				s.library.append(art)
				t = "[우승 보상] 은자 +%d, 영약 +3, 무림맹 서고의 비급 「%s」" % [money, art]
			t += "\n천하의 인재가 문파를 찾아온다. (특별 입문자)"
			out.popups.append(_recruit_popup("우승의 명성", "우승 소식이 퍼지자 천하의 인재들이 산문을 두드렸다. 한 명을 받아들일 수 있다.", 3, 3))
			return t
		"준우승":
			var money = int(100 * m)
			s.money += money
			s.elixir += 2
			return "[준우승 보상] 은자 +%d, 영약 +2" % money
		"4강":
			var money = int(50 * m)
			s.money += money
			s.elixir += 1
			return "[4강 보상] 은자 +%d, 영약 +1" % money
	return ""

# ---------------------------------------------------------------- 비무대회: 초식 연계 전투
# 매 합마다 내공을 써서 무공 카드를 골라 순서대로 잇는다. 상대의 다음 수가 미리 보인다.
const SECT_AI := {
	"곤륜파": {"trait": "경공의 달인. 가끔 몸을 빼서 첫 초식을 흘린다.", "cycle": ["공격", "회피", "강공"]},
	"아미파": {"trait": "의술에 밝아 틈틈이 상처를 회복한다.", "cycle": ["공격", "회복", "공격", "강공"]},
	"무당파": {"trait": "반격 자세에서 받은 피해의 절반을 되돌려준다.", "cycle": ["공격", "반격", "공격", "강공"]},
	"소림사": {"trait": "단단한 몸. 방어 자세에서는 피해를 반만 받는다.", "cycle": ["방어", "공격", "강공"]},
	"점창파": {"trait": "쾌검. 빠른 연타로 몰아친다.", "cycle": ["연타", "공격", "연타", "강공"]},
	"청성파": {"trait": "독을 묻힌 검. 중독되면 매 합 피해를 입는다.", "cycle": ["독", "공격", "강공"]},
	"종남파": {"trait": "진법을 펼칠 때마다 강해진다.", "cycle": ["진법", "공격", "강공"]},
	"공동파": {"trait": "몸을 돌보지 않는 맹공. 크게 친 뒤엔 숨을 고른다.", "cycle": ["강공", "강공", "숨 고르기"]},
	"개방": {"trait": "취권처럼 종잡을 수 없다.", "cycle": ["공격", "강공", "연타", "회피", "방어"]},
	"흑풍문": {"trait": "묵직한 도법. 강공이 잦다.", "cycle": ["공격", "강공", "방어", "강공"]},
	"혈사련": {"trait": "사파의 살수. 독과 연타로 몰아친다.", "cycle": ["독", "연타", "회피", "강공"]},
	"혈마": {"trait": "혈사련의 련주. 피를 먹을수록 강해지는 마공.", "cycle": ["진법", "강공", "독", "연타", "회복"]},
	"무림맹": {"trait": "맹주가 보낸 자객. 소리 없이 빈틈을 찌른다.", "cycle": ["회피", "연타", "강공", "회피"]},
	"마교": {"trait": "마교 호법. 단단하고 끈질기다.", "cycle": ["방어", "강공", "회복", "강공"]},
	"흑호채 졸개떼": {"trait": "여럿이 사방에서 에워싼다. 경공으로 빠져나가거나 지켜보며 버텨야 한다.", "cycle": ["포위", "공격", "포위", "강공"]},
	"흑호채 도끼잡이": {"trait": "큰 도끼를 휘두른다. 크게 친 뒤엔 숨이 찬다.", "cycle": ["공격", "강공", "숨 고르기", "강공"]},
	"흑호채 암기수": {"trait": "멀리서 표창을 던진다. 몸을 빼도 소용없다. 던질 때 몰아쳐라.", "cycle": ["암기", "회피", "암기", "공격"]},
	"흑호채 부두목": {"trait": "외팔 곽표. 졸개들을 부리며 도끼를 휘두른다.", "cycle": ["포위", "강공", "공격", "숨 고르기"]},
	"흑호채 두목": {"trait": "흑호 마천웅. 포효할수록 사나워진다.", "cycle": ["포효", "공격", "포위", "강공", "암기", "숨 고르기"]},
	"무림맹 토벌대": {"trait": "맹의 정예. 진법으로 에워싸고 몰아친다.", "cycle": ["진법", "포위", "공격", "강공"]},
	"무림맹주": {"trait": "맹주 종리혁. 구파일방의 무공을 두루 익혔다.", "cycle": ["반격", "강공", "방어", "연타", "진법", "강공"]},
}
const INTENT_DESC := {
	"공격": "평범한 공격", "강공": "큰 일격 (피해 1.8배)", "연타": "두 번 연속 공격",
	"회피": "이번 합 첫 공격 초식을 피한다", "회복": "상처를 회복한다", "반격": "받은 피해의 절반을 되돌린다",
	"방어": "받는 피해 절반 (보조 무공은 뚫는다)", "독": "공격하며 중독시킨다", "진법": "이후 공격력 +20%", "숨 고르기": "공격하지 않고, 받는 피해 1.3배",
	"포위": "사방에서 덤빈다 (경공이나 지켜보기가 아니면 피해 1.5배)", "암기": "표창을 던진다 (경공·지켜보기로 줄일 수 없다)",
	"포효": "공격하지 않고 기세를 올린다 (이후 공격력 +20%)",
}
const GRADE_MULT := {"기초": 1.0, "상승": 1.6, "비전": 2.4, "절기": 3.6}
const GRADE_COST := {"기초": 1, "상승": 2, "비전": 3, "절기": 4}
const DUEL_ROUNDS := 12
const DUEL_P := 2.6
const DUEL_E := 9.0

func _duel(d: Dictionary, sect: String, epow: int, tag: String, enemy := "", title := "") -> Dictionary:
	return {"kind": "duel", "id": d.id, "name": d.name, "pow": power(d), "enemy": enemy if enemy != "" else "%s 대표" % sect, "sect": sect, "epow": epow, "tag": tag, "title": title}

func card_desc(type: String, grade: String) -> String:
	match type:
		"내공":
			return "다음 공격 +50%, 체력 +5"
		"경공":
			return "이번 합 받는 피해 -60%"
		"보조":
			return "다음 공격 +40%, 방어 무시"
	return "공격 (위력 ×%.1f)" % GRADE_MULT[grade]

func duel_cards(d: Dictionary) -> Array:
	var cards = [{"id": "base", "name": "기본 검격", "type": "검법", "grade": "기초", "cost": 0, "mastery": 0.0, "desc": "약한 일격"}]
	for a in D.ART_ORDER:
		if d.arts.has(a):
			var info: Dictionary = D.ARTS[a]
			var cost: int = GRADE_COST[info.grade]
			if info.type in ["내공", "경공", "보조"]:
				cost = 1
			cards.append({"id": a, "name": a, "type": info.type, "grade": info.grade, "cost": cost, "mastery": float(d.arts[a]), "desc": card_desc(info.type, info.grade)})
	return cards

func duel_start(b: Dictionary) -> Dictionary:
	var d = find(b.id)
	var r = int(d.realm)
	var st = {"hp_a": 100.0, "hp_b": 100.0, "pa": maxi(1, int(b.pow)), "pb": int(b.epow), "round": 0, "sect": b.sect,
		"qi_max": 3 + (1 if r >= 4 else 0) + (1 if r >= 6 else 0), "qi": 0, "poison": 0, "zhen": 0, "intent": "",
		"read": {}, "combos": []}
	st.qi = st.qi_max
	st.intent = _intent(st)
	return st

func _intent(st: Dictionary) -> String:
	var cyc: Array = SECT_AI[st.sect].cycle
	if st.sect == "개방":
		return cyc.pick_random()
	return cyc[int(st.round) % cyc.size()]

func _is_attack(c: Dictionary) -> bool:
	return c.type == "검법" or c.type == "절기"

# 고른 순서에서 생기는 연계 이름들
func _combo_of(a: Dictionary, b: Dictionary) -> Array:
	# [이름, 배율]
	if not _is_attack(b):
		return ["", 1.0]
	if a.type == "내공":
		return ["기검합일", 1.3]
	if a.type == "경공":
		return ["보법검", 1.25]
	if a.type == "보조":
		return ["검기종횡", 1.25]
	if a.id == "base" and b.id != "base":
		return ["허실", 1.35]
	if _is_attack(a) and a.id != b.id:
		return ["연환검", 1.3]
	return ["", 1.0]

func combo_names(seq: Array) -> Array:
	var out = []
	for i in range(1, seq.size()):
		var cn: String = _combo_of(seq[i - 1], seq[i])[0]
		if cn != "":
			out.append(cn)
	if seq.size() >= 3:
		out.append("삼연격")
	return out

# 같은 연계를 연달아 쓰면 상대가 간파한다
func read_mult(st: Dictionary, combo: String) -> float:
	var n = int(st.get("read", {}).get(combo, 0))
	return maxf(0.4, 1.0 - 0.3 * n)

const ALL_COMBOS := ["기검합일", "보법검", "검기종횡", "허실", "연환검"]

func duel_play(st: Dictionary, seq: Array) -> Array:
	var lines = []
	var ratio = float(st.pa) / float(st.pb)
	var unit = DUEL_P * pow(ratio, 1.3)
	var charge = 1.0
	var pierce = false
	var guard = 1.0
	var total = 0.0
	var intent: String = st.intent
	var enemy_evade = intent == "회피"
	var enemy_def = 0.5 if intent == "방어" else (1.3 if intent == "숨 고르기" else 1.0)
	var bonus3 = 1.2 if seq.size() >= 3 else 1.0
	var prev = {}
	var spent = 0
	if not st.has("read"):
		st["read"] = {}
		st["combos"] = []
	var used_combos = []
	for c in seq:
		spent += int(c.cost)
		var combo = ""
		var rtag = ""
		match c.type:
			"내공":
				charge += 0.5
				st.hp_a = minf(100.0, float(st.hp_a) + 5.0)
				lines.append("「%s」 단전에 기를 모은다." % c.name)
			"경공":
				guard *= 0.4
				lines.append("「%s」 몸이 바람처럼 가벼워진다." % c.name)
			"보조":
				charge += 0.4
				pierce = true
				lines.append("「%s」 검끝에 기운이 맺힌다." % c.name)
			_:
				var m: float = GRADE_MULT[c.grade] * (0.6 + 0.6 * float(c.mastery) / 100.0)
				if c.id == "base":
					m = 0.6
				var first = false
				if not prev.is_empty():
					var cb: Array = _combo_of(prev, c)
					combo = cb[0]
					m *= float(cb[1])
					if combo != "":
						var rm = read_mult(st, combo)
						if rm < 1.0:
							m *= rm
							rtag = " (간파당함)"
						used_combos.append(combo)
					if combo != "" and not st.combos.has(combo):
						st.combos.append(combo)
						m *= 1.3
						first = true
				var dmg = unit * m * charge * bonus3 * randf_range(0.75, 1.25)
				var crit = randf() < 0.15
				if crit:
					dmg *= 1.8
				if enemy_evade:
					lines.append("「%s」! 상대가 몸을 빼서 흘렸다." % c.name)
					enemy_evade = false
					dmg = 0.0
				else:
					if not pierce:
						dmg *= enemy_def
					var tag = (" · " + combo + "!") if combo != "" else ""
					if first:
						tag += " 첫 연계!"
					if crit:
						tag += " 회심!"
					tag += rtag
					lines.append("「%s」%s (-%d)" % [c.name, tag, int(dmg)])
				st.hp_b = maxf(0.0, float(st.hp_b) - dmg)
				total += dmg
				charge = 1.0
				pierce = false
		prev = c
		if float(st.hp_b) <= 0.0:
			break
	if seq.is_empty():
		lines.append("자세를 가다듬으며 상대의 수를 지켜본다.")
		guard *= 0.7
	# 상대의 차례
	if float(st.hp_b) > 0.0:
		var eunit = DUEL_E * pow(1.0 / ratio, 1.3) * (1.0 + 0.2 * int(st.zhen)) * randf_range(0.7, 1.3)
		if randf() < 0.12:
			eunit *= 1.7
		var dmg = 0.0
		match intent:
			"공격":
				dmg = eunit
				lines.append("상대의 공격! (-%d)" % int(dmg * guard))
			"강공":
				dmg = eunit * 1.8
				lines.append("상대가 크게 내리친다! (-%d)" % int(dmg * guard))
			"연타":
				dmg = eunit * 1.4
				lines.append("상대의 쾌검이 두 번 번뜩인다! (-%d)" % int(dmg * guard))
			"독":
				dmg = eunit * 0.8
				st.poison = int(st.poison) + 3
				lines.append("독 묻은 검이 스쳤다. 중독! (-%d)" % int(dmg * guard))
			"진법":
				dmg = eunit * 0.5
				st.zhen = int(st.zhen) + 1
				lines.append("상대가 진법을 펼쳐 기세가 오른다. (-%d)" % int(dmg * guard))
			"회복":
				st.hp_b = minf(100.0, float(st.hp_b) + 12.0)
				lines.append("상대가 상처를 다스렸다. (+12)")
			"반격":
				dmg = total * 0.5 / maxf(guard, 0.4)
				lines.append("상대가 받아친다! 되돌아온 기운 (-%d)" % int(dmg * guard))
			"회피", "방어":
				dmg = eunit * 0.6
				lines.append("상대가 틈을 노려 찌른다. (-%d)" % int(dmg * guard))
			"숨 고르기":
				lines.append("상대가 숨을 고른다.")
			"포위":
				var dodge = seq.is_empty()
				for c in seq:
					if c.type == "경공":
						dodge = true
				if dodge:
					dmg = eunit
					lines.append("에워싼 적들 사이로 빠져나갔다. (-%d)" % int(dmg * guard))
				else:
					dmg = eunit * 1.5
					lines.append("사방에서 덤벼든다! (-%d)" % int(dmg * guard))
			"암기":
				dmg = eunit * 0.9 / guard
				lines.append("표창이 날아든다! (-%d)" % int(dmg * guard))
			"포효":
				st.zhen = int(st.zhen) + 1
				lines.append("상대가 포효하며 기세를 올린다.")
		st.hp_a = maxf(0.0, float(st.hp_a) - dmg * guard)
	if int(st.poison) > 0 and float(st.hp_a) > 0.0:
		st.hp_a = maxf(0.0, float(st.hp_a) - int(st.poison))
		lines.append("독이 퍼진다. (-%d)" % int(st.poison))
	var nr = {}
	for cn in used_combos:
		nr[cn] = int(st.read.get(cn, 0)) + 1
	st.read = nr
	st.round = int(st.round) + 1
	var left = int(st.qi) - spent
	st.qi = int(st.qi_max) + mini(1, maxi(0, left))
	st.intent = _intent(st)
	return lines

func duel_over(st: Dictionary) -> bool:
	return float(st.hp_a) <= 0.0 or float(st.hp_b) <= 0.0 or int(st.round) >= DUEL_ROUNDS

func duel_won(st: Dictionary) -> bool:
	if float(st.hp_b) <= 0.0 and float(st.hp_a) > 0.0:
		return true
	if float(st.hp_a) <= 0.0:
		return false
	return float(st.hp_a) >= float(st.hp_b)

# 자동 테스트용: 간파되지 않은 연계를 골라 쓰는 사람
func duel_auto_pick(st: Dictionary, cards: Array) -> Array:
	var qi = int(st.qi)
	var atk = []
	var sup = []
	var base = cards[0]
	for c in cards:
		if _is_attack(c) and c.id != "base":
			atk.append(c)
		elif not _is_attack(c):
			sup.append(c)
	atk.sort_custom(func(a, b): return GRADE_COST[a.grade] > GRADE_COST[b.grade])
	var best = []
	var best_score = -1.0
	var heads = sup + [base] + atk
	for h in heads:
		for a in atk:
			if h.id == a.id or int(h.cost) + int(a.cost) > qi:
				continue
			var cb: Array = _combo_of(h, a)
			var sc = float(GRADE_MULT[a.grade]) * float(cb[1]) * (read_mult(st, cb[0]) if cb[0] != "" else 1.0)
			if cb[0] != "" and not st.get("combos", []).has(cb[0]):
				sc *= 1.3
			if sc > best_score:
				best_score = sc
				best = [h, a]
	if best.is_empty():
		return [base]
	var left = qi - int(best[0].cost) - int(best[1].cost)
	for a in atk:
		if a.id != best[1].id and int(a.cost) <= left:
			best.append(a)
			break
	return best

# ================================================================ 이야기 줄기
# 여러 줄기가 동시에 굴러간다. 매달 조건이 맞는 이야기 사건을 하나만 꺼낸다.
#  - 메인 2부 「잃어버린 절기」: 첫 비무대회 뒤 시작
#  - 제자 사연: 입문할 때 숨겨진 사연이 조건을 채우면 드러난다
#  - 기억(복선): 예전 선택이 나중 사건의 내용을 바꾼다
const SECRETS := {
	"멸문": "멸문 가문의 후손",
	"첩자": "다른 문파의 첩자",
	"혈통": "명문가의 숨은 핏줄",
}

func _mem() -> Dictionary:
	if not s.has("mem"):
		s["mem"] = {}
	return s.mem

func _story() -> Dictionary:
	if not s.has("story"):
		s["story"] = {"main2": 0, "main2_t": 0, "pieces": 0}
	return s.story

func _story_beat() -> Dictionary:
	var ev = _secret_beat()
	if not ev.is_empty():
		return ev
	for f in [_tiger_beat, _main2_beat, _main3_beat, _main4_beat, _main5_beat, _finale_beat]:
		ev = f.call()
		if not ev.is_empty():
			return ev
	return {}

# ---------------------------------------------------------------- 제자 사연
func _secret_beat() -> Dictionary:
	for d in s.disciples:
		var sec: String = d.get("secret", "")
		if sec == "" or d.get("secret_known", false) or int(d.injury) > 0:
			continue
		match sec:
			"멸문":
				if int(d.realm) >= 3:
					return _ev("st_sec_revenge", "불타는 장원의 꿈", "밤마다 %s이(가) 식은땀을 흘리며 깨어난다. 절정에 오른 뒤로 잃었던 기억이 돌아온 것이다.\n\n그는 십 년 전 하룻밤에 멸문한 운가장의 마지막 핏줄이었다. 불길 속에서 본 자객들의 손목에는 핏빛 뱀 문신이 있었다.\n\n「문주님… 저는 원수를 갚아야 합니다.」" % d.name,
						["함께 원수를 찾자고 약속한다", "복수를 내려놓으라고 타이른다"], {"id": d.id})
			"첩자":
				if t() - int(d.get("joined", t())) >= 10 and randf() < 0.3:
					return _ev("st_sec_spy", "밤하늘의 비둘기", "새벽마다 뒷산에서 비둘기가 날아오른다. 뒤를 밟아 보니 %s이(가) 서신을 묶어 날리고 있었다.\n\n서신에는 화산의 수련법과 제자들의 경지가 적혀 있었다. 그는 공동파가 심어 둔 첩자였다.\n\n%s은(는) 무릎을 꿇었다. 「처음엔 명령이었지만… 이제 화산이 제 집입니다.」" % [d.name, d.name],
						["문파에서 내쫓는다", "이중첩자로 쓴다", "용서하고 품는다"], {"id": d.id})
			"혈통":
				if int(d.realm) >= 2:
					return _ev("st_sec_blood", "산문 앞의 가마", "화려한 가마가 산문 앞에 멈췄다. 내린 사람은 남궁세가의 가주였다.\n\n「%s은(는) 십오 년 전 잃어버린 내 아들이오. 데려가게 해 주시오. 그동안 키워 준 은혜로 은자 300냥을 드리겠소.」\n\n%s은(는) 말없이 문주의 얼굴만 바라본다." % [d.name, d.name],
						["가문으로 돌려보낸다 (은자 300냥)", "화산의 제자로 남게 한다"], {"id": d.id})
	return {}

# ---------------------------------------------------------------- 메인 2부: 잃어버린 절기
func _main2_beat() -> Dictionary:
	var st = _story()
	var step = int(st.main2)
	var gap = t() - int(st.main2_t)
	if not s.flags.get("debt_done", false) or tour_count() < 1:
		return {}
	match step:
		0:
			var txt = "백발의 검객이 산문을 두드렸다. 허리에 찬 검집에 화산의 매화 문양이 새겨져 있다.\n\n「나는 곽운산. 네 사부와 같은 스승 밑에서 검을 배웠다.」\n\n"
			if _mem().get("old_master", false):
				txt += "어딘가 낯이 익다 싶더니, 몇 해 전 비 오는 밤 하룻밤 재워 준 그 노인이었다.\n「그날 너를 시험했다. 화산에 아직 사람이 있더구나.」\n\n"
			txt += "「화산의 몰락은 사고가 아니었다. 혈사련이라는 사파 무리가 화산의 절기 「화산낙일검」을 노렸지. 네 사부는 비급을 세 조각으로 찢어 강호에 숨겼다. 그 조각을 모아라. 그래야 화산이 완전히 돌아온다.」"
			return _ev("st_m0", "사부의 옛 벗", txt, ["조각을 찾겠다고 맹세한다"])
		1:
			if gap < 4:
				return {}
			if s.flags.get("rival_won", false):
				return _ev("st_m1_free", "흑풍문의 손님", "흑풍문 소문주 위철산이 홀로 산문에 찾아왔다. 예전 비무에서 패했던 그 사내다.\n\n「그날 이후 검을 다시 배웠소. 지고 나서야 보이는 것이 있더군.」\n\n그가 낡은 비단 조각을 내밀었다.\n「우리 문파 창고에 있던 것이오. 화산의 것이라 들었소. 돌려드리리다.」",
					["정중히 받는다"])
			return _ev("st_m1", "흑풍문의 창고", "곽운산이 첫 번째 조각의 행방을 알려왔다. 흑풍문 창고 깊숙이 있다고 한다.\n\n흑풍문 소문주 위철산이 비웃는다.\n「화산의 물건이라고? 갖고 싶으면 실력으로 가져가 봐라.」\n\n(이야기 전투 · 초식 연계)",
				_fighter_choices(true) + ["다음에 다시 온다"], {"epow": 70})
		2:
			if gap < 5:
				return {}
			var ch = []
			if s.money >= 200:
				ch.append("은자 200냥에 낙찰받는다")
			ch.append_array(_fighter_choices(true))
			ch.append("다음에 다시 온다")
			return _ev("st_m2", "사천 객잔의 경매", "두 번째 조각이 사천의 한 객잔 경매에 나왔다는 소식이다.\n\n경매장 구석에 손목에 핏빛 뱀 문신을 한 사내들이 앉아 있다. 혈사련이다. 돈으로 이길 수도, 그들이 조각을 들고 나갈 때 길을 막을 수도 있다.",
				ch, {"epow": 90, "buy": s.money >= 200})
		3:
			if gap < 5:
				return {}
			var txt = "마지막 조각은 혈사련 간부 「독수 사여홍」이 지니고 있다. 그를 쫓아 깊은 협곡으로 들어섰다.\n\n"
			var spy: String = _mem().get("spy", "")
			if spy == "released" or _mem().get("double_agent", false):
				txt += ("협곡 입구에서 낯익은 사내가 길을 막았다. 예전에 화산이 풀어 준 종남파 첩자였다.\n「은혜를 갚으러 왔소. 이 앞에 매복이 있소. 왼쪽 벼랑길로 가시오.」\n\n매복을 피해 사여홍의 등 뒤를 잡았다. (상대가 약해진 채로 싸운다)" if spy == "released" else "이중첩자로 쓰던 제자가 미리 빼낸 서신 덕분에 매복 위치를 알고 있었다.\n\n매복을 피해 사여홍의 등 뒤를 잡았다. (상대가 약해진 채로 싸운다)")
			else:
				txt += "협곡 양쪽에서 독침이 쏟아졌다. 매복이다! 제자 몇이 독침에 맞았다. (일부 제자 부상)"
			var av = find(_mem().get("avenger", -1))
			if not av.is_empty():
				txt += "\n\n사여홍의 손목에 핏빛 뱀 문신이 보이자, %s의 눈빛이 변했다. 「저자다. 운가장을 불태운 자가…」 (%s이(가) 나서면 더 강해진다)" % [av.name, av.name]
			return _ev("st_m3", "협곡의 독수", txt, _fighter_choices(true) + ["물러나 다음을 기약한다"], {"epow": 120 if spy != "released" and not _mem().get("double_agent", false) else 100})
		4:
			if gap < 1:
				return {}
			return _ev("st_m4", "화산낙일검", "세 조각의 비단을 맞추자, 해가 지는 산을 가르는 한 줄기 검로가 드러났다.\n\n곽운산이 오래도록 말이 없다가 입을 열었다.\n「네 사부가 이 날을 보았다면…」\n\n「화산낙일검」이 장경각에 올랐다. 현경에 이른 자만 익힐 수 있는 화산의 절기다.\n\n그날 밤, 혈사련의 련주가 강호에 격문을 띄웠다.\n「정파의 위선을 끝장내겠다.」\n\n정사대전의 불씨가 타오르기 시작했다.",
				["다가올 싸움을 준비한다"])
	return {}

func _story_resolve(ev: Dictionary, idx: int, out: Dictionary) -> void:
	var ctx: Dictionary = ev.get("ctx", {})
	var st = _story()
	if String(ev.id).begins_with("st_t") or String(ev.id).begins_with("st_p"):
		_story_resolve3(ev, idx, out)
		return
	if String(ev.id).begins_with("st_w") or String(ev.id).begins_with("st_g") or String(ev.id).begins_with("st_end"):
		_story_resolve2(ev, idx, out)
		return
	match ev.id:
		"st_sec_revenge":
			var d = find(ctx.id)
			d.secret_known = true
			if idx == 0:
				_mem()["avenger"] = int(d.id)
				d.prog = minf(100.0, float(d.prog) + 20.0)
				d.mind = minf(100.0, float(d.mind) + 15.0)
				out.text = "%s은(는) 이를 악물고 검을 다시 잡았다. 복수심이 그를 더 빠르게 키운다. (수련도 +20, 심마 +15)\n\n핏빛 뱀 문신… 어디선가 다시 마주칠 것이다." % d.name
			else:
				d.mind = maxf(0.0, float(d.mind) - 30.0)
				d.trait = "온화"
				out.text = "「원한을 품은 검은 결국 자신을 벤다.」\n%s은(는) 오래 울고 난 뒤, 한결 맑은 얼굴이 되었다. (심마 -30, 성격이 온화로 바뀜)" % d.name
			s.log.append("%d년 %d월 · %s의 사연이 드러났다: %s" % [s.year, s.month, d.name, SECRETS["멸문"]])
		"st_sec_spy":
			var d = find(ctx.id)
			d.secret_known = true
			match idx:
				0:
					s.disciples.erase(d)
					s.rep += 3
					out.text = "%s은(는) 고개를 숙이고 산을 내려갔다. 기강을 바로 세웠다는 소문이 돌았다. (명성 +3, 제자 이탈)" % d.name
				1:
					_mem()["double_agent"] = true
					s.money += 60
					out.text = "%s은(는) 이제 공동파에 거짓 서신을 보낸다. 공동파에서 받은 활동비도 고스란히 화산의 금고로 들어온다. (은자 +60)\n\n언젠가 그가 빼낸 정보가 쓸모 있을 것이다." % d.name
				2:
					d.trait = "온화"
					d.mind = maxf(0.0, float(d.mind) - 20.0)
					d.prog = minf(100.0, float(d.prog) + 10.0)
					out.text = "「이제부터 너는 화산의 제자다.」\n%s은(는) 비둘기장을 부수고 돌아왔다. (성격이 온화로 바뀜, 수련도 +10)" % d.name
			s.log.append("%d년 %d월 · %s의 사연이 드러났다: %s" % [s.year, s.month, d.name, SECRETS["첩자"]])
		"st_sec_blood":
			var d = find(ctx.id)
			d.secret_known = true
			if idx == 0:
				s.disciples.erase(d)
				s.money += 300
				_mem()["namgung"] = "returned"
				_mem()["namgung_name"] = d.name
				out.text = "%s은(는) 가마에 오르기 전 깊이 절을 올렸다. 「화산에서 배운 것을 잊지 않겠습니다.」 (은자 +300, 제자 이탈)\n\n남궁세가와 좋은 인연이 생겼다." % d.name
			else:
				_mem()["namgung"] = "kept"
				s.rep += 5
				d.bone = mini(10, int(d.bone) + 1)
				d.wit = mini(10, int(d.wit) + 1)
				out.text = "「저는 화산의 %s입니다.」\n가주는 씁쓸하게 웃으며 돌아갔다. 그날 이후 %s의 눈빛이 달라졌다. (명성 +5, 근골·오성 +1)" % [d.name, d.name]
			s.log.append("%d년 %d월 · %s의 사연이 드러났다: %s" % [s.year, s.month, d.name, SECRETS["혈통"]])
		"st_m0":
			st.main2 = 1
			st.main2_t = t()
			if _mem().get("old_master", false):
				s.elixir += 1
				out.text = "곽운산이 품에서 환약 하나를 꺼내 건넸다. 「그날 밥값이다.」 (영약 +1)\n\n새 목표: 화산낙일검의 조각 셋을 모은다."
			else:
				out.text = "새 목표: 화산낙일검의 조각 셋을 모은다."
			s.log.append("%d년 %d월 · 2부 「잃어버린 절기」가 시작되었다." % [s.year, s.month])
		"st_m1_free":
			_piece(out, "흑풍문 위철산이 돌려준 첫 번째 조각")
			st.main2 = 2
			st.main2_t = t()
		"st_m1":
			var fs = _fighters(true)
			if idx >= fs.size():
				st.main2_t = t()
				out.text = "아직 때가 아니다. 더 강해져서 다시 오자."
			else:
				out.popups.append(_duel(fs[idx], "흑풍문", int(ctx.epow), "st_m1", "흑풍문 소문주 위철산", "흑풍문의 창고"))
		"st_m2":
			var fs = _fighters(true)
			var off = 1 if ctx.get("buy", false) else 0
			if off == 1 and idx == 0:
				s.money -= 200
				_piece(out, "경매에서 낙찰받은 두 번째 조각. 혈사련 사내들이 이를 갈며 자리를 떴다.")
				st.main2 = 3
				st.main2_t = t()
			elif idx - off >= fs.size():
				st.main2_t = t()
				out.text = "경매는 다음 달로 미뤄졌다는 소문이다. 다시 기회가 올 것이다."
			else:
				out.popups.append(_duel(fs[idx - off], "혈사련", int(ctx.epow), "st_m2", "혈사련 행동대장", "사천 객잔의 경매"))
		"st_m3":
			var fs = _fighters(true)
			var spy: String = _mem().get("spy", "")
			if spy != "released" and not _mem().get("double_agent", false) and not _mem().get("ambushed", false):
				_mem()["ambushed"] = true
				var hurt = 0
				for d in s.disciples:
					if not d.master and hurt < 2 and int(d.injury) == 0:
						d.injury = 1
						hurt += 1
			if idx >= fs.size():
				st.main2_t = t()
				out.text = "협곡에서 물러났다. 사여홍은 다시 자취를 감췄지만, 언젠가 다시 꼬리를 잡을 것이다."
			else:
				var f = fs[idx]
				var b = _duel(f, "혈사련", int(ctx.epow), "st_m3", "혈사련 간부 독수 사여홍", "협곡의 독수")
				if int(f.id) == int(_mem().get("avenger", -1)):
					b.pow = int(b.pow * 1.2)
					b.name = "%s (복수의 검)" % f.name
				out.popups.append(b)
		"st_m4":
			if not s.library.has("화산낙일검"):
				s.library.append("화산낙일검")
			st.main2 = 5
			s.rep += 30
			s.log.append("%d년 %d월 · 화산낙일검을 되찾았다. 2부 완결." % [s.year, s.month])
			out.text = "2부 「잃어버린 절기」 완결. (명성 +30)"

func _piece(out: Dictionary, how: String) -> void:
	var st = _story()
	st.pieces = int(st.pieces) + 1
	out.text = "%s\n\n화산낙일검 조각 %d/3" % [how, int(st.pieces)]
	s.log.append("%d년 %d월 · 화산낙일검 조각을 찾았다 (%d/3)" % [s.year, s.month, int(st.pieces)])

func _story_battle(b: Dictionary, won: bool) -> Dictionary:
	if String(b.tag).begins_with("st_t") or String(b.tag).begins_with("st_p"):
		return _story_battle3(b, won)
	if String(b.tag).begins_with("st_w") or String(b.tag).begins_with("st_g"):
		return _story_battle2(b, won)
	var out = {"text": "", "popups": []}
	var st = _story()
	var d = find(b.id)
	match b.tag:
		"st_m1":
			if won:
				_piece(out, "위철산이 무릎을 꿇었다. 「…가져가시오.」 창고 깊은 곳에서 낡은 비단 조각을 찾았다.")
				st.main2 = 2
				s.rep += 5
			else:
				d.injury = 1
				out.text = "위철산의 도에 밀려났다. 「다음엔 좀 더 단련해 오시오.」 (부상 1개월)"
		"st_m2":
			if won:
				_piece(out, "혈사련 행동대장을 쓰러뜨리고 조각을 되찾았다. 쓰러진 자의 손목에 핏빛 뱀 문신이 선명하다.")
				if _mem().get("tiger_letter", false):
					out.text += "\n\n흑호채 두목의 품에서 나온 서신의 봉인과 같은 뱀이다."
				st.main2 = 3
				s.rep += 8
			else:
				d.injury = 1
				out.text = "혈사련이 조각을 들고 사라졌다. 하지만 행방은 곧 다시 드러날 것이다. (부상 1개월)"
		"st_m3":
			if won:
				_piece(out, "독수 사여홍이 쓰러지며 웃었다. 「련주께서… 곧 강호를 뒤엎으실 것이다.」 그의 품에서 마지막 조각이 나왔다.")
				st.main2 = 4
				s.rep += 15
				var av = find(_mem().get("avenger", -1))
				if not av.is_empty() and int(av.id) == int(b.id):
					av.mind = maxf(0.0, float(av.mind) - 40.0)
					out.text += "\n\n%s은(는) 오래도록 하늘을 올려다보았다. 운가장의 원수를 갚았다. (심마 -40)" % av.name
			else:
				d.injury = 2
				out.text = "사여홍의 독에 당했다. 그는 웃으며 협곡 너머로 사라졌다. (부상 2개월)"
	st.main2_t = t()
	save()
	return out

# 기록 탭에 보여 줄 이야기 진행 상황
func serpent_line() -> String:
	var m = _mem()
	if m.get("snake_truth", false):
		return "핏빛 뱀의 행방: 뱀의 머리는 무림맹주 종리혁이었다 (회수)"
	var n = 0
	var have = []
	if m.get("tiger_letter", false):
		n += 1
	if _step("main2") >= 3:
		n += 1
	for d in s.disciples:
		if d.get("secret", "") == "멸문" and d.get("secret_known", false):
			n += 1
			break
	if m.get("half_seal", false):
		n += 1
	if n == 0:
		return ""
	return "핏빛 뱀의 행방: 단서 %d/4 · 뱀의 머리는 아직 드러나지 않았다" % n

func story_lines() -> Array:
	var out = []
	var st = _story()
	var step = int(st.main2)
	if not s.flags.get("debt_done", false):
		out.append("1부 · 화산의 마지막 등불: 1년 12월까지 빚 300냥을 갚는다")
	elif step == 0:
		out.append("1부 · 화산의 마지막 등불: 완결 · 다음: %d년 12월 비무대회" % tour_year())
		if tour_count() < 1:
			out.append("2부 · 잃어버린 절기: 첫 비무대회가 끝나면 시작")
	elif step < 5:
		var hint = ["", "흑풍문 창고를 찾아간다", "사천 객잔의 경매", "혈사련 간부를 쫓는다", "세 조각을 맞춘다"][step]
		out.append("2부 · 잃어버린 절기: 조각 %d/3 · 다음: %s" % [int(st.pieces), hint])
	else:
		out.append("2부 · 잃어버린 절기: 완결")
	var extra = story_lines3()
	for l in extra:
		if l.begins_with("외전"):
			out.insert(mini(1, out.size()), l)
	out.append_array(story_lines2())
	var sl = serpent_line()
	if sl != "":
		out.append(sl)
	for d in s.disciples:
		if d.get("secret_known", false):
			out.append("%s의 사연: %s" % [d.name, SECRETS[d.secret]])
	return out

# ================================================================ 3부 · 4부 · 결말
# 앞 이야기의 결과가 뒤 이야기의 원인이 되도록, 모든 분기는 _mem()에 남겨 두고 읽는다.

func _step(key: String) -> int:
	return int(_story().get(key, 0))

func _set_step(key: String, n: int) -> void:
	var st = _story()
	st[key] = n
	st[key + "_t"] = t()

func _gap(key: String) -> int:
	return t() - int(_story().get(key + "_t", 0))

func _weakest_disciple() -> Dictionary:
	var w = {}
	for d in s.disciples:
		if d.master or int(d.id) == int(_mem().get("heir", -1)):
			continue
		if w.is_empty() or power(d) < power(w):
			w = d
	return w

# ---------------------------------------------------------------- 3부: 정사대전
func _main3_beat() -> Dictionary:
	if _step("main2") < 5:
		return {}
	var step = _step("main3")
	var m = _mem()
	match step:
		0:
			if _gap("main2") < 6:
				return {}
			return _ev("st_w0", "무림맹의 소집령", "혈사련 련주 「혈마」 사도현이 장강 이북의 마을들을 불태우기 시작했다.\n\n무림맹 맹주의 서신이 왔다.\n「구파일방은 제자를 보내 전선을 지켜라. 공을 세운 문파는 천하가 기억할 것이다.」\n\n화산의 제자는 아직 많지 않다. 얼마나 보낼 것인가?",
				["제자 대부분을 보낸다 (명성 크게 오름, 대가가 따를 수 있다)", "꼭 필요한 만큼만 보낸다", "화산은 산문을 지킨다 (명성 하락)"])
		1:
			if _gap("main3") < 4:
				return {}
			var txt = ""
			if int(m.get("war", 1)) == 0:
				txt = "화산이 산문을 지키는 동안, 혈사련이 산 아래 마을까지 내려왔다. 화산에 쌀을 대 주던 그 마을이다.\n\n물러설 곳이 없다."
			else:
				txt = "전선에서 급보가 왔다. 강변 마을 두 곳이 동시에 습격당하고 있다. 화산의 제자들이 닿을 수 있는 곳은 한 곳뿐이다.\n\n가까운 마을로 달려간다."
			return _ev("st_w1", "강변의 불길", txt + "\n\n" + "(이야기 전투 · 혈사련 정예)", _fighter_choices(true) + ["싸울 수 없다"], {"epow": 140})
		2:
			if _gap("main3") < 5:
				return {}
			var txt = "깊은 밤, 산문 쪽에서 비명이 들렸다. 혈사련이 화산을 직접 노렸다. 전선에 제자를 보낸 틈을 탄 것이다.\n\n"
			var ep = 160
			var nb: String = m.get("namgung", "")
			if nb == "returned":
				txt += "그때 산길 아래에서 횃불이 줄지어 올라왔다. 남궁세가의 무사들이다. 맨 앞에 선 이는 %s.\n「화산에서 배운 것을 잊지 않겠다고 했지요.」\n(원군이 와서 적이 약해졌다)\n\n" % m.get("namgung_name", "남궁세가의 공자")
				ep -= 30
			elif nb == "kept":
				txt += "남궁세가에 원군을 청했지만 답이 없었다. 「자식을 돌려주지 않은 문파를 도울 이유가 없다.」 예전의 선택이 이렇게 돌아왔다.\n(원군 없이 싸운다)\n\n"
				ep += 20
			if m.get("double_agent", false):
				txt += "이중첩자로 쓰던 제자가 습격 시각을 미리 빼냈다. 함정을 파 두었다.\n(적이 약해졌다)\n\n"
				ep -= 20
			return _ev("st_w2", "산문의 밤", txt + "누구를 앞세우겠는가?", _fighter_choices(true) + ["산문을 버리고 물러난다"], {"epow": ep})
		3:
			if _gap("main3") < 5:
				return {}
			var txt = "혈사련의 본진이 드러났다. 무너진 고성 꼭대기에 혈마 사도현이 앉아 있다. 그의 손목에도 핏빛 뱀 문신이 감겨 있다.\n\n「화산의 아이들인가. 너희 사부도 그렇게 올라왔다가 내려가지 못했지.」"
			var av = find(m.get("avenger", -1))
			if not av.is_empty():
				txt += "\n\n%s이(가) 검을 고쳐 쥐었다. 운가장에 불을 지르라 명한 자가 바로 저자다. (%s이(가) 나서면 더 강해진다)" % [av.name, av.name]
			return _ev("st_w3", "혈마", txt, _fighter_choices(true) + ["아직 때가 아니다"], {"epow": 210})
		4:
			if _gap("main3") < 1:
				return {}
			var txt = "혈마가 쓰러지고 혈사련은 흩어졌다. 무림맹에서 논공행상이 열렸다.\n\n맹주가 일어섰다.\n「종남파가 혈사련과 내통했다는 밀서가 있소. 종남파의 전공은 거두고, 그 몫을 공을 세운 문파들이 나누겠소.」\n\n밀서는 어딘가 어설프다. 맹주는 화산을 바라본다. 화산이 고개를 끄덕이면 이 일은 그대로 끝난다."
			if m.get("spy", "") == "released":
				txt += "\n\n종남파 자리에, 예전에 화산이 풀어 준 그 사내가 앉아 있다. 그가 화산을 본다."
			return _ev("st_w4", "논공행상", txt, ["종남파를 감싼다 (진실을 말한다)", "맹주의 뜻에 따른다 (은자와 명성)"])
	return {}

# ---------------------------------------------------------------- 4부: 물려줄 것
func _main4_beat() -> Dictionary:
	if _step("main3") < 6:
		return {}
	var step = _step("main4")
	var m = _mem()
	match step:
		0:
			if _gap("main3") < 12:
				return {}
			return _ev("st_g0", "곽운산의 마지막 가르침", "곽운산이 앓아누웠다는 소식에 서둘러 달려갔다. 현경의 고수였던 그도 세월은 벨 수 없었다.\n\n그가 마른 손으로 문주의 손을 잡았다.\n「검으로 산을 가르는 날이 와도, 지는 해를 붙잡을 수는 없다. 나는 평생 그걸 몰랐다.」\n\n「자연경은… 세상을 쥐는 경지가 아니다. 놓는 경지다.」\n\n그날 밤, 그는 웃는 얼굴로 눈을 감았다.",
				["그의 검을 화산에 모신다"])
		1:
			if _gap("main4") < 6:
				return {}
			var ch = []
			if s.money >= 300:
				ch.append("곳간을 열어 쌀을 나눈다 (은자 300냥)")
			if int(s.fac["약방"]) >= 3:
				ch.append("약방에서 약을 지어 나눈다 (약방 3단계 이상)")
			ch.append("제자들을 보내 일손을 돕는다 (한 달 수련 손해)")
			ch.append("화산의 일이 아니다")
			return _ev("st_g1", "흉년과 역병", "가뭄 끝에 역병이 돌았다. 산 아래 마을마다 굶주린 사람들이 길가에 앉아 있다.\n\n무림맹은 전쟁이 끝났다며 손을 놓았다. 그 빈자리에 서역에서 온 마교가 곡식을 나눠 주며 신도를 모은다.\n\n제자 하나가 물었다.\n「문주님, 이건 어떤 검법으로 막습니까?」\n\n대답할 말이 없었다.", ch, {"buy": s.money >= 300, "herb": int(s.fac["약방"]) >= 3})
		2:
			if _gap("main4") < 5:
				return {}
			var txt = "검은 옷의 사내가 홀로 산문에 왔다. 마교 교주의 사자다.\n\n"
			if m.get("relief", false):
				txt += "「굶는 백성에게 쌀을 준 정파는 화산뿐이었소. 그래서 교주께서 화산을 고르셨소.」\n\n"
			else:
				txt += "「정파 중에 말이 통할 곳을 찾다 보니 여기까지 왔소.」\n\n"
			txt += "「무림맹은 마교를 칠 준비를 하고 있소. 또 전쟁이 나면 굶는 건 백성이오. 화산이 회담을 중재해 주시오.」"
			if m.get("zhongnan", "") == "betrayed":
				txt += "\n\n무림맹 안에서 화산의 말에 힘을 실어 줄 문파는 없다. 종남파는 아직 그날 일을 잊지 않았다."
			return _ev("st_g2", "마교의 사자", txt, ["회담을 중재하겠다", "마교와 손잡을 수 없다 (사자를 돌려보낸다)"])
		3:
			if _gap("main4") < 5:
				return {}
			var cands = []
			for d in s.disciples:
				if not d.master and int(d.realm) >= 3:
					cands.append(d)
			if cands.is_empty():
				return {}
			var mm = master()
			var ch = []
			for d in cands:
				ch.append("%s (%s, 무력 %d)" % [d.name, D.REALMS[int(d.realm)], power(d)])
			return _ev("st_g3", "물려줄 것", "%s의 머리에도 흰 것이 섞이기 시작했다. 곽운산의 말이 자꾸 떠오른다.\n\n언젠가 이 산문을 누군가에게 넘겨야 한다. 누구에게 화산을 맡기겠는가?\n\n(소문주로 지명한 제자는 문주의 지도를 받아 더 빠르게 자란다)" % mm.name, ch, {"ids": cands.map(func(d): return int(d.id))})
		4:
			if _gap("main4") < 6:
				return {}
			if m.get("mediator", false):
				var txt = "회담의 날. 무림맹 장로들과 마교 교주가 화산의 대전에 마주 앉았다.\n\n차를 따르던 순간, 무림맹 쪽 시종의 소매에서 비수가 번뜩였다. 맹주가 보낸 자객이다. 회담을 깨고 전쟁의 명분을 만들려는 것이다.\n\n같은 정파를 베어야 한다."
				return _ev("st_g4", "회담의 날", txt + "\n\n" + "누가 막겠는가?", _fighter_choices(true) + ["막지 않는다"], {"epow": 240, "mode": "truce"})
			var txt2 = "사자를 돌려보낸 지 석 달, 무림맹이 마교 토벌을 선언했다. 화산도 깃발을 들었다.\n\n서역 어귀에서 마교 호법이 길을 막았다."
			return _ev("st_g4", "서역 어귀", txt2 + "\n\n" + "누가 나서겠는가?", _fighter_choices(true) + ["물러난다"], {"epow": 260, "mode": "war"})
	return {}

# ---------------------------------------------------------------- 결말: 자연경
func _finale_beat() -> Dictionary:
	if _step("finale") > 0:
		return {}
	# 결말은 5부가 끝난 뒤 (그릇이 생겨 천골지체 제자가 일찍 자연경에 오르면 4부 도중에 끝나 버리던 것 막음)
	if _step("main5") < 6:
		return {}
	var who = {}
	for d in s.disciples:
		if int(d.realm) >= 7:
			who = d
			break
	if who.is_empty():
		return {}
	var m = _mem()
	var txt = "%s이(가) 자연경에 올랐다.\n\n바람이 불면 바람이 되고, 물이 흐르면 물이 되었다. 손끝 하나로 산을 가를 수 있었다. 이제 강호에 그를 이길 자는 없다.\n\n그날 저녁, %s은(는) 홀로 화산 꼭대기에 올라 지나온 날들을 떠올렸다.\n" % [who.name, who.name]
	var lines = []
	if m.get("old_master", false):
		lines.append("· 비 오는 밤 재워 준 노인은 화산을 다시 일으킨 스승이 되었다. 하지만 그의 마지막 숨은 붙잡지 못했다.")
	else:
		lines.append("· 곽운산은 화산에 검을 남기고 떠났다. 어떤 무공도 그의 세월을 되돌리지 못했다.")
	if m.get("village_lost", false):
		lines.append("· 강변 마을은 끝내 지키지 못했다.")
	else:
		lines.append("· 강변 마을 하나를 지킨 날, 강 건너 마을은 불탔다. 한 자루 검이 닿는 곳은 언제나 한 곳뿐이었다.")
	if m.get("retired_name", "") != "":
		lines.append("· %s은(는) 전쟁에서 다리를 잃고, 산 아래에서 아이들에게 글을 가르친다." % m.retired_name)
	if m.get("zhongnan", "") == "defended":
		lines.append("· 종남파를 감싼 대가로 맹주의 눈 밖에 났지만, 그날 진실을 말한 것을 후회하지 않는다.")
	elif m.get("zhongnan", "") == "betrayed":
		lines.append("· 종남파에 씌운 누명은 끝내 벗겨지지 않았다. 받은 은자는 오래전에 다 썼다.")
	if m.get("relief", false):
		lines.append("· 흉년에 연 곳간 덕에 산 아래 아이들이 살아남았다. 검으로 지킨 것보다 쌀로 지킨 목숨이 더 많았다.")
	elif m.get("relief_hands", false):
		lines.append("· 흉년에 제자들은 검 대신 괭이를 들었다. 검보다 무거웠지만, 몇 집은 그 덕에 겨울을 넘겼다.")
	else:
		lines.append("· 흉년의 겨울, 산 아래 마을은 절반이 비었다. 그때 화산의 검은 아무것도 벨 수 없었다.")
	if m.get("truce", false):
		lines.append("· 마교와의 휴전은 지금까지 이어지고 있다. 칼을 뽑지 않아서 지킨 평화였다.")
	elif m.get("mediator", false):
		lines.append("· 회담은 깨졌고, 서역에서는 아직도 싸움이 이어진다.")
	else:
		lines.append("· 마교를 서역 너머로 몰아냈지만, 그 땅의 백성은 다음 해에도 굶었다.")
	lines.append_array(_part5_lines())
	txt += "\n".join(lines)
	txt += "\n\n무공이 하늘에 닿아도, 바꿀 수 있는 것은 생각보다 많지 않았다.\n그래도 지킨 것이 있었다.\n\n%s은(는) 산을 내려왔다. 연무장에서 어린 제자들이 검을 휘두르고 있었다." % who.name
	var heir = find(m.get("heir", -1))
	if not heir.is_empty() and int(heir.id) != int(who.id):
		txt += "\n그 앞에서 소문주 %s이(가) 자세를 고쳐 주고 있었다." % heir.name
	elif not heir.is_empty():
		txt += "\n소문주인 그는 그 사이로 걸어 들어가, 가장 어린 아이의 손목을 고쳐 잡아 주었다."
	var en = ending_id()
	var info: Dictionary = ENDINGS[en]
	txt += "\n\n" + info.epilogue
	unlock_ending(en)
	txt += "\n\n— 엔딩 · %s —\n(엔딩 %d/%d 발견 · 이후에도 문파를 계속 키울 수 있습니다)" % [info.name, found_endings().size(), ENDING_ORDER.size()]
	m["ending"] = en
	return _ev("st_end", "엔딩 · %s" % info.name, txt, ["산을 내려간다"])

# ================================================================ 엔딩
const ENDING_ORDER := ["plum", "letgo", "leader", "ashes", "shadow", "gate"]
const ENDINGS := {
	"plum": {"name": "매화는 다시 핀다", "hint": "모든 손을 놓지 않고, 맹주의 자리까지 놓는다",
		"epilogue": "봄이 오자 화산의 매화가 일제히 피었다. 종남파의 제자들이 꽃구경을 왔고, 산 아래 마을 아이들이 연무장을 기웃거렸고, 서역에서 온 상인이 마교 교주의 안부를 전했다.\n\n화산은 천하를 쥐지 않았다. 다만 화산 곁에 선 사람들이, 다시 화산 곁에 서 있었다."},
	"letgo": {"name": "놓는 경지", "hint": "진실을 밝히고, 맹주의 자리를 사양한다",
		"epilogue": "맹주의 자리를 사양한 날, 비로소 곽운산의 말을 알았다. 쥐려 했던 것을 놓자, 손에 남은 것이 보였다.\n\n화산은 다시 구파일방의 한 자리로 돌아갔다. 그 이상도, 그 이하도 아니었다."},
	"leader": {"name": "천하의 맹주", "hint": "맹주의 자리를 받아들인다",
		"epilogue": "무림맹의 깃발에 매화가 그려졌다. 천하가 화산을 우러렀다.\n\n맹주의 책상에는 날마다 서신이 쌓였다. 어느 밤, 서신 하나에 봉인을 찍으려다 손이 멈췄다. 종리혁도 처음엔 이렇게 시작했을 것이다."},
	"ashes": {"name": "재 속의 평화", "hint": "뱀의 봉인이 찍힌 서신을 태운다",
		"epilogue": "화산은 평화로웠다. 맹의 회의에서 화산의 자리는 늘 상석이었다.\n\n다만 사당에 향을 올릴 때마다, 사부의 위패를 오래 바라볼 수 없었다."},
	"shadow": {"name": "맹주의 그림자", "hint": "종남파에 누명을 씌우고, 서신까지 태운다",
		"epilogue": "화산은 안전했고, 부유했고, 강했다. 언젠가부터 사람들은 화산을 볼 때 예전에 맹주를 보던 눈으로 보았다.\n\n뱀은 머리를 잃지 않았다. 머리가 바뀌었을 뿐이다."},
	"gate": {"name": "꺾이지 않은 산문", "hint": "맹주와 검으로 겨뤄 진다",
		"epilogue": "맹주는 지금도 맹을 쥐고 있다. 화산은 이기지 못했다.\n\n그래도 산문은 아직 서 있고, 그 앞을 쓰는 어린 제자가 있다. 언젠가 그 아이가 다시 화산 꼭대기에 오를 것이다."},
}

func ending_id() -> String:
	var m = _mem()
	var end: String = m.get("p5_end", "")
	var fin: String = m.get("p5_final", "")
	if end == "duel_lost":
		return "gate"
	if end == "buried":
		return "shadow" if m.get("zhongnan", "") == "betrayed" else "ashes"
	if fin == "leader":
		return "leader"
	var kind = (m.get("relief", false) or m.get("relief_hands", false)) and m.get("zhongnan", "") == "defended" and m.get("tiger", "") == "atone" and (m.get("truce", false) or m.get("mediator", false))
	if kind:
		return "plum"
	return "letgo"

const ENDINGS_PATH := "user://endings.json"

func found_endings() -> Array:
	var have := []
	if FileAccess.file_exists(ENDINGS_PATH):
		var f = FileAccess.open(ENDINGS_PATH, FileAccess.READ)
		var data = JSON.parse_string(f.get_as_text())
		if data is Array:
			have = data
	var t := ls_get(LS_ENDINGS)
	if t != "":
		var b = JSON.parse_string(t)
		if b is Array:
			for e in b:
				if not have.has(e):
					have.append(e)
	return have

func unlock_ending(id: String) -> void:
	var have = found_endings()
	if not have.has(id):
		have.append(id)
	var txt := JSON.stringify(have)
	var f = FileAccess.open(ENDINGS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(txt)
		f.close()
	ls_set(LS_ENDINGS, txt)

func _story_resolve2(ev: Dictionary, idx: int, out: Dictionary) -> void:
	var ctx: Dictionary = ev.get("ctx", {})
	var m = _mem()
	match ev.id:
		"st_w0":
			m["war"] = [2, 1, 0][idx]
			s.rep += [15, 5, -10][idx]
			_set_step("main3", 1)
			out.text = ["화산의 제자들이 깃발을 들고 산을 내려갔다. 산문이 휑하다. (명성 +15)", "꼭 필요한 만큼의 제자를 보냈다. (명성 +5)", "화산은 산문을 닫았다. 무림맹에서 화산을 겁쟁이라 부르는 소리가 들린다. (명성 -10)"][idx]
			s.log.append("%d년 %d월 · 3부 「정사대전」이 시작되었다." % [s.year, s.month])
		"st_w1", "st_w2", "st_w3":
			var fs = _fighters(true)
			if idx >= fs.size():
				if ev.id == "st_w1":
					m["village_lost"] = true
					_set_step("main3", 2)
					out.text = "싸울 수 있는 제자가 없었다. 마을이 불타는 연기를 멀리서 지켜볼 수밖에 없었다."
				elif ev.id == "st_w2":
					_set_step("main3", 3)
					_raid_damage(out)
				else:
					_set_step("main3", 3)
					out.text = "혈마의 기세가 너무 강하다. 물러나 때를 기다린다."
				return
			var f = fs[idx]
			var names = {"st_w1": ["혈사련", "혈사련 정예", "강변의 불길"], "st_w2": ["혈사련", "혈사련 습격대장", "산문의 밤"], "st_w3": ["혈마", "혈사련 련주 혈마 사도현", "혈마"]}[ev.id]
			var b = _duel(f, names[0], int(ctx.epow), ev.id, names[1], names[2])
			if ev.id == "st_w3" and int(f.id) == int(m.get("avenger", -1)):
				b.pow = int(b.pow * 1.2)
				b.name = "%s (복수의 검)" % f.name
			out.popups.append(b)
		"st_w4":
			if idx == 0:
				m["zhongnan"] = "defended"
				s.rep = maxi(0, s.rep - 5)
				out.text = "「그 밀서는 가짜입니다. 종남파는 우리 옆에서 피를 흘렸습니다.」\n\n장내가 술렁였다. 맹주의 얼굴이 굳었다. 종남파 장문인이 화산 쪽을 향해 깊이 고개를 숙였다. (명성 -5)"
				if m.get("spy", "") == "released":
					out.text += "\n\n회의가 끝난 뒤, 그 사내가 찾아왔다. 「두 번이나 빚을 졌소.」"
			else:
				m["zhongnan"] = "betrayed"
				s.rep += 10
				s.money += 150
				out.text = "화산은 고개를 끄덕였다. 종남파의 전공은 거둬졌고, 화산의 몫이 늘었다. (명성 +10, 은자 +150)\n\n종남파 제자들이 화산 쪽을 노려보며 자리를 떴다."
			if int(m.get("war", 1)) == 2:
				var w = _weakest_disciple()
				if not w.is_empty():
					m["retired_name"] = w.name
					s.disciples.erase(w)
					out.text += "\n\n전쟁이 끝나고 돌아오지 못한 것도 있었다. 전선에 가장 오래 있던 %s은(는) 다리를 잃었다.\n「검은 못 잡아도, 아이들 글은 가르칠 수 있습니다.」\n그는 산 아래 마을에 남았다. (제자 이탈)" % w.name
			_set_step("main3", 6)
			s.log.append("%d년 %d월 · 3부 「정사대전」 완결." % [s.year, s.month])
		"st_g0":
			m["gwak_words"] = true
			s.elixir += 2
			_set_step("main4", 1)
			out.text = "곽운산의 검을 사당에 모셨다. 그가 남긴 환약 두 알과 마지막 말이 화산에 남았다. (영약 +2)\n\n「놓는 경지」… 아직은 그 뜻을 다 알 수 없다. (현경에서 자연경으로 가는 벽이 열렸다)\n\n4부 「물려줄 것」이 시작되었다."
			s.log.append("%d년 %d월 · 곽운산이 세상을 떠났다. 4부 「물려줄 것」 시작." % [s.year, s.month])
		"st_g1":
			var opts = []
			if ctx.get("buy", false):
				opts.append("buy")
			if ctx.get("herb", false):
				opts.append("herb")
			opts.append("hands")
			opts.append("none")
			match opts[idx]:
				"hands":
					m["relief_hands"] = true
					s.rep += 5
					for d in s.disciples:
						if not d.master:
							d.fatigue = minf(100.0, float(d.fatigue) + 50.0)
					out.text = "제자들이 검 대신 괭이와 물동이를 들었다. 우물을 파고 죽을 날랐다. 모두를 살리지는 못했지만, 몇 집은 겨울을 넘겼다. (명성 +5, 제자들 피로 +50)"
				"buy":
					s.money -= 300
					m["relief"] = true
					s.rep += 15
					out.text = "곳간 문을 열었다. 제자들이 밤새 죽을 쑤었다. 한 철을 버틸 만큼은 되었다. (명성 +15)\n\n검으로는 할 수 없던 일이었다."
				"herb":
					m["relief"] = true
					s.rep += 10
					out.text = "약방의 불이 석 달 동안 꺼지지 않았다. 역병은 산 아래에서 멈췄다. (명성 +10)"
				"none":
					s.rep = maxi(0, s.rep - 5)
					out.text = "화산은 문을 닫고 수련을 이어 갔다. 마교의 천막 앞에 줄 선 사람들이 날마다 늘었다. (명성 -5)"
			_set_step("main4", 2)
		"st_g2":
			m["mediator"] = idx == 0
			_set_step("main4", 3)
			out.text = "「화산이 자리를 마련하겠소.」 사자가 깊이 고개를 숙였다. 무림맹 쪽에서 불편한 기색이 전해져 온다." if idx == 0 else "사자는 말없이 돌아갔다. 산 아래에서 다시 전쟁 이야기가 들리기 시작했다."
		"st_g3":
			var ids: Array = ctx.ids
			var h = find(ids[idx])
			m["heir"] = int(h.id)
			h["heir"] = true
			h.prog = minf(100.0, float(h.prog) + 20.0)
			_set_step("main4", 4)
			out.text = "%s을(를) 소문주로 세웠다. 제자들이 그에게 고개를 숙였다. %s의 어깨가 무거워 보인다. (수련도 +20)" % [h.name, h.name]
			s.log.append("%d년 %d월 · %s을(를) 소문주로 지명했다." % [s.year, s.month, h.name])
		"st_g4":
			var fs = _fighters(true)
			if idx >= fs.size():
				if ctx.mode == "truce":
					out.text = "비수가 교주의 어깨를 스쳤다. 회담은 깨졌고, 교주는 피 묻은 소매로 화산을 한 번 돌아보고 떠났다.\n\n전쟁은 피할 수 없게 되었다."
				else:
					out.text = "무림맹은 화산 없이 서역으로 진격했다."
				_finish_part4(out)
				return
			var f = fs[idx]
			if ctx.mode == "truce":
				out.popups.append(_duel(f, "무림맹", int(ctx.epow), "st_g4t", "무림맹 자객", "회담의 날"))
			else:
				out.popups.append(_duel(f, "마교", int(ctx.epow), "st_g4w", "마교 호법", "서역 어귀"))
		"st_end":
			_set_step("finale", 1)
			s.rep += 100
			s.log.append("%d년 %d월 · 자연경. 강호문주 1막 끝." % [s.year, s.month])

func _raid_damage(out: Dictionary) -> void:
	var lv = int(s.fac["연무장"])
	if lv > 0:
		s.fac["연무장"] = lv - 1
	s.money = maxi(0, s.money - 100)
	out.text = "산문이 뚫렸다. 연무장이 불타고 곳간이 털렸다. (연무장 1단계 하락, 은자 -100)\n\n잿더미 위에서 제자들이 말없이 기왓장을 주웠다."

func _finish_part4(out: Dictionary) -> void:
	_set_step("main4", 6)
	s.log.append("%d년 %d월 · 4부 「물려줄 것」 완결." % [s.year, s.month])
	out.text += "\n\n4부 「물려줄 것」 완결.\n\n남은 것은 하나. 곽운산이 말한 「놓는 경지」, 자연경이다."

func _story_battle2(b: Dictionary, won: bool) -> Dictionary:
	var out = {"text": "", "popups": []}
	var d = find(b.id)
	var m = _mem()
	match b.tag:
		"st_w1":
			if won:
				s.rep += 10
				out.text = "혈사련 정예가 물러났다. 마을 사람들이 화산의 제자들을 붙잡고 울었다. (명성 +10)"
				if int(m.get("war", 1)) > 0:
					out.text += "\n\n그날 저녁, 강 건너에서 검은 연기가 올랐다. 다른 마을은 지키지 못했다. 한 자루 검이 닿는 곳은 한 곳뿐이었다."
			else:
				m["village_lost"] = true
				d.injury = 2
				out.text = "%s이(가) 쓰러졌다. 마을은 불탔다. (부상 2개월)" % d.name
			_set_step("main3", 2)
		"st_w2":
			if won:
				s.rep += 15
				out.text = "새벽이 오기 전에 습격대를 몰아냈다. 산문은 지켰다. (명성 +15)"
			else:
				d.injury = 2
				_raid_damage(out)
				out.text = "%s이(가) 쓰러졌다. (부상 2개월)\n\n" % d.name + out.text
			_set_step("main3", 3)
		"st_w3":
			if won:
				s.rep += 30
				out.text = "혈마 사도현이 무릎을 꿇었다. 그가 피 묻은 입으로 웃었다.\n「정파가 이긴 게 아니다… 굶주린 자들은 또 다른 련주를 만들 거다.」\n\n혈사련이 무너졌다. (명성 +30)"
				out.text += "\n\n숨이 끊어지기 전, 혈마가 한 번 더 웃었다.\n「내가 뱀의 머리인 줄 알았나… 뱀에게도 머리는 따로 있다.」\n\n그의 품에서 반으로 쪼개진 인장이 나왔다. 핏빛 뱀의 꼬리 반쪽만 새겨져 있다. 나머지 반쪽은 누가 가지고 있는가."
				_mem()["half_seal"] = true
				s.log.append("%d년 %d월 · 혈마의 품에서 반쪽짜리 뱀 인장이 나왔다." % [s.year, s.month])
				var av = find(m.get("avenger", -1))
				if not av.is_empty() and int(av.id) == int(b.id):
					out.text += "\n\n%s은(는) 검을 내렸다. 원수를 갚았지만, 불탄 운가장이 돌아오지는 않았다." % av.name
				_set_step("main3", 4)
			else:
				d.injury = 3
				out.text = "혈마의 마공에 밀려났다. (부상 3개월)\n\n더 강해져서 다시 와야 한다."
				_set_step("main3", 3)
		"st_g4t":
			if won:
				m["truce"] = true
				s.rep += 20
				out.text = "%s의 검이 비수를 쳐냈다. 자객이 쓰러지자 장내가 얼어붙었다.\n\n교주가 천천히 일어났다. 「화산의 검은 사람을 지키는 데 쓰는군.」\n\n그날 휴전이 맺어졌다. 무림맹 맹주는 다시는 화산을 회의에 부르지 않았다. (명성 +20)" % d.name
			else:
				d.injury = 2
				out.text = "자객의 비수가 교주의 어깨를 스쳤다. 회담은 깨졌다. (부상 2개월)\n\n전쟁을 막지 못했다."
			_finish_part4(out)
		"st_g4w":
			if won:
				s.rep += 20
				out.text = "마교 호법이 물러났다. 무림맹은 서역 어귀를 차지했다. (명성 +20)\n\n돌아오는 길, 불탄 천막 사이에서 마교가 나눠 주던 빈 쌀자루를 보았다."
			else:
				d.injury = 2
				out.text = "마교 호법의 벽을 넘지 못했다. 무림맹은 큰 피해를 입고 물러났다. (부상 2개월)"
			_finish_part4(out)
	save()
	return out

func story_lines2() -> Array:
	var out = []
	var s3 = _step("main3")
	var s4 = _step("main4")
	if _step("main2") >= 5:
		if s3 < 6:
			var hint = ["무림맹의 소집을 기다린다", "강변 마을", "산문의 밤", "혈마와의 결전", "논공행상"][mini(s3, 4)]
			out.append("3부 · 정사대전: 다음: %s" % hint)
		else:
			out.append("3부 · 정사대전: 완결")
	if s3 >= 6:
		if s4 < 6:
			var hint2 = ["곽운산의 소식", "흉년과 역병", "마교의 사자", "후계자 지명 (절정 이상 제자 필요)", "회담의 날"][mini(s4, 4)]
			out.append("4부 · 물려줄 것: 다음: %s" % hint2)
		else:
			out.append("4부 · 물려줄 것: 완결")
	for l in story_lines3():
		if not l.begins_with("외전"):
			out.append(l)
	if _step("finale") > 0:
		out.append("결말 · 자연경: 1막 끝")
	elif _step("main5") >= 6:
		out.append("남은 것: 자연경")
	elif _mem().get("gwak_words", false):
		out.append("자연경의 벽이 열렸다 (현경에서 돌파 가능)")
	return out

# ================================================================ 외전 · 흑호채
# 산적 토벌이 쌓이면 흑호채가 보복해 온다. 두목의 품에서 나온 뱀 봉인 서신은 2부·5부의 복선이 된다.
func _tiger_beat() -> Dictionary:
	var step = _step("tiger")
	match step:
		0:
			if int(s.flags.get("bandit_won", 0)) < 2 and t() < 10:
				return {}
			if t() < 4:
				return {}
			var txt = "새벽에 산 아래 마을에서 연기가 올랐다. 흑호채가 마을 곳간에 불을 지르고 이장을 매질했다.\n\n「화산 놈들 편을 든 값이다!」\n\n외팔의 부두목 곽표가 졸개들을 이끌고 마을 어귀에 진을 쳤다. 화산에 쌀을 대 주던 마을이다."
			var st = _story()
			if not st.has("tiger_pow"):
				st["tiger_pow"] = mini(90, int(24 + t() * 1.7))
			return _ev("st_t0", "흑호채의 보복", txt + "\n\n누구를 보내겠는가?", _fighter_choices() + ["지금은 나설 수 없다"], {"epow": int(st.tiger_pow)})
		1:
			if _gap("tiger") < 3:
				return {}
			var txt = ""
			if _mem().get("tiger_refused", false):
				txt = "화산이 나서지 않자 흑호채는 더 대담해졌다. 이번에는 산문 앞까지 올라와 통행세를 내라고 소리친다.\n\n그 뒤에 호랑이 가죽을 걸친 거한이 서 있다. 흑호채 두목, 흑호 마천웅이다."
			else:
				txt = "곽표가 쓰러진 뒤, 이장이 흑호채 소굴로 가는 길을 알려 왔다.\n\n산채 꼭대기에 호랑이 가죽을 걸친 거한이 앉아 있다. 흑호채 두목, 흑호 마천웅이다.\n「화산이 아직 살아 있었나. 덕분에 장사를 망쳤다.」"
			return _ev("st_t1", "흑호채 소굴", txt + "\n\n누구를 보내겠는가?", _fighter_choices() + ["아직 때가 아니다"], {"epow": int(int(_story().get("tiger_pow", 40)) * 1.3)})
	return {}

func _tiger_fate_event() -> Dictionary:
	var txt = "마천웅이 무릎을 꿇었다.\n「흉년에 굶어 죽게 생긴 놈들 데리고 산에 올랐을 뿐이오. 처음부터 산적이었던 놈은 없소.」\n\n그의 품에서 서신 한 통이 나왔다. 봉인에 핏빛 뱀이 찍혀 있다.\n「화산 아래 마을을 계속 흔들어라. 은자는 약속대로 보낸다.」\n\n누군가 돈을 주고 화산을 흔들고 있었다.\n\n마천웅을 어떻게 하겠는가?"
	return _ev("st_t2", "흑호의 처분", txt, ["관아에 넘긴다 (현상금 은자 60냥)", "졸개들과 함께 산을 떠나게 한다", "마을 일을 하며 죗값을 치르게 한다"])

func _story_resolve3(ev: Dictionary, idx: int, out: Dictionary) -> void:
	var ctx: Dictionary = ev.get("ctx", {})
	var m = _mem()
	match ev.id:
		"st_t0", "st_t1":
			var fs = _fighters()
			if idx >= fs.size():
				if ev.id == "st_t0":
					m["tiger_refused"] = true
					s.rep = maxi(0, s.rep - 3)
					_set_step("tiger", 1)
					out.text = "화산은 나서지 않았다. 마을 사람들이 타다 남은 곡식을 말없이 주웠다. (명성 -3)"
				else:
					_set_step("tiger", 1)
					out.text = "산적들의 웃음소리가 산문 너머까지 들려왔다. 다음에는 반드시."
				return
			var f = fs[idx]
			if ev.id == "st_t0":
				var b = _duel(f, "흑호채 부두목", int(ctx.epow), "st_t0", "흑호채 부두목 곽표", "흑호채의 보복")
				b.intro = "%s이(가) 불탄 곳간 앞에서 곽표와 마주 섰다." % f.name
				out.popups.append(b)
			else:
				var b2 = _duel(f, "흑호채 두목", int(ctx.epow), "st_t1", "흑호 마천웅", "흑호채 소굴")
				b2.intro = "%s이(가) 산채 마당에 들어섰다. 마천웅이 호랑이 가죽을 벗어 던졌다." % f.name
				out.popups.append(b2)
		"st_t2":
			m["tiger_letter"] = true
			match idx:
				0:
					m["tiger"] = "handed"
					s.money += 60
					s.rep += 5
					out.text = "마천웅은 관아로 끌려갔다. 현상금이 들어왔다. (은자 +60, 명성 +5)\n\n갈 곳 잃은 졸개 몇이 다시 산으로 들어갔다는 소문이 돌았다."
				1:
					m["tiger"] = "freed"
					s.rep += 2
					out.text = "「다시 이 산에서 보이면 그땐 살려 두지 않는다.」\n마천웅은 오래 화산을 바라보다가, 졸개들을 이끌고 산을 넘어갔다. (명성 +2)"
				2:
					m["tiger"] = "atone"
					s.rep += 4
					out.text = "마천웅과 졸개들이 불탄 곳간을 다시 세웠다. 이장은 처음엔 질색했지만, 가을이 되자 그들에게 밥을 내주었다. (명성 +4)\n\n「도끼로 나무를 베는 게 사람을 베는 것보다 낫군.」"
			out.text += "\n\n뱀 봉인이 찍힌 서신은 장경각 깊은 곳에 넣어 두었다."
			_set_step("tiger", 3)
			s.log.append("%d년 %d월 · 흑호채를 무너뜨렸다. 두목의 품에서 뱀 봉인 서신이 나왔다." % [s.year, s.month])
		"st_p0":
			m["p5_answer"] = idx == 0
			if idx == 0:
				s.rep += 5
				out.text = "「화산은 누구와도 내통하지 않았다. 화산의 검이 무엇을 베었는지는 강호가 안다.」\n\n반박문이 장강을 따라 퍼졌다. 맹주의 얼굴이 굳었다는 소문이 들려온다. (명성 +5)"
			else:
				s.rep = maxi(0, s.rep - 5)
				out.text = "화산은 아무 말도 하지 않았다. 제자들은 분한 얼굴로 검을 닦았다. (명성 -5)"
			_set_step("main5", 1)
			s.log.append("%d년 %d월 · 무림맹에서 제명되었다. 5부 「맹 밖의 화산」 시작." % [s.year, s.month])
		"st_p1":
			var helpers: Array = ctx.helpers
			if helpers.is_empty():
				if idx == 0:
					s.money = maxi(0, s.money - 100)
					out.text = "곳간 바닥이 드러났다. 그래도 겨울은 넘겼다. (은자 -100)"
				else:
					for d in s.disciples:
						if not d.master:
							d.fatigue = minf(100.0, float(d.fatigue) + 40.0)
					out.text = "제자들이 이름을 숨기고 산 아래에서 짐을 졌다. 검을 잡던 손에 굳은살이 박혔다. (제자들 피로 +40)"
			elif idx == 0:
				m["p5_help"] = helpers
				s.money += 60 * helpers.size()
				out.text = "곳간이 다시 찼다. (은자 +%d)\n\n하지만 맹의 눈은 어디에나 있다." % (60 * helpers.size())
			else:
				m["p5_help"] = []
				s.money = maxi(0, s.money - 100)
				out.text = "「화산 때문에 당신들까지 다칠 수는 없소.」\n\n횃불이 하나둘 산을 내려갔다. 곳간은 비었지만, 화산 때문에 다칠 사람은 없을 것이다. (은자 -100)"
			_set_step("main5", 2)
		"st_p2":
			var d = find(ctx.id)
			if d.is_empty():
				_set_step("main5", 3)
				return
			if idx == 0:
				if randf() < 0.6:
					m["p5_loyal"] = d.name
					d.prog = minf(100.0, float(d.prog) + 20.0)
					d.mind = maxf(0.0, float(d.mind) - 20.0)
					s.rep += 5
					out.text = "사흘 뒤, %s이(가) 밀서를 태운 재를 들고 왔다.\n「화산에서 검을 배웠습니다. 화산에서 쓰겠습니다.」\n\n(수련도 +20, 심마 -20, 명성 +5)" % d.name
				else:
					m["p5_defector"] = d.name
					s.disciples.erase(d)
					out.text = "다음 날 새벽, %s의 방은 비어 있었다. 탁자 위에 화산의 매화 무복이 반듯하게 개어져 있었다.\n\n아무도 그 이야기를 꺼내지 않았다. (제자 이탈)" % d.name
			else:
				m["p5_held"] = d.name
				d.mind = minf(100.0, float(d.mind) + 35.0)
				out.text = "「화산에 네가 필요하다.」\n\n%s은(는) 오래 말이 없다가 고개를 끄덕였다. 하지만 그날 이후 그의 검에는 무언가가 걸려 있다. (심마 +35)" % d.name
			_set_step("main5", 3)
		"st_p3":
			var fs = _fighters(true)
			if idx >= fs.size():
				m["p5_gate"] = "opened"
				s.rep = maxi(0, s.rep - 15)
				s.money = maxi(0, s.money - 150)
				out.text = "산문을 열었다. 토벌대가 장경각과 곳간을 뒤져 쓸 만한 것을 실어 갔다. 아무도 죽지 않았다. (명성 -15, 은자 -150)\n\n토벌대가 떠난 뒤, 장경각 바닥에서 뱀 봉인이 찍힌 서신 한 장을 주웠다. 토벌대장이 흘리고 간 것이다."
				_set_step("main5", 4)
				return
			var f = fs[idx]
			var foe = "무림맹 토벌대장"
			if m.get("p5_defector", "") != "":
				foe = "%s (무림맹)" % m.p5_defector
			var b = _duel(f, "무림맹 토벌대", int(ctx.epow), "st_p3", foe, "산문의 깃발")
			out.popups.append(b)
		"st_p4":
			match idx:
				0:
					m["p5_end"] = "exposed"
					s.rep += 30
					out.text = "서신의 사본이 구파일방에 돌았다. 맹은 둘로 갈라졌다. 맹주를 따르는 쪽과 등을 돌린 쪽이 장강을 사이에 두고 칼을 겨눴다.\n\n석 달 뒤 맹주는 실각했다. 그 석 달 동안 정파끼리 흘린 피가 혈사련과의 전쟁 때보다 많았다. (명성 +30)"
					_set_step("main5", 5)
				1:
					var ch = _fighter_choices() + ["다시 생각한다"]
					out.popups.append(_ev("st_p4f", "맹주와의 단판", "맹주 종리혁에게 서신을 보냈다. 「검으로 결판을 냅시다. 지면 서신을 넘기겠소.」\n\n답장은 짧았다. 「화산 꼭대기에서 기다리겠다.」\n\n누가 가겠는가?", ch, {"epow": 330}))
				2:
					m["p5_end"] = "buried"
					s.money += 200
					out.text = "서신이 화로 속에서 오그라들었다.\n\n열흘 뒤, 화산의 제명을 거둔다는 격문이 붙었다. 은자 상자도 함께 왔다. (은자 +200)\n\n화산은 안전해졌다. 제자들은 기뻐했다. 문주만 그날 밤 잠들지 못했다."
					var av = find(m.get("avenger", -1))
					if not av.is_empty():
						av.mind = minf(100.0, float(av.mind) + 40.0)
						out.text += "\n\n%s은(는) 그날 이후 문주와 눈을 마주치지 않았다. (심마 +40)" % av.name
					_set_step("main5", 5)
		"st_p4f":
			var fs2 = _fighters()
			if idx >= fs2.size():
				out.text = "서신을 다시 품에 넣었다. 아직 결정할 수 없다."
				_set_step("main5", 4)
				return
			var f2 = fs2[idx]
			var b3 = _duel(f2, "무림맹주", int(ctx.epow), "st_p4d", "무림맹주 종리혁", "화산 꼭대기")
			b3.intro = "화산 꼭대기, 운해 위에서 %s과(와) 종리혁이 마주 섰다. 종리혁이 먼저 말했다. 「너희 사부도 여기서 나를 보았지.」" % f2.name
			out.popups.append(b3)
		"st_p5":
			var mm = master()
			match ev.ctx.get("kind", ""):
				"offer":
					if idx == 0:
						m["p5_final"] = "leader"
						s.rep += 50
						out.text = "%s이(가) 무림맹주가 되었다.\n\n첫 회의에서 알았다. 맹주의 말 한마디로 움직이는 것은 생각보다 적고, 맹주의 말 한마디로 다치는 사람은 생각보다 많았다. (명성 +50)" % mm.name
					else:
						m["p5_final"] = "declined"
						s.rep += 20
						out.text = "「맹은 한 사람이 쥐기엔 너무 무겁소.」\n\n화산은 맹으로 돌아가지 않았다. 대신 구파일방이 돌아가며 맹을 맡자는 약조가 만들어졌다. 오래갈 거라 믿는 이는 없었지만, 반대하는 이도 없었다. (명성 +20)"
				_:
					m["p5_final"] = "kept"
					out.text = "화산은 산문을 지켰다. 그것 말고는 할 수 있는 일이 없었고, 그것만은 할 수 있었다."
			var woke = []
			for d in s.disciples:
				if int(d.realm) == 6:
					d.enlightened = true
					d.prog = minf(100.0, float(d.prog) + 30.0)
					woke.append(d.name)
			if not woke.is_empty():
				if woke.size() == 1:
					out.text += "\n\n그날 밤, %s은(는) 곽운산의 말을 조금 알 것 같았다.\n「자연경은 세상을 쥐는 경지가 아니다. 놓는 경지다.」\n(깨달음, 수련도 +30, 자연경 돌파 확률 상승)" % woke[0]
				else:
					out.text += "\n\n그날 밤, 현경의 제자들은 곽운산의 말을 조금 알 것 같았다.\n「자연경은 세상을 쥐는 경지가 아니다. 놓는 경지다.」\n(현경 제자 모두 깨달음, 수련도 +30, 자연경 돌파 확률 상승)"
			_set_step("main5", 6)
			s.log.append("%d년 %d월 · 5부 「맹 밖의 화산」 완결." % [s.year, s.month])

func _story_battle3(b: Dictionary, won: bool) -> Dictionary:
	var out = {"text": "", "popups": []}
	var d = find(b.id)
	var m = _mem()
	match b.tag:
		"st_t0":
			if won:
				s.money += 20
				s.rep += 6
				_set_step("tiger", 1)
				out.text = "곽표가 남은 팔로 도끼를 놓쳤다. 졸개들이 그를 끌고 산으로 달아났다.\n\n이장이 타다 남은 쌀자루를 내밀었다. 「이것밖에 없습니다.」 (은자 +20, 명성 +6)"
			else:
				d.injury = 2
				_set_step("tiger", 0)
				out.text = "%s이(가) 곽표의 도끼에 쓰러졌다. 졸개들의 웃음소리가 마을에 울렸다. (부상 2개월)" % d.name
		"st_t1":
			if won:
				s.money += 50
				s.rep += 12
				out.text = "마천웅이 쓰러졌다. 산채의 졸개들이 하나둘 무기를 버렸다. (은자 +50, 명성 +12)"
				out.popups.append(_tiger_fate_event())
				_set_step("tiger", 2)
			else:
				d.injury = 2
				_set_step("tiger", 1)
				out.text = "마천웅의 포효에 밀려났다. %s이(가) 업혀 내려왔다. (부상 2개월)" % d.name
		"st_p3":
			if won:
				s.rep += 25
				m["p5_gate"] = "held"
				out.text = "토벌대가 물러났다. 맹의 깃발이 산길에 버려져 있었다. (명성 +25)"
				if m.get("p5_defector", "") != "":
					out.text += "\n\n%s이(가) 무릎을 꿇었다. 그가 검을 거꾸로 쥐어 내밀었다.\n「…화산의 검이 맹의 검보다 무거웠습니다.」\n\n그는 화산으로 돌아오지 않았다. 다만 떠나기 전, 토벌대장의 군막에서 가져온 서신 한 장을 두고 갔다." % m.p5_defector
				else:
					out.text += "\n\n버려진 군막에서 서신 한 장이 나왔다."
			else:
				d.injury = 3
				m["p5_gate"] = "fell"
				_raid_damage(out)
				out.text = "%s이(가) 쓰러졌다. (부상 3개월)\n\n" % d.name + out.text + "\n\n토벌대가 떠난 잿더미 속에서 서신 한 장을 주웠다."
			_set_step("main5", 4)
		"st_p4d":
			if won:
				m["p5_end"] = "duel_won"
				s.rep += 40
				out.text = "종리혁의 검이 부러졌다. 그는 한참 동안 부러진 검을 내려다보았다.\n「…강호를 쥐려 했다. 쥐는 만큼 새어 나가더군.」\n\n「네 사부도 이 자리에서 나를 막아섰다. 그때 나는 이겼고, 그래서 여기까지 왔다. 오늘은 졌으니… 여기까지겠지.」\n\n그날 맹주는 스스로 물러났다. 서신은 공개하지 않았다. 구파일방은 맹주가 왜 물러났는지 끝내 알지 못했다. (명성 +40)"
			else:
				m["p5_end"] = "duel_lost"
				d.injury = 3
				out.text = "종리혁의 검이 %s의 어깨를 꿰뚫었다.\n「검으로 증명하려 했나. 강호는 그렇게 돌아가지 않는다.」\n\n서신은 빼앗겼다. 맹주는 그대로 자리에 남았다. (부상 3개월)" % d.name
			_set_step("main5", 5)
	save()
	return out

# ---------------------------------------------------------------- 5부: 맹 밖의 화산
func _main5_beat() -> Dictionary:
	if _step("main4") < 6:
		return {}
	var step = _step("main5")
	var m = _mem()
	match step:
		0:
			if _gap("main4") < 8:
				return {}
			var why = ""
			if m.get("truce", false):
				why = "회담의 날 맹주의 자객을 벤 일을, 맹주는 잊지 않았다."
			elif m.get("zhongnan", "") == "defended":
				why = "논공행상에서 맹주에게 맞선 일을, 맹주는 잊지 않았다."
			elif m.get("mediator", false):
				why = "마교와의 회담을 주선했던 일을 맹주는 구실로 삼았다."
			else:
				why = "화산은 맹주의 말을 따랐다. 하지만 서역 원정이 수렁에 빠지자, 맹주에게는 책임을 떠넘길 곳이 필요했다."
				if m.get("zhongnan", "") == "betrayed":
					why += "\n\n그날 종남파에 씌운 누명이, 이번에는 화산의 차례였다."
			var txt = "무림맹의 격문이 천하에 붙었다.\n\n「화산파는 마교와 내통하였다. 오늘부로 화산을 무림맹에서 제명하니, 정파는 화산과 왕래하지 말라.」\n\n" + why + "\n\n산 아래 객잔에서 화산의 제자들을 보고 수군거리는 소리가 들린다."
			return _ev("st_p0", "맹주의 격문", txt, ["격문에 반박하는 글을 천하에 돌린다", "말없이 산문을 지킨다"])
		1:
			if _gap("main5") < 5:
				return {}
			var txt = "맹의 명에 산 아래 상인들이 하나둘 발길을 끊었다. 쌀과 약재가 올라오지 않는다. 곳간이 비어 간다.\n\n그러던 어느 밤, 산문 앞에 횃불이 모였다."
			var helpers = []
			var lines = []
			if m.get("relief", false) or m.get("relief_hands", false):
				helpers.append("village")
				lines.append("산 아래 마을 사람들이 쌀가마를 지고 올라왔다. 「흉년에 화산이 우리를 버리지 않았지요.」")
			match m.get("tiger", ""):
				"atone":
					helpers.append("tiger")
					lines.append("마천웅이 졸개들과 함께 산길로 짐을 날라 왔다. 「산적 길은 맹도 모르오.」")
				"freed":
					helpers.append("tiger")
					lines.append("산문 앞에 쌀 수레 하나가 놓여 있었다. 수레에 검은 호랑이가 그려져 있다.")
			if m.get("zhongnan", "") == "defended":
				helpers.append("zhongnan")
				lines.append("종남파 장문인이 뒷길로 약재를 보내왔다. 「그날 화산이 우리를 감쌌소.」")
			if m.get("namgung", "") == "returned":
				helpers.append("namgung")
				lines.append("남궁세가에서 은자 상자가 왔다. %s의 짧은 서신이 함께였다." % m.get("namgung_name", "남궁세가의 공자"))
			if m.get("truce", false):
				helpers.append("cult")
				lines.append("마교에서도 사람이 왔다. 「교주께서 그날의 빚을 갚겠다 하셨소.」 마교의 도움을 받으면 격문이 사실이 된다.")
			if helpers.is_empty():
				txt += "\n\n횃불은 맹이 보낸 감시꾼들이었다. 아무도 오지 않았다."
				return _ev("st_p1", "끊긴 길", txt, ["곳간을 털어 버틴다 (은자 -100)", "제자들을 산 아래로 보내 품을 판다 (제자들 피로)"], {"helpers": []})
			txt += "\n\n" + "\n".join(lines) + "\n\n도움을 받으면 그들도 맹의 표적이 된다."
			return _ev("st_p1", "끊긴 길", txt, ["도움을 받는다", "돌려보낸다 (그들이 다치지 않도록)"], {"helpers": helpers})
		2:
			if _gap("main5") < 5:
				return {}
			var best = {}
			for d in s.disciples:
				if d.master or int(d.id) == int(m.get("heir", -1)) or int(d.injury) > 0 or int(d.realm) >= 6:
					continue
				if best.is_empty() or power(d) > power(best):
					best = d
			if best.is_empty():
				_set_step("main5", 3)
				return {}
			var txt = "%s 앞으로 무림맹의 밀서가 왔다. 그는 그것을 문주에게 먼저 들고 왔다.\n\n「화산을 떠나 맹으로 오라. 장로의 자리와 맹의 서고를 내주겠다. 기울어 가는 문파에 젊음을 묻지 마라.」\n\n%s은(는) 밀서를 내밀고 고개를 숙였다. 「…어찌해야 할지 모르겠습니다.」" % [best.name, best.name]
			return _ev("st_p2", "맹의 밀서", txt, ["스스로 정하게 둔다", "남아 달라고 붙잡는다"], {"id": best.id})
		3:
			if _gap("main5") < 5:
				return {}
			var ep = 280
			var txt = "무림맹의 깃발이 화산 아래에 섰다. 「마교와 내통한 화산을 토벌한다.」\n\n"
			if m.get("p5_defector", "") != "":
				txt += "토벌대 맨 앞에, 화산의 무복을 벗은 %s이(가) 서 있었다. 그가 산문을 올려다보았다.\n「…산문을 여십시오, 문주님. 피를 보고 싶지 않습니다.」\n\n" % m.p5_defector
			else:
				txt += "토벌대장이 산문 앞에서 칼을 뽑았다.\n\n"
			var help: Array = m.get("p5_help", [])
			if not help.is_empty():
				txt += "맹은 화산을 도운 이들부터 손봤다. 그래도 그들은 다시 화산 편에 섰다.\n(원군이 와서 적이 약해졌다)\n\n"
				ep -= 30
			if m.get("p5_answer", false):
				txt += "반박문에 체면을 구긴 맹주가 정예를 보냈다.\n(적이 강해졌다)\n\n"
				ep += 25
			var held: String = m.get("p5_held", "")
			if held != "" and not find_by_name(held).is_empty():
				txt += "%s이(가) 말없이 검을 뽑아 산문 앞에 섰다.\n\n" % held
			return _ev("st_p3", "산문의 깃발", txt + "누구를 앞세우겠는가?", _fighter_choices(true) + ["산문을 열어 준다"], {"epow": ep})
		4:
			if _gap("main5") < 4:
				return {}
			var txt = "서신의 봉인에 핏빛 뱀이 찍혀 있었다. 발신인은 무림맹주 종리혁. 받는 이는 혈사련의 련주 혈마였다.\n\n「북쪽 마을을 태워라. 정파가 겁을 먹어야 맹 아래로 모인다.」"
			if m.get("tiger_letter", false):
				txt += "\n\n흑호채 두목의 품에서 나온 서신과 같은 봉인이다. 그때 산 아래 마을을 흔들라 돈을 댄 것도 같은 손이었다."
			if m.get("half_seal", false):
				txt += "\n\n혈마의 품에서 나온 반쪽 인장을 봉인에 대어 보았다. 뱀의 꼬리와 머리가 한 치 어긋남 없이 맞물렸다. 뱀의 머리는 맹주가 쥐고 있었다."
			txt += "\n\n혈마의 마지막 말이 떠올랐다. 「굶주린 자들은 또 다른 련주를 만들 거다.」 련주를 만든 것은 굶주림만이 아니었다."
			txt += "\n\n서신 묶음 맨 아래에 누렇게 바랜 한 장이 있었다. 화산이 무너지던 해의 날짜다.\n「화산 장문인이 눈치챘다. 화산낙일검과 함께 묻어라.」\n\n사부는 혈사련의 칼에 쓰러진 것이 아니었다. 그 칼을 쥐여 준 손이 따로 있었다. 사부가 비급을 세 조각으로 찢어 숨긴 것도, 혈사련이 아니라 그 손을 피하기 위해서였다.\n\n「청운아… 화산을… 부탁한다.」\n그 말에는 끝내 하지 못한 뒷말이 있었다."
			var av = find(m.get("avenger", -1))
			if not av.is_empty():
				txt += "\n\n%s이(가) 서신을 쥔 손을 떨었다. 운가장을 불태운 자객들의 뱀 문신이, 맹주의 봉인에 있었다." % av.name
			txt += "\n\n맹주는 혈사련을 키워 전쟁을 만들고, 그 전쟁으로 맹을 손에 쥐었다. 사부의 죽음도, 종남파의 누명도, 화산의 제명도 같은 손에서 나왔다."
			m["snake_truth"] = true
			s.log.append("%d년 %d월 · 핏빛 뱀의 머리는 무림맹주 종리혁이었다. 사부의 죽음도 그의 명이었다." % [s.year, s.month])
			return _ev("st_p4", "뱀의 봉인", txt, ["서신을 천하에 공개한다 (맹이 갈라진다)", "맹주를 찾아가 검으로 결판을 낸다", "서신을 태운다 (화산의 안전과 맞바꾼다)"])
		5:
			if _gap("main5") < 6:
				return {}
			var end: String = m.get("p5_end", "")
			if end == "exposed" or end == "duel_won":
				var txt = "구파일방의 장문인들이 화산에 모였다.\n\n「새 맹주가 필요하오. 화산이 맡아 주시오.」"
				if m.get("zhongnan", "") == "defended":
					txt += "\n\n가장 먼저 고개를 숙인 것은 종남파였다."
				return _ev("st_p5", "빈 자리", txt, ["맹주 자리를 받는다", "사양한다 (화산은 화산의 산문만 지킨다)"], {"kind": "offer"})
			var txt2 = "맹주는 그 뒤로도 맹을 쥐고 있었다. 화산은 다시 맹의 회의에 불렸지만, 문주는 가지 않았다."
			if end == "buried":
				var asker = find(m.get("heir", -1))
				if asker.is_empty():
					asker = _weakest_disciple()
				if not asker.is_empty():
					txt2 += "\n\n어느 날 %s이(가) 물었다.\n「그날 서신을 왜 태우셨습니까?」\n\n대답하지 못했다." % asker.name
			else:
				txt2 += "\n\n부러진 것은 검이 아니라 화산의 자존심이었다. 그래도 산문은 아직 서 있다."
			return _ev("st_p5", "남은 것", txt2, ["산문을 지킨다"], {"kind": "kept"})
	return {}

func find_by_name(n: String) -> Dictionary:
	for d in s.disciples:
		if d.name == n:
			return d
	return {}

func _part5_lines() -> Array:
	var m = _mem()
	var lines = []
	match m.get("tiger", ""):
		"atone":
			lines.append("· 산적이었던 마천웅은 지금 산 아래 마을의 둑을 쌓는다.")
		"handed":
			lines.append("· 관아에 넘긴 마천웅은 옥에서 죽었다고 들었다. 그 졸개들 중 몇은 다시 산으로 들어갔다.")
		"freed":
			lines.append("· 풀어 준 마천웅은 어디선가 살아 있다. 가끔 산문 앞에 검은 호랑이가 그려진 쌀 수레가 놓여 있다.")
	if m.get("p5_defector", "") != "":
		lines.append("· %s은(는) 맹으로 떠났다. 화산의 검으로 화산을 겨눈 그날을, 그도 잊지 못할 것이다." % m.p5_defector)
	elif m.get("p5_loyal", "") != "":
		lines.append("· %s은(는) 맹의 밀서를 태웠다. 그 재는 아직 화산에 남아 있다." % m.p5_loyal)
	elif m.get("p5_held", "") != "":
		lines.append("· 붙잡아 둔 %s의 마음은 끝내 다 풀리지 않았다." % m.p5_held)
	if m.get("snake_truth", false):
		lines.append("· 사부를 쓰러뜨린 칼 뒤에 누구의 손이 있었는지, 끝내 알아냈다.")
	match m.get("p5_end", ""):
		"exposed":
			lines.append("· 맹주의 진실을 세상에 알렸다. 진실은 맹을 갈랐고, 그 값은 정파의 피로 치렀다.")
		"duel_won":
			lines.append("· 맹주를 검으로 꺾었지만, 그가 왜 물러났는지 세상은 모른다.")
		"buried":
			lines.append("· 뱀의 봉인이 찍힌 서신을 태웠다. 화산은 안전했다. 그 재는 아직 마음 어딘가에 남아 있다.")
		"duel_lost":
			lines.append("· 맹주에게 졌다. 맹주는 지금도 맹을 쥐고 있다.")
	match m.get("p5_final", ""):
		"leader":
			lines.append("· 화산의 문주가 무림맹주가 되었다. 맹주의 자리에서도 바꿀 수 있는 것은 많지 않았다.")
		"declined":
			lines.append("· 맹주의 자리를 사양했다. 쥐지 않아서 지킬 수 있는 것도 있었다.")
	return lines

func story_lines3() -> Array:
	var out = []
	var tg = _step("tiger")
	if tg > 0 and tg < 3:
		out.append("외전 · 흑호채: 다음: %s" % ["", "흑호채 소굴", "흑호의 처분"][tg])
	elif tg >= 3:
		out.append("외전 · 흑호채: 완결")
	if _step("main4") >= 6:
		var s5 = _step("main5")
		if s5 < 6:
			var hint = ["맹의 움직임을 기다린다", "끊긴 길", "맹의 밀서", "산문의 깃발", "뱀의 봉인", "남은 것"][s5]
			out.append("5부 · 맹 밖의 화산: 다음: %s" % hint)
		else:
			out.append("5부 · 맹 밖의 화산: 완결")
	return out
