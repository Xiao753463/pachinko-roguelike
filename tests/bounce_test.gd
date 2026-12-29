extends Node

# v4.79 彈回高度（headless，真的盤面＋真的小豬）：從動物正上方 500 px 放下，量第一次彈回多高
#   godot --headless --fixed-fps 120 --path . "res://tests/bounce_test.tscn"
#   水獺 0.55、刺蝟 0.72、犰狳 0.80 → 80%，青蛙 0.88 → 95%（v4.84）；左右牆正面撞剩 70% 速度（容許 ±2%）；所有球種結果相同

const G = preload("res://scripts/v4/geom.gd")
const DB = preload("res://scripts/v4/part_db.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")
const DROP := 500.0
const WANT := {"otter": 0.80, "hedgehog": 0.80, "armadillo": 0.80, "frog": 0.95}

var game: Node2D = null
var fails := 0


func _check(name: String, ok: bool, info: String = "") -> void:
	if not ok:
		fails += 1
	print("CHECK %s %s %s" % [name, "OK" if ok else "FAIL", info])


# 關掉 ball_mgr 的逐幀邏輯與碰撞效果，只留物理
func _drop(id: String, btype: String) -> float:
	game.board.reset()
	var idx := -1
	for row in range(G.ROWS - 1, -1, -1):
		if game.board.can_place(id, 10, row, game.board.foot(id, 0).x, game.board.foot(id, 0).y):
			idx = game.board.place(id, 10, row, 0)
			break
	if idx < 0:
		return -1.0
	var ctr: Vector2 = game.board.raw_center_of(game.board.parts[idx])
	await get_tree().physics_frame
	await get_tree().physics_frame
	var b: RigidBody2D = game.balls.spawn(ctr + Vector2(0, -DROP), Vector2.ZERO, BDB.tint(btype), 0, {}, btype)
	for c in b.body_entered.get_connections():
		b.body_entered.disconnect(c["callable"])
	var y0 := b.position.y
	var low := y0
	var top := INF
	for f in 600:
		await get_tree().physics_frame
		var y := b.position.y
		if top == INF and b.linear_velocity.y >= 0.0:
			low = maxf(low, y)
		else:
			if y > top:
				break
			top = y
	game.balls.balls.erase(b)
	b.free()
	return (low - top) / (low - y0)


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame
	game.set_process(false)
	game.balls.set_physics_process(false)
	Engine.time_scale = 1.0
	for id in WANT:
		var h: float = await _drop(id, "basic")
		_check("height_" + String(id), absf(h - float(WANT[id])) <= 0.02,
			"bounce=%.2f h=%.3f want=%.2f" % [float(DB.def(id)["bounce"]), h, float(WANT[id])])
	var lo := INF
	var hi := -INF
	for t in ["basic"] + BDB.SPECIALS:
		if absf(float(BDB.def(t).get("r", 25.0)) - 25.0) > 0.01:
			continue
		var h2: float = await _drop("hedgehog", t)
		lo = minf(lo, h2)
		hi = maxf(hi, h2)
	_check("same_for_all_balls", hi - lo < 0.01, "%.3f..%.3f" % [lo, hi])
	# 說明視窗寫的要跟實際彈回高度一致
	for tip in [["armadillo", "彈回 80%"], ["stone", "彈回 80%"], ["snake", "彈回 95%"], ["pad", "幾乎不彈"]]:
		var txt: String = game._effect_summary(DB.def(tip[0]))
		_check("tip_" + String(tip[0]), txt.contains(tip[1]) and not txt.contains("反彈 0"), txt)
	for sx in [-1.0, 1.0]:
		game.board.reset()
		await get_tree().physics_frame
		var w: RigidBody2D = game.balls.spawn(Vector2(340.0, 500.0), Vector2(900.0 * sx, 0.0), BDB.tint("basic"), 0, {}, "basic")
		w.gravity_scale = 0.0
		var before := 0.0
		for f in 120:
			await get_tree().physics_frame
			if w.linear_velocity.x * sx < 0.0:
				break
			before = absf(w.linear_velocity.x)
		var keep: float = absf(w.linear_velocity.x) / maxf(before, 1.0)
		_check("wall_%s" % ("left" if sx < 0.0 else "right"), w.linear_velocity.x * sx < 0.0 and absf(keep - 0.70) <= 0.02, "keep=%.3f" % keep)
		game.balls.balls.erase(w)
		w.free()
	# 空盤真發射：v6.3 力道 0.4 以上才爬得過屋頂／掉進盤面；路線不該隨 BALL_SPEED 改變，時間才會
	game.balls.set_physics_process(true)
	var land_x: Array = []
	for pw in [0.4, 0.5, 0.7, 0.85, 1.0, 1.0]:
		game.board.reset()
		await get_tree().physics_frame
		game._launch(pw)
		var b: RigidBody2D = game.balls.balls[-1]
		var t0 := -1.0
		var info := "沒進盤面"
		var ok := false
		var apex := INF
		for f in 480:
			await get_tree().physics_frame
			if not is_instance_valid(b) or bool(b.get_meta("settled")):
				break
			if b.freeze:
				continue
			if t0 < 0.0:
				t0 = f
			apex = minf(apex, b.position.y)
			if b.position.x < G.FX1 and b.position.y > G.FY0 + 400.0:
				ok = true
				land_x.append(b.position)
				info = "x=%.0f apex=%.0f t=%.2fs v=%.0f" % [b.position.x, apex, (f - t0) / 120.0, b.linear_velocity.length()]
				break
		_check("launch_%.2f" % pw, ok, info)
		game.balls.clear_all()
		await get_tree().process_frame
	# 同一個力道連發兩次，路線要一模一樣（首球決定性）
	var same: bool = land_x.size() == 6 and (land_x[4] as Vector2).distance_to(land_x[5]) < 0.01
	_check("launch_repeat", same, str(land_x.slice(4)))
	# v6.3 低力道：爬不到屋頂就滑回拉把（免費重拉、不消耗一顆球）
	game.board.reset()
	await get_tree().physics_frame
	game._launch(0.1)
	var lb: RigidBody2D = game.balls.balls[-1]
	var returned := false
	var entered := false
	for f in 360:
		await get_tree().physics_frame
		if not is_instance_valid(lb):
			returned = true
			break
		if not lb.has_meta("lrail") and lb.position.y > G.FY0 + 300.0:
			entered = true
			break
	_check("low_power_back_to_plunger", returned and not entered, "entered=%s" % str(entered))
	game.balls.clear_all()
	await get_tree().process_frame
	# 高速不能穿過薄的碰撞體：以實際量到的最高球速再快三成，正面撞最細的動物、側牆
	game.balls.set_physics_process(false)
	for id in ["otter", "hedgehog", "stone", "wall"]:
		game.board.reset()
		var tgt := Vector2(G.FX0, 600.0)
		if id != "wall":
			var pi := -1
			for row in range(G.ROWS - 1, -1, -1):
				if id == "stone":
					pi = game.board.place_seed(id, 10, 20)
				elif game.board.can_place(id, 10, row, game.board.foot(id, 0).x, game.board.foot(id, 0).y):
					pi = game.board.place(id, 10, row, 0)
				if pi >= 0:
					break
			tgt = game.board.raw_center_of(game.board.parts[pi])
		await get_tree().physics_frame
		await get_tree().physics_frame
		var dir := Vector2.LEFT if id == "wall" else Vector2.DOWN
		var through := 0
		for k in 8:
			var f: RigidBody2D = game.balls.spawn(tgt - dir * (200.0 + 2.3 * k), dir * 2200.0, BDB.tint("basic"), 0, {}, "basic")
			for c in f.body_entered.get_connections():
				f.body_entered.disconnect(c["callable"])
			for i in 30:
				await get_tree().physics_frame
				if (f.position - tgt).dot(dir) > 0.0:
					through += 1
					break
			game.balls.balls.erase(f)
			f.free()
		_check("no_tunnel_" + String(id), through == 0, "through=%d/8" % through)
	print("RESULT %s (%d fail)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit()
