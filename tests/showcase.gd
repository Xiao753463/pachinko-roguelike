extends Node2D

# 零件型錄截圖：把每一種零件都擺一顆上去，用來檢查比例與形狀
#   godot --path <proj> res://tests/showcase.tscn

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
	game.board.reset()

	# 上層・場
	game.board.place("magnet", 1, 0, 0, -1)
	game.board.place("focus", 5, 0, 0, -1)
	game.board.place("accel", 9, 1, 0, -1)
	game.board.place("decel", 9, 3, 0, -1)

	# 中層・碰撞
	game.board.place("spring", 1, 6, 0, -1)
	game.board.place("spring", 4, 6, 90, -1)
	game.board.place("gold_peg", 5, 7, 0, -1)
	game.board.place("rotor", 8, 6, 0, -1)
	game.board.place("rotor", 12, 6, 90, -1)
	game.board.place("mult_peg", 1, 9, 0, -1)
	game.board.place("combo_peg", 4, 9, 0, -1)
	game.board.place("splitter", 7, 9, 0, -1)
	game.board.place("peg", 10, 9, 0, -1)
	game.board.place("peg_big", 12, 9, 0, -1)

	# 三角形零件（新增）
	game.board.place("wedge", 1, 13, 0, -1)
	game.board.place("wedge", 5, 13, 90, -1)
	game.board.place("pyramid", 9, 13, 0, -1)
	game.board.place("pyramid", 12, 13, 0, -1)

	# 下層・洞口
	game.board.place("hole_1", 0, 16, 0, -1)
	game.board.place("hole_chain", 3, 16, 0, -1)
	game.board.place("hole_gold", 6, 16, 0, -1)

	await _frames(6)
	await _save("v4_0_showcase")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved " + name)
