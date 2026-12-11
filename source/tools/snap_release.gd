extends SceneTree
# 하산·파문 화면 캡처: godot -s tools/snap_release.gd -- 폭 높이 언어 [저장폴더]
var main
func _init():
	var a := OS.get_cmdline_user_args()
	var w := int(a[0]); var h := int(a[1]); var lang: String = a[2]
	var out: String = a[3] if a.size() > 3 else "/tmp"
	DisplayServer.window_set_size(Vector2i(w, h)); root.size = Vector2i(w, h)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 6: await process_frame
	main.g.delete_save()
	main.set_language(lang)
	seed(5)
	main._start_new(); await _settle()
	main.queue.clear(); main.close_modal()
	var g = main.g
	var yun = g.find_by_name("윤청")
	yun.realm = 2; yun.prog = 100.0; yun.ready_told = true
	main.render(); await _settle()
	main._show_detail(yun); await _settle(); await _shot("detail", lang, out)
	for ch in main.overlay.get_children():
		if ch is ScrollContainer:
			ch.scroll_vertical = 99999
	await _settle(); await _shot("detail_bottom", lang, out)
	main._ask_send_down(yun); await _settle(); await _shot("ask_down", lang, out)
	main._do_send_down(yun); await _settle(); await _shot("done_down", lang, out)
	main.close_modal()
	var c = g._make_candidate(1)
	g.accept_recruit(c)
	main._ask_expel(c); await _settle(); await _shot("ask_expel", lang, out)
	main._do_expel(c); await _settle(); await _shot("done_expel", lang, out)
	main.close_modal()
	for i in 2:
		var k = g._make_candidate(i)
		k.realm = i * 2
		g.accept_recruit(k)
		g.send_down(int(k.id))
	main._go_side("sect"); main._go_tab("sect"); await _settle(); await _shot("sect", lang, out)
	main._go_tab("disciples")
	g.s.year += 2
	var ev = g._ev_exile(g._exile_candidate())
	main.queue = [ev]
	main._next_popup(); await _settle(); await _shot("exile", lang, out)
	main.close_modal(); main.queue.clear()
	main.g.delete_save()
	quit()

func _settle():
	for i in 8: await process_frame

func _shot(n, lang, out):
	root.get_texture().get_image().save_png("%s/rel_%s_%s_%dx%d.png" % [out, lang, n, root.size.x, root.size.y])
