extends Node

# v4.46 起 動物動詞回歸測試（headless，ball_mgr 物理關掉，同一幀內同步檢查）：
#   godot --headless --fixed-fps 120 --path . "res://tests/verb_test.tscn"
#   flock_*   群居：同種越多點數越高、最多算 8 隻、移除會重算
#   thorn_*   帶刺：撞刺蝟帶 3 根刺；撞石頭一般球削 2、刀珠削 3；刺用完回到 1；帶刺撞碎 +30
#   grow_*    成長：每撞一次 +2、上限 3 倍、新盤面歸零
#   echo_*    模仿：沒碰過動物只有基本分；模仿犰狳補分；模仿孔雀倍率再乘一次；不能模仿鸚鵡

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")
const SC = preload("res://scripts/v4/score_mgr.gd")

var game: Node2D = null
var bm = null
var board = null
var fails := 0
var dummies: Array = []
var sky: Vector2i
var land: Vector2i
var sea: Vector2i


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
	# 冷卻 110 ms：同一顆球連撞同一隻要清掉 last_hit
	b.set_meta("last_hit", {})
	bm._on_body(_dummy(idx), b)


func _ball(btype := "basic", pos := Vector2(360, 400)) -> RigidBody2D:
	return bm.spawn(pos, Vector2.ZERO, BDB.tint(btype), 0, {}, btype)


func _kill(b) -> void:
	if is_instance_valid(b):
		bm.balls.erase(b)
		b.free()


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame
	bm = game.balls
	bm.set_physics_process(false)
	board = game.board
	sky = DB.region_rows_of("sky")
	land = DB.region_rows_of("land")
	sea = DB.region_rows_of("sea")
	_test_flock()
	_test_thorn()
	_test_grow()
	_test_echo()
	await _extra_tests()
	for d in dummies:
		d.free()
	print("RESULT %s (%d fail)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit(1 if fails > 0 else 0)


# 之後批次的測試接在這裡
func _extra_tests() -> void:
	await get_tree().process_frame


func _reset() -> void:
	board.reset()
	game.coins.clear()
	game.score.begin_shot()


func _test_flock() -> void:
	_reset()
	var ids: Array = []
	for k in 10:
		ids.append(board.place("sparrow", 2 + (k % 5) * 3, sky.x + 1 + int(k / 5) * 3, 0))
	var p0: Dictionary = board.parts[ids[0]]
	_check("flock_cap8", is_equal_approx(float(p0.get("flock_add", 0.0)), 2.0 * 7.0), "add=%s" % p0.get("flock_add"))
	for k in range(9, 2, -1):
		board.remove_idx(ids[k])
	_check("flock_recount", is_equal_approx(float(p0.get("flock_add", 0.0)), 4.0), "add=%s" % p0.get("flock_add"))
	var b := _ball()
	game.score.begin_shot()
	_hit(b, ids[0])
	var want := roundf((5.0 + 4.0) * SC.HIT_SCALE)
	_check("flock_hit_pts", is_equal_approx(float(b.get_meta("raw")), want), "raw=%.0f want=%.0f" % [float(b.get_meta("raw")), want])
	_kill(b)


func _test_thorn() -> void:
	_reset()
	var hi: int = board.place("hedgehog", 4, land.x + 2, 0)
	var b := _ball()
	_hit(b, hi)
	_check("thorn_get", int(b.get_meta("thorns")) == 3, "n=%d" % int(b.get_meta("thorns")))
	var s1: int = board.place_seed("stone", 10, land.x + 8)
	_hit(b, s1)
	_check("thorn_chip2", int(board.parts[s1]["hp"]) == 2 and int(b.get_meta("thorns")) == 2, "hp=%d" % int(board.parts[s1]["hp"]))
	var raw0 := float(b.get_meta("raw"))
	_hit(b, s1)
	_check("thorn_break_bonus", not board.alive(board.parts[s1]) and float(b.get_meta("raw")) - raw0 > 30.0 - 0.1,
		"gain=%.0f" % (float(b.get_meta("raw")) - raw0))
	var s2: int = board.place_seed("stone", 14, land.x + 8)
	_hit(b, s2)   # 最後一根刺
	_hit(b, s2)   # 刺用完：一般球削 1
	_check("thorn_used_up", int(b.get_meta("thorns")) == 0 and int(board.parts[s2]["hp"]) == 1, "hp=%d" % int(board.parts[s2]["hp"]))
	_kill(b)
	var bb := _ball("blade")
	_hit(bb, hi)
	var s3: int = board.place_seed("stone", 18, land.x + 8)
	_hit(bb, s3)
	_check("thorn_blade3", int(board.parts[s3]["hp"]) == 1, "hp=%d" % int(board.parts[s3]["hp"]))
	_kill(bb)


func _test_grow() -> void:
	_reset()
	var ti: int = board.place("turtle", 4, land.x + 4, 0)
	var tp: Dictionary = board.parts[ti]
	var b := _ball()
	_hit(b, ti)
	_check("grow_step", is_equal_approx(float(tp.get("grow_add", 0.0)), 2.0), "add=%s" % tp.get("grow_add"))
	for k in 10:
		_hit(b, ti)
	_check("grow_cap3x", is_equal_approx(float(tp.get("grow_add", 0.0)), 12.0), "add=%s" % tp.get("grow_add"))
	_kill(b)
	_reset()
	var t2: int = board.place("turtle", 4, land.x + 4, 0)
	_check("grow_reset", float(board.parts[t2].get("grow_add", 0.0)) == 0.0, "")


func _test_echo() -> void:
	_reset()
	var pi: int = board.place("parrot", 4, sky.x + 2, 0)
	var b := _ball()
	_hit(b, pi)
	var base := roundf(5.0 * SC.HIT_SCALE)
	_check("echo_nothing", is_equal_approx(float(b.get_meta("raw")), base), "raw=%.0f" % float(b.get_meta("raw")))
	_kill(b)
	# 犰狳 → 鸚鵡：多拿一次犰狳的分數
	_reset()
	pi = board.place("parrot", 4, sky.x + 2, 0)
	var ai: int = board.place("armadillo", 4, land.x + 2, 0)
	var b2 := _ball()
	_hit(b2, ai)
	var r1 := float(b2.get_meta("raw"))
	var cm: float = game.score.combo_mul()
	_hit(b2, pi)
	# 鸚鵡自己的分用撞前連擊；模仿的分用鸚鵡加完連擊後的倍率
	var want := roundf(5.0 * cm * SC.HIT_SCALE) + roundf(13.0 * (cm + SC.COMBO_STEP) * SC.HIT_SCALE)
	_check("echo_armadillo", is_equal_approx(float(b2.get_meta("raw")) - r1, want),
		"gain=%.0f want=%.0f" % [float(b2.get_meta("raw")) - r1, want])
	_kill(b2)
	# 孔雀 → 鸚鵡：倍率再乘一次
	_reset()
	pi = board.place("parrot", 4, sky.x + 2, 0)
	var ki: int = board.place("peacock", 12, sky.x + 2, 0)
	var b3 := _ball()
	_hit(b3, ki)
	_hit(b3, pi)
	var ms := float(DB.def("peacock")["mult_step"])
	_check("echo_mult", is_equal_approx(game.score.ball_mult, ms * ms), "mult=%.3f" % game.score.ball_mult)
	_kill(b3)
	# 鸚鵡 → 鸚鵡：不能模仿模仿
	_reset()
	var p1: int = board.place("parrot", 4, sky.x + 2, 0)
	var p2: int = board.place("parrot", 12, sky.x + 2, 0)
	var b4 := _ball()
	_hit(b4, p1)
	_hit(b4, p2)
	_check("echo_not_echo", is_equal_approx(float(b4.get_meta("raw")), base + roundf(5.0 * (1.0 + SC.COMBO_STEP) * SC.HIT_SCALE)),
		"raw=%.0f" % float(b4.get_meta("raw")))
	_kill(b4)
