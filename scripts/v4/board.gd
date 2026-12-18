extends Node2D

# =====================================================================
# BoardManager：盤面狀態、格線佔位、零件生成、物理碰撞體、上層強化計算
#
# 只負責「盤面」本身。遊戲流程在 game.gd，彈珠在 ball_mgr.gd。
# 所有零件都放在 parts 陣列，索引一旦給定就不再改變（移除只標 dead），
# 這樣手牌、彈珠的「已觸發」紀錄都可以安全地指向同一個索引。
# =====================================================================

const DB = preload("res://scripts/v4/part_db.gd")
const G = preload("res://scripts/v4/geom.gd")
const PG = preload("res://scripts/v4/part_geom.gd")

const ROTOR_OMEGA := 2.0

var parts: Array = []
var occ: Array = [{}, {}, {}]
var bodies: Dictionary = {}
var rotors: Array = []
# 路障（可破壞）：佔中層格線，刀珠一次削 3 點、一般球削 1 點，爆掉就消失
var obstacles: Array = []
var ob_bodies: Dictionary = {}
var ob_cells: Dictionary = {}
const OB_HP := 10
# 起始圓釘的耐久：一般球 -1、刀珠 -2，破掉就消失（舊的木箱路障已合併進來）
const PEG_HP := 4


func _ready() -> void:
	_build_frame()


func reset() -> void:
	for b in bodies.values():
		if is_instance_valid(b):
			b.queue_free()
	bodies.clear()
	rotors.clear()
	parts.clear()
	occ = [{}, {}, {}]
	clear_obstacles()


# =====================================================================
# 路障：每關隨機撒幾塊耐久 10 的木箱，佔中層格線（零件不能蓋在上面）
# 一般球撞一次 -1、刀珠 -3，爆掉就消失並給分（見 ball_mgr / game）
# =====================================================================
func clear_obstacles() -> void:
	for b in ob_bodies.values():
		if is_instance_valid(b):
			b.queue_free()
	ob_bodies.clear()
	ob_cells.clear()
	obstacles.clear()


func seed_obstacles(count: int, rng_seed: int = -1) -> void:
	clear_obstacles()
	var rng := RandomNumberGenerator.new()
	if rng_seed >= 0:
		rng.seed = rng_seed
	var want := maxi(0, count)
	var tries := 0
	while obstacles.size() < want and tries < want * 40:
		tries += 1
		var cx := rng.randi_range(0, G.COLS - 1)
		var cy := rng.randi_range(2, G.ROWS - 6)
		if blocked_cell(cx, cy):
			continue
		var key := Vector2i(cx, cy)
		if ob_cells.has(key):
			continue
		if occ[DB.L_MID].has(key):
			continue
		# 不要貼在一起，留出球路
		var crowded := false
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				if ob_cells.has(Vector2i(cx + dx, cy + dy)):
					crowded = true
		if crowded:
			continue
		var idx := obstacles.size()
		var ob := {"idx": idx, "cx": cx, "cy": cy, "hp": OB_HP, "hp_max": OB_HP, "alive": true}
		obstacles.append(ob)
		ob_cells[key] = idx
		_spawn_ob_body(idx)


func _spawn_ob_body(idx: int) -> void:
	var ob: Dictionary = obstacles[idx]
	var ctr := Vector2(G.FX0 + (float(int(ob["cx"])) + 0.5) * G.CELL,
		G.FY0 + (float(int(ob["cy"])) + 0.5) * G.CELL)
	var sb := StaticBody2D.new()
	sb.position = ctr
	var mat := PhysicsMaterial.new()
	mat.bounce = 0.30
	mat.friction = 0.10
	sb.physics_material_override = mat
	var cs := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(G.CELL * 0.86, G.CELL * 0.86)
	cs.shape = box
	sb.add_child(cs)
	sb.collision_layer = 2
	sb.collision_mask = 0
	sb.set_meta("oi", idx)
	add_child(sb)
	ob_bodies[idx] = sb


# 回傳剩餘耐久（0 表示這一擊把路障打爆了）
func damage_obstacle(idx: int, amount: int) -> int:
	if idx < 0 or idx >= obstacles.size():
		return 0
	var ob: Dictionary = obstacles[idx]
	if not bool(ob["alive"]):
		return 0
	ob["hp"] = maxi(0, int(ob["hp"]) - maxi(1, amount))
	if int(ob["hp"]) <= 0:
		ob["alive"] = false
		ob_cells.erase(Vector2i(int(ob["cx"]), int(ob["cy"])))
		if ob_bodies.has(idx):
			var b = ob_bodies[idx]
			if is_instance_valid(b):
				b.queue_free()
			ob_bodies.erase(idx)
		return 0
	return int(ob["hp"])


func center_of_ob(idx: int) -> Vector2:
	if idx < 0 or idx >= obstacles.size():
		return Vector2.ZERO
	var ob: Dictionary = obstacles[idx]
	return Vector2(G.FX0 + (float(int(ob["cx"])) + 0.5) * G.CELL,
		G.FY0 + (float(int(ob["cy"])) + 0.5) * G.CELL)


func alive(p: Dictionary) -> bool:
	return int(p["layer"]) >= 0


func part_count() -> int:
	var n := 0
	for p in parts:
		if alive(p):
			n += 1
	return n


func blocked_cell(cx: int, cy: int) -> bool:
	return cx >= G.COLS - G.ARC_BLOCK_COLS and cy < G.ARC_BLOCK_ROWS


func foot(id: String, rot: int) -> Vector2i:
	var d: Dictionary = DB.def(id)
	var w := int(d["w"])
	var h := int(d["h"])
	if rot % 180 == 90:
		return Vector2i(h, w)
	return Vector2i(w, h)


func cells_free(layer: int, cx: int, cy: int, w: int, h: int, ignore: int = -1) -> bool:
	if cx < 0 or cy < 0 or cx + w > G.COLS or cy + h > G.ROWS:
		return false
	var grid: Dictionary = occ[layer]
	for x in range(cx, cx + w):
		for y in range(cy, cy + h):
			if blocked_cell(x, y):
				return false
			var key := Vector2i(x, y)
			if layer == DB.L_MID and ob_cells.has(key):
				return false
			if grid.has(key) and int(grid[key]) != ignore:
				return false
	return true


func rect_of(p: Dictionary) -> Rect2:
	var r := raw_rect_of(p)
	r.position += p.get("off", Vector2.ZERO)
	return r


func center_of(p: Dictionary) -> Vector2:
	return raw_center_of(p) + p.get("off", Vector2.ZERO)


# 不受「被擊退位移」影響的真實格子範圍（物理、佔格、洞口判定用這個）
func raw_rect_of(p: Dictionary) -> Rect2:
	return G.cell_rect(int(p["cx"]), int(p["cy"]), int(p["cw"]), int(p["ch"]))


func raw_center_of(p: Dictionary) -> Vector2:
	return G.cell_center(float(p["cx"]), float(p["cy"]), float(p["cw"]), float(p["ch"]))


func place(id: String, cx: int, cy: int, rot: int, card: int = -1) -> int:
	var d: Dictionary = DB.def(id)
	var fp := foot(id, rot)
	var idx := parts.size()
	var p := {
		"id": id, "idx": idx, "layer": int(d["layer"]), "cx": cx, "cy": cy,
		"cw": fp.x, "ch": fp.y, "rot": rot, "card": card, "seed": false,
		"boost": 1.0, "spin": 1.0 if (cx + cy) % 2 == 0 else -1.0,
	}
	parts.append(p)
	if int(d["layer"]) == DB.L_MID:
		_clear_seeds_at(cx, cy, fp.x, fp.y)
	_occupy(idx, p)
	if int(d["layer"]) == DB.L_MID:
		_spawn_body(idx)
	recalc_boost()
	return idx


func place_seed(id: String, cx: int, cy: int) -> int:
	# 起始釘子：不佔格線，玩家把零件蓋上去就會把它取代掉。
	# 它是「可破壞的釘子」，一般球削 1 點、刀珠削 2 點，耐久歸零就碎掉。
	var d: Dictionary = DB.def(id)
	var idx := parts.size()
	var p := {
		"id": id, "idx": idx, "layer": int(d["layer"]), "cx": cx, "cy": cy,
		"cw": 1, "ch": 1, "rot": 0, "card": -1, "seed": true,
		"boost": 1.0, "spin": 1.0, "hp": PEG_HP, "hp_max": PEG_HP, "hit_t": 0,
	}
	parts.append(p)
	_spawn_body(idx)
	return idx


# 回傳剩餘耐久（0 表示釘子被打碎了）
func damage_peg(idx: int, amount: int) -> int:
	if idx < 0 or idx >= parts.size():
		return 0
	var p: Dictionary = parts[idx]
	if not alive(p) or not p.has("hp"):
		return 0
	p["hp"] = maxi(0, int(p["hp"]) - maxi(1, amount))
	p["hit_t"] = Time.get_ticks_msec()
	if int(p["hp"]) <= 0:
		remove_idx(idx)
		return 0
	return int(p["hp"])


func _clear_seeds_at(cx: int, cy: int, w: int, h: int) -> void:
	var area := G.cell_rect(cx, cy, w, h)
	for p in parts:
		if not alive(p) or not bool(p.get("seed", false)):
			continue
		if _overlap(raw_rect_of(p), area):
			remove_idx(int(p["idx"]))


func remove_idx(idx: int) -> void:
	if idx < 0 or idx >= parts.size():
		return
	var p: Dictionary = parts[idx]
	if not alive(p):
		return
	_release(idx, p)
	_free_body(idx)
	p["layer"] = -1
	recalc_boost()


func move_to(idx: int, cx: int, cy: int, rot: int) -> bool:
	if idx < 0 or idx >= parts.size():
		return false
	var p: Dictionary = parts[idx]
	if not alive(p):
		return false
	var layer := int(p["layer"])
	var fp := foot(String(p["id"]), rot)
	if not cells_free(layer, cx, cy, fp.x, fp.y, idx):
		return false
	_release(idx, p)
	_free_body(idx)
	if layer == DB.L_MID:
		_clear_seeds_at(cx, cy, fp.x, fp.y)
	p["cx"] = cx
	p["cy"] = cy
	p["rot"] = rot
	p["cw"] = fp.x
	p["ch"] = fp.y
	_occupy(idx, p)
	if layer == DB.L_MID:
		_spawn_body(idx)
	recalc_boost()
	return true


func place_unoccupy(idx: int) -> void:
	# 拖曳移動時先放開原本的格子，才不會被自己卡住
	if idx < 0 or idx >= parts.size():
		return
	var p: Dictionary = parts[idx]
	if not alive(p):
		return
	_release(idx, p)
	_free_body(idx)
	p["cx"] = -99


func _occupy(idx: int, p: Dictionary) -> void:
	var grid: Dictionary = occ[int(p["layer"])]
	for x in range(int(p["cx"]), int(p["cx"]) + int(p["cw"])):
		for y in range(int(p["cy"]), int(p["cy"]) + int(p["ch"])):
			grid[Vector2i(x, y)] = idx


func _release(idx: int, p: Dictionary) -> void:
	var grid: Dictionary = occ[int(p["layer"])]
	for x in range(int(p["cx"]), int(p["cx"]) + int(p["cw"])):
		for y in range(int(p["cy"]), int(p["cy"]) + int(p["ch"])):
			var key := Vector2i(x, y)
			if grid.has(key) and int(grid[key]) == idx:
				grid.erase(key)


func _free_body(idx: int) -> void:
	if bodies.has(idx):
		var b = bodies[idx]
		if is_instance_valid(b):
			b.queue_free()
		bodies.erase(idx)
	var i := rotors.find(idx)
	if i >= 0:
		rotors.remove_at(i)


func _spawn_body(idx: int) -> void:
	var p: Dictionary = parts[idx]
	var d: Dictionary = DB.def(String(p["id"]))
	var ctr := raw_center_of(p)
	var shape := String(d["shape"])
	var fw := int(p["cw"])
	var fh := int(p["ch"])
	var rot := int(p["rot"])
	if not PG.has_collider(d):
		return
	if shape == "rotor":
		# 機械裝置：會動的實體（旋轉靶／擺動槓桿／轉盤）
		var rb := AnimatableBody2D.new()
		rb.position = ctr
		rb.sync_to_physics = true
		var mat := PhysicsMaterial.new()
		mat.bounce = float(d["bounce"])
		mat.friction = 0.06
		rb.physics_material_override = mat
		rb.collision_layer = 2
		rb.collision_mask = 0
		var blades := int(d.get("blades", 1))
		for k in blades:
			var csr := CollisionShape2D.new()
			var capr := CapsuleShape2D.new()
			capr.radius = minf(float(d.get("bar_r", 9.0)), 19.5)
			if fw >= fh:
				capr.height = maxf(2.0 * capr.radius + 4.0, float(fw - 1) * G.CELL + G.CELL * 0.72)
			else:
				capr.height = maxf(2.0 * capr.radius + 4.0, float(fh - 1) * G.CELL + G.CELL * 0.72)
				csr.rotation = PI * 0.5
			if blades > 1:
				csr.rotation = csr.rotation + PI * float(k) / float(blades)
			csr.shape = capr
			rb.add_child(csr)
		rb.set_meta("pi", idx)
		rb.rotation = PG.rot_rad(rot)
		add_child(rb)
		bodies[idx] = rb
		rotors.append(idx)
		return
	var sb := StaticBody2D.new()
	sb.position = ctr
	var mat2 := PhysicsMaterial.new()
	mat2.bounce = float(d["bounce"])
	mat2.friction = 0.04
	sb.physics_material_override = mat2
	if shape == "arc":
		# 弧形板：切成 4 段近似凸的弧形碰撞體，凹面才不會被當成凸包
		for seg in PG.arc_slices(d, fw, fh, rot, 4):
			var pts := seg as PackedVector2Array
			if pts.size() < 3:
				continue  # 退化切片（凸包至少 3 點）
			var acs := CollisionShape2D.new()
			var aps := ConvexPolygonShape2D.new()
			aps.points = pts
			acs.shape = aps
			sb.add_child(acs)
	else:
		var cs2 := CollisionShape2D.new()
		var sh: Shape2D = PG.collider(d, fw, fh, rot)
		if sh != null:
			cs2.shape = sh
		sb.add_child(cs2)
	sb.collision_layer = 2
	sb.collision_mask = 0
	sb.set_meta("pi", idx)
	add_child(sb)
	bodies[idx] = sb



# 桿狀零件的碰撞長度（幾乎吃滿佔用的格子）與方向
func _bar_len(p: Dictionary, radius: float) -> float:
	var long := float(maxi(int(p["cw"]), int(p["ch"])) - 1) * G.CELL + G.CELL * 0.72
	return maxf(2.0 * radius + 4.0, long)


func _bar_rot(p: Dictionary) -> float:
	return 0.0 if int(p["ch"]) >= int(p["cw"]) else PI * 0.5


# 三角形零件的碰撞多邊形（由 PartGeom 統一產生，形狀只在 part_db 描述）
func _tri_points(p: Dictionary, d: Dictionary) -> PackedVector2Array:
	return PG.poly_points(d, Vector2.ZERO, int(p["rot"]))


func _physics_process(delta: float) -> void:
	var t := float(Time.get_ticks_msec()) * 0.001
	for idx in rotors:
		if not bodies.has(idx):
			continue
		var b = bodies[idx]
		if is_instance_valid(b) and idx < parts.size():
			var p: Dictionary = parts[idx]
			var d: Dictionary = DB.def(String(p["id"]))
			if d.has("swing_amp"):
				# 擺動槓桿：以正弦來回掃動
				var amp := deg_to_rad(float(d["swing_amp"]))
				var spd := float(d.get("swing_speed", 2.4))
				b.rotation = PG.rot_rad(int(p["rot"])) + amp * sin(t * spd)
			else:
				b.rotation += ROTOR_OMEGA * float(p["spin"]) * delta



# =====================================================================
# 上層強化（跨層互動）：聚光燈照到誰，誰的分數就變高
# =====================================================================
func recalc_boost() -> void:
	for p in parts:
		p["boost"] = 1.0
	for t in parts:
		if not alive(t) or int(t["layer"]) != DB.L_TOP:
			continue
		var td: Dictionary = DB.def(String(t["id"]))
		if String(td["eff"]) != "focus":
			continue
		for p in parts:
			if not alive(p) or int(p["layer"]) != DB.L_MID:
				continue
			if _overlap(raw_rect_of(p), raw_rect_of(t)):
				p["boost"] = float(p["boost"]) * float(td["p"])


func _overlap(a: Rect2, b: Rect2) -> bool:
	return a.intersects(b)


# =====================================================================
# 查詢：場、洞口
# =====================================================================
# 場：上層（磁鐵／聚光燈）與下層（加速道／減速帶／倍率帶）都算，
# 彈珠穿過就生效；中層是實體碰撞，不放進這裡。
func fields() -> Array:
	var out: Array = []
	for p in parts:
		if not alive(p) or int(p["layer"]) == DB.L_MID:
			continue
		if String(DB.def(String(p["id"]))["shape"]) == "field":
			out.append(p)
	return out


# 洞口：只有「下層的 zone」才是洞口，效果帶（field）不算
func pocket_at(x: float) -> Dictionary:
	for p in parts:
		if not alive(p) or int(p["layer"]) != DB.L_BOTTOM:
			continue
		if String(DB.def(String(p["id"]))["shape"]) != "zone":
			continue
		var r := raw_rect_of(p)
		if x >= r.position.x and x <= r.end.x:
			return p
	return {}


func rotor_angle(idx: int) -> float:
	if bodies.has(idx):
		var b = bodies[idx]
		if is_instance_valid(b):
			return b.rotation
	return 0.0


# =====================================================================
# 機台外框＋發射軌道＋100° 圓弧
# 上半部左／上／右都有牆，右側通道另外用 672/706 兩道牆，
# 弧線從 θ=0 接到通道口，θ=100° 轉向左下，讓球從右上角進入釘子林。
# =====================================================================
func _build_frame() -> void:
	_wall(Vector2((G.FX0 - 2.0 + G.RAIL_CH_X + 24.0) * 0.5, G.FY0 - 2.0),
		Vector2(G.RAIL_CH_X + 20.0, G.FY0 - 2.0), 4.0, 0.30)                       # 天花板
	_wall(Vector2(G.FX0 - 2.0, (G.FY0 + G.LAND_Y) * 0.5),
		Vector2(G.FX0 - 2.0, G.LAND_Y), 4.0, 0.40)                                  # 左牆
	_wall(Vector2(G.FX1 + 2.0, (G.FY0 - 10.0 + G.LAND_Y) * 0.5),
		Vector2(G.FX1 + 2.0, G.LAND_Y), 4.0, 0.40)                                  # 右牆（軌道加高後整段補滿）
	_wall(Vector2(G.ARC_CX + G.RAIL_R_IN, (G.ARC_CY + 902.0) * 0.5),
		Vector2(G.ARC_CX + G.RAIL_R_IN, 902.0), 3.5, 0.28)                          # 通道內牆
	_wall(Vector2(G.ARC_CX + G.RAIL_R_OUT, (G.ARC_CY + 906.0) * 0.5),
		Vector2(G.ARC_CX + G.RAIL_R_OUT, 906.0), 3.5, 0.28)                         # 通道外牆
	var steps := 24
	for ring_r in [G.RAIL_R_IN, G.RAIL_R_OUT]:
		for i in steps:
			var a0 := deg_to_rad(G.ARC_DEG) * float(i) / float(steps)
			var a1 := deg_to_rad(G.ARC_DEG) * float(i + 1) / float(steps)
			var p0 := Vector2(G.ARC_CX + ring_r * cos(a0), G.ARC_CY - ring_r * sin(a0))
			var p1 := Vector2(G.ARC_CX + ring_r * cos(a1), G.ARC_CY - ring_r * sin(a1))
			_wall((p0 + p1) * 0.5, p1, 3.5, 0.62)
	_wall(Vector2((G.FX0 + G.RAIL_CH_X + 24.0) * 0.5, G.LAND_Y + G.LAND_H + 6.0),
		Vector2(G.RAIL_CH_X + 24.0, G.LAND_Y + G.LAND_H + 6.0), 4.0, 0.30)          # 底盤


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
	cap.height = maxf(2.0 * radius + 1.0, 2.0 * center.distance_to(end) + 2.0 * radius)
	cs.shape = cap
	cs.rotation = (end - center).angle() + PI * 0.5
	w.add_child(cs)
	w.collision_layer = 2
	w.collision_mask = 0
	add_child(w)
