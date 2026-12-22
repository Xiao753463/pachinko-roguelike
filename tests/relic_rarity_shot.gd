extends Node2D

# 道具稀有度截圖：圖鑑道具頁、補給站貨架、第 3／6 關戰利品、賣出確認（一般／專屬）、說明視窗、HUD 徽章
#   godot --path <proj> res://tests/relic_rarity_shot.tscn -- out=<資料夾>（省略就寫到 shots/）

const RDB = preload("res://scripts/v4/relic_db.gd")
const NEW7 := ["handover_log", "overtime_sheet", "floor_plan", "ground_hammer", "transfer_order", "photocopier", "broadcast_desk"]
var out_dir := ProjectSettings.globalize_path("res://shots/")

var vp: SubViewport
var game: Node2D


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out_dir = a.substr(4).trim_suffix("/") + "/"
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1430)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _frames(6)
	game.start_run("nail")
	await _frames(4)
	# 圖鑑三頁（後兩頁確認共用版面沒壞）
	game.codex_back = "select"
	game.state = "codex"
	for t in [2, 0, 1]:
		game.codex_tab = t
		game.hover_codex = 30 if t == 2 else -1
		await _save("rarity_codex_%d" % t)
	game.hover_codex = -1
	# HUD：七枚新徽章的實際尺寸
	for k in 2:
		_give(NEW7.slice(0, 6) if k == 0 else [NEW7[6], "office_key", "coin_vault", "protest_horn", "whistle", "feed_bucket"])
		game.level = 4
		game._start_level()
		game.intro_t = 0.0
		game.message_t = 0.0
		game.hover_relic = "hud:0"
		await _save("rarity_hud_%d" % k)
	# 戰利品
	for lv in [3, 6]:
		game.start_run("nail")
		_give(["whistle", "ground_hammer"])
		game.level = lv
		game._start_level()
		game.level_score = game.target
		game._finish_level()
		game._after_clear()
		game.hover_relic = ""
		await _save("rarity_loot_l%d" % lv)
		print("loot L%d %s" % [lv, str(game.loot_items)])
	# 戰利品畫面：說明最長的三件、道具架滿、賣專屬的確認
	game.loot_items = ["handover_log", "transfer_order", "photocopier"]
	_give(["whistle", "ground_hammer", "feed_bucket", "office_key"])
	game._relic_sell_click(1)
	await _save("rarity_loot_sell")
	game.relic_sell_pick = -1
	game.skip_loot()
	# 補給站：一般道具與專屬、傳說的賣出確認
	game.relic_shop = [{"id": "protest_horn", "price": 240, "sold": false}, {"id": "whistle", "price": 115, "sold": false}]
	game.coin_total = 400
	for i in [0, 1, 3]:
		game.relic_sell_pick = -1
		game._relic_sell_click(i)
		await _save("rarity_shop_sell_%d" % i)
	game._update_hover(game._held_rect(1, game.SHOP_HELD_Y).get_center())
	await _save("rarity_shop_tip")
	get_tree().quit()


func _give(ids: Array) -> void:
	game.relics.clear()
	for id in ids:
		game.relics.append(String(id))
	game.relic_slots = maxi(game.relic_slots, ids.size())
	game._sync_relics()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	game.queue_redraw()
	game.overlay.queue_redraw()
	await _frames(3)
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out_dir + name + ".png")
	print("saved " + name)
