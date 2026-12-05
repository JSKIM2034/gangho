extends SceneTree
var main
func _init():
	var a := OS.get_cmdline_user_args()
	var w := int(a[0]); var h := int(a[1]); var lang := a[2]
	DisplayServer.window_set_size(Vector2i(w, h)); root.size = Vector2i(w, h)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 6: await process_frame
	main.g.delete_save()
	main.set_language(lang)
	seed(5)
	main._start_new(); for i in 8: await process_frame
	main.queue.clear(); main.close_modal()
	var g = main.g
	var d = g.master()
	d.arts = {"자운심법": 90.0, "화산검법": 100.0, "매영신법": 80.0, "낙매검": 90.0}
	var tagarg = a[3] if a.size() > 3 else "tour1"
	var b = g._duel(d, "흑호채 두목" if tagarg == "st_t1" else "무당파", int(g.power(d) * 0.9), tagarg, "흑호 마천웅" if tagarg == "st_t1" else "무당파 대표 청허", "")
	main._start_duel(b); for i in 15: await process_frame
	_shot("static", w, h, lang)
	main._duel_add(main.duel_cards[1]); main._duel_add(main.duel_cards[2]); main._duel_add(main.duel_cards[0])
	main._duel_go()
	await create_timer(0.45).timeout; _shot("anim1", w, h, lang)
	await create_timer(0.5).timeout; _shot("anim2", w, h, lang)
	await create_timer(1.3).timeout; _shot("anim3", w, h, lang)
	await create_timer(2.5).timeout
	main.duel_st.hp_b = 3.0
	main._duel_add(main.duel_cards[2]); main._duel_add(main.duel_cards[4])
	main._duel_go()
	await create_timer(2.9).timeout; _shot("finish", w, h, lang)
	await create_timer(2.0).timeout; _shot("after", w, h, lang)
	quit()

func _shot(n, w, h, lang):
	root.get_texture().get_image().save_png("/tmp/dl_%s_%s_%dx%d.png" % [n, lang, w, h])
