extends Node

# v4.36 痕跡截圖（不可 --headless）：發射彩帶珠、火焰珠，飛行中各拍一張，確認彩帶／火痕照常畫出（v4.41 油膩珠改彩帶珠）
#   godot --path . res://tests/mark_shot.tscn

const OUT := "res://shots/"

var game: Node2D


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await _frames(4)
	game.start_run("nail")
	await _frames(4)
	game.auto_build(4)
	game.loadout = ["confetti", "ember", "basic", "basic", "basic"]
	game.ball_index = 0
	await _fly_and_shoot("v4_41_confetti_trail")
	await _fly_and_shoot("v4_41_ember_trail")
	print("mark_shot done")


func _fly_and_shoot(name: String) -> void:
	while game.state != "build":
		await get_tree().process_frame
	game.auto_build(1)
	game.fire()
	await get_tree().create_timer(1.6).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT + name + ".png"))
	print("saved " + name + "  confetti_marks=%d ember_marks=%d" % [game.confetti_marks.size(), game.ember_marks.size()])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
