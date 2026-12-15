extends Node2D

# v3 BUILD-RUN 的 headless 量測：自動擺盤 → 打完 5 顆球 → 印出分數。
# 用法（從專案根）:
#   godot --headless --fixed-fps 120 --path . "res://tests/sim3.tscn" -- school=0 rounds=6

var main: Node2D = null
var school := 0
var rounds := 6
var t := 0.0
const DT := 1.0 / 120.0
var fired := 0
var log_lines: Array = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("school="):
			school = int(a.substr(7))
		elif a.begins_with("rounds="):
			rounds = int(a.substr(7))
	main = load("res://Build.tscn").instantiate()
	main.debug = true
	add_child(main)
	await get_tree().process_frame
	main._start_run(String(PartsDB.SCHOOLS[school]["id"]))
	main.auto_build()
	print("=== school=%d %s ===" % [school, String(PartsDB.SCHOOLS[school]["name"])])
	_run()


func _run() -> void:
	var last_round := 0
	while t < 480.0:
		if main.round_no != last_round:
			last_round = main.round_no
			print("ROUND %d target=%d parts=%d" % [main.round_no, int(main.target),
				main.placed.size()])
		match main.state:
			"build":
				main.state = "fire"
				fired = 0
			"fire":
				if main.balls_left > 0 and main.ball_nodes.size() == 0:
					main._fire()
					fired += 1
			"roundwin":
				print("CLEAR round=%d score=%d target=%d combo_best=%d" %
					[main.round_no, int(main.score), int(main.target), main.combo_best])
				main.state = "build"
				main._next_round()
				main.auto_build()
				if main.round_no > rounds:
					break
			"over":
				print("OVER round=%d score=%d target=%d combo_best=%d hits=%d" %
					[main.round_no, int(main.score), int(main.target), main.combo_best, main.total_hits])
				break
		await get_tree().physics_frame
		t += DT
	print("END t=%.0f rounds=%d" % [t, main.round_no])
	get_tree().quit()