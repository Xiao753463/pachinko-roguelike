extends Node2D

# =====================================================================
# v3 BUILD-RUN — 夜市打彈珠 × 擺盤建造
# 沒有下注、沒有抽選。每輪抽 8 個零件，拖到盤面上（下層／中層／上層），
# 按確定後用 5 顆彈珠打，靠撞擊連擊與落點結算分數，達標進下一輪。
# =====================================================================

const VIEW := Vector2(720, 1280)
const UI_FONT_PATH := "res://assets/ui_font.otf"

# --- 盤面 ---
const FX0 := 55.0
const FX1 := 665.0
const FY0 := 148.0
const COLS := 15
const CELL := 610.0 / 15.0
const ROWS := 20
const FIELD_BOTTOM := FY0 + 20.0 * CELL      # 961
const LAND_Y := 966.0
const LAND_H := 56.0
const LAND_CELLS := 10
const LAND_BASE := 30.0
const BALL_R := 10.0
const BALL_MAX_R := 18.0
const LAUNCH_Y := 116.0
const BALL_LIFE := 14.0

# --- 分數 ---
const COMBO_STEP := 0.06
const COMBO_CAP := 4.0
const BOUNCE_BONUS := 0.05
const SCORE_SCALE := 2.2
const HAND_SIZE := 8
const BALLS_PER_ROUND := 5
const TARGET_BASE := 1000.0
const TARGET_GROW := 1.22
const ROUNDS_TO_WIN := 10
const START_PEGS := 84

# --- UI ---
const HAND_Y := 1038.0
const TILE := 64.0
const HAND_X0 := 40.0
const HAND_GAP := 8.0
const BTN_MAIN := Rect2(250, 1114, 220, 50)
const BTN_REROLL_DISCARD := Rect2(48, 1114, 180, 50)

const SHAKE_FIRE := 0.9
const SHAKE_HIT := 2.0
const SHAKE_BIG := 3.4
const SHAKE_CAP := 6.5
const SHAKE_DECAY := 13.0
const FX_MAX := 380

var ui_font: Font = null
var cam: Camera2D = null
var fx_layer: FxLayer = null
var fx: Array[Dictionary] = []
var shake_amp := 0.0
var shake_phase := 0.0

# --- 流程 ---
var state := "select"          # select / build / ready / fire / resolve / roundwin / over
var school_id := "nail"

# --- 牌庫 ---
var deck: Array = []            # 剩餘牌庫（part id）
var discard: Array = []         # 垃圾區
var hand: Array = []            # [{"id":..,"placed":bool}]
var hand_round: Array = []      # 本輪抽到的 id（進垃圾區用）

# --- 盤面 ---
var placed: Array = []          # {"id","layer","cx","cy","w","h","mul","addcombo","base"}
var occ: Array = []             # 3 個 Dictionary: Vector2i -> placed index
var bodies := {}                # placed index -> StaticBody2D
var ball_nodes: Array = []

# --- 數值 ---
var round_no := 1
var score := 0.0
var target := TARGET_BASE
var balls_left := BALLS_PER_ROUND
var combo := 0
var combo_best := 0
var ball_mult_sum := 1.0
var last_score := 0.0
var keep_ratio := 0.0
var message := ""
var message_t := 0.0
var global_mul := 1.0
var run_bonus := 1.0        # 機台強化：每過一關 +14%，所有得分都吃
var resolve_t := 0.0

# --- 拖曳 ---
var drag_idx := -1
var drag_cell := Vector2i(-1, -1)
var drag_valid := false
var hover_pi := -1

# --- 統計（給模擬用） ---
var debug := false
var total_hits := 0
var total_bounces := 0
var round_scores: Array = []


func _ready() -> void:
	cam = Camera2D.new()
	cam.position = VIEW * 0.5
	add_child(cam)
	fx_layer = FxLayer.new()
	add_child(fx_layer)
	occ = [{}, {}, {}]
	_rand_seed()
	_make_walls()
	state = "select"
	queue_redraw()


func _rand_seed() -> void:
	seed(Time.get_ticks_usec())


# 盤面左右牆（沒有牆的話球會直接滑出場外）
func _make_walls() -> void:
	for wx in [FX0 - 2.0, FX1 + 2.0]:
		var w := StaticBody2D.new()
		w.position = Vector2(wx, (FY0 + LAND_Y) * 0.5)
		var mat := PhysicsMaterial.new()
		mat.bounce = 0.42
		mat.friction = 0.02
		w.physics_material_override = mat
		var cs := CollisionShape2D.new()
		var cap := CapsuleShape2D.new()
		cap.radius = 4.0
		cap.height = LAND_Y - FY0
		cs.shape = cap
		w.add_child(cs)
		w.collision_layer = 2
		w.collision_mask = 0
		add_child(w)


func _get_ui_font() -> Font:
	if ui_font == null and ResourceLoader.exists(UI_FONT_PATH):
		var f = load(UI_FONT_PATH)
		if f is Font:
			ui_font = f
	if ui_font == null:
		return ThemeDB.fallback_font
	return ui_font


# =====================================================================
# 開始一輪（流派）
# =====================================================================
func _start_run(sid: String) -> void:
	school_id = sid
	deck = PartsDB.deck_for(sid)
	_shuffle(deck)
	discard.clear()
	placed.clear()
	occ = [{}, {}, {}]
	bodies.clear()
	round_no = 1
	run_bonus = 1.0
	score = 0.0
	target = TARGET_BASE
	combo_best = 0
	round_scores.clear()
	total_hits = 0
	total_bounces = 0
	_begin_round()


func _begin_round() -> void:
	_clear_board()
	_place_base_pegs()
	_deal_hand()
	balls_left = BALLS_PER_ROUND
	combo = 0
	keep_ratio = 0.0
	last_score = 0.0
	state = "build"
	message = "把零件拖進盤面（右鍵收回），完成後按「確定發射」"
	message_t = 3.0
	_recalc_auras()
	queue_redraw()


func _clear_board() -> void:
	_clear_balls()
	var keep: Array = []
	for p in placed:
		if bool(p.get("perm", false)):
			keep.append(p)
	for b in bodies.values():
		if is_instance_valid(b):
			b.queue_free()
	bodies.clear()
	placed.clear()
	occ = [{}, {}, {}]
	for p in keep:
		var idx := _add_part(String(p["id"]), int(p["layer"]), int(p["cx"]), int(p["cy"]), true)
		placed[idx]["perm"] = true


# 過關時把場上一個最值錢的零件「釘死」成常駐零件（下一輪留著用）
func _promote_one() -> void:
	_promote_exact()
	_promote_exact()


func _promote_exact() -> void:
	var best := -1
	var best_pts := -1.0
	for i in placed.size():
		var p: Dictionary = placed[i]
		if bool(p.get("perm", false)) or int(p["layer"]) == -1:
			continue
		if int(p["layer"]) == PartsDB.L_TOP:
			continue
		var d := PartsDB.def(String(p["id"]))
		var v := float(d["pts"])
		if String(d["eff"]) != "":
			v += 12.0
		if v > best_pts:
			best_pts = v
			best = i
	if best < 0:
		return
	placed[best]["perm"] = true
	placed[best]["base"] = true
	message = "常駐零件：%s（下一輪保留）" % String(PartsDB.def(String(placed[best]["id"]))["name"])
	message_t = 2.6


func _place_base_pegs() -> void:
	# 場上原本就有的零星釘子（第一輪生成後就常駐，不能收回）
	if round_no > 1:
		return
	var tries := 0
	var made := 0
	while made < START_PEGS and tries < 400:
		tries += 1
		var cx := randi() % COLS
		var cy := randi() % ROWS
		# 別擋住發射口與落點列
		if cy < 2 and cx > 9:
			continue
		if cy > ROWS - 3:
			continue
		if _cells_free(1, cx, cy, 1, 1) == false:
			continue
		var idx := _add_part("peg", 1, cx, cy, true)
		placed[idx]["perm"] = true
		made += 1


func _deal_hand() -> void:
	hand.clear()
	hand_round.clear()
	for i in HAND_SIZE:
		if deck.is_empty():
			_reshuffle_discard()
		if deck.is_empty():
			break
		var id: String = String(deck.pop_back())
		hand.append({"id": id, "placed": false})
		hand_round.append(id)


func _reshuffle_discard() -> void:
	if discard.is_empty():
		return
	deck.append_array(discard)
	discard.clear()
	_shuffle(deck)
	message = "垃圾區洗回牌庫（%d 張）" % deck.size()
	message_t = 2.0


func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := randi() % (i + 1)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func _end_of_round_discard() -> void:
	# 沒用到的零件進垃圾區；用掉的（已放上盤面）也進垃圾區
	for h in hand:
		discard.append(String(h["id"]))


# =====================================================================
# 盤面 / 零件
# =====================================================================
func _cells_free(layer: int, cx: int, cy: int, w: int, h: int) -> bool:
	if cx < 0 or cy < 0 or cx + w > COLS or cy + h > ROWS:
		return false
	var g: Dictionary = occ[layer]
	for x in range(cx, cx + w):
		for y in range(cy, cy + h):
			if g.has(Vector2i(x, y)):
				return false
	return true


func _add_part(id: String, layer: int, cx: int, cy: int, is_base := false) -> int:
	var d := PartsDB.def(id)
	var w := int(d["w"])
	var h := int(d["h"])
	var p := {
		"id": id, "layer": layer, "cx": cx, "cy": cy, "w": w, "h": h,
		"mul": 1.0, "addcombo": 0, "base": is_base,
	}
	placed.append(p)
	var idx := placed.size() - 1
	var g: Dictionary = occ[layer]
	for x in range(cx, cx + w):
		for y in range(cy, cy + h):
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
		shape.size = Vector2(rect.size.x * 0.92, minf(rect.size.y * 0.55, 18.0))
		cs.shape = shape
		cs.rotation = -0.30
	else:
		var c := CircleShape2D.new()
		c.radius = float(d["r"])
		cs.shape = c
	cs.position = Vector2.ZERO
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
	if bool(p.get("base", false)):
		return
	var g: Dictionary = occ[int(p["layer"])]
	for x in range(int(p["cx"]), int(p["cx"]) + int(p["w"])):
		for y in range(int(p["cy"]), int(p["cy"]) + int(p["h"])):
			g.erase(Vector2i(x, y))
	if bodies.has(idx):
		var b = bodies[idx]
		if is_instance_valid(b):
			b.queue_free()
		bodies.erase(idx)
	p["layer"] = -1
	# 從手牌裡找出對應的未放置零件，還回去
	for h in hand:
		if not bool(h["placed"]) and String(h["id"]) == String(p["id"]):
			return
	for h in hand:
		if String(h["id"]) == String(p["id"]):
			h["placed"] = false
			break
	_recalc_auras()


func _part_rect(p: Dictionary) -> Rect2:
	return Rect2(FX0 + float(p["cx"]) * CELL, FY0 + float(p["cy"]) * CELL,
		float(p["w"]) * CELL, float(p["h"]) * CELL)


func _overlap(a: Dictionary, b: Dictionary) -> bool:
	return int(a["cx"]) < int(b["cx"]) + int(b["w"]) and int(b["cx"]) < int(a["cx"]) + int(a["w"]) \
		and int(a["cy"]) < int(b["cy"]) + int(b["h"]) and int(b["cy"]) < int(a["cy"]) + int(a["h"])


# 上層光環 → 重疊的下／中層零件加成；幸運光環 → 全局倍率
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
			if int(p["layer"]) == PartsDB.L_TOP:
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
# 彈珠
# =====================================================================
func _spawn_ball(x: float) -> void:
	var ball := RigidBody2D.new()
	ball.position = Vector2(x, LAUNCH_Y)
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
	ball.add_child(vis)
	add_child(ball)
	ball.set_meta("life", 0.0)
	ball.set_meta("hits", 0)
	ball.set_meta("bounces", 0)
	ball.set_meta("bscore", 0.0)
	ball.set_meta("bmul", 1.0)
	ball.set_meta("splits", 0)
	ball.set_meta("hit_t", {})
	ball.linear_velocity = Vector2(randf_range(-45.0, 45.0), randf_range(90.0, 150.0))
	ball.body_entered.connect(_on_hit.bind(ball))
	ball_nodes.append(ball)
	_add_fx(ball.position, Vector2.ZERO, 0.4, Color("#ffe19a"), 34.0, "ring")
	_add_shake(SHAKE_FIRE)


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
	ball.set_meta("hits", int(ball.get_meta("hits")) + 1)
	ball.set_meta("bounces", int(ball.get_meta("bounces")) + 1)
	total_hits += 1
	total_bounces += 1
	combo += int(d["combo"]) + int(p["addcombo"])
	combo_best = maxi(combo_best, combo)

	var col: Color = d["color"]
	_add_fx(ball.position, ball.linear_velocity * 0.2, 0.24, col, 11.0, "pop")
	if gain >= 25.0:
		_add_fx(ball.position, Vector2.ZERO, 0.42, Color("#ffe19a"), 26.0, "ring")
		_add_shake(SHAKE_HIT, true)
	else:
		_add_shake(SHAKE_HIT * 0.55, true)

	_try_effect(String(d["eff"]), float(d["p"]), ball, d, p)


func _hit_score(p: Dictionary, d: Dictionary) -> float:
	var cm := minf(COMBO_CAP, 1.0 + COMBO_STEP * float(combo))
	return roundf(float(d["pts"]) * float(p["mul"]) * cm * global_mul * SCORE_SCALE)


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
			message = "倍率 ×%.1f" % float(ball.get_meta("bmul"))
			message_t = 1.2
			_add_fx(ball.position, Vector2.ZERO, 0.45, Color("#ffd166"), 28.0, "ring")
	elif eff == "hole":
		if randf() < pr:
			var bonus: float = roundf(float(d["pts"]) * float(p["mul"]) * global_mul * SCORE_SCALE)
			_sink_ball(ball, bonus)
			message = "高倍洞 +%d" % int(bonus)
			message_t = 1.4
			_add_shake(SHAKE_BIG)
			_add_fx(ball.position, Vector2.ZERO, 0.6, Color("#ff6b9d"), 40.0, "ring")


func _spawn_split(src: RigidBody2D) -> void:
	if not is_instance_valid(src):
		return
	var nb := _clone_ball(src)
	if nb == null:
		return
	nb.position = src.position + Vector2(randf_range(-10, 10), -4)
	nb.linear_velocity = Vector2(randf_range(-160, 160), randf_range(-60, 40))
	message = "分裂！"
	message_t = 1.0
	_add_fx(src.position, Vector2.ZERO, 0.5, Color("#8ee6c8"), 30.0, "ring")
	_add_shake(SHAKE_BIG)


func _clone_ball(src: RigidBody2D) -> RigidBody2D:
	var ball := RigidBody2D.new()
	ball.position = src.position
	ball.mass = 0.8
	ball.linear_damp = 0.02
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
	vis.tint = Color("#8ee6c8")
	ball.add_child(vis)
	add_child(ball)
	ball.set_meta("life", float(src.get_meta("life")))
	ball.set_meta("hits", 0)
	ball.set_meta("bounces", 0)
	ball.set_meta("bscore", 0.0)
	ball.set_meta("bmul", float(src.get_meta("bmul")))
	ball.set_meta("splits", 2.0)
	ball.set_meta("hit_t", {})
	ball.body_entered.connect(_on_hit.bind(ball))
	ball_nodes.append(ball)
	return ball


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
	_add_fx(ball.position, Vector2.ZERO, 0.4, Color("#b0f0ff"), 26.0, "ring")


func _sink_ball(ball: RigidBody2D, bonus: float) -> void:
	var total := (float(ball.get_meta("bscore")) + bonus) * float(ball.get_meta("bmul"))
	_commit_ball(total, Vector2(ball.position.x, LAND_Y))
	ball.queue_free()
	ball_nodes.erase(ball)


func _commit_ball(total: float, at: Vector2) -> void:
	var v: float = roundf(total)
	score += v
	last_score = v
	combo = int(round(float(combo) * keep_ratio))
	keep_ratio = 0.0
	_add_fx(at, Vector2.ZERO, 0.55, Color("#ffe19a"), 40.0, "ring")
	if debug:
		print("BALL %d hits=%d combo=%d" % [int(v), int(combo), combo])
	message = "本球 +%d" % int(v)
	message_t = 1.6


func _land_ball(ball: RigidBody2D) -> void:
	var x := clampf(ball.position.x, FX0 + 1.0, FX1 - 1.0)
	var cell := clampi(int((x - FX0) / ((FX1 - FX0) / float(LAND_CELLS))), 0, LAND_CELLS - 1)
	var bounces := int(ball.get_meta("bounces"))
	var base := LAND_BASE * (1.0 + BOUNCE_BONUS * float(bounces)) * SCORE_SCALE
	var bonus := 0.0
	var mult := 1.0
	keep_ratio = 0.0
	# 下層零件：只要落點在它的橫向範圍內就算吃到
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
					Color(d["color"]), 26.0, "ring")
			"lmult":
				mult *= float(d["pts"])
			"keep":
				keep_ratio = 0.5
	var total := (float(ball.get_meta("bscore")) + base + bonus) * mult * float(ball.get_meta("bmul"))
	_commit_ball(total, Vector2(x, LAND_Y + 10.0))
	ball.queue_free()
	ball_nodes.erase(ball)


# =====================================================================
# 每幀
# =====================================================================
func _process(delta: float) -> void:
	message_t = maxf(0.0, message_t - delta)
	_update_shake(delta)
	_update_fx(delta)
	if state == "fire" or state == "resolve":
		_watch_balls(delta)
	if state == "ready":
		resolve_t -= delta
		if resolve_t <= 0.0:
			state = "fire"
			message = "按「發射」或點盤面，把 5 顆彈珠打完"
			message_t = 2.0
	if state == "roundwin":
		resolve_t -= delta
		if resolve_t <= 0.0:
			_next_round()
	if state == "fire" and balls_left <= 0 and ball_nodes.is_empty():
		resolve_t -= delta
		if resolve_t <= 0.0:
			_finish_round()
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
		elif life > BALL_LIFE or b.position.y > 1000.0 or b.position.x < 20.0 or b.position.x > 700.0:
			_land_ball(b)
		i -= 1


func _fire() -> void:
	if state != "fire" or balls_left <= 0:
		return
	balls_left -= 1
	var x := 360.0 + randf_range(-110.0, 110.0)
	_spawn_ball(x)
	message = "彈珠 %d／%d" % [BALLS_PER_ROUND - balls_left, BALLS_PER_ROUND]
	message_t = 1.0


func _finish_round() -> void:
	round_scores.append(score)
	if score >= target:
		_promote_one()
		run_bonus *= 1.08
		_end_of_round_discard()
		state = "roundwin"
		resolve_t = 2.0
		_add_shake(SHAKE_BIG)
	else:
		_end_of_round_discard()
		state = "over"


func _next_round() -> void:
	if round_no >= ROUNDS_TO_WIN:
		state = "clear"
		return
	round_no += 1
	target = round(TARGET_BASE * pow(TARGET_GROW, float(round_no - 1)))
	score = 0.0
	_begin_round()


# =====================================================================
# 輸入
# =====================================================================
func _unhandled_input(event: InputEvent) -> void:
	var f := _get_ui_font()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if _handle_press(event.position):
				return
		else:
			_handle_release(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		var pi := _part_at(event.position)
		if pi >= 0:
			_remove_part(pi)
			queue_redraw()
	elif event is InputEventMouseMotion:
		_drag_update(event.position)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_R:
		_start_run(school_id)


func _handle_press(pos: Vector2) -> bool:
	if state == "select":
		for i in PartsDB.SCHOOLS.size():
			if _school_rect(i).has_point(pos):
				_start_run(String(PartsDB.SCHOOLS[i]["id"]))
				return true
		return true
	if state == "over" or state == "roundwin" or state == "clear":
		return true
	if BTN_MAIN.has_point(pos):
		if state == "build":
			state = "ready"
			resolve_t = 0.55
			message = "準備發射！"
			message_t = 1.0
		elif state == "fire":
			_fire()
		return true
	if state == "build":
		var hi := _hand_at(pos)
		if hi >= 0:
			if not bool(hand[hi]["placed"]):
				drag_idx = hi
				_drag_update(pos)
			return true
		# 點已放置的零件 → 收回
		var pi := _part_at(pos)
		if pi >= 0:
			_remove_part(pi)
			return true
	if state == "fire" and pos.y > FY0 and pos.y < LAND_Y:
		_fire()
		return true
	return false


func _handle_release(pos: Vector2) -> void:
	if drag_idx >= 0:
		if drag_valid:
			var id := String(hand[drag_idx]["id"])
			var d := PartsDB.def(id)
			var layer := int(d["layer"])
			var idx := _add_part(id, layer, drag_cell.x, drag_cell.y, false)
			hand[drag_idx]["placed"] = true
			_recalc_auras()
			_add_fx(_part_rect(placed[idx]).get_center(), Vector2.ZERO, 0.45,
				Color(PartsDB.LAYER_COLOR[layer]), 30.0, "ring")
			_add_shake(1.2)
		drag_idx = -1
		drag_valid = false
		queue_redraw()


func _drag_update(pos: Vector2) -> void:
	if drag_idx < 0:
		return
	var d := PartsDB.def(String(hand[drag_idx]["id"]))
	var w := int(d["w"])
	var h := int(d["h"])
	var c := Vector2i(int(floor((pos.x - FX0) / CELL - float(w) * 0.5 + 0.5)),
		int(floor((pos.y - FY0) / CELL - float(h) * 0.5 + 0.5)))
	drag_cell = c
	drag_valid = _cells_free(int(d["layer"]), c.x, c.y, w, h)
	queue_redraw()


func _school_rect(i: int) -> Rect2:
	return Rect2(42 + i * 214, 300, 196, 400)


func _hand_at(pos: Vector2) -> int:
	for i in hand.size():
		if _hand_rect(i).has_point(pos):
			return i
	return -1


func _hand_rect(i: int) -> Rect2:
	return Rect2(HAND_X0 + i * (TILE + HAND_GAP), HAND_Y, TILE, TILE)


func _part_at(pos: Vector2) -> int:
	for i in range(placed.size() - 1, -1, -1):
		var p: Dictionary = placed[i]
		if int(p["layer"]) < 0:
			continue
		if _part_rect(p).has_point(pos):
			return i
	return -1


# =====================================================================
# 繪圖
# =====================================================================
func _draw() -> void:
	var font := _get_ui_font()
	draw_rect(Rect2(-24, -24, 768, 1328), Color("#0e131b"), true)
	draw_rect(Rect2(Vector2.ZERO, VIEW), Color("#0e131b"), true)
	draw_rect(Rect2(16, 30, 692, 1240), Color("#1b2330"), true)
	# 盤面
	draw_rect(Rect2(FX0, FY0, FX1 - FX0, FIELD_BOTTOM - FY0), Color("#101a28"), true)
	_draw_grid()
	_draw_bottom_layer(font)
	_draw_mid_layer(font)
	_draw_top_layer(font)
	_draw_landing(font)
	_draw_launcher(font)
	_draw_hud(font)
	if state == "select":
		_draw_select(font)
	else:
		_draw_hand(font)
		_draw_deck_ui(font)
		if state == "ready":
			_ctext(font, 940, "準備發射！", 22, Color("#ffe19a"))
		if state == "roundwin":
			_draw_roundwin(font)
		if state == "over":
			_draw_over(font)
		if state == "clear":
			_draw_clear(font)
	_draw_combo(font)
	if message != "" and message_t > 0.0:
		var mw := font.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_rect(Rect2(360.0 - mw * 0.5 - 10.0, 120, mw + 20.0, 22), Color(0, 0, 0, 0.55), true)
		draw_string(font, Vector2(360.0 - mw * 0.5, 136), message, HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
			Color("#ffe19a"))


func _draw_grid() -> void:
	for cx in range(COLS + 1):
		var x := FX0 + float(cx) * CELL
		draw_line(Vector2(x, FY0), Vector2(x, FIELD_BOTTOM), Color(1, 1, 1, 0.05), 1)
	for cy in range(ROWS + 1):
		var y := FY0 + float(cy) * CELL
		draw_line(Vector2(FX0, y), Vector2(FX1, y), Color(1, 1, 1, 0.05), 1)
	draw_rect(Rect2(FX0, FY0, FX1 - FX0, FIELD_BOTTOM - FY0), Color("#6d8299"), false, 3)


func _draw_bottom_layer(font: Font) -> void:
	for p in placed:
		if int(p["layer"]) != PartsDB.L_BOTTOM:
			continue
		var r := _part_rect(p)
		var d := PartsDB.def(String(p["id"]))
		var c: Color = d["color"]
		draw_rect(r.grow(-3), Color(c.r, c.g, c.b, 0.13), true)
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
				var bar := Rect2(r.position + Vector2(4, r.size.y * 0.5 - 7.0),
					Vector2(r.size.x - 8.0, 14.0))
				draw_set_transform(ctr, -0.30, Vector2.ONE)
				draw_rect(Rect2(-bar.size.x * 0.5, -7.0, bar.size.x, 14.0), c, true)
				draw_rect(Rect2(-bar.size.x * 0.5, -7.0, bar.size.x, 14.0), Color(1, 1, 1, 0.5), false, 2)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			_:
				var rad := float(d["r"])
				draw_circle(ctr, rad + (3.0 if boosted else 0.0), Color(c.r, c.g, c.b, 0.18))
				draw_circle(ctr, rad, c)
				draw_circle(ctr + Vector2(-rad * 0.32, -rad * 0.32), rad * 0.34, Color(1, 1, 1, 0.75))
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
		# 虛線框
		var rr := r.grow(-4)
		var step := 12.0
		var x := rr.position.x
		while x < rr.end.x:
			draw_line(Vector2(x, rr.position.y), Vector2(minf(x + 6.0, rr.end.x), rr.position.y), c, 2)
			draw_line(Vector2(x, rr.end.y), Vector2(minf(x + 6.0, rr.end.x), rr.end.y), c, 2)
			x += step
		var y := rr.position.y
		while y < rr.end.y:
			draw_line(Vector2(rr.position.x, y), Vector2(rr.position.x, minf(y + 6.0, rr.end.y)), c, 2)
			draw_line(Vector2(rr.end.x, y), Vector2(rr.end.x, minf(y + 6.0, rr.end.y)), c, 2)
			y += step
		_ctext_at(font, r.get_center().x, r.get_center().y + 6.0, String(d["tag"]), 18, c)


func _draw_landing(font: Font) -> void:
	draw_rect(Rect2(FX0, LAND_Y, FX1 - FX0, LAND_H), Color("#0b1420"), true)
	var w := (FX1 - FX0) / float(LAND_CELLS)
	for i in LAND_CELLS:
		var r := Rect2(FX0 + float(i) * w + 1.5, LAND_Y + 2.0, w - 3.0, LAND_H - 4.0)
		draw_rect(r, Color(1, 1, 1, 0.04), true)
		draw_rect(r, Color(0.45, 0.55, 0.7, 0.35), false, 1)
		_ctext_at(font, r.get_center().x, r.get_center().y + 2.0, "×1", 17, Color("#9fb6cc"))
	draw_line(Vector2(FX0, LAND_Y), Vector2(FX1, LAND_Y), Color("#6d8299"), 3)


func _draw_launcher(font: Font) -> void:
	draw_rect(Rect2(300, 80, 120, 18), Color("#243040"), true)
	draw_rect(Rect2(300, 80, 120, 18), Color("#6d8299"), false, 2)
	_ctext_at(font, 360, 94, "發射口", 11, Color("#9fb6cc"))
	draw_line(Vector2(360, 98), Vector2(360, 106), Color("#6d8299"), 2)
	draw_circle(Vector2(360, LAUNCH_Y), 11.0, Color("#2a3a4e"))
	draw_circle(Vector2(360, LAUNCH_Y), 11.0, Color("#6d8299"), false, 2)


func _draw_hud(font: Font) -> void:
	if state == "select":
		return
	draw_string(font, Vector2(30, 26), "PACHINKO BUILD-RUN  /  v3.0", HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
		Color("#dce7f2"))
	draw_string(font, Vector2(470, 26), "第 %d 輪　目標 %d" % [round_no, int(target)],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#8fa6bb"))
	var frac := clampf(score / maxf(1.0, target), 0.0, 1.0)
	draw_rect(Rect2(30, 34, 660, 8), Color(1, 1, 1, 0.08), true)
	draw_rect(Rect2(30, 34, 660 * frac, 8),
		Color("#8ee6c8") if frac >= 1.0 else Color("#ffd166"), true)
	draw_string(font, Vector2(30, 70), "分數 %d" % int(score), HORIZONTAL_ALIGNMENT_LEFT, -1, 26,
		Color("#ffffff"))
	draw_string(font, Vector2(196, 70), "/ %d" % int(target), HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
		Color("#7d93a8"))
	draw_string(font, Vector2(300, 70), "彈珠", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#8fa6bb"))
	for i in BALLS_PER_ROUND:
		var cx := 344.0 + float(i) * 22.0
		var on := i < balls_left
		draw_circle(Vector2(cx, 64), 8.0, Color("#e6eef7") if on else Color(1, 1, 1, 0.12))
		draw_circle(Vector2(cx, 64), 8.0, Color("#9fb6cc"), false, 1)
	var sid := String(PartsDB.school_def(school_id)["name"])
	draw_string(font, Vector2(560, 70), sid, HORIZONTAL_ALIGNMENT_RIGHT, 130, 13,
		Color(PartsDB.school_def(school_id)["color"]))


func _draw_hand(font: Font) -> void:
	draw_rect(Rect2(30, 1024, 660, 92), Color("#141c28"), true)
	draw_rect(Rect2(30, 1024, 660, 92), Color("#2b3a4c"), false, 2)
	for i in hand.size():
		var r := _hand_rect(i)
		var id := String(hand[i]["id"])
		var d := PartsDB.def(id)
		var layer := int(d["layer"])
		var c: Color = d["color"]
		var used := bool(hand[i]["placed"])
		draw_rect(r, Color(0.06, 0.08, 0.12, 0.95), true)
		draw_rect(r, Color(PartsDB.LAYER_COLOR[layer]) if not used else Color(1, 1, 1, 0.12), false, 2)
		if used:
			_ctext_at(font, r.get_center().x, r.get_center().y + 5.0, "已放", 13, Color(1, 1, 1, 0.25))
			continue
		# 小圖示
		var ctr := Vector2(r.get_center().x, r.position.y + 26.0)
		match String(d["shape"]):
			"zone":
				draw_rect(Rect2(ctr - Vector2(16, 10), Vector2(32, 20)), Color(c.r, c.g, c.b, 0.22), true)
				draw_rect(Rect2(ctr - Vector2(16, 10), Vector2(32, 20)), c, false, 2)
			"aura":
				draw_arc(ctr, 15.0, 0.0, TAU, 20, c, 2.0)
				draw_circle(ctr, 6.0, Color(c.r, c.g, c.b, 0.45))
			_:
				var rr: float = clampf(float(d["r"]), 6.0, 15.0)
				draw_circle(ctr, rr, c)
				draw_circle(ctr + Vector2(-rr * 0.3, -rr * 0.3), rr * 0.35, Color(1, 1, 1, 0.7))
		_ctext_at(font, r.get_center().x, r.position.y + 52.0, String(d["tag"]), 12, c.lightened(0.25))
		# 層別小字
		draw_string(font, Vector2(r.position.x + 4, r.position.y + 12),
			["下", "中", "上"][layer], HORIZONTAL_ALIGNMENT_LEFT, -1, 9,
			Color(PartsDB.LAYER_COLOR[layer], 0.85))
		if drag_idx == i:
			draw_rect(r.grow(2), Color("#ffe19a"), false, 2)
	# 拖曳中的零件（跟隨游標）
	if drag_idx >= 0 and drag_idx < hand.size():
		var id2 := String(hand[drag_idx]["id"])
		var d2 := PartsDB.def(id2)
		var w := int(d2["w"])
		var h := int(d2["h"])
		var rr2 := Rect2(FX0 + float(drag_cell.x) * CELL, FY0 + float(drag_cell.y) * CELL,
			float(w) * CELL, float(h) * CELL)
		var col := Color(0.35, 0.9, 0.65, 0.30) if drag_valid else Color(1.0, 0.35, 0.35, 0.30)
		draw_rect(rr2, col, true)
		draw_rect(rr2, Color(col.r, col.g, col.b, 0.95), false, 2)
		_ctext_at(font, rr2.get_center().x, rr2.get_center().y + 6.0, String(d2["tag"]), 20,
			Color(1, 1, 1, 0.9))


func _draw_deck_ui(font: Font) -> void:
	# 確定／發射
	var label := "確定發射"
	var col := Color("#2b3a4c")
	if state == "ready":
		label = "準備…"
	elif state == "fire":
		label = "發射（剩 %d）" % balls_left
		col = Color("#3d5a3f") if balls_left > 0 else Color("#2b3a4c")
	draw_rect(BTN_MAIN, col, true)
	draw_rect(BTN_MAIN, Color("#8ee6c8") if state == "build" else Color("#6d8299"), false, 2)
	_ctext_at(font, BTN_MAIN.get_center().x, BTN_MAIN.get_center().y + 6.0, label, 17,
		Color("#ffffff"))
	# 垃圾區 / 牌庫
	draw_rect(BTN_REROLL_DISCARD, Color("#1a2432"), true)
	draw_rect(BTN_REROLL_DISCARD, Color("#3b4d63"), false, 2)
	_ctext_at(font, BTN_REROLL_DISCARD.get_center().x, BTN_REROLL_DISCARD.get_center().y - 4.0,
		"牌庫 %d" % deck.size(), 14, Color("#9fb6cc"))
	_ctext_at(font, BTN_REROLL_DISCARD.get_center().x, BTN_REROLL_DISCARD.get_center().y + 16.0,
		"垃圾區 %d（用完自動洗回）" % discard.size(), 10, Color("#6d8299"))
	_ctext_at(font, 560, BTN_MAIN.position.y + 78.0,
		"下層只算分／中層會碰撞／上層是光環", 10, Color("#6d8299"))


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
			var fx := cx + sin(ph * 0.83) * float(sz) * 0.7
			var fy := cy + float(sz) * 0.3 - fmod(t * 58.0 + float(i) * 13.0, float(sz))
			draw_circle(Vector2(fx, fy), 3.0 + 5.0 * grow, Color(1.0, 0.5, 0.08, 0.55))
	var label := "連擊 %d" % combo
	var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	draw_string(font, Vector2(cx - tw * 0.5 + 2, cy + 2), label, HORIZONTAL_ALIGNMENT_LEFT, -1, sz,
		Color(0, 0, 0, 0.55))
	draw_string(font, Vector2(cx - tw * 0.5, cy), label, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)
	_ctext_at(font, cx, cy + float(sz) * 0.62, "×%.2f" % minf(COMBO_CAP, 1.0 + COMBO_STEP * float(combo)),
		maxi(10, int(float(sz) * 0.34)), Color(1.0, 0.86, 0.55, 0.9))


func _draw_select(font: Font) -> void:
	draw_rect(Rect2(0, 0, 720, 1280), Color("#0e131b"), true)
	draw_rect(Rect2(16, 30, 688, 1220), Color("#1b2330"), true)
	_ctext(font, 210, "PACHINKO  BUILD-RUN", 34, Color("#ffe19a"))
	_ctext(font, 256, "擺零件 → 打 5 顆彈珠 → 達標進下一輪", 15, Color("#9fb6cc"))
	_ctext(font, 286, "選一種零件流派（點卡片或按 1 2 3）", 13, Color("#7d93a8"))
	for i in PartsDB.SCHOOLS.size():
		var s: Dictionary = PartsDB.SCHOOLS[i]
		var r := _school_rect(i)
		var c: Color = s["color"]
		draw_rect(r, Color("#141c28"), true)
		draw_rect(r, c, false, 3)
		_ctext_at(font, r.get_center().x, r.position.y + 44.0, String(s["name"]), 26, c)
		draw_string(font, Vector2(r.position.x + 14, r.position.y + 76),
			"[%d]　%s" % [i + 1, String(s["tag"])], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#7d93a8"))
		_draw_wrapped(font, String(s["desc"]), Rect2(r.position.x + 14, r.position.y + 92,
			r.size.x - 28, 120), 12, Color("#c3d2e0"))
		# 牌組預覽
		var decki: Array = s["deck"]
		var y := r.position.y + 226.0
		var seen := {}
		var shown := 0
		for id in decki:
			var key := String(id)
			if seen.has(key):
				continue
			seen[key] = true
			var d := PartsDB.def(key)
			var row := y + float(shown) * 24.0
			draw_circle(Vector2(r.position.x + 26, row), 6.0, d["color"])
			draw_string(font, Vector2(r.position.x + 40, row + 5), String(d["name"]),
				HORIZONTAL_ALIGNMENT_LEFT, 90, 12, Color("#c3d2e0"))
			_ctext_at(font, r.end.x - 26, row + 5, ["下", "中", "上"][int(d["layer"])], 10,
				Color(PartsDB.LAYER_COLOR[int(d["layer"])]))
			shown += 1
			if shown >= 7:
				break
	_ctext(font, 760, "規則：每輪抽 8 個零件，放上盤面（同層互卡、跨層可疊）", 12, Color("#7d93a8"))
	_ctext(font, 790, "按確定後用 5 顆彈珠打，達到目標分數就進下一輪，沒達到就結束", 12, Color("#7d93a8"))
	_ctext(font, 820, "下層＝只算落點分　中層＝會碰撞　上層＝強化重疊的零件", 12, Color("#63798f"))
	_ctext(font, 850, "滑鼠拖曳放置　右鍵收回　R 重開", 12, Color("#63798f"))


func _draw_roundwin(font: Font) -> void:
	var box := Rect2(120, 420, 480, 240)
	draw_rect(box.grow(10), Color(0.02, 0.03, 0.06, 0.7), true)
	draw_rect(box, Color("#141c28"), true)
	draw_rect(box, Color("#8ee6c8"), false, 2)
	_ctext(font, box.position.y + 52, "達 標 ！", 30, Color("#ffe19a"))
	_ctext(font, box.position.y + 92, "分數 %d ／ 目標 %d" % [int(score), int(target)], 16,
		Color("#c3d2e0"))
	_ctext(font, box.position.y + 130, "下一輪目標 %d" % int(round(TARGET_BASE * pow(TARGET_GROW,
		float(round_no)))), 15, Color("#8ee6c8"))
	_ctext(font, box.position.y + 168, "零件重新抽 8 個，盤面重擺", 13, Color("#9fb6cc"))
	_ctext(font, box.position.y + 200, "最高連擊 %d" % combo_best, 12, Color("#ffd166"))


func _draw_over(font: Font) -> void:
	var box := Rect2(110, 400, 500, 280)
	draw_rect(box.grow(10), Color(0.02, 0.03, 0.06, 0.75), true)
	draw_rect(box, Color("#141c28"), true)
	draw_rect(box, Color("#ff6b9d"), false, 2)
	_ctext(font, box.position.y + 54, "挑 戰 結 束", 30, Color("#ff9fbf"))
	_ctext(font, box.position.y + 96, "第 %d 輪　分數 %d ／ 目標 %d" % [round_no, int(score), int(target)],
		15, Color("#c3d2e0"))
	_ctext(font, box.position.y + 136, "抵達第 %d 輪　最高連擊 %d" % [round_no, combo_best], 14,
		Color("#9fb6cc"))
	_ctext(font, box.position.y + 176, "各輪分數 %s" % str(round_scores.slice(0, 6)), 12,
		Color("#7d93a8"))
	_ctext(font, box.position.y + 216, "按 R 重新開始", 14, Color("#8ee6c8"))


func _draw_clear(font: Font) -> void:
	var box := Rect2(100, 380, 520, 320)
	draw_rect(box.grow(12), Color(0.03, 0.02, 0.05, 0.8), true)
	draw_rect(box, Color("#141c28"), true)
	draw_rect(box, Color("#ffd166"), false, 3)
	_ctext(font, box.position.y + 60, "全 台 制 霸", 34, Color("#ffe19a"))
	_ctext(font, box.position.y + 104, "十輪全破　最高連擊 %d" % combo_best, 16, Color("#c3d2e0"))
	_ctext(font, box.position.y + 144, "最後一輪 %d 分" % int(score), 15, Color("#8ee6c8"))
	_ctext(font, box.position.y + 186, "各輪 %s" % str(round_scores.slice(0, 6)), 12, Color("#9fb6cc"))
	_ctext(font, box.position.y + 226, "機台強化 ×%.2f" % run_bonus, 14, Color("#ffd166"))
	_ctext(font, box.position.y + 272, "按 R 再開一台", 14, Color("#8ee6c8"))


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
# 特效 / 震動
# =====================================================================
func _add_fx(pos: Vector2, vel: Vector2, life: float, color: Color, size: float, kind: String) -> void:
	if fx.size() >= FX_MAX:
		fx.remove_at(0)
	fx.append({"p": pos, "v": vel, "t": 0.0, "life": life, "c": color, "s": size, "k": kind})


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


# =====================================================================
# 給 tests/sim3 用
# =====================================================================
func auto_build(limit := 99) -> void:
	# 把手上零件用貪心法擺上去（模擬一般玩家）
	var done := 0
	for i in hand.size():
		if done >= limit:
			break
		if bool(hand[i]["placed"]):
			continue
		var id := String(hand[i]["id"])
		var d := PartsDB.def(id)
		var layer := int(d["layer"])
		var w := int(d["w"])
		var h := int(d["h"])
		var best := Vector2i(-1, -1)
		var best_score := -1.0
		for cy in range(2, ROWS - h):
			for cx in range(0, COLS - w + 1):
				if not _cells_free(layer, cx, cy, w, h):
					continue
				# 中層盡量集中在中段；上層往中層密集處；下層靠底部
				var sc := 0.0
				match layer:
					PartsDB.L_MID:
						sc = -absf(float(cy) - 11.0)
					PartsDB.L_BOTTOM:
						sc = float(cy)
					PartsDB.L_TOP:
						sc = -absf(float(cy) - 9.0)
				if sc > best_score:
					best_score = sc
					best = Vector2i(cx, cy)
		if best.x >= 0:
			_add_part(id, layer, best.x, best.y, false)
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
					draw_circle(q["p"], float(q["s"]) * 0.3 * (0.35 + 0.65 * k),
						Color(1, 1, 1, 0.8 * k))


class BallVisual extends Node2D:
	var radius := 10.0
	var tint := Color("#eef4fb")

	func _draw() -> void:
		draw_circle(Vector2.ZERO, radius, tint)
		draw_circle(Vector2(-radius * 0.32, -radius * 0.34), radius * 0.34, Color(1, 1, 1, 0.85))
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 22, Color(1, 1, 1, 0.35), 1.0)