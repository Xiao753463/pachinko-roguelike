extends Node

# v4 headless 量測：自動擺盤 → 確定發射 → 打 5 顆 → 過關選獎勵
# godot --headless --fixed-fps 120 --path . "res://tests/sim5.tscn" -- school=0 levels=2

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")
const RDB = preload("res://scripts/v4/relic_db.gd")

var game: Node2D = null
var school := 0
var max_levels := 2
var dispatch := -1   # v4.53：dispatch=N 覆寫派系的派遣點預算（調平衡用）
# v4.65：nofail=1 不會輸——每關都打滿所有小豬（突破線暫時拉到無限大），印出「這關打得到幾分」，
#   打完照常進三選一／補給站。用來看 bot 在第 4～9 關的分數曲線，調 ACT_MUL（bot 很少活到第二幕）
var nofail := false
var real_target := 0.0
# relics=a,b 開局就持有指定道具（relics=none＝空手），而且整場不買不拿別的：單獨量一件道具的強度用
var fixed_relics := ""
var t := 0.0
const DT := 1.0 / 120.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("school="):
			school = int(a.substr(7))
		elif a.begins_with("levels="):
			max_levels = int(a.substr(7))
		elif a.begins_with("dispatch="):
			dispatch = int(a.substr(9))
		elif a.begins_with("nofail="):
			nofail = int(a.substr(7)) > 0
		elif a.begins_with("relics="):
			fixed_relics = a.substr(7)
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.debug = true
	print("=== school=%d ===" % school)
	game.start_run(String(DB.SCHOOLS[school]["id"]))
	if fixed_relics != "" and fixed_relics != "none":
		for rid in fixed_relics.split(","):
			game.add_relic(String(rid))
		game._start_level()
	if dispatch > 0:
		# 用額外派遣點把預算調成指定值（開局第一顆球也要套用）
		game.place_extra = dispatch - DB.dispatch_of(String(DB.SCHOOLS[school]["id"]))
		game.place_left = game.place_cap()
	print("DISPATCH %d" % game.place_cap())
	_run()


func _run() -> void:
	var last_level := 0
	var last_ball := -1
	var stuck_state := ""
	var stuck_t := 0.0
	while t < 2400.0:
		if game.level != last_level:
			last_level = game.level
			print("LEVEL %d target=%d  deck=%d" % [game.level, int(game.target),
				game.deck.draw_pile.size() + game.deck.discard_pile.size()])
			if nofail:
				real_target = game.target
				game.target = 1e9
		match game.state:
			"build":
				game.auto_build()
				var placed := 0
				for h in game.hand:
					if bool(h["placed"]):
						placed += 1
				print("  ball %d/5  parts=%d  hand=%d  placed=%d  dp_left=%d/%d" % [game.ball_index + 1,
					game.board.part_count(), game.hand.size(), placed, game.place_left, game.place_cap()])
				game.fire()
			"shop":
				print("CLEAR level=%d score=%d target=%d coins=%d  balls=%s" % [game.level,
					int(game.level_score), int(game.target), game.coin_total,
					str(game.ball_scores)])
				# v4.65：先買抗爭道具（自己派系推薦的優先，其次通用；別派系的不買），夠錢才買
				var sid := String(DB.SCHOOLS[school]["id"])
				var rbest := -1
				var rscore := 0
				for i in (game.relic_shop.size() if fixed_relics == "" else 0):
					var it: Dictionary = game.relic_shop[i]
					if bool(it["sold"]) or int(it["price"]) > game.coin_total or game.relic_full():
						continue
					var sc := _relic_fit(String(it["id"]), sid)
					if sc > rscore:
						rscore = sc
						rbest = i
				if rbest >= 0:
					var rid := String(game.relic_shop[rbest]["id"])
					if game.buy_relic(rbest):
						print("  BUY_RELIC %s coins=%d relics=%s" % [rid, game.coin_total, str(game.relics)])
				# 機器人買最便宜的零件就離開商店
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
				game._leave_shop()
				if game.level > max_levels:
					break
			"loot":
				# 魔王三選一：挑第一個合適的（自己派系推薦或通用），都不合適就拿第一個；滿格放棄
				var sid2 := String(DB.SCHOOLS[school]["id"])
				var pick := -1
				for i in game.loot_items.size():
					if _relic_fit(String(game.loot_items[i]), sid2) > 0:
						pick = i
						break
				if pick < 0 and not game.loot_items.is_empty():
					pick = 0
				var lid := String(game.loot_items[pick]) if pick >= 0 else ""
				print("LOOT level=%d options=%s pick=%s" % [game.level, str(game.loot_items), lid])
				if fixed_relics != "" or pick < 0 or not game.take_loot(pick):
					game.skip_loot()
			"over":
				if nofail:
					print("FULL level=%d score=%d target=%d ratio=%.2f%s  balls=%s" % [game.level, int(game.level_score),
						int(real_target), game.level_score / maxf(1.0, real_target),
						"  WIN" if game.level_score >= real_target else "  LOSE", str(game.ball_scores)])
					game.target = real_target
					game._after_clear()
					continue
				print("OVER level=%d score=%d target=%d  balls=%s" % [game.level,
					int(game.level_score), int(game.target), str(game.ball_scores)])
				break
			"clear":
				print("ALLCLEAR level=%d" % game.level)
				break
		# 卡住偵測
		if game.state == stuck_state:
			stuck_t += DT
			if stuck_t > 30.0:
				print("!! STUCK state=%s ball=%d" % [game.state, game.ball_index])
				break
		else:
			stuck_state = game.state
			stuck_t = 0.0
		await get_tree().physics_frame
		t += DT
		if game.state == "flying" and int(t * 120.0) % 30 == 0:
			for nb in game.balls.balls:
				print("    ball pos=%s v=%s" % [str(nb.position.round()), str(nb.linear_velocity.round())])
	print("END t=%.0f state=%s relics=%s" % [t, game.state, str(game.relics)])
	get_tree().quit()


# 道具適不適合這個派系：2＝派系推薦、1＝通用、0＝別派系的
func _relic_fit(id: String, sid: String) -> int:
	var sch: Array = RDB.def(id).get("schools", [])
	if sch.has(sid):
		return 2
	return 1 if sch.is_empty() else 0
