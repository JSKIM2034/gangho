extends SceneTree
# 돌파 연출과 경지별 카드 테두리 캡처
var main
func _init():
	var a := OS.get_cmdline_user_args()
	var w := int(a[0]); var h := int(a[1])
	DisplayServer.window_set_size(Vector2i(w, h)); root.size = Vector2i(w, h)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 6: await process_frame
	main.g.delete_save()
	main.set_language("ko")
	seed(3)
	main._start_new(); for i in 8: await process_frame
	main.queue.clear(); main.close_modal()
	var g = main.g
	for i in 2: g.accept_recruit(g._make_candidate(2))
	var realms = [6, 3, 5, 7, 1]
	for i in g.s.disciples.size():
		g.s.disciples[i].realm = realms[i % realms.size()]
	main.render(); for i in 20: await process_frame
	_shot("cards", w, h)
	for cfg in [[g.s.disciples[1], 2, true, 0.9], [g.s.disciples[1], 3, true, 1.1], [g.s.disciples[2], 5, true, 1.7], [g.s.disciples[0], 7, true, 3.4], [g.s.disciples[0], 7, true, 1.2], [g.s.disciples[2], 4, false, 1.5]]:
		main._break_cinematic(cfg[0], cfg[1], cfg[2])
		await create_timer(cfg[3]).timeout
		_shot("break_%d_%s_%.1f" % [cfg[1], "ok" if cfg[2] else "fail", cfg[3]], w, h)
		main.break_skip = true
		for i in 10: await process_frame
	quit()

func _shot(n, w, h):
	root.get_texture().get_image().save_png("/tmp/br_%s_%dx%d.png" % [n, w, h])
