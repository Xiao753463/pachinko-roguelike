extends Node2D

# 細網格對照圖：28×38 格（每格 20.3px），零件像素尺寸不變，擺放位置更細
#   godot --path <proj> res://tests/grid_test.tscn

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
	await _frames(6)
	var b = game.board
	print("cells=", G_COLS(), "x", G_ROWS(), " cell=%.2f" % G_CELL())
	b.place("wedge", 3, 9, 30)
	b.place("wedge", 20, 9, 60)
	b.place("plate", 2, 16, 15)
	b.place("plate", 17, 16, 75)
	b.place("arc_plate", 9, 14, 0)
	b.place("boost", 6, 26, 0)
	b.place("accel", 18, 26, 0)
	b.place("hole_gold", 11, 34, 0)
	await _frames(12)
	await _save("v4_34_grid_dense")
	get_tree().quit()


func G_COLS() -> int:
	return 28


func G_ROWS() -> int:
	return 38


func G_CELL() -> float:
	return 610.0 / 30.0


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved ", name)
