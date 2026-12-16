extends Node2D

# 零件型錄截圖：把每一類零件都擺上去，用來檢查比例、形狀、分類與分層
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

	# 上層・輔助（不碰撞）
	game.board.place("magnet", 0, 0, 0, -1)
	game.board.place("focus", 3, 0, 0, -1)

	# 中層・固定碰撞件
	game.board.place("peg", 0, 3, 0, -1)
	game.board.place("peg_big", 1, 3, 0, -1)
	game.board.place("plate", 2, 3, 0, -1)
	game.board.place("plate", 5, 3, 90, -1)
	game.board.place("wedge", 0, 5, 0, -1)
	game.board.place("wedge", 2, 5, 90, -1)
	game.board.place("pyramid", 4, 5, 0, -1)
	game.board.place("arc_plate", 6, 5, 0, -1)
	game.board.place("arc_plate", 8, 5, 180, -1)

	# 中層・主動彈射件
	game.board.place("mushroom", 10, 3, 0, -1)
	game.board.place("spring_kick", 11, 3, 0, -1)
	game.board.place("spring_kick", 11, 4, 90, -1)

	# 中層・機械裝置
	game.board.place("rotor", 0, 8, 0, -1)
	game.board.place("rotor", 3, 8, 90, -1)
	game.board.place("lever", 5, 8, 0, -1)
	game.board.place("wheel", 8, 8, 0, -1)

	# 中層・得分／特殊
	game.board.place("score_target", 10, 8, 0, -1)
	game.board.place("mult_peg", 12, 8, 0, -1)
	game.board.place("hole_1", 0, 11, 0, -1)
	game.board.place("combo_peg", 2, 11, 0, -1)
	game.board.place("splitter", 4, 11, 0, -1)
	game.board.place("portal", 6, 11, 0, -1)
	game.board.place("portal", 8, 11, 0, -1)
	game.board.place("gold_peg", 10, 11, 0, -1)

	# 下層・經過效果（球穿過即生效，可放盤面任意處）
	game.board.place("accel", 0, 14, 0, -1)
	game.board.place("decel", 3, 14, 0, -1)
	game.board.place("boost", 6, 14, 0, -1)

	# 下層・洞口（貼結算列）
	game.board.place("hole_1", 0, 18, 0, -1)
	game.board.place("hole_copy", 2, 18, 0, -1)
	game.board.place("hole_chain", 4, 18, 0, -1)
	game.board.place("hole_gold", 6, 18, 0, -1)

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
