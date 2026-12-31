extends Node2D

# v7.0 集球槽定位探針：把球在指定 x 結算，印出槽位、球最後位置與縮放

const G = preload("res://scripts/v4/geom.gd")

var vp: SubViewport
var game: Node2D


func _ready() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1430)
	add_child(vp)
	game = load("res://Game.tscn").instantiate()
	vp.add_child(game)
	for i in 6:
		await get_tree().process_frame
	game.start_run("nail")
	game.intro_t = 0.0
	for i in 4:
		await get_tree().process_frame
	game.board.reset()
	game.state = "build"
	print("land slot w=", game.catch_bin.slot_w(), " FX0=", G.FX0, " FX1=", G.FX1)
	for q in [[250.0, 3], [300.0, 4], [340.0, 5], [380.0, 5]]:
		var b = game.balls.spawn(Vector2(float(q[0]), 900.0), Vector2.ZERO)
		if b == null:
			print("spawn fail")
			continue
		b.position = Vector2(float(q[0]), G.LAND_Y + 6.0)
		game.balls._settle(b, game.balls.SETTLE_LANDED)
		for i in 30:
			await get_tree().process_frame
		print("x=%.0f want_slot=%d got_slot=%s pos=(%.1f, %.1f) scale=%.3f bin=%d" % [
			float(q[0]), int(q[1]), str(b.get_meta("bin_slot", -1)),
			b.position.x, b.position.y, b.scale.x, game.catch_bin.total()])
	var t := 0
	for s in game.catch_bin.stacks.size():
		t += game.catch_bin.stacks[s].size()
		if game.catch_bin.stacks[s].size() > 0:
			print("slot %d has %d" % [s, game.catch_bin.stacks[s].size()])
		print("bin gp=", game.catch_bin.global_position, " balls gp=", game.balls.global_position, " bin pos=", game.catch_bin.position, " balls pos=", game.balls.position)
	print("cam zoom=", game.cam.zoom, " cam pos=", game.cam.position, " cam offset=", game.cam.offset)
	for s2 in game.catch_bin.stacks.size():
		for b in game.catch_bin.stacks[s2]:
			if is_instance_valid(b) and b is CanvasItem:
				print("ball slot=", s2, " local=", b.position, " global=", b.global_position, " scale=", b.scale, " visible=", b.visible)
	print("expect slot3 center=", game.catch_bin.slot_ball_pos(3, 0), " -> global ", game.catch_bin.to_global(game.catch_bin.slot_ball_pos(3, 0)))
	print("PROBE DONE total=%d" % t)
	get_tree().quit()
