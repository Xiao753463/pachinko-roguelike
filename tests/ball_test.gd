extends Node2D

# 球種參數截圖：開圖鑑的球種頁，確認基本珠已跟彈簧珠同參數
#   godot --path <proj> res://tests/ball_test.tscn

const OUT := "C:/Users/User/Doubao/chats/2026-12-14/new-chat/pachinko-roguelike/shots/"
const BDB = preload("res://scripts/v4/ball_db.gd")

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
	await _frames(8)
	print("basic=", BDB.def("basic"))
	print("rubber=", BDB.def("rubber"))
	game.state = "codex"
	game.codex_tab = 1
	await _frames(10)
	await _save("v4_36_ball_codex")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved ", name)
