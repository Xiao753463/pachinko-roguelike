extends Node

# v4.65 抗爭道具回歸測試（headless）：
#   godot --headless --fixed-fps 120 --path . "res://tests/relic_test.tscn"
# 涵蓋：12 件道具的效果數值、抗議大聲公只放寬到 ×3.0、道具架 4 格／買架子到 6 格／滿格／賣出半價／不重複、
#       兩段式賣出、補給站道具貨架與魔王三選一可重現、第 6 關保證稀有以上、傳說只在第 6 關、
#       第 3／6 關打完進三選一、第 9 關直接破關、園長辦公室鑰匙在一般關與宵禁關的小豬數、ACT_STEP 突破線

const G = preload("res://scripts/v4/geom.gd")
const DB = preload("res://scripts/v4/part_db.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")
const RDB = preload("res://scripts/v4/relic_db.gd")
const SC = preload("res://scripts/v4/score_mgr.gd")

var game: Node2D = null
var bm = null
var board = null
var fails := 0
var total := 0


func _check(name: String, ok: bool, info: String = "") -> void:
	total += 1
	if not ok:
		fails += 1
	print("CHECK %s %s %s" % [name, "OK" if ok else "FAIL", info])


func _goto(lv: int) -> void:
	game.level = lv
	game._start_level()


func _set_relics(ids: Array) -> void:
	game.relics.clear()
	game.relic_slots = RDB.SLOTS_MAX
	for id in ids:
		game.relics.append(String(id))
	game._sync_relics()


func _ball(pos: Vector2, splits: int = 0) -> RigidBody2D:
	var b: RigidBody2D = bm.spawn(pos, Vector2.ZERO, BDB.tint("basic"), splits, {}, "basic")
	b.freeze = true
	return b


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
	board = game.board

	_test_data()
	_test_region_pts()
	_test_ribbon()
	_test_piggy()
	_test_gloves()
	_test_ball_start()
	_test_incubator()
	_test_paint()
	_test_horn()
	_test_key()
	_test_slots()
	_test_shop_roll()
	_test_loot()
	_test_loot_flow()
	_test_targets()
	_test_v467()

	print("RESULT %s (%d checks)" % ["OK (0 fail)" if fails == 0 else "FAIL (%d fail)" % fails, total])
	get_tree().quit()


# ---------------------------------------------------------------- 資料
func _test_data() -> void:
	var want := ["feed_bucket", "sunshade", "fish_net", "opening_ribbon", "piggy_bank", "rubber_gloves",
		"whistle", "incubator", "paper_crown", "paint_bucket", "protest_horn", "office_key"]
	var ok := RDB.ids().size() == 32   # v4.67：第二批 20 件，共 32 件
	for id in want:
		var d: Dictionary = RDB.def(String(id))
		ok = ok and not d.is_empty() and String(d.get("name", "")) != "" and String(d.get("desc", "")) != "" \
			and String(d.get("line", "")) != "" and RDB.RAR_NAME.has(String(d.get("rar", "")))
	_check("data_12", ok, str(RDB.ids()))
	var price_ok := true
	for id in RDB.ids():
		var p := RDB.price(String(id))
		match RDB.rar(String(id)):
			"common":
				price_ok = price_ok and p >= 40 and p <= 60
			"uncommon":
				price_ok = price_ok and p >= 80 and p <= 110
			"rare":
				price_ok = price_ok and p >= 140 and p <= 180
		price_ok = price_ok and RDB.sell_price(String(id)) == p / 2
	_check("data_prices", price_ok)
	_check("data_legend_key", RDB.rar("office_key") == "legend")


# ---------------------------------------------------------------- 區域加成：飼料桶／遮陽棚／撈網
func _gain(id: String, seed_peg: bool = false) -> float:
	game.score.begin_shot()
	var p := {"id": id, "boost": 1.0}
	if seed_peg:
		p["seed"] = true
	return game.score.hit(p, DB.def(id))


func _test_region_pts() -> void:
	_set_relics([])
	var land0 := _gain("hedgehog")
	var sky0 := _gain("sparrow")
	var sea0 := _gain("urchin")
	var peg0 := _gain("stone", true)
	_set_relics(["feed_bucket", "sunshade", "fish_net"])
	var land1 := _gain("hedgehog")
	var sky1 := _gain("sparrow")
	var sea1 := _gain("urchin")
	var peg1 := _gain("stone", true)
	var hs := SC.HIT_SCALE
	_check("feed_bucket_land", land1 == roundf((4.0 + 2.0) * hs) and land0 == roundf(4.0 * hs), "%.0f→%.0f" % [land0, land1])
	_check("sunshade_sky", sky1 == roundf((4.0 + 3.0) * hs), "%.0f→%.0f" % [sky0, sky1])
	_check("fish_net_sea", sea1 == roundf((float(DB.def("urchin")["pts"]) + 3.0) * hs), "%.0f→%.0f" % [sea0, sea1])
	_check("region_no_peg", peg1 == peg0, "peg %.0f→%.0f" % [peg0, peg1])
	_set_relics(["feed_bucket"])
	_check("feed_bucket_only_land", _gain("sparrow") == sky0 and _gain("urchin") == sea0)
	_set_relics([])


# ---------------------------------------------------------------- 開幕彩帶：每關第 1 隻小豬第一次進站 +40
func _settle_total(ball_index: int) -> float:
	game.ball_index = ball_index
	game.score.begin_shot()
	board.slot_muls = []
	board.slot_seals = {}
	var b := _ball(Vector2(300, G.LAND_Y + 5.0))
	b.set_meta("raw", 0.0)
	bm._settle(b, bm.SETTLE_LANDED)
	return float(game.score.shot_total)


func _test_ribbon() -> void:
	_goto(1)
	board.reset()
	_set_relics([])
	var base := _settle_total(0)
	_set_relics(["opening_ribbon"])
	game.relic_used.clear()
	var first := _settle_total(0)
	var again := _settle_total(0)
	game.relic_used.clear()
	var second_ball := _settle_total(1)
	_check("ribbon_first", is_equal_approx(first - base, 40.0), "base=%.0f first=%.0f" % [base, first])
	_check("ribbon_once", is_equal_approx(again, base), "again=%.0f" % again)
	_check("ribbon_only_ball1", is_equal_approx(second_ball, base), "ball2=%.0f" % second_ball)
	_set_relics([])
	game.ball_index = 0


# ---------------------------------------------------------------- 園區撲滿：每 20 代幣 +1，最多 +5
func _test_piggy() -> void:
	_set_relics(["piggy_bank"])
	_goto(1)
	game.coin_total = 95
	game.level_score = game.target
	game._finish_level()
	_check("piggy_95", game.coin_total == 99 and game.state == "levelclear", "coins=%d" % game.coin_total)
	_goto(1)
	game.coin_total = 300
	game.level_score = game.target
	game._finish_level()
	_check("piggy_cap5", game.coin_total == 305, "coins=%d" % game.coin_total)
	_set_relics([])
	_goto(1)
	game.coin_total = 300
	game.level_score = game.target
	game._finish_level()
	_check("piggy_none", game.coin_total == 300)
	# 沒過關不給
	_set_relics(["piggy_bank"])
	_goto(1)
	game.coin_total = 100
	game.level_score = 0.0
	game._finish_level()
	_check("piggy_fail_none", game.coin_total == 100 and game.state == "over")
	_set_relics([])


# ---------------------------------------------------------------- 絕緣手套：柵欄不扣聲勢，接力照扣
func _test_gloves() -> void:
	_goto(1)
	board.reset()
	var fi: int = board.place_hazard("fence", 4, 14, 0)
	var fp: Dictionary = board.parts[fi]
	_set_relics(["rubber_gloves"])
	var b := _ball(Vector2(300, 400))
	b.set_meta("raw", 100.0)
	game.score.combo = 5
	bm._hazard_effect(b, fp, DB.def("fence"))
	_check("gloves_no_drain", is_equal_approx(float(b.get_meta("raw")), 100.0) and game.score.combo == 3,
		"raw=%.0f combo=%d" % [float(b.get_meta("raw")), game.score.combo])
	_kill(b)
	_set_relics([])
	var b2 := _ball(Vector2(300, 400))
	b2.set_meta("raw", 100.0)
	game.score.combo = 5
	bm._hazard_effect(b2, fp, DB.def("fence"))
	_check("gloves_off_drain", is_equal_approx(float(b2.get_meta("raw")), 70.0))
	_kill(b2)


# ---------------------------------------------------------------- 哨子（起始接力 3）、紙糊皇冠（起始倍率 ×1.1）
func _test_ball_start() -> void:
	_set_relics([])
	_goto(1)
	_check("start_plain", game.score.combo == 0 and is_equal_approx(game.score.ball_mult, 1.0))
	_set_relics(["whistle", "paper_crown"])
	_goto(1)
	_check("whistle_combo3", game.score.combo == 3, "combo=%d" % game.score.combo)
	_check("crown_mult", is_equal_approx(game.score.ball_mult, 1.1), "mult=%.3f" % game.score.ball_mult)
	# 下一隻小豬也一樣
	game.ball_index = 1
	game._begin_ball()
	_check("start_every_ball", game.score.combo == 3 and is_equal_approx(game.score.ball_mult, 1.1))
	_set_relics([])


# ---------------------------------------------------------------- 育嬰室保溫燈：援軍每層 0.45 → 0.55
func _test_incubator() -> void:
	_set_relics([])
	game.score.begin_shot()
	var b0 := _ball(Vector2(300, 400), 0)
	var b1 := _ball(Vector2(300, 400), 1)
	var b2 := _ball(Vector2(300, 400), 2)
	var v0: float = bm.ball_value(b0)
	var r1: float = bm.ball_value(b1) / v0
	_set_relics(["incubator"])
	var s1: float = bm.ball_value(b1) / v0
	var s2: float = bm.ball_value(b2) / v0
	_check("incubator_off", is_equal_approx(r1, 0.45), "r1=%.3f" % r1)
	_check("incubator_on", is_equal_approx(s1, 0.55) and is_equal_approx(s2, 0.55 * 0.55), "s1=%.3f s2=%.4f" % [s1, s2])
	_kill(b0)
	_kill(b1)
	_kill(b2)
	_set_relics([])


# ---------------------------------------------------------------- 油漆桶：最低倍率那格漆成 ×1（只改一格）
func _test_paint() -> void:
	_set_relics([])
	_goto(4)
	var before: Array = board.slot_muls.duplicate()
	_set_relics(["paint_bucket"])
	_goto(4)
	var after: Array = board.slot_muls
	var diff := 0
	var lo := 0
	for k in before.size():
		if float(before[k]) < float(before[lo]) - 0.001:
			lo = k
		if not is_equal_approx(float(before[k]), float(after[k])):
			diff += 1
	_check("paint_one_slot", diff == 1 and is_equal_approx(float(after[lo]), 1.0),
		"before=%s after=%s" % [str(before), str(after)])
	# 同一關重開一樣
	_goto(4)
	_check("paint_repro", board.slot_muls == after)
	_set_relics([])


# ---------------------------------------------------------------- 抗議大聲公（v4.67）：每隻小豬落地 +35，不再改接力上限
func _test_horn() -> void:
	_set_relics([])
	game.score.combo = 200
	_check("horn_off_cap", is_equal_approx(game.score.combo_mul(), SC.COMBO_CAP), "mul=%.2f" % game.score.combo_mul())
	_check("horn_off_land", is_equal_approx(game.relic_land_bonus(null), 0.0))
	_set_relics(["protest_horn"])
	_check("horn_cap_same", is_equal_approx(game.score.combo_mul(), SC.COMBO_CAP), "mul=%.2f" % game.score.combo_mul())
	var a: float = game.relic_land_bonus(null)
	var b: float = game.relic_land_bonus(null)
	_check("horn_land_35", is_equal_approx(a, 35.0) and is_equal_approx(b, 35.0), "a=%.0f b=%.0f" % [a, b])
	game.relic_slots = RDB.SLOTS_MAX
	_check("horn_no_dup", not game.add_relic("protest_horn") and game.relics.count("protest_horn") == 1)
	_set_relics([])


# ---------------------------------------------------------------- 園長辦公室鑰匙：5 → 6 隻、宵禁 3 → 4 隻
func _test_key() -> void:
	_set_relics([])
	_goto(1)
	var t1: float = game.target
	_check("key_off_l1", game.balls_max == 5)
	_goto(6)
	var t6: float = game.target
	_check("key_off_curfew", game.balls_max == 3)
	_set_relics(["office_key"])
	_goto(1)
	_check("key_l1_6", game.balls_max == 6 and game.loadout.size() >= 6 and game.target == t1,
		"balls=%d loadout=%d" % [game.balls_max, game.loadout.size()])
	_goto(6)
	_check("key_curfew_4", game.balls_max == 4 and game.target == t6, "balls=%d target=%d/%d" % [game.balls_max, game.target, t6])
	var fb := ""
	for m in game.boss_mods:
		if String(m["id"]) == "fewballs":
			fb = String(m["desc"])
	_check("key_curfew_desc", fb.contains("4 隻"), fb)
	# 第 6 隻小豬真的能打：打到第 5 隻還不會結束
	_goto(1)
	game.level_score = 0.0
	game.ball_index = 4
	game.score.begin_shot()
	game._after_shot()
	_check("key_ball6_plays", game.state == "build" and game.ball_index == 5, "state=%s idx=%d" % [game.state, game.ball_index])
	_set_relics([])


# ---------------------------------------------------------------- 道具架：4 格、買架子到 6、滿格、賣出半價、不重複
func _test_slots() -> void:
	game.start_run("nail")
	_check("slots_start4", game.relic_slots == 4 and game.relics.is_empty())
	_check("slots_add", game.add_relic("feed_bucket") and game.add_relic("sunshade") and game.add_relic("fish_net")
		and game.add_relic("whistle"))
	_check("slots_full4", game.relic_full() and not game.add_relic("incubator") and game.relics.size() == 4)
	_check("slots_no_dup", not game.add_relic("feed_bucket"))
	# 架子只能在補給站買
	game.coin_total = 1000
	_check("shelf_only_shop", not game.buy_shelf() and game.relic_slots == 4)
	game.level = 1
	game._open_shop()
	_check("shelf_5", game.buy_shelf() and game.relic_slots == 5 and game.coin_total == 1000 - 120, "coins=%d" % game.coin_total)
	_check("shelf_6", game.buy_shelf() and game.relic_slots == 6 and game.coin_total == 1000 - 320, "coins=%d" % game.coin_total)
	var c0: int = game.coin_total
	_check("shelf_max", not game.buy_shelf() and game.relic_slots == 6 and game.coin_total == c0 and game.shelf_price() < 0)
	_check("slots_6", game.add_relic("incubator") and game.add_relic("paper_crown") and game.relic_full()
		and not game.add_relic("paint_bucket"))
	# 滿格買不到貨架上的道具
	game.relic_shop = [{"id": "paint_bucket", "price": 85, "sold": false}]
	var c1: int = game.coin_total
	_check("shop_full_block", not game.buy_relic(0) and game.coin_total == c1 and not bool(game.relic_shop[0]["sold"]))
	# 兩段式賣出：點一次只選取，第二次才賣；拿回一半
	var id0 := String(game.relics[0])
	game._relic_sell_click(0)
	_check("sell_pick", game.relics.size() == 6 and game.relic_sell_pick == 0)
	game._relic_sell_click(0)
	_check("sell_half", game.relics.size() == 5 and game.coin_total == c1 + RDB.price(id0) / 2 and not game.relics.has(id0),
		"coins=%d" % game.coin_total)
	# 賣掉後能再買
	_check("shop_buy_after_sell", game.buy_relic(0) and game.relics.has("paint_bucket") and game.coin_total == c1 + RDB.price(id0) / 2 - 85)
	# 買不起
	game.relic_shop = [{"id": "protest_horn", "price": 160, "sold": false}]
	game.sell_relic(0)
	game.coin_total = 10
	_check("shop_broke", not game.buy_relic(0) and game.coin_total == 10)
	# 新的一局重置
	game.start_run("nail")
	_check("run_reset", game.relics.is_empty() and game.relic_slots == 4)


# ---------------------------------------------------------------- 補給站道具貨架：可重現、不賣持有的、不賣傳說
func _test_shop_roll() -> void:
	game.start_run("nail")
	game.level = 2
	game._open_shop()
	var a: Array = []
	for it in game.relic_shop:
		a.append(String(it["id"]))
	game._open_shop()
	var b: Array = []
	for it in game.relic_shop:
		b.append(String(it["id"]))
	_check("shop_repro", a == b and a.size() == RDB.SHOP_SLOTS, "%s vs %s" % [str(a), str(b)])
	# 翻垃圾桶一起換，而且同樣的翻法可重現
	game.coin_total = 100
	game._reroll_shop()
	var c: Array = []
	for it in game.relic_shop:
		c.append(String(it["id"]))
	game._open_shop()
	game.coin_total = 100
	game._reroll_shop()
	var d: Array = []
	for it in game.relic_shop:
		d.append(String(it["id"]))
	_check("shop_reroll_repro", c == d, "%s vs %s" % [str(c), str(d)])
	# 夥伴貨架不受影響（跟沒有道具貨架時一樣：同一個 shop_rng 種子）
	game._open_shop()
	var parts1: Array = []
	for it in game.shop_items:
		parts1.append(String(it["id"]))
	game.relics.append(String(a[0]))
	game._open_shop()
	var parts2: Array = []
	var rel2: Array = []
	for it in game.shop_items:
		parts2.append(String(it["id"]))
	for it in game.relic_shop:
		rel2.append(String(it["id"]))
	_check("shop_parts_unchanged", parts1 == parts2)
	_check("shop_no_owned", not rel2.has(String(a[0])), str(rel2))
	# 很多關、很多次翻：從不出現傳說、從不重複
	var legend := false
	var dup := false
	for lv in range(1, 10):
		var rng := RandomNumberGenerator.new()
		rng.seed = RDB.SHOP_SEED_BASE + lv * RDB.SHOP_SEED_STEP
		for k in 30:
			var ids := RDB.roll_shop(rng, [])
			if ids.size() == 2 and ids[0] == ids[1]:
				dup = true
			for id in ids:
				if RDB.rar(String(id)) == "legend":
					legend = true
	_check("shop_no_legend", not legend and not dup)
	game.relics.clear()


# ---------------------------------------------------------------- 魔王三選一：可重現、第 6 關保證稀有以上、傳說只在第 6 關
func _rank(r: String) -> int:
	return RDB.RARITIES.find(r)


func _test_loot() -> void:
	var l3 := RDB.roll_loot(3, [])
	var l3b := RDB.roll_loot(3, [])
	var l6 := RDB.roll_loot(6, [])
	_check("loot_repro", l3 == l3b and l3.size() == 3 and RDB.roll_loot(6, []) == l6, "%s %s" % [str(l3), str(l6)])
	var no_leg3 := true
	for id in l3:
		no_leg3 = no_leg3 and RDB.rar(String(id)) != "legend"
	_check("loot_l3_no_legend", no_leg3, str(l3))
	var has_rare := false
	for id in l6:
		has_rare = has_rare or _rank(RDB.rar(String(id))) >= _rank("rare")
	_check("loot_l6_rare", has_rare and l6.size() == 3, str(l6))
	# 各種持有組合下：第 6 關都保證稀有以上（只要還有沒拿的稀有／傳說），第 3 關都不出傳說，三件不重複、不含已持有
	var all_ok := true
	var info := ""
	var all_ids: Array = RDB.ids()
	for k in 40:
		var rng := RandomNumberGenerator.new()
		rng.seed = 500 + k
		var owned: Array = []
		for id in all_ids:
			if rng.randf() < 0.35:
				owned.append(String(id))
		for lv in [3, 6]:
			var got := RDB.roll_loot(lv, owned)
			var uniq := {}
			var rare_ok := false
			var rare_left := false
			for id in all_ids:
				if not owned.has(String(id)) and _rank(RDB.rar(String(id))) >= _rank("rare"):
					rare_left = true
			for id in got:
				uniq[String(id)] = true
				if owned.has(String(id)):
					all_ok = false
				if lv == 3 and RDB.rar(String(id)) == "legend":
					all_ok = false
				if _rank(RDB.rar(String(id))) >= _rank("rare"):
					rare_ok = true
			if uniq.size() != got.size():
				all_ok = false
			if lv == 6 and rare_left and not rare_ok:
				all_ok = false
				info = "owned=%s got=%s" % [str(owned), str(got)]
	_check("loot_rules_random_owned", all_ok, info)
	# 傳說出現過（第 6 關），確認不是永遠抽不到
	var seen_key := false
	# v4.67：傳說有 3 件。稀有全部持有時，第 6 關的保證格一定退到傳說；其他傳說也持有時就是剩下那件
	var rares: Array = []
	var legends: Array = []
	for id in RDB.ids():
		if RDB.rar(String(id)) == "rare":
			rares.append(String(id))
		elif RDB.rar(String(id)) == "legend":
			legends.append(String(id))
	var all_reach := legends.size() == 3
	for lg in legends:
		var owned3: Array = rares.duplicate()
		for other in legends:
			if other != lg:
				owned3.append(other)
		all_reach = all_reach and RDB.roll_loot(6, owned3).has(lg)
	seen_key = all_reach
	_check("loot_l6_key_reachable", seen_key, str(legends))


# 第 3、6 關魔王過關 → 三選一；第 9 關 → 直接補給站（之後收工）；放棄、拿取、滿格
func _test_loot_flow() -> void:
	game.start_run("nail")
	_goto(3)
	game.level_score = game.target
	game._finish_level()
	game._after_clear()
	_check("flow_l3_loot", game.state == "loot" and game.loot_items == RDB.roll_loot(3, []), str(game.loot_items))
	var pick := String(game.loot_items[0])
	_check("flow_take", game.take_loot(0) and game.state == "shop" and game.relics.has(pick))
	game._leave_shop()
	_goto(6)
	game.level_score = game.target
	game._finish_level()
	game._after_clear()
	_check("flow_l6_loot", game.state == "loot" and not game.loot_items.has(pick))
	game.skip_loot()
	_check("flow_skip", game.state == "shop" and game.relics.size() == 1)
	# 滿格時拿不到，賣一件就能拿
	_goto(6)
	game.level_score = game.target
	game._finish_level()
	game._after_clear()
	game.relics = ["feed_bucket", "sunshade", "fish_net", "whistle"]
	game.relic_slots = 4
	game._sync_relics()
	var want := String(game.loot_items[0])
	_check("flow_full_block", not game.take_loot(0) and game.state == "loot")
	game._relic_sell_click(3)
	game._relic_sell_click(3)
	_check("flow_full_sell_take", game.relics.size() == 3 and game.take_loot(0) and game.relics.has(want) and game.state == "shop")
	# 第 9 關打完不用三選一
	_goto(9)
	game.level_score = game.target
	game._finish_level()
	game._after_clear()
	_check("flow_l9_no_loot", game.state == "shop")
	# 一般關卡也不會進三選一
	_goto(4)
	game.level_score = game.target
	game._finish_level()
	game._after_clear()
	_check("flow_l4_no_loot", game.state == "shop")
	game.start_run("nail")


# ---------------------------------------------------------------- ACT_STEP：一般關卡 ×(1+ACT_STEP×已過魔王數)
func _test_targets() -> void:
	_set_relics([])
	var ts: Array = []
	var ok := true
	for lv in range(1, 10):
		_goto(lv)
		var base: float = game.TARGET_BASE * pow(game.TARGET_GROW, float(lv - 1))
		var want: float
		if game.boss:
			want = roundf(base * game.BOSS_TARGET_MUL * (game.CURFEW_TARGET_MUL if game._has_boss_mod("fewballs") else 1.0))
		else:
			want = roundf(base * (1.0 + game.ACT_STEP * float((lv - 1) / 3)))
		ok = ok and is_equal_approx(game.target, want)
		ts.append("L%d=%d" % [lv, int(game.target)])
	_check("act_targets", ok, "ACT_STEP=%.2f %s" % [game.ACT_STEP, str(ts)])
	_check("act_mul", is_equal_approx(game.act_mul(2), 1.0) and is_equal_approx(game.act_mul(4), 1.0 + game.ACT_STEP)
		and is_equal_approx(game.act_mul(8), 1.0 + 2.0 * game.ACT_STEP))


# ================================================================ v4.67 第二批 20 件
func _test_v467() -> void:
	var hs := SC.HIT_SCALE
	# --- 失物招領箱：撞碎鐵樁 +3 代幣
	_goto(1)
	_set_relics(["lost_found"])
	var bl := _ball(Vector2(300, 400))
	var c0: int = game.coin_total
	game.on_peg_hit(bl, Vector2(300, 400), 0, true)
	_check("lost_found_coins", game.coin_total == c0 + 3, "%d→%d" % [c0, game.coin_total])
	_set_relics([])
	c0 = game.coin_total
	game.on_peg_hit(bl, Vector2(300, 400), 0, true)
	_check("lost_found_off", game.coin_total == c0)
	_kill(bl)

	# --- 止滑襪：吸震墊 0.45 → 0.725
	board.reset()
	var pi: int = board.place_hazard("pad", 4, 14, 30)
	var pp: Dictionary = board.parts[pi]
	_set_relics(["nonslip_sock"])
	var bs := _ball(Vector2(300, 400))
	bs.freeze = false
	bs.linear_velocity = Vector2(400, 0)
	bm._hazard_effect(bs, pp, DB.def("pad"))
	_check("sock_damp", is_equal_approx(bs.linear_velocity.x, 400.0 * lerpf(float(DB.def("pad").get("damp_mul", 0.45)), 1.0, 0.5)),
		"v=%.1f" % bs.linear_velocity.x)
	_kill(bs)
	_set_relics([])

	# --- 小籠子：牌組 ≤ 8 張 +2；傷疤徽章：每次沒進站 +1（最多 8）
	_goto(1)
	_set_relics(["small_cage"])
	game.score.flat_pts = game._relic_flat_pts()
	_check("cage_thin", game._deck_size() <= 8 and is_equal_approx(game.score.flat_pts, 2.0), "deck=%d flat=%.0f" % [game._deck_size(), game.score.flat_pts])
	_check("cage_hit", _gain("hedgehog") == roundf((4.0 + 2.0) * hs))
	game.deck.add(["sparrow", "sparrow"])
	_check("cage_fat", is_equal_approx(game._relic_flat_pts(), 0.0), "deck=%d" % game._deck_size())
	_set_relics(["scar_badge"])
	game.miss_total = 0
	game.on_ball_missed(Vector2(300, 600), "出界")
	game.on_ball_missed(Vector2(300, 600), "出界")
	_check("scar_2", is_equal_approx(game._relic_flat_pts(), 2.0), "miss=%d" % game.miss_total)
	game.miss_total = 30
	_check("scar_cap8", is_equal_approx(game._relic_flat_pts(), 8.0))
	game.miss_total = 0
	game.score.flat_pts = 0.0
	_set_relics([])

	# --- 末班車票：最後 1 隻起始倍率 ×1.25；員工名牌：第 1 隻派遣點 +1；多一個飯碗：上限 +1
	_set_relics(["last_ticket"])
	_goto(1)
	_check("ticket_first_plain", is_equal_approx(game.score.ball_mult, 1.0))
	game.ball_index = game.balls_max - 1
	game._begin_ball()
	_check("ticket_last", is_equal_approx(game.score.ball_mult, 1.25), "mult=%.3f" % game.score.ball_mult)
	_set_relics([])
	_goto(1)
	var left0: int = game.place_left
	var cap0: int = game.place_cap()
	_set_relics(["name_tag", "extra_bowl"])
	_goto(1)
	_check("name_tag_start", game.place_left == left0 + 1, "%d→%d" % [left0, game.place_left])
	_check("bowl_cap", game.place_cap() == cap0 + 1)
	_set_relics([])

	# --- 接力棒：接力 12 → 倍率 ×1.2，每投一次
	_goto(1)
	_set_relics(["relay_baton"])
	var bb := _ball(Vector2(300, 400))
	game.relic_shot.clear()
	game.score.ball_mult = 1.0
	game.score.combo = 11
	game._relic_hit_event(bb)
	var m11: float = game.score.ball_mult
	game.score.combo = 12
	game._relic_hit_event(bb)
	var m12: float = game.score.ball_mult
	game._relic_hit_event(bb)
	_check("baton_x12", is_equal_approx(m11, 1.0) and is_equal_approx(m12, 1.2) and is_equal_approx(game.score.ball_mult, 1.2),
		"%.2f %.2f %.2f" % [m11, m12, game.score.ball_mult])
	_kill(bb)
	_set_relics([])

	# --- 草原旗幟：陸地夥伴 ≥ 6 隻，陸地夥伴 +4
	_goto(1)
	board.reset()
	var land: Vector2i = DB.region_rows_of("land")
	_set_relics(["herd_flag"])
	for k in 5:
		board.place("hedgehog", 2 + k * 5, land.x + 2, 0)
	var g5 := _gain("hedgehog")
	board.place("hedgehog", 2, land.x + 8, 0)
	var g6 := _gain("hedgehog")
	var gsky := _gain("sparrow")
	_check("flag_6", g5 == roundf(4.0 * hs) and g6 == roundf((4.0 + 4.0) * hs) and gsky == roundf(4.0 * hs),
		"5=%.0f 6=%.0f sky=%.0f" % [g5, g6, gsky])
	_set_relics([])

	# --- 象腳印章：衝撞速度 ×1.15、接力 +1
	board.reset()
	_set_relics(["hoof_stamp"])
	var ei: int = board.place("elephant", 10, land.x + 6, 0)
	var be := _ball(board.raw_center_of(board.parts[ei]) + Vector2(-60, 0))
	be.freeze = false
	game.score.combo = 0
	bm._part_effect(be, board.parts[ei], DB.def("elephant"), ei)
	var want_v: float = float(DB.def("elephant")["kick"]) * float(bm.IMPULSE_SCALE) * 1.15
	_check("hoof_speed", absf(be.linear_velocity.length() - want_v) < 1.0 and game.score.combo == 1,
		"v=%.0f want=%.0f combo=%d" % [be.linear_velocity.length(), want_v, game.score.combo])
	_kill(be)
	_set_relics([])

	# --- 美工刀：封條少 1 張（第 6 關 1→0、第 9 關 2→1）
	_set_relics(["box_cutter"])
	_goto(6)
	var s6: int = game.seal_count
	_goto(9)
	var s9: int = game.seal_count
	_check("cutter_seals", s6 == 0 and s9 == 1 and board.slot_seals.size() == 1, "l6=%d l9=%d" % [s6, s9])
	_set_relics([])

	# --- 鐵剪：電擊柵欄（耐久 3）一下削 2
	_goto(1)
	board.reset()
	_set_relics(["bolt_cutter"])
	var fi: int = board.place_hazard("fence", 4, 14, 0)
	var bf := _ball(Vector2(300, 400))
	bm._hazard_hit(bf, board.parts[fi], DB.def("fence"), fi)
	_check("bolt_chip2", int(board.parts[fi].get("hp", 0)) == int(DB.def("fence")["hp"]) - 2, "hp=%d" % int(board.parts[fi].get("hp", 0)))
	_kill(bf)
	_set_relics([])

	# --- 阿撿的會員卡：翻垃圾桶 20 → 10、送走手續費減半
	game.sell_count = 0
	var fee0: int = game._sell_price()
	_set_relics(["member_card"])
	_check("card_reroll", game.reroll_cost() == 10)
	_check("card_sell_half", game._sell_price() == fee0 / 2, "%d→%d" % [fee0, game._sell_price()])
	_set_relics([])

	# --- 園長的旋轉椅：倍率上限 2.2 → 2.6；金飼料盆：夥伴 ×1.2（鐵樁不吃）
	_set_relics(["swivel_chair", "golden_trough"])
	_check("chair_cap", is_equal_approx(game.score.mult_cap, 2.6))
	_check("trough_pts", _gain("hedgehog") == roundf(4.0 * 1.2 * hs) and _gain("stone", true) == roundf(float(DB.def("stone")["pts"]) * hs))
	_set_relics([])
	_check("chair_off", is_equal_approx(game.score.mult_cap, SC.BALL_MULT_CAP))

	# --- 全家福：同時 4 隻小豬 → 每隻 +30，每投一次
	_set_relics(["family_photo"])
	game.relic_shot.clear()
	var crowd: Array = []
	for k in 3:
		crowd.append(_ball(Vector2(200 + k * 40, 400)))
	for b in crowd:
		b.set_meta("raw", 0.0)
	game._relic_split_event()
	var r3 := float(crowd[0].get_meta("raw"))
	crowd.append(_ball(Vector2(400, 400)))
	crowd[3].set_meta("raw", 0.0)
	game._relic_split_event()
	game._relic_split_event()
	_check("photo_4", is_equal_approx(r3, 0.0) and is_equal_approx(float(crowd[0].get_meta("raw")), 30.0)
		and is_equal_approx(float(crowd[3].get_meta("raw")), 30.0), "r3=%.0f r=%.0f" % [r3, float(crowd[0].get_meta("raw"))])
	for b in crowd:
		_kill(b)
	_set_relics([])

	# --- 救生圈：每關 1 次，沒進站改算 ×0.5
	_goto(1)
	_set_relics(["life_ring"])
	game.relic_used.clear()
	game.score.begin_shot()
	var br1 := _ball(Vector2(300, 700))
	br1.set_meta("raw", 100.0)
	bm._settle(br1, "出界")
	var saved: float = game.score.shot_total
	game.score.begin_shot()
	var br2 := _ball(Vector2(300, 700))
	br2.set_meta("raw", 100.0)
	bm._settle(br2, "出界")
	_check("ring_once", saved > 0.0 and is_equal_approx(game.score.shot_total, 0.0), "saved=%.0f second=%.0f" % [saved, game.score.shot_total])
	_set_relics([])

	# --- 許願池硬幣：最高那格 +0.5
	_set_relics([])
	_goto(4)
	var hi0: float = 0.0
	for m in board.slot_muls:
		hi0 = maxf(hi0, float(m))
	_set_relics(["wishing_coin"])
	_goto(4)
	var hi1: float = 0.0
	for m in board.slot_muls:
		hi1 = maxf(hi1, float(m))
	_check("wish_high", is_equal_approx(hi1, hi0 + 0.5), "%.2f→%.2f" % [hi0, hi1])
	_set_relics([])

	# --- 連署書：每打倒一個魔王 +6%
	_set_relics(["petition"])
	game.level = 1
	var p1: float = game.relic_land_mul()
	game.level = 4
	var p4: float = game.relic_land_mul()
	game.level = 7
	var p7: float = game.relic_land_mul()
	_check("petition", is_equal_approx(p1, 1.0) and is_equal_approx(p4, 1.06) and is_equal_approx(p7, 1.12), "%.2f %.2f %.2f" % [p1, p4, p7])
	_set_relics([])

	# --- 園長的金庫：撿代幣 ×2
	_goto(1)
	_set_relics(["coin_vault"])
	var bc := _ball(Vector2(300, 500))
	game.coins.clear()
	game.coins.append({"p": Vector2(300, 500), "val": 8, "taken": false})
	var cv0: int = game.coin_total
	game._collect_coins()
	_check("vault_x2", game.coin_total == cv0 + 16, "%d→%d" % [cv0, game.coin_total])
	_kill(bc)
	_set_relics([])
