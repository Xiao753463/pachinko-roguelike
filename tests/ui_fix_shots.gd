extends Node2D

# v4.37 UI 落差修正截圖：封面文字、擺盤手牌標題、魔王關訊息膠囊位置、魔王關 3 顆球結算
#   godot --path <proj> res://tests/ui_fix_shots.tscn

var OUT := ProjectSettings.globalize_path("res://shots/")

var vp: SubViewport
var game: Node2D


func _ready() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1280)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	await _frames(6)
	# 0. 還沒開局就從封面開圖鑑、開 F1 debug 面板：不得有腳本錯誤（deck 仍是 null）
	_key(KEY_C)
	await _frames(4)
	await _save("v4_37_codex_cover")
	_key(KEY_F1)
	await _frames(4)
	_key(KEY_F1)
	_key(KEY_ESCAPE)
	await _frames(4)
	print("cover codex roundtrip state=%s deck_null=%s" % [game.state, game.deck == null])
	# 1. 封面：共 9 關、沒有右鍵丟棄
	await _save("v4_37_select")
	game.start_run("nail")
	await _frames(10)
	# 2. 一般關擺盤：手牌標題「放 1 張上機台」、底部「最多 5 顆球／關」
	game.message_t = 0.0
	await _frames(4)
	await _save("v4_37_build")
	# 3. 第 9 關（必有球數限制）：進場警報結束後，開球訊息畫在限制列下方
	game.level = 9
	game._start_level()
	await _frames(130)
	print("L9 boss=%s balls_max=%d message_t=%.2f msg=%s" % [game.boss, game.balls_max, game.message_t, game.message])
	await _save("v4_37_boss_msg")
	# 4. 魔王關失敗結算：3 顆球
	game.ball_scores = [120.0, 80.0, 95.0]
	game.ball_index = 3
	game.level_scores = [600.0, 640.0, 295.0]
	game.state = "over"
	await _frames(4)
	await _save("v4_37_over_3balls")
	get_tree().quit()


func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	game._unhandled_input(ev)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved ", name)
