extends Node

# v4.39 海陸空動物分區回歸測試（headless）：
#   regions_cover        空／陸／海三區首尾相接、蓋滿整個盤面
#   region_<id>          每隻動物都有合法區域與 look，且至少能在自己的區域放下一次
#   fits_edge            佔格只要有一列跨出區域就不合法（上下邊界各測一次）
#   can_place_region     can_place 會擋掉放錯區域的動物，放對區域就過
#   pockets_in_sea       所有洞口動物都住在海區（洞口在結算帶上方）
#   stone_not_card       場地石頭（起始釘）不在卡池、不在流派牌組
#   school_<key>         三個流派的牌組都只用存在的動物，且空／陸／海都至少有一張
#   leap_up              海豚把球往上拋、往遠離海豚的一側
#   leap_once            同一顆球第二次撞同一隻海豚不再拋（一隻動物對一顆球只生效一次）
#   tap_rotate           在盤面動物上點一下（按下馬上放開）會原地轉 45 度，且仍在自己的區域

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")

var game: Node2D = null
var fails := 0
var dummies: Array = []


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

	# ---- 區域切分 ----
	var sky: Vector2i = DB.region_rows_of("sky")
	var land: Vector2i = DB.region_rows_of("land")
	var sea: Vector2i = DB.region_rows_of("sea")
	_check("regions_cover", sky.x == 0 and sky.y == land.x and land.y == sea.x and sea.y == G.ROWS,
		"sky=%s land=%s sea=%s rows=%d" % [sky, land, sea, G.ROWS])

	# ---- 每隻動物 ----
	for id in DB.card_ids():
		var d: Dictionary = DB.def(String(id))
		var rg := DB.region_of(String(id))
		var fp: Vector2i = board.foot(String(id), 0)
		var rr: Vector2i = DB.region_rows(String(id))
		var ok := rg in ["sky", "land", "sea"] and not (d.get("look", {}) as Dictionary).is_empty()
		ok = ok and rr.y - rr.x >= fp.y
		_check("region_%s" % id, ok, "region=%s foot=%s rows=%s" % [rg, fp, rr])

	# ---- 邊界 ----
	var hh: int = board.foot("hedgehog", 0).y
	_check("fits_edge",
		DB.region_fits("hedgehog", land.x, hh) and not DB.region_fits("hedgehog", land.x - 1, hh)
		and DB.region_fits("hedgehog", land.y - hh, hh) and not DB.region_fits("hedgehog", land.y - hh + 1, hh),
		"land=%s h=%d" % [land, hh])

	# ---- can_place ----
	board.reset()
	var fs: Vector2i = board.foot("sparrow", 0)
	var fd: Vector2i = board.foot("dolphin", 0)
	var ok_sky: bool = board.can_place("sparrow", 4, sky.x + 1, fs.x, fs.y)
	var bad_sky: bool = board.can_place("sparrow", 4, sea.x + 1, fs.x, fs.y)
	var ok_sea: bool = board.can_place("dolphin", 4, sea.x + 1, fd.x, fd.y)
	var bad_sea: bool = board.can_place("dolphin", 4, sky.x + 1, fd.x, fd.y)
	_check("can_place_region", ok_sky and not bad_sky and ok_sea and not bad_sea,
		"sparrow sky=%s sea=%s / dolphin sea=%s sky=%s" % [ok_sky, bad_sky, ok_sea, bad_sea])

	# ---- 洞口都在海裡 ----
	var pocket_bad: Array = []
	for id2 in DB.card_ids():
		if String(DB.def(String(id2))["shape"]) == "zone" and DB.region_of(String(id2)) != "sea":
			pocket_bad.append(id2)
	_check("pockets_in_sea", pocket_bad.is_empty(), "%s" % [pocket_bad])

	# ---- 場地石頭 ----
	var in_school := false
	for s in DB.SCHOOLS:
		if "stone" in (s["deck"] as Array):
			in_school = true
	_check("stone_not_card", not ("stone" in DB.card_ids()) and not in_school and DB.PARTS.has("stone"))

	# ---- 流派牌組 ----
	for s2 in DB.SCHOOLS:
		var seen := {}
		var valid := true
		for id3 in s2["deck"]:
			if not DB.PARTS.has(String(id3)) or String(id3) == "stone":
				valid = false
			seen[DB.region_of(String(id3))] = true
		_check("school_%s" % s2["id"], valid and seen.has("sky") and seen.has("land") and seen.has("sea"),
			"%s" % [s2["deck"]])

	# ---- 海豚躍起 ----
	board.reset()
	var di: int = board.place("dolphin", 10, sea.x + 2, 0)
	var dc: Vector2 = board.raw_center_of(board.parts[di])
	game.score.begin_shot()
	var b: RigidBody2D = game.balls.spawn(dc + Vector2(30, -10), Vector2(0, 300))
	game.balls._on_body(_dummy(di), b)
	var v1 := b.linear_velocity
	_check("leap_up", v1.y < -500.0 and v1.x > 0.0, "v=%s" % v1)
	b.linear_velocity = Vector2(0, 300)
	game.balls._on_body(_dummy(di), b)
	_check("leap_once", b.linear_velocity.y > 0.0, "v=%s" % b.linear_velocity)
	game.balls.clear_all()

	# ---- v4.75：點一下盤面夥伴＝抓起（不再直接轉 45°）；抓著時原地再點一下才轉 45° ----
	board.reset()
	game.state = "build"
	var ti: int = board.place("turtle", 10, land.x + 6, 0)
	var tc: Vector2 = board.center_of(board.parts[ti])
	game._on_press(tc)
	game._on_release(tc)
	var tp: Dictionary = board.parts[ti]
	_check("tap_grab", game.move_hold and int(tp["rot"]) == 0, "hold=%s rot=%d" % [game.move_hold, int(tp["rot"])])
	# 抓著時原地再點一下 → 轉 45 度，且仍在自己的區域
	game._pointer_move(tc)
	game._on_press(tc)
	var tp2: Dictionary = board.parts[ti]
	_check("tap_rotate", int(tp2["rot"]) == 45 and DB.region_fits("turtle", int(tp2["cy"]), int(tp2["ch"])),
		"rot=%d cy=%d ch=%d" % [int(tp2["rot"]), int(tp2["cy"]), int(tp2["ch"])])

	print("ANIMAL_REGION %s fails=%d" % ["ALL OK" if fails == 0 else "HAS FAIL", fails])
	get_tree().quit()


func _dummy(idx: int) -> Node:
	var n := Node.new()
	n.set_meta("pi", idx)
	dummies.append(n)
	return n
