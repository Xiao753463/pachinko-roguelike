extends Node

# v4.79 彈回高度（headless，真的盤面＋真的小豬）：從動物正上方 500 px 放下，量第一次彈回多高
#   godot --headless --fixed-fps 120 --path . "res://tests/bounce_test.tscn"
#   水獺 0.55 → 60%、刺蝟 0.72 → 70%、青蛙 0.88 → 95%（容許 ±2%）；所有球種結果相同

const G = preload("res://scripts/v4/geom.gd")
const DB = preload("res://scripts/v4/part_db.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")
const DROP := 500.0
const WANT := {"otter": 0.60, "hedgehog": 0.70, "frog": 0.95}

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
	print("RESULT %s (%d fail)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit()
