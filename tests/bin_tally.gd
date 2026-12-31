extends Node2D

# v7.0 驗收：序列回放計分
#   造一顆帶 5 筆 hit_log 的小豬，直接送進集球槽，看牠一拍一拍點亮動物、
#   跳 +N、最後才打終點倍率 ×2 與總分。
const G = preload("res://scripts/v4/geom.gd")

var out := ProjectSettings.globalize_path("res://shots/_tally_clip/")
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
	game.board.reset()
	game.board.place("lion", 6, 30, 0)
	game.board.place("frog", 9, 36, 0)
	game.board.place("monkey", 14, 33, 0)
	game.board.place("turtle", 16, 30, 0)
	game.board.place("crab", 20, 34, 0)
	game.board.place("whale", 5, 41, 0)
	game.state = "build"
	game.queue_redraw()
	await _record(12)

	# 手工造路徑：5 隻動物、每次加 10/20/30/40/50 分
	var tally: Array = []
	var adds := [10.0, 20.0, 30.0, 40.0, 50.0]
	var k := 0
	for i in game.board.parts.size():
		var p = game.board.parts[i]
		if not game.board.alive(p):
			continue
		var d: Dictionary = load("res://scripts/v4/part_db.gd").def(String(p["id"]))
		if String(d["shape"]) == "zone":
			continue
		var r: Rect2 = game.board.rect_of(p)
		tally.append({"idx": i, "id": String(p["id"]), "at": r.get_center(), "add": adds[k % adds.size()]})
		k += 1
		if k >= 5:
			break
	var total := 0.0
	for e in tally:
		total += float(e["add"])
	total *= 2.0
	var b = game.balls.spawn(Vector2(300.0, G.LAND_Y + 6.0), Vector2.ZERO)
	if b == null:
		print("TALLY spawn fail")
		get_tree().quit()
		return
	game.on_ball_caught(b, 300.0, total, {}, 2.0, tally)
	print("TALLY feeds=%d total=%d" % [tally.size(), int(total)])
	await _record(180)
	print("TALLY DONE frames=%d" % frame)
	get_tree().quit()


func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _record(n: int) -> void:
	for i in n:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.save_png(out + "t%04d.png" % frame)
		frame += 1
