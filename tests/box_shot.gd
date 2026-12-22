extends Node2D

# 犰狳（arm_*）：兩隻緊鄰、拖曳預覽、第 5 關斜柵欄旁的可放位置，都放大 3 倍裁切
# 外框截圖：盤面上各種斜擺的動物描出外框，再抓著犀牛 225 度貼陸區上緣（可放）、往上一格（不可放）
#   godot --path <proj> res://tests/box_shot.tscn -- out=資料夾（不給就寫進 user://）

const G = preload("res://scripts/v4/geom.gd")
var out := ProjectSettings.globalize_path("user://")
var vp: SubViewport
var game: Node2D


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4).trim_suffix("/") + "/"
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1430)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _frames(6)
	game.start_run("nail")
	game.intro_t = 0.0
	game.message_t = 0.0
	var b = game.board
	b.reset()
	game.coins.clear()
	for e in [["bat", 2, 2, 30], ["bat", 10, 2, 225], ["hummingbird", 18, 2, 45], ["rhino", 2, 21, 225], ["rhino", 10, 21, 30],
			["snake", 18, 21, 0], ["snake", 23, 21, 45], ["turtle", 2, 27, 0], ["turtle", 10, 27, 45], ["hamster", 17, 27, 45],
			["elephant", 21, 26, 45], ["hippo", 2, 35, 15], ["crab", 12, 36, 0], ["croc", 18, 36, 30]]:
		var p: Dictionary = b.parts[b.place(e[0], e[1], e[2], e[3])]
		var r: Rect2 = b.raw_rect_of(p)
		var ln := Line2D.new()
		ln.width = 2.0
		ln.closed = true
		ln.default_color = Color.CYAN
		ln.points = [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		ln.z_index = 50
		game.add_child(ln)
	game.hand[0] = {"id": "rhino", "placed": false, "part": -1, "rot": 225, "spent": 0}
	game.place_left = 9
	game.drag_idx = 0
	game.drag_rot = 225
	for e in [["ok", 16], ["over", 15]]:
		game.message_t = 0.0
		game._pointer_move(b.center_at("rhino", 11, int(e[1]), 225))
		print(e[0], ": valid=", game.drag_valid, " ", game._drag_block_text())
		game.queue_redraw()
		game.overlay.queue_redraw()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out + "box_" + String(e[0]) + ".png")
	await _armadillo()
	get_tree().quit()


func _outline(r: Rect2, c: Color) -> Line2D:
	var ln := Line2D.new()
	ln.width = 1.5
	ln.closed = true
	ln.default_color = c
	ln.points = [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	ln.z_index = 50
	game.add_child(ln)
	return ln


func _crop(name: String, r: Rect2) -> void:
	game.message_t = 0.0
	game.shake_amp = 0.0
	game.queue_redraw()
	game.overlay.queue_redraw()
	await _frames(3)
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image().get_region(Rect2i(r))
	img.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_LANCZOS)
	img.save_png(out + name + ".png")


func _armadillo() -> void:
	var b = game.board
	game._cancel_stale_drag()
	for c in game.get_children():
		if c is Line2D:
			c.queue_free()
	b.reset()
	for at in [Vector2i(5, 19), Vector2i(9, 19), Vector2i(5, 23)]:
		_outline(b.raw_rect_of(b.parts[b.place("armadillo", at.x, at.y, 0)]), Color.CYAN)
	await _crop("arm4_pair", G.cell_rect(3, 18, 12, 10))
	for c in game.get_children():
		if c is Line2D:
			c.queue_free()
	game.hand[0] = {"id": "armadillo", "placed": false, "part": -1, "rot": 0, "spent": 0}
	game.place_left = 9
	game.drag_idx = 0
	game.drag_rot = 0
	game._pointer_move(b.center_at("armadillo", 10, 19, 0))
	print("arm_blocked: ", game._drag_block_text())
	game._pointer_move(b.center_at("armadillo", 13, 19, 0))
	print("arm_drag: valid=", game.drag_valid, " cell=", game.drag_cell)
	await _crop("arm4_drag", G.cell_rect(7, 17, 12, 10))
	game._cancel_stale_drag()
	game.level = 5
	game._start_level()
	game.intro_t = 0.0
	await _frames(20)
	var area := G.cell_rect(0, 14, 13, 13).grow_side(SIDE_LEFT, 30.0)
	# 擋下的 (0,16)、可放的 (5,17) 與 (0,22)
	for at in [Vector2i(0, 16), Vector2i(5, 17), Vector2i(0, 22)]:
		game.hand[0] = {"id": "armadillo", "placed": false, "part": -1, "rot": 0, "spent": 0}
		game.place_left = 9
		game.drag_idx = 0
		game.drag_rot = 0
		game._pointer_move(b.center_at("armadillo", at.x, at.y, 0))
		print("arm_l5 ", at, ": valid=", game.drag_valid, " ", game._drag_block_text())
		await _crop("arm4_l5_%d_%d" % [at.x, at.y], area)
		if game.drag_valid:
			game._place_held()
	for p in b.parts:
		if String(p["id"]) == "armadillo":
			_outline(b.raw_rect_of(p), Color.CYAN)
		elif String(p["id"]) == "fence":
			for q in b.cells_of(p):
				_outline(G.cell_rect(q.x, q.y, 1, 1), Color.ORANGE)
	await _frames(60)
	await _crop("arm4_l5_placed", area)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
