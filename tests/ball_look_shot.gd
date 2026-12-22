extends Node

# v4.41 球種外觀截圖（不可 --headless）：12 種球凍結排兩排，下方手動放幾片彩帶與火痕，
# 確認彩帶珠／福袋珠／節拍珠的新外觀與彩帶痕跡
#   godot --path . res://tests/ball_look_shot.tscn

const BDB = preload("res://scripts/v4/ball_db.gd")
const OUT := "res://shots/v4_41_balls.png"

var game: Node2D


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await _frames(4)
	game.start_run("nail")
	await _frames(4)
	game.loadout = ["confetti", "bag", "beat", "ember", "basic"]
	game.hover_ball = 0
	var ids: Array = ["basic"] + BDB.SPECIALS
	for i in range(ids.size()):
		var col := i % 6
		var row := i / 6
		var b = game.balls.spawn(Vector2(120.0 + float(col) * 96.0, 380.0 + float(row) * 110.0), Vector2.ZERO,
			BDB.tint(String(ids[i])), 0, {}, String(ids[i]))
		if b != null:
			b.freeze = true
		if col == 5:
			# 場上上限 6 顆：截圖用，把已凍結的球移出清單（節點留著畫）
			game.balls.balls.clear()
	for i in range(5):
		game.add_mark("confetti", Vector2(150.0 + float(i) * 50.0, 640.0), 26.0, {"pts": 30.0, "combo": 0})
		game.add_mark("ember", Vector2(150.0 + float(i) * 50.0, 720.0), 8.0, {"pts": 0.0, "combo": 2})
	await _frames(4)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT))
	print("saved " + OUT)
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
