extends Node

# v4.46 起 動物動詞回歸測試（headless，ball_mgr 物理關掉，同一幀內同步檢查）：
#   godot --headless --fixed-fps 120 --path . "res://tests/verb_test.tscn"
#   flock_*   群居：同種越多點數越高、最多算 8 隻、移除會重算
#   thorn_*   帶刺：撞刺蝟帶 3 根刺；撞石頭一般球削 2、刀珠削 3；刺用完回到 1；帶刺撞碎 +30
#   grow_*    成長：每撞一次 +2、上限 3 倍、新盤面歸零
#   echo_*    模仿：沒碰過動物只有基本分；模仿犰狳補分；模仿孔雀倍率再乘一次；不能模仿鸚鵡

const DB = preload("res://scripts/v4/part_db.gd")
const BM = preload("res://scripts/v4/ball_mgr.gd")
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
	_test_herd()
	await _extra_tests()
	for d in dummies:
		d.free()
	print("RESULT %s (%d fail)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit(1 if fails > 0 else 0)


# 之後批次的測試接在這裡
func _extra_tests() -> void:
	_test_charge()
	_test_slide()
	_test_bar_collider()
	_test_roar()
	_test_peck()
	await _test_guide()


#   roar   獅子：連擊 +1（自己）＋吼叫 2 × 場上球數
func _test_roar() -> void:
	_reset()
	var li: int = board.place("lion", 6, land.x + 4, 0)
	var b := _ball()
	var b2 := _ball("basic", Vector2(200, 300))
	game.score.begin_shot()
	_hit(b, li)
	_check("roar", game.score.combo == 1 + 2 * 2, "combo=%d" % game.score.combo)
	_kill(b)
	_kill(b2)


#   peck   啄木鳥：撞到時順便削附近最近的石頭 1 點（遠的不削）
func _test_peck() -> void:
	_reset()
	var wi: int = board.place("woodpecker", 6, sky.x + 4, 0)
	var near: int = board.place_seed("stone", 9, sky.x + 4)
	var far: int = board.place_seed("stone", 22, sky.x + 4)
	var b := _ball()
	_hit(b, wi)
	_check("peck", int(board.parts[near]["hp"]) == 3 and int(board.parts[far]["hp"]) == 4,
		"near=%d far=%d" % [int(board.parts[near]["hp"]), int(board.parts[far]["hp"])])
	_kill(b)


#   charge_front / charge_back  犀牛：正面 120° 內撞上朝角的方向衝 650；背面撞不觸發、也不消耗效果
#   charge_any                  大象：任何方向撞上都朝象鼻（rot 90 → 右）甩 900
#   charge_seek                 蝙蝠：推向最近還沒碰過的動物
func _test_charge() -> void:
	_reset()
	var ri: int = board.place("rhino", 6, land.x + 4, 0)
	var rc: Vector2 = board.raw_center_of(board.parts[ri])
	var face := Vector2(1, 1).normalized()
	var b := _ball("basic", rc + face * 30.0)
	_hit(b, ri)
	_check("charge_front", b.linear_velocity.distance_to(face * 650.0 * BM.IMPULSE_SCALE) < 1.0, "v=%s" % b.linear_velocity)
	_kill(b)
	var b2 := _ball("basic", rc - face * 30.0)
	_hit(b2, ri)
	_check("charge_back", b2.linear_velocity.length() < 1.0 and not (b2.get_meta("used") as Dictionary).has(ri), "v=%s" % b2.linear_velocity)
	_kill(b2)
	var ei: int = board.place("elephant", 14, land.x + 4, 90)
	var ec: Vector2 = board.raw_center_of(board.parts[ei])
	var b3 := _ball("basic", ec + Vector2(-20, 40))
	_hit(b3, ei)
	_check("charge_any", b3.linear_velocity.distance_to(Vector2(900, 0) * BM.IMPULSE_SCALE) < 1.0, "v=%s" % b3.linear_velocity)
	_kill(b3)
	_reset()
	var bi: int = board.place("bat", 10, sky.x + 2, 0)
	var ai: int = board.place("armadillo", 20, land.x + 6, 0)
	board.place("armadillo", 2, land.y - 3, 0)
	var bc: Vector2 = board.raw_center_of(board.parts[bi])
	var b4 := _ball("basic", bc + Vector2(0, 40))
	_hit(b4, bi)
	var want: Vector2 = (board.raw_center_of(board.parts[ai]) - b4.position).normalized() * 620.0 * BM.IMPULSE_SCALE
	_check("charge_seek", b4.linear_velocity.distance_to(want) < 1.0, "v=%s want=%s" % [b4.linear_velocity, want])
	_kill(b4)


#   slide_dir  企鵝 rot 180：穿過的小豬方向轉成往左、速率不變
func _test_slide() -> void:
	_reset()
	var pi: int = board.place("penguin", 8, sea.x + 3, 180)
	var r: Rect2 = board.raw_rect_of(board.parts[pi])
	var b := _ball("basic", r.get_center())
	b.linear_velocity = Vector2(120, 480)
	var spd: float = b.linear_velocity.length()
	bm._apply_fields(b, board.fields())
	_check("slide_dir", b.linear_velocity.distance_to(Vector2(-spd, 0)) < 1.0, "v=%s" % b.linear_velocity)
	_kill(b)


#   bar_collider  長條動物的碰撞膠囊跟畫面同長（資料尺寸的 bar_half＋bar_r），45° 也一樣
func _test_bar_collider() -> void:
	var PG = load("res://scripts/v4/part_geom.gd")
	var ok := true
	var info := ""
	for id in ["turtle", "giraffe", "crab"]:
		for rot in [0, 45, 90]:
			_reset()
			var idx: int = board.place(String(id), 6, land.x + 4, rot)
			var sh: ConvexPolygonShape2D = (board.bodies[idx].get_child(0) as CollisionShape2D).shape
			var far := 0.0
			for q in sh.points:
				far = maxf(far, (q as Vector2).length())
			var d: Dictionary = DB.def(String(id))
			var want: float = PG.bar_half(d) + PG.bar_radius(d)
			if absf(far - want) > 0.5:
				ok = false
				info += "%s@%d far=%.1f want=%.1f " % [id, rot, far, want]
	_check("bar_collider", ok, info)


#   guide_slide  長頸鹿直放：碰到後凍結沿脖子滑到底，放出時往下、滑到底 +12 分（×連擊倍率）
func _test_guide() -> void:
	_reset()
	bm.set_physics_process(true)
	var gi: int = board.place("giraffe", 10, land.x + 2, 90)
	var gp: Dictionary = board.parts[gi]
	var gc: Vector2 = board.raw_center_of(gp)
	var b := _ball("basic", gc + Vector2(-30, -20))
	b.linear_velocity = Vector2(60, 300)
	b.gravity_scale = 0.0
	_hit(b, gi)
	var raw0 := float(b.get_meta("raw"))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var sliding: bool = b.freeze and (b.get_meta("gpath") as Array).size() > 0
	var x0: float = b.position.x
	for k in 80:
		await get_tree().physics_frame
		if not b.freeze:
			break
	var gain := float(b.get_meta("raw")) - raw0
	_check("guide_slide", sliding and not b.freeze and b.linear_velocity.y > 400.0 and absf(b.linear_velocity.x) < 1.0
		and gain >= 12.0 * 2.4 - 0.5 and absf(b.position.x - x0) < 0.5,
		"slid=%s v=%s gain=%.0f" % [sliding, b.linear_velocity, gain])
	_kill(b)
	bm.set_physics_process(false)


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
	var want := roundf((float(DB.def(String(board.parts[ids[0]]["id"]))["pts"]) + 4.0) * SC.HIT_SCALE)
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
	var grow_cap: float = float(DB.def("turtle")["pts"]) * (BM.GROW_MAX_MUL - 1.0)
	_check("grow_cap3x", is_equal_approx(float(tp.get("grow_add", 0.0)), grow_cap), "add=%s cap=%s" % [tp.get("grow_add"), grow_cap])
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
	var want := roundf(5.0 * cm * SC.HIT_SCALE) + roundf(float(DB.def("armadillo")["pts"]) * (cm + SC.COMBO_STEP) * SC.HIT_SCALE)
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


# v4.63 地盤（犰狳）：陸地夥伴（含自己、不含鐵樁／設施）滿 4 隻，接力 +1 → +2
func _test_herd() -> void:
	_reset()
	var ai: int = board.place("armadillo", 2, land.x + 2, 0)
	var others: Array = []
	for k in 2:
		others.append(board.place("hedgehog", 8 + k * 4, land.x + 2, 0))
	board.place_seed("stone", 22, land.x + 2)
	var pa: Dictionary = board.parts[ai]
	_check("herd_off3", int(pa.get("combo_add", 0)) == 0, "add=%s" % pa.get("combo_add"))
	game.score.begin_shot()
	game.score.hit(pa, DB.def("armadillo"))
	_check("herd_combo1", int(game.score.combo) == 1, "c=%d" % int(game.score.combo))
	others.append(board.place("rabbit", 16, land.x + 6, 0))
	_check("herd_on4", int(pa.get("combo_add", 0)) == 1, "add=%s" % pa.get("combo_add"))
	game.score.begin_shot()
	game.score.hit(pa, DB.def("armadillo"))
	_check("herd_combo2", int(game.score.combo) == 2, "c=%d" % int(game.score.combo))
	board.remove_idx(others[0])
	_check("herd_off_again", int(pa.get("combo_add", 0)) == 0, "add=%s" % pa.get("combo_add"))
	_check("herd_dp", DB.dp("armadillo") == 2 and DB.dp("elephant") == 4 and int(DB.def("elephant")["pts"]) == 10 and int(DB.def("elephant")["combo"]) == 2)
