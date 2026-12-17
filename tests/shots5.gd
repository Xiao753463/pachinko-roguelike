extends Node2D

# v4 截圖（1080×1920），不可 --headless
#   godot --path <proj> res://tests/shots5.tscn

const DB = preload("res://scripts/v4/part_db.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")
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

	# 拉把：吸附到 8 格（示範刻度）
	game.state = "aim"
	game.pull_auto = false
	game.pull = 0.8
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

	# 特殊球種：HUD 球數列懸浮說明（5 顆球各自一種球種）
	game.loadout = ["basic", "oil", "fat", "blade", "spider"]
	game.hover_ball = 1
	await _frames(3)
	await _save("v4_13_balltip")
	game.hover_ball = -1

	# 油膩珠：邊飛邊滴油，盤面留下一條油痕
	game.state = "flying"
	game.state_t = 0.0
	game.balls.spawn(Vector2(150, 250), Vector2(330, -25), Color("#ffd45e"), 0, {}, "oil")
	await _physics(46)
	await _save("v4_15_oil")

	# 蜘蛛珠：射蜘蛛絲把球拉向指定方向
	game.balls.spawn(Vector2(430, 690), Vector2(-260, -150), Color("#c9a6ff"), 0, {}, "spider")
	game.balls.web_pull(Vector2(140, 420))
	await _physics(5)
	await _save("v4_16_spider")

	# 大肥珠 vs 刀珠削路障
	game.web_shots.clear()
	if game.board.obstacles.size() > 0:
		var oc: Vector2 = game.board.center_of_ob(0)
		# 先讓這塊木箱吃兩次刀（10 → 4），耐久條變紅比較看得出來
		game.board.damage_obstacle(0, 3)
		game.board.damage_obstacle(0, 3)
		game.balls.spawn(oc + Vector2(-2, -96), Vector2(0, 560), Color("#9fe8ff"), 0, {}, "blade")
		game.balls.spawn(oc + Vector2(150, 150), Vector2(-110, 70), Color("#ff9ec2"), 0, {}, "fat")
		await _physics(14)
		await _save("v4_14_obstacles")
	game.balls.clear_all()
	game.state = "build"
	await _frames(2)

	# 新球種一覽：6 顆不同球排一排（凍結住，純看外觀）＋ HUD 換成新球種
	game.loadout = ["ember", "hive", "rubber", "fuse", "mult"]
	game.hover_ball = 2
	var row: Array = ["ember", "hive", "rubber", "fuse", "mult", "lucky"]
	for i in range(row.size()):
		var b = game.balls.spawn(Vector2(120.0 + float(i) * 96.0, 430.0), Vector2.ZERO,
			BDB.tint(String(row[i])), 0, {}, String(row[i]))
		if b != null:
			b.freeze = true
	await _frames(3)
	await _save("v4_17_balltypes")
	game.hover_ball = -1
	game.balls.clear_all()
	await _frames(2)

	# 火焰珠：沿路留火痕
	game.oil_marks.clear()
	game.ember_marks.clear()
	game.state = "flying"
	game.state_t = 0.0
	game.balls.spawn(Vector2(160, 250), Vector2(300, 15), BDB.tint("ember"), 0, {}, "ember")
	await _physics(44)
	await _save("v4_18_ember")
	game.balls.clear_all()
	await _frames(2)

	# 炸藥珠：引信燒完自爆
	game.ember_marks.clear()
	var fb = game.balls.spawn(Vector2(360, 620), Vector2(120, -80), BDB.tint("fuse"), 0, {}, "fuse")
	if fb != null:
		fb.set_meta("fuse_t", 1.52)
	await _physics(9)
	await _save("v4_19_fuse")
	game.balls.clear_all()
	game.state = "build"
	await _frames(3)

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

	game.state = "levelclear"
	game.state_t = 0.0
	game.level_score = int(game.target)
	game.coin_total = 150
	game.shop_note = ""
	game._open_shop()
	await _frames(4)
	await _save("v4_7_shop")

	# 圖鑑：零件頁與球種頁
	game.codex_back = "select"
	game.codex_tab = 0
	game.state = "codex"
	await _frames(4)
	await _save("v4_20_codex_parts")
	game.codex_tab = 1
	await _frames(3)
	await _save("v4_21_codex_balls")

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
