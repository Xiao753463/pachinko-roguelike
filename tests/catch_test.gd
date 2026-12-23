extends Node

# v4.45 接住再丟（catch）回歸測試（headless）：
#   godot --headless --fixed-fps 120 --path . "res://tests/catch_test.tscn"
#   catch_hold        撞到袋鼠後（下一幀）球被接住：凍結、速度 0、接住次數 1
#   catch_life_pause  被接住期間 10 秒壽命不計時
#   catch_throw_up    袋鼠丟出：解凍、往上 ≥800
#   catch_once        同一隻袋鼠對同一顆球只接一次
#   catch_cap         一顆球最多被接 6 次（第 7 隻不接）
#   catch_no_nudge    長時間被接住（1.5 秒）也不會觸發卡球救援、不會被結算
#   catch_side        螃蟹往左右橫丟（|vx| > |vy|）
#   catch_random_up   猴子亂丟 400 次都不往正下方 60° 丟
#   catch_facing      facing 依旋轉角：rot 90 → 往右
#   catch_outside     被接住的位置在動物本體外（丟出時不會卡在碰撞體裡）
#   eagle_*           老鷹（光環）：進圈被抓、朝面向（rot 0 朝下）丟、只抓一次
#   hippo_spit        河馬：含住 0.6 秒往上吐、這顆球連擊 +3

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")

var game: Node2D = null
var bm = null
var fails := 0
var dummies: Array = []


func _check(name: String, ok: bool, info: String = "") -> void:
	if not ok:
		fails += 1
	print("CHECK %s %s %s" % [name, "OK" if ok else "FAIL", info])


func _dummy(idx: int) -> Node:
	var n := Node.new()
	n.set_meta("pi", idx)
	dummies.append(n)
	return n


func _hit(b: RigidBody2D, idx: int) -> void:
	bm._on_body(_dummy(idx), b)


func _ball(pos: Vector2) -> RigidBody2D:
	return bm.spawn(pos, Vector2.ZERO, BDB.tint("basic"), 0, {}, "basic")


func _kill(b) -> void:
	if is_instance_valid(b):
		bm.balls.erase(b)
		b.free()


func _phys(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame
	bm = game.balls
	var board = game.board
	board.reset()
	game.coins.clear()
	var land: Vector2i = DB.region_rows_of("land")
	var sea: Vector2i = DB.region_rows_of("sea")

	# ---- 袋鼠：接住、壽命暫停、往上丟、只接一次 ----
	var ki: int = board.place("kangaroo", 10, land.x + 8, 0)
	var kc: Vector2 = board.center_of(board.parts[ki])
	var b := _ball(kc + Vector2(0, -30))
	_hit(b, ki)
	await _phys(1)
	_check("catch_hold", bm.is_held(b) and b.freeze and int(b.get_meta("catches")) == 1,
		"held=%s freeze=%s n=%d" % [bm.is_held(b), b.freeze, int(b.get_meta("catches"))])
	var life0 := float(b.get_meta("life"))
	await _phys(6)
	_check("catch_life_pause", is_equal_approx(float(b.get_meta("life")), life0), "life %.3f→%.3f" % [life0, float(b.get_meta("life"))])
	var spot: Vector2 = b.position
	var kd: Dictionary = DB.def("kangaroo")
	_check("catch_outside", not board.raw_rect_of(board.parts[ki]).grow(-2.0).has_point(spot), "spot=%s" % spot)
	await _phys(int(float(kd["hold"]) * 120.0) + 4)
	_check("catch_throw_up", not bm.is_held(b) and not b.freeze and b.linear_velocity.y < -700.0,
		"v=%s" % b.linear_velocity)
	_hit(b, ki)
	await _phys(1)
	_check("catch_once", not bm.is_held(b) and int(b.get_meta("catches")) == 1, "n=%d" % int(b.get_meta("catches")))
	_kill(b)

	# ---- 上限：排 8 隻猴子，同一顆球最多被接 6 次 ----
	var monkeys: Array = []
	for k in 8:
		var cx := 1 + (k % 4) * 6
		var cy := land.x + 1 + int(k / 4) * 6
		var mi: int = board.place("monkey", cx, cy, 0)
		if mi >= 0:
			monkeys.append(mi)
	var b2 := _ball(Vector2(360, 500))
	var held_n := 0
	for mi in monkeys:
		_hit(b2, mi)
		await _phys(1)
		if bm.is_held(b2):
			held_n += 1
			await _phys(int(float(DB.def("monkey")["hold"]) * 120.0) + 3)
	_check("catch_cap", monkeys.size() == 8 and held_n == bm.CATCH_MAX and int(b2.get_meta("catches")) == bm.CATCH_MAX,
		"monkeys=%d held=%d n=%d" % [monkeys.size(), held_n, int(b2.get_meta("catches"))])
	_kill(b2)
	var mp: Dictionary = board.parts[monkeys[0]]
	for mi in monkeys:
		board.remove_idx(mi)   # 清掉猴子，免得後面的球往上丟又被接住

	# ---- 長時間被接住：不推、不結算 ----
	var b3 := _ball(kc + Vector2(0, -30))
	var long_d: Dictionary = kd.duplicate()
	long_d["hold"] = 1.5
	bm._catch_late(b3, ki, long_d)
	await _phys(150)
	_check("catch_no_nudge", bm.is_held(b3) and int(b3.get_meta("nudge")) == 0 and not bool(b3.get_meta("settled")),
		"held=%s nudge=%d" % [bm.is_held(b3), int(b3.get_meta("nudge"))])
	await _phys(40)
	_check("catch_release_long", not bm.is_held(b3) and b3.linear_velocity.y < -700.0, "v=%s" % b3.linear_velocity)
	_kill(b3)

	# ---- 螃蟹：橫丟 ----
	var ci: int = board.place("crab", 6, sea.x + 3, 0)
	var side_ok := true
	for k in 6:
		var b4 := _ball(board.center_of(board.parts[ci]) + Vector2(0, -34))
		_hit(b4, ci)
		await _phys(1)
		await _phys(int(float(DB.def("crab")["hold"]) * 120.0) + 3)
		var v: Vector2 = b4.linear_velocity
		if not (absf(v.x) > absf(v.y) and absf(v.x) > 450.0):
			side_ok = false
		_kill(b4)
	_check("catch_side", side_ok, "")

	# ---- 方向函式 ----
	var md: Dictionary = {"aim": "random"}   # v4.64：猴子改 nearest，random 用假資料測
	var down_bad := 0
	for k in 400:
		var dv: Vector2 = bm.catch_dir(mp, md)
		if dv.angle_to(Vector2.DOWN) > deg_to_rad(-30.0) and dv.angle_to(Vector2.DOWN) < deg_to_rad(30.0):
			down_bad += 1
	_check("catch_random_up", down_bad == 0, "down=%d" % down_bad)
	var fd := {"aim": "facing", "face_deg": 0.0}
	var fdir: Vector2 = bm.catch_dir({"rot": 90}, fd)
	_check("catch_facing", fdir.distance_to(Vector2.RIGHT) < 0.01, "dir=%s" % fdir)

	# ---- v4.64 猴子 nearest：丟向最近的陸地夥伴；沒有就往下丟 ----
	board.reset()
	var land2: Vector2i = DB.region_rows_of("land")
	var mk: int = board.place("monkey", 12, land2.x + 6, 0)
	var mkp: Dictionary = board.parts[mk]
	var mdd: Dictionary = DB.def("monkey")
	board.place_seed("stone", 4, land2.x + 6)   # 鐵樁不算
	var mdn: Vector2 = bm.catch_dir(mkp, mdd)
	_check("monkey_none_down", mdn.distance_to(Vector2.DOWN) < 0.01, "dir=%s" % mdn)
	var far_i: int = board.place("hedgehog", 24, land2.x + 6, 0)
	var near_i: int = board.place("armadillo", 4, land2.x + 12, 0)
	var mc: Vector2 = board.raw_center_of(mkp)
	var want: Vector2 = (board.raw_center_of(board.parts[near_i]) - mc).normalized()
	var got: Vector2 = bm.catch_dir(mkp, mdd)
	var nd := mc.distance_to(board.raw_center_of(board.parts[near_i]))
	var fdd := mc.distance_to(board.raw_center_of(board.parts[far_i]))
	_check("monkey_nearest", nd < fdd and absf(got.angle_to(want)) < deg_to_rad(25.0) and got.y < want.y + 0.001,
		"got=%s want=%s near=%.0f far=%.0f" % [got, want, nd, fdd])
	board.place("eagle", 10, DB.region_rows_of("sky").x + 1, 0)   # 天空的不算
	_check("monkey_land_only", bm.catch_dir(mkp, mdd).distance_to(got) < 0.01)

	# ---- v4.48 老鷹（光環接住）與河馬（含住吐出連擊 +3）----
	board.reset()
	var sky: Vector2i = DB.region_rows_of("sky")
	var ei: int = board.place("eagle", 8, sky.x + 1, 0)
	var ec: Vector2 = board.center_of(board.parts[ei])
	var b5 := _ball(ec + Vector2(20, -10))
	b5.gravity_scale = 0.0
	await _phys(3)
	_check("eagle_catch", bm.is_held(b5), "held=%s" % bm.is_held(b5))
	await _phys(int(float(DB.def("eagle")["hold"]) * 120.0) + 4)
	_check("eagle_throw_down", not bm.is_held(b5) and b5.linear_velocity.y > 700.0, "v=%s" % b5.linear_velocity)
	await _phys(30)
	_check("eagle_once", not bm.is_held(b5) and int(b5.get_meta("catches")) == 1, "n=%d" % int(b5.get_meta("catches")))
	_kill(b5)
	board.reset()
	var hi: int = board.place("hippo", 6, sea.x + 3, 0)
	var hc: Vector2 = board.center_of(board.parts[hi])
	var b6 := _ball(hc + Vector2(0, -50))
	game.score.begin_shot()
	_hit(b6, hi)
	var c0: int = game.score.combo
	await _phys(1)
	var held6: bool = bm.is_held(b6)
	await _phys(int(float(DB.def("hippo")["hold"]) * 120.0) + 4)
	# v5.0：河馬吐出速度 ≥950 會觸發音爆（裂變殘影球），殘影球繼續撞會再疊連擊，所以只驗「至少 +3」
	_check("hippo_spit", held6 and not bm.is_held(b6) and b6.linear_velocity.y < -650.0 and game.score.combo - c0 >= 3,
		"v=%s dcombo=%d" % [b6.linear_velocity, game.score.combo - c0])
	_kill(b6)

	for dn in dummies:
		dn.free()
	print("RESULT %s (%d fail)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit(1 if fails > 0 else 0)
