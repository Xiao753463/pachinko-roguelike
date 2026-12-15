extends Node2D

# v3.1 BUILD-RUN 截圖（1080×1920），不可 --headless
#   godot --path <proj> res://tests/shots4.tscn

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
	await _save("rl4_select")

	main._start_run("nail")
	for i in 4:
		await get_tree().process_frame
	main.auto_build(6)
	for i in 4:
		await get_tree().process_frame
	await _save("rl4_build")

	if main.hand.size() > 0:
		for i in main.hand.size():
			if not bool(main.hand[i]["placed"]):
				main.drag_idx = i
				main.drag_rot = 0
				break
		main._drag_update(Vector2(300, 430))
	for i in 3:
		await get_tree().process_frame
	await _save("rl4_drag")
	main.drag_idx = -1

	main._end_of_build()
	main.state = "fire"
	main._launch()
	for i in 200:
		await get_tree().physics_frame
	await _save("rl4_fire")

	main.combo = 17
	for i in 3:
		await get_tree().process_frame
	await _save("rl4_combo")

	main.level = 3
	main.level_score = 1850
	main.target = 1392
	main._open_reward()
	for i in 4:
		await get_tree().process_frame
	await _save("rl4_reward")

	main.state = "over"
	main.level_scores = [1240, 1180, 1850]
	main.combo_best = 31
	main.ball_index = 4
	for i in 4:
		await get_tree().process_frame
	await _save("rl4_over")
	get_tree().quit()


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved " + name)
