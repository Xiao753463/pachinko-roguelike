extends Node

# v6.4 屋頂圓弧碰撞（headless，真的盤面＋真的小豬）
#   godot --headless --fixed-fps 120 --quit-after 4000 --path . "res://tests/roof_test.tscn"
#   驗：自由落體的球往上飛會撞到屋頂內壁、沿弧滑、絕不穿出外框；擦邊的角度也一樣

const G = preload("res://scripts/v4/geom.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")
const RIN := 296.5           # 球心可達最大半徑（跟 G.RAIL_R_PATH 一致）
const FRAME_IN := 321.0      # 外框內緣半徑（球心 296.5 + 球半徑 25）
const TOP := 95.5            # 球心貼在弧頂時的高度

var game: Node2D = null
var fails := 0


func _check(name: String, ok: bool, info: String = "") -> void:
	if not ok:
		fails += 1
	print("CHECK %s %s %s" % [name, "OK" if ok else "FAIL", info])


# 從 pos 以 vel 丟一顆球；maxr 只統計「屋頂高度（y<ARC_CY）」的幀，回傳 {maxr, miny, touch, lasty, gone}
func _fly(pos: Vector2, vel: Vector2, frames: int) -> Dictionary:
	game.board.reset()
	await get_tree().physics_frame
	var b: RigidBody2D = game.balls.spawn(pos, vel, BDB.tint("basic"), 0, {}, "basic")
	for c in b.body_entered.get_connections():
		b.body_entered.disconnect(c["callable"])
	var ctr := Vector2(G.ARC_CX, G.ARC_CY)
	var maxr := 0.0
	var miny := INF
	var lasty := pos.y
	var touch := false
	for f in frames:
		await get_tree().physics_frame
		if not is_instance_valid(b):
			break
		var r: float = b.position.distance_to(ctr)
		miny = minf(miny, b.position.y)
		if b.position.y < G.ARC_CY:
			maxr = maxf(maxr, r)
			if r >= RIN - 1.5:
				touch = true
		lasty = b.position.y
	var gone := not is_instance_valid(b)
	game.balls.balls.erase(b)
	if is_instance_valid(b):
		b.free()
	return {"maxr": maxr, "miny": miny, "touch": touch, "lasty": lasty, "gone": gone}


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame
	game.set_process(false)
	Engine.time_scale = 1.0
	var ctr := Vector2(G.ARC_CX, G.ARC_CY)
	print("ROOF r_in=%.1f frame_in=%.1f top=%.1f" % [RIN, FRAME_IN, TOP])

	# ① 正上方撞弧頂：撞到頂後沿著弧滑一下，再掉回盤面
	var a: Dictionary = await _fly(Vector2(ctr.x, 620), Vector2(0, -2100), 300)
	_check("apex_hit", a["touch"] and a["maxr"] <= FRAME_IN, "maxr=%.1f touch=%s" % [a["maxr"], a["touch"]])
	_check("apex_top", a["miny"] >= TOP - 14.0 and a["miny"] <= TOP + 40.0,
		"miny=%.1f 頂=%.1f" % [a["miny"], TOP])
	_check("apex_falls_back", a["lasty"] > 400.0, "lasty=%.1f" % a["lasty"])

	# ② 斜撞左上肩：往左上飛，撞弧後沿弧滑
	var b2: Dictionary = await _fly(Vector2(300, 760), Vector2(-1200, -2100), 300)
	_check("left_shoulder", b2["maxr"] <= FRAME_IN and b2["touch"],
		"maxr=%.1f miny=%.1f touch=%s" % [b2["maxr"], b2["miny"], b2["touch"]])

	# ③ 斜撞右上肩（對稱）
	var c3: Dictionary = await _fly(Vector2(470, 760), Vector2(1200, -2100), 300)
	_check("right_shoulder", c3["maxr"] <= FRAME_IN and c3["touch"],
		"maxr=%.1f miny=%.1f touch=%s" % [c3["maxr"], c3["miny"], c3["touch"]])

	# ④ 貼著左牆往上：不得鑽出機台左外框
	var d4: Dictionary = await _fly(Vector2(G.ARC_CX - RIN + 10.0, 900), Vector2(-60, -1900), 300)
	_check("hug_left_wall", d4["maxr"] <= FRAME_IN + 2.0, "maxr=%.1f miny=%.1f" % [d4["maxr"], d4["miny"]])

	# ⑤ 極速正面撞弧頂：一幀最多超出一點點，不能整顆穿過框（框厚 15）
	var e5: Dictionary = await _fly(Vector2(ctr.x, 620), Vector2(0, -3600), 300)
	_check("no_tunnel", e5["maxr"] <= FRAME_IN + 30.0 and e5["miny"] >= TOP - 30.0,
		"maxr=%.1f miny=%.1f" % [e5["maxr"], e5["miny"]])

	# ⑥ 正常發射走貼軌狀態機不受影響：滿力要從最左側出弧、y 要爬到弧頂附近
	game.board.reset()
	await get_tree().physics_frame
	var sp: RigidBody2D = game.balls.spawn(Vector2(G.RAIL_CH_X, G.LAUNCH_Y), Vector2.ZERO, BDB.tint("basic"), 0, {}, "basic")
	sp.freeze = true                 # 跟 game._launch 一樣：貼軌期間凍結剛體，位置由軌道決定
	sp.set_meta("lrail", {"st": "lane", "s": 0.0, "v": G.LAUNCH_V_MAX})
	var miny2 := INF
	var maxr2 := 0.0
	var exited := false
	for f in 300:
		await get_tree().physics_frame
		if not is_instance_valid(sp):
			break
		miny2 = minf(miny2, sp.position.y)
		if sp.has_meta("lrail_done"):
			exited = true
			if sp.position.y < G.ARC_CY:
				maxr2 = maxf(maxr2, sp.position.distance_to(ctr))
	_check("full_power_rail", exited and maxr2 <= FRAME_IN + 2.0 and miny2 <= TOP + 40.0,
		"maxr=%.1f miny=%.1f 出軌=%s" % [maxr2, miny2, exited])
	game.balls.balls.erase(sp)
	if is_instance_valid(sp):
		sp.free()

	# ⑦ 格子貼合：弧內壁以外的角落算「盤面外」，弧裡面照常放
	var bad: Array = []
	for cx in G.COLS:
		for cy in 12:
			if game.board.blocked_cell(cx, cy):
				bad.append(Vector2i(cx, cy))
	print("ROOF blocked_cells=%d %s" % [bad.size(), str(bad)])
	_check("roof_cell_count", bad.size() >= 4 and bad.size() <= 10, "n=%d" % bad.size())
	var chk_bad: Dictionary = game.board.place_check("sparrow", 0, 0, 1, 1, -1, 0, [], true)
	_check("roof_reject", String(chk_bad.get("reason", "")) == "roof", str(chk_bad.get("reason")))
	var chk_ok: Dictionary = game.board.place_check("sparrow", 4, 0, 1, 1, -1, 0, [], true)
	_check("roof_allow_inside", bool(chk_ok.get("ok", false)), str(chk_ok.get("reason")))

	print("ROOF RESULT %s (%d fail)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit()
