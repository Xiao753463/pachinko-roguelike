extends Node2D

# 自由旋轉截圖：把三角板／長條板擺成不同角度，確認 15 度旋轉的畫法與佔格
#   godot --path <proj> res://tests/rot_test.tscn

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
	print("foot wedge@0=", b.foot("wedge", 0), " @30=", b.foot("wedge", 30), " @60=", b.foot("wedge", 60))
	b.place("wedge", 1, 6, 30)
	b.place("wedge", 8, 6, 75)
	b.place("plate", 1, 12, 30)
	b.place("plate", 7, 12, 60)
	await _frames(12)
	await _save("v4_32_rot_free")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved ", name)
