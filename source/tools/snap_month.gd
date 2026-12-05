extends SceneTree
func _init():
	var a := OS.get_cmdline_user_args()
	DisplayServer.window_set_size(Vector2i(int(a[0]), int(a[1])))
	root.size = Vector2i(int(a[0]), int(a[1]))
	var m = load("res://main.tscn").instantiate()
	root.add_child(m)
	for i in 10: await process_frame
	seed(42)
	m._start_new(); m.queue.clear(); m.close_modal(); m.render()
	for i in 10: await process_frame
	var tag = "%sx%s" % [a[0], a[1]]
	root.get_texture().get_image().save_png("/tmp/m_main_%s.png" % tag)
	m.g.s.disciples[1].injury = 1
	m._end_month()
	await create_timer(0.9).timeout
	root.get_texture().get_image().save_png("/tmp/m_anim_%s.png" % tag)
	await create_timer(1.5).timeout
	root.get_texture().get_image().save_png("/tmp/m_report_%s.png" % tag)
	quit()
