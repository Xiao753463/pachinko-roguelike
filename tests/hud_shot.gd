extends Node2D

# HUD 版面截圖：道具架 vs 手牌、頂部介面 vs 發射軌道（一般關／魔王關、道具與限制最多、位數很多、小豬在軌道上、飛行鏡頭）
#   godot --path <proj> res://tests/hud_shot.tscn -- [out=資料夾]

const RDB = preload("res://scripts/v4/relic_db.gd")
var out := ProjectSettings.globalize_path("res://shots/")

var vp: SubViewport
var game: Node2D


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4).trim_suffix("/") + "/"
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1430)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _frames(6)
	game.start_run("nail")
	# 使用者回報的情況：第 3 關魔王、1 件道具
	await _level(3, 1)
	game.coin_total = 63
	await _save("hud_l3_boss")
	# 一般關、道具全滿、開球訊息還在
	await _level(4, RDB.SLOTS_MAX)
	game.message_t = 3.0
	await _save("hud_l4_full")
	# 第 9 關：限制最多（6 項）＋道具全滿＋位數很多＋開球訊息（最長）
	await _level(9, RDB.SLOTS_MAX)
	game.message_t = 5.0
	game.level_score = 1234567.0
	game.target = 9876543.0
	game.coin_total = 99999
	await _save("hud_l9_max")
	# 道具說明＋觸發飄字
	game.message_t = 0.0
	game.relic_pulse(String(game.relics[0]), "+2")
	game.relic_pulse(String(game.relics[1]), "接力 3")
	game.hover_relic = "hud:5"
	await _save("hud_l9_tip")
	# 拉把瞄準中
	game.hover_relic = ""
	game.level_score = 0.0
	game.state = "aim"
	game.pull = 0.9
	await _save("hud_l9_aim")
	# 小豬在軌道上 → 飛行鏡頭：連續幾張
	game.state = "build"
	game.fire()
	game.score.add_combo(3)   # 起始接力：接力牌要等小豬離開軌道才出現
	for shot in 6:
		for k in 5 + shot * 3:
			await get_tree().physics_frame
		print("  zoom=%.2f ball=%s" % [game.cam_zoom, str(game.balls.balls[0].position) if game.balls.balls.size() > 0 else "-"])
		await _save("hud_l9_fly%d" % shot)
	# 結算（鏡頭已縮回）：接力牌不壓到魔王橫幅
	_level(9, RDB.SLOTS_MAX)
	await _frames(60)
	game.state = "settle"
	game.score.add_combo(30)
	game.set_process(false)
	await _save("hud_l9_settle")
	get_tree().quit()


func _level(lv: int, nr: int) -> void:
	game.relics = RDB.RELICS.keys().slice(0, nr)
	game.relic_slots = maxi(game.relic_slots, nr)
	game._sync_relics()
	game.level = lv
	game._start_level()
	game.intro_t = 0.0
	game.message_t = 0.0
	game.relic_fx.clear()
	game._update_hover(Vector2(5, 5))
	await _frames(40)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	game.queue_redraw()
	game.overlay.queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out + name + ".png")
	print("saved " + name)
