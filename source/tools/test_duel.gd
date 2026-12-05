extends SceneTree
# 초식 연계 전투 밸런스: 무력 비율별 승률
func _init():
	var g = load("res://scripts/game.gd").new()
	g.new_game()
	var d = g.master()
	for realm_case in [[2, {"자운심법": 80.0, "화산검법": 90.0, "매영신법": 60.0, "낙매검": 50.0}], [3, {"자운심법": 90.0, "화산검법": 100.0, "매영신법": 80.0, "낙매검": 80.0, "검심결": 60.0, "홍매신공": 40.0}]]:
		d.realm = realm_case[0]; d.arts = realm_case[1]
		for ratio in [0.7, 0.85, 1.0, 1.2, 1.5]:
			for sect in ["곤륜파", "무당파", "점창파", "청성파", "아미파"]:
				var wins = 0
				var rounds = 0
				for i in 200:
					var b = {"id": d.id, "pow": int(120 * ratio), "epow": 120, "sect": sect}
					var st = g.duel_start(b)
					var cards = g.duel_cards(d)
					while not g.duel_over(st):
						g.duel_play(st, g.duel_auto_pick(st, cards))
					if g.duel_won(st): wins += 1
					rounds += st.round
				printt("경지", realm_case[0], "비율", ratio, sect, "승률", wins / 2.0, "평균합", rounds / 200.0)
	quit()
