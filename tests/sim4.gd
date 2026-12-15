extends Node2D

# v3.1 headless 量測：每顆球自動擺盤→確定→打一顆→下一顆→過關選獎勵
# godot --headless --fixed-fps 120 --path . "res://tests/sim4.tscn" -- school=0 levels=4

var main: Node2D = null
var school := 0
var max_levels := 4
var t := 0.0
const DT := 1.0 / 120.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("school="):
			school = int(a.substr(7))
		elif a.begins_with("levels="):
			max_levels = int(a.substr(7))
	main = load("res://Build.tscn").instantiate()
	main.debug = true
	add_child(main)
	await get_tree().process_frame
	main._start_run(String(PartsDB.SCHOOLS[school]["id"]))
	print("=== school=%d ===" % school)
	_run()


func _run() -> void:
	var last_level := 0
	while t < 1500.0:
		if main.level != last_level:
			last_level = main.level
			print("LEVEL %d target=%d" % [main.level, int(main.target)])
		match main.state:
			"build":
				main.auto_build()
				print("  ball %d parts=%d acc=%d" % [main.ball_index + 1,
					main._part_count(), int(main.level_score)])
				main._end_of_build()
				main.state = "aim"
				main.state_t = 0.0
			"settle":
				pass
			"over":
				print("OVER level=%d score=%d target=%d" %
					[main.level, int(main.level_score), int(main.target)])
				break
			"clear":
				print("ALLCLEAR level=%d" % main.level)
				break
			"reward":
				print("CLEAR level=%d score=%d target=%d" %
					[main.level, int(main.level_score), int(main.target)])
				main._take_reward(0)
				if main.level > max_levels:
					break
		await get_tree().physics_frame
		t += DT
	print("END t=%.0f" % t)
	get_tree().quit()
