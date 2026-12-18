extends Node2D

# v4.21 球種托盤截圖：模擬打到第 4 顆球，確認「已打完的球消失、托盤收短」
#   godot --path <proj> res://tests/tray_test.tscn

const OUT := "C:/Users/User/Doubao/chats/2026-12-14/new-chat/pachinko-roguelike/shots/"

var vp: SubViewport
var game: Node2D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1280)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _frames(4)
	game.start_run("nail")
	await _frames(4)
	game.auto_build(5)
	game.ball_index = 3
	game.level_score = 420.0
	game.message = "第 4/5 顆　只剩 2 顆球"
	game.message_t = 3.0
	await _frames(6)
	await _save("v4_22_tray_mid")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved ", name)
