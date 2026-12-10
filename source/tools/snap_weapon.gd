extends SceneTree
# 병기 그림 화면 캡처: godot -s tools/snap_weapon.gd -- 폭 높이 언어 [저장폴더]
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
	yun.weapon = 3
	g.s.money = 3000; g.s["ore"] = 3
	main.render(); await _settle(); await _shot("card", lang, out)
	main._show_detail(yun); await _settle(); await _shot("detail", lang, out)
	main._forge(yun); await create_timer(0.15).timeout; await _shot("forge_a", lang, out)
	await create_timer(1.0).timeout; await _shot("forge_b", lang, out)
	main.close_modal()
	g.delete_save()
	quit()

func _settle():
	for i in 8: await process_frame

func _shot(n, lang, out):
	root.get_texture().get_image().save_png("%s/wp_%s_%s_%dx%d.png" % [out, lang, n, root.size.x, root.size.y])
