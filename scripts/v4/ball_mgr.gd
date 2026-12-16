extends Node2D

# =====================================================================
# BallManager：彈珠生命週期、碰撞事件、上層場效果、停止判定、落地結算
#
# 一顆「發射的球」可以分裂成多顆分身，但全部算在同一顆球的分數裡，
# 所以傷害/分數累積在 ball 的 meta（hits / raw / used）上，
# 倍率與連擊則放在 ScoreManager（同一投共用）。
# =====================================================================

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")
const SC = preload("res://scripts/v4/score_mgr.gd")

const MAX_BALLS := 6
const MAX_R := 17.0
const LIFE := 10.0
const HITS_CAP := 70
const IDLE_LIMIT := 0.6
const IDLE_SPEED := 14.0
const MAX_NUDGE := 4
const HIT_COOLDOWN_MS := 110

var host: Node2D = null
var board = null
var score = null
var balls: Array = []
var flame_tick := 0


func setup(host_node: Node2D, board_node, score_mgr) -> void:
	host = host_node
	board = board_node
	score = score_mgr


# =====================================================================
# 生成 / 清除
# =====================================================================
func spawn(pos: Vector2, vel: Vector2, tint: Color = Color("#f2f7ff"),
		splits: int = 0, used: Dictionary = {}) -> RigidBody2D:
	if balls.size() >= MAX_BALLS:
		return null
	var ball := RigidBody2D.new()
	ball.position = pos
	ball.mass = 0.8
	ball.linear_damp = 0.02
	ball.angular_damp = 0.06
	ball.gravity_scale = G.BALL_GRAVITY
	ball.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	ball.collision_layer = 1
	ball.collision_mask = 2
	ball.contact_monitor = true
	ball.max_contacts_reported = 6
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = G.BALL_R
	cs.shape = c
	ball.add_child(cs)
	var vis := BallVisual.new()
	vis.radius = G.BALL_R
	vis.tint = tint
	ball.add_child(vis)
	ball.set_meta("hits", 0)
	ball.set_meta("raw", 0.0)
	ball.set_meta("splits", splits)
	ball.set_meta("used", used)
	ball.set_meta("field_used", {})
	ball.set_meta("life", 0.0)
	ball.set_meta("idle", 0.0)
	ball.set_meta("nudge", 0)
	ball.set_meta("last_hit", {})
	ball.set_meta("trail", [])
	ball.set_meta("path", [])
	ball.set_meta("settled", false)
	ball.linear_velocity = vel
	# 固定發射：首球不給隨機自旋，確保每次發射軌跡一致（可重現）
	ball.angular_velocity = 0.0 if splits == 0 else randf_range(-3.5, 3.5)
	ball.body_entered.connect(_on_body.bind(ball))
	add_child(ball)
	balls.append(ball)
	return ball


func clear_all() -> void:
	for b in balls:
		if is_instance_valid(b):
			b.queue_free()
	balls.clear()
	queue_redraw()


func alive_count() -> int:
	var n := 0
	for b in balls:
		if is_instance_valid(b):
			n += 1
	return n


# =====================================================================
# 每物理幀：磁力、場效果、卡球救援、落地判定
# =====================================================================
# 軌道導引：球沿著預先算好的折線以固定速度前進，走完才解除凍結交給物理
func _advance_guide(b, delta: float) -> void:
	var pth: Array = b.get_meta("gpath")
	var gi := int(b.get_meta("gi"))
	var move := float(b.get_meta("gspeed")) * delta
	while move > 0.0 and gi < pth.size() - 1:
		var target: Vector2 = pth[gi + 1]
		var d: float = b.position.distance_to(target)
		if d <= move:
			b.position = target
			move -= d
			gi += 1
		else:
			b.position += (target - b.position).normalized() * move
			move = 0.0
	b.set_meta("gi", gi)
	if gi >= pth.size() - 1:
		b.set_meta("gpath", [])
		b.freeze = false
		b.linear_velocity = b.get_meta("gvel")


func _physics_process(delta: float) -> void:
	var fields: Array = board.fields()
	var i := balls.size() - 1
	while i >= 0:
		var b = balls[i]
		if not is_instance_valid(b):
			balls.remove_at(i)
			i -= 1
			continue
		if b.has_meta("gpath") and (b.get_meta("gpath") as Array).size() > 0:
			b.set_meta("life", float(b.get_meta("life")) + delta)
			_advance_guide(b, delta)
			queue_redraw()
			i -= 1
			continue
		_apply_fields(b, fields)
		_track_path(b)
		var t := float(b.get_meta("life")) + delta
		b.set_meta("life", t)
		if b.position.y >= G.LAND_Y - G.BALL_R and b.position.x < G.FX1 + 4.0:
			_settle(b, "洞口")
		elif b.position.y > G.LAUNCH_Y + 6.0 and absf(b.position.x - G.RAIL_CH_X) < 32.0 \
				and b.linear_velocity.y > 40.0:
			# 力道不足：球沒過弧頂，滾回拉把 → 不算一顆球，讓玩家重拉
			_return_to_plunger(b)
			balls.remove_at(i)
			i -= 1
			continue
		elif t > LIFE or b.position.x < G.FX0 - 40.0 or b.position.x > G.FX1 + 60.0 \
				or b.position.y > G.VIEW_H + 40.0:
			_settle(b, "出界")
		elif b.linear_velocity.length() < IDLE_SPEED:
			var idle := float(b.get_meta("idle")) + delta
			b.set_meta("idle", idle)
			if idle > IDLE_LIMIT:
				b.set_meta("idle", 0.0)
				var n := int(b.get_meta("nudge")) + 1
				b.set_meta("nudge", n)
				if n > MAX_NUDGE:
					_settle(b, "停止")
				else:
					b.linear_velocity += Vector2(randf_range(-210, 210), -230.0)
					if host.has_method("on_ball_nudge"):
						host.on_ball_nudge(b)
		else:
			b.set_meta("idle", 0.0)
		i -= 1
	queue_redraw()


# 回彈到拉把：直接移除（不結算、不算這顆球）
func _return_to_plunger(ball: RigidBody2D) -> void:
	if host.has_method("on_ball_returned"):
		host.on_ball_returned()
	ball.queue_free()


# 記錄完整球路（每移動 10px 取一點，最多 220 點），供練習/測試 AI 與之後的路徑提示用
func _track_path(b: RigidBody2D) -> void:
	var path: Array = b.get_meta("path")
	if path.size() > 0:
		var lp: Vector2 = path[path.size() - 1]
		if b.position.distance_to(lp) < 10.0:
			return
	path.append(b.position)
	if path.size() > 220:
		path.remove_at(0)
	b.set_meta("path", path)


func _apply_fields(b: RigidBody2D, fields: Array) -> void:
	for f in fields:
		var d: Dictionary = DB.def(String(f["id"]))
		var ctr: Vector2 = board.center_of(f)
		var rad := float(d["r"])
		var dist := b.position.distance_to(ctr)
		var eff := String(d["eff"])
		if eff == "magnet":
			if dist < rad and dist > 8.0:
				var pull := float(d["p"]) * (1.0 - dist / rad)
				b.apply_central_force((ctr - b.position).normalized() * pull)
			continue
		# 非磁力的場（加速／減速／聚光燈）用佔用格判定，所以桿狀場也能用
		var rect: Rect2 = board.rect_of(f).grow(2.0)
		if not rect.has_point(b.position):
			continue
		var used: Dictionary = b.get_meta("field_used")
		var fi := int(f["idx"])
		if used.has(fi):
			continue
		used[fi] = true
		b.set_meta("field_used", used)
		if eff == "accel":
			b.linear_velocity = b.linear_velocity * 1.10 + Vector2(0.0, 260.0)
			score.add_combo(2)
		elif eff == "decel":
			b.linear_velocity *= 0.62
		elif eff == "boost":
			score.ball_mult = minf(SC.BALL_MULT_CAP, score.ball_mult * float(d.get("mult_step", 1.10)))
			score.add_combo(1)
			if host.has_method("on_ball_mult"):
				host.on_ball_mult(b, score.ball_mult)
		if host.has_method("on_field_trigger"):
			host.on_field_trigger(b, ctr, d)


# =====================================================================
# 碰撞
# =====================================================================
func _on_body(other: Node, ball: RigidBody2D) -> void:
	if not is_instance_valid(ball) or bool(ball.get_meta("settled")):
		return
	if not other.has_meta("pi"):
		return
	var idx := int(other.get_meta("pi"))
	if idx < 0 or idx >= board.parts.size():
		return
	var p: Dictionary = board.parts[idx]
	if not board.alive(p) or int(p["layer"]) != DB.L_MID:
		return
	var now := Time.get_ticks_msec()
	var last: Dictionary = ball.get_meta("last_hit")
	if last.has(idx) and now - int(last[idx]) < HIT_COOLDOWN_MS:
		return
	last[idx] = now
	ball.set_meta("last_hit", last)

	if int(ball.get_meta("hits")) >= HITS_CAP:
		return  # 防爆：同一顆球最多計算 70 次碰撞
	if score.hits_capped():
		return  # 防爆：本投（含分裂球）碰撞次數上限

	var d: Dictionary = DB.def(String(p["id"]))
	var gain: float = score.hit(p, d)
	ball.set_meta("raw", float(ball.get_meta("raw")) + gain)
	ball.set_meta("hits", int(ball.get_meta("hits")) + 1)
	if host.has_method("on_ball_hit"):
		host.on_ball_hit(ball, p, d, gain)

	var used: Dictionary = ball.get_meta("used")
	if used.has(idx):
		return
	used[idx] = true
	ball.set_meta("used", used)
	if String(d["eff"]) == "mult":
		score.ball_mult = minf(SC.BALL_MULT_CAP, score.ball_mult * float(d.get("mult_step", 1.4)))
		if host.has_method("on_ball_mult"):
			host.on_ball_mult(ball, score.ball_mult)
	elif String(d["eff"]) == "split":
		if randf() < float(d["p"]) and int(ball.get_meta("splits")) < 2:
			# 物理回呼中不能直接新增節點，延後到下一幀
			call_deferred("_split_late", ball)
	elif String(d["eff"]) == "kick" or String(d["eff"]) == "swing" or String(d["eff"]) == "wheel":
		# 主動彈射／機械裝置：沿撞擊方向再給一股衝量，把球彈離原位
		var dir: Vector2 = (ball.position - board.center_of(p))
		if dir.length() < 4.0:
			dir = Vector2(0.0, -1.0)
		dir = dir.normalized()
		if String(d["eff"]) == "swing":
			var tan := Vector2(-dir.y, dir.x)
			ball.linear_velocity += tan * 260.0 + dir * 120.0
		elif String(d["eff"]) == "wheel":
			var tan2 := Vector2(-dir.y, dir.x)
			var sgn := 1.0 if int(p.get("spin", 1)) >= 0 else -1.0
			ball.linear_velocity += tan2 * 220.0 * sgn + dir * 90.0
		else:
			ball.linear_velocity += dir * float(d.get("kick", 400.0))
	elif String(d["eff"]) == "portal":
		call_deferred("_portal_late", ball, idx)
	elif String(d["eff"]) == "rotor":
		var tangent := Vector2(-ball.linear_velocity.y, ball.linear_velocity.x).normalized()
		var spin := 1.0 if int(p.get("spin", 1.0)) >= 0 else -1.0
		ball.linear_velocity += tangent * 210.0 * spin


# 傳送門：傳到另一顆傳送門；沒有配對就隨機換一個盤面位置
func _portal_late(src: RigidBody2D, from_idx: int) -> void:
	if not is_instance_valid(src) or bool(src.get_meta("settled")):
		return
	if Time.get_ticks_msec() - int(src.get_meta("portal_lock", -9999)) < 260:
		return
	var dest: Dictionary = {}
	for p in board.parts:
		if int(p["idx"]) == from_idx or not board.alive(p):
			continue
		if String(DB.def(String(p["id"]))["eff"]) == "portal":
			dest = p
			break
	var target: Vector2
	if dest.is_empty():
		target = Vector2(randf_range(G.FX0 + 80.0, G.FX1 - 80.0), randf_range(G.FY0 + 120.0, G.FY0 + 320.0))
	else:
		target = board.center_of(dest)
	src.set_meta("portal_lock", Time.get_ticks_msec())
	var spd: float = maxf(src.linear_velocity.length(), 700.0)
	var ang := randf_range(deg_to_rad(60.0), deg_to_rad(120.0))
	src.position = target - Vector2(0.0, 46.0)
	src.linear_velocity = Vector2(cos(ang), sin(ang)) * spd
	var used: Dictionary = src.get_meta("used")
	used[from_idx] = true
	src.set_meta("used", used)
	if host.has_method("on_portal"):
		host.on_portal(src.position, target)


func _split_late(src: RigidBody2D) -> void:
	if not is_instance_valid(src) or bool(src.get_meta("settled")):
		return
	_split(src)


func _split(src: RigidBody2D) -> void:
	var used2: Dictionary = (src.get_meta("used") as Dictionary).duplicate()
	var child := spawn(src.position + Vector2(randf_range(-12, 12), -2),
		src.linear_velocity * 0.72 + Vector2(randf_range(-160, 160), randf_range(-40, 90)),
		Color("#8ee6c8"), int(src.get_meta("splits")) + 1, used2)
	if child == null:
		return
	if host.has_method("on_ball_split"):
		host.on_ball_split(src, child)


# 複製洞：進洞後再掉一顆分身球
func _copy_from_pocket(pos: Vector2, splits: int, used: Dictionary) -> void:
	var child := spawn(Vector2(pos.x, G.FY0 + 40.0),
		Vector2(randf_range(-220.0, 220.0), 600.0), Color("#8ee6c8"), splits, used)
	if child == null:
		return
	if host.has_method("on_ball_split"):
		host.on_ball_split(child, child)


# =====================================================================
# 結算
# =====================================================================
func _settle(ball: RigidBody2D, _reason: String) -> void:
	if not is_instance_valid(ball) or bool(ball.get_meta("settled")):
		return
	ball.set_meta("settled", true)
	var x := clampf(ball.position.x, G.FX0 + 1.0, G.FX1 - 1.0)
	var hits := int(ball.get_meta("hits"))
	var raw := float(ball.get_meta("raw"))
	var base := 70.0 * (1.0 + 0.06 * float(hits))
	var pocket: Dictionary = board.pocket_at(x)
	var extra := 0.0
	var pmul := 1.0
	if not pocket.is_empty():
		var pd: Dictionary = DB.def(String(pocket["id"]))
		extra = float(pd["pts"])
		pmul = float(pd.get("pocket_mult", 1.0))
	var total: float = (raw + base + extra) * score.ball_mult * pmul * score.machine_mult
	# 分裂出來的分身只算 55%，避免分裂流滾出離譜分數
	total *= pow(0.45, float(int(ball.get_meta("splits"))))
	var peff := ""
	if not pocket.is_empty():
		peff = String(DB.def(String(pocket["id"]))["eff"])
	if peff == "pocket_chain":
		score.add_combo(6)
	if peff == "pocket_copy" and int(ball.get_meta("splits")) < 2 and balls.size() < MAX_BALLS:
		call_deferred("_copy_from_pocket", board.center_of(pocket), int(ball.get_meta("splits")) + 1,
			(ball.get_meta("used") as Dictionary).duplicate())
	if host != null and host.get("debug") == true:
		print("LAND x=%.0f hits=%d raw=%.0f total=%.0f pocket=%s" %
			[x, hits, raw, total, String(pocket.get("id", "none"))])
	score.shot_total += total
	balls.erase(ball)
	if host.has_method("on_ball_path"):
		host.on_ball_path(ball.get_meta("path"))
	if host.has_method("on_ball_landed"):
		host.on_ball_landed(ball.position, total, pocket, pmul)
	ball.queue_free()


# =====================================================================
# 繪圖：拖尾（連擊越高，拖尾越長越亮，還會著火）
# =====================================================================
func combo_tier() -> int:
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


func trail_color(tier: int) -> Color:
	match tier:
		4:
			return Color("#fff3b0")
		3:
			return Color("#ff3b30")
		2:
			return Color("#ff8a1f")
		1:
			return Color("#ffd166")
	return Color("#7fd4ff")


func _draw() -> void:
	var tier := combo_tier()
	var col := trail_color(tier)
	var now := Time.get_ticks_msec() / 1000.0
	for b in balls:
		if not is_instance_valid(b):
			continue
		var trail: Array = b.get_meta("trail")
		var n := trail.size()
		if n < 2:
			continue
		# 外層：寬而淡的拖尾光暈（連擊越高越粗）
		for k in range(1, n):
			var f := float(k) / float(n)
			var wdt := G.BALL_R * (0.5 + 0.6 * f) * (1.0 + 0.45 * float(tier))
			var a := (0.05 + 0.11 * f) * (1.0 + 0.30 * float(tier))
			draw_line(trail[k - 1], trail[k], Color(col.r, col.g, col.b, a), wdt)
		# 內層：細亮線
		for k in range(1, n):
			var f2 := float(k) / float(n)
			draw_line(trail[k - 1], trail[k], Color(1, 1, 1, 0.08 + 0.16 * f2), 1.8 + 2.0 * f2)
		# 著火：球身外一圈脈動光
		if tier >= 1:
			var pulse := 0.5 + 0.5 * sin(now * (5.0 + 2.6 * float(tier)))
			draw_circle(b.position, G.BALL_R * (1.3 + 0.4 * pulse) * (1.0 + 0.3 * float(tier)),
				Color(col.r, col.g, col.b, 0.10 + 0.12 * pulse))
			draw_arc(b.position, G.BALL_R * (1.15 + 0.2 * pulse), 0.0, TAU, 20,
				Color(col.r, col.g, col.b, 0.45 + 0.3 * pulse), 2.0)


func _process(_delta: float) -> void:
	var tier := combo_tier()
	var max_len := 10 + tier * 9
	flame_tick += 1
	var spawn := tier >= 1 and flame_tick % maxi(1, 4 - mini(tier, 3)) == 0
	for b in balls:
		if not is_instance_valid(b):
			continue
		var trail: Array = b.get_meta("trail")
		trail.append(b.position)
		while trail.size() > max_len:
			trail.remove_at(0)
		b.set_meta("trail", trail)
		if spawn and host != null and host.has_method("on_combo_flame"):
			host.on_combo_flame(b.position, tier)
			# 拖尾後段也冒火，讓整條尾跡燒起來
			if trail.size() > 6:
				host.on_combo_flame(Vector2(trail[trail.size() - 5]), tier)
			if trail.size() > 14 and tier >= 2:
				host.on_combo_flame(Vector2(trail[trail.size() - 13]), tier)
	queue_redraw()


class BallVisual extends Node2D:
	var radius := 10.0
	var tint := Color("#f2f7ff")

	func _draw() -> void:
		draw_circle(Vector2.ZERO, radius + 2.0, Color(tint.r, tint.g, tint.b, 0.12))
		draw_circle(Vector2.ZERO, radius, tint)
		draw_circle(Vector2(-radius * 0.3, -radius * 0.34), radius * 0.34, Color(1, 1, 1, 0.9))
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 24, Color(1, 1, 1, 0.35), 1.5)
