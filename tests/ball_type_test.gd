extends Node

# v4.36 球種回歸測試（v4.41 起含物理一致、彩帶珠、福袋珠、節拍珠；headless）：
#   godot --headless --fixed-fps 120 --path . "res://tests/ball_type_test.tscn"
# 對每種特殊球在固定條件下直接觸發碰撞／每幀邏輯，斷言行為數值。
# ball_mgr 的 _physics_process 會被關掉，所有檢查都在同一幀內同步完成（分裂等延後行為才等一幀）。
# 機率型行為用固定的全域亂數種子跑多次，檢查比例落在容許範圍內。

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")

var game: Node2D = null
var bm = null
var fails := 0
var dummies: Array = []
var peg_idx := -1


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame
	bm = game.balls
	bm.set_physics_process(false)
	# 清掉起始釘，放一個一般圓釘當碰撞目標（eff = score，沒有零件效果）
	game.board.reset()
	game.coins.clear()
	peg_idx = game.board.place("hedgehog", 10, 20, 0)

	_test_physics()
	_test_blade()
	_test_beat()
	_test_mult()
	_test_lucky()
	await _test_hive()
	_test_confetti()
	_test_ember()
	_test_fuse()
	_test_spider()
	_test_coin()
	_test_settle()
	_test_bag()
	_test_data()
	await _test_copy_pocket()
	_test_relay()

	for d in dummies:
		d.free()
	print("RESULT %s (%d fail)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit(1 if fails > 0 else 0)


# ---------------------------------------------------------------------
func _check(name: String, ok: bool, info: String = "") -> void:
	if not ok:
		fails += 1
	print("CHECK %s %s %s" % [name, "OK" if ok else "FAIL", info])


func _ball(btype: String, pos := Vector2(360, 400), vel := Vector2.ZERO, splits := 0) -> RigidBody2D:
	var b: RigidBody2D = bm.spawn(pos, vel, BDB.tint(btype), splits, {}, btype)
	return b


func _kill(b) -> void:
	if is_instance_valid(b):
		bm.balls.erase(b)
		b.free()


func _dummy(meta: String, idx: int) -> Node:
	var n := Node.new()
	n.set_meta(meta, idx)
	dummies.append(n)
	return n


func _hit(b: RigidBody2D, idx: int) -> void:
	bm._on_body(_dummy("pi", idx), b)


func _reset_score() -> void:
	game.score.begin_shot()
	# v4.56 底部格子倍率：結算基準測試一律用 ×1（格子倍率另外在 slot_mul 測）
	game.board.slot_muls = []


func _near(a: float, b: float, eps := 0.01) -> bool:
	return absf(a - b) <= eps


# ---------------------------------------------------------------------
func _test_blade() -> void:
	# （v4.38 路障系統已刪除，只剩起始釘的削耐久）
	# 起始釘耐久 4：刀珠 -2、一般 -1
	var si: int = game.board.place_seed("stone", 3, 30)
	var sp: Dictionary = game.board.parts[si]
	var b3 := _ball("blade")
	_hit(b3, si)
	_check("blade_peg", int(sp["hp"]) == 2, "hp=%d" % int(sp["hp"]))
	_kill(b3)
	var b4 := _ball("basic")
	_hit(b4, si)
	_check("basic_peg", int(sp["hp"]) == 1, "hp=%d" % int(sp["hp"]))
	_kill(b4)


# v4.41：所有球種質量、物理材質一致（速度與彈性只由零件決定）
# v4.69 起例外：球種可以用資料裡的 mass 覆寫手感（基本珠＝圓仔改成 0.72，更輕）
func _test_physics() -> void:
	var ok := true
	var info := ""
	for id in BDB.SPECIALS:
		var b := _ball(String(id))
		if not _near(b.mass, 0.70, 0.0001) or b.physics_material_override != null:
			ok = false
			info += "%s(m=%.2f) " % [id, b.mass]
		_kill(b)
	_check("physics_uniform", ok, info)
	# 外部註冊的球種就算帶 mass／mat_bounce／bounce／friction 也被忽略
	BDB.register("t_heavy", {"name": "測試重", "r": 30.0, "mass": 3.0, "mat_bounce": 1.0, "bounce": 1.0, "friction": 0.0, "eff": ""})
	var bh := _ball("t_heavy")
	_check("physics_ignore_data", _near(bh.mass, 0.70, 0.0001) and bh.physics_material_override == null, "m=%.2f" % bh.mass)
	_kill(bh)
	BDB.unregister("t_heavy")


func _test_beat() -> void:
	# 節拍珠：撞 1 連擊的圓釘 → 連擊 2；速度不變
	_reset_score()
	var ctr: Vector2 = game.board.center_of(game.board.parts[peg_idx])
	var pc := int(DB.def("hedgehog")["combo"])
	var b := _ball("beat", ctr + Vector2(0, -60))
	_hit(b, peg_idx)
	_check("beat_combo", game.score.combo == pc + 1, "combo=%d" % game.score.combo)
	_check("beat_no_push", b.linear_velocity.length() < 0.5, str(b.linear_velocity))
	_kill(b)
	_reset_score()
	var b2 := _ball("basic", ctr + Vector2(0, -60))
	_hit(b2, peg_idx)
	_check("basic_combo", game.score.combo == pc, "combo=%d" % game.score.combo)
	_check("basic_no_push", b2.linear_velocity.length() < 0.5, str(b2.linear_velocity))
	_kill(b2)


func _test_mult() -> void:
	_reset_score()
	var b := _ball("mult")
	_hit(b, peg_idx)
	var pts := float(DB.def("hedgehog")["pts"])
	var want_raw := roundf(pts * 1.0 * 1.0 * 2.4) * 0.7
	_check("mult_gain", _near(float(b.get_meta("raw")), want_raw), "raw=%.2f want=%.2f" % [float(b.get_meta("raw")), want_raw])
	_check("mult_step", _near(game.score.ball_mult, 1.06, 0.0001), "mult=%.4f" % game.score.ball_mult)
	_kill(b)
	# v5.0：拿掉 ×2.2 上限，倍率一路乘上去（改成驗「真的超過 2.2」）
	_reset_score()
	game.score.ball_mult = 2.15
	var b2 := _ball("mult")
	_hit(b2, peg_idx)
	_check("mult_cap", game.score.ball_mult > 2.2, "mult=%.4f" % game.score.ball_mult)
	_kill(b2)


func _test_lucky() -> void:
	seed(4242)
	var n := 2000
	var trig := 0
	var pts := 0
	var cmb := 0
	var mul := 0
	var gain := roundf(float(DB.def("hedgehog")["pts"]) * 2.4)
	for i in n:
		_reset_score()
		var b := _ball("lucky")
		_hit(b, peg_idx)
		var raw := float(b.get_meta("raw"))
		if raw > gain + 1.0:
			pts += 1
			if pts == 1:
				_check("lucky_pts_value", _near(raw - gain, 60.0), "")
		elif game.score.combo > int(DB.def("hedgehog")["combo"]):
			cmb += 1
		elif game.score.ball_mult > 1.0001:
			mul += 1
			if mul == 1:
				_check("lucky_mult_value", _near(game.score.ball_mult, 1.05, 0.0001), "")
		_kill(b)
	trig = pts + cmb + mul
	var rate := float(trig) / float(n)
	_check("lucky_rate", rate > 0.08 and rate < 0.12, "rate=%.3f pts=%d combo=%d mult=%d" % [rate, pts, cmb, mul])
	_check("lucky_split", trig > 0 and float(pts) / trig > 0.30 and float(pts) / trig < 0.50
		and float(cmb) / trig > 0.25 and float(cmb) / trig < 0.45, "")


func _test_hive() -> void:
	seed(777)
	var n := 160
	var split := 0
	for i in n:
		_reset_score()
		var b := _ball("hive")
		_hit(b, peg_idx)
		await get_tree().process_frame
		if bm.alive_count() > 1:
			split += 1
			# 分身繼承球種
			for c in bm.balls:
				if is_instance_valid(c) and c != b and i < 3:
					_check("hive_child_type", String(c.get_meta("btype")) == "hive" and int(c.get_meta("splits")) == 1, "")
		bm.clear_all()
		await get_tree().process_frame
	var rate := float(split) / float(n)
	_check("hive_rate", rate > 0.33 and rate < 0.57, "rate=%.3f" % rate)
	# 第 2 層不再分裂
	var deep := 0
	for i in 40:
		var b2 := _ball("hive", Vector2(360, 400), Vector2.ZERO, 2)
		_hit(b2, peg_idx)
		await get_tree().process_frame
		if bm.alive_count() > 1:
			deep += 1
		bm.clear_all()
		await get_tree().process_frame
	_check("hive_depth_cap", deep == 0, "deep=%d" % deep)


func _marks_test(kind: String, pts: float, combo: int, life: float) -> void:
	var arr: Array = game.get(kind + "_marks")
	arr.clear()
	var dropper := _ball(kind, Vector2(300, 500))
	bm._drop_mark(dropper)
	_check(kind + "_drop", arr.size() == 1 and _near(float(arr[0]["life"]), life), "n=%d" % arr.size())
	# 同一點不重複留（間距內）
	bm._drop_mark(dropper)
	_check(kind + "_gap", arr.size() == 1, "n=%d" % arr.size())
	# 留痕的球自己不吃
	bm._apply_marks(dropper)
	_check(kind + "_immune", not bool(arr[0]["used"]), "")
	_kill(dropper)
	# 其他球吃到：加分、加連擊，速度大小與方向完全不變
	_reset_score()
	var b := _ball("basic", Vector2(300, 500), Vector2(100, 0))
	bm._apply_marks(b)
	_check(kind + "_used", bool(arr[0]["used"]), "")
	_check(kind + "_pts", _near(float(b.get_meta("raw")), pts), "raw=%.2f" % float(b.get_meta("raw")))
	_check(kind + "_combo", game.score.combo == combo, "combo=%d" % game.score.combo)
	_check(kind + "_speed", _near(b.linear_velocity.x, 100.0, 0.01) and _near(b.linear_velocity.y, 0.0, 0.01), str(b.linear_velocity))
	# 用過就不再生效
	_reset_score()
	bm._apply_marks(b)
	_check(kind + "_once", _near(float(b.get_meta("raw")), pts) and game.score.combo == 0, "")
	_kill(b)
	arr.clear()


func _test_confetti() -> void:
	_marks_test("confetti", 30.0, 0, 26.0)


func _test_ember() -> void:
	_marks_test("ember", 0.0, 2, 8.0)


func _test_fuse() -> void:
	seed(31)
	_reset_score()
	var b := _ball("fuse", Vector2(360, 600), Vector2(50, 50))
	bm._type_step(b, 1.0)
	_check("fuse_wait", _near(b.linear_velocity.x, 50.0, 0.5), str(b.linear_velocity))
	bm._type_step(b, 0.7)
	var v: Vector2 = b.linear_velocity
	_check("fuse_burst", absf(v.x) <= 360.0 * G.BALL_SPEED and v.y >= -900.0 * G.BALL_SPEED and v.y <= -560.0 * G.BALL_SPEED and game.score.combo == 2, str(v))
	b.linear_velocity = Vector2(10, 10)
	bm._type_step(b, 5.0)
	_check("fuse_once", _near(b.linear_velocity.x, 10.0, 0.5), str(b.linear_velocity))
	_kill(b)


func _test_spider() -> void:
	var b := _ball("spider", Vector2(360, 600), Vector2(100, 0))
	var ok: bool = bm.web_pull(Vector2(360, 300))
	var v: Vector2 = b.linear_velocity
	_check("spider_pull", ok and _near(v.x, 0.0, 0.5) and _near(v.y, -820.0 * G.BALL_SPEED, 0.5), str(v))
	_check("spider_once", not bm.web_pull(Vector2(0, 0)), "")
	_kill(b)
	var b2 := _ball("basic", Vector2(360, 600), Vector2(100, 0))
	_check("spider_basic_no", not bm.web_pull(Vector2(360, 300)), "")
	_kill(b2)


func _test_coin() -> void:
	game.coins.clear()
	var before: int = game.coin_total
	game.coins.append({"p": Vector2(200, 500), "val": 3, "taken": false, "ph": 0.0, "big": false, "cell": Vector2i(0, 0)})
	var b := _ball("coin", Vector2(200, 500))
	game._collect_coins()
	_check("coin_pickup_x2", game.coin_total - before == 6, "got=%d" % (game.coin_total - before))
	_kill(b)
	game.coins.clear()
	before = game.coin_total
	game.coins.append({"p": Vector2(200, 500), "val": 3, "taken": false, "ph": 0.0, "big": false, "cell": Vector2i(0, 0)})
	var b2 := _ball("basic", Vector2(200, 500))
	game._collect_coins()
	_check("basic_pickup_x1", game.coin_total - before == 3, "got=%d" % (game.coin_total - before))
	_kill(b2)
	game.coins.clear()


# 資料驅動：預設值、執行期註冊的球種、未知 eff
func _test_data() -> void:
	_check("unknown_id_basic", String(BDB.def("no_such_ball")["name"]) == String(BDB.TYPES["basic"]["name"]), "")
	_check("param_default", int(BDB.param("basic", "hit_combo", 123)) == 123, "")
	_check("param_value", int(BDB.param("beat", "hit_combo", 0)) == 1, "")

	var ctr: Vector2 = game.board.center_of(game.board.parts[peg_idx])
	BDB.register("t_beat", {"name": "測試節拍", "r": 24.0, "eff": "beat", "hit_combo": 3})
	_reset_score()
	var b := _ball("t_beat", ctr + Vector2(0, -60))
	_hit(b, peg_idx)
	_check("custom_beat_combo", game.score.combo == int(DB.def("hedgehog")["combo"]) + 3, "combo=%d" % game.score.combo)
	_kill(b)
	BDB.unregister("t_beat")

	BDB.register("t_odd", {"name": "測試怪", "r": 25.0, "eff": "wobble"})
	_reset_score()
	var b2 := _ball("t_odd", ctr + Vector2(0, -60))
	_hit(b2, peg_idx)
	bm._apply_marks(b2)
	bm._type_step(b2, 5.0)
	bm._drop_mark(b2)
	_check("unknown_eff_inert", b2.linear_velocity.length() < 0.5 and game.score.ball_mult == 1.0, str(b2.linear_velocity))
	_kill(b2)
	BDB.unregister("t_odd")

	# peg_chip 沒填 → 起始釘每次削 1
	BDB.register("t_chip", {"name": "測試削", "r": 25.0, "eff": ""})
	var si: int = game.board.place_seed("stone", 5, 32)
	var b4 := _ball("t_chip")
	_hit(b4, si)
	_check("custom_chip_peg_default", int(game.board.parts[si]["hp"]) == 3, "hp=%d" % int(game.board.parts[si]["hp"]))
	_kill(b4)
	BDB.unregister("t_chip")


# 福袋珠：進洞時洞口點數 ×3、洞口倍率 +0.5；沒進洞同基本珠
func _bag_in(hole: String) -> float:
	var fp: Vector2i = game.board.foot(hole, 0)
	var pi: int = game.board.place(hole, 4, G.ROWS - fp.y, 0)
	var px: float = game.board.raw_center_of(game.board.parts[pi]).x
	_reset_score()
	var b := _ball("bag", Vector2(px, 900))
	# v5.0：洞口有「回場」次數（蛤蜊 1、鯨魚 2），先讓它吐完，最後一次才真的進站計分
	var lim := int(DB.def(hole).get("reentry", 0))
	for k in lim:
		bm._settle(b, bm.SETTLE_LANDED)
		if is_instance_valid(b):
			b.position = Vector2(px, 900.0)
			b.set_meta("settled", false)
	if is_instance_valid(b):
		bm._settle(b, bm.SETTLE_LANDED)
	var t := float(game.score.hype_pool)
	bm.clear_all()
	game.board.remove_idx(pi)
	return t


func _test_bag() -> void:
	var t := _bag_in("clam")
	_check("bag_hole", _near(t, 510.0), "total=%.3f" % t)
	t = _bag_in("whale")
	# v4.56 鯨魚 +260、×2.5：(70 + 260×3) × (2.5 + 0.5) = 2550（舊版 +160、×2 是 1375）
	_check("bag_gold", _near(t, 2550.0), "total=%.3f" % t)
	t = _settle_total("bag", 0.0, 0, 0, 1.0)
	_check("bag_no_pocket", _near(t, 70.0), "total=%.3f" % t)


# 複製洞：分身繼承來源球種
func _test_copy_pocket() -> void:
	bm.clear_all()
	await get_tree().process_frame
	var fp: Vector2i = game.board.foot("starfish", 0)
	var pi: int = game.board.place("starfish", 4, G.ROWS - fp.y, 0)
	var px: float = game.board.raw_center_of(game.board.parts[pi]).x
	_reset_score()
	var b := _ball("coin", Vector2(px, 900))
	bm._settle(b, bm.SETTLE_LANDED)
	await get_tree().process_frame
	var child = null
	for c in bm.balls:
		if is_instance_valid(c) and not bool(c.get_meta("settled")):
			child = c
	_check("copy_pocket_spawn", child != null, "")
	if child != null:
		_check("copy_pocket_type", String(child.get_meta("btype")) == "coin" and int(child.get_meta("splits")) == 1,
			"btype=%s splits=%d" % [String(child.get_meta("btype")), int(child.get_meta("splits"))])
	bm.clear_all()
	game.board.remove_idx(pi)


# 接力 × 聲勢 ＝ 分數
func _test_relay() -> void:
	var sc = game.score
	# 有效接力：下限 1、沒有上限
	_reset_score()
	_check("relay_floor", sc.relay() == 1 and _near(sc.shot_score(100.0), 100.0), "relay=%d" % sc.relay())
	sc.combo = 7
	_check("relay_mid", sc.relay() == 7 and _near(sc.shot_score(100.0), 700.0), "relay=%d" % sc.relay())
	for c in [32, 41, 90, 250]:
		sc.combo = c
		_check("relay_nocap_%d" % c, sc.relay() == c and _near(sc.shot_score(10.0), 10.0 * c), "relay=%d" % sc.relay())
	_check("hud_nocap", int(bm.shot_state()["relay"]) == 250, str(bm.shot_state()))
	# 撞擊只加聲勢：接力多少都一樣
	var raws: Array = []
	for c in [0, 30]:
		_reset_score()
		sc.combo = c
		var bh := _ball("basic")
		_hit(bh, peg_idx)
		raws.append(float(bh.get_meta("raw")))
		_kill(bh)
	_check("hit_no_relay", raws[0] > 0.0 and _near(raws[0], raws[1]), str(raws))
	# 多隻小豬共用聲勢池：70＋(70+100)×0.45，沒進站那隻 0；先進站的也用最後的接力
	_reset_score()
	sc.combo = 2
	var b1 := _ball("basic", Vector2(120, 600))
	var b2 := _ball("basic", Vector2(120, 600), Vector2.ZERO, 1)
	b2.set_meta("raw", 100.0)
	var b3 := _ball("basic", Vector2(120, 600))
	b3.set_meta("raw", 500.0)
	var st: Dictionary = bm.shot_state()
	_check("hud_live", int(st["relay"]) == 2 and _near(st["banked"], 0.0) and _near(st["hype"], 716.5) and _near(st["total"], 1433.0), str(st))
	bm._settle(b1, bm.SETTLE_LANDED)
	sc.combo = 10
	bm._settle(b3, "出界")
	st = bm.shot_state()
	_check("hud_partial", _near(st["banked"], 70.0) and _near(st["hype"], 146.5) and _near(st["total"], 1465.0), str(st))
	bm._settle(b2, bm.SETTLE_LANDED)
	_check("pool_shared", _near(sc.hype_pool, 146.5) and _near(sc.shot_score(sc.hype_pool), 1465.0), "pool=%.2f" % sc.hype_pool)
	# HUD 即時值＝實際入帳（含魔王關管理費）；落地前後都一樣
	game.level = 1
	game.target = 1e9
	game.balls_max = 5
	for tax in [1.0, 0.85]:
		game.score_tax = tax
		game.ball_index = 0
		_reset_score()
		sc.combo = 12
		sc.ball_mult = 1.3
		var bt := _ball("coin", Vector2(120, 600))
		bt.set_meta("raw", 33.0)
		bt.set_meta("hits", 4)
		var fly: float = game._live_shot()
		bm._settle(bt, bm.SETTLE_LANDED)
		var landed: float = game._live_shot()
		var before: float = game.level_score
		game._after_shot()
		var got: float = game.level_score - before
		_check("hud_eq_final_%.2f" % tax, _near(fly, got) and _near(landed, got) and got > 0.0 and _near(float(game.ball_scores.back()), got),
			"fly=%.1f landed=%.1f got=%.1f" % [fly, landed, got])
	game.score_tax = 1.0
	# 電鰻：(70+140)×1.5＝315，進站 +6 接力也算到自己
	var fp: Vector2i = game.board.foot("eel", 0)
	var pi: int = game.board.place("eel", 4, G.ROWS - fp.y, 0)
	_reset_score()
	sc.combo = 4
	var be := _ball("basic", Vector2(game.board.raw_center_of(game.board.parts[pi]).x, 900))
	# 電鰻每球會「跳電逃脫」1 次，所以要先讓它逃一次，第二次才進站計分
	var ex: float = game.board.raw_center_of(game.board.parts[pi]).x
	bm._settle(be, bm.SETTLE_LANDED)
	be.position = Vector2(ex, 900.0)
	be.set_meta("settled", false)
	bm._settle(be, bm.SETTLE_LANDED)
	_check("eel_self", sc.combo >= 10 and _near(sc.hype_pool, 315.0) and _near(sc.shot_score(sc.hype_pool), float(sc.relay()) * 315.0),
		"combo=%d pool=%.1f" % [sc.combo, sc.hype_pool])
	game.board.remove_idx(pi)


func _settle_total(btype: String, raw: float, hits: int, splits: int, mult: float) -> float:
	_reset_score()
	game.score.ball_mult = mult
	var b := _ball(btype, Vector2(120, 600), Vector2.ZERO, splits)
	b.set_meta("raw", raw)
	b.set_meta("hits", hits)
	bm._settle(b, bm.SETTLE_LANDED)
	return float(game.score.hype_pool)


func _test_settle() -> void:
	var t := _settle_total("coin", 0.0, 0, 0, 1.0)
	_check("coin_settle_x2", _near(t, 140.0), "total=%.3f" % t)
	t = _settle_total("basic", 100.0, 5, 1, 1.0)
	_check("split1_settle", _near(t, 85.95), "total=%.3f" % t)
	t = _settle_total("basic", 0.0, 0, 2, 1.0)
	_check("split2_settle", _near(t, 14.175), "total=%.3f" % t)
	# v4.56：底部格子倍率乘在落地分上（沒有終點站動物時）
	_reset_score()
	game.board.slot_muls = [0.25, 0.5, 1.0, 2.0, 5.0, 1.0, 1.0, 1.0, 1.0, 1.0]
	var sw: float = (G.FX1 - G.FX0) / float(G.LAND_CELLS)
	var bs := _ball("basic", Vector2(G.FX0 + sw * 4.5, 600))
	bs.set_meta("raw", 0.0)
	bs.set_meta("hits", 0)
	bm._settle(bs, bm.SETTLE_LANDED)
	_check("slot_mul_x5", _near(float(game.score.hype_pool), 350.0), "total=%.3f" % float(game.score.hype_pool))
	game.board.slot_muls = []
	# v4.50：沒落進底部終點站（出界／卡住）一律 0 分
	for why in ["出界", "停止"]:
		_reset_score()
		var bm0 := _ball("basic", Vector2(120, 600))
		bm0.set_meta("raw", 300.0)
		bm0.set_meta("hits", 12)
		bm._settle(bm0, why)
		_check("miss_zero_" + why, _near(float(game.score.hype_pool), 0.0), "total=%.3f" % float(game.score.hype_pool))
	# 飛行中即時分數 = 同條件下落在無洞口位置的落地分數
	_reset_score()
	game.score.ball_mult = 1.5
	var b := _ball("basic", Vector2(120, 600))
	b.set_meta("raw", 200.0)
	b.set_meta("hits", 10)
	var live: float = game._live_shot()
	_check("live_preview", _near(live, 468.0), "live=%.3f" % live)
	bm._settle(b, bm.SETTLE_LANDED)
	_check("live_eq_settle", _near(live, float(game.score.hype_pool)), "settle=%.3f" % float(game.score.hype_pool))
	for bt in ["coin", "hive"]:
		_reset_score()
		var b2 := _ball(bt, Vector2(120, 600), Vector2.ZERO, 1)
		b2.set_meta("raw", 50.0)
		b2.set_meta("hits", 3)
		var lv: float = bm.live_hype()
		bm._settle(b2, bm.SETTLE_LANDED)
		_check("live_eq_settle_" + bt, _near(lv, float(game.score.hype_pool)), "live=%.3f settle=%.3f" % [lv, float(game.score.hype_pool)])
