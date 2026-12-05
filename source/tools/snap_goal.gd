extends SceneTree
func _init():
	DisplayServer.window_set_size(Vector2i(1280, 720)); root.size = Vector2i(1280, 720)
	var m = load("res://main.tscn").instantiate()
	root.add_child(m)
	for i in 10: await process_frame
	m._start_new(); m.queue.clear(); m.close_modal()
	m.g.s.flags["debt_done"] = true; m.g.s.flags["tour_year"] = 7; m.g.s.flags["tour_count"] = 1; m.g.s.flags["champion_count"] = 1; m.g.s.year = 5
	m.render()
	for i in 10: await process_frame
	root.get_texture().get_image().save_png("/tmp/goal.png")
	quit()
