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
# v4.57：動物本體的反彈係數全域放大（小豬撞動物彈得更高）；牆壁與底盤不變
# v4.79：資料的 bounce → 彈回高度（落下高度的幾成，落差 500 px 實測），中間線性內插；
# 低於第一點的（吸震墊、長頸鹿……）照比例遞減，高於最後一點的一律用最後一點
const BOUNCE_CURVE := [Vector2(0.55, 0.60), Vector2(0.72, 0.70), Vector2(0.85, 0.95)]
const BOUNCE_FULL := 0.985     # 材質彈性 1.0 時實測的彈回高度（少掉的是空氣阻力）
# 底部終點站每格的基本倍率（v4.56，每關由 game 以關卡種子排列；空陣列＝全部 ×1）
var slot_muls: Array = []
# 被園方封條封住的終點站格子（v4.59，只在魔王關；slot 索引 → true）
var slot_seals: Dictionary = {}
var occ: Array = [{}, {}, {}]
var bodies: Dictionary = {}
var rotors: Array = []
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
	slot_seals.clear()


func alive(p: Dictionary) -> bool:
	return int(p["layer"]) >= 0


func part_count() -> int:
	var n := 0
	for p in parts:
		if alive(p):
			n += 1
	return n


func blocked_cell(cx: int, cy: int) -> bool:
	return G.blocked_cell(cx, cy)


func foot(id: String, rot: int) -> Vector2i:
	# 自由角度：交給 PartGeom 算旋轉後的邊界框
	return PG.foot(DB.def(id), rot)


func cells_free(layer: int, cx: int, cy: int, w: int, h: int, ignore: int = -1, mask: Array = []) -> bool:
	if cx < 0 or cy < 0 or cx + w > G.COLS or cy + h > G.ROWS:
		return false
	var grid: Dictionary = occ[layer]
	# v4.77：mask 有內容就只檢查「實際輪廓蓋到的格子」，斜擺的大型零件不再需要一整塊 8×8 空地
	if not mask.is_empty():
		for o in mask:
			var mx := cx + int((o as Vector2i).x)
			var my := cy + int((o as Vector2i).y)
			if blocked_cell(mx, my):
				return false
			var mk := Vector2i(mx, my)
			if grid.has(mk) and int(grid[mk]) != ignore:
				return false
		return true
	for x in range(cx, cx + w):
		for y in range(cy, cy + h):
			if blocked_cell(x, y):
				return false
			var key := Vector2i(x, y)
			if grid.has(key) and int(grid[key]) != ignore:
				return false
	return true


# 這隻動物能不能放在 (cx, cy)：同一本體 layer 的格子要空，佔格的列也要完全落在牠的區域（空／陸／海）裡。
# v4.54：實體（L_MID）動物不能蓋在園方鐵樁上（鐵樁不能被取代）；光環與穿過型不碰撞，仍可疊在鐵樁上下。
# v4.77：rot 要一起傳進來，斜擺時佔格改用 PG.cell_mask（實際輪廓），w／h 仍用來算邊界框與區域列。
func can_place(id: String, cx: int, cy: int, w: int, h: int, ignore: int = -1, rot: int = 0) -> bool:
	if not DB.region_fits(id, cy, h):
		return false
	var mask := PG.cell_mask(DB.def(id), rot)
	if DB.layer_of(id) == DB.L_MID and seed_in(cx, cy, w, h, mask):
		return false
	return cells_free(DB.layer_of(id), cx, cy, w, h, ignore, mask)


# 這塊格子範圍裡有沒有還沒被撞碎的園方實體物件（鐵樁、v4.59 起也包含電擊柵欄、吸震墊、監視器機身）。
# 只看實體層：穿過型設施（黏鼠板、逆風扇）只擋同一層，由佔格 cells_free 處理。
# v4.77：有 mask 時只看「實際輪廓蓋到的格子」，斜擺的大型零件不會因為邊界框擦到鐵樁就整個放不下。
func seed_in(cx: int, cy: int, w: int, h: int, mask: Array = []) -> bool:
	if not mask.is_empty():
		var cells := {}
		for o in mask:
			cells[Vector2i(cx + int((o as Vector2i).x), cy + int((o as Vector2i).y))] = true
		for p in parts:
			if not (alive(p) and bool(p.get("seed", false)) and int(p["layer"]) == DB.L_MID):
				continue
			for x in range(int(p["cx"]), int(p["cx"]) + int(p["cw"])):
				for y in range(int(p["cy"]), int(p["cy"]) + int(p["ch"])):
					if cells.has(Vector2i(x, y)):
						return true
		return false
	var area := G.cell_rect(cx, cy, w, h)
	for p in parts:
		if alive(p) and bool(p.get("seed", false)) and int(p["layer"]) == DB.L_MID \
				and _overlap(raw_rect_of(p), area):
			return true
	return false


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
		# 旋轉方向＝資料 spin × 位置奇偶（相鄰的機械零件互相反轉）
		"boost": 1.0, "spin": float(d.get("spin", 1.0)) * (1.0 if (cx + cy) % 2 == 0 else -1.0),
	}
	parts.append(p)
	if int(d["layer"]) == DB.L_MID:
		_clear_seeds_at(cx, cy, fp.x, fp.y, PG.cell_mask(DB.def(id), rot))
	_occupy(idx, p)
	if int(d["layer"]) == DB.L_MID:
		_spawn_body(idx)
	recalc_boost()
	return idx


func place_seed(id: String, cx: int, cy: int) -> int:
	# 起始釘子（園方鐵樁）：不佔格線，但 v4.54 起實體動物不能蓋上去（見 can_place），只能撞碎它。
	# 它是「可破壞的釘子」，一般球削 1 點、刀珠削 2 點，耐久歸零就碎掉。
	var d: Dictionary = DB.def(id)
	var idx := parts.size()
	var fp := foot(id, 0)
	var p := {
		"id": id, "idx": idx, "layer": int(d["layer"]), "cx": cx, "cy": cy,
		"cw": fp.x, "ch": fp.y, "rot": 0, "card": -1, "seed": true,
		"boost": 1.0, "spin": 1.0, "hp": PEG_HP, "hp_max": PEG_HP, "hit_t": 0,
	}
	parts.append(p)
	_spawn_body(idx)
	return idx


# 園方設施（v4.59）：跟一般零件一樣佔同一層的格子（夥伴不能蓋），但標成 seed＋hazard：
# 玩家拔不動、轉不動、收不回，換關不回牌庫，群居不算牠。有 hp 的設施可以被撞壞（走 damage_peg）。
func place_hazard(id: String, cx: int, cy: int, rot: int) -> int:
	var d: Dictionary = DB.def(id)
	var fp := foot(id, rot)
	var idx := parts.size()
	var p := {
		"id": id, "idx": idx, "layer": int(d["layer"]), "cx": cx, "cy": cy,
		"cw": fp.x, "ch": fp.y, "rot": rot, "card": -1, "seed": true, "hazard": true,
		"boost": 1.0, "spin": 1.0, "hit_t": 0,
	}
	if d.has("hp"):
		p["hp"] = int(d["hp"])
		p["hp_max"] = int(d["hp"])
	parts.append(p)
	_occupy(idx, p)
	if int(d["layer"]) == DB.L_MID:
		_spawn_body(idx)
	recalc_boost()
	return idx


# 光環型設施（監視器）：資料有 aura_r 的活著零件；機身被撞壞，光環跟著消失
func auras() -> Array:
	var out: Array = []
	for p in parts:
		if alive(p) and float(DB.def(String(p["id"])).get("aura_r", 0.0)) > 0.0:
			out.append(p)
	return out


# 光環半徑（像素）：aura_r 是設計格
static func aura_px(d: Dictionary) -> float:
	return float(d.get("aura_r", 0.0)) * float(G.GS) * G.CELL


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


func _clear_seeds_at(cx: int, cy: int, w: int, h: int, mask: Array = []) -> void:
	if not mask.is_empty():
		# v4.77：斜擺時只清「輪廓真的蓋到」的鐵樁
		var cells := {}
		for o in mask:
			cells[Vector2i(cx + int((o as Vector2i).x), cy + int((o as Vector2i).y))] = true
		for p in parts:
			if not (alive(p) and bool(p.get("seed", false)) and not bool(p.get("hazard", false))):
				continue
			for x in range(int(p["cx"]), int(p["cx"]) + int(p["cw"])):
				for y in range(int(p["cy"]), int(p["cy"]) + int(p["ch"])):
					if cells.has(Vector2i(x, y)):
						remove_idx(int(p["idx"]))
						break
		return
	var area := G.cell_rect(cx, cy, w, h)
	for p in parts:
		# 只清鐵樁；園方設施佔格，can_place 會先擋下，這裡不能把它清掉
		if not alive(p) or not bool(p.get("seed", false)) or bool(p.get("hazard", false)):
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
	if not can_place(String(p["id"]), cx, cy, fp.x, fp.y, idx, rot):
		return false
	_release(idx, p)
	_free_body(idx)
	if layer == DB.L_MID:
		_clear_seeds_at(cx, cy, fp.x, fp.y, PG.cell_mask(DB.def(String(p["id"])), rot))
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
	var mask := PG.cell_mask(DB.def(String(p["id"])), int(p["rot"]))
	if not mask.is_empty():
		for o in mask:
			grid[Vector2i(int(p["cx"]) + int((o as Vector2i).x), int(p["cy"]) + int((o as Vector2i).y))] = idx
		return
	for x in range(int(p["cx"]), int(p["cx"]) + int(p["cw"])):
		for y in range(int(p["cy"]), int(p["cy"]) + int(p["ch"])):
			grid[Vector2i(x, y)] = idx


func _release(idx: int, p: Dictionary) -> void:
	var grid: Dictionary = occ[int(p["layer"])]
	var mask := PG.cell_mask(DB.def(String(p["id"])), int(p["rot"]))
	if not mask.is_empty():
		for o in mask:
			var mk := Vector2i(int(p["cx"]) + int((o as Vector2i).x), int(p["cy"]) + int((o as Vector2i).y))
			if grid.has(mk) and int(grid[mk]) == idx:
				grid.erase(mk)
		return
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


# 資料 bounce 對應的彈回高度比例（見 BOUNCE_CURVE）
static func bounce_height(b: float) -> float:
	var first: Vector2 = BOUNCE_CURVE[0]
	if b <= first.x:
		return first.y * pow(maxf(b, 0.0) / first.x, 2.0)
	for i in range(1, BOUNCE_CURVE.size()):
		var p0: Vector2 = BOUNCE_CURVE[i - 1]
		var p1: Vector2 = BOUNCE_CURVE[i]
		if b <= p1.x:
			return lerpf(p0.y, p1.y, (b - p0.x) / (p1.x - p0.x))
	return float((BOUNCE_CURVE[BOUNCE_CURVE.size() - 1] as Vector2).y)


# 物理材質要填的彈性：彈回高度跟反彈速度的平方成正比
static func bounce_coef(b: float) -> float:
	return clampf(sqrt(bounce_height(b) / BOUNCE_FULL), 0.0, 1.0)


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
		mat.bounce = bounce_coef(float(d["bounce"]))
		mat.friction = 0.06
		rb.physics_material_override = mat
		rb.collision_layer = 2
		rb.collision_mask = 0
		# 葉片長度用資料尺寸的長邊（不隨旋轉後的佔格框變長），
		# 膠囊預設沿 Y 軸，一律轉 90 度改沿本體 X 軸，跟 _draw_rotor_part 畫的葉片同方向
		var blades := int(d.get("blades", 1))
		var long_cells := maxi(int(d["w"]), int(d["h"]))
		for k in blades:
			var csr := CollisionShape2D.new()
			var capr := CapsuleShape2D.new()
			capr.radius = minf(float(d.get("bar_r", 9.0)), 19.5)
			capr.height = maxf(2.0 * capr.radius + 4.0, float(long_cells - 1) * G.CELL + G.CELL * 0.72)
			csr.rotation = PI * 0.5 + PI * float(k) / float(blades)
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
	mat2.bounce = bounce_coef(float(d["bounce"]))
	mat2.friction = 0.04
	sb.physics_material_override = mat2
	if shape == "arc":
		# 弧形板：切成 4 段近似凸的弧形碰撞體，凹面才不會被當成凸包
		for seg in PG.arc_slices(d, rot, 4):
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
	_recalc_flock()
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


# 群居（flock）：盤面上同一種動物越多，每隻的點數越高。
# 放置／移除／移動時（recalc_boost）算一次快取在 flock_add，碰撞時不必重新掃描。
const FLOCK_MAX := 8   # 最多算 8 隻
var region_cache: Dictionary = {}   # v4.67：區域 → 機台上夥伴數（不含鐵樁、園方設施），_recalc_flock 更新


func region_counts() -> Dictionary:
	return region_cache


func _recalc_flock() -> void:
	var count: Dictionary = {}
	var region_n: Dictionary = {}
	region_cache = region_n
	for p in parts:
		if not alive(p) or bool(p.get("seed", false)):
			continue
		var id := String(p["id"])
		count[id] = int(count.get(id, 0)) + 1
		var rd: Dictionary = DB.def(id)
		if not bool(rd.get("wild", false)):
			var rg := String(rd.get("region", ""))
			region_n[rg] = int(region_n.get(rg, 0)) + 1
	for p in parts:
		if not alive(p):
			continue
		var d: Dictionary = DB.def(String(p["id"]))
		# v4.63 地盤（herd_*）：盤面上同區域的夥伴（含自己）達 herd_min 隻，接力改成 herd_combo，差額快取在 combo_add
		if d.has("herd_min"):
			var hn := int(region_n.get(String(d.get("herd_region", d.get("region", ""))), 0))
			if hn >= int(d["herd_min"]):
				p["combo_add"] = int(d.get("herd_combo", d["combo"])) - int(d["combo"])
			else:
				p.erase("combo_add")
		if String(d["eff"]) != "flock":
			p.erase("flock_add")
			continue
		var n := mini(FLOCK_MAX, int(count.get(String(p["id"]), 1)))
		p["flock_add"] = float(d.get("flock_step", 2.0)) * float(n - 1)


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
# 底部終點站第幾格（0..LAND_CELLS-1）
func slot_index(x: float) -> int:
	var w := (G.FX1 - G.FX0) / float(G.LAND_CELLS)
	return clampi(int(floor((x - G.FX0) / w)), 0, G.LAND_CELLS - 1)


# 這個 x 落點的終點站基本倍率（沒被終點站動物蓋住時用）；被封條封住的格子是 0
func slot_mul_at(x: float) -> float:
	var i := slot_index(x)
	if slot_seals.has(i):
		return 0.0
	if i < slot_muls.size():
		return float(slot_muls[i])
	return 1.0


# 這個落點是不是被封條封住、而且沒有終點站動物蓋掉封條（v4.59）
func slot_sealed(x: float) -> bool:
	return slot_seals.has(slot_index(x)) and pocket_at(x).is_empty()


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
	# v4.72：盤面頂端不封頂，圓弧整個搬到盤面上方的「軌道頭部」；
	# 球從洞口（盤面上方約 130px）以拋物線掉進天空區，任何格子都不必禁放。
	_wall(Vector2((G.FX0 - 2.0 + G.RAIL_CH_X + 20.0) * 0.5, G.HEAD_CEIL),
		Vector2(G.RAIL_CH_X + 20.0, G.HEAD_CEIL), 4.0, 0.30)                        # 天花板（v4.72e 拉到 12）
	_wall(Vector2(G.FX0 - 2.0, (G.HEAD_CEIL + G.LAND_Y) * 0.5),
		Vector2(G.FX0 - 2.0, G.LAND_Y), 4.0, 0.40)                                  # 左牆（補到天花板）
	_wall(Vector2(G.FX1 + 2.0, (G.HEAD_CEIL + G.LAND_Y) * 0.5),
		Vector2(G.FX1 + 2.0, G.LAND_Y), 4.0, 0.40)                                  # 右牆（補到天花板）
	_wall(Vector2(G.ARC_CX + G.RAIL_R_IN, (G.ARC_CY + G.RAIL_BOT) * 0.5),
		Vector2(G.ARC_CX + G.RAIL_R_IN, G.RAIL_BOT), 3.5, 0.28)                     # 通道內牆
	_wall(Vector2(G.ARC_CX + G.RAIL_R_OUT, (G.ARC_CY + G.RAIL_BOT) * 0.5),
		Vector2(G.ARC_CX + G.RAIL_R_OUT, G.RAIL_BOT), 3.5, 0.28)                    # 通道外牆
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
