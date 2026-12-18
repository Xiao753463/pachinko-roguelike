extends Node2D

# 魔王關截圖：直接跳到第 3／6／9 關，看魔王主題場地、限制列、禁放區
#   godot --path <proj> res://tests/boss_test.tscn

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
	await _frames(8)
	game.level = 3
	game._start_level()
	await _frames(10)
	await _save("v4_35_boss_splash")
	await _frames(130)
	print("L3 boss=%s balls=%d tax=%.2f target=%d bun=%d mods=%s" % [
		game.boss, game.balls_max, game.score_tax, int(game.target), game.ban_rects.size(),
		str(game.boss_mods)])
	await _save("v4_30_boss_l3")
	game.level = 6
	game._start_level()
	await _frames(140)
	print("L6 boss=%s balls=%d tax=%.2f target=%d bun=%d mods=%s" % [
		game.boss, game.balls_max, game.score_tax, int(game.target), game.ban_rects.size(),
		str(game.boss_mods)])
	await _save("v4_30_boss_l6")
	game.level = 9
	game._start_level()
	await _frames(140)
	print("L9 boss=%s balls=%d tax=%.2f target=%d bun=%d mods=%s" % [
		game.boss, game.balls_max, game.score_tax, int(game.target), game.ban_rects.size(),
		str(game.boss_mods)])
	await _save("v4_30_boss_l9")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved ", name)
