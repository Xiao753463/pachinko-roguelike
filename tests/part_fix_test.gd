extends Node

# v4.38 零件落差修正回歸測試（headless）：
#   capsule_x_<id>_<rot>   機械零件的膠囊沿本體 X 軸（跟畫出來的葉片同方向）
#   wheel_len_45           轉盤 45 度的膠囊長度跟 0 度相同（不隨佔格框變長）
#   arc_45_match           弧形板 45 度的碰撞外緣等於繪製外緣
#   foot_circle_45         圓釘／得分靶斜擺時佔格等於資料尺寸
#   foot_rect              長條板佔格 0 度 5×2、90 度 2×5（緊湊框，維持原樣）
#   spin_parity            旋轉方向＝資料 spin × 位置奇偶（轉盤和舊版一樣：偶數格順轉）
#   field_combo_<id>       加速道／減速帶／倍率帶的連擊等於資料 combo
#   deck_reseed            同一個種子 reseed 兩次，洗出來的牌序相同
#   level_hand_repro       同流派開兩次新局，第 1 關手牌相同（_start_level 會 reseed）

const DB = preload("res://scripts/v4/part_db.gd")
const PG = preload("res://scripts/v4/part_geom.gd")
const DeckScript = preload("res://scripts/v4/deck_mgr.gd")

var game: Node2D = null
var fails := 0


func _check(name: String, ok: bool, info: String = "") -> void:
	if not ok:
		fails += 1
	print("CHECK %s %s %s" % [name, "OK" if ok else "FAIL", info])


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame
	var board = game.board

	# ---- 機械零件膠囊方向與長度 ----
	for id in ["hummingbird", "hamster"]:  # v4.45 猴子改成接住再丟（徽章），換倉鼠測轉盤
		for rot in [0, 45, 90, 180]:
			board.reset()
			var idx: int = board.place(id, 6, 10, rot)
			var body = board.bodies[idx]
			var cs: CollisionShape2D = body.get_child(0)
			# 膠囊沿本地 Y 軸；轉到世界後的長軸方向，要跟「本體角度下的 X 軸」（繪製方向）平行
			var axis := Vector2(0, 1).rotated(body.rotation + cs.rotation)
			var drawn := Vector2(1, 0).rotated(body.rotation)
			_check("capsule_x_%s_%d" % [id, rot], absf(axis.dot(drawn)) > 0.999,
				"dot=%.3f" % axis.dot(drawn))
	board.reset()
	var w0: int = board.place("hamster", 6, 10, 0)
	var h0: float = (board.bodies[w0].get_child(0).shape as CapsuleShape2D).height
	board.reset()
	var w45: int = board.place("hamster", 6, 10, 45)
	var h45: float = (board.bodies[w45].get_child(0).shape as CapsuleShape2D).height
	_check("wheel_len_45", absf(h0 - h45) < 0.01, "h0=%.1f h45=%.1f" % [h0, h45])

	# ---- 弧形板 ----
	var ad: Dictionary = DB.def("snake")
	var sl: PackedVector2Array = PG.arc_slices(ad, 45, 4)[0]
	var dr: Dictionary = PG.arc_points(ad, Vector2.ZERO, 45, 12)
	var r_col := sl[0].length()
	var r_draw := (dr["outer"][0] as Vector2).length()
	_check("arc_45_match", absf(r_col - r_draw) < 0.5, "collider=%.1f drawn=%.1f" % [r_col, r_draw])

	# ---- 佔格 ----
	var fp_peg: Vector2i = PG.foot(DB.def("hedgehog"), 45)
	var fp_tgt: Vector2i = PG.foot(DB.def("lion"), 45)
	_check("foot_circle_45", fp_peg == Vector2i(2, 2) and fp_tgt == Vector2i(4, 4),
		"peg=%s target=%s" % [fp_peg, fp_tgt])
	var fp_p0: Vector2i = PG.foot(DB.def("turtle"), 0)
	var fp_p90: Vector2i = PG.foot(DB.def("turtle"), 90)
	_check("foot_rect", fp_p0 == Vector2i(6, 2) and fp_p90 == Vector2i(2, 6), "0=%s 90=%s" % [fp_p0, fp_p90])

	# ---- 旋轉方向 ----
	board.reset()
	var a: int = board.place("hamster", 6, 10, 0)   # 偶數格
	var b: int = board.place("hummingbird", 13, 10, 0)  # 奇數格
	var ok_spin: bool = float(board.parts[a]["spin"]) == 1.0 and float(board.parts[b]["spin"]) == -1.0
	_check("spin_parity", ok_spin, "wheel=%.0f rotor=%.0f" % [board.parts[a]["spin"], board.parts[b]["spin"]])

	# ---- 場效果連擊讀資料 ----
	for id in ["geese", "snail", "sardine"]:
		board.reset()
		var fi: int = board.place(id, 8, 20, 0)
		var f: Dictionary = board.parts[fi]
		var ball: RigidBody2D = game.balls.spawn(board.center_of(f), Vector2.ZERO)
		game.score.begin_shot()
		game.balls._apply_fields(ball, [f])
		var want := int(DB.def(id)["combo"])
		_check("field_combo_%s" % id, game.score.combo == want, "combo=%d want=%d" % [game.score.combo, want])
		game.balls.clear_all()

	# ---- 牌庫種子 ----
	var cards: Array = DB.deck_for("nail")
	var d1 = DeckScript.new(cards.duplicate())
	var d2 = DeckScript.new(cards.duplicate())
	d1.reseed(8341)
	d2.reseed(8341)
	_check("deck_reseed", d1.draw_pile == d2.draw_pile, "%s" % [d1.draw_pile])

	var hands: Array = []
	for i in 2:
		game.start_run("nail")
		await get_tree().process_frame
		var ids: Array = []
		for h in game.hand:
			ids.append(String(h["id"]))
		hands.append(ids)
	_check("level_hand_repro", hands[0] == hands[1], "%s vs %s" % [hands[0], hands[1]])

	print("PART_FIX %s fails=%d" % ["ALL OK" if fails == 0 else "HAS FAIL", fails])
	get_tree().quit()
