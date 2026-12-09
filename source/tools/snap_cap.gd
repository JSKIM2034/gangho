extends SceneTree
# 그릇 화면 캡처: godot -s tools/snap_cap.gd -- 폭 높이 언어 [저장폴더]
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
	await _shot("card", lang, out)
	main._show_detail(yun); await _settle(); await _shot("detail", lang, out)
	main.close_modal()
	main._go_side("sect"); main._go_tab("sect"); await _settle(); await _shot("gate", lang, out)
	main._go_tab("disciples")
	main.queue = [g._recruit_popup("산문 개방", "산문 앞에 입문을 청하는 이들이 모였다. 한 명을 골라 받아들일 수 있다.", 3, 2)]
	main._next_popup(); await _settle(); main._open_all(); await _settle(); await _shot("recruit", lang, out)
	main.close_modal(); main.queue.clear()
	main.g.delete_save()
	quit()

func _settle():
	for i in 8: await process_frame

func _shot(n, lang, out):
	root.get_texture().get_image().save_png("%s/cap_%s_%s_%dx%d.png" % [out, lang, n, root.size.x, root.size.y])
