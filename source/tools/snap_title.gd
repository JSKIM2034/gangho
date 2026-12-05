extends SceneTree
func _init():
	var a := OS.get_cmdline_user_args()
	DisplayServer.window_set_size(Vector2i(int(a[0]), int(a[1])))
	root.size = Vector2i(int(a[0]), int(a[1]))
	var m = load("res://main.tscn").instantiate()
	root.add_child(m)
	for i in 50: await process_frame
	root.get_texture().get_image().save_png("/tmp/title_%sx%s.png" % [a[0], a[1]])
	quit()
