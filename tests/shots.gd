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
	# The game ship with an enabled Camera2D (that is what 画面揺れ drives), so the
	# 1.766x render has to come from the camera's zoom instead of canvas_transform:
	# canvas_transform is overwritten by any enabled camera in the same viewport.
	if main.cam != null:
		main.cam.zoom = Vector2(1080.0 / 720.0, 1920.0 / 1280.0)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	await _save("rl_select")

	main._choose_char(1)
	main.power = 0.62
	for i in 900:
		main._fire_ball()
		await get_tree().physics_frame
	await _save("rl_play")

	# Heat ramp demo: 3 / 6 / 10 / 10 chain on the live balls, one frame later the
	# visual has recoloured and the 10s are burning.
	var heat := [3, 6, 10, 10, 7]
	var idx := 0
	for child in main.get_children():
		if main._is_ball(child):
			child.set_meta("chain", heat[idx % heat.size()])
			idx += 1
	await get_tree().process_frame
	await get_tree().process_frame
	await _save("rl_heat")

	# Force the draft overlay: the stage target met, one frame to switch state.
	main.stage_won = main.run.stage_target()
	await get_tree().process_frame
	await get_tree().process_frame
	await _save("rl_draft")

	get_tree().quit()


func _save(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + tag + ".png")
	print("saved ", tag, " ", img.get_width(), "x", img.get_height())