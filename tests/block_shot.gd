extends Node2D

# 「為什麼放不下」截圖：每種原因、盤面四邊、魔王封鎖線、放開後的殘留標記、旋轉失敗
#   godot --path <proj> res://tests/block_shot.tscn -- out=資料夾（不給就寫進 user://）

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
	await _level(5)
	# 玩家回報的盤面：犰狳 vs 斜放電擊柵欄
	await _drag("hazard", "armadillo", 0, 3, 19)
	await _drag("ok", "armadillo", 0, 0, 17)
	await _drag("region", "armadillo", 0, 12, 6)
	await _drag("left", "armadillo", 0, -1, 24)
	await _drag("right", "armadillo", 0, 27, 24)
	await _drag("top", "sparrow", 0, 12, -1)
	await _drag("bottom", "duck", 0, 12, 40)
	await _drag("corner", "sparrow", 0, 27, -1)
	await _drag("hand", "armadillo", 0, 12, 46)
	for p in game.board.parts:
		if bool(p.get("seed", false)) and int(p["cy"]) > 18 and int(p["cy"]) < 34:
			await _drag("peg", "armadillo", 0, int(p["cx"]), int(p["cy"]))
			break
	game.board.place("turtle", 14, 26, 30)
	await _drag("animal", "armadillo", 0, 15, 27)
	await _drag("big", "elephant", 30, 12, 24)
	# 放開之後
	var at := G.cell_center(3, 19, 2, 2)
	_grab("armadillo", 0)
	game._pointer_move(at)
	game._on_release(at)
	game.message_t = 1.8
	await _save("block_release")
	# 旋轉失敗
	var gi: int = game.board.place("giraffe", 20, 20, 0)
	game.board.place("armadillo", 18, 21, 0)
	game.board.place("armadillo", 22, 21, 0)
	if gi >= 0:
		game._begin_move(gi, game.board.raw_rect_of(game.board.parts[gi]).get_center())
		game._tap_rotate(gi)
		game.move_idx = -1
	await _save("block_rotate")
	# 魔王：封鎖線、頂列（橫幅與訊息在上方）
	await _level(9)
	var b: Rect2 = game.ban_rects[0]
	await _drag("ban", "armadillo", 0, int(b.end.x) - 1, 20)
	game.message = "★園方反撲★ 突破線"
	game.message_t = 3.0
	await _drag("boss_top", "sparrow", 0, 13, -1, true)
	get_tree().quit()


func _grab(id: String, rot: int) -> void:
	game._cancel_stale_drag()
	game.hand[0] = {"id": id, "placed": false, "part": -1, "rot": rot, "spent": 0}
	game.place_left = 9
	game.drag_idx = 0
	game.drag_rot = rot


func _drag(nm: String, id: String, rot: int, cx: int, cy: int, keep_msg := false) -> void:
	_grab(id, rot)
	if not keep_msg:
		game.message_t = 0.0
	game._pointer_move(game.board.center_at(id, cx, cy, rot))
	print("%s: %s" % [nm, game._drag_block_text()])
	await _save("block_" + nm)
	game._cancel_stale_drag()


func _level(lv: int) -> void:
	game.level = lv
	game._start_level()
	game.intro_t = 0.0
	game.message_t = 0.0
	await _frames(20)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	game.queue_redraw()
	game.overlay.queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out + name + ".png")
