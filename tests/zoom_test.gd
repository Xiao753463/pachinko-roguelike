extends Node2D

# 發射鏡頭截圖：自動拉滿後放開發射，抓兩張飛行中的畫面
#   godot --path <proj> res://tests/zoom_test.tscn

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
	game.auto_build(6)
	await _frames(4)
	game._launch(1.0)
	await _frames(30)
	await _save("v4_23_zoom_flight")
	game.level_score = 1180.0
	await _frames(4)
	await _save("v4_25_flight_score_hi")
	# 連擊牌固定在放大視窗右上角
	game.score.combo = 26
	await _frames(3)
	await _save("v4_29_flight_combo")
	game.score.combo = 0
	game.level_score = 2400.0
	await _frames(4)
	await _save("v4_25_flight_score_top")
	# 達標爆牌：先彈大、再甩出左上角
	game.level_score = game.target
	game.gate_t = 0.0
	await _frames(4)
	await _save("v4_28_gate_pop")
	await _frames(26)
	await _save("v4_28_gate_fly")
	game.gate_t = -1.0
	game.level_score = 2400.0
	await _frames(50)
	await _save("v4_23_zoom_flight_b")
	await _frames(120)
	await _save("v4_23_zoom_settle")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved ", name)
