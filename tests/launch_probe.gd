extends Node2D
# v6.3 屋頂圓弧發射探針
#   1) 解析預測（LaunchRail.simulate）：力道 0%～100% 各自的脫軌 theta 與 (vx, vy)
#   2) 實跑（真的 _launch + 物理）：力道 100% 與 58% 的脫軌點，確認和預測一致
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
	print("=== 幾何：cx=%.1f cy=%.1f r=%.1f 發射道高=%.1f g=%.1f ===" % [
		G.ARC_CX, G.ARC_CY, G.RAIL_R_PATH, nr.lane_len, float(nr.grav)])
	print("=== 解析預測（力道 → 脫軌） ===")
	for i in 11:
		var p := float(i) / 10.0
		var v0: float = lerpf(G.LAUNCH_V_MIN, G.LAUNCH_V_MAX, p)
		var sim: Dictionary = nr.simulate(v0)
		var vel: Vector2 = sim["vel"]
		var pos: Vector2 = (sim["pts"] as PackedVector2Array)[(sim["pts"] as PackedVector2Array).size() - 1]
		print("p=%.1f v0=%.0f  %s  theta=%7.1f°  脫軌點=(%.0f,%.0f)  (vx,vy)=(%.0f,%.0f)" % [
			p, v0, String(sim["why"]), rad_to_deg(float(sim["th"])), pos.x, pos.y, vel.x, vel.y])

	print("=== 實跑（120Hz） ===")
	for pw in [1.0, 0.58]:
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
		var max_y := 99999.0
		var det_pos := Vector2.ZERO
		var det_vel := Vector2.ZERO
		var looked_left := 99999.0
		while f < 260 and is_instance_valid(b):
			var on_rail: bool = b.has_meta("lrail")
			if on_rail and b.position.x < looked_left:
				looked_left = b.position.x
			if not on_rail and not det:
				det = true
				det_pos = b.position
				det_vel = b.linear_velocity
				# 由脫軌點回推 theta（球心在圓上的角度）
				var th := atan2(det_pos.y - G.ARC_CY, det_pos.x - G.ARC_CX)
				print("power=%.2f 脫軌 theta=%.1f° 點=(%.0f,%.0f) (vx,vy)=(%.0f,%.0f) 貼軌最左 x=%.0f" % [
					pw, rad_to_deg(th), det_pos.x, det_pos.y, det_vel.x, det_vel.y, looked_left])
			if det and b.position.y < max_y:
				max_y = b.position.y
			if f % 15 == 0 and det:
				print("  E%-3d x=%7.1f y=%7.1f vx=%7.1f vy=%7.1f" % [f, b.position.x, b.position.y,
					b.linear_velocity.x, b.linear_velocity.y])
			f += 1
			await get_tree().physics_frame
		if is_instance_valid(b):
			print("  power=%.2f 結束 y=%.1f（最高點 y=%.1f）" % [pw, b.position.y, max_y])
		await get_tree().process_frame
	print("PROBE done")
	get_tree().quit()
