extends Node2D

# Headless autoplay harness for the v1.0 night-market loop.
#   godot --headless --fixed-fps 120 --path <proj> res://tests/sim.tscn -- char=0 power=0.62 limit=240 bet=10
# Every round: bet the fixed amount, let the reel settle, then pull the lever at
# the same strength and record whether the ball lands in a slot.

const DT := 1.0 / 120.0

var main: Node2D
var t := 0.0
var last_report := -999.0
var char_idx := 0
var power := 0.62
var randpow := false       # 毎投でパワーを変える（実プレイに近い着地分布を測る）
var limit := 240.0
var bet := 10
var free_every := 0     # >0: add bet to the stake before firing (追加投注 test)
var noslot := false     # measure the landing-x distribution: drop the slot row
var live_max := 0.0
var logged_round := -1
var prev_paid := 0
var logged_level := -1
var trace := false
var trace_t := 0.0
var stop_delay := 0.9   # リールを止めるまでの秒数（手動停止の代用）
var rich := false       # 持玉を切らさない（分布測定用に投数を稼ぐ）
var nogoal := false     # 過關条件を外して長い一巡を測る（回收率の見積り用）
var landings: Array[float] = []
var flights: Array[float] = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("char="):
			char_idx = int(a.substr(5))
		elif a == "randpow":
			randpow = true
		elif a.begins_with("power="):
			power = float(a.substr(6))
		elif a.begins_with("limit="):
			limit = float(a.substr(6))
		elif a.begins_with("bet="):
			bet = int(a.substr(4))
		elif a.begins_with("add="):
			free_every = int(a.substr(4))
		elif a.begins_with("noslot"):
			noslot = true
		elif a.begins_with("trace"):
			trace = true
		elif a.begins_with("rich"):
			rich = true
		elif a.begins_with("nogoal"):
			nogoal = true
	main = load("res://Main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	if nogoal:
		main.goal_tray = 1000000
	main._choose_char(char_idx)
	main.bet = bet
	print("=== char=%d power=%.2f bet=%d add=%d ===" % [char_idx, power, bet, free_every])
	_run()


func _run() -> void:
	var live_start := -1.0
	var stop_at := 0.0
	while t < limit:
		match main.game_state:
			"bet":
				main.bet = mini(bet, maxi(RunState.BET_MIN, main.held_balls))
				main._press_draw()
				stop_at = t + stop_delay
			"draw":
				# 手動停止の代わり: 一定時間まわしてから止める。
				if t >= stop_at and not main.reel_locking:
					main._stop_reel()
			"add":
				if free_every > 0 and main.round_no % free_every == 0:
					main._press_add()
				if noslot:
					main._clear_slots()
				main.power = randf_range(0.45, 0.95) if randpow else power
				main._fire_now()
				live_start = t
			"resolve":
				if logged_round != main.round_no:
					logged_round = main.round_no
					landings.append(main.land_x)
					flights.append(main.flight_t)
					print("  #%d 倍率×%-2d 投=%d x=%6.1f マス×%.2f %s t=%.1fs 持玉=%d" %
						[main.round_no, main.drawn_mult, main.stake, main.land_x, main.hit_mult,
						"HIT " if main.result_hit else "miss", main.flight_t, main.held_balls])
					# 過關門檻の検討用: 1 投ぶんの払い出し（下注は別途引く）
					print("PAY %d %d" % [main.round_no, int(main.total_paid) - prev_paid])
					prev_paid = int(main.total_paid)
			"live":
				if live_start >= 0.0:
					live_max = maxf(live_max, t - live_start)
				if trace and main.round_no <= 3:
					trace_t += DT
					if trace_t >= 0.15:
						trace_t = 0.0
						for b in main.get_children():
							if main._is_ball(b):
								print("    t=%.2f p=(%.0f,%.0f) v=(%.0f,%.0f)" %
									[t - live_start, b.position.x, b.position.y,
									b.linear_velocity.x, b.linear_velocity.y])
			"levelup":
				if logged_level != main.run.level:
					logged_level = main.run.level
					print("LEVELUP -> 第%d關 t=%.0f bets=%d chips=%d（帶進 +%d）" %
						[main.run.level + 1, t, main.round_no, main.held_balls, main.carry_in])
			"clear":
				_report_end()
				print("ALLCLEAR t=%.0f bets=%d" % [t, main.round_no])
				return
			"over":
				_report_end()
				return
		await get_tree().physics_frame
		t += DT
		if rich:
			main.held_balls = maxi(main.held_balls, 300)
		if t - last_report >= 30.0:
			last_report = t
			print("t=%3.0f 持玉=%4d 投=%2d 倍率=×%-2d 格=%d 第%d投 中=%d アウト=%d 連鎖best=%d 回収=%.0f%%" %
				[t, main.held_balls, main.stake, main.drawn_mult, main.slot_rects.size(),
				main.round_no, main.slot_hits, main.misses, main.combo_best,
				100.0 * float(main.total_paid) / maxf(1.0, float(main.staked_total))])
	print("TIMEOUT t=%.0f 持玉=%d 第%d投" % [t, main.held_balls, main.round_no])
	_report_end()


func _report_end() -> void:
	print("END t=%.1f 持玉=%d 第%d投 中=%d アウト=%d 最高単発=%d 総出玉=%d 最高連鎖=%d" %
		[t, main.held_balls, main.round_no, main.slot_hits, main.misses, main.best_pay,
		main.won_balls, main.combo_best])
	print("staked=%d paid=%d 回収率=%.1f%%" % [main.staked_total, main.total_paid,
		100.0 * float(main.total_paid) / maxf(1.0, float(main.staked_total))])
	var keys: Array = main.mult_draws.keys()
	keys.sort()
	var line := "倍率別: "
	for k in keys:
		var d := int(main.mult_draws[k])
		var h := int(main.mult_hits.get(k, 0))
		line += "×%d %d/%d(%.0f%%) " % [k, h, d, 100.0 * float(h) / maxf(1.0, float(d))]
	print(line)
	print("flight max=%.2fs" % live_max)
	print("終わり方: 入賞 %d / アウト口 %d / レーン落下 %d / 3秒停止回収 %d" %
		[main.slot_hits, main.misses - main.fail_lane - main.fail_stuck, main.fail_lane, main.fail_stuck])
	if not main.cross_x.is_empty():
		var bins := [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
		var fsum := 0.0
		for x in main.cross_x:
			bins[clampi(int((x - 55.0) / 61.0), 0, 9)] += 1
		for f in flights:
			fsum += f
		print("通過 x 分布 (55〜665 を 10 分割): %s  n=%d" % [str(bins), main.cross_x.size()])
		var mn := 9999.0
		var mx := -9999.0
		var sum := 0.0
		for x in main.cross_x:
			mn = minf(mn, x)
			mx = maxf(mx, x)
			sum += x
		print("  通過 x min=%.0f max=%.0f avg=%.0f" % [mn, mx, sum / float(main.cross_x.size())])
		var near := 0
		var pegs_right := 0
		for p in main.pegs:
			if p.x > 600.0:
				pegs_right += 1
		print("  釘 %d 本（x>600 は %d 本）" % [main.pegs.size(), pegs_right])
		if not flights.is_empty():
			print("平均飛行 %.2fs" % (fsum / float(flights.size())))
		for w in [40.0, 56.0, 78.0]:
			var wr := float(w)
			var total := wr * 5.0 + 6.0 * 4.0
			var lo := 360.0 - total * 0.5
			var hi := lo + total
			var c := 0
			for x in main.cross_x:
				if x >= lo and x <= hi:
					c += 1
			print("  中央 5格×%.0fpx (%.0f..%.0f) → %.0f%%" % [wr, lo, hi,
				100.0 * float(c) / float(main.cross_x.size())])
		# 下段は 10 等分なので、着地点がどこでも必ずどこかのマスに入る。
		# 倍率マスの数と、その回の期待倍率（マス平均）を出す。
		for m in [2, 4, 6, 8, 16]:
			var k := int(main.run.slot_count(m))
			var rest := float(RunState.CELLS - k)
			var avg_small := 0.0
			var wsum := 0.0
			for i in RunState.SMALL_MULTS.size():
				avg_small += float(RunState.SMALL_MULTS[i]) * float(RunState.SMALL_WEIGHTS[i])
				wsum += float(RunState.SMALL_WEIGHTS[i])
			avg_small /= wsum
			var avg := (float(k) * float(m) + rest * avg_small) / float(RunState.CELLS)
			print("  ×%-2d 倍率マス %d/10・残り平均 %.2f → マス平均 %.2f×" % [m, k, avg_small, avg])
	_finish()


func _finish() -> void:
	await get_tree().process_frame
	get_tree().quit()