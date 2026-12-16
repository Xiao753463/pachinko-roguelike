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

const ROTOR_OMEGA := 2.0

var parts: Array = []
var occ: Array = [{}, {}, {}]
var bodies: Dictionary = {}
var rotors: Array = []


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
			if grid.has(key) and int(grid[key]) != ignore:
				return false
	return true


func rect_of(p: Dictionary) -> Rect2:
	return G.cell_rect(int(p["cx"]), int(p["cy"]), int(p["cw"]), int(p["ch"]))


func center_of(p: Dictionary) -> Vector2:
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
	# 底層釘子林：不佔格線，玩家把零件蓋上去就會把它取代掉
	var d: Dictionary = DB.def(id)
	var idx := parts.size()
	var p := {
		"id": id, "idx": idx, "layer": int(d["layer"]), "cx": cx, "cy": cy,
		"cw": 1, "ch": 1, "rot": 0, "card": -1, "seed": true,
		"boost": 1.0, "spin": 1.0,
	}
	parts.append(p)
	_spawn_body(idx)
	return idx


func _clear_seeds_at(cx: int, cy: int, w: int, h: int) -> void:
	var area := G.cell_rect(cx, cy, w, h)
	for p in parts:
		if not alive(p) or not bool(p.get("seed", false)):
			continue
		if _overlap(rect_of(p), area):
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
	var ctr := center_of(p)
	var shape := String(d["shape"])
	if shape == "rotor":
		var rb := AnimatableBody2D.new()
		rb.position = ctr
		rb.sync_to_physics = true
		var mat := PhysicsMaterial.new()
		mat.bounce = float(d["bounce"])
		mat.friction = 0.06
		rb.physics_material_override = mat
		rb.collision_layer = 2
		rb.collision_mask = 0
		var csr := CollisionShape2D.new()
		var capr := CapsuleShape2D.new()
		capr.radius = float(d.get("bar_r", 9.0))
		capr.height = _bar_len(p, capr.radius)
		csr.shape = capr
		csr.rotation = _bar_rot(p)
		rb.add_child(csr)
		rb.set_meta("pi", idx)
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
	var cs2 := CollisionShape2D.new()
	if shape == "bar":
		var cap := CapsuleShape2D.new()
		cap.radius = float(d.get("bar_r", 11.0))
		cap.height = _bar_len(p, cap.radius)
		cs2.shape = cap
		cs2.rotation = _bar_rot(p)
	elif shape == "tri":
		var poly := ConvexPolygonShape2D.new()
		var pts := _tri_points(p, d)
		poly.points = pts
		cs2.shape = poly
	else:
		var circle := CircleShape2D.new()
		circle.radius = float(d["r"])
		cs2.shape = circle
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


# 三角形零件的碰撞多邊形（相對於零件中心，已依 rot 轉好）
#   right：直角三角形（直角在左上，斜邊往右下）——把球集中往一個方向帶
#   iso  ：等腰三角形（尖點朝上）——把球分向兩側
func _tri_points(p: Dictionary, d: Dictionary) -> PackedVector2Array:
	var w := float(int(p["cw"])) * G.CELL * 0.5 - 2.0
	var h := float(int(p["ch"])) * G.CELL * 0.5 - 2.0
	var kind := String(d.get("tri", "right"))
	var pts: Array = []
	if kind == "iso":
		pts = [Vector2(0.0, -h), Vector2(w, h), Vector2(-w, h)]
	else:
		pts = [Vector2(-w, -h), Vector2(w, -h), Vector2(-w, h)]
	var rot := deg_to_rad(float(int(p["rot"])))
	var out := PackedVector2Array()
	for q in pts:
		out.append((q as Vector2).rotated(rot))
	return out


func _physics_process(delta: float) -> void:
	for idx in rotors:
		if not bodies.has(idx):
			continue
		var b = bodies[idx]
		if is_instance_valid(b) and idx < parts.size():
			var p: Dictionary = parts[idx]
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
			if _overlap(rect_of(p), rect_of(t)):
				p["boost"] = float(p["boost"]) * float(td["p"])


func _overlap(a: Rect2, b: Rect2) -> bool:
	return a.intersects(b)


# =====================================================================
# 查詢：場、洞口
# =====================================================================
func fields() -> Array:
	var out: Array = []
	for p in parts:
		if not alive(p) or int(p["layer"]) != DB.L_TOP:
			continue
		if String(DB.def(String(p["id"]))["shape"]) == "field":
			out.append(p)
	return out


func pocket_at(x: float) -> Dictionary:
	for p in parts:
		if not alive(p) or int(p["layer"]) != DB.L_BOTTOM:
			continue
		var r := rect_of(p)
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
	# 右上角導流板：分段做出來，避免膠囊兩端過長伸進發射軌道
	var gp := [Vector2(G.FX1 - 3.0, 418.0), Vector2(G.FX1 - 25.0, 470.0),
		Vector2(G.FX1 - 53.0, 510.0), Vector2(G.FX1 - 69.0, 540.0)]
	for i in gp.size() - 1:
		_wall(gp[i], gp[i + 1], 4.0, 0.45)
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
