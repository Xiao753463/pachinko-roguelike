extends Node2D

# v6.9 候選動物也會動：驗收截圖
#   godot --path <proj> res://tests/alive_shot.tscn
#   v69_hand   手牌裡的動物（呼吸＋小跳，四隻相位各不同）
#   v69_ghost  拖著獅子到草原：預覽本身就是活著的獅子＋綠底合法
#   v69_ghost_bad  拖到別人身上（綠→紅，獅子照樣在上面動）

var out := ProjectSettings.globalize_path("res://shots/")
var vp: SubViewport
var game: Node2D


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4).trim_suffix("/") + "/"
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1430)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _frames(6)
	game.start_run("nail")
	game.intro_t = 0.0
	game.message_t = 0.0
	await _frames(10)
	# 手牌固定四隻（天／陸／海各來一隻），看得到各自的小跳節奏
	game.deck.discard_pile = []
	game.deck.draw_pile = ["elephant", "crab", "lion", "parrot", "sparrow"]
	game.hand.clear()
	game._refill_hand()
	game.place_left = 99
	await _frames(40)
	await _save("v69_hand")

	# 拖著獅子到草原中央：綠底合法，預覽是活著的獅子
	var li := -1
	for i in game.hand.size():
		if String(game.hand[i]["id"]) == "lion":
			li = i
	if li >= 0:
		game.drag_idx = li
		game.drag_rot = 0
		game._drag_update(Vector2(360, 700))
		await _frames(26)
		await _save("v69_ghost")
		game.drag_idx = -1
		game.drag_pos = Vector2.ZERO
		game.queue_redraw()

	print("SHOT DONE")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	game.queue_redraw()
	game.overlay.queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out + name + ".png")
	print("saved " + name)
