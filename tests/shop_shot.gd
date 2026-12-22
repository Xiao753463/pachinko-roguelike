extends Node2D

# 只拍「金幣商店」一頁，方便快速迭代版面
#   godot --path <proj> res://tests/shop_shot.tscn

const OUT := "C:/Users/User/Doubao/chats/2026-12-14/new-chat/pachinko-roguelike/shots/"

var vp: SubViewport
var game: Node2D


func _ready() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1430)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _frames(3)
	game.school = "nail"
	game.deck = preload("res://scripts/v4/deck_mgr.gd").new(preload("res://scripts/v4/part_db.gd").deck_for("nail"))
	game.level = 1
	game.level_score = 610
	game.target = 500
	game.coin_total = 150
	game._open_shop()
	await _frames(4)
	await _save("v4_7_shop")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved " + name)
