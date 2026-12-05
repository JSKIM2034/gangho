extends SceneTree
func _init():
	var a := OS.get_cmdline_user_args()
	DisplayServer.window_set_size(Vector2i(int(a[0]), int(a[1])))
	root.size = Vector2i(int(a[0]), int(a[1]))
	var m = load("res://main.tscn").instantiate()
	root.add_child(m)
	for i in 5: await process_frame
	seed(42)
	m._start_new(); m.queue.clear(); m.close_modal(); m.render()
	for i in 10: await process_frame
	root.get_texture().get_image().save_png("/tmp/pc_%sx%s.png" % [a[0], a[1]])
	m._show_detail(m.g.master())
	for i in 10: await process_frame
	root.get_texture().get_image().save_png("/tmp/pd_%sx%s.png" % [a[0], a[1]])
	quit()
