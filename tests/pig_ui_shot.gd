extends Node2D

# 基本珠貼圖在 UI（發射預覽、球種列、手牌/商店圖示）的驗收截圖
#   godot --path <proj> --fixed-fps 60 res://tests/pig_ui_shot.tscn   （不可加 headless）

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
	await _frames(8)
	await _save("v4_89_pig_ui")
	# 圖鑑（球種頁）也截一張
	game.state = "codex"
	game.codex_tab = 1
	await _frames(8)
	await _save("v4_89_pig_codex")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved ", name)