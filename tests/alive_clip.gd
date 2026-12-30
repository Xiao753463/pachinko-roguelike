extends Node2D

# v6.9 候選動物也會動：動態驗收素材（手牌呼吸／小跳 → 抓起來跟著指標 → 放到盤面）
#   godot --path <proj> res://tests/alive_clip.tscn -- [out=資料夾]
# 逐格存 PNG（之後用 ffmpeg 併成 H.264 MP4）

var out := ProjectSettings.globalize_path("res://shots/_alive_clip/")
var vp: SubViewport
var game: Node2D
var frame := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4).trim_suffix("/") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1430)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _wait(6)
	game.start_run("nail")
	game.intro_t = 0.0
	game.message_t = 0.0
	await _wait(8)
	# 手牌：天區小鳥（用跳的）、螃蟹（跳）、獅子（慢慢呼吸）
	game.deck.discard_pile = []
	game.deck.draw_pile = ["elephant", "lion", "crab", "parrot", "sparrow"]
	game.hand.clear()
	game._refill_hand()
	game.place_left = 99
	await _wait(20)

	# ① 手牌台待機 2.6 秒：四隻各走各的（走過去、站一下、再走回來）
	await _record(156)

	# ② 抓獅子：滑到草原上空，一路跟著指標走
	var li := -1
	for i in game.hand.size():
		if String(game.hand[i]["id"]) == "lion":
			li = i
	if li < 0:
		print("no lion in hand")
		get_tree().quit()
		return
	game.drag_idx = li
	game.drag_rot = 0
	# ①.5 手指壓在手牌上、還沒拿起來：盤面上不該先出現預覽（v6.9.4）
	game._drag_update(Vector2(360, 1190))
	await _record(30)
	var from := Vector2(360, 1190)
	var to := Vector2(360, 700)
	for i in 45:
		var k := float(i + 1) / 45.0
		game._drag_update(from.lerp(to, k))
		await _record(1)
	# ③ 在盤面上左右晃（預覽就是活著的獅子，跟著跳）
	for i in 40:
		var a := float(i) * 0.16
		game._drag_update(to + Vector2(sin(a) * 46.0, cos(a * 0.7) * 22.0))
		await _record(1)
	# ④ 停一下再放手：獅子留在草原
	await _record(20)
	game._place_held()
	await _record(50)

	print("CLIP DONE frames=%d" % frame)
	get_tree().quit()


func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _record(n: int) -> void:
	for i in n:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.save_png(out + "f%04d.png" % frame)
		frame += 1
