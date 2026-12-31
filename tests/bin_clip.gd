extends Node2D

# v7.0 集球槽＋路徑序列回放 動態驗收素材
#   godot --path <proj> res://tests/bin_clip.tscn -- [out=資料夾]
# 逐格存 PNG（之後用 ffmpeg 併成 H.264 MP4）

const G = preload("res://scripts/v4/geom.gd")

var out := ProjectSettings.globalize_path("res://shots/_bin_clip/")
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
	await _wait(6)

	# 盤面：一排動物讓小豬沿途真的撞到（路徑序列才有內容）
	game.board.reset()
	game.board.place("lion", 6, 30, 0)
	game.board.place("armadillo", 11, 33, 0)
	game.board.place("turtle", 16, 30, 0)
	game.board.place("frog", 9, 36, 0)
	game.board.place("penguin", 14, 37, 0)
	game.board.place("crab", 20, 34, 0)
	# 洞口：海星（複製）+ 鯨魚（×2）讓回放最後有倍率可以打
	game.board.place("whale", 5, 41, 0)
	game.board.place("starfish", 17, 41, 0)
	game.state = "build"
	game.queue_redraw()
	await _record(10)

	# ① 依序丟 4 顆小豬：看牠們沿途撞動物、掉進底部洞口
	var spawn_x := [250.0, 300.0, 340.0, 380.0]
	for k in 4:
		await _drop(int(spawn_x[k]))
	# ② 留在盤上的集球槽＋回放
	await _record(240)
	print("CLIP DONE frames=%d bin=%d" % [frame, game.catch_bin.total()])
	get_tree().quit()


func _drop(x: int) -> void:
	var b = game.balls.spawn(Vector2(float(x), 620.0), Vector2(0.0, 780.0))
	if b == null:
		return
	# 讓牠自然掉到底：等進槽（或被判出界）
	var guard := 0
	while is_instance_valid(b) and not bool(b.get_meta("settled")) and guard < 60 * 12:
		await _record(1)
		guard += 1
	if is_instance_valid(b) and not bool(b.get_meta("settled")):
		b.position = Vector2(float(x), G.LAND_Y + 6.0)
		game.balls._settle(b, game.balls.SETTLE_LANDED)
	await _record(24)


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
