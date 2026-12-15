extends Node2D

# =====================================================================
# v3.1 BUILD-RUN — 夜市彈珠台 Roguelike（依規格書重做核心循環）
# 一關 = 5 顆彈珠。每顆球「發射前」重新抽 8 張零件牌，可新增／移動／旋轉／
# 丟棄零件，再用固定位置、角度、力道發射一顆球。同關 5 球共用同一台機台，
# 過關才清空機台。
# =====================================================================

const VIEW := Vector2(720, 1280)
const UI_FONT_PATH := "res://assets/ui_font.otf"

# --- 機台幾何 ---
const FX0 := 55.0
const FX1 := 665.0
const FY0 := 150.0
const COLS := 15
const CELL := 610.0 / 15.0
const ROWS := 19
const FIELD_BOTTOM := FY0 + 19.0 * CELL
const LAND_Y := 936.0
const LAND_H := 52.0
const LAND_CELLS := 10
const LAND_BASE := 26.0
const BALL_R := 10.0
const BALL_MAX_R := 18.0
const BALL_LIFE := 16.0

# --- 發射軌道（機台最右側，不佔建造區） ---
const RAIL_CH_X := 689.0
const RAIL_R_IN := 11.0
const RAIL_R_OUT := 45.0
const ARC_CX := 661.0
const ARC_CY := 330.0
const ARC_DEG := 100.0
const LAUNCH_Y := 888.0
const LAUNCH_SPEED := 1600.0

# --- 分數 ---
const COMBO_STEP := 0.06
const COMBO_CAP := 4.0
const BOUNCE_BONUS := 0.05
const SCORE_SCALE := 2.2
const TARGET_BASE := 1000.0
const TARGET_GROW := 1.18
const LEVELS_TO_WIN := 8
const START_PEGS := 112
const BALLS_PER_LEVEL := 5
const HAND_BASE := 8

# --- UI ---
const HAND_Y := 1004.0
const TILE_H := 66.0
const HAND_X0 := 34.0
const BTN_MAIN := Rect2(250, 1108, 220, 48)
const INFO_BOX := Rect2(34, 1108, 190, 48)

const SHAKE_FIRE := 1.2
const SHAKE_HIT := 2.0
const SHAKE_BIG := 3.4
const SHAKE_CAP := 6.5
const SHAKE_DECAY := 13.0
const FX_MAX := 380

var ui_font: Font = null
var cam: Camera2D = null
var fx_layer: FxLayer = null
var fx: Array[Dictionary] = []
var floaters: Array[Dictionary] = []
var shake_amp := 0.0
var shake_phase := 0.0

var state := "select"
var school_id := "nail"

var deck: Array = []
var discard: Array = []
var hand: Array = []
var hand_size := HAND_BASE

var placed: Array = []
var occ: Array = []
var bodies := {}
var ball_nodes: Array = []

var level := 1
var level_score := 0.0
var target := TARGET_BASE
var ball_index := 0
var ball_score := 0.0
var live_score := 0.0
var combo := 0
var combo_best := 0
var keep_ratio := 0.0
var run_bonus := 1.0
var global_mul := 1.0
var message := ""
var message_t := 0.0
var state_t := 0.0
var level_scores: Array = []

var drag_idx := -1
var drag_rot := 0
var drag_cell := Vector2i(-1, -1)
var drag_valid := false
var move_idx := -1
var move_origin := Vector2i(-1, -1)
var move_rot := 0

var reward_opts: Array = []

var debug := false
var total_hits := 0


func _ready() -> void:
	cam = Camera2D.new()
	cam.position = VIEW * 0.5
	add_child(cam)
	fx_layer = FxLayer.new()
	add_child(fx_layer)
	occ = [{}, {}, {}]
	seed(Time.get_ticks_usec())
	_build_machine()
	queue_redraw()


# =====================================================================
# 機台：外牆 + 發射軌道 + 100° 圓弧
# =====================================================================
func _build_machine() -> void:
	_wall(Vector2(FX0 - 2.0, (FY0 + LAND_Y) * 0.5), Vector2(FX0 - 2.0, LAND_Y), 4.0, 0.42)
	_wall(Vector2(FX1 + 2.0, (FY0 + LAND_Y) * 0.5), Vector2(FX1 + 2.0, LAND_Y), 4.0, 0.42)
	_wall(Vector2(ARC_CX + RAIL_R_IN, (ARC_CY + 902.0) * 0.5), Vector2(ARC_CX + RAIL_R_IN, 902.0), 3.5, 0.22)
	_wall(Vector2(ARC_CX + RAIL_R_OUT, (ARC_CY + 902.0) * 0.5), Vector2(ARC_CX + RAIL_R_OUT, 902.0), 3.5, 0.22)
	var steps := 12
	for ring_r in [RAIL_R_IN, RAIL_R_OUT]:
		for i in steps:
			var a0 := deg_to_rad(ARC_DEG) * float(i) / float(steps)
			var a1 := deg_to_rad(ARC_DEG) * float(i + 1) / float(steps)
			var p0 := Vector2(ARC_CX + ring_r * cos(a0), ARC_CY - ring_r * sin(a0))
			var p1 := Vector2(ARC_CX + ring_r * cos(a1), ARC_CY - ring_r * sin(a1))
			_wall((p0 + p1) * 0.5, p1, 3.5, 0.16)


func _wall(center: Vector2, end: Vector2, radius: float, bounce: float) -> void:
	var w := StaticBody2D.new()
	w.position = center
	var mat := PhysicsMaterial.new()
	mat.bounce = bounce
	mat.friction = 0.02
	w.physics_material_override = mat
	var cs := CollisionShape2D.new()
	var cap := CapsuleShape2D.new()
	cap.radius = radius
	cap.height = maxf(2.0 * radius + 1.0, center.distance_to(end) + 2.0 * radius)
	cs.shape = cap
	cs.rotation = (end - center).angle() + PI * 0.5
	w.add_child(cs)
	w.collision_layer = 2
	w.collision_mask = 0
	add_child(w)


# =====================================================================
# 一關 / 一顆球
# =====================================================================
func _start_run(sid: String) -> void:
	school_id = sid
	deck = PartsDB.deck_for(sid)
	_shuffle(deck)
	discard.clear()
	level = 1
	level_score = 0.0
	run_bonus = 1.0
	combo_best = 0
	hand_size = HAND_BASE
	level_scores.clear()
	total_hits = 0
	_start_level()


func _start_level() -> void:
	_clear_board()
	_place_base_pegs()
	target = roundf(TARGET_BASE * pow(TARGET_GROW, float(level - 1)))
	level_score = 0.0
	ball_index = 0
	_begin_ball()


func _begin_ball() -> void:
	_deal_hand()
	combo = 0
	keep_ratio = 0.0
	ball_score = 0.0
	live_score = 0.0
	state = "build"
	message = "第 %d 關　第 %d/%d 顆球　拖曳零件、滾輪／R 旋轉、右鍵丟棄" % [
		level, ball_index + 1, BALLS_PER_LEVEL]
	message_t = 3.2
	_recalc_auras()
	queue_redraw()


func _clear_board() -> void:
	_clear_balls()
	for b in bodies.values():
		if is_instance_valid(b):
			b.queue_free()
	bodies.clear()
	placed.clear()
	occ = [{}, {}, {}]
	queue_redraw()


func _place_base_pegs() -> void:
	var tries := 0
	var made := 0
	while made < START_PEGS and tries < 600:
		tries += 1
		var cx := randi() % COLS
		var cy := randi() % ROWS
		if cy < 3 or cy > ROWS - 3:
			continue
		if not _cells_free(1, cx, cy, 1, 1):
			continue
		_add_part("peg", 1, cx, cy, 0)
		made += 1


func _deal_hand() -> void:
	hand.clear()
	for i in hand_size:
		if deck.is_empty():
			_reshuffle_discard()
		if deck.is_empty():
			break
		hand.append({"id": String(deck.pop_back()), "placed": false, "rot": 0})


func _reshuffle_discard() -> void:
	if discard.is_empty():
		return
	deck.append_array(discard)
	discard.clear()
	_shuffle(deck)


func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := randi() % (i + 1)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func _end_of_build() -> void:
	for h in hand:
		discard.append(String(h["id"]))
	hand.clear()


# =====================================================================
# 零件 / 佔位
# =====================================================================
func _blocked_cell(cx: int, cy: int) -> bool:
	return cx >= 14 and cy <= 5


func _footprint(id: String, rot: int) -> Vector2i:
	var d := PartsDB.def(id)
	var w := int(d["w"])
	var h := int(d["h"])
	if rot % 180 == 90:
		return Vector2i(h, w)
	return Vector2i(w, h)


func _cells_free(layer: int, cx: int, cy: int, w: int, h: int) -> bool:
	if cx < 0 or cy < 0 or cx + w > COLS or cy + h > ROWS:
		return false
	var g: Dictionary = occ[layer]
	for x in range(cx, cx + w):
		for y in range(cy, cy + h):
			if _blocked_cell(x, y):
				return false
			if g.has(Vector2i(x, y)):
				return false
	return true


func _add_part(id: String, layer: int, cx: int, cy: int, rot: int) -> int:
	var fp := _footprint(id, rot)
	var p := {
		"id": id, "layer": layer, "cx": cx, "cy": cy,
		"cw": fp.x, "ch": fp.y, "rot": rot,
		"mul": 1.0, "addcombo": 0,
	}
	placed.append(p)
	var idx := placed.size() - 1
	var g: Dictionary = occ[layer]
	for x in range(cx, cx + fp.x):
		for y in range(cy, cy + fp.y):
			g[Vector2i(x, y)] = idx
	if layer == PartsDB.L_MID:
		_spawn_body(idx)
	return idx


func _spawn_body(idx: int) -> void:
	var p: Dictionary = placed[idx]
	var d := PartsDB.def(String(p["id"]))
	var rect := _part_rect(p)
	var body := StaticBody2D.new()
	body.position = rect.get_center()
	var mat := PhysicsMaterial.new()
	mat.bounce = float(d["bounce"])
	mat.friction = 0.05
	body.physics_material_override = mat
	var cs := CollisionShape2D.new()
	if String(d["shape"]) == "rect":
		var shape := RectangleShape2D.new()
		var long_side := maxf(rect.size.x, rect.size.y) - 10.0
		if int(p["rot"]) % 180 == 90:
			long_side = minf(rect.size.x, rect.size.y) - 10.0
		shape.size = Vector2(long_side, 13.0)
		cs.shape = shape
		cs.rotation = -0.30 + float(int(p["rot"])) * PI * 0.5
	else:
		var c := CircleShape2D.new()
		c.radius = float(d["r"])
		cs.shape = c
	body.add_child(cs)
	body.collision_layer = 2
	body.collision_mask = 0
	body.set_meta("pi", idx)
	add_child(body)
	bodies[idx] = body


func _remove_part(idx: int) -> void:
	if idx < 0 or idx >= placed.size():
		return
	var p: Dictionary = placed[idx]
	if int(p["layer"]) < 0:
		return
	var g: Dictionary = occ[int(p["layer"])]
	for x in range(int(p["cx"]), int(p["cx"]) + int(p["cw"])):
		for y in range(int(p["cy"]), int(p["cy"]) + int(p["ch"])):
			g.erase(Vector2i(x, y))
	if bodies.has(idx):
		var b = bodies[idx]
		if is_instance_valid(b):
			b.queue_free()
		bodies.erase(idx)
	p["layer"] = -1
	for h in hand:
		if bool(h["placed"]) and String(h["id"]) == String(p["id"]):
			h["placed"] = false
			return
	_recalc_auras()


func _part_rect(p: Dictionary) -> Rect2:
	return Rect2(FX0 + float(p["cx"]) * CELL, FY0 + float(p["cy"]) * CELL,
		float(p["cw"]) * CELL, float(p["ch"]) * CELL)


func _overlap(a: Dictionary, b: Dictionary) -> bool:
	return int(a["cx"]) < int(b["cx"]) + int(b["cw"]) and int(b["cx"]) < int(a["cx"]) + int(a["cw"]) \
		and int(a["cy"]) < int(b["cy"]) + int(b["ch"]) and int(b["cy"]) < int(a["cy"]) + int(a["ch"])


func _recalc_auras() -> void:
	for p in placed:
		p["mul"] = 1.0
		p["addcombo"] = 0
	global_mul = run_bonus
	for t in placed:
		if int(t["layer"]) != PartsDB.L_TOP:
			continue
		var d := PartsDB.def(String(t["id"]))
		var eff := String(d["eff"])
		var v := float(d["p"])
		if eff == "aura_all":
			global_mul += v
			continue
		for p in placed:
			if int(p["layer"]) < 0 or int(p["layer"]) == PartsDB.L_TOP:
				continue
			if not _overlap(p, t):
				continue
			match eff:
				"aura_pts":
					p["mul"] = float(p["mul"]) * (1.0 + v)
				"aura_mult":
					p["mul"] = float(p["mul"]) * v
				"aura_combo":
					p["addcombo"] = int(p["addcombo"]) + int(round(v))


# =====================================================================
# 彈珠（固定發射）
# =====================================================================
func _launch() -> void:
	if state != "fire":
		return
	var ball := _make_ball(Vector2(RAIL_CH_X, LAUNCH_Y), Color("#eef4fb"))
	ball.linear_velocity = Vector2(0.0, -LAUNCH_SPEED)
	_add_shake(SHAKE_FIRE)
	message = "發射！"
	message_t = 0.9


func _make_ball(pos: Vector2, tint: Color) -> RigidBody2D:
	var ball := RigidBody2D.new()
	ball.position = pos
	ball.mass = 0.8
	ball.linear_damp = 0.02
	ball.angular_damp = 0.05
	ball.gravity_scale = 1.0
	ball.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	ball.collision_layer = 1
	ball.collision_mask = 2
	ball.contact_monitor = true
	ball.max_contacts_reported = 4
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = BALL_R
	cs.shape = c
	ball.add_child(cs)
	var vis := BallVisual.new()
	vis.radius = BALL_R
	vis.tint = tint
	ball.add_child(vis)
	add_child(ball)
	ball.set_meta("life", 0.0)
	ball.set_meta("hits", 0)
	ball.set_meta("bounces", 0)
	ball.set_meta("bscore", 0.0)
	ball.set_meta("bmul", 1.0)
	ball.set_meta("splits", 0)
	ball.set_meta("hit_t", {})
	ball.set_meta("fx_done", {})
	ball.body_entered.connect(_on_hit.bind(ball))
	ball_nodes.append(ball)
	return ball


func _clear_balls() -> void:
	for b in ball_nodes:
		if is_instance_valid(b):
			b.queue_free()
	ball_nodes.clear()


func _on_hit(other: Node, ball: RigidBody2D) -> void:
	if not is_instance_valid(ball):
		return
	if not other.has_meta("pi"):
		return
	var pi := int(other.get_meta("pi"))
	if pi < 0 or pi >= placed.size():
		return
	var p: Dictionary = placed[pi]
	if debug and total_hits < 6:
		print("HIT pi=%d id=%s layer=%d" % [pi, String(p["id"]), int(p["layer"])])
	if int(p["layer"]) != PartsDB.L_MID:
		return
	var rec: Dictionary = ball.get_meta("hit_t")
	var now := Time.get_ticks_msec()
	if now - int(rec.get(pi, -9999)) < 130:
		return
	rec[pi] = now
	ball.set_meta("hit_t", rec)

	var d := PartsDB.def(String(p["id"]))
	var gain := _hit_score(p, d)
	ball.set_meta("bscore", float(ball.get_meta("bscore")) + gain)
	live_score += gain * float(ball.get_meta("bmul"))
	ball.set_meta("hits", int(ball.get_meta("hits")) + 1)
	ball.set_meta("bounces", int(ball.get_meta("bounces")) + 1)
	total_hits += 1
	combo += int(d["combo"]) + int(p["addcombo"])
	combo_best = maxi(combo_best, combo)

	var col: Color = d["color"]
	_add_fx(ball.position, ball.linear_velocity * 0.2, 0.24, col, 10.0, "pop")
	_add_float(ball.position, "+%d" % int(gain), col.lightened(0.2), 13)
	if gain >= 30.0:
		_add_fx(ball.position, Vector2.ZERO, 0.42, Color("#ffe19a"), 24.0, "ring")
		_add_shake(SHAKE_HIT, true)
	else:
		_add_shake(SHAKE_HIT * 0.5, true)

	var done: Dictionary = ball.get_meta("fx_done")
	if not done.has(pi):
		done[pi] = true
		ball.set_meta("fx_done", done)
		_try_effect(String(d["eff"]), float(d["p"]), ball, d, p)


func _hit_score(p: Dictionary, d: Dictionary) -> float:
	var cm := minf(COMBO_CAP, 1.0 + COMBO_STEP * float(combo))
	var pm := minf(3.0, float(p["mul"]))
	var gm := minf(2.6, global_mul)
	return roundf(float(d["pts"]) * pm * cm * gm * SCORE_SCALE)


func _try_effect(eff: String, pr: float, ball: RigidBody2D, d: Dictionary, p: Dictionary) -> void:
	if eff == "":
		return
	if eff == "split":
		if float(ball.get_meta("splits")) < 2.0 and ball_nodes.size() < 7 and randf() < pr:
			ball.set_meta("splits", float(ball.get_meta("splits")) + 1.0)
			call_deferred("_spawn_split", ball)
	elif eff == "grow":
		if randf() < pr:
			_grow_ball(ball)
	elif eff == "speed":
		ball.linear_velocity += Vector2(0.0, 320.0)
	elif eff == "slow":
		ball.linear_velocity *= 0.55
	elif eff == "mult":
		if randf() < pr:
			ball.set_meta("bmul", minf(4.0, float(ball.get_meta("bmul")) * 1.5))
			_add_float(ball.position, "×%.1f" % float(ball.get_meta("bmul")), Color("#ffd166"), 16)
			_add_fx(ball.position, Vector2.ZERO, 0.45, Color("#ffd166"), 26.0, "ring")
	elif eff == "hole":
		if randf() < pr:
			var bonus: float = roundf(float(d["pts"]) * float(p["mul"]) * global_mul * SCORE_SCALE)
			_add_float(ball.position, "入洞 +%d" % int(bonus), Color("#ff9fbf"), 17)
			_sink_ball(ball, bonus)
			_add_shake(SHAKE_BIG)
			_add_fx(ball.position, Vector2.ZERO, 0.6, Color("#ff6b9d"), 40.0, "ring")


func _spawn_split(src: RigidBody2D) -> void:
	if not is_instance_valid(src):
		return
	var nb := _make_ball(src.position + Vector2(randf_range(-10, 10), -4), Color("#8ee6c8"))
	nb.set_meta("bmul", float(src.get_meta("bmul")))
	nb.set_meta("splits", 2.0)
	nb.set_meta("life", float(src.get_meta("life")))
	nb.linear_velocity = src.linear_velocity * 0.7 + Vector2(randf_range(-120, 120), randf_range(-40, 60))
	_add_float(src.position, "分裂！", Color("#8ee6c8"), 15)
	_add_fx(src.position, Vector2.ZERO, 0.5, Color("#8ee6c8"), 28.0, "ring")
	_add_shake(SHAKE_BIG)


func _grow_ball(ball: RigidBody2D) -> void:
	var cs := ball.get_child(0) as CollisionShape2D
	if cs == null or not (cs.shape is CircleShape2D):
		return
	var c := cs.shape as CircleShape2D
	if c.radius >= BALL_MAX_R - 0.1:
		return
	c.radius = minf(BALL_MAX_R, c.radius * 1.4)
	var vis := ball.get_child(1) as BallVisual
	if vis != null:
		vis.radius = c.radius
	_add_float(ball.position, "變大", Color("#b0f0ff"), 14)
	_add_fx(ball.position, Vector2.ZERO, 0.4, Color("#b0f0ff"), 24.0, "ring")


func _sink_ball(ball: RigidBody2D, bonus: float) -> void:
	ball_score += (float(ball.get_meta("bscore")) + bonus) * float(ball.get_meta("bmul"))
	ball.queue_free()
	ball_nodes.erase(ball)


func _land_ball(ball: RigidBody2D) -> void:
	var x := clampf(ball.position.x, FX0 + 1.0, FX1 - 1.0)
	var bounces := int(ball.get_meta("bounces"))
	var base := LAND_BASE * (1.0 + BOUNCE_BONUS * float(bounces)) * SCORE_SCALE
	var bonus := 0.0
	var mult := 1.0
	keep_ratio = 0.0
	for p in placed:
		if int(p["layer"]) != PartsDB.L_BOTTOM:
			continue
		var r := _part_rect(p)
		if x < r.position.x or x > r.end.x:
			continue
		var d := PartsDB.def(String(p["id"]))
		match String(d["eff"]):
			"lpts":
				bonus += float(d["pts"]) * float(p["mul"]) * global_mul * SCORE_SCALE
				_add_fx(Vector2(x, r.position.y + r.size.y * 0.5), Vector2.ZERO, 0.45,
					Color(d["color"]), 24.0, "ring")
			"lmult":
				mult *= float(d["pts"])
				_add_float(Vector2(x, LAND_Y - 26.0), "落點 ×%d" % int(d["pts"]),
					Color("#ffd166"), 16)
			"keep":
				keep_ratio = 0.5
	ball_score += (float(ball.get_meta("bscore")) + base + bonus) * mult * float(ball.get_meta("bmul"))
	ball.queue_free()
	ball_nodes.erase(ball)


# =====================================================================
# 每幀
# =====================================================================
func _process(delta: float) -> void:
	message_t = maxf(0.0, message_t - delta)
	state_t += delta
	_update_shake(delta)
	_update_fx(delta)
	_update_floaters(delta)
	match state:
		"aim":
			if state_t > 0.45:
				state = "fire"
				state_t = 0.0
				_launch()
		"fire":
			_watch_balls(delta)
			if ball_nodes.is_empty():
				state = "settle"
				state_t = 0.0
		"settle":
			_watch_balls(delta)
			if ball_nodes.is_empty() and state_t > 1.15:
				_after_ball()
		"levelclear":
			if state_t > 2.4:
				_open_reward()
	queue_redraw()


func _watch_balls(delta: float) -> void:
	var i := ball_nodes.size() - 1
	while i >= 0:
		var b = ball_nodes[i]
		if not is_instance_valid(b):
			ball_nodes.remove_at(i)
			i -= 1
			continue
		var life := float(b.get_meta("life")) + delta
		b.set_meta("life", life)
		if b.position.y >= LAND_Y - BALL_R:
			_land_ball(b)
		elif life > BALL_LIFE or b.position.y > 1030.0 or b.position.x < 12.0 or b.position.x > 712.0:
			_land_ball(b)
		i -= 1


func _after_ball() -> void:
	ball_score = roundf(ball_score)
	level_score += ball_score
	ball_index += 1
	combo = 0
	if ball_index >= BALLS_PER_LEVEL:
		_finish_level()
	else:
		_begin_ball()


func _finish_level() -> void:
	level_scores.append(level_score)
	if level_score >= target:
		state = "levelclear"
		state_t = 0.0
		message = "第 %d 關 達標！" % level
		message_t = 2.0
		_add_shake(SHAKE_BIG)
	else:
		state = "over"


# =====================================================================
# 獎勵（第一階段迷你商店：三選一）
# =====================================================================
func _open_reward() -> void:
	state = "reward"
	state_t = 0.0
	reward_opts.clear()
	var pool := ["part", "mult", "hand"]
	_shuffle(pool)
	for k in 3:
		var kind := String(pool[k])
		match kind:
			"part":
				var all := PartsDB.deck_for(school_id)
				var pid := String(all[randi() % all.size()])
				reward_opts.append({"kind": "part", "id": pid, "name": "零件補給",
					"desc": "牌庫永久 +3 張「%s」" % String(PartsDB.def(pid)["name"])})
			"mult":
				reward_opts.append({"kind": "mult", "id": "", "name": "機台強化",
					"desc": "之後所有得分 ×1.15（目前 ×%.2f）" % run_bonus})
			"hand":
				reward_opts.append({"kind": "hand", "id": "", "name": "加大托盤",
					"desc": "每顆球多抽 1 張牌（%d → %d）" % [hand_size, mini(12, hand_size + 1)]})


func _take_reward(i: int) -> void:
	if i < 0 or i >= reward_opts.size():
		return
	var o: Dictionary = reward_opts[i]
	match String(o["kind"]):
		"part":
			for k in 3:
				deck.append(String(o["id"]))
		"mult":
			run_bonus *= 1.15
		"hand":
			hand_size = mini(12, hand_size + 1)
	if level >= LEVELS_TO_WIN:
		state = "clear"
		state_t = 0.0
		return
	level += 1
	_start_level()


# =====================================================================
# 輸入
# =====================================================================
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_handle_press(event.position)
		else:
			_handle_release(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		var pi := _part_at(event.position)
		if pi >= 0:
			_remove_part(pi)
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed \
			and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		if drag_idx >= 0 or move_idx >= 0:
			_rotate_drag()
	elif event is InputEventMouseMotion:
		_drag_update(event.position)
	elif event is InputEventKey and event.pressed:
		if event.keycode == KEY_R:
			if drag_idx >= 0 or move_idx >= 0:
				_rotate_drag()
			elif state == "select" or state == "over" or state == "clear":
				_start_run(school_id)
		elif event.keycode == KEY_1 and state == "select":
			_start_run(String(PartsDB.SCHOOLS[0]["id"]))
		elif event.keycode == KEY_2 and state == "select":
			_start_run(String(PartsDB.SCHOOLS[1]["id"]))
		elif event.keycode == KEY_3 and state == "select":
			_start_run(String(PartsDB.SCHOOLS[2]["id"]))


func _rotate_drag() -> void:
	if drag_idx >= 0:
		drag_rot = (drag_rot + 90) % 360
		hand[drag_idx]["rot"] = drag_rot
		_drag_update(get_global_mouse_position())
	elif move_idx >= 0:
		move_rot = (move_rot + 90) % 360
		placed[move_idx]["rot"] = move_rot
		_refresh_move()
		_drag_update(get_global_mouse_position())
	queue_redraw()


func _handle_press(pos: Vector2) -> void:
	if state == "select":
		for i in PartsDB.SCHOOLS.size():
			if _school_rect(i).has_point(pos):
				_start_run(String(PartsDB.SCHOOLS[i]["id"]))
				return
		return
	if state == "reward":
		for i in reward_opts.size():
			if _reward_rect(i).has_point(pos):
				_take_reward(i)
				return
		return
	if state == "over" or state == "clear" or state == "levelclear" or state == "fire" or state == "settle":
		return
	if BTN_MAIN.has_point(pos):
		if state == "build":
			_end_of_build()
			state = "aim"
			state_t = 0.0
			message = "準備發射…"
			message_t = 0.8
		return
	var hi := _hand_at(pos)
	if hi >= 0:
		if not bool(hand[hi]["placed"]):
			drag_idx = hi
			drag_rot = int(hand[hi]["rot"])
			_drag_update(pos)
		return
	var pi := _part_at(pos)
	if pi >= 0:
		var p: Dictionary = placed[pi]
		if int(p["layer"]) == PartsDB.L_MID and bodies.has(pi):
			var b = bodies[pi]
			if is_instance_valid(b):
				b.queue_free()
			bodies.erase(pi)
		move_idx = pi
		move_origin = Vector2i(int(p["cx"]), int(p["cy"]))
		move_rot = int(p["rot"])
		var g: Dictionary = occ[int(p["layer"])]
		for x in range(int(p["cx"]), int(p["cx"]) + int(p["cw"])):
			for y in range(int(p["cy"]), int(p["cy"]) + int(p["ch"])):
				g.erase(Vector2i(x, y))
		p["cx"] = -99
		_drag_update(pos)
		return


func _handle_release(pos: Vector2) -> void:
	if drag_idx >= 0:
		if drag_valid:
			var id := String(hand[drag_idx]["id"])
			var d := PartsDB.def(id)
			var layer := int(d["layer"])
			var idx := _add_part(id, layer, drag_cell.x, drag_cell.y, drag_rot)
			hand[drag_idx]["placed"] = true
			_recalc_auras()
			_add_fx(_part_rect(placed[idx]).get_center(), Vector2.ZERO, 0.42,
				Color(PartsDB.LAYER_COLOR[layer]), 26.0, "ring")
			_add_shake(1.0)
		drag_idx = -1
		drag_valid = false
		queue_redraw()
	elif move_idx >= 0:
		var p: Dictionary = placed[move_idx]
		if drag_valid:
			var layer := int(p["layer"])
			p["cx"] = drag_cell.x
			p["cy"] = drag_cell.y
			p["rot"] = move_rot
			var fp := _footprint(String(p["id"]), move_rot)
			p["cw"] = fp.x
			p["ch"] = fp.y
			var g: Dictionary = occ[layer]
			for x in range(int(p["cx"]), int(p["cx"]) + int(p["cw"])):
				for y in range(int(p["cy"]), int(p["cy"]) + int(p["ch"])):
					g[Vector2i(x, y)] = move_idx
			if layer == PartsDB.L_MID:
				_spawn_body(move_idx)
			_recalc_auras()
		else:
			_refresh_move()
		move_idx = -1
		drag_valid = false
		queue_redraw()


func _refresh_move() -> void:
	if move_idx < 0:
		return
	var p: Dictionary = placed[move_idx]
	var layer := int(p["layer"])
	var fp := _footprint(String(p["id"]), move_rot)
	p["cx"] = move_origin.x
	p["cy"] = move_origin.y
	p["rot"] = move_rot
	p["cw"] = fp.x
	p["ch"] = fp.y
	var g: Dictionary = occ[layer]
	for x in range(int(p["cx"]), int(p["cx"]) + int(p["cw"])):
		for y in range(int(p["cy"]), int(p["cy"]) + int(p["ch"])):
			g[Vector2i(x, y)] = move_idx
	if layer == PartsDB.L_MID and not bodies.has(move_idx):
		_spawn_body(move_idx)
	_recalc_auras()


func _drag_update(pos: Vector2) -> void:
	var id := ""
	var rot := 0
	if drag_idx >= 0:
		id = String(hand[drag_idx]["id"])
		rot = drag_rot
	elif move_idx >= 0:
		id = String(placed[move_idx]["id"])
		rot = move_rot
	else:
		return
	var d := PartsDB.def(id)
	var fp := _footprint(id, rot)
	drag_cell = Vector2i(int(floor((pos.x - FX0) / CELL - float(fp.x) * 0.5 + 0.5)),
		int(floor((pos.y - FY0) / CELL - float(fp.y) * 0.5 + 0.5)))
	var layer := int(d["layer"])
	if move_idx >= 0:
		layer = int(placed[move_idx]["layer"])
	drag_valid = _cells_free(layer, drag_cell.x, drag_cell.y, fp.x, fp.y)
	queue_redraw()


func _school_rect(i: int) -> Rect2:
	return Rect2(42 + i * 214, 300, 196, 420)


func _reward_rect(i: int) -> Rect2:
	return Rect2(70, 380 + i * 150, 580, 128)


func _hand_rect(i: int) -> Rect2:
	var n := maxi(1, hand.size())
	var tw: float = clampf((FX1 - FX0 - 10.0 - float(n - 1) * 6.0) / float(n), 40.0, TILE_H)
	return Rect2(HAND_X0 + float(i) * (tw + 6.0), HAND_Y, tw, TILE_H)


func _part_at(pos: Vector2) -> int:
	for i in range(placed.size() - 1, -1, -1):
		var p: Dictionary = placed[i]
		if int(p["layer"]) < 0:
			continue
		if _part_rect(p).has_point(pos):
			return i
	return -1


func _hand_at(pos: Vector2) -> int:
	for i in hand.size():
		if _hand_rect(i).has_point(pos):
			return i
	return -1


# =====================================================================
# 繪圖
# =====================================================================
func _draw() -> void:
	var font := _get_ui_font()
	draw_rect(Rect2(0, 0, 720, 1280), Color("#0b1017"), true)
	_draw_cabinet()
	draw_rect(Rect2(FX0, FY0, FX1 - FX0, FIELD_BOTTOM - FY0), Color("#0d1724"), true)
	_draw_grid()
	_draw_bottom_layer(font)
	_draw_mid_layer(font)
	_draw_top_layer(font)
	_draw_landing(font)
	_draw_rail(font)
	_draw_hud(font)
	if state == "select":
		_draw_select(font)
	elif state == "reward":
		_draw_reward(font)
	elif state == "levelclear":
		_draw_levelclear(font)
	elif state == "over":
		_draw_over(font)
	elif state == "clear":
		_draw_allclear(font)
	else:
		if state == "build" or state == "aim":
			_draw_hand(font)
		_draw_status(font)
	_draw_combo(font)
	_draw_floaters(font)
	if message != "" and message_t > 0.0:
		var mw := font.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_rect(Rect2(360.0 - mw * 0.5 - 10.0, 118, mw + 20.0, 22), Color(0, 0, 0, 0.62), true)
		draw_string(font, Vector2(360.0 - mw * 0.5, 134), message, HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
			Color("#ffe19a"))


func _draw_cabinet() -> void:
	draw_rect(Rect2(12, 24, 696, 1250), Color("#151d29"), true)
	draw_rect(Rect2(12, 24, 696, 1250), Color("#2c3c52"), false, 3)
	draw_rect(Rect2(20, 32, 680, 1234), Color("#0f1620"), true)


func _draw_grid() -> void:
	for cx in range(COLS + 1):
		var x := FX0 + float(cx) * CELL
		draw_line(Vector2(x, FY0), Vector2(x, FIELD_BOTTOM), Color(1, 1, 1, 0.045), 1)
	for cy in range(ROWS + 1):
		var y := FY0 + float(cy) * CELL
		draw_line(Vector2(FX0, y), Vector2(FX1, y), Color(1, 1, 1, 0.045), 1)
	draw_rect(Rect2(FX0 + 14 * CELL, FY0, CELL, 4 * CELL), Color(1, 1, 1, 0.05), true)
	draw_rect(Rect2(FX0, FY0, FX1 - FX0, FIELD_BOTTOM - FY0), Color("#6d8299"), false, 3)


func _draw_bottom_layer(font: Font) -> void:
	for p in placed:
		if int(p["layer"]) != PartsDB.L_BOTTOM:
			continue
		var r := _part_rect(p)
		var d := PartsDB.def(String(p["id"]))
		var c: Color = d["color"]
		draw_rect(r.grow(-3), Color(c.r, c.g, c.b, 0.12), true)
		draw_rect(r.grow(-3), Color(c.r, c.g, c.b, 0.55), false, 2)
		_ctext_at(font, r.get_center().x, r.get_center().y + 5.0, String(d["tag"]), 15, c)


func _draw_mid_layer(font: Font) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for p in placed:
		if int(p["layer"]) != PartsDB.L_MID:
			continue
		var d := PartsDB.def(String(p["id"]))
		var c: Color = d["color"]
		var r := _part_rect(p)
		var ctr := r.get_center()
		var boosted := float(p["mul"]) > 1.001
		match String(d["shape"]):
			"rect":
				var long_side := maxf(r.size.x, r.size.y) - 8.0
				if int(p["rot"]) % 180 == 90:
					long_side = minf(r.size.x, r.size.y) - 8.0
				draw_set_transform(ctr, -0.30 + float(int(p["rot"])) * PI * 0.5, Vector2.ONE)
				draw_rect(Rect2(-long_side * 0.5, -7.0, long_side, 14.0), c, true)
				draw_rect(Rect2(-long_side * 0.5, -7.0, long_side, 14.0), Color(1, 1, 1, 0.5), false, 2)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			_:
				var rad := float(d["r"])
				draw_circle(ctr, rad + (3.0 if boosted else 0.0), Color(c.r, c.g, c.b, 0.18))
				draw_circle(ctr, rad, c)
				draw_circle(ctr + Vector2(-rad * 0.32, -rad * 0.34), rad * 0.34, Color(1, 1, 1, 0.75))
				if String(p["id"]) == "hole":
					draw_circle(ctr, rad * 0.55, Color("#0b1220"))
				if boosted:
					draw_arc(ctr, rad + 5.0, 0.0, TAU, 22, Color("#ffd166"), 2.0)
		if String(p["id"]) != "hole" and String(p["id"]) != "peg":
			_ctext_at(font, ctr.x, ctr.y + 5.0, String(d["tag"]),
				13 if float(d["r"]) < 12.0 else 15, Color("#101a28"))
		if String(p["id"]) == "mill":
			for k in 4:
				var a := t * 2.4 + float(k) * PI * 0.5
				draw_line(ctr, ctr + Vector2(cos(a), sin(a)) * (r.size.x * 0.46),
					Color(c.r, c.g, c.b, 0.55), 3.0)


func _draw_top_layer(font: Font) -> void:
	for p in placed:
		if int(p["layer"]) != PartsDB.L_TOP:
			continue
		var r := _part_rect(p)
		var d := PartsDB.def(String(p["id"]))
		var c: Color = d["color"]
		draw_rect(r.grow(-4), Color(c.r, c.g, c.b, 0.10), true)
		var rr := r.grow(-4)
		var x := rr.position.x
		while x < rr.end.x:
			draw_line(Vector2(x, rr.position.y), Vector2(minf(x + 6.0, rr.end.x), rr.position.y), c, 2)
			draw_line(Vector2(x, rr.end.y), Vector2(minf(x + 6.0, rr.end.x), rr.end.y), c, 2)
			x += 12.0
		var y := rr.position.y
		while y < rr.end.y:
			draw_line(Vector2(rr.position.x, y), Vector2(rr.position.x, minf(y + 6.0, rr.end.y)), c, 2)
			draw_line(Vector2(rr.end.x, y), Vector2(rr.end.x, minf(y + 6.0, rr.end.y)), c, 2)
			y += 12.0
		_ctext_at(font, r.get_center().x, r.get_center().y + 6.0, String(d["tag"]), 18, c)


func _draw_landing(font: Font) -> void:
	draw_rect(Rect2(FX0, LAND_Y, FX1 - FX0, LAND_H), Color("#08111c"), true)
	var w := (FX1 - FX0) / float(LAND_CELLS)
	for i in LAND_CELLS:
		var r := Rect2(FX0 + float(i) * w + 1.5, LAND_Y + 2.0, w - 3.0, LAND_H - 4.0)
		draw_rect(r, Color(1, 1, 1, 0.035), true)
		draw_rect(r, Color(0.45, 0.55, 0.7, 0.3), false, 1)
		_ctext_at(font, r.get_center().x, r.get_center().y + 2.0, "×1", 16, Color("#8fa6bb"))
	draw_line(Vector2(FX0, LAND_Y), Vector2(FX1, LAND_Y), Color("#6d8299"), 3)


func _draw_rail(font: Font) -> void:
	var c1 := Color("#39536e")
	draw_line(Vector2(ARC_CX + RAIL_R_IN, 900.0), Vector2(ARC_CX + RAIL_R_IN, ARC_CY), c1, 3)
	draw_line(Vector2(ARC_CX + RAIL_R_OUT, 900.0), Vector2(ARC_CX + RAIL_R_OUT, ARC_CY), c1, 3)
	draw_arc(Vector2(ARC_CX, ARC_CY), RAIL_R_IN, -deg_to_rad(ARC_DEG), 0.0, 22, c1, 3)
	draw_arc(Vector2(ARC_CX, ARC_CY), RAIL_R_OUT, -deg_to_rad(ARC_DEG), 0.0, 22, c1, 3)
	var ang := -deg_to_rad(ARC_DEG)
	draw_arc(Vector2(ARC_CX, ARC_CY), RAIL_R_OUT, ang - 0.18, ang + 0.06, 8, Color("#8ee6c8"), 3)
	draw_rect(Rect2(RAIL_CH_X - 13.0, 902.0, 26.0, 26.0), Color("#243040"), true)
	draw_rect(Rect2(RAIL_CH_X - 13.0, 902.0, 26.0, 26.0), Color("#6d8299"), false, 2)
	draw_circle(Vector2(RAIL_CH_X, 915.0), 7.0, Color("#9fb6cc"))
	draw_string(font, Vector2(636, 948), "固定發射", HORIZONTAL_ALIGNMENT_LEFT, -1, 10,
		Color("#5b7186"))


func _draw_hud(font: Font) -> void:
	if state == "select":
		return
	draw_string(font, Vector2(30, 26), "PACHINKO BUILD-RUN  /  v3.1", HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
		Color("#dce7f2"))
	draw_string(font, Vector2(424, 26), "第 %d 關　目標 %d" % [level, int(target)],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#8fa6bb"))
	var frac := clampf(level_score / maxf(1.0, target), 0.0, 1.0)
	draw_rect(Rect2(30, 34, 660, 8), Color(1, 1, 1, 0.08), true)
	draw_rect(Rect2(30, 34, 660 * frac, 8),
		Color("#8ee6c8") if frac >= 1.0 else Color("#ffd166"), true)
	draw_string(font, Vector2(30, 70), "%d" % int(level_score), HORIZONTAL_ALIGNMENT_LEFT, -1, 26,
		Color("#ffffff"))
	var w := font.get_string_size("%d" % int(level_score), HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	draw_string(font, Vector2(36 + w, 70), "/ %d" % int(target), HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
		Color("#7d93a8"))
	draw_string(font, Vector2(232, 70), "球", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#8fa6bb"))
	for i in BALLS_PER_LEVEL:
		var cx := 254.0 + float(i) * 20.0
		var done := i < ball_index
		var cur := i == ball_index and state != "levelclear"
		draw_circle(Vector2(cx, 64), 7.0,
			Color("#ffe19a") if done else (Color("#e6eef7") if cur else Color(1, 1, 1, 0.12)))
		draw_circle(Vector2(cx, 64), 7.0, Color("#9fb6cc"), false, 1)
	var sd: Dictionary = PartsDB.school_def(school_id)
	draw_string(font, Vector2(560, 70), String(sd["name"]), HORIZONTAL_ALIGNMENT_RIGHT, 100, 13,
		Color(sd["color"]))
	if ball_score > 0.0 and state == "build":
		draw_string(font, Vector2(420, 70), "上顆 %d" % int(ball_score),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#ffd166"))


func _draw_hand(font: Font) -> void:
	draw_rect(Rect2(26, 992, 668, 90), Color("#121a25"), true)
	draw_rect(Rect2(26, 992, 668, 90), Color("#2b3a4c"), false, 2)
	for i in hand.size():
		var r := _hand_rect(i)
		var id := String(hand[i]["id"])
		var d := PartsDB.def(id)
		var layer := int(d["layer"])
		var c: Color = d["color"]
		var used := bool(hand[i]["placed"])
		draw_rect(r, Color(0.05, 0.07, 0.1, 0.95), true)
		draw_rect(r, Color(PartsDB.LAYER_COLOR[layer]) if not used else Color(1, 1, 1, 0.12), false, 2)
		if used:
			_ctext_at(font, r.get_center().x, r.get_center().y + 4.0, "已放", 12, Color(1, 1, 1, 0.22))
			continue
		var ctr := Vector2(r.get_center().x, r.position.y + 26.0)
		match String(d["shape"]):
			"zone":
				draw_rect(Rect2(ctr - Vector2(15, 9), Vector2(30, 18)), Color(c.r, c.g, c.b, 0.22), true)
				draw_rect(Rect2(ctr - Vector2(15, 9), Vector2(30, 18)), c, false, 2)
			"aura":
				draw_arc(ctr, 14.0, 0.0, TAU, 20, c, 2.0)
				draw_circle(ctr, 5.0, Color(c.r, c.g, c.b, 0.45))
			"rect":
				draw_set_transform(ctr, -0.30, Vector2.ONE)
				draw_rect(Rect2(-14, -4, 28, 8), c, true)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			_:
				var rr: float = clampf(float(d["r"]), 6.0, 14.0)
				draw_circle(ctr, rr, c)
				draw_circle(ctr + Vector2(-rr * 0.3, -rr * 0.3), rr * 0.35, Color(1, 1, 1, 0.7))
		_ctext_at(font, r.get_center().x, r.position.y + 54.0, String(d["tag"]), 12, c.lightened(0.3))
		draw_string(font, Vector2(r.position.x + 4, r.position.y + 12),
			["下", "中", "上"][layer], HORIZONTAL_ALIGNMENT_LEFT, -1, 9,
			Color(PartsDB.LAYER_COLOR[layer], 0.85))
		if drag_idx == i:
			draw_rect(r.grow(2), Color("#ffe19a"), false, 2)
	if drag_idx >= 0 or move_idx >= 0:
		var did := ""
		var drot := 0
		if drag_idx >= 0:
			did = String(hand[drag_idx]["id"])
			drot = drag_rot
		else:
			did = String(placed[move_idx]["id"])
			drot = move_rot
		var dd := PartsDB.def(did)
		var fp := _footprint(did, drot)
		var rr2 := Rect2(FX0 + float(drag_cell.x) * CELL, FY0 + float(drag_cell.y) * CELL,
			float(fp.x) * CELL, float(fp.y) * CELL)
		var col := Color(0.35, 0.9, 0.65, 0.28) if drag_valid else Color(1.0, 0.35, 0.35, 0.28)
		draw_rect(rr2, col, true)
		draw_rect(rr2, Color(col.r, col.g, col.b, 0.95), false, 2)
		draw_circle(rr2.get_center(), 9.0, Color(dd["color"]))
		_ctext_at(font, rr2.get_center().x, rr2.get_center().y - 14.0,
			"%s %d°" % [String(dd["name"]), drot], 11, Color(1, 1, 1, 0.9))


func _draw_status(font: Font) -> void:
	var label := "確定發射"
	var enabled := state == "build"
	if state == "aim":
		label = "發射中…"
	elif state == "fire":
		label = "彈珠飛行中"
	elif state == "settle":
		label = "結算中"
	draw_rect(BTN_MAIN, Color("#3d5a3f") if enabled else Color("#232f3e"), true)
	draw_rect(BTN_MAIN, Color("#8ee6c8") if enabled else Color("#4c5f74"), false, 2)
	_ctext_at(font, BTN_MAIN.get_center().x, BTN_MAIN.get_center().y + 6.0, label, 17, Color("#ffffff"))
	draw_rect(INFO_BOX, Color("#161f2b"), true)
	draw_rect(INFO_BOX, Color("#33455c"), false, 2)
	_ctext_at(font, INFO_BOX.get_center().x, INFO_BOX.position.y + 18.0,
		"抽牌堆 %d　棄牌 %d" % [deck.size(), discard.size()], 12, Color("#9fb6cc"))
	_ctext_at(font, INFO_BOX.get_center().x, INFO_BOX.position.y + 36.0,
		"機台 %d 個零件" % _part_count(), 12, Color("#7d93a8"))
	draw_rect(Rect2(492, 1108, 190, 48), Color("#161f2b"), true)
	draw_rect(Rect2(492, 1108, 190, 48), Color("#33455c"), false, 2)
	_ctext_at(font, 587, 1126, "本顆得分", 11, Color("#7d93a8"))
	var shown := ball_score
	if state == "fire" or state == "settle" or state == "aim":
		shown = live_score
	_ctext_at(font, 587, 1146, "%d" % int(shown), 18, Color("#ffe19a"))
	_ctext_at(font, 360, 1186,
		"拖曳放置　滾輪／R 旋轉　右鍵丟棄　拖盤上零件可移動", 10, Color("#5b7186"))
	if state == "settle":
		draw_rect(Rect2(200, 878, 320, 34), Color(0, 0, 0, 0.72), true)
		_ctext_at(font, 360, 901, "本顆 +%d" % int(ball_score), 18, Color("#ffe19a"))


func _part_count() -> int:
	var n := 0
	for p in placed:
		if int(p["layer"]) >= 0:
			n += 1
	return n


func _draw_combo(font: Font) -> void:
	if state == "select" or combo < 2:
		return
	var t := Time.get_ticks_msec() / 1000.0
	var grow := clampf(float(combo) / 40.0, 0.0, 1.0)
	var sz := int(round(20.0 + 28.0 * grow))
	var cx := 566.0
	var cy := 212.0
	var hot := combo >= 12
	var col := Color("#ffe9b0")
	if combo >= 12:
		col = Color("#ff8a1f")
	if combo >= 28:
		col = Color("#ff3b30")
	draw_circle(Vector2(cx, cy - float(sz) * 0.3), float(sz) * 0.92,
		Color(col.r, col.g, col.b, 0.10 + 0.12 * grow))
	if hot:
		for i in 9:
			var ph := t * 7.0 + float(i) * 0.77
			var fx2 := cx + sin(ph * 0.83) * float(sz) * 0.7
			var fy := cy + float(sz) * 0.3 - fmod(t * 58.0 + float(i) * 13.0, float(sz))
			draw_circle(Vector2(fx2, fy), 3.0 + 5.0 * grow, Color(1.0, 0.5, 0.08, 0.55))
	var label := "連擊 %d" % combo
	var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	draw_string(font, Vector2(cx - tw * 0.5 + 2, cy + 2), label, HORIZONTAL_ALIGNMENT_LEFT, -1, sz,
		Color(0, 0, 0, 0.55))
	draw_string(font, Vector2(cx - tw * 0.5, cy), label, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)
	_ctext_at(font, cx, cy + float(sz) * 0.62, "×%.2f" % minf(COMBO_CAP, 1.0 + COMBO_STEP * float(combo)),
		maxi(10, int(float(sz) * 0.34)), Color(1.0, 0.86, 0.55, 0.9))


func _draw_select(font: Font) -> void:
	draw_rect(Rect2(0, 0, 720, 1280), Color("#0b1017"), true)
	draw_rect(Rect2(20, 40, 680, 1200), Color("#111a25"), true)
	_ctext(font, 200, "PACHINKO  BUILD-RUN", 32, Color("#ffe19a"))
	_ctext(font, 240, "v3.1　一關 5 顆球，每顆球前重新抽 8 張牌", 14, Color("#9fb6cc"))
	_ctext(font, 268, "固定發射：位置、角度、力道都一樣，只靠你擺的機台決定分數", 12, Color("#7d93a8"))
	for i in PartsDB.SCHOOLS.size():
		var s: Dictionary = PartsDB.SCHOOLS[i]
		var r := _school_rect(i)
		var c: Color = s["color"]
		draw_rect(r, Color("#141c28"), true)
		draw_rect(r, c, false, 3)
		_ctext_at(font, r.get_center().x, r.position.y + 46.0, String(s["name"]), 25, c)
		draw_string(font, Vector2(r.position.x + 14, r.position.y + 76),
			"[%d]　%s" % [i + 1, String(s["tag"])], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#7d93a8"))
		_draw_wrapped(font, String(s["desc"]), Rect2(r.position.x + 14, r.position.y + 92,
			r.size.x - 28, 110), 12, Color("#c3d2e0"))
		var y := r.position.y + 226.0
		var seen := {}
		var shown := 0
		for id in (s["deck"] as Array):
			var key := String(id)
			if seen.has(key):
				continue
			seen[key] = true
			var d := PartsDB.def(key)
			var row := y + float(shown) * 23.0
			draw_circle(Vector2(r.position.x + 26, row), 6.0, d["color"])
			draw_string(font, Vector2(r.position.x + 40, row + 5), String(d["name"]),
				HORIZONTAL_ALIGNMENT_LEFT, 96, 11, Color("#c3d2e0"))
			_ctext_at(font, r.end.x - 24, row + 5, ["下", "中", "上"][int(d["layer"])], 10,
				Color(PartsDB.LAYER_COLOR[int(d["layer"])]))
			shown += 1
			if shown >= 7:
				break
	_ctext(font, 790, "流程：抽 8 張 → 擺盤 → 確定發射 → 打一顆球 → 重新抽 8 張（機台保留）", 12,
		Color("#7d93a8"))
	_ctext(font, 816, "5 顆球總分達標就過關，領獎勵、清空機台、進下一關", 12, Color("#7d93a8"))
	_ctext(font, 842, "下層＝落點算分　中層＝會碰撞　上層＝光環強化重疊零件", 12, Color("#63798f"))
	_ctext(font, 868, "滑鼠拖曳放置　滾輪／R 旋轉　右鍵丟棄　1/2/3 選流派", 12, Color("#63798f"))


func _draw_reward(font: Font) -> void:
	draw_rect(Rect2(0, 0, 720, 1280), Color(0, 0, 0, 0.78), true)
	_ctext(font, 300, "第 %d 關 通過　選一個獎勵" % level, 24, Color("#8ee6c8"))
	_ctext(font, 330, "得分 %d ／ 目標 %d" % [int(level_score), int(target)], 14, Color("#9fb6cc"))
	for i in reward_opts.size():
		var o: Dictionary = reward_opts[i]
		var r := _reward_rect(i)
		draw_rect(r, Color("#141c28"), true)
		draw_rect(r, Color("#ffd166"), false, 2)
		draw_string(font, Vector2(r.position.x + 22, r.position.y + 40),
			"%d. %s" % [i + 1, String(o["name"])], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("#ffe19a"))
		_draw_wrapped(font, String(o["desc"]), Rect2(r.position.x + 22, r.position.y + 56,
			r.size.x - 44, 60), 13, Color("#c3d2e0"))
	_ctext(font, 900, "（第一階段用三選一代替商店）", 11, Color("#5b7186"))


func _draw_levelclear(font: Font) -> void:
	var box := Rect2(120, 400, 480, 220)
	draw_rect(box.grow(10), Color(0.02, 0.03, 0.06, 0.72), true)
	draw_rect(box, Color("#141c28"), true)
	draw_rect(box, Color("#8ee6c8"), false, 2)
	_ctext(font, box.position.y + 54, "第 %d 關 達 標" % level, 28, Color("#ffe19a"))
	_ctext(font, box.position.y + 96, "%d ／ %d" % [int(level_score), int(target)], 18, Color("#c3d2e0"))
	_ctext(font, box.position.y + 136, "5 顆球全部結算完成", 13, Color("#9fb6cc"))
	_ctext(font, box.position.y + 176, "最高連擊 %d" % combo_best, 13, Color("#ffd166"))


func _draw_over(font: Font) -> void:
	var box := Rect2(110, 400, 500, 260)
	draw_rect(box.grow(10), Color(0.02, 0.03, 0.06, 0.8), true)
	draw_rect(box, Color("#141c28"), true)
	draw_rect(box, Color("#ff6b9d"), false, 2)
	_ctext(font, box.position.y + 56, "關 卡 失 敗", 30, Color("#ff9fbf"))
	_ctext(font, box.position.y + 98, "第 %d 關　%d ／ %d" % [level, int(level_score), int(target)], 16,
		Color("#c3d2e0"))
	_ctext(font, box.position.y + 138, "打完 %d 顆球　最高連擊 %d" % [ball_index, combo_best], 14,
		Color("#9fb6cc"))
	_ctext(font, box.position.y + 186, "歷關分數 %s" % str(level_scores.slice(0, 6)), 12,
		Color("#7d93a8"))
	_ctext(font, box.position.y + 226, "按 R 重新開機台", 14, Color("#8ee6c8"))


func _draw_allclear(font: Font) -> void:
	var box := Rect2(100, 380, 520, 300)
	draw_rect(box.grow(12), Color(0.03, 0.02, 0.05, 0.85), true)
	draw_rect(box, Color("#141c28"), true)
	draw_rect(box, Color("#ffd166"), false, 3)
	_ctext(font, box.position.y + 60, "全 台 制 霸", 34, Color("#ffe19a"))
	_ctext(font, box.position.y + 104, "%d 關全破　最高連擊 %d" % [LEVELS_TO_WIN, combo_best], 16,
		Color("#c3d2e0"))
	_ctext(font, box.position.y + 148, "機台強化 ×%.2f　手牌 %d 張" % [run_bonus, hand_size], 14,
		Color("#8ee6c8"))
	_ctext(font, box.position.y + 190, "歷關分數 %s" % str(level_scores.slice(0, 8)), 11,
		Color("#9fb6cc"))
	_ctext(font, box.position.y + 250, "按 R 再開一台", 14, Color("#8ee6c8"))


func _draw_wrapped(font: Font, text: String, box: Rect2, size: int, col: Color) -> void:
	var line := ""
	var y := box.position.y + float(size) + 4.0
	for ch in text:
		var probe := line + ch
		if font.get_string_size(probe, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > box.size.x:
			draw_string(font, Vector2(box.position.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
			y += float(size) + 5.0
			line = ch
		else:
			line = probe
	if line != "":
		draw_string(font, Vector2(box.position.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _ctext(font: Font, y: float, text: String, size: int, col: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(font, Vector2(360.0 - w * 0.5, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _ctext_at(font: Font, cx: float, y: float, text: String, size: int, col: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(font, Vector2(cx - w * 0.5, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


# =====================================================================
# 特效 / 浮動分數 / 震動
# =====================================================================
func _add_fx(pos: Vector2, vel: Vector2, life: float, color: Color, size: float, kind: String) -> void:
	if fx.size() >= FX_MAX:
		fx.remove_at(0)
	fx.append({"p": pos, "v": vel, "t": 0.0, "life": life, "c": color, "s": size, "k": kind})


func _add_float(pos: Vector2, text: String, color: Color, size: int) -> void:
	if floaters.size() >= 60:
		floaters.remove_at(0)
	floaters.append({"p": pos, "text": text, "c": color, "s": size, "t": 0.0, "life": 0.85})


func _update_floaters(delta: float) -> void:
	var i := floaters.size() - 1
	while i >= 0:
		var q: Dictionary = floaters[i]
		q["t"] = float(q["t"]) + delta
		if float(q["t"]) >= float(q["life"]):
			floaters.remove_at(i)
		else:
			q["p"] = (q["p"] as Vector2) + Vector2(0, -34.0 * delta)
		i -= 1


func _draw_floaters(font: Font) -> void:
	for q in floaters:
		var k := 1.0 - float(q["t"]) / float(q["life"])
		var c: Color = q["c"]
		_ctext_at(font, (q["p"] as Vector2).x, (q["p"] as Vector2).y, String(q["text"]), int(q["s"]),
			Color(c.r, c.g, c.b, clampf(k * 1.6, 0.0, 1.0)))


func _update_fx(delta: float) -> void:
	var i := fx.size() - 1
	while i >= 0:
		var q: Dictionary = fx[i]
		q["t"] = float(q["t"]) + delta
		if float(q["t"]) >= float(q["life"]):
			fx.remove_at(i)
		else:
			if String(q["k"]) != "ring":
				q["p"] = (q["p"] as Vector2) + (q["v"] as Vector2) * delta
				q["v"] = (q["v"] as Vector2) * (1.0 - 2.2 * delta) + Vector2(0, 210.0 * delta)
		i -= 1
	if fx_layer != null:
		fx_layer.items = fx
		fx_layer.queue_redraw()


func _add_shake(amount: float, gap := false) -> void:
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


func _get_ui_font() -> Font:
	if ui_font == null and ResourceLoader.exists(UI_FONT_PATH):
		var f = load(UI_FONT_PATH)
		if f is Font:
			ui_font = f
	if ui_font == null:
		return ThemeDB.fallback_font
	return ui_font


# =====================================================================
# 自動遊玩（tests/sim4）
# =====================================================================
func auto_build(limit := 99) -> void:
	var done := 0
	for i in hand.size():
		if done >= limit:
			break
		if bool(hand[i]["placed"]):
			continue
		var id := String(hand[i]["id"])
		var d := PartsDB.def(id)
		var layer := int(d["layer"])
		var best := Vector2i(-1, -1)
		var best_rot := 0
		var best_score := -1000.0
		for rot in [0, 90]:
			var fp := _footprint(id, rot)
			for cy in range(2, ROWS - fp.y):
				for cx in range(0, COLS - fp.x + 1):
					if not _cells_free(layer, cx, cy, fp.x, fp.y):
						continue
					var sc := 0.0
					match layer:
						PartsDB.L_MID:
							sc = -absf(float(cy) - 10.0) - absf(float(cx) - 7.0) * 0.4
						PartsDB.L_BOTTOM:
							sc = float(cy) * 2.0
						PartsDB.L_TOP:
							sc = -absf(float(cy) - 9.0)
					if sc > best_score:
						best_score = sc
						best = Vector2i(cx, cy)
						best_rot = rot
		if best.x >= 0:
			_add_part(id, layer, best.x, best.y, best_rot)
			hand[i]["placed"] = true
			done += 1
	_recalc_auras()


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
					draw_arc(q["p"], float(q["s"]) * (0.25 + grow), 0.0, TAU, 26, col, 1.5 + 2.5 * k)
				_:
					draw_circle(q["p"], float(q["s"]) * (0.35 + 0.65 * k), Color(c.r, c.g, c.b, 0.55 * k))
					draw_circle(q["p"], float(q["s"]) * 0.3 * (0.35 + 0.65 * k), Color(1, 1, 1, 0.8 * k))


class BallVisual extends Node2D:
	var radius := 10.0
	var tint := Color("#eef4fb")

	func _draw() -> void:
		draw_circle(Vector2.ZERO, radius, tint)
		draw_circle(Vector2(-radius * 0.32, -radius * 0.34), radius * 0.34, Color(1, 1, 1, 0.85))
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 22, Color(1, 1, 1, 0.35), 1.0)






