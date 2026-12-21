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
const BDB = preload("res://scripts/v4/ball_db.gd")

const MAX_BALLS := 6
const MAX_R := 17.0
# 卡球處理（v4.37）：推 2 次還不動 → 倒數 5 秒 → 0 分結算消失
# 只要還在彈（速度 > IDLE_SPEED）就沒有時間上限
const HITS_CAP := 70
const IDLE_LIMIT := 0.6
const IDLE_SPEED := 14.0
const MAX_NUDGE := 2
const STOP_WAIT := 5.0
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
		splits: int = 0, used: Dictionary = {}, btype: String = "basic") -> RigidBody2D:
	if balls.size() >= MAX_BALLS:
		return null
	var bdef: Dictionary = BDB.def(btype)
	var br: float = float(bdef.get("r", G.BALL_R))
	var ball := RigidBody2D.new()
	ball.position = pos
	ball.mass = float(bdef.get("mass", 0.8))
	ball.linear_damp = 0.02
	ball.angular_damp = 0.06
	ball.gravity_scale = G.BALL_GRAVITY
	ball.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	ball.collision_layer = 1
	ball.collision_mask = 2
	ball.contact_monitor = true
	ball.max_contacts_reported = 6
	# 自訂物理彈性：大肥珠很悶、彈簧珠超彈
	if bdef.has("mat_bounce"):
		var pm := PhysicsMaterial.new()
		pm.bounce = clampf(float(bdef["mat_bounce"]), 0.0, 1.05)
		pm.friction = 0.12
		ball.physics_material_override = pm
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = br
	cs.shape = c
	ball.add_child(cs)
	var vis := BallVisual.new()
	vis.radius = br
	vis.tint = tint
	vis.btype = btype
	ball.add_child(vis)
	ball.set_meta("br", br)
	ball.set_meta("btype", btype)
	ball.set_meta("oil_last", Vector2(-999, -999))
	ball.set_meta("web_used", false)
	ball.set_meta("fuse_t", 0.0)
	ball.set_meta("fuse_on", true)
	ball.set_meta("hits", 0)
	ball.set_meta("raw", 0.0)
	ball.set_meta("splits", splits)
	ball.set_meta("used", used)
	ball.set_meta("field_used", {})
	ball.set_meta("life", 0.0)
	ball.set_meta("idle", 0.0)
	ball.set_meta("stuck", 0.0)
	ball.set_meta("stuck_msg", false)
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
		_apply_oil(b)
		_apply_ember(b)
		_type_step(b, delta)
		_track_path(b)
		_drop_oil(b)
		_drop_ember(b)
		var br := float(b.get_meta("br"))
		var t := float(b.get_meta("life")) + delta
		b.set_meta("life", t)
		if b.position.y >= G.LAND_Y - br and b.position.x < G.FX1 + 4.0:
			_settle(b, "洞口")
		elif b.position.y > G.LAUNCH_Y + 6.0 and absf(b.position.x - G.RAIL_CH_X) < 32.0 \
				and b.linear_velocity.y > 40.0:
			# 力道不足：球沒過弧頂，滾回拉把 → 不算一顆球，讓玩家重拉
			_return_to_plunger(b)
			balls.remove_at(i)
			i -= 1
			continue
		elif b.position.x < G.FX0 - 40.0 or b.position.x > G.FX1 + 60.0 \
				or b.position.y > G.VIEW_H + 40.0:
			_settle(b, "出界")
		elif b.linear_velocity.length() < IDLE_SPEED:
			var idle := float(b.get_meta("idle")) + delta
			b.set_meta("idle", idle)
			if int(b.get_meta("nudge")) >= MAX_NUDGE:
				# 推滿兩次還是不動：累積 5 秒就 0 分結算，不再推
				var st := float(b.get_meta("stuck")) + delta
				b.set_meta("stuck", st)
				if not bool(b.get_meta("stuck_msg")):
					b.set_meta("stuck_msg", true)
					if host.has_method("on_ball_stuck"):
						host.on_ball_stuck(b, STOP_WAIT)
				if st >= STOP_WAIT:
					_settle(b, "卡住", true)
				else:
					b.set_meta("idle", 0.0)
			elif idle > IDLE_LIMIT:
				b.set_meta("idle", 0.0)
				var n := int(b.get_meta("nudge")) + 1
				b.set_meta("nudge", n)
				b.linear_velocity += Vector2(randf_range(-210, 210), -230.0)
				if host.has_method("on_ball_nudge"):
					host.on_ball_nudge(b)
		else:
			b.set_meta("idle", 0.0)
			b.set_meta("stuck", 0.0)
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
# 油膩珠：邊飛邊滴油，後面的球壓到油痕 → 變滑（+8% 速度）＋低機率亂彈
# 油痕踩過一次就消失（呼應便條「碰到後就消失」）
# =====================================================================
func _drop_oil(b: RigidBody2D) -> void:
	if String(b.get_meta("btype")) != BDB.OIL:
		return
	if b.has_meta("gpath") and (b.get_meta("gpath") as Array).size() > 0:
		return
	var last: Vector2 = b.get_meta("oil_last")
	if b.position.distance_to(last) < 46.0:
		return
	b.set_meta("oil_last", b.position)
	if host.has_method("add_oil"):
		host.add_oil(b.position)


func _apply_oil(b: RigidBody2D) -> void:
	# 油膩珠自己不會被自己的油影響（油是留給後面的球用的）
	if String(b.get_meta("btype")) == BDB.OIL:
		return
	var raw = host.get("oil_marks")
	if not (raw is Array):
		return
	var marks: Array = raw
	if marks.size() == 0:
		return
	var br := float(b.get_meta("br"))
	for m in marks:
		if bool(m.get("used", false)):
			continue
		if b.position.distance_to(m["p"]) > br + 16.0:
			continue
		m["used"] = true
		b.linear_velocity = b.linear_velocity * 1.08
		if randf() < 0.22:
			# 低機率亂彈：速度方向偏 ±(18~52) 度
			var a := randf_range(18.0, 52.0) * (1.0 if randf() < 0.5 else -1.0)
			b.linear_velocity = b.linear_velocity.rotated(deg_to_rad(a))
		if host.has_method("on_oil_hit"):
			host.on_oil_hit(b, m["p"])
		return


# 火焰珠：沿路留火痕，別的球壓到 +2 連擊＋加速；火痕踩過就消失
func _drop_ember(b: RigidBody2D) -> void:
	if String(b.get_meta("btype")) != BDB.EMBER:
		return
	var last: Vector2 = b.get_meta("oil_last")
	if b.position.distance_to(last) < 42.0:
		return
	b.set_meta("oil_last", b.position)
	if host.has_method("add_ember"):
		host.add_ember(b.position)


func _apply_ember(b: RigidBody2D) -> void:
	if String(b.get_meta("btype")) == BDB.EMBER:
		return
	var raw = host.get("ember_marks")
	if not (raw is Array):
		return
	var marks: Array = raw
	if marks.size() == 0:
		return
	var br := float(b.get_meta("br"))
	for m in marks:
		if bool(m.get("used", false)):
			continue
		if b.position.distance_to(m["p"]) > br + 16.0:
			continue
		m["used"] = true
		b.linear_velocity *= 1.12
		score.add_combo(2)
		if host.has_method("on_ember_hit"):
			host.on_ember_hit(b, m["p"])
		return


# 逐球種的每幀行為（目前只有炸藥珠的引信）
func _type_step(b: RigidBody2D, delta: float) -> void:
	if String(b.get_meta("btype")) != BDB.FUSE:
		return
	if not bool(b.get_meta("fuse_on")):
		return
	var ft := float(b.get_meta("fuse_t")) + delta
	b.set_meta("fuse_t", ft)
	if ft < 1.6:
		return
	b.set_meta("fuse_on", false)
	b.linear_velocity = Vector2(randf_range(-360.0, 360.0), randf_range(-900.0, -560.0))
	score.add_combo(2)
	if host.has_method("on_fuse_burst"):
		host.on_fuse_burst(b.position)



# =====================================================================
# 碰撞
# =====================================================================
func _on_body(other: Node, ball: RigidBody2D) -> void:
	if not is_instance_valid(ball) or bool(ball.get_meta("settled")):
		return
	# 路障：一般球削 1 點耐久、刀珠削 3 點，爆掉就消失
	if other.has_meta("oi"):
		var oi := int(other.get_meta("oi"))
		var olast: Dictionary = ball.get_meta("last_hit")
		var onow := Time.get_ticks_msec()
		var okey := 10000 + oi
		if olast.has(okey) and onow - int(olast[okey]) < 160:
			return
		olast[okey] = onow
		ball.set_meta("last_hit", olast)
		var chip := 3 if String(ball.get_meta("btype")) == BDB.BLADE else 1
		var hp: int = board.damage_obstacle(oi, chip)
		var ctr: Vector2 = board.center_of_ob(oi)
		if host.has_method("on_obstacle_hit"):
			host.on_obstacle_hit(ball, ctr, hp, hp <= 0)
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
	var bt := String(ball.get_meta("btype"))
	var gain: float = score.hit(p, d) * BDB.gain_mul(bt)
	ball.set_meta("raw", float(ball.get_meta("raw")) + gain)
	ball.set_meta("hits", int(ball.get_meta("hits")) + 1)
	if host.has_method("on_ball_hit"):
		host.on_ball_hit(ball, p, d, gain)
	# 起始圓釘是可破壞的：一般球削 1 點、刀珠削 2 點，耐久歸零就碎掉
	if bool(p.get("seed", false)) and p.has("hp"):
		var chip2 := 2 if bt == BDB.BLADE else 1
		var pctr: Vector2 = board.center_of(p)
		var php: int = board.damage_peg(idx, chip2)
		if host.has_method("on_peg_hit"):
			host.on_peg_hit(ball, pctr, php, php <= 0)

	# 球種的每碰撞行為（不只觸發一次，每次撞擊都算）
	if bt == BDB.HIVE:
		if randf() < float(BDB.def(bt).get("split_p", 0.45)) and int(ball.get_meta("splits")) < 2:
			call_deferred("_split_late", ball)
	elif bt == BDB.RUBBER:
		var nd: Vector2 = ball.position - board.center_of(p)
		if nd.length() < 4.0:
			nd = Vector2(0.0, -1.0)
		ball.linear_velocity += nd.normalized() * 195.0
	elif bt == BDB.MULT:
		score.ball_mult = minf(SC.BALL_MULT_CAP, score.ball_mult * 1.06)
		if host.has_method("on_ball_mult"):
			host.on_ball_mult(ball, score.ball_mult)
	elif bt == BDB.LUCKY:
		if randf() < 0.10:
			var roll := randf()
			if roll < 0.4:
				ball.set_meta("raw", float(ball.get_meta("raw")) + 60.0)
				if host.has_method("on_lucky"):
					host.on_lucky(ball, "+60 分", Color("#b9ff9e"))
			elif roll < 0.75:
				score.add_combo(3)
				if host.has_method("on_lucky"):
					host.on_lucky(ball, "+3 連擊", Color("#ffd166"))
			else:
				score.ball_mult = minf(SC.BALL_MULT_CAP, score.ball_mult * 1.05)
				if host.has_method("on_lucky"):
					host.on_lucky(ball, "倍率 ×1.05", Color("#8ee6c8"))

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
		Color("#8ee6c8"), int(src.get_meta("splits")) + 1, used2, String(src.get_meta("btype")))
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
# 蜘蛛珠：發射後可以指定一次方向，射出蜘蛛絲把球拉過去
# =====================================================================
func live_spider() -> RigidBody2D:
	for b in balls:
		if not is_instance_valid(b):
			continue
		if String(b.get_meta("btype")) != BDB.SPIDER:
			continue
		if bool(b.get_meta("settled")) or bool(b.get_meta("web_used")):
			continue
		# 還在軌道導引階段（球是凍住的）不算，避免白白浪費一次射絲
		if b.has_meta("gpath") and (b.get_meta("gpath") as Array).size() > 0:
			continue
		return b
	return null


func web_pull(target: Vector2) -> bool:
	var b := live_spider()
	if b == null:
		return false
	var from: Vector2 = b.position
	var dir: Vector2 = target - from
	if dir.length() < 8.0:
		dir = Vector2(0.0, 1.0)
	dir = dir.normalized()
	b.set_meta("web_used", true)
	var spd: float = maxf(b.linear_velocity.length() * 0.9, 820.0)
	b.linear_velocity = dir * spd
	b.set_meta("path", (b.get_meta("path") as Array))
	if host.has_method("on_web_shot"):
		host.on_web_shot(from, target)
	return true


# =====================================================================
# 結算
# =====================================================================
func _settle(ball: RigidBody2D, _reason: String, zero_score := false) -> void:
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
	# 球種的落地倍率（金幣珠 ×2）
	total *= BDB.settle_mul(String(ball.get_meta("btype")))
	# 分裂出來的分身只算 55%，避免分裂流滾出離譜分數
	total *= pow(0.45, float(int(ball.get_meta("splits"))))
	var peff := ""
	if not pocket.is_empty():
		peff = String(DB.def(String(pocket["id"]))["eff"])
	if zero_score:
		# 卡住不動：整顆作廢——不計分、不算洞口、不觸發複製／連鎖，連擊也斷
		total = 0.0
		pocket = {}
		pmul = 1.0
		peff = ""
		score.combo = 0
	elif peff == "pocket_chain":
		score.add_combo(6)
	if peff == "pocket_copy" and int(ball.get_meta("splits")) < 2 and balls.size() < MAX_BALLS:
		call_deferred("_copy_from_pocket", board.center_of(pocket), int(ball.get_meta("splits")) + 1,
			(ball.get_meta("used") as Dictionary).duplicate())
	if host != null and host.get("debug") == true:
		print("LAND x=%.0f hits=%d raw=%.0f total=%.0f pocket=%s zero=%s" %
			[x, hits, raw, total, String(pocket.get("id", "none")), str(zero_score)])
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
		var rr := float(b.get_meta("br"))
		var trail: Array = b.get_meta("trail")
		var n := trail.size()
		if n < 2:
			continue
		# 外層：寬而淡的拖尾光暈（連擊越高越粗）
		for k in range(1, n):
			var f := float(k) / float(n)
			var wdt := rr * (0.5 + 0.6 * f) * (1.0 + 0.45 * float(tier))
			var a := (0.05 + 0.11 * f) * (1.0 + 0.30 * float(tier))
			draw_line(trail[k - 1], trail[k], Color(col.r, col.g, col.b, a), wdt)
		# 內層：細亮線
		for k in range(1, n):
			var f2 := float(k) / float(n)
			draw_line(trail[k - 1], trail[k], Color(1, 1, 1, 0.08 + 0.16 * f2), 1.8 + 2.0 * f2)
		# 著火：球身外一圈脈動光
		if tier >= 1:
			var pulse := 0.5 + 0.5 * sin(now * (5.0 + 2.6 * float(tier)))
			draw_circle(b.position, rr * (1.3 + 0.4 * pulse) * (1.0 + 0.3 * float(tier)),
				Color(col.r, col.g, col.b, 0.10 + 0.12 * pulse))
			draw_arc(b.position, rr * (1.15 + 0.2 * pulse), 0.0, TAU, 20,
				Color(col.r, col.g, col.b, 0.45 + 0.3 * pulse), 2.0)
	# 卡住倒數：球外一圈紅色收縮環（推滿 2 次後開始 5 秒倒數，歸零就 0 分消失）
	for sb in balls:
		if not is_instance_valid(sb):
			continue
		var st := float(sb.get_meta("stuck"))
		if st <= 0.0:
			continue
		var k := clampf(st / STOP_WAIT, 0.0, 1.0)
		var rr2 := float(sb.get_meta("br"))
		draw_arc(sb.position, rr2 + 9.0, 0.0, TAU, 30, Color(1.0, 0.25, 0.22, 0.25), 1.5)
		draw_arc(sb.position, rr2 + 9.0, -PI / 2.0, -PI / 2.0 + TAU * (1.0 - k), 30,
			Color(1.0, 0.32, 0.26, 0.95), 3.0)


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
	const C = preload("res://scripts/v4/comic.gd")
	var radius := 10.0
	var tint := Color("#f2f7ff")
	var btype := "basic"
	var spin := 0.0

	func _process(delta: float) -> void:
		if btype == "blade" or btype == "spider":
			spin += delta * (14.0 if btype == "blade" else 3.0)
			queue_redraw()

	func _draw() -> void:
		if btype == "oil":
			draw_circle(Vector2.ZERO, radius + 8.0, Color(1.0, 0.82, 0.30, 0.16))
		if btype == "fat":
			draw_circle(Vector2.ZERO, radius + 5.0, Color(1.0, 0.55, 0.75, 0.18))
		# 美式卡通彈珠：硬邊黑影＋粗黑輪廓＋金屬亮面（奶油色塊，不用漸層）
		draw_circle(Vector2(6, 6), radius + 4.0, Color(0.05, 0.04, 0.07, 0.45))
		draw_circle(Vector2.ZERO, radius + 4.0, C.INK)
		draw_circle(Vector2.ZERO, radius, tint)
		# 下緣硬陰影（暗一階的同色色塊）
		draw_circle(Vector2(radius * 0.20, radius * 0.26), radius * 0.78, Color(tint.r * 0.62, tint.g * 0.62, tint.b * 0.68))
		draw_circle(Vector2.ZERO, radius * 0.90, tint)
		# 金屬高光：兩塊奶油白
		draw_circle(Vector2(-radius * 0.32, -radius * 0.36), radius * 0.34, C.CREAM)
		draw_circle(Vector2(-radius * 0.10, -radius * 0.55), radius * 0.10, Color(1, 1, 1, 1.0))
		if btype == "blade":
			# 刀輪：球外 3 片白色刃
			for i in range(3):
				var a := spin + float(i) * TAU / 3.0
				var p0 := Vector2(cos(a), sin(a)) * (radius - 1.0)
				var p1 := Vector2(cos(a + 0.55), sin(a + 0.55)) * (radius * 1.45)
				draw_line(p0, p1, Color(0.85, 1.0, 1.0, 0.9), 3.0)
		elif btype == "spider":
			# 蛛網：四條細絲
			for i in range(4):
				var a2 := spin + float(i) * TAU / 4.0
				draw_line(Vector2(cos(a2), sin(a2)) * radius, Vector2(cos(a2), sin(a2)) * (radius + 6.0),
					Color(0.78, 0.63, 1.0, 0.55), 1.5)
		elif btype == "fat":
			# 肥珠：兩層同心暗環，看起來厚實
			draw_arc(Vector2.ZERO, radius * 0.72, 0.0, TAU, 18, Color(0.75, 0.35, 0.5, 0.35), 3.0)
		elif btype == "ember":
			draw_circle(Vector2.ZERO, radius + 9.0, Color(1.0, 0.45, 0.16, 0.20))
			draw_arc(Vector2.ZERO, radius + 4.0, 0.0, TAU, 20, Color(1.0, 0.6, 0.2, 0.7), 2.0)
		elif btype == "hive":
			# 蜂巢：六顆小六角
			for i in range(6):
				var a3 := float(i) * TAU / 6.0
				draw_circle(Vector2(cos(a3), sin(a3)) * (radius * 0.5), radius * 0.2,
					Color(0.95, 0.75, 0.35, 0.55))
		elif btype == "rubber":
			draw_arc(Vector2.ZERO, radius + 3.0, 0.0, TAU, 20, Color(0.5, 1.0, 0.65, 0.55), 2.0)
			draw_arc(Vector2.ZERO, radius * 0.6, 0.0, TAU, 14, Color(1, 1, 1, 0.25), 2.0)
		elif btype == "coin":
			draw_arc(Vector2.ZERO, radius * 0.62, 0.0, TAU, 20, Color(0.55, 0.36, 0.05, 0.75), 2.6)
			draw_circle(Vector2.ZERO, radius * 0.24, Color(1.0, 0.9, 0.45, 0.9))
		elif btype == "fuse":
			draw_arc(Vector2.ZERO, radius + 4.0, -0.6, 0.6, 12, Color(1.0, 0.35, 0.2, 0.8), 3.0)
			draw_circle(Vector2(0, -radius - 5.0), 3.0, Color(1.0, 0.85, 0.4, 0.9))
		elif btype == "mult":
			for i in range(2):
				var x := -4.0 + float(i) * 8.0
				draw_line(Vector2(x - 4, 4), Vector2(x, -4), Color(1, 0.95, 0.5, 0.8), 2.0)
				draw_line(Vector2(x, -4), Vector2(x + 4, 4), Color(1, 0.95, 0.5, 0.8), 2.0)
		elif btype == "lucky":
			for i in range(3):
				var a4 := -1.2 + float(i) * 1.2
				draw_circle(Vector2(cos(a4), sin(a4)) * (radius * 0.45), 2.6,
					Color(0.75, 1.0, 0.6, 0.85))
