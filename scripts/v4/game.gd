extends Node2D

# =====================================================================
# GameManager：遊戲流程（抽牌 → 布局 → 固定發射 → 物理 → 結算 → 下一顆）
# 一關 5 顆球，同關機台保留，過關才清空。發射器固定在機台右側。
# =====================================================================

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")
const PG = preload("res://scripts/v4/part_geom.gd")
const BoardScript = preload("res://scripts/v4/board.gd")
const BallScript = preload("res://scripts/v4/ball_mgr.gd")
const ScoreScript = preload("res://scripts/v4/score_mgr.gd")
const DeckScript = preload("res://scripts/v4/deck_mgr.gd")
const BDB = preload("res://scripts/v4/ball_db.gd")

const UI_FONT_PATH := "res://assets/ui_font.otf"
const BALLS_PER_LEVEL := 5
const HAND_SIZE := 8
# 每顆球最多只能放 3 個零件（0～3 個自由決定，想少放就少放）
const PLACE_PER_BALL := 3
const LEVELS := 6
const TARGET_BASE := 950.0
const TARGET_GROW := 1.12

const C_BG := Color("#070a10")
const C_CAB := Color("#111825")
const C_CAB_IN := Color("#0c131d")
const C_FIELD := Color("#0a131f")
const C_GRID := Color(1, 1, 1, 0.045)
const C_NEON := Color("#42e2c8")
const C_WARM := Color("#ffc857")
const C_MAGENTA := Color("#ff5f9e")
const C_TEXT := Color("#dce7f2")
const C_DIM := Color("#7d93a8")
const C_DIMMER := Color("#54687d")

const HAND_Y := 1000.0
const TILE_H := 70.0
const BTN_MAIN := Rect2(250, 1086, 220, 50)
const INFO_BOX := Rect2(40, 1086, 196, 50)
const SCORE_BOX := Rect2(484, 1086, 196, 50)

const SHAKE_FIRE := 1.2
const SHAKE_HIT := 2.0
const SHAKE_BIG := 3.6
const SHAKE_CAP := 6.5
const SHAKE_DECAY := 13.0
const FX_MAX := 420

var ui_font: Font = null
var cam: Camera2D = null
var board = null
var balls = null
var score = null
var deck = null
var overlay: Node2D = null
var fx_layer: FxLayer = null
var fx: Array = []
var floaters: Array = []
var shake_amp := 0.0
var shake_phase := 0.0

var state := "select"
var school := "nail"
var level := 1
var level_score := 0.0
var target := TARGET_BASE
var ball_index := 0
var ball_scores: Array = []
var level_scores: Array = []

var hand: Array = []
var drag_idx := -1
var drag_rot := 0
var drag_cell := Vector2i(-1, -1)
var drag_valid := false
var place_left := PLACE_PER_BALL
var move_idx := -1
var move_rot := 0
var move_origin := Vector2i(-1, -1)

var aim_t := 0.0
var pull := 0.0          # 拉把拉伸量 0..1（力道）
var pull_auto := true    # true = 程式自動拉到底（鍵盤／按鈕／測試）
var pull_drag := false   # true = 玩家正在拖曳拉把
var hover_idx := -1
var hover_card := -1
var tip_pos := Vector2(-1, -1)   # 截圖測試用：指定說明視窗的游標位置
var state_t := 0.0
var message := ""
var message_t := 0.0
var reward_opts: Array = []
var debug := false
var total_hits := 0
var total_splits := 0
var shot_paths: Array = []
var show_path := true          # 是否顯示前幾次球路（P 鍵切換）
var combo_lv := 0              # 目前連擊燃燒階級（10／20／30／50）
var flame_tick := 0
# 特殊球種：每關擲出 5 顆球的球種組（基本＋special_slots 顆特殊）
var loadout: Array = []
var special_slots := 1
var oil_marks: Array = []      # 油痕 {p, used, life}
var ember_marks: Array = []    # 火痕 {p, used, life}
var web_shots: Array = []      # 蜘蛛絲殘影 {a, b, t}
var hover_ball := -1           # 游標停在 HUD 球數列上（顯示球種說明）
var ball_tip_pos := Vector2(-1, -1)


func _ready() -> void:
	cam = Camera2D.new()
	cam.position = Vector2(G.VIEW_W * 0.5, G.VIEW_H * 0.5)
	add_child(cam)
	board = BoardScript.new()
	add_child(board)
	score = ScoreScript.new()
	balls = BallScript.new()
	balls.setup(self, board, score)
	add_child(balls)
	fx_layer = FxLayer.new()
	add_child(fx_layer)
	overlay = Overlay.new()
	overlay.host = self
	add_child(overlay)
	seed(Time.get_ticks_usec())
	queue_redraw()


# =====================================================================
# 流程
# =====================================================================
func start_run(school_id: String) -> void:
	school = school_id
	deck = DeckScript.new(DB.deck_for(school_id))
	level = 1
	level_score = 0.0
	level_scores.clear()
	ball_scores.clear()
	score.reset_run()
	total_hits = 0
	total_splits = 0
	_start_level()


func _start_level() -> void:
	board.reset()
	shot_paths.clear()
	combo_lv = 0
	oil_marks.clear()
	ember_marks.clear()
	web_shots.clear()
	# 路障先撒（會佔中層格線），接著的起始釘會避開它們
	board.seed_obstacles(mini(9, 5 + level), 4200 + level * 31)
	_seed_base_pegs()
	loadout = _roll_loadout()
	target = roundf(TARGET_BASE * pow(TARGET_GROW, float(level - 1)))
	level_score = 0.0
	ball_index = 0
	ball_scores.clear()
	_begin_ball()


# 每關的球種組：5 顆球，其中 special_slots 顆是特殊球（其餘基本）
func _roll_loadout() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9900 + level * 37 + int(special_slots) * 5
	var arr: Array = []
	for i in range(BALLS_PER_LEVEL):
		arr.append(BDB.BASIC)
	var n := mini(BALLS_PER_LEVEL, maxi(0, special_slots))
	for i in range(n):
		var id: String = String(BDB.SPECIALS[rng.randi_range(0, BDB.SPECIALS.size() - 1)])
		var slot := rng.randi_range(0, BALLS_PER_LEVEL - 1)
		arr[slot] = id
	return arr


func cur_ball_type() -> String:
	if ball_index >= 0 and ball_index < loadout.size():
		return String(loadout[ball_index])
	return BDB.BASIC


func _seed_base_pegs() -> void:
	# 起始只給 10 顆釘子：隨機分布、彼此至少隔一格，其餘全靠玩家自己蓋。
	# 用關卡當亂數種子，同一關重跑時位置不變（方便測試重現）。
	var rng := RandomNumberGenerator.new()
	rng.seed = 7100 + level * 13
	var placed: Array = []
	var tries := 0
	while placed.size() < 10 and tries < 600:
		tries += 1
		var cx := rng.randi_range(0, G.COLS - 1)
		var cy := rng.randi_range(5, 14)
		if board.blocked_cell(cx, cy):
			continue
		if board.ob_cells.has(Vector2i(cx, cy)):
			continue
		var ok := true
		for q in placed:
			if absi(int(q.x) - cx) + absi(int(q.y) - cy) < 2:
				ok = false
				break
		if not ok:
			continue
		placed.append(Vector2i(cx, cy))
		board.place_seed("peg", cx, cy)


func _begin_ball() -> void:
	if not hand.is_empty():
		_recycle_hand()
	_refill_hand()
	place_left = PLACE_PER_BALL
	score.begin_shot()
	combo_lv = 0
	state = "build"
	state_t = 0.0
	message = "第 %d 關　第 %d/%d 顆球｜%s　本球可放 %d 個零件" % [
		level, ball_index + 1, BALLS_PER_LEVEL,
		String(BDB.def(cur_ball_type()).get("name", "基本珠")), PLACE_PER_BALL]
	message_t = 3.4
	queue_redraw()


func _recycle_hand() -> void:
	# 牌是「圖紙」：放在機台上的實體零件留在盤面（跨顆保留），
	# 但圖紙本身在發射時回到棄牌堆，下一顆球還能再抽到同一種零件。
	# （若不回收，5 顆球 × 8 張會直接把牌庫抽乾。）
	for h in hand:
		deck.discard(String(h["id"]))
	hand.clear()


# 把手牌補到 HAND_SIZE：抽牌堆不夠時，deck.draw() 會先把棄牌堆洗回來再抽
func _refill_hand() -> void:
	var need := HAND_SIZE - hand.size()
	if need <= 0:
		return
	var drawn: Array = deck.draw(need)
	for id in drawn:
		hand.append({"id": String(id), "placed": false, "part": -1})


func fire() -> void:
	if state != "build":
		return
	_recycle_hand()
	state = "aim"
	aim_t = 0.0
	pull = 0.0
	pull_auto = true
	pull_drag = false
	state_t = 0.0
	message = "拉把蓄力…"
	message_t = 1.0


# 依拉把力道發射：power 0（最輕）～1（拉到底）
# 球在軌道上是被「導引」著跑的（不靠通道裡的物理碰撞），到弧線出口才交給物理，
# 這樣力道只影響進場速度，不會出現球在通道裡亂彈卡住。
func _launch(power: float) -> void:
	power = clampf(power, 0.0, 1.0)
	var btype := cur_ball_type()
	var ball = balls.spawn(Vector2(G.RAIL_CH_X, G.LAUNCH_Y), Vector2.ZERO,
		BDB.tint(btype), 0, {}, btype)
	state = "flying"
	state_t = 0.0
	pull_drag = false
	_add_shake(SHAKE_FIRE * (0.45 + 0.55 * power))
	if ball == null:
		return
	if BDB.eff(btype) == "spider":
		message = "蜘蛛珠：飛行中點一下盤面，射蜘蛛絲拉一次"
		message_t = 2.6
	ball.freeze = true
	var pth: Array = [Vector2(G.RAIL_CH_X, G.LAUNCH_Y)]
	if power < 0.3:
		# 力道不足：推到一半就滑回來，球滾回拉把重拉（不算一顆球）
		pth.append(Vector2(G.RAIL_CH_X, G.LAUNCH_Y - 470.0 * (power / 0.3)))
		ball.set_meta("gret", true)
		ball.set_meta("gvel", Vector2(0, 160))
	else:
		pth.append(Vector2(G.RAIL_CH_X, G.ARC_CY + 6.0))
		var rr := G.RAIL_CH_X - G.ARC_CX
		var steps := 16
		for i in range(1, steps + 1):
			var a := deg_to_rad(G.ARC_DEG) * float(i) / float(steps)
			pth.append(Vector2(G.ARC_CX + rr * cos(a), G.ARC_CY - rr * sin(a)))
		ball.set_meta("gret", false)
		ball.set_meta("gvel", Vector2(-1.0, 0.10).normalized() * (640.0 + 620.0 * power))
	ball.set_meta("gpath", pth)
	ball.set_meta("gi", 0)
	ball.set_meta("gspeed", 2400.0)


func _after_shot() -> void:
	var shot := roundf(score.shot_total)
	level_score += shot
	ball_scores.append(shot)
	ball_index += 1
	score.begin_shot()
	# 只要這顆球結算完就已經達到門檻，直接過關，不用把 5 顆球打完
	if level_score >= target or ball_index >= BALLS_PER_LEVEL:
		_finish_level()
	else:
		_begin_ball()


func _finish_level() -> void:
	level_scores.append(level_score)
	if level_score >= target:
		state = "levelclear"
		state_t = 0.0
		var early := ball_index < BALLS_PER_LEVEL
		if early:
			message = "第 %d 關 達標！用 %d/%d 顆球提前過關" % [level, ball_index, BALLS_PER_LEVEL]
		else:
			message = "第 %d 關 達標！" % level
		message_t = 2.4 if early else 2.0
		_add_shake(SHAKE_BIG)
		_add_fx(Vector2(360, 520), Vector2.ZERO, 0.8, C_NEON, 90.0, "ring")
	else:
		state = "over"
		state_t = 0.0


# =====================================================================
# 獎勵（第一階段：三選一，取代完整商店）
# =====================================================================
func _open_reward() -> void:
	state = "reward"
	state_t = 0.0
	reward_opts.clear()
	var pool := ["part", "part", "mult", "hand", "remove", "ball"]
	for i in range(pool.size() - 1, 0, -1):
		var j := randi() % (i + 1)
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	for k in 3:
		var kind := String(pool[k])
		match kind:
			"part":
				var all: Array = DB.deck_for(school)
				var pid := String(all[randi() % all.size()])
				reward_opts.append({"kind": "part", "id": pid, "name": "零件補給",
					"desc": "牌庫永久 +2 張「%s」。%s" % [String(DB.def(pid)["name"]),
						String(DB.def(pid)["desc"])]})
			"mult":
				reward_opts.append({"kind": "mult", "id": "", "name": "機台強化",
					"desc": "之後所有得分 ×1.12（目前 ×%.2f）" % score.machine_mult})
			"hand":
				reward_opts.append({"kind": "hand", "id": "", "name": "加大托盤",
					"desc": "每顆球多抽 1 張零件牌（目標：場上更好湊連段）"})
			"remove":
				reward_opts.append({"kind": "remove", "id": "", "name": "牌庫瘦身",
					"desc": "永久移除牌庫裡 1 張普通零件，之後更容易抽到核心零件"})
			"ball":
				var nm := "球種擴充"
				var ds := "之後每關多 1 顆特殊球（目前每關 %d 顆，最多 4）" % special_slots
				if special_slots >= 4:
					nm = "特殊球庫"
					ds = "特殊球已滿 4 顆：改為每關再多 1 顆特殊球機會（＋1 顆）"
				reward_opts.append({"kind": "ball", "id": "", "name": nm, "desc": ds})
	queue_redraw()


func _take_reward(i: int) -> void:
	if i < 0 or i >= reward_opts.size():
		return
	var o: Dictionary = reward_opts[i]
	match String(o["kind"]):
		"part":
			var add: Array = [String(o["id"]), String(o["id"])]
			deck.add(add)
		"mult":
			score.machine_mult = minf(ScoreScript.MACHINE_CAP, score.machine_mult * 1.12)
		"hand":
			pass  # 手牌數量先固定 8（第一階段避免破壞抽牌節奏）
		"remove":
			_remove_common_card()
		"ball":
			special_slots = mini(4, special_slots + 1)
	if level >= LEVELS:
		state = "clear"
		state_t = 0.0
		_add_shake(SHAKE_BIG)
		return
	level += 1
	_start_level()


func _remove_common_card() -> void:
	var order: Array = ["peg", "peg_big", "plate", "accel", "decel", "hole_1"]
	for id in order:
		if deck.remove_one(String(id)):
			return


# =====================================================================
# 每幀
# =====================================================================
func _process(delta: float) -> void:
	message_t = maxf(0.0, message_t - delta)
	state_t += delta
	_update_shake(delta)
	_update_fx(delta)
	_update_floaters(delta)
	_update_special(delta)
	# 保險：任何時候回到擺盤卻沒手牌，就從抽牌堆／棄牌堆補滿，不會卡住空手
	if state == "build" and hand.is_empty() and deck != null and deck.total_cards() > 0:
		_refill_hand()
	match state:
		"aim":
			if pull_auto:
				aim_t += delta
				pull = clampf(aim_t / 0.22, 0.0, 1.0)
				if aim_t >= 0.22:
					_launch(1.0)
		"flying":
			if balls.alive_count() == 0:
				state = "settle"
				state_t = 0.0
		"settle":
			if state_t > 1.2:
				_after_shot()
		"levelclear":
			if state_t > 2.2:
				_open_reward()
	queue_redraw()
	if overlay != null:
		overlay.queue_redraw()


func _update_special(delta: float) -> void:
	# 油痕／火痕：用掉或超時就淡出移除
	_decay_marks(oil_marks, delta)
	_decay_marks(ember_marks, delta)
	# 蜘蛛絲殘影
	var j := web_shots.size() - 1
	while j >= 0:
		var w: Dictionary = web_shots[j]
		w["t"] = float(w["t"]) - delta
		if float(w["t"]) <= 0.0:
			web_shots.remove_at(j)
		j -= 1


func _decay_marks(arr: Array, delta: float) -> void:
	var i := arr.size() - 1
	while i >= 0:
		var m: Dictionary = arr[i]
		m["life"] = float(m["life"]) - delta
		if bool(m.get("used", false)) or float(m["life"]) <= 0.0:
			arr.remove_at(i)
		i -= 1


func _update_floaters(delta: float) -> void:
	var i := floaters.size() - 1
	while i >= 0:
		var q: Dictionary = floaters[i]
		q["t"] = float(q["t"]) + delta
		if float(q["t"]) >= float(q["life"]):
			floaters.remove_at(i)
		else:
			q["p"] = (q["p"] as Vector2) + Vector2(0, -36.0 * delta)
		i -= 1


func _update_fx(delta: float) -> void:
	var i := fx.size() - 1
	while i >= 0:
		var q: Dictionary = fx[i]
		q["t"] = float(q["t"]) + delta
		if float(q["t"]) >= float(q["life"]):
			fx.remove_at(i)
		else:
			var kind := String(q["k"])
			if kind == "flame":
				# 火焰往上飄一點，不受重力
				q["p"] = (q["p"] as Vector2) + (q["v"] as Vector2) * delta
				q["v"] = (q["v"] as Vector2) * (1.0 - 3.4 * delta)
			elif kind != "ring":
				q["p"] = (q["p"] as Vector2) + (q["v"] as Vector2) * delta
				q["v"] = (q["v"] as Vector2) * (1.0 - 2.2 * delta) + Vector2(0, 210.0 * delta)
		i -= 1
	if fx_layer != null:
		fx_layer.items = fx
		fx_layer.queue_redraw()


func _add_shake(amount: float) -> void:
	shake_amp = minf(SHAKE_CAP, maxf(shake_amp, amount))


func _update_shake(delta: float) -> void:
	if shake_amp <= 0.03:
		shake_amp = 0.0
		if cam != null and cam.offset != Vector2.ZERO:
			cam.offset = Vector2.ZERO
		return
	shake_amp *= exp(-SHAKE_DECAY * delta)
	shake_phase += delta * 62.0
	if cam != null:
		cam.offset = Vector2(sin(shake_phase * 1.31) * shake_amp,
			cos(shake_phase * 1.77) * shake_amp * 0.82)


# =====================================================================
# 彈珠回呼（由 ball_mgr 呼叫）
# =====================================================================
# =====================================================================
# 球路預覽：把前幾顆球實際走過的路徑畫在盤面上（擺盤時用來預測走向）
# =====================================================================
func _draw_prev_paths(font: Font) -> void:
	if not show_path or state == "select" or shot_paths.is_empty():
		return
	var path: Array = shot_paths[shot_paths.size() - 1]
	if path.size() < 3:
		return
	var col := Color(0.40, 0.86, 1.0, 0.55)
	for i in range(1, path.size()):
		draw_line(path[i - 1], path[i], col, 2.4)
	# 沿路畫小箭頭，看得出流向
	for i in range(6, path.size(), 6):
		var a: Vector2 = path[i - 1]
		var b: Vector2 = path[i]
		var dir := (b - a).normalized()
		if dir == Vector2.ZERO:
			continue
		var nrm := Vector2(-dir.y, dir.x) * 4.0
		var tip := Color(0.72, 0.96, 1.0, 0.7)
		draw_line(b, b - dir * 7.0 + nrm, tip, 1.5)
		draw_line(b, b - dir * 7.0 - nrm, tip, 1.5)
	draw_circle(path[0], 4.0, Color(0.5, 0.92, 1.0, 0.75))
	draw_arc(path[path.size() - 1], 7.0, 0.0, TAU, 16, Color(0.5, 0.92, 1.0, 0.75), 1.6)
	# 小標籤（只在有球路時出現）
	draw_string(font, Vector2(34, G.FY0 + 16.0), "球路預覽：上一顆球的路徑（P 開關）",
		HORIZONTAL_ALIGNMENT_RIGHT, 560, 10, Color(0.62, 0.92, 1.0, 0.70))


# =====================================================================
# 連擊燃燒：10 連擊起球會著火，越連越旺
# =====================================================================
func combo_level() -> int:
	var c: int = int(score.combo)
	if c >= 50:
		return 4
	if c >= 30:
		return 3
	if c >= 20:
		return 2
	if c >= 10:
		return 1
	return 0


func combo_fire_color(lv: int) -> Color:
	match lv:
		4:
			return Color("#fff3b0")
		3:
			return Color("#ff3b30")
		2:
			return Color("#ff8a1f")
		1:
			return Color("#ffd166")
	return Color("#7fd4ff")


# 由 ball_mgr 每幾幀呼叫一次，在球身上噴火焰粒子
func on_combo_flame(pos: Vector2, lv: int) -> void:
	var col: Color = combo_fire_color(lv)
	var off: Vector2 = Vector2(randf_range(-1.0, 1.0), randf_range(-0.3, 1.0)) * (G.BALL_R * 0.62)
	_add_fx(pos + off, Vector2(randf_range(-38.0, 38.0), randf_range(-90.0, -34.0)),
		0.26 + 0.06 * float(lv), col, 5.0 + 2.6 * float(lv), "flame")


func _combo_milestone(pos: Vector2, lv: int) -> void:
	var titles: Array = ["", "10 連擊・點火", "20 連擊・火舌", "30 連擊・烈焰", "50 連擊・火龍"]
	var col: Color = combo_fire_color(lv)
	_add_float(pos + Vector2(0, -34), titles[mini(lv, 4)], col, 17)
	_add_fx(pos, Vector2.ZERO, 0.85, col, 86.0, "ring")
	_add_fx(pos, Vector2.ZERO, 0.5, Color(1, 0.92, 0.66, 0.9), 46.0, "ring")
	_add_shake(SHAKE_BIG * 1.25)


func on_ball_hit(ball: RigidBody2D, p: Dictionary, d: Dictionary, gain: float) -> void:
	total_hits += 1
	var col: Color = d["color"]
	_add_fx(ball.position, ball.linear_velocity * 0.18, 0.26, col, 9.0, "pop")
	# 火花：沿著球的反方向噴 3 顆，碰撞才看得出來
	var back := -ball.linear_velocity.normalized()
	for i in 3:
		var jitter := Vector2(randf_range(-46.0, 46.0), randf_range(-58.0, 26.0))
		_add_fx(ball.position, back * randf_range(34.0, 78.0) + jitter, 0.17, col, 3.2, "spark")
	_add_float(ball.position, "+%d" % int(gain), col.lightened(0.25), 14)
	var lv := combo_level()
	if lv > combo_lv:
		combo_lv = lv
		_combo_milestone(ball.position, lv)
	if gain >= 40.0:
		_add_fx(ball.position, Vector2.ZERO, 0.42, C_WARM, 24.0, "ring")
		_add_shake(SHAKE_BIG * 0.7)
	else:
		_add_shake(SHAKE_HIT * 0.45)
	if debug and total_hits <= 12:
		print("HIT %s gain=%.0f" % [String(d["name"]), gain])


func on_ball_mult(ball: RigidBody2D, mult: float) -> void:
	_add_float(ball.position + Vector2(0, -16), "×%.1f" % mult, C_WARM, 17)
	_add_fx(ball.position, Vector2.ZERO, 0.45, C_WARM, 30.0, "ring")
	_add_shake(SHAKE_BIG)


func on_ball_split(src: RigidBody2D, _child: RigidBody2D) -> void:
	total_splits += 1
	_add_float(src.position + Vector2(0, -12), "分裂！", Color("#8ee6c8"), 15)
	_add_fx(src.position, Vector2.ZERO, 0.55, Color("#8ee6c8"), 30.0, "ring")
	_add_shake(SHAKE_BIG)


func on_field_trigger(ball: RigidBody2D, ctr: Vector2, d: Dictionary) -> void:
	var col: Color = d["color"]
	_add_float(ctr + Vector2(0, -6), String(d["tag"]), col, 13)
	_add_fx(ctr, Vector2.ZERO, 0.4, col, 22.0, "ring")
	if String(d["eff"]) == "accel":
		_add_float(ball.position, "+連擊", Color("#ff8fb1"), 12)


func on_ball_nudge(ball: RigidBody2D) -> void:
	_add_fx(ball.position, Vector2.ZERO, 0.3, C_MAGENTA, 16.0, "ring")


# =====================================================================
# 特殊球種的表現：油膩珠滴油、刀珠削路障、蜘蛛絲
# =====================================================================
func add_oil(pos: Vector2) -> void:
	oil_marks.append({"p": pos, "used": false, "life": 26.0})
	if oil_marks.size() > 160:
		oil_marks.remove_at(0)


func on_oil_hit(ball: RigidBody2D, at: Vector2) -> void:
	_add_fx(at, Vector2.ZERO, 0.3, Color("#ffd45e"), 16.0, "pop")
	_add_float(at + Vector2(0, -8), "油滑", Color("#ffd45e"), 12)


func add_ember(pos: Vector2) -> void:
	ember_marks.append({"p": pos, "used": false, "life": 8.0})
	if ember_marks.size() > 160:
		ember_marks.remove_at(0)


func on_ember_hit(ball: RigidBody2D, at: Vector2) -> void:
	_add_fx(at, Vector2.ZERO, 0.35, Color("#ff8a3d"), 20.0, "flame")
	_add_float(at + Vector2(0, -10), "+2 連擊 火痕", Color("#ff9d5a"), 12)


func on_fuse_burst(at: Vector2) -> void:
	_add_fx(at, Vector2.ZERO, 0.7, Color("#ff6b3d"), 74.0, "ring")
	_add_fx(at, Vector2.ZERO, 0.5, Color(1.0, 0.95, 0.7, 0.9), 40.0, "ring")
	for i in 10:
		_add_fx(at, Vector2(randf_range(-260, 260), randf_range(-300, 140)), 0.5,
			Color("#ff9d5a"), 6.0, "spark")
	_add_float(at + Vector2(0, -24), "炸！", Color("#ff6b3d"), 18)
	_add_shake(SHAKE_BIG * 1.4)


func on_lucky(ball: RigidBody2D, label: String, col: Color) -> void:
	_add_float(ball.position + Vector2(0, -16), "好運 " + label, col, 13)
	_add_fx(ball.position, Vector2.ZERO, 0.3, col, 18.0, "pop")


func on_obstacle_hit(ball: RigidBody2D, ctr: Vector2, hp: int, destroyed: bool) -> void:
	_add_fx(ctr, Vector2.ZERO, 0.24, Color("#ffb27a"), 12.0, "pop")
	for i in 2:
		_add_fx(ctr, Vector2(randf_range(-56, 56), randf_range(-56, 26)), 0.2, Color("#ffd0a0"), 3.0, "spark")
	_add_shake(SHAKE_HIT * 0.35)
	if destroyed:
		ball.set_meta("raw", float(ball.get_meta("raw")) + 55.0)
		score.add_combo(2)
		_add_float(ctr + Vector2(0, -10), "路障擊破 +55", C_WARM, 15)
		_add_fx(ctr, Vector2.ZERO, 0.55, C_WARM, 44.0, "ring")
		for i in 8:
			_add_fx(ctr, Vector2(randf_range(-120, 120), randf_range(-140, 40)), 0.55,
				Color("#ffbe7a"), 6.0, "spark")
		_add_shake(SHAKE_BIG)
	elif hp <= 4:
		_add_float(ctr + Vector2(0, -8), "路障 %d" % hp, C_MAGENTA.lightened(0.2), 12)


func on_web_shot(from: Vector2, to: Vector2) -> void:
	web_shots.append({"a": from, "b": to, "t": 0.75})
	if web_shots.size() > 2:
		web_shots.remove_at(0)
	_add_fx(from, Vector2.ZERO, 0.4, Color("#c9a6ff"), 26.0, "ring")
	_add_float(from + Vector2(0, -14), "蜘蛛絲！", Color("#c9a6ff"), 14)


# 力道不足：球滾回拉把（ball_mgr 已把它移除）→ 回到擺盤階段重拉，不算一顆球
func on_ball_returned() -> void:
	state = "build"
	state_t = 0.0
	pull_drag = false
	# 力道不足退回來時，手牌已在發射前收進棄牌堆，這裡要重新補滿
	# （抽牌堆空了就從棄牌堆洗回來），否則會變成空手無法擺盤
	_refill_hand()
	message = "力道不足，球滾回拉把——往下拉多一點再放（不消耗這顆球）"
	message_t = 2.6
	_add_float(Vector2(G.RAIL_CH_X, G.LAUNCH_Y - 40.0), "力道不足", C_MAGENTA, 14)
	queue_redraw()


func on_ball_landed(pos: Vector2, total: float, pocket: Dictionary, pmul: float) -> void:
	var col := C_NEON
	var label := "+%d" % int(total)
	if not pocket.is_empty():
		var pd: Dictionary = DB.def(String(pocket["id"]))
		col = pd["color"]
		label = "洞口 ×%.1f  +%d" % [pmul, int(total)]
		_add_fx(Vector2(pos.x, G.LAND_Y - 12.0), Vector2.ZERO, 0.55, col, 34.0, "ring")
		_add_shake(SHAKE_BIG)
	_add_float(Vector2(pos.x, G.LAND_Y - 40.0), label, col, 17)


# =====================================================================
# 輸入
# =====================================================================
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F1:
				debug = not debug
				return
			KEY_P:
				show_path = not show_path
				message = "球路預覽：%s" % ("開" if show_path else "關")
				message_t = 1.6
				queue_redraw()
				return
			KEY_R:
				if drag_idx >= 0 or move_idx >= 0:
					_rotate()
					return
				if state == "over" or state == "clear" or state == "select":
					start_run(school)
					return
			KEY_1:
				if state == "select":
					start_run(String(DB.SCHOOLS[0]["id"]))
				return
			KEY_2:
				if state == "select":
					start_run(String(DB.SCHOOLS[1]["id"]))
				return
			KEY_3:
				if state == "select":
					start_run(String(DB.SCHOOLS[2]["id"]))
				return
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if state == "build":
					fire()
				return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_on_press(get_global_mouse_position())
			else:
				_on_release(get_global_mouse_position())
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_on_right_click(get_global_mouse_position())
		elif event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP
				or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			if drag_idx >= 0 or move_idx >= 0:
				_rotate()
	elif event is InputEventMouseMotion:
		var mpos := get_global_mouse_position()
		if pull_drag and state == "aim":
			pull = clampf((mpos.y - G.KNOB_Y) / G.PULL_MAX, 0.0, 1.0)
			queue_redraw()
		_drag_update(mpos)
		_update_hover(mpos)


# 拉把的抓取範圍（比旋鈕大一點，比較好抓）
func _plunger_rect() -> Rect2:
	return Rect2(G.RAIL_CH_X - 42.0, G.KNOB_Y - 40.0, 84.0, 170.0)


# 游標懸浮：找出滑鼠下的零件或手牌，用來跳功能說明
func _update_hover(pos: Vector2) -> void:
	var hp := -1
	var hc := -1
	var hb := -1
	if state == "build":
		if drag_idx < 0 and move_idx < 0:
			hp = _part_at(pos)
			if hp < 0:
				hc = _hand_at(pos)
	if state != "select" and pos.y >= 84.0 and pos.y <= 114.0:
		for i in range(loadout.size()):
			if absf(pos.x - (252.0 + float(i) * 22.0)) <= 10.0:
				hb = i
	if hp != hover_idx or hc != hover_card or hb != hover_ball:
		hover_idx = hp
		hover_card = hc
		hover_ball = hb
		queue_redraw()
		if overlay != null:
			overlay.queue_redraw()


func _on_press(pos: Vector2) -> void:
	if state == "select":
		for i in DB.SCHOOLS.size():
			if _school_rect(i).has_point(pos):
				start_run(String(DB.SCHOOLS[i]["id"]))
				return
		return
	if state == "reward":
		for i in reward_opts.size():
			if _reward_rect(i).has_point(pos):
				_take_reward(i)
				return
		return
	if state == "flying" and pos.x >= G.FX0 - 12.0 and pos.x <= G.FX1 + 12.0 \
			and pos.y >= G.FY0 - 12.0 and pos.y <= G.LAND_Y:
		if balls.web_pull(pos):
			_add_fx(pos, Vector2.ZERO, 0.5, Color("#c9a6ff"), 34.0, "ring")
			return
	if state != "build":
		return
	if BTN_MAIN.has_point(pos):
		fire()
		return
	if _plunger_rect().has_point(pos):
		# 抓拉把：往下拖決定力道，放開才發射
		state = "aim"
		aim_t = 0.0
		pull = 0.0
		pull_auto = false
		pull_drag = true
		message = "往下拉拉把決定力道，放手發射"
		message_t = 2.2
		queue_redraw()
		return
	var hi := _hand_at(pos)
	if hi >= 0:
		if not bool(hand[hi]["placed"]):
			drag_idx = hi
			drag_rot = int(hand[hi].get("rot", 0))
			_drag_update(pos)
		return
	var pi := _part_at(pos)
	if pi >= 0:
		move_idx = pi
		move_rot = int(board.parts[pi]["rot"])
		move_origin = Vector2i(int(board.parts[pi]["cx"]), int(board.parts[pi]["cy"]))
		board.place_unoccupy(pi)
		_drag_update(pos)


func _on_release(pos: Vector2) -> void:
	if pull_drag and state == "aim":
		var p := pull
		pull_drag = false
		if p > 0.03:
			_launch(p)
		else:
			state = "build"
			message = "拉把沒拉開——再抓一次拉把"
			message_t = 1.8
		queue_redraw()
		return
	if drag_idx >= 0:
		if drag_valid:
			var id := String(hand[drag_idx]["id"])
			var idx: int = board.place(id, drag_cell.x, drag_cell.y, drag_rot, -1)
			hand[drag_idx]["placed"] = true
			hand[drag_idx]["part"] = idx
			place_left = maxi(0, place_left - 1)
			var layer := int(board.parts[idx]["layer"])
			_add_fx(board.center_of(board.parts[idx]), Vector2.ZERO, 0.4,
				Color(DB.LAYER_COLOR[layer]), 26.0, "ring")
			_add_shake(1.0)
			message = "本球可放 %d/%d 個零件" % [place_left, PLACE_PER_BALL]
			message_t = 1.4
		drag_idx = -1
		drag_valid = false
		queue_redraw()
	elif move_idx >= 0:
		if drag_valid:
			board.move_to(move_idx, drag_cell.x, drag_cell.y, move_rot)
		else:
			board.move_to(move_idx, move_origin.x, move_origin.y, move_rot)
		move_idx = -1
		drag_valid = false
		queue_redraw()


func _on_right_click(pos: Vector2) -> void:
	if state != "build":
		return
	var hi := _hand_at(pos)
	if hi >= 0:
		if not bool(hand[hi]["placed"]):
			deck.discard(String(hand[hi]["id"]))
			hand.remove_at(hi)
			# 丟一張就補一張（抽牌堆空了會自動從棄牌堆洗回來），手牌永遠維持滿版
			_refill_hand()
			_add_float(pos, "丟棄", C_MAGENTA, 13)
			queue_redraw()
		return
	var pi := _part_at(pos)
	if pi >= 0:
		board.remove_idx(pi)
		for h in hand:
			if int(h["part"]) == pi:
				h["placed"] = false
				h["part"] = -1
		_add_float(pos, "拆除", C_DIM, 13)
		queue_redraw()


func _rotate() -> void:
	if drag_idx >= 0:
		drag_rot = (drag_rot + 90) % 360
		hand[drag_idx]["rot"] = drag_rot
		_drag_update(get_global_mouse_position())
	elif move_idx >= 0:
		move_rot = (move_rot + 90) % 360
		_drag_update(get_global_mouse_position())
	queue_redraw()


func _drag_update(pos: Vector2) -> void:
	if drag_idx < 0 and move_idx < 0:
		return
	var id := ""
	var rot := 0
	if drag_idx >= 0:
		id = String(hand[drag_idx]["id"])
		rot = drag_rot
	else:
		id = String(board.parts[move_idx]["id"])
		rot = move_rot
	var d: Dictionary = DB.def(id)
	var fp: Vector2i = board.foot(id, rot)
	var cx := int(floor((pos.x - G.FX0) / G.CELL - float(fp.x) * 0.5 + 0.5))
	var cy := int(floor((pos.y - G.FY0) / G.CELL - float(fp.y) * 0.5 + 0.5))
	if String(d["shape"]) == "zone":
		cy = G.ROWS - 1  # 洞口一律貼在結算列
	drag_cell = Vector2i(cx, cy)
	var layer := int(d["layer"])
	if move_idx >= 0:
		layer = int(board.parts[move_idx]["layer"])
	drag_valid = board.cells_free(layer, cx, cy, fp.x, fp.y) and place_left > 0
	if place_left <= 0 and drag_idx >= 0 and message_t <= 0.0:
		message = "本球 3 個零件已擺滿——直接發射吧"
		message_t = 1.6
	queue_redraw()


func _hand_at(pos: Vector2) -> int:
	for i in hand.size():
		if _hand_rect(i).has_point(pos):
			return i
	return -1


func _part_at(pos: Vector2) -> int:
	# 由上往下找：上層優先，因為它疊在中層上面
	var order: Array = [DB.L_TOP, DB.L_MID, DB.L_BOTTOM]
	for layer in order:
		for i in range(board.parts.size() - 1, -1, -1):
			var p: Dictionary = board.parts[i]
			if not board.alive(p) or int(p["layer"]) != layer:
				continue
			if board.rect_of(p).has_point(pos):
				return i
	return -1


func _hand_rect(i: int) -> Rect2:
	var n := maxi(1, hand.size())
	var tw: float = clampf((640.0 - float(n - 1) * 4.0) / float(n), 56.0, 78.0)
	var total := tw * float(n) + 4.0 * float(n - 1)
	var x0 := 40.0 + (640.0 - total) * 0.5
	return Rect2(x0 + float(i) * (tw + 4.0), HAND_Y, tw, TILE_H)


func _school_rect(i: int) -> Rect2:
	return Rect2(32 + i * 220, 330, 204, 380)


func _reward_rect(i: int) -> Rect2:
	return Rect2(60, 360 + i * 156, 600, 136)


# =====================================================================
# 自動擺盤（測試用貪心 AI）
# =====================================================================
# 記錄球路（ball_mgr 在結算時呼叫）
func on_ball_path(path: Array) -> void:
	if path.size() < 4:
		return
	shot_paths.clear()
	shot_paths.append(path.duplicate())


# 測試用 AI：先沿著上一顆球實際走過的路線擺零件，沒有球路資料才用中央偏下的經驗位置
func auto_build(limit := 99) -> void:
	var done := 0
	# 跟玩家一樣受「每顆球最多 3 個零件」限制
	limit = mini(limit, place_left)
	for hi in hand.size():
		if done >= limit:
			break
		if bool(hand[hi]["placed"]):
			continue
		var id := String(hand[hi]["id"])
		var d: Dictionary = DB.def(id)
		var layer := int(d["layer"])
		var best := Vector2i(-1, -1)
		var best_rot := 0
		if layer == DB.L_MID and not shot_paths.is_empty():
			best = _cell_on_path(id, d)
		if best.x < 0:
			var best_score := -1e9
			for rot in [0, 90]:
				var fp: Vector2i = board.foot(id, rot)
				for cy in range(0, G.ROWS - fp.y + 1):
					for cx in range(0, G.COLS - fp.x + 1):
						if not board.cells_free(layer, cx, cy, fp.x, fp.y):
							continue
						if String(d["shape"]) == "zone" and cy != G.ROWS - fp.y:
							continue  # 洞口一律貼在結算列，跟拖曳預覽一致
						var sc := 0.0
						if layer == DB.L_MID:
							sc = -absf(float(cy) - 11.0) * 1.2 - absf(float(cx) - 7.0) * 0.6
						elif layer == DB.L_BOTTOM:
							sc = -absf(float(cx) - 5.0) * 1.4
						else:
							sc = -absf(float(cy) - 9.0) * 0.8 - absf(float(cx) - 7.0) * 0.3
						if sc > best_score:
							best_score = sc
							best = Vector2i(cx, cy)
							best_rot = rot
		if best.x >= 0:
			var idx: int = board.place(id, best.x, best.y, best_rot, -1)
			hand[hi]["placed"] = true
			hand[hi]["part"] = idx
			place_left = maxi(0, place_left - 1)
			done += 1


# 找一個「球最後走過、而且擺得下」的格子，優先擺在球速較慢（停留較久）的區段
func _cell_on_path(id: String, d: Dictionary) -> Vector2i:
	var layer := int(d["layer"])
	var path: Array = shot_paths[shot_paths.size() - 1]
	var step := maxi(1, path.size() / 14)
	var k := path.size() - 1
	while k >= 0:
		var q: Vector2 = path[k]
		var cell := Vector2i(int((q.x - G.FX0) / G.CELL), int((q.y - G.FY0) / G.CELL))
		for rot in [0, 90]:
			var fp: Vector2i = board.foot(id, rot)
			var cx := cell.x - int((fp.x - 1) / 2)
			var cy := cell.y - int((fp.y - 1) / 2)
			if board.cells_free(layer, cx, cy, fp.x, fp.y):
				return Vector2i(cx, cy)
		k -= step
	return Vector2i(-1, -1)


func _current_part_count() -> int:
	return board.part_count()


# =====================================================================
# 繪圖：底層（機台、盤面、零件、手牌、按鈕）
# =====================================================================
func _draw() -> void:
	var font := _get_ui_font()
	draw_rect(Rect2(0, 0, G.VIEW_W, G.VIEW_H), C_BG, true)
	_draw_cabinet(font)
	_draw_field()
	_draw_prev_paths(font)
	if state != "select":
		_draw_oil()
		_draw_parts(font)
		_draw_obstacles(font)
		_draw_landing(font)
		_draw_hud(font)
		_draw_hand(font)
		_draw_status(font)
		_draw_rail(font)


func _draw_cabinet(font: Font) -> void:
	draw_rect(Rect2(6, 8, 708, 1264), C_CAB, true)
	draw_rect(Rect2(6, 8, 708, 1264), Color("#2a3a4e"), false, 3)
	draw_rect(Rect2(16, 18, 688, 1244), C_CAB_IN, true)
	var t := Time.get_ticks_msec() / 1000.0
	for i in 24:
		var x := 34.0 + float(i) * 28.0
		var on := 0.55 + 0.45 * sin(t * 3.2 + float(i) * 0.55)
		draw_circle(Vector2(x, 24), 3.2, Color(C_WARM.r, C_WARM.g, C_WARM.b, 0.35 + 0.5 * on))
	draw_rect(Rect2(30, 30, 660, 1), Color(1, 1, 1, 0.06), true)


func _draw_field() -> void:
	draw_rect(Rect2(G.FX0 - 8, G.FY0 - 8, (G.FX1 - G.FX0) + 16,
		(G.FIELD_BOTTOM - G.FY0) + 16), Color("#131e2c"), true)
	draw_rect(Rect2(G.FX0, G.FY0, G.FX1 - G.FX0, G.FIELD_BOTTOM - G.FY0), C_FIELD, true)
	# 三層配色帶：上層輔助 / 中層碰撞 / 下層結算
	var y_top := G.FY0 + float(G.ROWS) * G.CELL * 0.24
	var y_mid := G.FY0 + float(G.ROWS) * G.CELL * 0.72
	draw_rect(Rect2(G.FX0, G.FY0, G.FX1 - G.FX0, y_top - G.FY0), Color(0.5, 0.78, 1, 0.045), true)
	draw_rect(Rect2(G.FX0, y_top, G.FX1 - G.FX0, y_mid - y_top), Color(1, 0.85, 0.55, 0.022), true)
	draw_rect(Rect2(G.FX0, y_mid, G.FX1 - G.FX0, G.FIELD_BOTTOM - y_mid), Color(0.55, 1, 0.85, 0.05), true)
	for cx in range(G.COLS + 1):
		var x := G.FX0 + float(cx) * G.CELL
		draw_line(Vector2(x, G.FY0), Vector2(x, G.FIELD_BOTTOM), C_GRID, 1)
	for cy in range(G.ROWS + 1):
		var y := G.FY0 + float(cy) * G.CELL
		draw_line(Vector2(G.FX0, y), Vector2(G.FX1, y), C_GRID, 1)
	# 層分隔線
	for yy in [y_top, y_mid]:
		var x := G.FX0
		while x < G.FX1:
			draw_line(Vector2(x, yy), Vector2(minf(x + 9.0, G.FX1), yy), Color(1, 1, 1, 0.13), 1)
			x += 15.0
	# 被發射弧線佔用的角落
	for cy in G.ARC_BLOCK_ROWS:
		for cx in range(G.COLS - G.ARC_BLOCK_COLS, G.COLS):
			var r := G.cell_rect(cx, cy, 1, 1)
			draw_rect(r, Color(1, 1, 1, 0.05), true)
			var x := r.position.x
			while x < r.end.x:
				draw_line(Vector2(x, r.position.y), Vector2(minf(x + 10.0, r.end.x), r.position.y), Color(1, 1, 1, 0.10), 1)
				x += 12.0
	draw_rect(Rect2(G.FX0, G.FY0, G.FX1 - G.FX0, G.FIELD_BOTTOM - G.FY0), Color("#6d8299"), false, 2)
	# 下層落球帶：把視線導進下面的結算帶（純裝飾，沒有碰撞）
	var li := 0
	while li <= G.LAND_CELLS:
		var lx := G.FX0 + float(li) * (G.FX1 - G.FX0) / float(G.LAND_CELLS)
		var ly := y_mid + 16.0
		while ly < G.LAND_Y - 2.0:
			draw_line(Vector2(lx, ly), Vector2(lx, minf(ly + 7.0, G.LAND_Y)), Color(1, 1, 1, 0.07), 1)
			ly += 15.0
		li += 1
	# 層標籤（貼在左邊界內側，垂直排列文字）
	var font := _get_ui_font()
	draw_string(font, Vector2(G.FX0 + 6, G.FY0 + 16), "上層・輔助", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#8fc4ff"))
	draw_string(font, Vector2(G.FX0 + 6, y_top + 14), "中層・碰撞", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#ffd98a"))
	draw_string(font, Vector2(G.FX0 + 6, y_mid + 14), "下層・經過", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#8ff0d6"))


func _draw_obstacles(font: Font) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for ob in board.obstacles:
		if not bool(ob.get("alive", false)):
			continue
		var ctr: Vector2 = board.center_of_ob(int(ob["idx"]))
		var s := G.CELL * 0.86
		var r := Rect2(ctr.x - s * 0.5, ctr.y - s * 0.5, s, s)
		draw_rect(r, Color("#4a3320"), true)
		draw_rect(r, Color("#c88a4a"), false, 2.0)
		# 木板縫
		draw_line(Vector2(r.position.x + 4, ctr.y - s * 0.16), Vector2(r.end.x - 4, ctr.y - s * 0.16),
			Color(0, 0, 0, 0.35), 1.5)
		draw_line(Vector2(r.position.x + 4, ctr.y + s * 0.18), Vector2(r.end.x - 4, ctr.y + s * 0.18),
			Color(0, 0, 0, 0.35), 1.5)
		# 耐久條
		var hp := float(int(ob["hp"])) / float(int(ob["hp_max"]))
		var bar := Rect2(r.position.x + 2, r.end.y - 5, (s - 4) * hp, 3)
		var bar_col: Color = Color("#ff6a5a") if hp < 0.4 else Color("#ffc857")
		draw_rect(bar, bar_col, true)
		if hp <= 0.4:
			draw_rect(r.grow(1.5), Color(1, 0.3, 0.25, 0.25 + 0.2 * sin(t * 9.0)), false, 2.0)
		draw_string(font, ctr + Vector2(-4, 4), "障", HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
			Color(1, 0.92, 0.8, 0.75))


func _draw_oil() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for m in oil_marks:
		var p: Vector2 = m["p"]
		if bool(m.get("used", false)):
			continue
		var a := 0.34 + 0.10 * sin(t * 2.4 + p.x * 0.05)
		draw_circle(p, 21.0, Color(1.0, 0.84, 0.30, a * 0.32))
		draw_circle(p, 15.0, Color(0.98, 0.80, 0.26, a))
		draw_circle(p + Vector2(-4, -4), 5.0, Color(1.0, 0.97, 0.72, 0.75))
		draw_arc(p, 15.0, 0.0, TAU, 16, Color(1.0, 0.88, 0.40, 0.65), 1.6)
	# 火痕：橘紅小火堆，會呼吸
	for m in ember_marks:
		var p2: Vector2 = m["p"]
		if bool(m.get("used", false)):
			continue
		var ph := 0.5 + 0.5 * sin(t * 6.0 + p2.x * 0.11)
		draw_circle(p2, 19.0 + 3.0 * ph, Color(1.0, 0.42, 0.16, 0.16))
		draw_circle(p2, 12.0, Color(1.0, 0.52, 0.20, 0.42 + 0.2 * ph))
		draw_circle(p2 + Vector2(0, -4), 6.0, Color(1.0, 0.86, 0.42, 0.55 + 0.3 * ph))
		draw_circle(p2 + Vector2(0, -7), 3.0, Color(1.0, 0.97, 0.8, 0.8))
	# 蜘蛛絲殘影
	for w in web_shots:
		var f := clampf(float(w["t"]) / 0.75, 0.0, 1.0)
		var col := Color(0.85, 0.72, 1.0, 0.9 * f)
		var a2: Vector2 = w["a"]
		var b2: Vector2 = w["b"]
		draw_line(a2, b2, Color(0.72, 0.58, 1.0, 0.30 * f), 7.0)
		draw_line(a2, b2, col, 2.2)
		draw_line(b2 + Vector2(-8, -8) * f, b2 + Vector2(8, 8) * f, col, 1.8)
		draw_line(b2 + Vector2(8, -8) * f, b2 + Vector2(-8, 8) * f, col, 1.8)


func _draw_parts(font: Font) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	# 圖層語意：先鋪下層（經過效果帶）→ 上層（輔助場）→ 最後才是中層實體零件，
	# 碰撞件永遠壓在效果帶上面，球看起來就是「穿過效果帶、撞在中層零件」
	for layer in [DB.L_BOTTOM, DB.L_TOP, DB.L_MID]:
		for i in board.parts.size():
			var p: Dictionary = board.parts[i]
			if not board.alive(p) or int(p["layer"]) != layer:
				continue
			var d: Dictionary = DB.def(String(p["id"]))
			match String(d["shape"]):
				"field":
					_draw_field_part(p, d, t)
				"rotor":
					_draw_rotor_part(p, d, i)
				"poly":
					_draw_poly_part(p, d, font)
				"arc":
					_draw_arc_part(p, d, font)
				"zone":
					continue  # 洞口畫在下面的結算帶（_draw_landing）
				_:
					_draw_peg(p, d, font)


func _draw_peg(p: Dictionary, d: Dictionary, font: Font) -> void:
	var shape := String(d["shape"])
	if shape == "rect":
		_draw_bar(p, d, font)
		return
	if shape == "badge":
		_draw_badge(p, d, font)
		return
	var ctr: Vector2 = board.center_of(p)
	var c: Color = d["color"]
	var rad := float(d["r"])
	var boost := float(p["boost"])
	var seed := bool(p.get("seed", false))
	if seed:
		# 起始釘子林：帶圈的金屬釘（看得出形狀，但比玩家放的零件暗一階）
		draw_circle(ctr, rad + 2.5, Color(c.r, c.g, c.b, 0.10))
		draw_arc(ctr, rad + 2.5, 0.0, TAU, 18, Color(c.r, c.g, c.b, 0.28), 1.5)
		draw_circle(ctr, rad, Color(c.r * 0.70, c.g * 0.76, c.b * 0.86, 0.90))
		draw_arc(ctr, rad, 0.0, TAU, 18, Color(1, 1, 1, 0.32), 1.2)
		draw_circle(ctr + Vector2(-rad * 0.3, -rad * 0.34), rad * 0.26, Color(1, 1, 1, 0.5))
		return
	# 玩家放置的零件：底座光暈 + 對比外環，和背景釘子清楚區隔
	draw_circle(ctr, rad + 5.0, Color(c.r, c.g, c.b, 0.20))
	draw_arc(ctr, rad + 4.0, 0.0, TAU, 20, Color(c.r, c.g, c.b, 0.55), 1.5)
	if boost > 1.001:
		draw_arc(ctr, rad + 7.0, 0.0, TAU, 24, Color(C_WARM.r, C_WARM.g, C_WARM.b, 0.85), 2.0)
	draw_circle(ctr, rad, c)
	draw_circle(ctr + Vector2(-rad * 0.32, -rad * 0.34), rad * 0.30, Color(1, 1, 1, 0.8))
	if String(p["id"]) == "peg_big":
		draw_arc(ctr, rad * 0.62, 0.0, TAU, 18, Color(1, 1, 1, 0.22), 2.0)


# 桿狀零件：像彈珠台裡的長條 bumper（兩端有鉚釘的厚金屬桿）
func _draw_bar(p: Dictionary, d: Dictionary, font: Font) -> void:
	var r: Rect2 = board.rect_of(p).grow(-3.0)
	var c: Color = d["color"]
	var radius: float = maxf(4.0, minf(float(d.get("bar_r", 11.0)), minf(r.size.x, r.size.y) * 0.5 - 1.0))
	var horizontal := r.size.x >= r.size.y
	var ctr := r.get_center()
	var half := (r.size.x if horizontal else r.size.y) * 0.5 - radius
	var a := ctr - (Vector2(half, 0) if horizontal else Vector2(0, half))
	var b := ctr + (Vector2(half, 0) if horizontal else Vector2(0, half))
	draw_line(Vector2(a), Vector2(b), Color(c.r * 0.35, c.g * 0.35, c.b * 0.4, 0.95), radius * 2.0 + 4.0)
	draw_line(Vector2(a), Vector2(b), Color(c.r, c.g, c.b, 0.95), radius * 2.0)
	draw_line(Vector2(a) + Vector2(0, -radius * 0.25), Vector2(b) + Vector2(0, -radius * 0.25),
		Color(c.lightened(0.4), 0.55), radius * 0.7)
	draw_circle(a, radius, c.darkened(0.25))
	draw_circle(b, radius, c.darkened(0.25))
	draw_circle(a, radius * 0.3, Color(1, 1, 1, 0.7))
	draw_circle(b, radius * 0.3, Color(1, 1, 1, 0.7))
	var id := String(p["id"])
	if id == "spring_kick":
		for k in 4:
			var q := a.lerp(b, (float(k) + 0.5) / 4.0)
			draw_arc(q, radius * 0.62, -PI * 0.7, PI * 0.7, 12, Color(1, 1, 1, 0.45), 1.6)
	elif id == "gold_peg":
		draw_line(Vector2(a) + Vector2(0, -radius * 0.45), Vector2(b) + Vector2(0, -radius * 0.45),
			Color(1, 1, 1, 0.75), 2.0)
	draw_arc(ctr, radius + 4.0, 0.0, TAU, 4, Color(c.r, c.g, c.b, 0.35), 2.0)
	if float(d.get("kick", 0.0)) > 0.0:
		# 主動彈射件：外圈加一圈脈動，看得出它會主動彈球
		var pl := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 3.4)
		draw_arc(ctr, radius + 7.0 + 2.0 * pl, 0.0, TAU, 26, Color(1, 0.75, 0.3, 0.55 + 0.3 * pl), 2.5)


# 徽章狀零件：像機台上的大型得分靶（圓盤＋放射光芒）
func _draw_badge(p: Dictionary, d: Dictionary, font: Font) -> void:
	var ctr: Vector2 = board.center_of(p)
	var c: Color = d["color"]
	var rad := float(d["r"])
	var t := Time.get_ticks_msec() / 1000.0
	var boost := float(p["boost"])
	# 放射光芒
	var spikes := 12
	var pts := PackedVector2Array()
	for i in spikes * 2:
		var a := float(i) * PI / float(spikes)
		var rr := (rad + 11.0) if i % 2 == 0 else (rad + 3.0)
		pts.append(ctr + Vector2(cos(a), sin(a)) * rr)
	draw_colored_polygon(pts, Color(c.r, c.g, c.b, 0.18))
	draw_circle(ctr, rad + 6.0, Color(c.r, c.g, c.b, 0.12))
	draw_circle(ctr, rad, c.darkened(0.15))
	draw_arc(ctr, rad, 0.0, TAU, 32, c.lightened(0.35), 2.5)
	draw_arc(ctr, rad * 0.78, 0.0, TAU, 28, Color(1, 1, 1, 0.22), 1.5)
	# 中心脈動
	var pulse := 0.5 + 0.5 * sin(t * 2.4 + float(int(p["cx"])) * 0.4)
	draw_circle(ctr, rad * 0.5, Color(0, 0, 0, 0.35))
	draw_circle(ctr, rad * 0.5 * (0.9 + 0.12 * pulse), Color(c.lightened(0.2), 0.25))
	var id := String(p["id"])
	var icon := "×"
	var fsz := int(rad * 1.1)
	match id:
		"mult_peg":
			_ctext(font, ctr.x, ctr.y + fsz * 0.34, "×", int(rad * 1.15), Color("#4a3300"))
			_ctext(font, ctr.x, ctr.y + rad + 12.0, "倍率靶 ×%.2f" % float(d.get("mult_step", 1.18)), 9, Color(1, 0.92, 0.6, 0.9))
		"combo_peg":
			_ctext(font, ctr.x, ctr.y + rad * 0.34, "連", int(rad * 0.95), Color("#5c1430"))
			_ctext(font, ctr.x, ctr.y + rad + 12.0, "+3 連擊", 9, Color(1, 0.8, 0.88, 0.9))
		"splitter":
			var star := PackedVector2Array()
			for i in 10:
				var a2 := -PI * 0.5 + float(i) * PI / 5.0
				var rr2 := rad * 0.5 if i % 2 == 0 else rad * 0.22
				star.append(ctr + Vector2(cos(a2), sin(a2)) * rr2)
			draw_colored_polygon(star, Color("#eafff8"))
			_ctext(font, ctr.x, ctr.y + rad + 12.0, "分裂", 9, Color(0.8, 1, 0.94, 0.9))
		"mushroom":
			# 蘑菇傘蓋＋傘褶
			draw_arc(ctr, rad * 0.62, PI, TAU, 22, Color("#ffd9e6"), rad * 0.52)
			draw_rect(Rect2(ctr.x - rad * 0.26, ctr.y, rad * 0.52, rad * 0.5), Color("#ffe9f1"), true)
			for k in 3:
				draw_circle(ctr + Vector2(-rad * 0.3 + float(k) * rad * 0.3, -rad * 0.34), rad * 0.1, Color(1, 1, 1, 0.85))
			_ctext(font, ctr.x, ctr.y + rad + 12.0, "彈射", 9, Color(1, 0.85, 0.9, 0.9))
		"score_target":
			for rk in 3:
				draw_arc(ctr, rad * (0.34 + 0.26 * float(rk)), 0.0, TAU, 24,
					Color(1, 1, 1, 0.45 - 0.1 * float(rk)), 2.0)
			draw_circle(ctr, rad * 0.12, Color("#fff3b0"))
			_ctext(font, ctr.x, ctr.y + rad + 12.0, "+%d 分" % int(d["pts"]), 9, Color(1, 0.9, 0.8, 0.9))
		"portal":
			draw_circle(ctr, rad * 0.62, Color(0.35, 0.75, 1.0, 0.35))
			for rk2 in 3:
				var ph := fmod(t * 0.7 + float(rk2) / 3.0, 1.0)
				draw_arc(ctr, rad * (0.2 + 0.55 * ph), 0.0, TAU, 26,
					Color(0.6, 0.9, 1.0, 0.5 * (1.0 - ph)), 2.0)
			_ctext(font, ctr.x, ctr.y + 6.0, "門", 16, Color("#dff3ff"))
			_ctext(font, ctr.x, ctr.y + rad + 12.0, "傳送", 9, Color(0.8, 0.95, 1.0, 0.9))
	if boost > 1.001:
		draw_arc(ctr, rad + 9.0, 0.0, TAU, 32, C_WARM, 2.0)


# 多邊形零件（三角板／三角尖…）：輪廓由 PartGeom 依 shape 產生，
# 之後新增任何多邊形零件都不必再寫繪圖程式
func _draw_poly_part(p: Dictionary, d: Dictionary, font: Font) -> void:
	var r: Rect2 = board.rect_of(p)
	var c: Color = d["color"]
	var ctr := r.get_center()
	var pts := PG.poly_points(d, ctr, int(p["rot"]))
	var inner := PackedVector2Array()
	for q in pts:
		inner.append(ctr + (q - ctr) * 0.80)
	var socket := minf(r.size.x, r.size.y) * 0.5 + 1.0
	draw_circle(ctr, socket, Color("#0e1826"), true)
	draw_circle(ctr, socket, Color(c.r, c.g, c.b, 0.20), false, 2)
	draw_colored_polygon(pts, Color(c.r * 0.45, c.g * 0.45, c.b * 0.5, 0.95))
	draw_colored_polygon(inner, Color(c.r, c.g, c.b, 0.95))
	for i in pts.size():
		draw_line(pts[i], pts[(i + 1) % pts.size()], Color(c.lightened(0.45), 0.85), 2.0)
	draw_circle(ctr, 5.0, Color(1, 1, 1, 0.45))
	_ctext(font, ctr.x, ctr.y + socket + 11.0, String(d["tag"]), 10, Color(c.r, c.g, c.b, 0.9))
	if float(p["boost"]) > 1.001:
		draw_arc(ctr, socket + 5.0, 0.0, TAU, 30, C_WARM, 2.0)


# 弧形板：圓弧導板（凹面朝外，球的走向由 rot 決定）
func _draw_arc_part(p: Dictionary, d: Dictionary, font: Font) -> void:
	var r: Rect2 = board.rect_of(p)
	var c: Color = d["color"]
	var ctr := r.get_center()
	var g := PG.arc_points(d, ctr, int(p["rot"]), 12)
	var loop: PackedVector2Array = g["loop"]
	var outer: PackedVector2Array = g["outer"]
	var inner: PackedVector2Array = g["inner"]
	draw_circle(ctr, minf(r.size.x, r.size.y) * 0.5 - 1.0, Color("#0e1826"), true)
	draw_circle(ctr, minf(r.size.x, r.size.y) * 0.5 - 1.0, Color(c.r, c.g, c.b, 0.15), false, 2)
	draw_colored_polygon(loop, Color(c.r * 0.48, c.g * 0.48, c.b * 0.55, 0.95))
	# 內側高光：把弧面畫成有厚度的金屬導板
	var inner_loop := PackedVector2Array()
	for q in outer:
		inner_loop.append(ctr + (q - ctr) * 0.94)
	for i in range(inner.size() - 1, -1, -1):
		inner_loop.append(ctr + (inner[i] - ctr) * 0.72)
	draw_colored_polygon(inner_loop, Color(c.r, c.g, c.b, 0.95))
	for i in outer.size() - 1:
		draw_line(outer[i], outer[i + 1], Color(c.lightened(0.5), 0.9), 2.5)
	for i in inner.size() - 1:
		draw_line(inner[i], inner[i + 1], Color(c.lightened(0.25), 0.7), 1.5)
	draw_line(outer[0], inner[0], Color(c.lightened(0.4), 0.9), 2.0)
	draw_line(outer[outer.size() - 1], inner[inner.size() - 1], Color(c.lightened(0.4), 0.9), 2.0)
	_ctext(font, ctr.x, ctr.y + 5.0, String(d["tag"]), 12, Color(1, 1, 1, 0.8))
	if float(p["boost"]) > 1.001:
		draw_arc(ctr, minf(r.size.x, r.size.y) * 0.5 + 3.0, 0.0, TAU, 30, C_WARM, 2.0)


func _draw_rotor_part(p: Dictionary, d: Dictionary, idx: int) -> void:
	var ctr: Vector2 = board.center_of(p)
	var c: Color = d["color"]
	var ang: float = board.rotor_angle(idx)
	var rr: Rect2 = board.rect_of(p)
	var long := maxf(rr.size.x, rr.size.y) - 6.0
	var rad := float(d.get("bar_r", 9.0))
	var blades := int(d.get("blades", 1))
	var half: float = (long * 0.5 - rad) if blades == 1 else (long * 0.5 - rad * 0.8)
	# 底座
	draw_circle(ctr, minf(rr.size.x, rr.size.y) * 0.5 - 2.0, Color(c.r, c.g, c.b, 0.06))
	draw_arc(ctr, long * 0.5 + 3.0, 0.0, TAU, 32, Color(c.r, c.g, c.b, 0.18), 2.0)
	draw_set_transform(ctr, ang, Vector2.ONE)
	for b in blades:
		var spin_ang: float = PI * float(b) / float(blades) if blades > 1 else 0.0
		var a2: Vector2 = Vector2(-half, 0).rotated(spin_ang)
		var b2: Vector2 = Vector2(half, 0).rotated(spin_ang)
		draw_line(a2, b2, Color(c.r * 0.3, c.g * 0.3, c.b * 0.35), rad * 2.0 + 4.0)
		draw_line(a2, b2, c, rad * 2.0)
		draw_line(a2 + Vector2(0, -rad * 0.3), b2 + Vector2(0, -rad * 0.3), Color(c.lightened(0.45), 0.5), rad * 0.6)
		draw_circle(a2, rad, c.darkened(0.2))
		draw_circle(b2, rad, c.darkened(0.2))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_circle(ctr, 8.0, Color("#0b1220"))
	draw_circle(ctr, 6.0, Color("#ffd166"))
	if d.has("swing_amp"):
		# 擺動槓桿：樞軸兩側的彈簧記號
		var ax := Vector2(cos(ang + PI * 0.5), sin(ang + PI * 0.5)) * (rad + 9.0)
		draw_arc(ctr + ax, rad * 0.8, 0.0, TAU, 14, Color(c.r, c.g, c.b, 0.5), 2.0)
		draw_arc(ctr - ax, rad * 0.8, 0.0, TAU, 14, Color(c.r, c.g, c.b, 0.5), 2.0)
	if float(p["boost"]) > 1.001:
		draw_arc(ctr, long * 0.5 + 6.0, 0.0, TAU, 28, C_WARM, 2.0)


func _draw_field_part(p: Dictionary, d: Dictionary, t: float) -> void:
	var ctr: Vector2 = board.center_of(p)
	var c: Color = d["color"]
	var eff := String(d["eff"])
	var rad := float(d["r"])
	var rect: Rect2 = board.rect_of(p)
	var rr := rect.grow(-3.0)
	if eff == "focus":
		draw_circle(ctr, rect.size.x * 0.5 + 6.0, Color(c.r, c.g, c.b, 0.10))
		draw_rect(rr, Color(c.r, c.g, c.b, 0.08), true)
		draw_rect(rr, Color(c.r, c.g, c.b, 0.75), false, 2)
		# 光錐
		var top := Vector2(rr.position.x + 10.0, rr.position.y + 6.0)
		var wide := Rect2(rr.position.x + 4.0, rr.end.y - 18.0, rr.size.x - 8.0, 16.0)
		draw_colored_polygon(PackedVector2Array([
			top, Vector2(rr.end.x - 10.0, rr.position.y + 6.0),
			Vector2(wide.end.x, wide.end.y), Vector2(wide.position.x, wide.position.y),
		]), Color(c.r, c.g, c.b, 0.12))
		_ctext(_get_ui_font(), ctr.x, ctr.y + 6.0, "照", 18, c)
		return
	if eff == "magnet":
		draw_circle(ctr, rad, Color(c.r, c.g, c.b, 0.06))
		draw_arc(ctr, rad, 0.0, TAU, 40, Color(c.r, c.g, c.b, 0.45), 2.0)
		draw_arc(ctr, rad * 0.72, 0.0, TAU, 32, Color(c.r, c.g, c.b, 0.18), 1.0)
		for k in 3:
			var ph := fmod(t * 1.1 + float(k) / 3.0, 1.0)
			draw_arc(ctr, rad * (0.25 + 0.72 * ph), 0.0, TAU, 30,
				Color(c.r, c.g, c.b, 0.40 * (1.0 - ph)), 2.0)
		# 大 U 型磁鐵
		draw_arc(ctr, rad * 0.42, PI, TAU, 24, c, rad * 0.26)
		draw_rect(Rect2(ctr.x - rad * 0.42 - rad * 0.13, ctr.y, rad * 0.26, rad * 0.3),
			c.darkened(0.15), true)
		draw_rect(Rect2(ctr.x + rad * 0.42 - rad * 0.13, ctr.y, rad * 0.26, rad * 0.3),
			c.darkened(0.15), true)
		_ctext(_get_ui_font(), ctr.x, ctr.y + rad * 0.95, "磁", 13, c)
		return
	# 加速道／減速帶：長條軌道 + 流動箭頭
	var horizontal := rr.size.x >= rr.size.y
	var radius := minf(rr.size.x, rr.size.y) * 0.5 - 1.0
	var ctr2 := rr.get_center()
	var h := (rr.size.x if horizontal else rr.size.y) * 0.5 - radius
	var a := ctr2 - (Vector2(h, 0) if horizontal else Vector2(0, h))
	var b := ctr2 + (Vector2(h, 0) if horizontal else Vector2(0, h))
	draw_line(a, b, Color(c.r, c.g, c.b, 0.16), radius * 2.0 + 6.0)
	draw_line(a, b, Color(c.r * 0.3, c.g * 0.3, c.b * 0.35, 0.9), radius * 2.0 + 2.0)
	draw_line(a, b, Color(c.r, c.g, c.b, 0.85), radius * 2.0 - 2.0)
	for k in 4:
		var ph := fmod(t * 0.9 + float(k) / 4.0, 1.0)
		var q := a.lerp(b, ph)
		if eff == "decel":
			draw_circle(q, radius * 0.45, Color(0, 0, 0, 0.25))
		else:
			draw_line(q - Vector2(0, radius * 0.5), q + Vector2(0, radius * 0.5), Color(1, 1, 1, 0.55), 2.0)
	_ctext(_get_ui_font(), ctr2.x, ctr2.y + 5.0, String(d["tag"]), 12, Color(1, 1, 1, 0.75))


func _draw_landing(font: Font) -> void:
	draw_rect(Rect2(G.FX0 - 8, G.LAND_Y, (G.FX1 - G.FX0) + 16, G.LAND_H), Color("#060b14"), true)
	var w := (G.FX1 - G.FX0) / float(G.LAND_CELLS)
	for i in G.LAND_CELLS:
		var r := Rect2(G.FX0 + float(i) * w + 2.0, G.LAND_Y + 3.0, w - 4.0, G.LAND_H - 6.0)
		draw_rect(r, Color(1, 1, 1, 0.035), true)
		draw_rect(r, Color(0.4, 0.5, 0.65, 0.22), false, 1)
		if board.pocket_at(r.get_center().x).is_empty():
			_ctext(font, r.get_center().x, r.get_center().y + 5.0, "×1", 13, C_DIMMER)
	# 洞口零件覆蓋在上面（只有 zone 是洞口，下層的效果帶不算）
	for p in board.parts:
		if not board.alive(p) or int(p["layer"]) != DB.L_BOTTOM:
			continue
		var d: Dictionary = DB.def(String(p["id"]))
		if String(d["shape"]) != "zone":
			continue
		var c: Color = d["color"]
		var rr: Rect2 = board.rect_of(p)
		var r := Rect2(rr.position.x + 2.0, G.LAND_Y - 14.0, rr.size.x - 4.0, G.LAND_H + 14.0)
		draw_rect(Rect2(r.position.x + 3.0, r.position.y + 3.0, r.size.x - 6.0, r.size.y - 6.0),
			Color(c.r, c.g, c.b, 0.10), true)
		draw_rect(r, Color(c.r, c.g, c.b, 0.22), true)
		draw_rect(r, Color(c.r, c.g, c.b, 0.9), false, 2)
		draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 5.0), c, true)
		var tag_text := "×%.1f" % float(d.get("pocket_mult", 1.0))
		if String(d["eff"]) == "pocket_copy":
			tag_text = "複製"
		elif String(d["eff"]) == "pocket_chain":
			tag_text = "連鎖"
		_ctext(font, r.get_center().x, r.get_center().y - 2.0, tag_text, 15, c.lightened(0.2))
		_ctext(font, r.get_center().x, r.get_center().y + 16.0, "+%d" % int(d["pts"]), 11, C_TEXT)
	draw_line(Vector2(G.FX0 - 8, G.LAND_Y), Vector2(G.FX1 + 8, G.LAND_Y), Color("#6d8299"), 3)


func _draw_rail(font: Font) -> void:
	var rail := Color("#39536e")
	# 側邊發射通道的底板（軌道加高到圓弧高度，球從更高處落下）
	var mid := (G.RAIL_R_IN + G.RAIL_R_OUT) * 0.5
	var band := G.RAIL_R_OUT - G.RAIL_R_IN
	var ctr := Vector2(G.ARC_CX, G.ARC_CY)
	var a0 := -deg_to_rad(G.ARC_DEG)
	# 底座（整條通道＋圓弧一起鋪，看得出是一條從高處落下的軌道）
	var band_pts := PackedVector2Array()
	var seg := 26
	for i in seg + 1:
		var a1 := a0 + (0.0 - a0) * float(i) / float(seg)
		band_pts.append(ctr + Vector2(cos(a1), sin(a1)) * (G.RAIL_R_IN + 1.0))
	for i in range(seg, -1, -1):
		var a2 := a0 + (0.0 - a0) * float(i) / float(seg)
		band_pts.append(ctr + Vector2(cos(a2), sin(a2)) * (G.RAIL_R_OUT - 1.0))
	draw_colored_polygon(band_pts, Color(0.055, 0.10, 0.15, 0.90))
	draw_rect(Rect2(ctr.x + G.RAIL_R_IN, G.ARC_CY - 2.0, band, 904.0 - G.ARC_CY),
		Color(0.055, 0.10, 0.15, 0.90), true)
	var steps_arc := 14
	var prev_o := ctr + Vector2(cos(a0), sin(a0)) * (G.RAIL_R_OUT - 1.0)
	var prev_i := ctr + Vector2(cos(a0), sin(a0)) * (G.RAIL_R_IN + 1.0)
	for i in range(1, steps_arc + 1):
		var aa := a0 + (0.0 - a0) * float(i) / float(steps_arc)
		var po := ctr + Vector2(cos(aa), sin(aa)) * (G.RAIL_R_OUT - 1.0)
		var pi2 := ctr + Vector2(cos(aa), sin(aa)) * (G.RAIL_R_IN + 1.0)
		draw_line(prev_o, po, Color("#33465c"), 3.0)
		draw_line(prev_i, pi2, Color("#33465c"), 3.0)
		prev_o = po
		prev_i = pi2
	draw_line(Vector2(ctr.x + G.RAIL_R_IN, 904.0), Vector2(ctr.x + G.RAIL_R_IN, G.ARC_CY), rail, 4)
	draw_line(Vector2(ctr.x + G.RAIL_R_OUT, 906.0), Vector2(ctr.x + G.RAIL_R_OUT, G.ARC_CY), rail, 4)
	draw_arc(ctr, G.RAIL_R_IN, a0, 0.0, 32, rail, 4)
	draw_arc(ctr, G.RAIL_R_OUT, a0, 0.0, 32, rail, 4)
	# 通道內側的導軌亮線
	draw_line(Vector2(ctr.x + mid - 8.0, 890.0), Vector2(ctr.x + mid - 8.0, G.ARC_CY + 4.0),
		Color("#1b2a3a"), 1)
	draw_line(Vector2(ctr.x + mid + 8.0, 890.0), Vector2(ctr.x + mid + 8.0, G.ARC_CY + 4.0),
		Color("#2f4358"), 1)
	var ang := -deg_to_rad(G.ARC_DEG)
	draw_arc(Vector2(G.ARC_CX, G.ARC_CY), G.RAIL_R_OUT, ang - 0.16, ang + 0.04, 8, C_NEON, 3)
	# 彈簧：跟著拉把往下壓縮
	var ky := G.KNOB_Y + (pull * G.PULL_MAX if state == "aim" else 0.0)
	var y := ky + 14.0
	while y < 898.0:
		draw_line(Vector2(G.RAIL_CH_X - 9.0, y), Vector2(G.RAIL_CH_X + 9.0, y + 6.0), Color("#6d8299"), 3)
		draw_line(Vector2(G.RAIL_CH_X + 9.0, y + 6.0), Vector2(G.RAIL_CH_X - 9.0, y + 12.0), Color("#6d8299"), 3)
		y += 12.0
	# 拉把旋鈕
	var knob := Color("#9fb6cc")
	if state == "aim":
		knob = Color("#ffd166").lerp(Color("#ff5f5f"), clampf(pull, 0.0, 1.0))
	draw_circle(Vector2(G.RAIL_CH_X, ky), 21.0, Color("#0b1220"))
	draw_circle(Vector2(G.RAIL_CH_X, ky), 18.0, knob)
	draw_circle(Vector2(G.RAIL_CH_X - 5.0, ky - 5.0), 6.0, Color(1, 1, 1, 0.55))
	draw_arc(Vector2(G.RAIL_CH_X, ky), 22.0, 0.0, TAU, 22,
		Color(knob.r, knob.g, knob.b, 0.7 if state == "aim" else 0.25), 1.5)
	# 力道錶（拉把旁邊）
	if state == "aim":
		var gx := G.ARC_CX + G.RAIL_R_IN + 5.0
		draw_rect(Rect2(gx, 766.0, 7.0, 96.0), Color("#0b1220"), true)
		draw_rect(Rect2(gx, 766.0, 7.0, 96.0), Color("#33465c"), false, 1)
		var h := 94.0 * clampf(pull, 0.0, 1.0)
		var pc := Color("#56d99a").lerp(Color("#ff5f5f"), clampf(pull, 0.0, 1.0))
		draw_rect(Rect2(gx + 1.0, 860.0 - h, 5.0, h), pc, true)
		_ctext(font, gx + 3.5, 758.0, "%d" % int(round(pull * 100.0)), 10, pc)
	else:
		draw_circle(Vector2(G.RAIL_CH_X, G.LAUNCH_Y), G.BALL_R * 0.82, Color("#dbe7f5"))
	_ctext(font, G.RAIL_CH_X, 946.0, "拉把", 9, C_DIMMER)


func _draw_hud(font: Font) -> void:
	draw_string(font, Vector2(34, 48), "夜市彈珠台  BUILD-RUN  v4", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, C_TEXT)
	draw_string(font, Vector2(448, 48), "第 %d 關　目標 %d" % [level, int(target)],
		HORIZONTAL_ALIGNMENT_RIGHT, 240, 13, C_DIM)
	var frac := clampf(level_score / maxf(1.0, target), 0.0, 1.0)
	draw_rect(Rect2(34, 58, 652, 7), Color(1, 1, 1, 0.08), true)
	draw_rect(Rect2(34, 58, 652 * frac, 7), C_NEON if frac >= 1.0 else C_WARM, true)
	var s := "%d" % int(level_score)
	draw_string(font, Vector2(34, 104), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, Color.WHITE)
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x
	draw_string(font, Vector2(40 + w, 104), "/ %d" % int(target), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, C_DIMMER)
	draw_string(font, Vector2(228, 104), "球", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_DIM)
	for i in BALLS_PER_LEVEL:
		var cx := 252.0 + float(i) * 22.0
		var done := i < ball_index or state == "levelclear"
		var cur := i == ball_index and state != "levelclear"
		var bid := String(loadout[i]) if i < loadout.size() else BDB.BASIC
		var bc: Color = BDB.tint(bid)
		if done:
			bc = bc.darkened(0.45)
		draw_circle(Vector2(cx, 98), 9.0, bc)
		draw_circle(Vector2(cx, 98), 9.0,
			Color("#e6eef7") if cur else Color(1, 1, 1, 0.18), false, 2.0 if cur else 1.0)
		if not done:
			_ctext(font, cx, 101.0, String(BDB.def(bid).get("tag", "")), 10,
				Color(0.06, 0.08, 0.12, 0.9))
	var sd: Dictionary = DB.school_def(school)
	draw_string(font, Vector2(488, 104), String(sd["name"]), HORIZONTAL_ALIGNMENT_RIGHT, 200, 14,
		sd["color"])
	if score.combo >= 2:
		draw_string(font, Vector2(488, 126), "連擊 %d　×%.2f" % [score.combo, score.combo_mul()],
			HORIZONTAL_ALIGNMENT_RIGHT, 200, 12, C_WARM)
	if hover_ball >= 0:
		_draw_ball_tip(font)


# 球種說明：滑過 HUD 的球數列就跳出（呼應「游標懸浮零件跳解釋」的做法）
func _draw_ball_tip(font: Font) -> void:
	var i := hover_ball
	var bid := String(loadout[i]) if (i >= 0 and i < loadout.size()) else BDB.BASIC
	var d: Dictionary = BDB.def(bid)
	var c: Color = d["color"]
	var head := "%s（第 %d 顆）" % [String(d["name"]), i + 1]
	var body := String(d["desc"])
	var box := Rect2(212.0, 148.0, 520.0, 52.0)
	draw_rect(box, Color(0.03, 0.05, 0.08, 0.96), true)
	draw_rect(box, Color(c.r, c.g, c.b, 0.85), false, 2.0)
	draw_string(font, box.position + Vector2(12.0, 20.0), head, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, c)
	draw_string(font, box.position + Vector2(12.0, 40.0), body, HORIZONTAL_ALIGNMENT_LEFT, 496, 11,
		Color(0.86, 0.91, 0.97, 0.92))


func _draw_hand(font: Font) -> void:
	draw_rect(Rect2(32, HAND_Y - 20.0, 656, TILE_H + 26.0), Color("#0d1420"), true)
	draw_rect(Rect2(32, HAND_Y - 20.0, 656, TILE_H + 26.0), Color("#2b3a4c"), false, 2)
	draw_string(font, Vector2(42, HAND_Y - 6.0), "手牌 %d 張　本球可擺 %d/%d 個　（拖到盤面，右鍵丟棄，滾輪／R 旋轉）" % [hand.size(), place_left, PLACE_PER_BALL],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, C_DIMMER)
	for i in hand.size():
		var r := _hand_rect(i)
		var id := String(hand[i]["id"])
		var d: Dictionary = DB.def(id)
		var layer := int(d["layer"])
		var c: Color = d["color"]
		var used := bool(hand[i]["placed"])
		draw_rect(r, Color("#0b121c"), true)
		draw_rect(r, Color(DB.LAYER_COLOR[layer], 1.0) if not used else Color(1, 1, 1, 0.10), false, 2)
		if used:
			_ctext(font, r.get_center().x, r.get_center().y + 4.0, "已放", 12, Color(1, 1, 1, 0.22))
			continue
		var ctr := Vector2(r.get_center().x, r.position.y + 24.0)
		# 正在拖的這張牌，圖示跟著目前角度一起轉
		var irot := 0.0
		if drag_idx == i:
			irot = deg_to_rad(float(int(hand[i].get("rot", 0))))
		draw_set_transform(ctr, irot, Vector2.ONE)
		match String(d["shape"]):
			"zone":
				draw_rect(Rect2(Vector2(-15, -8), Vector2(30, 16)), Color(c.r, c.g, c.b, 0.25), true)
				draw_rect(Rect2(Vector2(-15, -8), Vector2(30, 16)), c, false, 2)
			"rect":
				draw_circle(Vector2(-13, 0), 5.0, c.darkened(0.2))
				draw_circle(Vector2(13, 0), 5.0, c.darkened(0.2))
				draw_line(Vector2(-13, 0), Vector2(13, 0), c, 9.0)
				draw_line(Vector2(-6, -3), Vector2(6, -3), Color(1, 1, 1, 0.5), 2.5)
			"badge":
				for k in 8:
					var a2 := float(k) * PI / 4.0
					draw_line(Vector2(cos(a2), sin(a2)) * 10.0, Vector2(cos(a2), sin(a2)) * 14.0,
						Color(c.r, c.g, c.b, 0.6), 2.0)
				draw_circle(Vector2.ZERO, 10.0, c)
				draw_circle(Vector2.ZERO, 4.0, Color(0, 0, 0, 0.4))
			"field":
				if int(d["w"]) > int(d["h"]):
					draw_rect(Rect2(Vector2(-17, -6), Vector2(34, 12)), Color(c.r, c.g, c.b, 0.3), true)
					draw_rect(Rect2(Vector2(-17, -6), Vector2(34, 12)), c, false, 2)
				else:
					draw_arc(Vector2.ZERO, 12.0, 0.0, TAU, 22, c, 2.0)
					draw_circle(Vector2.ZERO, 4.0, Color(c.r, c.g, c.b, 0.5))
			"rotor":
				for k in 3:
					var a := float(k) * PI / 3.0
					draw_line(-Vector2(cos(a), sin(a)) * 13.0, Vector2(cos(a), sin(a)) * 13.0, c, 3.0)
				draw_circle(Vector2.ZERO, 3.5, Color("#ffd166"))
			"poly", "arc":
				var mini := PackedVector2Array()
				if String(d["shape"]) == "arc":
					var g := PG.arc_band(d, Vector2.ZERO, 0, 13.0, 10)
					mini = g["loop"]
				else:
					var src: Array = d.get("poly", PG.POLY_ISO)
					var sc := Vector2(14.0, 13.0)
					for q in src:
						mini.append((q as Vector2) * sc)
				if mini.size() >= 3:
					draw_colored_polygon(mini, Color(c.r, c.g, c.b, 0.9))
					draw_circle(Vector2.ZERO, 3.0, Color(1, 1, 1, 0.6))
			_:
				draw_circle(Vector2.ZERO, 10.0, c)
				draw_circle(Vector2(-3, -3), 4.0, Color(1, 1, 1, 0.7))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if drag_idx == i and int(hand[i].get("rot", 0)) != 0:
			_ctext(font, r.position.x + r.size.x - 13.0, r.position.y + 13.0,
				"%d°" % int(hand[i].get("rot", 0)), 10, C_WARM)
		draw_string(font, Vector2(r.position.x + 3.0, r.position.y + 12.0), DB.LAYER_SHORT[layer],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(DB.LAYER_COLOR[layer], 0.9))
		var nm := String(d["name"])
		var fs := 11
		if font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > r.size.x - 6.0:
			fs = 9
		_ctext(font, r.get_center().x, r.position.y + 46.0, nm, fs, c.lightened(0.3))
		var sub := "+%d" % int(d["pts"])
		if String(d["eff"]) == "mult":
			sub = "×%.2f" % float(d.get("mult_step", 1.18))
		elif String(d["eff"]) == "boost":
			sub = "過 ×%.2f" % float(d.get("mult_step", 1.10))
		elif String(d["shape"]) == "field":
			sub = String(d["tag"])
		elif String(d["eff"]) == "kick":
			sub = "彈" + String(d["tag"])
		_ctext(font, r.get_center().x, r.position.y + 62.0, sub, 11, C_DIM)
		if drag_idx == i:
			draw_rect(r.grow(2), C_WARM, false, 2)


func _draw_status(font: Font) -> void:
	var enabled := state == "build"
	var label := "確定發射"
	match state:
		"aim":
			label = "發射中…"
		"flying":
			label = "彈珠飛行中"
		"settle":
			label = "結算中"
		"levelclear", "reward", "over", "clear":
			label = "本關結束"
	draw_rect(BTN_MAIN, Color("#21463c") if enabled else Color("#1a2533"), true)
	draw_rect(BTN_MAIN, C_NEON if enabled else Color("#405364"), false, 2)
	_ctext(font, BTN_MAIN.get_center().x, BTN_MAIN.get_center().y + 6.0, label, 17, Color.WHITE)
	draw_rect(INFO_BOX, Color("#131c28"), true)
	draw_rect(INFO_BOX, Color("#33455c"), false, 2)
	_ctext(font, INFO_BOX.get_center().x, INFO_BOX.position.y + 18.0,
		"抽牌堆 %d　棄牌 %d" % [deck.draw_pile.size(), deck.discard_pile.size()], 11, C_DIM)
	_ctext(font, INFO_BOX.get_center().x, INFO_BOX.position.y + 37.0,
		"機台 %d 個・可擺 %d/%d" % [board.part_count(), place_left, PLACE_PER_BALL],
		11, C_NEON if place_left > 0 else Color("#ff7a7a"))

	draw_rect(SCORE_BOX, Color("#131c28"), true)
	draw_rect(SCORE_BOX, Color("#5a4a24"), false, 2)
	_ctext(font, SCORE_BOX.get_center().x, SCORE_BOX.position.y + 17.0,
		"上一顆得分" if state == "build" else "本顆得分（暫計）", 10, C_DIM)
	var shown: float = _live_shot()
	if state == "build":
		shown = ball_scores[ball_scores.size() - 1] if ball_scores.size() > 0 else 0.0
	_ctext(font, SCORE_BOX.get_center().x, SCORE_BOX.position.y + 39.0, "%d" % int(shown), 19, C_WARM)
	_ctext(font, 360, 1160, "最多 5 顆球／關　總分達標就立刻過關　同關機台保留", 10, C_DIMMER)


# 即時分數：已結算 + 場上彈珠目前的碰撞累積 × 倍率
func _live_shot() -> float:
	var v: float = float(score.shot_total)
	for b in balls.balls:
		if not is_instance_valid(b):
			continue
		var hits := int(b.get_meta("hits"))
		var raw := float(b.get_meta("raw"))
		v += (raw + 24.0 * (1.0 + 0.05 * float(hits))) * score.ball_mult * score.machine_mult
	return v


# =====================================================================
# 繪圖：上層（拖曳預覽、連擊、訊息、各種面板）
# =====================================================================
func paint_overlay(ci: CanvasItem) -> void:
	var font := _get_ui_font()
	_draw_ghost(ci, font)
	_draw_combo(ci, font)
	_draw_floaters(ci, font)
	_draw_message(ci, font)
	if state == "select":
		_draw_select(ci, font)
	elif state == "reward":
		_draw_reward(ci, font)
	elif state == "levelclear":
		_draw_levelclear(ci, font)
	elif state == "over":
		_draw_over(ci, font)
	elif state == "clear":
		_draw_allclear(ci, font)
	_draw_tooltip(ci, font)
	if debug:
		_draw_debug(ci, font)


# 游標懸浮說明：滑到盤面上的零件（或手牌）就跳出功能視窗
func _draw_tooltip(ci: CanvasItem, font: Font) -> void:
	var id := ""
	if hover_idx >= 0 and hover_idx < board.parts.size() and board.alive(board.parts[hover_idx]):
		id = String(board.parts[hover_idx]["id"])
	elif hover_card >= 0 and hover_card < hand.size():
		id = String(hand[hover_card]["id"])
	if id == "":
		return
	var d: Dictionary = DB.def(id)
	var desc := String(d["desc"])
	var box_w := 288.0
	var lines := _count_lines(font, desc, box_w - 28.0, 12)
	var box_h := 82.0 + float(lines) * 16.0
	var mpos := get_global_mouse_position()
	if tip_pos.x >= 0.0:
		mpos = tip_pos
	var x := clampf(mpos.x + 18.0, 8.0, G.VIEW_W - box_w - 8.0)
	var y := clampf(mpos.y - box_h - 16.0, 8.0, G.VIEW_H - box_h - 8.0)
	if y < 8.0:
		y = 8.0
	var r := Rect2(x, y, box_w, box_h)
	var c: Color = d["color"]
	ci.draw_rect(Rect2(r.position + Vector2(3, 4), r.size), Color(0, 0, 0, 0.35), true)
	ci.draw_rect(r, Color(0.04, 0.07, 0.11, 0.97), true)
	ci.draw_rect(r, Color(c.r, c.g, c.b, 0.85), false, 2)
	ci.draw_rect(Rect2(r.position.x, r.position.y, 4.0, r.size.y), Color(c.r, c.g, c.b, 0.95), true)
	ci.draw_string(font, r.position + Vector2(14, 20), String(d["name"]),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)
	# 右上角的分類標籤（固定碰撞件／主動彈射件／機械裝置／得分裝置／特殊裝置／洞口裝置）
	var cat := String(d.get("cat", "零件"))
	var cat_w := font.get_string_size(cat, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 12.0
	ci.draw_rect(Rect2(r.end.x - cat_w - 10.0, r.position.y + 8.0, cat_w, 16.0),
		Color(c.r, c.g, c.b, 0.22), true)
	ci.draw_string(font, Vector2(r.end.x - cat_w - 4.0, r.position.y + 20.0), cat,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(c.lightened(0.45)))
	var sub := "%s・%s・%s" % [DB.LAYER_NAME[int(d["layer"])], _shape_name(String(d["shape"]), d),
		"%d×%d格" % [int(d["w"]), int(d["h"])]]
	ci.draw_string(font, r.position + Vector2(14, 38), sub,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(c.lightened(0.35)))
	ci.draw_string(font, r.position + Vector2(14, 56), _effect_summary(d),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#ffd98a"))
	_wrap_ci(ci, font, desc, Rect2(r.position.x + 14.0, r.position.y + 64.0, r.size.x - 28.0, r.size.y - 68.0),
		12, C_TEXT)


# 效果摘要：把所有資料驅動的效果欄位翻成一句話，new part 不用寫程式
func _effect_summary(d: Dictionary) -> String:
	var parts: Array = []
	if float(d.get("pts", 0)) > 0.0:
		parts.append("+%d 分" % int(d["pts"]))
	if int(d.get("combo", 0)) > 0:
		parts.append("連擊 +%d" % int(d["combo"]))
	var eff := String(d.get("eff", "score"))
	match eff:
		"mult":
			parts.append("總分 ×%.2f" % float(d.get("mult_step", 1.18)))
		"boost":
			parts.append("經過 ×%.2f" % float(d.get("mult_step", 1.10)))
		"split":
			parts.append("分裂 %d%%" % int(float(d.get("p", 0.6)) * 100.0))
		"kick":
			parts.append("彈射 %d" % int(d.get("kick", 0.0)))
		"portal":
			parts.append("傳送到另一個門")
		"swing":
			parts.append("擺動掃球")
		"wheel":
			parts.append("旋轉切線")
		"accel":
			parts.append("加速 +往下推")
		"decel":
			parts.append("速度 ×0.62")
		"magnet":
			parts.append("引力場")
		"focus":
			parts.append("重疊零件 ×%.1f" % float(d.get("p", 1.8)))
		"pocket":
			parts.append("洞口 ×%.1f" % float(d.get("pocket_mult", 1.0)))
		"pocket_copy":
			parts.append("進洞複製分身")
		"pocket_chain":
			parts.append("進洞 ×1.5・連擊+6")
		_:
			if float(d.get("bounce", 0.0)) > 0.0:
				parts.append("反彈 %.2f" % float(d["bounce"]))
	return "・".join(parts) if parts.size() > 0 else "無效果"


func _count_lines(font: Font, text: String, width: float, size: int) -> int:
	var n := 1
	var line := ""
	for ch in text:
		var probe := line + ch
		if font.get_string_size(probe, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
			n += 1
			line = ch
		else:
			line = probe
	return n


func _shape_name(shape: String, d: Dictionary) -> String:
	match shape:
		"circle":
			return "圓形"
		"rect":
			return "長條"
		"badge":
			return "圓盤"
		"rotor":
			if d.has("swing_amp"):
				return "擺動桿"
			if int(d.get("blades", 1)) > 1:
				return "轉盤"
			return "旋轉桿"
		"field":
			return "場"
		"zone":
			return "洞口帶"
		"poly":
			var src: Array = d.get("poly", PG.POLY_ISO)
			if src.size() == 3:
				var e0: Vector2 = ((src[1] as Vector2) - (src[0] as Vector2)).normalized()
				var e1: Vector2 = ((src[2] as Vector2) - (src[1] as Vector2)).normalized()
				var e2: Vector2 = ((src[0] as Vector2) - (src[2] as Vector2)).normalized()
				if absf(e0.dot(e1)) < 0.25 or absf(e1.dot(e2)) < 0.25 or absf(e2.dot(e0)) < 0.25:
					return "直角三角形"
				return "等腰三角形"
			return "多邊形"
		"arc":
			return "圓弧板"
	return "零件"


func _draw_ghost(ci: CanvasItem, font: Font) -> void:
	if drag_idx < 0 and move_idx < 0:
		return
	var id := ""
	var rot := 0
	if drag_idx >= 0:
		id = String(hand[drag_idx]["id"])
		rot = drag_rot
	else:
		id = String(board.parts[move_idx]["id"])
		rot = move_rot
	var d: Dictionary = DB.def(id)
	var fp: Vector2i = board.foot(id, rot)
	var r := Rect2(G.FX0 + float(drag_cell.x) * G.CELL, G.FY0 + float(drag_cell.y) * G.CELL,
		float(fp.x) * G.CELL, float(fp.y) * G.CELL)
	var c := Color(0.35, 0.9, 0.65, 0.28) if drag_valid else Color(1.0, 0.35, 0.35, 0.28)
	ci.draw_rect(r, c, true)
	ci.draw_rect(r, Color(c.r, c.g, c.b, 0.95), false, 2)
	var dc: Color = d["color"]
	var ctr := r.get_center()
	var fp0: Vector2i = board.foot(id, 0)
	var h0 := Vector2(float(fp0.x), float(fp0.y)) * G.CELL * 0.5 - Vector2(3.0, 3.0)
	var ang := deg_to_rad(float(rot))
	match String(d["shape"]):
		"rect":
			var bar_h := (r.size.x if fp.x >= fp.y else r.size.y) * 0.5 - 12.0
			var bdir := Vector2(1, 0) if fp.x >= fp.y else Vector2(0, 1)
			ci.draw_line(ctr - bdir * bar_h, ctr + bdir * bar_h,
				Color(dc.r * 0.4, dc.g * 0.4, dc.b * 0.45, 0.95), 18.0)
			ci.draw_line(ctr - bdir * bar_h, ctr + bdir * bar_h, dc, 14.0)
			ci.draw_circle(ctr - bdir * bar_h, 9.0, dc.darkened(0.3))
			ci.draw_circle(ctr + bdir * bar_h, 9.0, dc.darkened(0.3))
		"badge":
			var brad := minf(r.size.x, r.size.y) * 0.42
			ci.draw_circle(ctr, brad, Color(dc.r, dc.g, dc.b, 0.55))
			ci.draw_arc(ctr, brad, 0.0, TAU, 28, Color(dc.lightened(0.35), 0.95), 2.0)
			ci.draw_circle(ctr, brad * 0.35, Color(1, 1, 1, 0.35))
		"rotor":
			for k in 4:
				var a := ang + float(k) * PI * 0.5
				ci.draw_line(ctr, ctr + Vector2(cos(a), sin(a)) * minf(r.size.x, r.size.y) * 0.6, dc, 4.0)
		"poly", "arc":
			var tp := PackedVector2Array()
			if String(d["shape"]) == "arc":
				tp = PG.arc_points(d, ctr, rot, 12)["loop"]
			else:
				tp = PG.poly_points(d, ctr, rot)
			ci.draw_colored_polygon(tp, Color(dc.r * 0.6, dc.g * 0.6, dc.b * 0.7, 0.40))
			for i in tp.size():
				ci.draw_line(tp[i], tp[(i + 1) % tp.size()], Color(dc.lightened(0.45), 0.95), 2.0)
		"field", "zone":
			var inner := r.grow(-4.0)
			ci.draw_rect(inner, Color(dc.r, dc.g, dc.b, 0.16), true)
			ci.draw_rect(inner, Color(dc.lightened(0.3), 0.8), false, 2.0)
		_:
			var peg_r := minf(float(d.get("r", 11.5)), minf(r.size.x, r.size.y) * 0.5 - 2.0)
			ci.draw_circle(ctr, peg_r, Color(dc.r, dc.g, dc.b, 0.72))
			ci.draw_arc(ctr, peg_r, 0.0, TAU, 18, Color(1, 1, 1, 0.4), 1.2)
	# 方向箭頭：旋轉零件時一眼看出朝哪個方向（對稱零件也看得出來）
	var dirv := Vector2(cos(ang - PI * 0.5), sin(ang - PI * 0.5))
	var ar := minf(r.size.x, r.size.y) * 0.5 - 6.0
	var perp := Vector2(-dirv.y, dirv.x)
	var atip := ctr + dirv * ar
	ci.draw_colored_polygon(PackedVector2Array([atip, atip - dirv * 10.0 + perp * 6.0,
		atip - dirv * 10.0 - perp * 6.0]), Color(1, 1, 1, 0.8))
	ci.draw_string(font, Vector2(r.position.x + 2.0, r.position.y - 4.0),
		"%s %d°" % [String(d["name"]), rot], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 1, 1, 0.9))
	if int(d["layer"]) == DB.L_BOTTOM:
		ci.draw_rect(Rect2(r.position.x, G.LAND_Y, r.size.x, G.LAND_H), Color(c.r, c.g, c.b, 0.35), true)


func _draw_combo(ci: CanvasItem, font: Font) -> void:
	if state == "select" or score.combo < 2 or state == "build":
		return
	var t := Time.get_ticks_msec() / 1000.0
	var grow := clampf(float(score.combo) / 40.0, 0.0, 1.0)
	var sz := int(round(18.0 + 26.0 * grow))
	var cx := 566.0
	var cy := 212.0
	var col := Color("#ffe9b0")
	if score.combo >= 14:
		col = Color("#ff8a1f")
	if score.combo >= 30:
		col = Color("#ff3b30")
	ci.draw_circle(Vector2(cx, cy - float(sz) * 0.3), float(sz) * 0.92,
		Color(col.r, col.g, col.b, 0.10 + 0.12 * grow))
	var label := "連擊 %d" % score.combo
	var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	ci.draw_string(font, Vector2(cx - tw * 0.5 + 1, cy + 2), label, HORIZONTAL_ALIGNMENT_LEFT, -1, sz,
		Color(0, 0, 0, 0.55))
	ci.draw_string(font, Vector2(cx - tw * 0.5, cy), label, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)
	_ctext_ci(ci, font, cx, cy + float(sz) * 0.62, "×%.2f" % score.combo_mul(),
		maxi(10, int(float(sz) * 0.34)), Color(1.0, 0.86, 0.55, 0.9))


func _draw_floaters(ci: CanvasItem, font: Font) -> void:
	for q in floaters:
		var k := 1.0 - float(q["t"]) / float(q["life"])
		var c: Color = q["c"]
		_ctext_ci(ci, font, (q["p"] as Vector2).x, (q["p"] as Vector2).y, String(q["text"]), int(q["s"]),
			Color(c.r, c.g, c.b, clampf(k * 1.6, 0.0, 1.0)))


func _draw_message(ci: CanvasItem, font: Font) -> void:
	if message == "" or message_t <= 0.0:
		return
	var mw := font.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	ci.draw_rect(Rect2(G.VIEW_W * 0.5 - mw * 0.5 - 12.0, 118, mw + 24.0, 24), Color(0, 0, 0, 0.7), true)
	ci.draw_string(font, Vector2(G.VIEW_W * 0.5 - mw * 0.5, 135), message,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#ffe19a"))


func _draw_select(ci: CanvasItem, font: Font) -> void:
	ci.draw_rect(Rect2(0, 0, G.VIEW_W, G.VIEW_H), Color(0.02, 0.03, 0.05, 0.94), true)
	_ctext_ci(ci, font, 360, 150, "夜市彈珠台　BUILD-RUN", 32, Color("#ffe19a"))
	_ctext_ci(ci, font, 360, 186, "v4 　一關 5 顆球．每顆球前重新抽 8 張零件牌", 14, C_DIM)
	_ctext_ci(ci, font, 360, 214, "固定發射：位置、角度、力道都一樣，只靠你擺的機台決定分數", 12, C_DIMMER)
	for i in DB.SCHOOLS.size():
		var s: Dictionary = DB.SCHOOLS[i]
		var r := _school_rect(i)
		var c: Color = s["color"]
		ci.draw_rect(r, Color("#0f1724"), true)
		ci.draw_rect(r, c, false, 3)
		_ctext_ci(ci, font, r.get_center().x, r.position.y + 42.0, String(s["name"]), 24, c)
		ci.draw_string(font, Vector2(r.position.x + 12, r.position.y + 66),
			"[%d]　%s" % [i + 1, String(s["tag"])], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, C_DIMMER)
		_wrap_ci(ci, font, String(s["desc"]), Rect2(r.position.x + 12, r.position.y + 78,
			r.size.x - 24, 100), 11, Color("#c3d2e0"))
		var y := r.position.y + 186.0
		var seen: Dictionary = {}
		var shown := 0
		var cards: Array = s["deck"]
		for id in cards:
			var key := String(id)
			if seen.has(key):
				continue
			seen[key] = true
			var d: Dictionary = DB.def(key)
			var row := y + float(shown) * 20.0
			ci.draw_circle(Vector2(r.position.x + 22, row), 5.0, d["color"])
			ci.draw_string(font, Vector2(r.position.x + 34, row + 4), String(d["name"]),
				HORIZONTAL_ALIGNMENT_LEFT, 110, 10, Color("#c3d2e0"))
			_ctext_ci(ci, font, r.end.x - 20, row + 4, DB.LAYER_SHORT[int(d["layer"])], 9,
				Color(DB.LAYER_COLOR[int(d["layer"])]))
			shown += 1
			if shown >= 8:
				break
	_ctext_ci(ci, font, 360, 780, "流程：抽 8 張 → 擺盤 → 確定發射 → 打一顆球 → 重新抽 8 張（機台保留）", 12, C_DIM)
	_ctext_ci(ci, font, 360, 806, "總分達標就立刻過關（不用打完 5 顆），領獎勵、清空機台、進下一關（共 6 關）", 12, C_DIM)
	_ctext_ci(ci, font, 360, 840, "上層＝輔助場（磁力／加速／聚光）　中層＝碰撞零件　下層＝結算洞口", 12, C_DIMMER)
	_ctext_ci(ci, font, 360, 866, "滑鼠拖曳放置　滾輪／R 旋轉　右鍵丟棄　1／2／3 選流派　F1 除錯", 12, C_DIMMER)


func _draw_reward(ci: CanvasItem, font: Font) -> void:
	ci.draw_rect(Rect2(0, 0, G.VIEW_W, G.VIEW_H), Color(0, 0, 0, 0.80), true)
	_ctext_ci(ci, font, 360, 300, "第 %d 關 通過　選一個獎勵" % level, 24, C_NEON)
	_ctext_ci(ci, font, 360, 330, "得分 %d ／ 目標 %d" % [int(level_score), int(target)], 14, C_DIM)
	for i in reward_opts.size():
		var o: Dictionary = reward_opts[i]
		var r := _reward_rect(i)
		ci.draw_rect(r, Color("#141c28"), true)
		ci.draw_rect(r, C_WARM, false, 2)
		ci.draw_string(font, Vector2(r.position.x + 22, r.position.y + 38),
			"%d. %s" % [i + 1, String(o["name"])], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("#ffe19a"))
		_wrap_ci(ci, font, String(o["desc"]), Rect2(r.position.x + 22, r.position.y + 54,
			r.size.x - 44, 70), 12, Color("#c3d2e0"))
	_ctext_ci(ci, font, 360, 900, "（第一階段用三選一代替完整商店）", 11, C_DIMMER)


func _draw_levelclear(ci: CanvasItem, font: Font) -> void:
	var box := Rect2(120, 420, 480, 220)
	ci.draw_rect(box.grow(10), Color(0.02, 0.03, 0.06, 0.74), true)
	ci.draw_rect(box, Color("#141c28"), true)
	ci.draw_rect(box, C_NEON, false, 2)
	_ctext_ci(ci, font, 360, box.position.y + 56, "第 %d 關 達 標" % level, 28, Color("#ffe19a"))
	_ctext_ci(ci, font, 360, box.position.y + 98, "%d ／ %d" % [int(level_score), int(target)], 18,
		Color("#c3d2e0"))
	_ctext_ci(ci, font, 360, box.position.y + 138, "5 顆球：%s" % _scores_text(), 12, C_DIM)
	_ctext_ci(ci, font, 360, box.position.y + 176, "最高連擊 %d" % score.combo_best, 13, C_WARM)


func _draw_over(ci: CanvasItem, font: Font) -> void:
	var box := Rect2(110, 420, 500, 250)
	ci.draw_rect(box.grow(10), Color(0.02, 0.03, 0.06, 0.84), true)
	ci.draw_rect(box, Color("#141c28"), true)
	ci.draw_rect(box, C_MAGENTA, false, 2)
	_ctext_ci(ci, font, 360, box.position.y + 56, "關 卡 失 敗", 30, Color("#ff9fbf"))
	_ctext_ci(ci, font, 360, box.position.y + 98, "第 %d 關　%d ／ %d" % [level, int(level_score), int(target)],
		16, Color("#c3d2e0"))
	_ctext_ci(ci, font, 360, box.position.y + 136, "5 顆球：%s" % _scores_text(), 12, C_DIM)
	_ctext_ci(ci, font, 360, box.position.y + 186, "歷關分數 %s" % str(level_scores), 11, C_DIMMER)
	_ctext_ci(ci, font, 360, box.position.y + 220, "按 R 重新開始", 13, C_NEON)


func _draw_allclear(ci: CanvasItem, font: Font) -> void:
	var box := Rect2(100, 400, 520, 280)
	ci.draw_rect(box.grow(12), Color(0.03, 0.02, 0.05, 0.86), true)
	ci.draw_rect(box, Color("#141c28"), true)
	ci.draw_rect(box, C_WARM, false, 3)
	_ctext_ci(ci, font, 360, box.position.y + 62, "全 台 制 霸", 34, Color("#ffe19a"))
	_ctext_ci(ci, font, 360, box.position.y + 106, "%d 關全破　最高連擊 %d" % [LEVELS, score.combo_best],
		16, Color("#c3d2e0"))
	_ctext_ci(ci, font, 360, box.position.y + 144, "機台強化 ×%.2f　牌庫 %d 張" %
		[score.machine_mult, deck.draw_pile.size() + deck.discard_pile.size()], 13, C_NEON)
	_ctext_ci(ci, font, 360, box.position.y + 190, "歷關分數 %s" % str(level_scores), 11, C_DIM)
	_ctext_ci(ci, font, 360, box.position.y + 240, "按 R 再開一台", 14, C_NEON)


func _scores_text() -> String:
	var parts: Array = []
	for s in ball_scores:
		parts.append(str(int(s)))
	return " / ".join(parts)


func _draw_debug(ci: CanvasItem, font: Font) -> void:
	var lines := [
		"F1 DEBUG  fps=%d" % Engine.get_frames_per_second(),
		"state=%s  balls=%d  parts=%d" % [state, balls.alive_count(), board.part_count()],
		"hits=%d  splits=%d  combo=%d  ballx=%.2f" % [total_hits, total_splits, score.combo, score.ball_mult],
		"deal=%d discard=%d placed_cards=%d" % [deck.draw_pile.size(), deck.discard_pile.size(), _placed_cards()],
	]
	ci.draw_rect(Rect2(28, 146, 300, 76), Color(0, 0, 0, 0.65), true)
	for i in lines.size():
		ci.draw_string(font, Vector2(36, 162 + i * 16), String(lines[i]),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#7fe6c8"))


func _placed_cards() -> int:
	var n := 0
	for p in board.parts:
		if board.alive(p) and String(p["id"]) != "peg":
			n += 1
	return n


# =====================================================================
# 繪圖工具
# =====================================================================
func _get_ui_font() -> Font:
	if ui_font == null and ResourceLoader.exists(UI_FONT_PATH):
		var f = load(UI_FONT_PATH)
		if f is Font:
			ui_font = f
	if ui_font == null:
		return ThemeDB.fallback_font
	return ui_font


func _text(ci: CanvasItem, font: Font, x: float, y: float, s: String, size: int, col: Color) -> void:
	ci.draw_string(font, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _ctext(font: Font, cx: float, y: float, s: String, size: int, col: Color) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(font, Vector2(cx - w * 0.5, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _ctext_ci(ci: CanvasItem, font: Font, cx: float, y: float, s: String, size: int, col: Color) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	ci.draw_string(font, Vector2(cx - w * 0.5, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _wrap_ci(ci: CanvasItem, font: Font, text: String, box: Rect2, size: int, col: Color) -> void:
	var line := ""
	var y := box.position.y + float(size) + 4.0
	for ch in text:
		var probe := line + ch
		if font.get_string_size(probe, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > box.size.x:
			ci.draw_string(font, Vector2(box.position.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
			y += float(size) + 5.0
			line = ch
		else:
			line = probe
	if line != "":
		ci.draw_string(font, Vector2(box.position.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _add_fx(pos: Vector2, vel: Vector2, life: float, color: Color, size: float, kind: String) -> void:
	if fx.size() >= FX_MAX:
		fx.remove_at(0)
	fx.append({"p": pos, "v": vel, "t": 0.0, "life": life, "c": color, "s": size, "k": kind})


func _add_float(pos: Vector2, text: String, color: Color, size: int) -> void:
	if floaters.size() >= 70:
		floaters.remove_at(0)
	floaters.append({"p": pos, "text": text, "c": color, "s": size, "t": 0.0, "life": 0.9})


# =====================================================================
# 內嵌節點
# =====================================================================
class FxLayer extends Node2D:
	var items: Array = []

	func _draw() -> void:
		for q in items:
			var life: float = q["life"]
			var k := clampf(1.0 - float(q["t"]) / life, 0.0, 1.0)
			var c: Color = q["c"]
			var col := Color(c.r, c.g, c.b, c.a * k)
			match String(q["k"]):
				"ring":
					var grow := 1.0 - k
					draw_arc(q["p"], float(q["s"]) * (0.22 + grow), 0.0, TAU, 30, col, 1.5 + 2.5 * k)
				"spark":
					var tail: Vector2 = (q["p"] as Vector2) - (q["v"] as Vector2) * 0.045
					draw_line(q["p"], tail, Color(c.r, c.g, c.b, 0.75 * k), 1.6 + 1.4 * k)
					draw_circle(q["p"], 2.0, Color(1, 1, 1, 0.8 * k))
				"flame":
					var rr := float(q["s"]) * (0.34 + 0.55 * k)
					draw_circle(q["p"], rr * 1.7, Color(c.r, c.g, c.b, 0.18 * k))
					draw_circle(q["p"], rr, Color(c.r, c.g, c.b, 0.55 * k))
					draw_circle(q["p"], rr * 0.42, Color(1.0, 0.96, 0.78, 0.62 * k))
				_:
					draw_circle(q["p"], float(q["s"]) * (0.35 + 0.65 * k), Color(c.r, c.g, c.b, 0.5 * k))
					draw_circle(q["p"], float(q["s"]) * 0.3, Color(1, 1, 1, 0.8 * k))


class Overlay extends Node2D:
	var host: Node2D = null

	func _draw() -> void:
		if host != null:
			host.paint_overlay(self)
