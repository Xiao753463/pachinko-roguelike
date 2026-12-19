extends Node2D

# v4.52 補給站「送走夥伴」截圖：按鈕、送走清單、送走後、代幣不足、牌組到下限、大量種類（6 欄）
#   godot --path <proj> res://tests/sell_shot.tscn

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
	game.start_run("nail")
	await _frames(4)
	game.level = 2
	game.coin_total = 150
	game._open_shop()
	game._update_hover(game.SHOP_SELL.get_center())
	await _frames(3)
	await _save("v4_52_shop_sell_btn")
	game._toggle_sell()
	game._update_hover(game._sell_rect(3, game._sell_ids().size()).get_center())
	await _frames(3)
	await _save("v4_52_sell_panel")
	game._sell_card("armadillo")
	game._sell_card("armadillo")
	await _frames(3)
	await _save("v4_52_sell_after")
	game.coin_total = 30
	game._sell_card("rhino")
	await _frames(3)
	await _save("v4_52_sell_broke")
	game.coin_total = 999
	while game._deck_size() > game.SELL_MIN_DECK:
		game._sell_card(String(game._sell_ids()[0]))
	game._sell_card(String(game._sell_ids()[0]))
	await _frames(3)
	await _save("v4_52_sell_min")
	# 大量種類：每種夥伴各 1 張（6 欄小格）
	game.deck.draw_pile.clear()
	game.deck.discard_pile.clear()
	for id in DB_ids():
		game.deck.draw_pile.append(String(id))
	game._update_hover(Vector2(5, 5))
	await _frames(3)
	await _save("v4_52_sell_many")
	get_tree().quit()


func DB_ids() -> Array:
	return load("res://scripts/v4/part_db.gd").card_ids()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved ", name)
