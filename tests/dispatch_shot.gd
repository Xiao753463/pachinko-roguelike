extends Node2D

# v4.53 派遣點截圖：派系選擇（預算＋每隻耗費）、手牌（耗費徽章、點數不足）、HUD、說明視窗
#   godot --path <proj> res://tests/dispatch_shot.tscn

const G = preload("res://scripts/v4/geom.gd")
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
	game.state = "select"
	await _frames(3)
	await _save("v4_53_select")
	# 群獸流：手牌 大象(3) 麻雀(1) 犀牛(2) 海膽(1)，擺大象＋麻雀後只剩 1 點
	game.start_run("nail")
	game.hand.clear()
	game.deck.draw_pile.clear()
	game.deck.discard_pile.clear()
	for id in ["hedgehog", "armadillo", "armadillo", "armadillo", "urchin", "rhino", "sparrow", "elephant"]:
		game.deck.draw_pile.append(id)
	game._begin_ball()
	game.intro_t = 0.0
	await _frames(3)
	game.message_t = 0.0
	await _save("v4_53_hand_full")
	_place(0, Vector2i(6, 24))
	_place(1, Vector2i(10, 6))
	game.message_t = 0.0
	await _frames(3)
	await _save("v4_53_hand_spent")
	# 滑過不可擺的犀牛：說明視窗第一行顯示派遣耗費
	game.tip_pos = game._hand_rect(2).get_center()
	game._update_hover(game._hand_rect(2).get_center())
	await _frames(3)
	await _save("v4_53_tip")
	# 牌組被送光（v4.54 起補給站沒有下限）：手牌 0 張也要正常顯示
	game.tip_pos = Vector2(-1, -1)
	game._update_hover(Vector2(10, 10))
	game.deck.draw_pile.clear()
	game.deck.discard_pile.clear()
	game.hand.clear()
	game.ball_index += 1
	game._begin_ball()
	game.message_t = 0.0
	await _frames(3)
	await _save("v4_53_hand_empty")
	get_tree().quit()


func _place(hi: int, cell: Vector2i) -> void:
	var id := String(game.hand[hi]["id"])
	var idx: int = game.board.place(id, cell.x, cell.y, 0, -1)
	game._mark_placed(hi, idx)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved ", name)
