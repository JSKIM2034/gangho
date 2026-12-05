extends SceneTree
# 새 적들 상대 승률 (자동 선택 기준). 무력 비율별
func _init():
	seed(3)
	var g = load("res://scripts/game.gd").new()
	g.new_game()
	var d = g.s.disciples[1]
	var kits = {"초반": {"자운심법": 20.0, "화산검법": 30.0}, "중반": {"자운심법": 70.0, "화산검법": 90.0, "매영신법": 50.0, "낙매검": 50.0}}
	for kit in kits:
		d.arts = kits[kit]
		var cards = g.duel_cards(d)
		for foe in ["흑호채 졸개떼", "흑호채 도끼잡이", "흑호채 암기수", "흑호채 부두목", "흑호채 두목", "흑풍문", "무림맹 토벌대", "무림맹주"]:
			var row = "%s %s:" % [kit, foe]
			for ratio in [0.8, 1.0, 1.2, 1.5]:
				var win = 0
				for i in 300:
					var b = {"id": d.id, "pow": int(100 * ratio), "epow": 100, "sect": foe}
					var st = g.duel_start(b)
					while not g.duel_over(st):
						g.duel_play(st, g.duel_auto_pick(st, cards))
					if g.duel_won(st): win += 1
				row += "  x%.1f=%d%%" % [ratio, win * 100 / 300]
			print(row)
	quit()
