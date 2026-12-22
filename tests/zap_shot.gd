extends Node2D

# 電擊柵欄放電連續影格：平時、觸電、絕緣手套、斜放、多球、拆掉、連續觸電兩次、電過之後仍帶電、救援 2 格提示
#   godot --fixed-fps 60 --path <proj> res://tests/zap_shot.tscn -- out=資料夾（不給就寫進 user://）
# 每一組 6 格，間隔 5 個畫面（約 0.08 秒），拼成一張長條圖

const G = preload("res://scripts/v4/geom.gd")
const DB = preload("res://scripts/v4/part_db.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")
const HAZ = preload("res://scripts/v4/hazard_art.gd")
const CROP := Vector2i(240, 220)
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
	# 平時：等到電弧要跳的那一刻
	var f := _reset(30)
	var c: Vector2 = game.board.center_of(game.board.parts[f])
	while HAZ.idle_phase(game.board.raw_center_of(game.board.parts[f]), Time.get_ticks_msec() / 1000.0) < 0.0:
		await get_tree().process_frame
	await _strip("idle", c, 0)
	# 觸電：水平、30 度、150 度，兩側都試
	for q in [[0, -1.0], [30, -1.0], [150, 1.0]]:
		f = _reset(q[0])
		_hit(f, 0.0, q[1])
		await _strip("shock_%d" % q[0], game.board.center_of(game.board.parts[f]), 5)
	# 絕緣手套
	f = _reset(30)
	game.relics = ["rubber_gloves"]
	game._sync_relics()
	_hit(f, 0.0, -1.0)
	await _strip("immune", game.board.center_of(game.board.parts[f]), 5)
	game.relics = []
	game._sync_relics()
	# 四隻同時
	f = _reset(150)
	game.board.parts[f]["hp"] = 9
	for x in [-34.0, 34.0]:
		_hit(f, x, -1.0, false)
		_hit(f, x, 1.0, false)
	await _strip("multi", game.board.center_of(game.board.parts[f]), 5)
	# 撞壞的那一下
	f = _reset(0)
	game.board.parts[f]["hp"] = 1
	c = game.board.center_of(game.board.parts[f])
	_hit(f, 0.0, -1.0)
	await _strip("broken", c, 5)
	# 同一隻連續觸電兩次：第 3 格時再撞一次
	f = _reset(0)
	var b0 := _hit(f, 0.0, -1.0, false)
	c = game.board.center_of(game.board.parts[f])
	await _strip("twice", c, 5, func(i):
		if i == 2:
			game.balls._hazard_hit(b0, game.board.parts[f], DB.def("fence"), f))
	# 救援提示：第 1 次（剩 1 格）、最後一次
	for n in [1, 2]:
		f = _reset(0)
		var nb: RigidBody2D = game.balls.spawn(Vector2(360, 600), Vector2.ZERO, BDB.tint("basic"), 0, {}, "basic")
		nb.freeze = true
		nb.set_meta("nudge", n)
		nb.set_meta("nudge_t", float(nb.get_meta("life")))
		game.on_ball_nudge(nb, n, game.balls.MAX_NUDGE)
		await _strip("nudge_%d" % n, nb.position, 5)
	# 同一隻小豬電過之後：柵欄還在，照樣帶電
	f = _reset(0)
	var b := _hit(f, 0.0, -1.0)
	await _frames(45)
	b.linear_velocity = Vector2.ZERO
	b.freeze = true
	c = game.board.center_of(game.board.parts[f])
	while HAZ.idle_phase(game.board.raw_center_of(game.board.parts[f]), Time.get_ticks_msec() / 1000.0) < 0.0:
		await get_tree().process_frame
	await _strip("spent", c, 0)
	# 飛行鏡頭：整張畫面
	f = _reset(30)
	game.state = "flying"
	b = _hit(f, 0.0, -1.0)
	b.freeze = true
	for k in 40:
		await get_tree().process_frame
	game.zaps.clear()
	game._add_zap(b, game.board.parts[f], false)
	game._add_shock_float(b, game.board.parts[f], "電！-40 聲勢・接力 -3")
	await _frames(4)
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out + "zap_flight.png")
	print("saved zap_flight zoom=%.2f" % game.cam_zoom)
	get_tree().quit()


func _reset(rot: int) -> int:
	for b in game.balls.balls:
		if is_instance_valid(b):
			b.queue_free()
	game.balls.balls.clear()
	game.level = 1
	game._start_level()
	game.intro_t = 0.0
	game.message_t = 0.0
	game.state = "build"
	game.board.reset()
	game.coins.clear()
	game.floaters.clear()
	game.fx.clear()
	game.zaps.clear()
	game.cam_zoom = 1.0
	game.cam_focus = Vector2(G.VIEW_W, G.VIEW_H) * 0.5
	return game.board.place_hazard("fence", 12, 18, rot)


# 把一隻小豬貼在柵欄外側（沿桿 x、側邊 side），走正式的 _hazard_hit，再讓牠彈開
func _hit(f: int, x: float, side: float, move := true) -> RigidBody2D:
	var p: Dictionary = game.board.parts[f]
	var d: Dictionary = DB.def("fence")
	var ang := deg_to_rad(float(int(p["rot"])))
	var n := Vector2(0, side).rotated(ang)
	var at: Vector2 = game.board.center_of(p) + Vector2(x, 0).rotated(ang) + n * (G.BALL_R + 12.0)
	var b: RigidBody2D = game.balls.spawn(at, Vector2.ZERO, BDB.tint("basic"), 0, {}, "basic")
	b.set_meta("raw", 100.0)
	b.gravity_scale = 0.0
	b.linear_velocity = n * (150.0 if move else 40.0)
	game.score.combo = 6
	game.balls._hazard_hit(b, p, d, f)
	return b


func _strip(nm: String, c: Vector2, gap: int, each := Callable()) -> void:
	var sheet := Image.create(CROP.x * 6, CROP.y, false, Image.FORMAT_RGBA8)
	for i in 6:
		if each.is_valid():
			each.call(i)
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(img, Rect2i(Vector2i(c) - CROP / 2 - Vector2i(0, 20), CROP), Vector2i(CROP.x * i, 0))
		await _frames(gap)
	sheet.save_png(out + "zap_%s.png" % nm)
	print("saved zap_%s zaps=%d" % [nm, game.zaps.size()])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
