extends Node2D

# Renders the UI states at 1080x1920 (1.5x of the 720x1280 9:16 layout).
# Run WITHOUT --headless: it needs a real render target.
#   godot --path <proj> res://tests/shots.tscn

const OUT := "C:/Users/User/Doubao/chats/2026-12-14/new-chat/"

var vp: SubViewport
var main: Node2D


func _ready() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(1080, 1920)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.transparent_bg = false
	add_child(vp)
	main = load("res://Main.tscn").instantiate()
	vp.add_child(main)
	# The game ships with an enabled Camera2D (that is what 画面揺れ drives), so the
	# 1.5x render has to come from the camera's zoom instead of canvas_transform:
	# canvas_transform is overwritten by any enabled camera in the same viewport.
	if main.cam != null:
		main.cam.zoom = Vector2(1080.0 / 720.0, 1920.0 / 1280.0)
	for i in 3:
		await get_tree().process_frame
	await _save("rl_select")

	# 開局 → 投注 → 抽選（回転中） → 停止 → スロット設置 → 1 球発射。
	main._choose_char(1)
	main.bet = RunState.BET_DEFAULT
	main._press_draw()
	for i in 20:
		await get_tree().process_frame
	await _save("rl_draw")        # 回転中（押して止める前）
	main._stop_reel()
	while main.game_state == "draw" and (main.drawn_mult == 0 or main.draw_t < 0.15):
		await get_tree().process_frame
	await _save("rl_reveal")      # 停止して倍率が出た瞬間（DRAW_HOLD の途中）
	while main.game_state == "draw":
		await get_tree().process_frame
	for i in 4:
		await get_tree().process_frame
	await _save("rl_stop")        # 停止直後（入賞口が出たところ）

	# ×16（1 格・虹色）の見え方も 1 枚。
	main._clear_slots()
	main._build_slots(1, 16)
	await get_tree().process_frame
	await _save("rl_16")
	main._clear_slots()
	main._build_slots(main.run.slot_count(main.drawn_mult), main.drawn_mult)
	await get_tree().process_frame

	main.power = 0.72
	main._fire_now()
	for i in 240:
		await get_tree().physics_frame
	await _save("rl_play")

	# 連鎖 heat の見え方（3 / 6 / 10 = 燃焼）。
	for child in main.get_children():
		if main._is_ball(child):
			child.set_meta("chain", 12)
	await get_tree().process_frame
	await get_tree().process_frame
	await _save("rl_heat")

	# 結算カード。
	if main.game_state == "live":
		main._resolve_round(true, 12)
		await get_tree().process_frame
		await get_tree().process_frame
		await _save("rl_result")

	main.game_state = "over"
	await get_tree().process_frame
	await get_tree().process_frame
	await _save("rl_over")

	# 關卡達成（換關）画面
	main.run.level = 1
	main.goal_tray = main.run.level_goal()
	main.game_state = "levelup"
	main.resolve_t = 9.0
	await get_tree().process_frame
	await get_tree().process_frame
	await _save("rl_levelup")

	# 過關画面（持玉が目標に届いた場合）
	main.held_balls = main.goal_tray + 12
	main.game_state = "clear"
	await get_tree().process_frame
	await get_tree().process_frame
	await _save("rl_clear")

	get_tree().quit()


func _save(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + tag + ".png")
	print("saved ", tag, " ", img.get_width(), "x", img.get_height())