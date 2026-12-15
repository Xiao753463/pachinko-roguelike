extends Node2D

# Headless autoplay harness.
# Runs the real Main scene, always takes card #1 at the draft, and fires at a
# fixed power. Used to check for runtime errors, stuck balls and run pacing.
#   godot --headless --fixed-fps 120 --path <proj> res://tests/sim.tscn

const DT := 1.0 / 120.0

var main: Node2D
var t := 0.0
var last_report := -999.0
var char_idx := 0
var power := 0.55
var limit := 300.0
var max_shake := 0.0
var shake_frames := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("char="):
			char_idx = int(a.substr(5))
		elif a.begins_with("power="):
			power = float(a.substr(6))
		elif a.begins_with("limit="):
			limit = float(a.substr(6))
	main = load("res://Main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main._choose_char(char_idx)
	main.power = power
	print("=== char=%d power=%.2f ===" % [char_idx, power])
	_run()


func _run() -> void:
	while t < limit:
		if main.game_state == "draft":
			var before: int = main.stage
			main._apply_pick(0)
			print("  DRAFT picked -> t=%.1f cleared_stage=%d 出玉=%d 持玉=%d best_combo=%d ball=%s relics=%s" %
				[t, before, main.won_balls, main.held_balls, main.combo_best, main.run.ball_id, str(main.run.relics)])
		elif main.game_state == "won" or main.game_state == "lost":
			print("END state=%s t=%.1f stage=%d 出玉=%d 持玉=%d best_combo=%d" %
				[main.game_state, t, main.stage, main.won_balls, main.held_balls, main.combo_best])
			print("shots=%d general=%d start=%d attack=%d jackpots=%d recycled=%d" %
				[main.shots_fired, main.general_hits, main.start_hits, main.attack_hits, main.jackpot_count, main.recycled_balls])
			print("shake max=%.2fpx active=%.1f%% of frames" % [max_shake, 100.0 * float(shake_frames) / maxf(1.0, t * 120.0)])
			_finish()
			return
		main._fire_ball()
		await get_tree().physics_frame
		t += DT
		# Shake telemetry: proves the feedback actually fires and how hard.
		var off: float = main.cam.offset.length() if main.cam != null else 0.0
		if off > 0.01:
			shake_frames += 1
			max_shake = maxf(max_shake, off)
		if t - last_report >= 30.0:
			last_report = t
			print("t=%3.0f st=%d tgt=%d sw=%d 出玉=%d 持玉=%d 場上=%d combo=%d best=%d stuck=%d jp=%d base=%.1f%%" %
				[t, main.stage, main.run.stage_target(), main.stage_won, main.won_balls, main.held_balls,
				main.active_balls, main.combo, main.combo_best, main.recycled_balls, main.jackpot_count,
				(100.0 * float(main.general_hits * main.run.pay_general() + main.start_hits * main.run.pay_start()) / maxf(1.0, float(main.shots_fired)))])
	print("TIMEOUT t=%.0f stage=%d 出玉=%d" % [t, main.stage, main.won_balls])
	_finish()


func _finish() -> void:
	await get_tree().process_frame
	get_tree().quit()