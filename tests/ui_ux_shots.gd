extends Node2D

# v4.40 UI/UX 改善截圖：HUD 還差分數＋發射鈕 hover、達標倒數條、失敗／全破按鈕、商店（買不起變暗、零件說明、刷新停用）
#   godot --path <proj> res://tests/ui_ux_shots.tscn

var OUT := ProjectSettings.globalize_path("res://shots/")

var vp: SubViewport
var game: Node2D


func _ready() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1280)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _frames(6)
	game.start_run("nail")
	await _frames(10)
	# 1. 擺盤：HUD「還差 N 分」、發射鈕 hover 浮起
	game.message_t = 0.0
	game.level_score = 410.0
	game._update_hover(game.BTN_MAIN.get_center())
	await _frames(4)
	await _save("v4_40_build")
	# 2. 達標：金幣行＋倒數條剩一半
	game.ball_scores = [180.0, 150.0, 260.0]
	game.level_score = game.target + 7.0
	game.coin_taken = 24
	game.coin_total = 61
	game.state = "levelclear"
	game.state_t = 1.1
	await _frames(1)
	await _save("v4_40_levelclear")
	# 3. 失敗：兩顆按鈕，重新開始 hover
	game.level_score = 410.0
	game.level_scores = [600.0]
	game.state = "over"
	game._update_hover(game.RES_RETRY.get_center())
	await _frames(3)
	await _save("v4_40_over")
	# 4. 全破：再開一台／換流派（換流派 hover）
	game.level_scores = [600.0, 640.0, 900.0, 1100.0, 1300.0, 1500.0, 1800.0, 2100.0, 2600.0]
	game.state = "clear"
	game._update_hover(game.RES_MENU.get_center())
	await _frames(3)
	await _save("v4_40_clear")
	# 5. 商店：金幣 15（刷新停用、買不起的卡變暗＋差 N），游標停在第一張零件卡上（浮起＋說明視窗）
	game.level = 2
	game.coin_total = 15
	game._open_shop()
	game.state = "shop"
	for i in game.shop_items.size():
		if String(game.shop_items[i]["kind"]) == "part":
			var c: Vector2 = game._shop_rect(i).get_center()
			game._update_hover(c)
			break
	await _frames(3)
	await _save("v4_40_shop")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved ", name)
