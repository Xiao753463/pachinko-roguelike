extends Node2D
# 貼軌發射探針（v6.2）：印出「發射道 → 拱門 → 脫軌」的逐幀 (x, y, vx, vy)、
# 貼軌最左點、脫軌點與脫軌後的最高點，用來確認：
#   1) 出手瞬間 vx=0、vy<0（純垂直向上）
#   2) 貼軌期間 x 只在拱門上才會變小（發射道 x 固定）
#   3) 力道越大 → 貼軌越久、繞過左肩 → 落點越靠左
# 跑法：godot --headless --fixed-fps 120 --path . res://tests/launch_probe.tscn

var game: Node2D


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame
	for pw in [1.0, 0.8, 0.6, 0.4, 0.1]:
		game.balls.clear_all()
		game.state = "build"
		game.fire()
		game._launch(pw)
		var b: RigidBody2D = game.balls.balls[0] if game.balls.balls.size() > 0 else null
		if b == null:
			print("power=%.1f 沒有球" % pw)
			continue
		print("=== power=%.1f 起點=(%.1f,%.1f) lrail=%s ===" % [pw, b.position.x, b.position.y, str(b.get_meta("lrail"))])
		var out := -1
		var f := 0
		var min_x := 99999.0
		var min_x_s := 0.0
		var start_y := 0.0
		var min_y := 99999.0
		var min_at := 0
		while f < 200:
			var on_rail: bool = b.has_meta("lrail")
			if on_rail:
				var s := float((b.get_meta("lrail") as Dictionary)["s"])
				if b.position.x < min_x:
					min_x = b.position.x
					min_x_s = s
				if f in [0, 5, 10, 15, 20, 30, 45, 60]:
					print("R%-2d s=%6.1f x=%7.2f y=%7.2f v=%7.1f" % [f, s, b.position.x, b.position.y,
						float((b.get_meta("lrail") as Dictionary)["v"])])
			elif out < 0:
				out = 0
				start_y = b.position.y
				min_y = start_y
				min_at = 0
				print("脫軌 x=%.1f y=%.1f vx=%.1f vy=%.1f（貼軌最左 x=%.1f @ s=%.0f）" % [b.position.x, b.position.y,
					b.linear_velocity.x, b.linear_velocity.y, min_x, min_x_s])
			else:
				out += 1
				if b.position.y < min_y:
					min_y = b.position.y
					min_at = out
				if out in [0, 5, 10, 15, 20, 30, 45, 60, 90]:
					print("E%-2d x=%7.2f y=%7.2f vx=%8.2f vy=%8.2f" % [out, b.position.x, b.position.y,
						b.linear_velocity.x, b.linear_velocity.y])
			if not is_instance_valid(b):
				break
			f += 1
			await get_tree().physics_frame
		print("脫軌後最高點 y=%.1f（比脫軌點高 %.1f）在第 %d 幀" % [min_y, start_y - min_y, min_at])
		await get_tree().process_frame
	get_tree().quit()
