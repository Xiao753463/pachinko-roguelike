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
const PG = preload("res://scripts/v4/part_geom.gd")

const MAX_BALLS := 6
const MAX_R := 17.0
const LIFE := 10.0
const HITS_CAP := 70
const IDLE_LIMIT := 0.6
const IDLE_SPEED := 14.0
const MAX_NUDGE := 4
const HIT_COOLDOWN_MS := 110
# 落地分：(碰撞總和 + LAND_BASE×(1+LAND_PER_HIT×碰撞次數) + 洞口點數) × 倍率…… × SPLIT_DECAY^分裂層數
const LAND_BASE := 70.0
const LAND_PER_HIT := 0.06
const SPLIT_DECAY := 0.45   # 分身每多一層只算 45%（v4.2 定下的平衡值）
# 所有球種共用同一個質量與物理材質（v4.41 起速度與彈性一致，球種資料改不到）
const BALL_MASS := 0.8
# 接住再丟（catch）：每顆球最多被接 CATCH_MAX 次；被接住時球凍結、壽命暫停、卡球救援忽略
const CATCH_MAX := 6
const CATCH_SNAP := 0.08   # 從碰撞點移到動物手上／嘴裡的時間
# 成長（grow）：本關每被撞一次 +grow_step，最多累積到原本點數的 GROW_MAX_MUL 倍
const GROW_MAX_MUL := 3.0
# 模仿（echo）不能重播的效果（避免互相無限模仿；洞口不是碰撞）
const ECHO_SKIP := ["echo"]
# 模仿時只補分、不重播效果的動詞（導引要沿著長條身體滑，鸚鵡是圓的）
const ECHO_PTS_ONLY := ["guide"]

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
	ball.mass = BALL_MASS
	ball.linear_damp = 0.02
	ball.angular_damp = 0.06
	ball.gravity_scale = G.BALL_GRAVITY
	ball.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	ball.collision_layer = 1
	ball.collision_mask = 2
	ball.contact_monitor = true
	ball.max_contacts_reported = 6
	# 物理材質：全球種都用預設材質（不覆寫），彈性一致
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
	ball.set_meta("beff", BDB.eff(btype))   # 行為依資料表的 eff 分派，不看球種 id
	ball.set_meta("mark_last", Vector2(-999, -999))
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
	ball.set_meta("nudge", 0)
	ball.set_meta("last_hit", {})
	ball.set_meta("trail", [])
	ball.set_meta("path", [])
	ball.set_meta("settled", false)
	ball.set_meta("catches", 0)
	ball.set_meta("last_eff", -1)
	ball.set_meta("thorns", 0)
	ball.set_meta("thorn_bonus", 0.0)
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
		if b.has_meta("gbonus"):
			_guide_bonus(b)


# 長頸鹿滑到底：拿 guide_pts 的分（跟碰撞分同一個公式：聚光燈、連擊倍率、球種加成）
func _guide_bonus(b: RigidBody2D) -> void:
	var gb: Dictionary = b.get_meta("gbonus")
	b.remove_meta("gbonus")
	var pi := int(gb["pi"])
	var boost := 1.0
	if pi >= 0 and pi < board.parts.size():
		boost = float(board.parts[pi].get("boost", 1.0))
	var gain := roundf(float(gb["pts"]) * boost * score.combo_mul() * SC.HIT_SCALE) * BDB.gain_mul(String(b.get_meta("btype")))
	if gain <= 0.0:
		return
	b.set_meta("raw", float(b.get_meta("raw")) + gain)
	if host.has_method("on_guide_end"):
		host.on_guide_end(b, gain)


func _physics_process(delta: float) -> void:
	var fields: Array = board.fields()
	var i := balls.size() - 1
	while i >= 0:
		var b = balls[i]
		if not is_instance_valid(b):
			balls.remove_at(i)
			i -= 1
			continue
		if b.has_meta("hold"):
			# 被動物接住：壽命暫停、不做卡球救援與落地判定，時間到再丟出去
			_advance_hold(b, delta)
			queue_redraw()
			i -= 1
			continue
		if b.has_meta("gpath") and (b.get_meta("gpath") as Array).size() > 0:
			b.set_meta("life", float(b.get_meta("life")) + delta)
			_advance_guide(b, delta)
			queue_redraw()
			i -= 1
			continue
		_apply_fields(b, fields)
		_apply_marks(b)
		_type_step(b, delta)
		_track_path(b)
		_drop_mark(b)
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
		if eff == "catch":
			# 光環型接住（老鷹）：小豬進入半徑 r 就被俯衝抓走，一隻對一顆球只抓一次
			var fi2 := int(f["idx"])
			var used2: Dictionary = b.get_meta("field_used")
			if dist < rad and not used2.has(fi2):
				used2[fi2] = true
				b.set_meta("field_used", used2)
				if int(b.get_meta("catches")) < CATCH_MAX:
					call_deferred("_catch_late", b, fi2, d)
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
		# 連擊一律讀場零件的 combo 欄位（加速道 2、減速帶 0、倍率帶 1），說明視窗也是讀這個欄位
		var fcombo := int(d.get("combo", 0))
		if fcombo > 0:
			score.add_combo(fcombo)
		if eff == "accel":
			b.linear_velocity = b.linear_velocity * 1.10 + Vector2(0.0, 260.0)
		elif eff == "decel":
			b.linear_velocity *= 0.62
		elif eff == "slide":
			# 滑行（企鵝）：方向轉成企鵝面向（旋轉 0° 朝右），速率不變（太慢的球給一點底速，免得停在冰上）
			var sdir := Vector2.RIGHT.rotated(deg_to_rad(float(int(f.get("rot", 0)))))
			b.linear_velocity = sdir * maxf(b.linear_velocity.length(), float(d.get("slide_min", 180.0)))
		elif eff == "boost":
			score.ball_mult = minf(SC.BALL_MULT_CAP, score.ball_mult * float(d.get("mult_step", 1.10)))
			if host.has_method("on_ball_mult"):
				host.on_ball_mult(b, score.ball_mult)
		if host.has_method("on_field_trigger"):
			host.on_field_trigger(b, ctr, d)


# 球種行為參數（讀 ball_db，球種沒填就用 fallback＝基本珠行為）
func _bp(b: RigidBody2D, key: String, fallback: Variant) -> Variant:
	return BDB.param(String(b.get_meta("btype")), key, fallback)


# =====================================================================
# 痕跡（彩帶珠撒彩帶、火焰珠火痕）：eff 是 MARK_KINDS 之一的球沿路留痕，
# 痕跡帶著留痕球種的效果參數（加分、加連擊），別的球壓到就生效，踩過一次就消失。
# 痕跡不改變球速或方向（v4.41 起所有球速度一致）
# =====================================================================
const MARK_KINDS := ["confetti", "ember"]


func _drop_mark(b: RigidBody2D) -> void:
	var kind := String(b.get_meta("beff"))
	if not MARK_KINDS.has(kind):
		return
	if b.has_meta("gpath") and (b.get_meta("gpath") as Array).size() > 0:
		return
	var last: Vector2 = b.get_meta("mark_last")
	if b.position.distance_to(last) < float(_bp(b, "mark_gap", 46.0)):
		return
	b.set_meta("mark_last", b.position)
	if host.has_method("add_mark"):
		host.add_mark(kind, b.position, float(_bp(b, "mark_life", 8.0)), {
			"pts": float(_bp(b, "mark_pts", 0.0)),
			"combo": int(_bp(b, "mark_combo", 0)),
		})


# 每種痕跡每幀最多吃一個（先彩帶後火）；球不吃和自己 eff 相同的痕跡
func _apply_marks(b: RigidBody2D) -> void:
	var own := String(b.get_meta("beff"))
	var br := float(b.get_meta("br"))
	for kind in MARK_KINDS:
		if own == kind:
			continue
		var raw = host.get(String(kind) + "_marks")
		if not (raw is Array):
			continue
		for m in (raw as Array):
			if bool(m.get("used", false)):
				continue
			if b.position.distance_to(m["p"]) > br + 16.0:
				continue
			m["used"] = true
			var fx: Dictionary = m.get("fx", {})
			var pts := float(fx.get("pts", 0.0))
			if pts > 0.0:
				b.set_meta("raw", float(b.get_meta("raw")) + pts)
			var cmb := int(fx.get("combo", 0))
			if cmb > 0:
				score.add_combo(cmb)
			var hook := "on_%s_hit" % String(kind)
			if host.has_method(hook):
				host.call(hook, b, m["p"])
			break


# 逐球種的每幀行為（目前只有引信自爆）
func _type_step(b: RigidBody2D, delta: float) -> void:
	if String(b.get_meta("beff")) != "fuse":
		return
	if not bool(b.get_meta("fuse_on")):
		return
	var ft := float(b.get_meta("fuse_t")) + delta
	b.set_meta("fuse_t", ft)
	if ft < float(_bp(b, "fuse_t", 1.6)):
		return
	b.set_meta("fuse_on", false)
	var bvx := float(_bp(b, "burst_vx", 360.0))
	var bvy: Array = _bp(b, "burst_vy", [-900.0, -560.0])
	b.linear_velocity = Vector2(randf_range(-bvx, bvx), randf_range(float(bvy[0]), float(bvy[1])))
	score.add_combo(int(_bp(b, "burst_combo", 2)))
	if host.has_method("on_fuse_burst"):
		host.on_fuse_burst(b.position)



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
	var bt := String(ball.get_meta("btype"))
	var gain: float = score.hit(p, d) * BDB.gain_mul(bt)
	ball.set_meta("raw", float(ball.get_meta("raw")) + gain)
	ball.set_meta("hits", int(ball.get_meta("hits")) + 1)
	if host.has_method("on_ball_hit"):
		host.on_ball_hit(ball, p, d, gain)
	# 起始圓釘是可破壞的：每次削球種 peg_chip 點（一般球 1、刀珠 2），耐久歸零就碎掉
	if bool(p.get("seed", false)) and p.has("hp"):
		var chip2 := int(_bp(ball, "peg_chip", 1))
		# 帶刺（刺蝟給的）：每根刺讓這次多削一點（一般 2、刀珠 3），用掉一根
		var thorned := int(ball.get_meta("thorns")) > 0
		if thorned:
			chip2 = 3 if chip2 >= 2 else 2
			ball.set_meta("thorns", int(ball.get_meta("thorns")) - 1)
		var pctr: Vector2 = board.center_of(p)
		var php: int = board.damage_peg(idx, chip2)
		if host.has_method("on_peg_hit"):
			host.on_peg_hit(ball, pctr, php, php <= 0)
		if thorned and php <= 0:
			var tb := float(ball.get_meta("thorn_bonus"))
			ball.set_meta("raw", float(ball.get_meta("raw")) + tb)
			if host.has_method("on_thorn_break"):
				host.on_thorn_break(ball, pctr, tb)
	# 成長（烏龜）：每被撞一次，本關點數永久 +grow_step（上限原本的 3 倍；換關盤面重建就歸零）
	if String(d["eff"]) == "grow":
		var cap := float(d["pts"]) * (GROW_MAX_MUL - 1.0)
		p["grow_add"] = minf(cap, float(p.get("grow_add", 0.0)) + float(d.get("grow_step", 2.0)))

	# 球種的每碰撞行為（不只觸發一次，每次撞擊都算），依資料表 eff 分派
	match String(ball.get_meta("beff")):
		"hive":
			if randf() < float(_bp(ball, "split_p", 0.45)) and int(ball.get_meta("splits")) < 2:
				call_deferred("_split_late", ball)
		"beat":
			# 節拍珠：每次有效碰撞額外加連擊（碰撞分已用撞擊前的連擊算完）
			score.add_combo(int(_bp(ball, "hit_combo", 1)))
		"mult":
			score.ball_mult = minf(SC.BALL_MULT_CAP, score.ball_mult * float(_bp(ball, "hit_mult", 1.06)))
			if host.has_method("on_ball_mult"):
				host.on_ball_mult(ball, score.ball_mult)
		"lucky":
			_lucky_roll(ball)

	# 衝撞（犀牛）只在從正面某個角度範圍撞上才觸發，其他方向當一般碰撞（不消耗這隻的效果）
	if String(d["eff"]) == "charge" and not charge_in_cone(ball, p, d):
		return
	var used: Dictionary = ball.get_meta("used")
	if used.has(idx):
		return
	used[idx] = true
	ball.set_meta("used", used)
	if String(d["eff"]) == "echo":
		_echo(ball, p, d, idx)
		return
	_part_effect(ball, p, d, idx)
	# 記下這顆球「上一隻觸發效果的動物」，給鸚鵡模仿（石頭不算）
	if not bool(p.get("seed", false)):
		ball.set_meta("last_eff", idx)


# 模仿（鸚鵡）：重播這顆球上一隻觸發效果的動物——補一次牠的點數（×p），再用鸚鵡的位置與旋轉角重播牠的效果。
# 還沒碰過別的動物就只有鸚鵡自己的基本分。不能模仿 echo。
func _echo(ball: RigidBody2D, p: Dictionary, d: Dictionary, idx: int) -> void:
	var si := int(ball.get_meta("last_eff"))
	if si < 0 or si >= board.parts.size() or not board.alive(board.parts[si]):
		if host.has_method("on_echo"):
			host.on_echo(ball, p, {})
		return
	var sp: Dictionary = board.parts[si]
	var sd: Dictionary = DB.def(String(sp["id"]))
	if ECHO_SKIP.has(String(sd["eff"])):
		return
	var k := float(d.get("p", 1.0))
	var bonus := roundf(SC.part_pts(sp, sd) * k * float(p["boost"]) * score.combo_mul() * SC.HIT_SCALE) \
		* BDB.gain_mul(String(ball.get_meta("btype")))
	ball.set_meta("raw", float(ball.get_meta("raw")) + bonus)
	if not ECHO_PTS_ONLY.has(String(sd["eff"])):
		_part_effect(ball, p, sd, idx)
	if host.has_method("on_echo"):
		host.on_echo(ball, p, sd, bonus)


# =====================================================================
# 零件效果（同一隻動物對同一顆球只觸發一次），依資料的 eff 分派，不看動物 id。
#   p＝提供位置／旋轉的盤面零件，d＝提供效果參數的資料
# =====================================================================
func _part_effect(ball: RigidBody2D, p: Dictionary, d: Dictionary, idx: int) -> void:
	var eff := String(d["eff"])
	if eff == "mult":
		score.ball_mult = minf(SC.BALL_MULT_CAP, score.ball_mult * float(d.get("mult_step", 1.4)))
		if host.has_method("on_ball_mult"):
			host.on_ball_mult(ball, score.ball_mult)
	elif eff == "split":
		if randf() < float(d["p"]) and int(ball.get_meta("splits")) < 2:
			# 物理回呼中不能直接新增節點，延後到下一幀
			call_deferred("_split_late", ball)
	elif eff == "kick" or eff == "swing" or eff == "wheel":
		# 主動彈射／機械裝置：沿撞擊方向再給一股衝量，把球彈離原位
		var dir: Vector2 = (ball.position - board.center_of(p))
		if dir.length() < 4.0:
			dir = Vector2(0.0, -1.0)
		dir = dir.normalized()
		if eff == "swing":
			var tan := Vector2(-dir.y, dir.x)
			ball.linear_velocity += tan * 260.0 + dir * 120.0
		elif eff == "wheel":
			var tan2 := Vector2(-dir.y, dir.x)
			var sgn := 1.0 if int(p.get("spin", 1)) >= 0 else -1.0
			ball.linear_velocity += tan2 * 220.0 * sgn + dir * 90.0
		else:
			ball.linear_velocity += dir * float(d.get("kick", 400.0))
	elif eff == "leap":
		# 海豚躍起：不管從哪邊撞來，都把球往上拋（水平往遠離海豚的那一側），讓快落地的球回到陸區再撞一輪
		var side := 1.0 if ball.position.x >= board.center_of(p).x else -1.0
		ball.linear_velocity = Vector2(side * 160.0 + ball.linear_velocity.x * 0.3, -float(d.get("leap", 780.0)))
		if host.has_method("on_leap"):
			host.on_leap(ball, board.center_of(p))
	elif eff == "portal":
		call_deferred("_portal_late", ball, idx)
	elif eff == "rotor":
		var tangent := Vector2(-ball.linear_velocity.y, ball.linear_velocity.x).normalized()
		var spin := 1.0 if int(p.get("spin", 1.0)) >= 0 else -1.0
		ball.linear_velocity += tangent * 210.0 * spin
	elif eff == "thorn":
		# 帶刺（刺蝟）：之後 thorn_n 次撞石頭（園方鐵樁）多削耐久，撞碎時再加 thorn_bonus
		ball.set_meta("thorns", maxi(int(ball.get_meta("thorns")), int(d.get("thorn_n", 3))))
		ball.set_meta("thorn_bonus", maxf(float(ball.get_meta("thorn_bonus")), float(d.get("thorn_bonus", 30.0))))
		if host.has_method("on_thorn"):
			host.on_thorn(ball, int(ball.get_meta("thorns")))
	elif eff == "charge":
		# 衝撞：不管從哪邊撞來，一律朝動物面對的方向推出去（蝙蝠回聲定位：推向最近、還沒碰過的動物）
		var cdir := charge_dir(ball, p, d, idx)
		if cdir != Vector2.ZERO:
			ball.linear_velocity = cdir * float(d.get("kick", 650.0))
			if host.has_method("on_charge"):
				host.on_charge(ball, p, d, cdir)
	elif eff == "guide":
		# 導引：沿著動物的長軸滑到底（凍結＋手動擺位，跟軌道同一招），物理回呼裡不能凍結，延後一幀
		if int(p.get("cw", 0)) > 0 and String(DB.def(String(p["id"]))["shape"]) == "rect":
			call_deferred("_guide_late", ball, idx, d)
	elif eff == "roar":
		# 吼叫（獅子）：場上每一顆小豬都連擊 +roar（連擊是同一投共用，所以＝roar × 場上球數）
		var n_live := maxi(1, alive_count())
		score.add_combo(int(d.get("roar", 2)) * n_live)
		if host.has_method("on_roar"):
			host.on_roar(ball, p, int(d.get("roar", 2)) * n_live)
	elif eff == "catch":
		# 接住再丟：物理回呼裡不能凍結球，延後到下一幀
		if int(ball.get_meta("catches")) < CATCH_MAX:
			call_deferred("_catch_late", ball, idx, d)
	# 叩叩叩（啄木鳥）：順便削附近最近的一根石頭（園方鐵樁）peck 點
	if int(d.get("peck", 0)) > 0:
		_peck(ball, p, d)


func _peck(ball: RigidBody2D, p: Dictionary, d: Dictionary) -> void:
	var ctr: Vector2 = board.raw_center_of(p)
	var reach := float(d.get("peck_r", 2.5)) * float(G.GS) * G.CELL
	var best := -1
	var best_d := reach
	for q in board.parts:
		if not board.alive(q) or not bool(q.get("seed", false)) or not q.has("hp"):
			continue
		var dist: float = ctr.distance_to(board.raw_center_of(q))
		if dist <= best_d:
			best_d = dist
			best = int(q["idx"])
	if best < 0:
		return
	var sc: Vector2 = board.center_of(board.parts[best])
	var hp: int = board.damage_peg(best, int(d["peck"]))
	if host.has_method("on_peg_hit"):
		host.on_peg_hit(ball, sc, hp, hp <= 0)
	if host.has_method("on_peck"):
		host.on_peck(ctr, sc)


# =====================================================================
# 接住再丟（catch）：袋鼠、猴子、螃蟹……
#   hold   停留秒數    throw  丟出速度    spread 方向隨機偏移（度）
#   aim    facing（依旋轉角＋face_deg）｜up（往上）｜side（左右擇一）｜random（隨機，不往正下方丟）
#   throw_combo 丟出時這顆球的連擊加成
# 球被凍結、手動擺到動物身上（跟軌道導引同一招），時間到再解凍、給丟出速度。
# =====================================================================
func _catch_late(ball: RigidBody2D, idx: int, d: Dictionary) -> void:
	if not is_instance_valid(ball) or bool(ball.get_meta("settled")) or ball.has_meta("hold"):
		return
	if ball.has_meta("gpath") and (ball.get_meta("gpath") as Array).size() > 0:
		return
	if idx < 0 or idx >= board.parts.size():
		return
	var p: Dictionary = board.parts[idx]
	if not board.alive(p):
		return
	var n := int(ball.get_meta("catches"))
	if n >= CATCH_MAX:
		return
	ball.set_meta("catches", n + 1)
	var dir := catch_dir(p, d)
	var ctr: Vector2 = board.raw_center_of(p)
	var spot: Vector2 = ctr + dir * (part_extent(p, dir) + float(ball.get_meta("br")) + 3.0)
	ball.freeze = true
	ball.linear_velocity = Vector2.ZERO
	ball.angular_velocity = 0.0
	ball.set_meta("hold", {
		"t": 0.0, "dur": float(d.get("hold", 0.25)), "from": ball.position, "to": spot,
		"vel": dir * float(d.get("throw", 650.0)), "combo": int(d.get("throw_combo", 0)),
		"pi": idx, "word": String(d.get("throw_word", "丟！")),
	})
	if host.has_method("on_catch"):
		host.on_catch(ball, p, d)


func _advance_hold(b: RigidBody2D, delta: float) -> void:
	var h: Dictionary = b.get_meta("hold")
	var t := float(h["t"]) + delta
	h["t"] = t
	b.position = (h["from"] as Vector2).lerp(h["to"], clampf(t / CATCH_SNAP, 0.0, 1.0))
	if t < float(h["dur"]):
		return
	b.remove_meta("hold")
	b.position = h["to"]
	b.freeze = false
	b.linear_velocity = h["vel"]
	b.set_meta("idle", 0.0)
	var cmb := int(h["combo"])
	if cmb > 0:
		score.add_combo(cmb)
	if host.has_method("on_throw"):
		host.on_throw(b, h)


# =====================================================================
# 衝撞（charge）：犀牛、大象；seek＝蝙蝠回聲定位
#   kick 推出速度  face_deg 面向（0＝旋轉 0° 時朝上，順時針）  cone 正面觸發角度（0＝任何方向）
# =====================================================================
func face_vec(p: Dictionary, d: Dictionary) -> Vector2:
	return Vector2(0.0, -1.0).rotated(deg_to_rad(float(int(p.get("rot", 0))) + float(d.get("face_deg", 0.0))))


func charge_in_cone(ball: RigidBody2D, p: Dictionary, d: Dictionary) -> bool:
	var cone := float(d.get("cone", 0.0))
	if cone <= 0.0 or bool(d.get("seek", false)):
		return true
	var rel: Vector2 = ball.position - board.raw_center_of(p)
	if rel.length() < 1.0:
		return true
	return absf(rel.angle_to(face_vec(p, d))) <= deg_to_rad(cone * 0.5)


func charge_dir(ball: RigidBody2D, p: Dictionary, d: Dictionary, idx: int) -> Vector2:
	if not bool(d.get("seek", false)):
		return face_vec(p, d)
	# 回聲定位：最近一隻還沒被這顆球觸發過的實體動物（不含石頭、不含自己）；都碰過就找最近的任何一隻
	var used: Dictionary = ball.get_meta("used")
	var best := Vector2.ZERO
	var best_d := INF
	var any := Vector2.ZERO
	var any_d := INF
	for q in board.parts:
		if not board.alive(q) or int(q["layer"]) != DB.L_MID or bool(q.get("seed", false)) or int(q["idx"]) == idx:
			continue
		var c: Vector2 = board.raw_center_of(q)
		var dist: float = ball.position.distance_to(c)
		if dist < 1.0:
			continue
		if dist < any_d:
			any_d = dist
			any = c
		if not used.has(int(q["idx"])) and dist < best_d:
			best_d = dist
			best = c
	var tgt := best if best_d < INF else any
	if (best_d == INF and any_d == INF):
		return Vector2.ZERO
	return (tgt - ball.position).normalized()


# =====================================================================
# 導引（guide）：長頸鹿。小豬貼著長條身體的那一側，沿長軸滑到底，滑到底再拿 guide_pts 的分。
# 方向：撞上時沿長軸的速度分量；分量太小就往下滑（橫擺時沿原本的水平方向）。
# =====================================================================
const GUIDE_MIN := 420.0
const GUIDE_MAX := 900.0


func _guide_late(ball: RigidBody2D, idx: int, d: Dictionary) -> void:
	if not is_instance_valid(ball) or bool(ball.get_meta("settled")) or ball.has_meta("hold"):
		return
	if ball.has_meta("gpath") and (ball.get_meta("gpath") as Array).size() > 0:
		return
	if idx < 0 or idx >= board.parts.size() or not board.alive(board.parts[idx]):
		return
	var p: Dictionary = board.parts[idx]
	var pd: Dictionary = DB.def(String(p["id"]))
	var g := guide_path(ball.position, ball.linear_velocity, p, pd, float(ball.get_meta("br")))
	ball.freeze = true
	ball.set_meta("gpath", [g["start"], g["end"]])
	ball.set_meta("gi", 0)
	ball.set_meta("gspeed", float(g["speed"]))
	ball.set_meta("gvel", g["vel"])
	ball.set_meta("gbonus", {"pts": float(d.get("guide_pts", 0.0)), "pi": idx})
	ball.position = g["start"]
	if host.has_method("on_guide"):
		host.on_guide(ball, p, d)


# 滑行路線（世界座標）：start／end 是球心位置（貼在桿子外側），vel 是滑到底時放出去的速度
func guide_path(pos: Vector2, vel: Vector2, p: Dictionary, pd: Dictionary, br: float) -> Dictionary:
	var ctr: Vector2 = board.raw_center_of(p)
	var axis := Vector2.RIGHT.rotated(deg_to_rad(float(int(p.get("rot", 0)))))
	var nrm := Vector2(-axis.y, axis.x)
	var rel := pos - ctr
	if rel.dot(nrm) < 0.0:
		nrm = -nrm
	var half := PG.bar_half(pd)
	var off := PG.bar_radius(pd) + br + 2.0
	var along := vel.dot(axis)
	var sgn := signf(along)
	if absf(along) < 80.0:
		sgn = signf(axis.y) if absf(axis.y) > 0.1 else (signf(vel.x) if absf(vel.x) > 1.0 else 1.0)
	if sgn == 0.0:
		sgn = 1.0
	var t := clampf(rel.dot(axis), -half, half)
	var spd := clampf(vel.length(), GUIDE_MIN, GUIDE_MAX)
	return {
		"start": ctr + axis * t + nrm * off,
		"end": ctr + axis * (half * sgn) + nrm * off,
		"speed": spd,
		"vel": axis * sgn * spd,
	}


# 被接住的球（給繪圖與測試用）
func is_held(b) -> bool:
	return is_instance_valid(b) and b.has_meta("hold")


# 丟出方向（單位向量）
func catch_dir(p: Dictionary, d: Dictionary) -> Vector2:
	var base := Vector2(0.0, -1.0)
	match String(d.get("aim", "up")):
		"facing":
			base = Vector2(0.0, -1.0).rotated(deg_to_rad(float(int(p.get("rot", 0))) + float(d.get("face_deg", 0.0))))
		"side":
			base = Vector2(1.0 if randf() < 0.5 else -1.0, -0.45).normalized()
		"random":
			# 隨機方向，但不往正下方 60° 範圍丟（直接丟進洞口太無聊）
			base = base.rotated(randf_range(deg_to_rad(-150.0), deg_to_rad(150.0)))
	var spread := float(d.get("spread", 0.0))
	if spread > 0.0:
		base = base.rotated(deg_to_rad(randf_range(-spread, spread)))
	return base.normalized()


# 零件中心沿 dir 到本體邊緣的距離：圓形用半徑，其他形狀用佔格框
func part_extent(p: Dictionary, dir: Vector2) -> float:
	var d: Dictionary = DB.def(String(p["id"]))
	var fw := int(p["cw"])
	var fh := int(p["ch"])
	if String(d["shape"]) in ["circle", "badge"]:
		return PG.radius_of(d, fw, fh)
	var hx := float(fw) * G.CELL * 0.5
	var hy := float(fh) * G.CELL * 0.5
	var tx := hx / absf(dir.x) if absf(dir.x) > 0.001 else INF
	var ty := hy / absf(dir.y) if absf(dir.y) > 0.001 else INF
	return minf(tx, ty)


# 幸運珠：luck_p 機率觸發，依 luck_w 權重抽「加分／加連擊／倍率」其中之一
func _lucky_roll(ball: RigidBody2D) -> void:
	if randf() >= float(_bp(ball, "luck_p", 0.10)):
		return
	var w: Array = _bp(ball, "luck_w", [0.40, 0.35, 0.25])
	var roll := randf()
	if roll < float(w[0]):
		var pts := float(_bp(ball, "luck_pts", 60.0))
		ball.set_meta("raw", float(ball.get_meta("raw")) + pts)
		if host.has_method("on_lucky"):
			host.on_lucky(ball, "+%d 分" % int(pts), Color("#b9ff9e"))
	elif roll < float(w[0]) + float(w[1]):
		var c := int(_bp(ball, "luck_combo", 3))
		score.add_combo(c)
		if host.has_method("on_lucky"):
			host.on_lucky(ball, "+%d 連擊" % c, Color("#ffd166"))
	else:
		var m := float(_bp(ball, "luck_mult", 1.05))
		score.ball_mult = minf(SC.BALL_MULT_CAP, score.ball_mult * m)
		if host.has_method("on_lucky"):
			host.on_lucky(ball, "倍率 ×%.2f" % m, Color("#8ee6c8"))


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


# 複製洞：進洞後從盤面頂端再掉一顆分身球（和進洞的球同一球種）
func _copy_from_pocket(pos: Vector2, splits: int, used: Dictionary, btype: String = BDB.BASIC) -> void:
	var child := spawn(Vector2(pos.x, G.FY0 + 40.0),
		Vector2(randf_range(-220.0, 220.0), 600.0), Color("#8ee6c8"), splits, used, btype)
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
		if String(b.get_meta("beff")) != "spider":
			continue
		if bool(b.get_meta("settled")) or bool(b.get_meta("web_used")):
			continue
		# 還在軌道導引階段（球是凍住的）不算，避免白白浪費一次射絲
		if b.has_meta("gpath") and (b.get_meta("gpath") as Array).size() > 0:
			continue
		if b.has_meta("hold"):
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
	var spd: float = maxf(b.linear_velocity.length() * float(_bp(b, "web_keep", 0.9)),
		float(_bp(b, "web_speed", 820.0)))
	b.linear_velocity = dir * spd
	b.set_meta("path", (b.get_meta("path") as Array))
	if host.has_method("on_web_shot"):
		host.on_web_shot(from, target)
	return true


# =====================================================================
# 結算
# =====================================================================
# 落地分的唯一公式：落地結算與飛行中的即時分數（extra=0、pmul=1）都用這個
func ball_value(ball: RigidBody2D, extra: float = 0.0, pmul: float = 1.0) -> float:
	var hits := int(ball.get_meta("hits"))
	var raw := float(ball.get_meta("raw"))
	var base := LAND_BASE * (1.0 + LAND_PER_HIT * float(hits))
	var total: float = (raw + base + extra) * score.ball_mult * pmul
	# 球種的落地倍率（金幣珠 ×2）
	total *= BDB.settle_mul(String(ball.get_meta("btype")))
	# 分裂出來的分身每層只算 45%，避免分裂流滾出離譜分數
	total *= pow(SPLIT_DECAY, float(int(ball.get_meta("splits"))))
	return total


func _settle(ball: RigidBody2D, _reason: String) -> void:
	if not is_instance_valid(ball) or bool(ball.get_meta("settled")):
		return
	ball.set_meta("settled", true)
	var x := clampf(ball.position.x, G.FX0 + 1.0, G.FX1 - 1.0)
	var hits := int(ball.get_meta("hits"))
	var raw := float(ball.get_meta("raw"))
	var pocket: Dictionary = board.pocket_at(x)
	var extra := 0.0
	var pmul := 1.0
	if not pocket.is_empty():
		var pd: Dictionary = DB.def(String(pocket["id"]))
		# 福袋珠這類球種：進洞時洞口點數 ×pocket_pts_mul、洞口倍率 +pocket_mult_add
		extra = float(pd["pts"]) * float(_bp(ball, "pocket_pts_mul", 1.0))
		pmul = float(pd.get("pocket_mult", 1.0)) + float(_bp(ball, "pocket_mult_add", 0.0))
	var total: float = ball_value(ball, extra, pmul)
	var peff := ""
	if not pocket.is_empty():
		peff = String(DB.def(String(pocket["id"]))["eff"])
	if peff == "pocket_chain":
		score.add_combo(6)
	if peff == "pocket_copy" and int(ball.get_meta("splits")) < 2 and balls.size() < MAX_BALLS:
		call_deferred("_copy_from_pocket", board.center_of(pocket), int(ball.get_meta("splits")) + 1,
			(ball.get_meta("used") as Dictionary).duplicate(), String(ball.get_meta("btype")))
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
	_draw_held()
	_draw_thorns()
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


# 帶刺的小豬：外圈剩幾根刺就畫幾根墨邊短三角（用完就收掉）
func _draw_thorns() -> void:
	for b in balls:
		if not is_instance_valid(b) or int(b.get_meta("thorns", 0)) <= 0:
			continue
		var n := int(b.get_meta("thorns"))
		var rr := float(b.get_meta("br")) + 3.0
		for k in n:
			var a: float = -PI * 0.5 + TAU * float(k) / float(n) + b.rotation
			var dv := Vector2(cos(a), sin(a))
			var nv := Vector2(-dv.y, dv.x)
			var base: Vector2 = b.position + dv * rr
			var tri := PackedVector2Array([base + nv * 6.0, base + dv * 13.0, base - nv * 6.0])
			draw_colored_polygon(tri, Color("#b08a64"))
			var ol := tri.duplicate()
			ol.append(tri[0])
			draw_polyline(ol, Color("#17142b"), 2.0)


# 被接住的小豬：墨色粗圈＋黃色倒數弧（剩越少弧越短），看得出「被抓著、快要丟出去」
func _draw_held() -> void:
	for b in balls:
		if not is_held(b):
			continue
		var h: Dictionary = b.get_meta("hold")
		var rr := float(b.get_meta("br")) + 7.0
		var left := 1.0 - clampf(float(h["t"]) / maxf(0.01, float(h["dur"])), 0.0, 1.0)
		draw_arc(b.position, rr, 0.0, TAU, 28, Color("#17142b"), 6.0)
		draw_arc(b.position, rr, -PI * 0.5, -PI * 0.5 + TAU * left, 28, Color("#ffd23f"), 3.5)
		# 丟出方向的小箭頭
		var v: Vector2 = h["vel"]
		if v.length() > 1.0:
			var dv := v.normalized()
			var tip: Vector2 = b.position + dv * (rr + 14.0)
			var nv := Vector2(-dv.y, dv.x)
			draw_colored_polygon(PackedVector2Array([tip, tip - dv * 11.0 + nv * 7.0, tip - dv * 11.0 - nv * 7.0]),
				Color("#17142b"))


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
		elif btype == "bag":
			# 福袋：頂端兩片布耳（超出球頂）＋金色綁繩，袋身一條金色腰帶
			var top := -radius
			for sx in [-1.0, 1.0]:
				var ear := PackedVector2Array([Vector2(sx * 2.0, top + 4.0), Vector2(sx * 13.0, top - 9.0),
					Vector2(sx * 5.0, top - 11.0)])
				draw_colored_polygon(ear, tint)
				var ol := ear.duplicate()
				ol.append(ear[0])
				draw_polyline(ol, C.INK, 2.5)
			draw_rect(Rect2(-8.0, top - 1.0, 16.0, 6.0), Color("#ffd166"))
			draw_rect(Rect2(-8.0, top - 1.0, 16.0, 6.0), C.INK, false, 2.0)
			draw_line(Vector2(-radius * 0.62, radius * 0.18), Vector2(radius * 0.62, radius * 0.18), Color("#ffd166"), 4.0)
		elif btype == "confetti":
			# 彩帶：四片平塗彩色小紙片
			var cols := [Color("#ffd166"), Color("#5fe3e8"), Color("#8ee66b"), Color("#ffffff")]
			for i in range(4):
				var a5 := float(i) * TAU / 4.0 + 0.4
				var cp := Vector2(cos(a5), sin(a5)) * (radius * 0.48)
				draw_rect(Rect2(cp - Vector2(3.5, 2.5), Vector2(7, 5)), cols[i])
		elif btype == "ember":
			draw_circle(Vector2.ZERO, radius + 9.0, Color(1.0, 0.45, 0.16, 0.20))
			draw_arc(Vector2.ZERO, radius + 4.0, 0.0, TAU, 20, Color(1.0, 0.6, 0.2, 0.7), 2.0)
		elif btype == "hive":
			# 蜂巢：六顆小六角
			for i in range(6):
				var a3 := float(i) * TAU / 6.0
				draw_circle(Vector2(cos(a3), sin(a3)) * (radius * 0.5), radius * 0.2,
					Color(0.95, 0.75, 0.35, 0.55))
		elif btype == "beat":
			# 節拍：兩個黑色八分音符（豎線＋音頭＋橫樑）
			for i in range(2):
				var nx := -5.0 + float(i) * 10.0
				draw_line(Vector2(nx, 6), Vector2(nx, -9), C.INK, 2.5)
				draw_circle(Vector2(nx - 2.5, 7), 3.6, C.INK)
			draw_line(Vector2(-5, -9), Vector2(5, -9), C.INK, 3.0)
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
