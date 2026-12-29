extends Node2D
# 發射軌跡探針：球離軌（交給物理）後，印出第 0／15 幀的 (x, y, vx, vy)，並檢查 y 是否先變小再變大
# 跑法：godot --headless --fixed-fps 120 --path . res://tests/launch_probe.tscn

var game: Node2D


func _ready() -> void:
	game = load("res://Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.start_run("nail")
	await get_tree().process_frame
	for pw in [1.0, 0.5, 0.1]:
		game.balls.clear_all()
		game.state = "build"
		game.fire()
		game._launch(pw)
		var b: RigidBody2D = game.balls.balls[0] if game.balls.balls.size() > 0 else null
		if b == null:
			print("power=%.1f 沒有球" % pw)
			continue
		print("=== power=%.1f  起點=(%.1f,%.1f) gvel=%s ===" % [pw, b.position.x, b.position.y, str(b.get_meta("gvel"))])
		var out := -1
		var f := 0
		var start_y := 0.0
		var min_y := 99999.0
		var min_at := 0
		while f < 140:
			var on_rail: bool = b.has_meta("gpath") and (b.get_meta("gpath") as Array).size() > 0
			if out < 0 and not on_rail:
				out = 0
				start_y = b.position.y
				min_y = start_y
				min_at = 0
				print("離軌出口 x=%.1f y=%.1f vx=%.1f vy=%.1f" % [b.position.x, b.position.y, b.linear_velocity.x, b.linear_velocity.y])
			elif out >= 0:
				out += 1
				if b.position.y < min_y:
					min_y = b.position.y
					min_at = out
				if out in [0, 5, 10, 15, 20, 30, 45, 60]:
					print("E%-2d x=%7.2f y=%7.2f vx=%8.2f vy=%8.2f" % [out, b.position.x, b.position.y,
						b.linear_velocity.x, b.linear_velocity.y])
			f += 1
			await get_tree().physics_frame
		print("最高點 y=%.1f（比出口低 %.1f）發生在第 %d 幀；結束 y=%.1f" % [min_y, start_y - min_y, min_at, b.position.y])
		await get_tree().process_frame
	get_tree().quit()
