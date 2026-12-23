extends Node2D

# 尺寸對照：麻雀（貼圖 2.0 格寬）、刺蝟（r19 程序繪製）、海膽（r15）、圓釘
#   godot --path <proj> res://tests/size_shot.tscn   （不可加 headless）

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
	b.place("sparrow", 2, 18, 0)
	b.place("hedgehog", 6, 18, 0)
	b.place("urchin", 10, 18, 0)
	b.place("sparrow", 14, 18, 0)
	await _frames(10)
	await _save("v4_86_size_cmp")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved ", name, " ", img.get_size())