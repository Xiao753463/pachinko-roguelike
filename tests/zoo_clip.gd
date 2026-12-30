extends Node2D

# v6.8.1 動物園「抓起動物→抖動→放到別人棲地→慢慢跑回家」動態驗收素材
#   godot --path <proj> res://tests/zoo_clip.tscn -- [out=資料夾]
# 逐格存 PNG（之後用 ffmpeg 併成 H.264 MP4）

var out := ProjectSettings.globalize_path("res://shots/_zoo_clip/")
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
	game.deck.draw_pile = [
		"sparrow", "parrot", "owl", "geese", "kingfisher",
		"lion", "elephant", "rabbit", "frog", "armadillo", "turtle", "giraffe",
		"dolphin", "urchin", "crab", "penguin",
	]
	game.deck.discard_pile = []
	game.hand.clear()
	game._zoo_open()
	await _wait(30)

	var lion = null
	for node in game.zoo.animals:
		if String(node.id) == "lion":
			lion = node
	if lion == null:
		print("no lion")
		get_tree().quit()
		return
	var lp: Vector2 = (lion as Node2D).position

	# ① 待機 0.6 秒
	await _record(18)
	# ② 游標懸停在獅子身上 → 資訊卡自己彈出來
	for i in 36:
		game.zoo.mouse = (lion as Node2D).position
		await _record(1)
	await _record(18)
	# ③ 指標移開一點 → 卡片收起
	game.zoo.mouse = Vector2(120, 940)
	await _record(22)
	# ④ 點一下 → 抓起來（手指離開也還抓著，卡片換成跟著牠跑）
	var lp2: Vector2 = (lion as Node2D).position
	game.zoo._press(lp2)
	game.zoo._release(lp2)
	await _record(12)
	# ⑤ 指標慢慢移到水族館（不用按住，動物一路跟過去）
	var to := Vector2(372, 1090)
	for i in 60:
		var k := float(i + 1) / 60.0
		game.zoo._drag_update(lp2.lerp(to, k) + Vector2(sin(float(i) * 0.6) * 10.0, 0))
		await _record(1)
	# ⑥ 抓著停在別人家 1.2 秒（棲地轉紅＋提示）
	await _record(72)
	# ⑦ 再點一下 → 放下，牠自己慢慢跑回家
	game.zoo._press(to)
	game.zoo._release(to)
	await _record(200)
	# ⑥ 到家後待機
	await _record(40)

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
