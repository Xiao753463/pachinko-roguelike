extends Node2D

# v4.77 斜擺佔格驗收截圖：場上兩隻大象斜擺（30°／45°）＋抓在手上 45° 的逐格預覽
#   godot --path <proj> res://tests/tilt_shot.tscn   （不可加 headless）

const OUT := "C:/Users/User/Doubao/chats/2026-12-14/new-chat/pachinko-roguelike/shots/"

var vp: SubViewport
var game: Node2D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1430)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _frames(4)
	game.start_run("nail")
	game.state = "build"
	game.intro_t = 0.0
	await _frames(6)
	var b = game.board
	b.place("elephant", 2, 7, 30)
	b.place("elephant", 14, 12, 45)
	await _frames(10)
	await _save("v4_77_tilt_parts")
	game.hand.append({"id": "elephant", "placed": false, "part": -1})
	game.drag_idx = game.hand.size() - 1
	game.drag_rot = 45
	game.drag_cell = Vector2i(6, 19)
	game.drag_valid = true
	game.queue_redraw()
	await _frames(6)
	await _save("v4_77_tilt_ghost")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved ", name, " ", img.get_size())