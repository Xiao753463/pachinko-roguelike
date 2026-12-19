extends Node

# v4 headless 量測：自動擺盤 → 確定發射 → 打 5 顆 → 過關選獎勵
# godot --headless --fixed-fps 120 --path . "res://tests/sim5.tscn" -- school=0 levels=2

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")

var game: Node2D = null
var school := 0
var max_levels := 2
var dispatch := -1   # v4.53：dispatch=N 覆寫派系的派遣點預算（調平衡用）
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
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.debug = true
	print("=== school=%d ===" % school)
	game.start_run(String(DB.SCHOOLS[school]["id"]))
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
			"over":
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
	print("END t=%.0f state=%s" % [t, game.state])
	get_tree().quit()
