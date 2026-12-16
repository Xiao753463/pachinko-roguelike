extends Node2D

# v4 截圖（1080×1920），不可 --headless
#   godot --path <proj> res://tests/shots5.tscn

const DB = preload("res://scripts/v4/part_db.gd")
const OUT := "C:/Users/User/Doubao/chats/2026-12-14/new-chat/pachinko-roguelike/shots/"

var vp: SubViewport
var game: Node2D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1280)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _frames(4)
	await _save("v4_1_select")

	game.start_run("nail")
	await _frames(4)
	await _save("v4_2_build_empty")

	game.auto_build(6)
	await _frames(6)
	await _save("v4_3_build_parts")

	# 懸浮說明：找一個分裂星，把說明視窗釘在盤面中間
	for i in game.board.parts.size():
		if String(game.board.parts[i]["id"]) == "splitter" and game.board.alive(game.board.parts[i]):
			game.hover_idx = i
			break
	if game.hover_idx < 0:
		for i in game.board.parts.size():
			if game.board.alive(game.board.parts[i]):
				game.hover_idx = i
				break
	game.tip_pos = Vector2(250, 700)
	await _frames(4)
	await _save("v4_3b_tooltip")
	game.hover_idx = -1
	game.tip_pos = Vector2(-1, -1)

	# 拉把：把旋鈕往下拉到 85%
	game.state = "aim"
	game.pull = 0.85
	game.pull_drag = true
	await _frames(3)
	await _save("v4_3c_pull")
	game.state = "build"
	game.pull = 0.0
	game.pull_drag = false

	# 拖曳預覽：抓第一張未放置的牌拖到盤面中間（先把本球額度還原成 3，示意圖才是綠的）
	game.place_left = game.PLACE_PER_BALL
	for i in game.hand.size():
		if not bool(game.hand[i]["placed"]):
			game.drag_idx = i
			game.drag_rot = 0
			break
	if game.drag_idx >= 0:
		game._drag_update(Vector2(360, 430))
		await _frames(3)
		await _save("v4_4_drag")
		game.drag_idx = -1
		game._drag_update(Vector2(-200, -200))

	# 額度用完：示意圖轉紅並提示「3 個零件已擺滿」
	var qch := -1
	for i in game.hand.size():
		if not bool(game.hand[i]["placed"]):
			qch = i
			break
	if qch >= 0:
		game.place_left = 0
		game.drag_idx = qch
		game.drag_rot = 0
		game.message_t = 0.0
		game._drag_update(Vector2(360, 520))
		await _frames(3)
		await _save("v4_12_quota")
		game.drag_idx = -1
		game.place_left = game.PLACE_PER_BALL
		game._drag_update(Vector2(-200, -200))

	# 旋轉預覽：抓一張三角牌轉 90°，確認示意圖跟著轉
	var tri_i := -1
	for i in game.hand.size():
		if String(DB.def(String(game.hand[i]["id"]))["shape"]) == "poly":
			tri_i = i
			break
	if tri_i < 0:
		for i in game.hand.size():
			if String(DB.def(String(game.hand[i]["id"]))["shape"]) != "circle":
				tri_i = i
				break
	if tri_i >= 0:
		game.drag_idx = tri_i
		game.drag_rot = 90
		game._drag_update(Vector2(360, 430))
		await _frames(3)
		await _save("v4_11_rotate")
		game.drag_idx = -1
		game.drag_rot = 0
		game._drag_update(Vector2(-200, -200))

	game.fire()
	await _frames(30)
	await _physics(150)
	await _save("v4_5_flying")

	await _physics(400)
	await _frames(4)
	await _save("v4_6_settle")

	# 球路預覽：打完一顆球後，盤面會留著它走過的路徑
	game.show_path = true
	game.auto_build(4)
	await _frames(6)
	await _save("v4_9_path")

	# 高連擊燃燒：把 combo 拉到 32，直接放一顆球在盤面中段跑（純視覺展示火焰拖尾）
	var guard := 0
	while game.state != "build" and guard < 900:
		await get_tree().physics_frame
		guard += 1
	game.auto_build(2)
	game.score.combo = 32
	game.combo_lv = 2
	game.state = "flying"
	game.state_t = 0.0
	var demo_ball = game.balls.spawn(Vector2(300, 330), Vector2(-260, 90))
	await _frames(2)
	await _physics(22)
	await _save("v4_10_combo")
	if demo_ball != null and is_instance_valid(demo_ball):
		demo_ball.queue_free()

	game._open_reward()
	await _frames(4)
	await _save("v4_7_reward")

	game.level = 3
	game.target = 3342.0
	game.level_scores = [2710, 3055, 3241]
	game.ball_scores = [820, 640, 310, 1010, 461]
	game.level_score = 3241
	game.state = "over"
	await _frames(4)
	await _save("v4_8_over")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved " + name)
