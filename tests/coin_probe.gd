extends Node

# 金幣收入量測：bot 打完整 9 關（突破線拉到無限，不會中途失敗），
# 記錄「每關實際撿到多少代幣」與整局總收入（不扣商店花費）。
#   godot --headless --fixed-fps 120 --path . "res://tests/coin_probe.tscn" -- runs=2
# 商店策略跟 sim5 一樣（先買派系道具、再買最便宜零件），讓後面的盤面接近正常遊玩。

const DB = preload("res://scripts/v4/part_db.gd")
const RDB = preload("res://scripts/v4/relic_db.gd")

const DT := 1.0 / 120.0
const LEVELS := 9

var runs := 2
var nofail := true
var game: Node2D = null
var t := 0.0
var school_id := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("runs="):
			runs = int(a.substr(5))
		elif a.begins_with("nofail="):
			nofail = int(a.substr(7)) > 0
	for k in DB.SCHOOLS.size():
		school_id = String(DB.SCHOOLS[k]["id"])
		for r in runs:
			await _one_run(r)
	print("PROBE DONE")
	get_tree().quit()


func _one_run(rep: int) -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.debug = false
	game.start_run(school_id)
	print("RUN school=%s rep=%d" % [school_id, rep])
	await _play()
	if is_instance_valid(game):
		game.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


func _play() -> void:
	var last_level := 0
	var stuck_state := ""
	var stuck_t := 0.0
	var income := 0
	var start := t
	var balls := 0
	var recorded := false
	while t - start < 3000.0:
		if game.level != last_level:
			last_level = game.level
			recorded = false
			if nofail:
				game.target = 1e9     # nofail：每關都打滿 5 顆
		match game.state:
			"build":
				game.auto_build()
				balls += 1
				game.fire()
			"shop":
				if not recorded:
					income += _record(balls)
					recorded = true
				_buy()
				game._leave_shop()
				if game.level > LEVELS:
					break
			"loot":
				if not recorded:
					income += _record(balls)
					recorded = true
				if game.loot_items.is_empty() or not game.take_loot(0):
					game.skip_loot()
			"over":
				# nofail：target 拉到 1e9，關卡一定用「打滿 5 顆沒達標」收尾，照 sim5 手動進商店
				if not recorded:
					print("FULL lv=%d score=%d target=%d" % [game.level, int(game.level_score), int(game.target)])
					income += _record(balls)
					recorded = true
				if not nofail:
					break
				game._after_clear()
			"clear":
				break
		if game.state == stuck_state:
			stuck_t += DT
			if stuck_t > 40.0:
				print("!! STUCK state=%s ball=%d" % [game.state, game.ball_index])
				break
		else:
			stuck_state = game.state
			stuck_t = 0.0
		await get_tree().physics_frame
		t += DT
	print("RUNEND school=%s income=%d level=%d coins_left=%d" % [school_id, income, game.level, game.coin_total])


func _buy() -> void:
	var rbest := -1
	var rscore := 0
	for i in game.relic_shop.size():
		var it: Dictionary = game.relic_shop[i]
		if bool(it["sold"]) or int(it["price"]) > game.coin_total or game.relic_full():
			continue
		var sc := _relic_fit(String(it["id"]))
		if sc > rscore:
			rscore = sc
			rbest = i
	if rbest >= 0:
		game.buy_relic(rbest)
	var best := -1
	for i in game.shop_items.size():
		if bool(game.shop_items[i]["sold"]):
			continue
		if int(game.shop_items[i]["price"]) > game.coin_total:
			continue
		if best < 0 or int(game.shop_items[i]["price"]) < int(game.shop_items[best]["price"]):
			best = i
	if best >= 0:
		game._buy_shop(best)


func _relic_fit(id: String) -> int:
	var sch: Array = RDB.def(id).get("schools", [])
	if sch.has(school_id):
		return 2
	return 1 if sch.is_empty() else 0


# 印出這一關的金幣狀況，回傳這關的實際收入
func _record(balls: int) -> int:
	var seeded := 0
	var got := 0
	for c in game.coins:
		seeded += 1
		if bool(c["taken"]):
			got += 1
	print("COIN lv=%d balls=%d seeded=%d whole=%d got=%d income=%d left=%d" % [game.level,
		balls, seeded, game._coin_on_board() + game.coin_taken, got, game.coin_taken,
		game._coin_on_board()])
	return game.coin_taken