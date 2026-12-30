extends Node2D

# v6.8 動物園背包驗收截圖
#   godot --path <proj> res://tests/zoo_shot.tscn -- [out=資料夾]
# 三張圖：
#   v68_park   三層棲地園區（鳥園／草原／水族館）
#   v68_card   點一隻動物：凍結放大＋選取光圈＋底部資訊卡
#   v68_list   清單模式（全部）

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
	game.intro_t = 0.0
	game.message_t = 0.0
	await _frames(10)
	game.deck.draw_pile = [
		"sparrow", "sparrow", "parrot", "owl", "geese", "hummingbird", "kingfisher", "peacock",
		"armadillo", "armadillo", "turtle", "rhino", "lion", "elephant", "giraffe", "rabbit",
		"frog", "croc", "otter", "monkey", "hedgehog",
		"urchin", "urchin", "urchin", "crab", "sardine", "penguin", "whale", "clam", "dolphin",
	]
	game.deck.discard_pile = []
	game.hand.clear()
	await _frames(6)
	await _save("v68_hud")
	game._zoo_open()
	await _frames(70)
	await _save("v68_park")

	# 點大象（草原，最大隻的）
	var elephant = null
	for node in game.zoo.animals:
		if String(node.id) == "elephant":
			elephant = node
	if elephant != null:
		game.zoo._select(elephant)
	await _frames(90)
	await _save("v68_card")

	# 收卡片 → 切清單
	game.zoo.close_card()
	game.zoo._press(Vector2(game.zoo.TOG.get_center().x + 40.0, game.zoo.TOG.get_center().y))
	await _frames(40)
	await _save("v68_list")

	# 清單 + 篩選草原
	var chips: Array = game.zoo._chip_rects()
	game.zoo._press((chips[2]["rect"] as Rect2).get_center())
	await _frames(30)
	await _save("v68_list_land")

	# 回園區：點一下抓起一隻草原動物、拖到水族館（棲地亮紅＋提示），再點一下看牠跑回去
	game.zoo._press(Vector2(game.zoo.TOG.get_center().x - 40.0, game.zoo.TOG.get_center().y))
	await _frames(12)

	# 游標懸停在大象上 → 資訊卡自己彈出來（卡片躲到牠另一側）
	if elephant != null:
		game.zoo.mouse = (elephant as Node2D).position
		await _frames(40)
		await _save("v68_hover")
		# 按住 0.4 秒不動（模擬觸控：沒有游標）→ 彈卡但不把動物拿起來
		game.zoo.close_card()
		await _frames(12)
		game.zoo._press((elephant as Node2D).position)
		game.zoo.mouse = Vector2(-500, -500)
		await _frames(30)
		await _save("v68_press")
		game.zoo._release((elephant as Node2D).position)
		game.zoo.close_card()
		await _frames(12)
		# 抓在手上也彈卡
		game.zoo._press((elephant as Node2D).position)
		game.zoo._release((elephant as Node2D).position)
		game.zoo._drag_update(Vector2(360, 800))
		await _frames(26)
		await _save("v68_grab_card")
		game.zoo._press(Vector2(360, 800))
		game.zoo._release(Vector2(360, 800))
		await _frames(12)
		game.zoo.mouse = Vector2(360, 1396)
		await _frames(30)
	var lion = null
	for node in game.zoo.animals:
		if String(node.id) == "lion":
			lion = node
	if lion != null:
		var lp: Vector2 = (lion as Node2D).position
		game.zoo._press(lp)
		game.zoo._release(lp)
		game.zoo._drag_update(lp + Vector2(40, 24))
		game.zoo._drag_update(Vector2(372, 1112))
		await _frames(50)
		await _save("v68_hold")
		game.zoo._press(Vector2(372, 1112))
		game.zoo._release(Vector2(372, 1112))
		await _frames(120)
		await _save("v68_home")

	print("SHOT DONE")
	get_tree().quit()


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
