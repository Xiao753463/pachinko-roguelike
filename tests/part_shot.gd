extends Node

# v4.38 零件碰撞體對齊截圖（不可 --headless，要加 --debug-collisions 才看得到碰撞體）：
#   godot --path . --debug-collisions res://tests/part_shot.tscn
# 每一列是一種零件（旋轉靶／擺動槓桿／轉盤／弧形板），三欄分別是 0°／45°／90°，
# 碰撞體（Godot 除錯藍色）必須疊在畫出來的形狀上。

const OUT := "res://shots/"
const ROWS := ["hummingbird", "turtle", "hamster", "snake"]  # v4.45 猴子不再是擺動桿
const ROTS := [0, 45, 90]

var game: Node2D


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await _frames(4)
	game.start_run("nail")
	await _frames(4)
	game.board.reset()  # 清掉起始釘，畫面只留測試零件
	game.coins.clear()
	for r in ROWS.size():
		for c in ROTS.size():
			game.board.place(String(ROWS[r]), c * 8 + 1, r * 8 + 2, int(ROTS[c]))
	game.hand.clear()
	await _frames(20)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT + "v4_38_part_colliders.png"))
	print("saved v4_38_part_colliders")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
