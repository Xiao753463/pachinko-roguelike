extends Node2D

# v4.59 園方設施截圖：有設施的盤面（含魔王關封條）、設施一覽（跟動物並排比辨識度）、說明視窗、開場卡「園方新設施」
#   godot --path <proj> res://tests/hazard_shot.tscn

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
	game.start_run("nail")
	await _frames(4)
	# 1. 開場卡：第 5 關（一般卡＋吸震墊）、第 7 關（監視器、逆風扇）、第 6 關魔王（封條）
	for lv in [5, 7, 6]:
		game.level = lv
		game._start_level()
		await _frames(30)
		await _save("v4_59_intro_l%d" % lv)
	# 2. 第 9 關盤面：全部設施＋2 格封條＋魔王膠囊
	game.level = 9
	game._start_level()
	game.intro_t = 0.0
	game.message_t = 0.0
	await _frames(6)
	await _save("v4_59_board_l9")
	# 3. 設施一覽：清空盤面，6 種設施和幾隻動物並排
	game.level = 4
	game._start_level()
	game.intro_t = 0.0
	game.message_t = 0.0
	var b = game.board
	b.reset()
	game.coins.clear()
	game._seed_slots()
	b.place_hazard("camera", 4, 4, 0)
	b.place("sparrow", 12, 4, 0)
	b.place("eagle", 16, 2, 0)
	b.place_hazard("fence", 2, 12, 0)
	b.place_hazard("fence", 10, 12, 30)
	b.place("hedgehog", 18, 12, 0)
	b.place_hazard("pad", 2, 18, 30)
	b.place("rhino", 12, 18, 0)
	b.place_seed("stone", 20, 19)
	b.place_hazard("glue", 2, 24, 0)
	b.place("snail", 12, 24, 0)
	b.place_hazard("fan", 20, 22, 0)
	b.place_hazard("fan", 4, 29, 0)
	b.place("urchin", 14, 30, 0)
	b.slot_seals = {2: true, 7: true}
	var fp: Vector2i = b.foot("clam", 0)
	var w := (G.FX1 - G.FX0) / float(G.LAND_CELLS)
	var cx := int(floor((G.FX0 + 7.5 * w - G.FX0) / G.CELL)) - 1
	b.place("clam", cx, G.ROWS - fp.y, 0)
	await _frames(6)
	await _save("v4_59_showcase")
	# 4. 說明視窗：電擊柵欄、監視器、封條格
	game.state = "build"
	for id in ["fence", "camera", "fan"]:
		var idx := -1
		for p in b.parts:
			if b.alive(p) and String(p["id"]) == id:
				idx = int(p["idx"])
				break
		var c: Vector2 = b.raw_center_of(b.parts[idx])
		game.tip_pos = c
		game._update_hover(c)
		game.overlay.queue_redraw()
		await _frames(3)
		await _save("v4_59_tip_%s" % id)
	var sx: float = G.FX0 + 2.5 * w
	var sp := Vector2(sx, G.LAND_Y + 18.0)
	game.tip_pos = sp
	game._update_hover(sp)
	game.overlay.queue_redraw()
	await _frames(3)
	await _save("v4_59_tip_seal")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved ", name)
