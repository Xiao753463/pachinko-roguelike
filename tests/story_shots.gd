extends Node2D

# v4.43 故事包裝截圖：序章、派系選擇、關卡開場卡、魔王反派台詞、HUD、補給站阿撿、陣線名冊、失敗／勝利結局
#   godot --path <proj> res://tests/story_shots.tscn

var OUT := ProjectSettings.globalize_path("res://shots/")

var vp: SubViewport
var game: Node2D


func _ready() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1430)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _frames(6)
	# 1. 序章：測試場景不會自動播，手動切進去
	game.state = "prologue"
	game.prologue_page = 0
	await _frames(3)
	await _save("v4_43_prologue1")
	game.prologue_page = 2
	game._update_hover(game.PRO_NEXT.get_center())
	await _frames(3)
	await _save("v4_43_prologue3")
	game._end_prologue()
	# 2. 派系選擇
	await _frames(3)
	await _save("v4_43_select")
	# 3. 第 1 關開場卡
	game.start_run("nail")
	await _frames(30)
	await _save("v4_43_intro_l1")
	# 4. HUD（開場卡收起後）
	game.intro_t = 0.0
	game.level_score = 410.0
	await _frames(4)
	await _save("v4_43_build")
	# 5. 魔王關開場卡（第 9 關：園長）＋限制列
	game.level = 9
	game._start_level()
	await _frames(40)
	await _save("v4_43_intro_l9")
	game.intro_t = 0.0
	game.message_t = 0.0
	await _frames(4)
	await _save("v4_43_boss_l9")
	game.level = 6
	game._start_level()
	await _frames(40)
	await _save("v4_43_intro_l6")
	# 6. 補給站：阿撿說話
	game.level = 2
	game.coin_total = 40
	game._open_shop()
	await _frames(3)
	await _save("v4_43_shop")
	for i in game.shop_items.size():
		if int(game.shop_items[i]["price"]) > game.coin_total:
			game._buy_shop(i)
			break
	await _frames(3)
	await _save("v4_43_shop_broke")
	# 7. 陣線名冊（滑過一張夥伴卡）
	game.codex_back = "shop"
	game.codex_tab = 0
	game.state = "codex"
	game._update_hover(game._codex_rect(1, game._codex_part_ids().size()).get_center())
	await _frames(3)
	await _save("v4_43_codex")
	game.codex_tab = 1
	game._update_hover(Vector2(10, 10))
	await _frames(3)
	await _save("v4_43_codex_balls")
	# 8. 失敗／勝利結局
	game.level = 4
	game._start_level()
	game.intro_t = 0.0
	game.ball_scores = [120.0, 90.0, 140.0, 60.0, 100.0]
	game.level_score = 510.0
	game.level_scores = [600.0, 640.0, 760.0, 510.0]
	game.state = "over"
	await _frames(3)
	await _save("v4_43_over")
	game.level_scores = [600.0, 640.0, 900.0, 1100.0, 1300.0, 1500.0, 1800.0, 2100.0, 2600.0]
	game.state = "clear"
	await _frames(3)
	await _save("v4_43_clear")
	game.level = 9
	game.state = "levelclear"
	game.state_t = 0.5
	await _frames(2)
	await _save("v4_43_levelclear")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved ", name)
