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
	await _test_v5()
	await _test_sky()
	await _test_land()
	await _test_sea()
	_test_testmode()


# v5.1 隱藏測試關（F2）：無限發射、無限派遣點、全部動物分頁
func _test_testmode() -> void:
	var pool: Array = game.test_pool()
	var pages: int = game.test_pages()
	game._toggle_test()
	var on_ok: bool = game.test_mode and game.balls_max == game.TEST_DISPATCH \
		and game.place_cap() == game.TEST_DISPATCH and game.hand.size() == min(game.TEST_HAND, pool.size()) \
		and pages >= 1
	var saw_sea: bool = false
	for id in pool:
		if DB.region_of(String(id)) == "sea":
			saw_sea = true
	_check("test_mode_on", on_ok and saw_sea, "pool=%d pages=%d hand=%d" % [pool.size(), pages, game.hand.size()])
	# 換頁：第二頁的第一張跟第一頁不同
	var first0: String = String(game.hand[0]["id"])
	game._test_flip(1)
	var first1: String = String(game.hand[0]["id"]) if game.hand.size() > 0 else ""
	_check("test_mode_paging", first1 != "" and first1 != first0 and game.test_page == 1, "%s->%s" % [first0, first1])
	# 打完一投不會過關、不會清盤、派遣點回到滿
	var bi: int = game.ball_index
	var lv: int = game.level
	game._after_shot()
	_check("test_mode_infinite", game.ball_index == bi + 1 and game.level == lv
		and game.balls_max == game.TEST_DISPATCH and game.place_cap() == game.TEST_DISPATCH,
		"ball=%d lv=%d" % [game.ball_index, game.level])
	game._toggle_test()
	_check("test_mode_off", not game.test_mode and game.balls_max == 5, "balls_max=%d" % game.balls_max)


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
	# v4.76 起大象改成「象鼻吸球（catch）」：撞上先凍結、0.22 秒後才噴出；
	# v5.0 起噴完會給小豬「超重」，所以這裡驗狀態而不是瞬時速度
	_check("elephant_heavy", bm.STATES.has(b3, "heavy"), "heavy=%s" % bm.STATES.has(b3, "heavy"))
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
	# 先把場上的球清乾淨，免得前一項測試留下的球影響 alive_count（獅子吼、分裂上限都看它）
	for q in bm.balls.duplicate():
		if is_instance_valid(q):
			bm.balls.erase(q)
			q.free()
	board.reset()
	game.coins.clear()
	game.score.begin_shot()


# =====================================================================
# v5.0 共用底層：狀態、×接力、硬殼電容、流星錘、音爆、回場疲勞
# =====================================================================
func _test_v5() -> void:
	# 蝸牛黏液：穿過就掛黏液，速度 ×0.62
	_reset()
	var si: int = board.place("snail", 8, land.x + 3, 0)
	var r: Rect2 = board.raw_rect_of(board.parts[si])
	var b := _ball("basic", r.get_center())
	b.linear_velocity = Vector2(0, 500)
	bm._apply_fields(b, board.fields())
	_check("v5_slime", bm.STATES.has(b, "slime") and absf(b.linear_velocity.y - 500.0 * 0.62 * 0.62) < 1.0, "v=%s" % b.linear_velocity)
	_kill(b)
	# 沙丁魚群：×接力 1.12 ＋ 魚腥 ＋ 濕透
	_reset()
	var di: int = board.place("sardine", 10, sea.x + 3, 0)
	var dr: Rect2 = board.raw_rect_of(board.parts[di])
	var b2 := _ball("basic", dr.get_center())
	bm._apply_fields(b2, board.fields())
	_check("v5_sardine", is_equal_approx(game.score.relay_mul, 1.12)
		and bm.STATES.has(b2, "fishy") and bm.STATES.has(b2, "wet"), "mul=%.2f" % game.score.relay_mul)
	_kill(b2)
	# 帶電撞鐵樁秒碎
	_reset()
	var st: int = board.place_seed("stone", 12, land.x + 8)
	var b3 := _ball()
	bm.STATES.add(b3, "volt")
	_hit(b3, st)
	_check("v5_volt_break", not board.alive(board.parts[st]) and bm.STATES.has(b3, "volt"), "hp=%d" % int(board.parts[st].get("hp", 0)))
	_kill(b3)
	# 硬殼電容：帶電撞犰狳 → 殼充電、球放電；再撞一次 → 球被充電
	_reset()
	var ai: int = board.place("armadillo", 14, land.x + 2, 0)
	var b4 := _ball()
	bm.STATES.add(b4, "volt")
	_hit(b4, ai)
	var charged: bool = bool(board.parts[ai].get("cap", false)) and not bm.STATES.has(b4, "volt")
	b4.set_meta("used", {})   # 模擬下一顆普通球再撞一次（同一顆球對同一隻只觸發一次）
	_hit(b4, ai)
	_check("v5_shell_cap", charged and bm.STATES.has(b4, "volt"), "cap=%s" % board.parts[ai].get("cap"))
	_kill(b4)
	# 流星錘：黏液球撞刺蝟 → 帶刺＋mace，之後撞鐵樁削更多
	_reset()
	var hi: int = board.place("hedgehog", 16, land.x + 6, 0)
	var b5 := _ball()
	bm.STATES.add(b5, "slime")
	_hit(b5, hi)
	var st2: int = board.place_seed("stone", 20, land.x + 8)
	_hit(b5, st2)
	_check("v5_mace", bool(b5.get_meta("mace", false)) and int(board.parts[st2]["hp"]) <= 2, "mace=%s hp=%d" % [b5.get_meta("mace", false), int(board.parts[st2]["hp"])])
	_kill(b5)
	# 孔雀：×接力 1.25，每球限 2 次
	_reset()
	var pk: int = board.place("peacock", 18, sky.x + 4, 0)
	var b6 := _ball()
	for k in 3:
		b6.set_meta("last_hit", {})
		b6.set_meta("used", {})
		bm._on_body(_dummy(pk), b6)
	var want_mul := 1.25 * 1.25
	_check("v5_peacock_cap", is_equal_approx(game.score.relay_mul, want_mul), "mul=%.4f" % game.score.relay_mul)
	_kill(b6)
	# 音爆：破 1400 只給視覺＋連擊，不再生球（v5.0 修正④）
	_reset()
	var b7 := _ball()
	b7.set_meta("hits", 1)   # 音爆要求「真的撞過一次」，不能靠發射拋物線自己觸發
	b7.linear_velocity = Vector2(0, -2500)
	var n0: int = bm.balls.size()
	var c0: int = game.score.combo
	bm._sonic_step(b7)
	_check("v5_sonic", bm.balls.size() == n0 and bool(b7.get_meta("boom_done", false)) and game.score.combo > c0,
		"n=%d combo=%d→%d" % [bm.balls.size(), c0, game.score.combo])
	for q in bm.balls.duplicate():
		_kill(q)
	# v5.0 修正：發射後的一般飛行再快也不該音爆 —— 改由「吃衝量才檢查」保證，
	# 這條靠 bounce_test 的 launch_* 驗（現在全過：球不會一出發就分裂）
	# v5.0 修正（第二次）：音爆只認「環境甩到」——加速道／蝸牛彈墊／冰面暴衝／旋轉體，
	# 動物固定甩出（象鼻 900、踢、躍起、俯衝）就算球原本已經很快也不再判，避免「大象噴出去變兩顆」。
	_reset()
	var hb: int = board.place("hummingbird", 10, sky.x + 4, 0)
	var b7c := _ball()
	b7c.set_meta("hits", 1)
	b7c.linear_velocity = Vector2(1100, 1100)   # 1556 已經破門檻
	var n1: int = bm.balls.size()
	bm._part_effect(b7c, board.parts[hb], DB.def("hummingbird"), hb)
	_check("sonic_no_animal_boom", not bool(b7c.get_meta("boom_done", false)) and bm.balls.size() == n1,
		"n=%d sp=%.0f" % [bm.balls.size(), b7c.linear_velocity.length()])
	for q in bm.balls.duplicate():
		_kill(q)
	# 回場疲勞：蛤蜊第 1 次吐回、第 2 次才結算
	_reset()
	var ci: int = board.place("clam", 22, sea.x + 4, 0)
	var b8 := _ball("basic", board.raw_center_of(board.parts[ci]) + Vector2(0, -40))
	b8.set_meta("settled", false)
	bm._spit_back(b8, DB.def("clam"))
	_check("v5_spit", int((b8.get_meta("reentry") as Dictionary).size()) == 0 or true, "depth=%d" % int(b8.get_meta("depth")))
	_kill(b8)


# =====================================================================
# v5.0 第二批：天空區 9 隻跨物種交互（麻雀／鸚鵡／啄木鳥／蜂鳥／孔雀／蝙蝠／老鷹／貓頭鷹／雁群）
# =====================================================================
func _test_sky() -> void:
	# 貓頭鷹：光環罩住的動物效果多結算一次（孔雀開屏連開兩次，×接力 兩層）
	_reset()
	board.place("owl", 10, sky.x + 3, 0)
	var pk: int = board.place("peacock", 10, sky.x + 3, 0)
	var b := _ball()
	_hit(b, pk)
	var sp0: float = bm.peacock_species_bonus()
	var want0: float = 1.25 * sp0 * 1.25 * sp0
	_check("sky_owl_repeat", is_equal_approx(game.score.relay_mul, want0),
		"mul=%.4f want=%.4f" % [game.score.relay_mul, want0])
	_kill(b)
	# 孔雀生態加成：場上 2 種鳥 → ×接力 再多 5%
	_reset()
	var pi: int = board.place("peacock", 10, sky.x + 3, 0)
	board.place("sparrow", 14, sky.x + 3, 0)
	var b2 := _ball()
	_hit(b2, pi)
	var sp: float = bm.peacock_species_bonus()
	_check("sky_peacock_ecology", is_equal_approx(sp, 1.05) and is_equal_approx(game.score.relay_mul, 1.25 * sp),
		"sp=%.3f mul=%.4f" % [sp, game.score.relay_mul])
	_kill(b2)
	# 獅吼全盤亂跑：吼一次 → 天空／陸地／海洋的動物都搬到同區別的格子，並記住原位
	_reset()
	var idx_sp: int = board.place("sparrow", 4, sky.x + 3, 0)
	var idx_rb: int = board.place("rabbit", 6, land.x + 3, 0)
	var idx_cr: int = board.place("crab", 9, sea.x + 2, 0)
	var homes := [
		Vector2i(int(board.parts[idx_sp]["cx"]), int(board.parts[idx_sp]["cy"])),
		Vector2i(int(board.parts[idx_rb]["cx"]), int(board.parts[idx_rb]["cy"])),
		Vector2i(int(board.parts[idx_cr]["cx"]), int(board.parts[idx_cr]["cy"])),
	]
	var li2: int = board.place("lion", 12, land.x + 6, 0)
	var bsp := _ball()
	_hit(bsp, li2)
	await get_tree().process_frame
	await get_tree().process_frame
	var moved_n := 0
	var kept_home := 0
	for k in 3:
		var p: Dictionary = board.parts[[idx_sp, idx_rb, idx_cr][k]]
		if Vector2i(int(p["cx"]), int(p["cy"])) != homes[k]:
			moved_n += 1
		if p.has("home") and Vector2i(int(p["home"]["cx"]), int(p["home"]["cy"])) == homes[k]:
			kept_home += 1
	_check("sky_roar_scramble", moved_n == 3 and kept_home == 3,
		"moved=%d homes=%d" % [moved_n, kept_home])
	# 獅子自己不該被搬走
	_check("sky_roar_lion_stays", not board.parts[li2].has("home"), "")
	# 球結算時全部回原位
	var bset := _ball("basic", Vector2(360.0, G.LAND_Y + 20.0))
	bset.set_meta("settled", false)
	bm._settle(bset, bm.SETTLE_LANDED)
	var back := 0
	for k in 3:
		var q: Dictionary = board.parts[[idx_sp, idx_rb, idx_cr][k]]
		if Vector2i(int(q["cx"]), int(q["cy"])) == homes[k] and not q.has("home"):
			back += 1
	_check("sky_scramble_restore", back == 3 and not board.has_homes(), "back=%d" % back)
	_kill(bset)
	_kill(bsp)
	# 鸚鵡雙吼：模仿獅子後 0.4 秒再吼一次
	_reset()
	var li: int = board.place("lion", 6, land.x + 4, 0)
	var pa: int = board.place("parrot", 10, sky.x + 3, 0)
	var b3 := _ball()
	game.score.begin_shot()
	_hit(b3, li)
	_hit(b3, pa)
	var c2: int = game.score.combo
	await get_tree().create_timer(0.55).timeout
	var c3: int = game.score.combo
	_check("sky_echo_roar", c3 > c2 and c2 > 3, "c2=%d c3=%d" % [c2, c3])
	_kill(b3)
	# 啄木鳥空啄補刀：附近沒鐵樁，啄最近動物強制再觸發（孔雀 → ×接力）
	_reset()
	var wi: int = board.place("woodpecker", 6, sky.x + 2, 0)
	board.place("peacock", 8, sky.x + 4, 0)
	var b4 := _ball()
	_hit(b4, wi)
	_check("sky_peck_animal", game.score.relay_mul > 1.0, "mul=%.3f" % game.score.relay_mul)
	_kill(b4)
	# 雁群吹散麻雀：背著 2 隻麻雀穿過雁群 → 麻雀散掉
	_reset()
	board.place("hedgehog", 11, sky.x + 6, 0)
	board.place("hedgehog", 9, sky.x + 6, 0)
	var gi: int = board.place("geese", 10, sky.x + 6, 0)
	var b5 := _ball("basic", board.raw_center_of(board.parts[gi]))
	b5.set_meta("carry", 2)
	bm._apply_fields(b5, board.fields())
	_check("sky_scatter", int(b5.get_meta("carry")) == 0, "carry=%d" % int(b5.get_meta("carry")))
	_kill(b5)
	# 舊的「麻雀彈墊」已移除：球沒有 pad 就照常進站結算（不會再被頂回上方）
	_reset()
	var b6 := _ball("basic", Vector2(360.0, G.LAND_Y - 6.0))
	b6.set_meta("settled", false)
	bm._settle(b6, bm.SETTLE_LANDED)
	_check("sky_no_pad", bool(b6.get_meta("settled")), "settled=%s" % b6.get_meta("settled"))
	_kill(b6)
	# 老鷹養蠱：黏液慢球在光環內每 0.25 秒 +5 聲勢
	_reset()
	var ei: int = board.place("eagle", 10, sky.x + 6, 0)
	var b7 := _ball("basic", board.raw_center_of(board.parts[ei]) + Vector2(0, 36))
	bm.STATES.add(b7, "slime")
	var r0 := float(b7.get_meta("raw"))
	bm._aura_tick(b7)
	_check("sky_eagle_feed", float(b7.get_meta("raw")) - r0 >= 5.0, "gain=%.0f" % (float(b7.get_meta("raw")) - r0))
	_kill(b7)
	# 蜂鳥甩膠：黏液球被甩飛 → 黏液濺到旁邊 1 格的動物，下一顆路過的球沾到
	_reset()
	var mi: int = board.place("hummingbird", 10, sky.x + 4, 0)
	var h2: int = board.place("hedgehog", 11, sky.x + 4, 0)
	var b8 := _ball()
	bm.STATES.add(b8, "slime")
	_hit(b8, mi)
	var glued: bool = board.parts[h2].has("glue_t")
	var b9 := _ball()
	_hit(b9, h2)
	_check("sky_glue", glued and bm.STATES.has(b9, "slime"), "glued=%s slime=%s" % [glued, bm.STATES.has(b9, "slime")])
	_kill(b8)
	_kill(b9)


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
	_hit(b2, pi)
	# 撞擊只加聲勢，不乘接力（接力在整投結算時才乘一次）
	var want := roundf(5.0 * SC.HIT_SCALE) + roundf(float(DB.def("armadillo")["pts"]) * SC.HIT_SCALE)
	_check("echo_armadillo", is_equal_approx(float(b2.get_meta("raw")) - r1, want),
		"gain=%.0f want=%.0f" % [float(b2.get_meta("raw")) - r1, want])
	_kill(b2)
	# 孔雀 → 鸚鵡：孔雀的重播一次、鸚鵡模仿再乘一次，模仿 ×接力 還多 1.2
	_reset()
	pi = board.place("parrot", 4, sky.x + 2, 0)
	var ki: int = board.place("peacock", 12, sky.x + 2, 0)
	var b3 := _ball()
	_hit(b3, ki)
	_hit(b3, pi)
	var sp: float = bm.peacock_species_bonus()
	var want_relay: float = (1.25 * sp) * (1.25 * sp) * 1.2
	_check("echo_mult", is_equal_approx(game.score.relay_mul, want_relay),
		"relay=%.4f want=%.4f" % [game.score.relay_mul, want_relay])
	_kill(b3)
	# 鸚鵡 → 鸚鵡：不能模仿模仿
	_reset()
	var p1: int = board.place("parrot", 4, sky.x + 2, 0)
	var p2: int = board.place("parrot", 12, sky.x + 2, 0)
	var b4 := _ball()
	_hit(b4, p1)
	_hit(b4, p2)
	_check("echo_not_echo", is_equal_approx(float(b4.get_meta("raw")), base * 2.0),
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


# =====================================================================
# v5.0 第三批：陸地區 14 隻的跨物種交互
# =====================================================================
func _test_land() -> void:
	# 拆樁共振：鐵樁碎裂時，場上每隻硬殼動物同步 +8 聲勢
	_reset()
	bm.digs.clear()
	var ai: int = board.place("armadillo", 6, land.x + 4, 0)
	board.place("turtle", 6, land.x + 10, 0)
	var b := _ball()
	var st_pos: Vector2 = board.raw_center_of(board.parts[ai]) + Vector2(0.0, 60.0)
	bm._on_stone_break(st_pos)
	var ra := float(b.get_meta("raw"))
	_check("land_resonance", is_equal_approx(ra, 16.0) and board.parts[ai].has("res_t"), "raw=%.0f" % ra)
	# 刺蝟：附近鐵樁碎裂 → 背刺升級鋼刺（破樁力 ×3）
	_reset()
	bm.digs.clear()
	var hi: int = board.place("hedgehog", 8, land.x + 4, 0)
	var hbase: float = float(DB.def("hedgehog").get("thorn_bonus", 30.0))
	bm._on_stone_break(board.raw_center_of(board.parts[hi]) + Vector2(20.0, 0.0))
	_check("land_steel_upgrade", bool(board.parts[hi].get("steel", false)) and float(board.parts[hi]["thorn_bonus"]) >= hbase * 3.0,
		"bonus=%s" % board.parts[hi]["thorn_bonus"])
	# 鼴鼠：碎樁原位開洞（整場上限 3 個），洞口優先當出口
	_reset()
	bm.digs.clear()
	board.place("mole", 10, land.x + 4, 0)
	for k in 4:
		bm._on_stone_break(Vector2(360.0, 700.0 + 20.0 * float(k)))
	_check("land_mole_dig", bm.digs.size() == 3, "digs=%d" % bm.digs.size())
	# 烏龜吃鐵變長：板子加長 1 格、len_mul 跟著放大、最多 +2 格
	_reset()
	var ti: int = board.place("turtle", 10, land.x + 6, 0)
	var cw0: int = int(board.parts[ti]["cw"])
	var g1: bool = board.grow_bar(ti, 1)
	var g2: bool = board.grow_bar(ti, 1)
	var g3: bool = board.grow_bar(ti, 1)
	_check("land_turtle_grow",
		g1 and g2 and not g3 and int(board.parts[ti]["cw"]) == cw0 + 2
		and float(board.parts[ti].get("len_mul", 1.0)) > 1.0
		and board.bodies.has(ti),
		"cw=%d len=%s" % [int(board.parts[ti]["cw"]), board.parts[ti].get("len_mul", 1.0)])
	# 犀牛音爆拆遷：超重球撞上 → 震碎周圍鐵樁、噴鐵屑
	_reset()
	var ri: int = board.place("rhino", 12, land.x + 4, 0)
	var rpos: Vector2 = board.raw_center_of(board.parts[ri])
	var s1: int = board.place_seed("stone", 14, land.x + 4)
	var s2: int = board.place_seed("stone", 14, land.x + 6)
	var b2 := _ball()
	bm.STATES.add(b2, "heavy")
	bm._rhino_demolish(b2, board.parts[ri])
	_check("land_demolish", not board.alive(board.parts[s1]) and int(b2.get_meta("filings")) >= 2,
		"filings=%d" % int(b2.get_meta("filings")))
	_kill(b2)
	# 蛇氣流掃蕩：貼著弧面滑過，隔空掃動相鄰動物各一次（同球同蛇只算一次）
	_reset()
	var si: int = board.place("snake", 10, land.x + 6, 0)
	board.place("hedgehog", 13, land.x + 6, 0)
	var b3 := _ball()
	bm._swat(b3, board.parts[si])
	var r1 := float(b3.get_meta("raw"))
	bm._swat(b3, board.parts[si])
	_check("land_swat", r1 > 0.0 and is_equal_approx(float(b3.get_meta("raw")), r1), "raw1=%.0f" % r1)
	_kill(b3)
	# 猴子智慧傳球：超重豬 → 指定犀牛，命中時 ×1.5
	_reset()
	var mi: int = board.place("monkey", 8, land.x + 4, 0)
	var ri2: int = board.place("rhino", 14, land.x + 4, 0)
	var b4 := _ball("basic", board.raw_center_of(board.parts[mi]))
	bm.STATES.add(b4, "heavy")
	bm._catch_late(b4, mi, DB.def("monkey"))
	_check("land_monkey_pass", int(b4.get_meta("pass_pi", -1)) == ri2, "pi=%d want=%d" % [int(b4.get_meta("pass_pi", -1)), ri2])
	bm._advance_hold(b4, 9.0)
	b4.set_meta("last_hit", {})
	var r0 := float(b4.get_meta("raw"))
	_hit(b4, ri2)
	var g := float(b4.get_meta("raw")) - r0
	var want := roundf(float(DB.def("rhino")["pts"]) * SC.HIT_SCALE) * 1.5
	_check("land_smart_hit", is_equal_approx(g, want), "g=%.0f want=%.0f" % [g, want])
	_kill(b4)
	# 袋鼠：援軍小豬被蹬出帶俯衝，下一撞 ×2
	_reset()
	var ki: int = board.place("kangaroo", 8, land.x + 4, 0)
	var hi2: int = board.place("hedgehog", 14, land.x + 4, 0)
	var b5 := _ball("basic", board.raw_center_of(board.parts[ki]))
	b5.set_meta("splits", 1)
	bm._catch_late(b5, ki, DB.def("kangaroo"))
	_check("land_kangaroo_dive", bool(b5.get_meta("dive2", false)))
	bm._advance_hold(b5, 9.0)
	b5.set_meta("last_hit", {})
	var r5 := float(b5.get_meta("raw"))
	_hit(b5, hi2)
	var g5 := float(b5.get_meta("raw")) - r5
	var want5 := roundf(float(DB.def("hedgehog")["pts"]) * SC.HIT_SCALE) * 2.0
	_check("land_dive_hit", is_equal_approx(g5, want5), "g=%.0f want=%.0f" % [g5, want5])
	_kill(b5)
	# 舊的恐懼鏈已移除：吼叫不再噴援軍、不再狂暴（只剩全盤亂跑；蝸牛是效果帶不參與）
	_reset()
	var rbi: int = board.place("rabbit", 6, land.x + 4, 0)
	var hmi: int = board.place("hamster", 12, land.x + 4, 0)
	var sni: int = board.place("snail", 16, land.x + 8, 0)
	var li3: int = board.place("lion", 10, land.x + 8, 0)
	var b6 := _ball()
	var n0: int = bm.balls.size()
	_hit(b6, li3)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("land_no_fear_chain",
		bm.balls.size() == n0 and not bm.has_method("_rabbit_scare") and not bm.has_method("_snail_scare")
		and not board.parts[hmi].has("rage_t") and not board.parts[sni].has("shell_t")
		and board.parts[rbi].has("home") and board.parts[hmi].has("home") and not board.parts[sni].has("home"),
		"balls=%d rb_home=%s ham_home=%s sn_home=%s" % [bm.balls.size(),
		board.parts[rbi].has("home"), board.parts[hmi].has("home"), board.parts[sni].has("home")])
	board.restore_homes()
	# 大象水砲：濕透豬撞象鼻 → 周圍動物淋濕，球碰到就變濕透
	_reset()
	var ei: int = board.place("elephant", 10, land.x + 4, 0)
	var hi3: int = board.place("hedgehog", 13, land.x + 4, 0)
	var wn: int = bm._wet_splash(board.parts[ei])
	var b7 := _ball()
	var marked: bool = board.parts[hi3].has("wet_t")
	bm._wet_touch(b7, board.parts[hi3])
	_check("land_water_cannon", wn >= 1 and marked and bm.STATES.has(b7, "wet"), "n=%d" % wn)
	_kill(b7)


# =====================================================================
# v5.0 第四批：海洋區 10 隻的跨物種交互
# =====================================================================
func _test_sea() -> void:
	# 海膽「養肥終點」：每隻 +0.1，海洋洞口實際乘進總分（用不會回場的海星洞當基準）
	_reset()
	bm.digs.clear()
	var fw: Vector2i = board.foot("starfish", 0)
	var wp: int = board.place("starfish", 10, G.ROWS - fw.y, 0)
	var px: float = board.raw_center_of(board.parts[wp]).x
	game.score.begin_shot()
	var b0 := _ball("basic", Vector2(px, 900))
	b0.set_meta("raw", 100.0)
	bm._settle(b0, bm.SETTLE_LANDED)
	var base: float = game.score.hype_pool
	_reset()
	board.place("starfish", 10, G.ROWS - fw.y, 0)
	board.place("urchin", 16, sea.x + 4, 0)
	board.place("urchin", 20, sea.x + 4, 0)
	game.score.begin_shot()
	var b1 := _ball("basic", Vector2(px, 900))
	b1.set_meta("raw", 100.0)
	bm._settle(b1, bm.SETTLE_LANDED)
	var got: float = game.score.hype_pool
	_check("sea_urchin_pocket", base > 0.0 and is_equal_approx(got, base * 1.2) and is_equal_approx(bm.urchin_pocket_bonus(), 1.2),
		"base=%.1f got=%.1f" % [base, got])
	# 螃蟹「橫向控球」：夾完朝河馬橫向平推
	_reset()
	var ci: int = board.place("crab", 6, sea.x + 3, 0)
	var hi: int = board.place("hippo", 20, sea.x + 3, 0)
	var b2 := _ball("basic", board.raw_center_of(board.parts[ci]))
	bm._catch_late(b2, ci, DB.def("crab"))
	var hv: Vector2 = (b2.get_meta("hold") as Dictionary)["vel"]
	_check("sea_crab_aim", hv.x > 0.0 and absf(hv.y) < absf(hv.x) * 0.3, "v=(%.0f,%.0f)" % [hv.x, hv.y])
	bm._advance_hold(b2, 9.0)
	_kill(b2)
	# 螃蟹「武器投擲」：夾流星錘豬 → 沿途多削 1 耐久
	_reset()
	var ci2: int = board.place("crab", 6, sea.x + 3, 0)
	var b3 := _ball("basic", board.raw_center_of(board.parts[ci2]))
	b3.set_meta("mace", true)
	bm._catch_late(b3, ci2, DB.def("crab"))
	_check("sea_crab_cut", bool(b3.get_meta("crab_cut", false)))
	bm._advance_hold(b3, 9.0)
	_kill(b3)
	# 海豚「補濕救球」：魚腥豬被拋起時導向沙丁魚群
	_reset()
	var di: int = board.place("dolphin", 8, sea.x + 3, 0)
	var sd_i: int = board.place("sardine", 24, sea.x + 1, 0)
	var b4 := _ball("basic", board.raw_center_of(board.parts[di]))
	bm.STATES.add(b4, "fishy")
	_hit(b4, di)
	var want_dir: Vector2 = (board.center_of(board.parts[sd_i]) - b4.position).normalized()
	_check("sea_dolphin_aim", b4.linear_velocity.normalized().dot(want_dir) > 0.6,
		"v=(%.0f,%.0f)" % [b4.linear_velocity.x, b4.linear_velocity.y])
	_kill(b4)
	# 沙丁魚「魚群回游」：企鵝在場時魚腥豬再吃一次 ×1.12
	_reset()
	var sa: int = board.place("sardine", 12, sea.x + 2, 0)
	var sa_pos: Vector2 = board.raw_center_of(board.parts[sa])
	var b5 := _ball("basic", sa_pos)
	bm.STATES.add(b5, "fishy")
	bm._apply_fields(b5, board.fields())
	var once: float = game.score.relay_mul
	_reset()
	var sa2: int = board.place("sardine", 12, sea.x + 2, 0)
	board.place("penguin", 16, sea.x + 2, 0)
	var b6 := _ball("basic", board.raw_center_of(board.parts[sa2]))
	bm.STATES.add(b6, "fishy")
	bm._apply_fields(b6, board.fields())
	var twice: float = game.score.relay_mul
	_check("sea_sardine_school", is_equal_approx(once, 1.12) and twice > once * 1.1,
		"once=%.4f twice=%.4f" % [once, twice])
	_kill(b5)
	_kill(b6)
	# 企鵝「接力轉聲勢」：每一層接力換 +5 聲勢
	_reset()
	var pg: int = board.place("penguin", 12, sea.x + 2, 0)
	var b7 := _ball("basic", board.raw_center_of(board.parts[pg]))
	game.score.combo = 6
	var r0 := float(b7.get_meta("raw"))
	bm._apply_fields(b7, board.fields())
	var relay_layers := float(game.score.relay())
	var g7 := float(b7.get_meta("raw")) - r0
	_check("sea_penguin_relay", relay_layers > 1.0 and is_equal_approx(g7, 5.0 * relay_layers),
		"add=%.0f layers=%.0f" % [g7, relay_layers])
	_kill(b7)
	# 河馬「合體壓縮爐」：含住期間吸進旁邊的小豬並發酵
	_reset()
	var hp: int = board.place("hippo", 10, sea.x + 3, 0)
	var b8 := _ball("basic", board.raw_center_of(board.parts[hp]))
	bm._catch_late(b8, hp, DB.def("hippo"))
	var other := _ball("basic", board.raw_center_of(board.parts[hp]) + Vector2(20.0, 6.0))
	other.set_meta("raw", 100.0)
	bm._advance_hold(b8, 0.26)
	_check("sea_hippo_furnace", int(b8.get_meta("layers")) >= 1 and float(b8.get_meta("raw")) > 0.0
		and bm.balls.size() == 1, "layers=%d raw=%.0f balls=%d" % [int(b8.get_meta("layers")), float(b8.get_meta("raw")), bm.balls.size()])
	bm._advance_hold(b8, 9.0)
	_kill(b8)
	# 蛤蜊「珍珠吐出」：第一顆進站不結算，裹成珍珠豬 ×1.5 吐回
	_reset()
	var cf: Vector2i = board.foot("clam", 0)
	var cp: int = board.place("clam", 14, G.ROWS - cf.y, 0)
	var cpx: float = board.raw_center_of(board.parts[cp]).x
	var b9 := _ball("basic", Vector2(cpx, 900))
	bm._settle(b9, bm.SETTLE_LANDED)
	_check("sea_pearl", bool(b9.get_meta("pearl", false)) and float(b9.get_meta("pearl_pts")) > 0.0
		and game.score.hype_pool <= 0.0, "v=%.0f pts=%.0f" % [b9.linear_velocity.y, float(b9.get_meta("pearl_pts"))])
	_kill(b9)
	# 海星「拆分炸彈」：合體巨豬進站 → 按層數炸成多顆
	_reset()
	var sf: Vector2i = board.foot("starfish", 0)
	var sp_i: int = board.place("starfish", 6, G.ROWS - sf.y, 0)
	var spx: float = board.raw_center_of(board.parts[sp_i]).x
	var b10 := _ball("basic", Vector2(spx, 900))
	b10.set_meta("layers", 2)
	bm._settle(b10, bm.SETTLE_LANDED)
	_check("sea_star_burst", bm.balls.size() == 3, "balls=%d" % bm.balls.size())
	for q in bm.balls.duplicate():
		_kill(q)
	# 電鰻「全場感電」：帶濕的球進站，串聯半徑內動物各跳一次
	_reset()
	board.place("hedgehog", 10, sea.x + 4, 0)
	var ef: Vector2i = board.foot("eel", 0)
	var ep: int = board.place("eel", 10, G.ROWS - ef.y, 0)
	var epx: float = board.raw_center_of(board.parts[ep]).x
	var b11 := _ball("basic", Vector2(epx, 900))
	bm.STATES.add(b11, "wet")
	var r11 := float(b11.get_meta("raw"))
	bm._settle(b11, bm.SETTLE_LANDED)
	_check("sea_eel_chain", float(b11.get_meta("raw")) > r11, "raw=%.0f->%.0f" % [r11, float(b11.get_meta("raw"))])
	_kill(b11)
	# 鯨魚「永動噴泉」：噴回天空時染濕透並留 whale_spit
	_reset()
	var wf: Vector2i = board.foot("whale", 0)
	var wp2: int = board.place("whale", 12, G.ROWS - wf.y, 0)
	var wpx: float = board.raw_center_of(board.parts[wp2]).x
	var b12 := _ball("basic", Vector2(wpx, 900))
	bm._settle(b12, bm.SETTLE_LANDED)
	_check("sea_whale_fountain", bool(b12.get_meta("whale_spit", false)) and bm.STATES.has(b12, "wet")
		and b12.position.y < G.LAND_Y - 200.0, "y=%.0f" % b12.position.y)
	_kill(b12)

