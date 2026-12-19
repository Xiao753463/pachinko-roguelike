extends Node

# v4.58 困住偵測回歸測試（headless，直接餵軌跡給 ball_mgr._stuck_check）：
#   godot --headless --fixed-fps 120 --path . "res://tests/stuck_test.tscn"
#   stuck_confined      3 秒都在 50 px 內打轉 → 判定困住
#   free_falling        3 秒往下掉 300 px → 不算困住
#   loop_bounce         原地上下彈 250 px、只撞同 1 隻動物 7 次 → 判定困住（象鼻朝上彈跳迴圈）
#   busy_board          上下彈但撞到 5 隻不同動物 → 不算困住（正常的熱鬧球路）
#   long_flight_ok      一路正常飛 20 秒（超過舊的 10 秒壽命）也不會被沒收
#   too_early           觀察不滿 3 秒不判斷

const G = preload("res://scripts/v4/geom.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")

var game: Node2D = null
var bm = null
var fails := 0


func _check(name: String, ok: bool, info: String = "") -> void:
	if not ok:
		fails += 1
	print("CHECK %s %s %s" % [name, "OK" if ok else "FAIL", info])


func _ball() -> RigidBody2D:
	var b: RigidBody2D = bm.spawn(Vector2(300, 400), Vector2.ZERO, BDB.tint("basic"), 0, {}, "basic")
	b.freeze = true
	return b


func _kill(b) -> void:
	if is_instance_valid(b):
		bm.balls.erase(b)
		b.free()


# 依 path(t) 餵 seconds 秒的軌跡；hits＝[[時間, 動物索引], ...]；回傳最後是否判定困住、以及中途是否曾判定
func _feed(path: Callable, seconds: float, hits: Array = []) -> Array:
	var b := _ball()
	var t := 0.0
	var dt := 1.0 / 120.0
	var any := false
	var last := false
	var hi := 0
	while t < seconds:
		t += dt
		b.position = path.call(t)
		b.set_meta("life", t)
		while hi < hits.size() and float(hits[hi][0]) <= t:
			var hl: Array = b.get_meta("hitlog", [])
			hl.append(Vector2(float(hits[hi][0]), float(hits[hi][1])))
			b.set_meta("hitlog", hl)
			hi += 1
		last = bm._stuck_check(b, t)
		any = any or last
	_kill(b)
	return [last, any]


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame
	bm = game.balls
	bm.set_physics_process(false)

	var r := _feed(func(t): return Vector2(300 + 25 * sin(t * 7.0), 400 + 25 * cos(t * 5.0)), 3.3)
	_check("stuck_confined", bool(r[0]))
	r = _feed(func(t): return Vector2(300, 300 + 100 * t), 3.3)
	_check("free_falling", not bool(r[1]))
	var loop_hits: Array = []
	for k in 7:
		loop_hits.append([0.4 + k * 0.4, 5])
	r = _feed(func(t): return Vector2(300, 500 - 125 * absf(sin(t * 4.0))), 3.3, loop_hits)
	_check("loop_bounce", bool(r[0]))
	var busy_hits: Array = []
	for k in 7:
		busy_hits.append([0.4 + k * 0.4, k % 5])
	r = _feed(func(t): return Vector2(300 + 60 * sin(t), 500 - 125 * absf(sin(t * 4.0))), 3.3, busy_hits)
	_check("busy_board", not bool(r[1]))
	# 20 秒在盤面上大範圍繞（被海豚、袋鼠一直送回上方），從不困住
	r = _feed(func(t): return Vector2(340 + 220 * sin(t * 0.9), 500 + 300 * sin(t * 1.3)), 20.0)
	_check("long_flight_ok", not bool(r[1]))
	r = _feed(func(t): return Vector2(300, 400), 2.5)
	_check("too_early", not bool(r[1]))

	print("RESULT %s" % ("OK (0 fail)" if fails == 0 else "FAIL (%d fail)" % fails))
	get_tree().quit()
