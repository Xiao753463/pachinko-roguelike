extends Node2D
# v6.5 平頂＋小圓角發射探針
#   1) 解析預測（LaunchRail.simulate）：力道 0%～100% 各自的離手點、落點 x
#   2) 實跑（真的 _launch + 物理）：力道 100% 與 58% 的離手點與落點，確認和預測一致
# 跑法：godot --headless --fixed-fps 120 --path . res://tests/launch_probe.tscn

var game: Node2D

const G = preload("res://scripts/v4/geom.gd")


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame

	var nr = preload("res://scripts/v4/launch_rail.gd").new()
	print("=== 幾何：TR=(%.0f,%.0f) TL=(%.0f,%.0f) r=%.1f 平頂 y=%.0f 發射道高=%.1f g=%.1f ===" % [
		G.CORNER_TR_X, G.CORNER_Y, G.CORNER_TL_X, G.CORNER_Y, G.RAIL_R_PATH,
		G.RAIL_FLAT_Y, nr.lane_len, float(nr.grav)])
	print("=== 解析預測（力道 → 離手 → 落點） ===")
	for i in 11:
		var p := float(i) / 10.0
		var v0: float = G.launch_speed(p)
		var sim: Dictionary = nr.simulate(v0)
		var vel: Vector2 = sim["vel"]
		var pos: Vector2 = (sim["pts"] as PackedVector2Array)[(sim["pts"] as PackedVector2Array).size() - 1]
		var land: Vector2 = sim["land"]
		print("p=%.1f v0=%.0f  %s  theta=%7.1f°  離手=(%.0f,%.0f)  (vx,vy)=(%.0f,%.0f)  落點 x=%.0f" % [
			p, v0, String(sim["why"]), rad_to_deg(float(sim["th"])), pos.x, pos.y, vel.x, vel.y, land.x])

	print("=== 實跑（120Hz） ===")
	for pw in [1.0, 0.85, 0.7, 0.58, 0.4, 0.1]:
		game.balls.clear_all()
		game.state = "build"
		game.fire()
		game._launch(pw)
		var b: RigidBody2D = game.balls.balls[0] if game.balls.balls.size() > 0 else null
		if b == null:
			print("power=%.2f 沒有球" % pw)
			continue
		var f := 0
		var det := false
		var det_pos := Vector2.ZERO
		var det_vel := Vector2.ZERO
		var min_y := 99999.0
		var land_x := -1.0
		while f < 320 and is_instance_valid(b):
			var on_rail: bool = b.has_meta("lrail")
			if not on_rail and not det:
				det = true
				det_pos = b.position
				det_vel = b.linear_velocity
				print("power=%.2f 離手點=(%.0f,%.0f) (vx,vy)=(%.0f,%.0f)" % [
					pw, det_pos.x, det_pos.y, det_vel.x, det_vel.y])
			if det and b.position.y < min_y:
				min_y = b.position.y
			if det and land_x < 0.0 and b.position.y >= G.FY0:
				land_x = b.position.x
			if det and b.position.y < min_y:
				min_y = b.position.y
			f += 1
			await get_tree().physics_frame
		if is_instance_valid(b):
			print("  power=%.2f 落點 x=%.0f（最高 y=%.1f）結束=(%.0f,%.0f)" % [
				pw, land_x, min_y, b.position.x, b.position.y])
		else:
			print("  power=%.2f 落點 x=%.0f（最高 y=%.1f）球已結算消失" % [pw, land_x, min_y])
		await get_tree().process_frame
	print("PROBE done")
	get_tree().quit()
