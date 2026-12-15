extends Node2D

# v3 BUILD-RUN 的畫面截圖（1080×1920）。不可 --headless。
#   godot --path <proj> res://tests/shots3.tscn

const OUT := "C:/Users/User/Doubao/chats/2026-12-14/new-chat/"

var vp: SubViewport
var main: Node2D


func _ready() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(1080, 1920)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	main = load("res://Build.tscn").instantiate()
	vp.add_child(main)
	if main.cam != null:
		main.cam.zoom = Vector2(1.5, 1.5)
	for i in 4:
		await get_tree().process_frame
	await _save("rl3_select")

	main._start_run("nail")
	for i in 4:
		await get_tree().process_frame
	await _save("rl3_empty")

	main.auto_build(5)
	for i in 4:
		await get_tree().process_frame
	await _save("rl3_build")

	# 拖曳中的樣子
	if main.hand.size() > 0:
		main.drag_idx = 0
		main.drag_cell = Vector2i(9, 4)
		main.drag_valid = true
	for i in 3:
		await get_tree().process_frame
	await _save("rl3_drag")
	main.drag_idx = -1

	main.state = "fire"
	main._fire()
	for i in 90:
		await get_tree().physics_frame
	await _save("rl3_fire")

	main.combo = 16
	main.balls_left = 3
	main.score = 640
	for i in 3:
		await get_tree().process_frame
	await _save("rl3_combo")

	main.score = 1180
	main.combo = 21
	main.state = "roundwin"
	main.resolve_t = 9.0
	for i in 4:
		await get_tree().process_frame
	await _save("rl3_win")

	main.round_scores = [1180, 1350, 980]
	main.round_no = 4
	main.score = 1240
	main.target = 1360
	main.state = "over"
	for i in 4:
		await get_tree().process_frame
	await _save("rl3_over")

	# 三流派選單
	main.state = "select"
	for i in 4:
		await get_tree().process_frame
	await _save("rl3_school")

	get_tree().quit()


func _save(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + tag + ".png")
	print("saved ", tag, " ", img.get_width(), "x", img.get_height())