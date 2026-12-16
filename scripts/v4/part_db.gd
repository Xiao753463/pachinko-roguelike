extends RefCounted

# =====================================================================
# 零件資料庫（資料驅動，新增零件只要在這裡加一筆）
#
# 三層盤面（對應規格書的上／中／下三區）:
#   L_TOP    上層・輔助區：不碰撞的「場」。彈珠通過時改變狀態
#                        （加速／減速／磁力吸引），或強化中層零件（聚光燈）。
#   L_MID    中層・碰撞區：真的會被彈珠撞到的釘子、彈力釘、旋轉葉片、
#                        倍率釘、分裂器。分數與連擊主要來源。
#   L_BOTTOM 下層・結算區：洞口帶。彈珠落在哪個 x，就吃那個洞口的點數與倍率。
#
# 同層互卡（同一格只能放一個），跨層可疊；上層壓在中層上就是「強化」，
# 中層壓在下層上就是「把球導進洞口」——這是本作主要的空間策略。
# =====================================================================

const L_BOTTOM := 0
const L_MID := 1
const L_TOP := 2

const LAYER_NAME := ["下層", "中層", "上層"]
const LAYER_SHORT := ["下", "中", "上"]
const LAYER_COLOR := [Color("#4fd6c0"), Color("#dbe7f5"), Color("#c3a0ff")]

# 形狀：circle 圓釘｜rotor 旋轉體｜zone 洞口帶｜field 場
const PARTS := {
	# ---------------- 中層：碰撞區 ----------------
	"peg": {
		"name": "釘子", "tag": "釘", "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 19.0, "bounce": 0.72, "pts": 5, "combo": 1, "eff": "", "p": 1.0,
		"rarity": "common", "cost": 40,
		"color": Color("#cfe0f2"),
		"desc": "基本釘。撞一次 +5 分、連擊 +1。鋪得越密，彈珠撞得越多。",
	},
	"peg_big": {
		"name": "大釘", "tag": "大", "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 27.0, "bounce": 0.85, "pts": 11, "combo": 1, "eff": "", "p": 1.0,
		"rarity": "common", "cost": 60,
		"color": Color("#b9cde3"),
		"desc": "又粗又彈。+11 分，反彈強，球路容易亂跳。",
	},
	"spring": {
		"name": "彈力桿", "tag": "彈", "layer": 1, "w": 2, "h": 1, "shape": "bar",
		"bar_r": 19.0, "r": 0.0, "bounce": 1.35, "pts": 10, "combo": 1, "eff": "", "p": 1.0,
		"rarity": "common", "cost": 70,
		"color": Color("#ff9f6b"),
		"desc": "2 格長的彈力桿。+10 分，撞到會被彈很遠，用來把球送進指定區域。",
	},
	"rotor": {
		"name": "旋轉葉片", "tag": "旋", "layer": 1, "w": 3, "h": 1, "shape": "rotor",
		"bar_r": 19.0, "r": 0.0, "bounce": 0.52, "pts": 7, "combo": 2, "eff": "rotor", "p": 1.0,
		"rarity": "rare", "cost": 160,
		"color": Color("#7fd4ff"),
		"desc": "3 格長的葉片會持續旋轉（可轉 90° 放直的）。撞到時連擊 +2，還會把球往切線方向甩出去。",
	},
	"mult_peg": {
		"name": "倍率釘", "tag": "倍", "layer": 1, "w": 2, "h": 2, "shape": "badge",
		"r": 40.0, "bounce": 0.55, "pts": 3, "combo": 1, "eff": "mult", "p": 1.0,
		"mult_step": 1.18,
		"rarity": "rare", "cost": 180,
		"color": Color("#ffd166"),
		"desc": "2×2 的大徽章。撞到時這顆彈珠的總分倍率 ×1.18（同一顆對同一顆球只算一次，最高 ×2.2）。",
	},
	"gold_peg": {
		"name": "黃金桿", "tag": "金", "layer": 1, "w": 2, "h": 1, "shape": "bar",
		"bar_r": 19.0, "r": 0.0, "bounce": 0.62, "pts": 16, "combo": 1, "eff": "", "p": 1.0,
		"rarity": "epic", "cost": 220,
		"color": Color("#ffe066"),
		"desc": "一次 +16 分。橫著擺在球路交會處，一顆球可以撞好幾次。",
	},
	"combo_peg": {
		"name": "連擊太陽", "tag": "連", "layer": 1, "w": 2, "h": 2, "shape": "badge",
		"r": 40.0, "bounce": 0.7, "pts": 5, "combo": 3, "eff": "", "p": 1.0,
		"rarity": "rare", "cost": 150,
		"color": Color("#ff8fb1"),
		"desc": "2×2 的太陽徽章。一撞連擊 +3。連擊倍率是全局的，越早撞到越划算。",
	},
	"splitter": {
		"name": "分裂星", "tag": "分", "layer": 1, "w": 2, "h": 2, "shape": "badge",
		"r": 40.0, "bounce": 0.72, "pts": 10, "combo": 1, "eff": "split", "p": 0.6,
		"rarity": "epic", "cost": 260,
		"color": Color("#8ee6c8"),
		"desc": "2×2 的星芒。撞到時 60% 機率分裂出一顆分身球（每投最多 +2 顆，場上最多 6 顆）。",
	},

	"wedge": {
		"name": "三角斜板", "tag": "斜", "layer": 1, "w": 2, "h": 2, "shape": "tri",
		"tri": "right", "r": 0.0, "bounce": 0.92, "pts": 6, "combo": 1, "eff": "", "p": 1.0,
		"rarity": "common", "cost": 70,
		"color": Color("#79c8ff"),
		"desc": "2×2 直角三角形。斜邊把球往單一方向帶；旋轉 90° 就能換方向（四面都能放）。",
	},
	"pyramid": {
		"name": "三角尖", "tag": "尖", "layer": 1, "w": 2, "h": 2, "shape": "tri",
		"tri": "iso", "r": 0.0, "bounce": 1.0, "pts": 9, "combo": 2, "eff": "", "p": 1.0,
		"rarity": "rare", "cost": 140,
		"color": Color("#ff9ed8"),
		"desc": "2×2 等腰三角。尖點把球分向左右兩側，連擊 +2，適合擺在球道分流口。",
	},

	# ---------------- 下層：結算洞口 ----------------
	"hole_1": {
		"name": "普通洞口", "tag": "洞", "layer": 0, "w": 2, "h": 1, "shape": "zone",
		"r": 0.0, "bounce": 0.0, "pts": 90, "combo": 0, "eff": "pocket", "p": 1.0,
		"pocket_mult": 1.0,
		"rarity": "common", "cost": 60,
		"color": Color("#4fd6c0"),
		"desc": "2 格寬。球落在這裡額外 +90 分，倍率 ×1。",
	},
	"hole_gold": {
		"name": "黃金洞口", "tag": "金洞", "layer": 0, "w": 3, "h": 1, "shape": "zone",
		"r": 0.0, "bounce": 0.0, "pts": 160, "combo": 0, "eff": "pocket", "p": 1.0,
		"pocket_mult": 2.0,
		"rarity": "legend", "cost": 320,
		"color": Color("#ffc857"),
		"desc": "3 格寬的大洞口，很難錯過。球落在這裡：整顆球總分 ×2，再加 160 分。",
	},
	"hole_chain": {
		"name": "連鎖洞口", "tag": "鏈", "layer": 0, "w": 2, "h": 1, "shape": "zone",
		"r": 0.0, "bounce": 0.0, "pts": 140, "combo": 0, "eff": "pocket", "p": 1.0,
		"pocket_mult": 1.5,
		"rarity": "rare", "cost": 180,
		"color": Color("#c3a0ff"),
		"desc": "2 格寬。+140 分、總分 ×1.5，適合把球導進來收尾。",
	},

	# ---------------- 上層：輔助場 ----------------
	"magnet": {
		"name": "磁鐵", "tag": "磁", "layer": 2, "w": 3, "h": 3, "shape": "field",
		"r": 118.0, "bounce": 0.0, "pts": 0, "combo": 0, "eff": "magnet", "p": 1500.0,
		"rarity": "rare", "cost": 200,
		"color": Color("#ff6b9d"),
		"desc": "3×3 的大引力場：附近彈珠會被持續吸過來，整條球路都會被拉彎。",
	},
	"accel": {
		"name": "加速道", "tag": "速", "layer": 2, "w": 3, "h": 1, "shape": "field",
		"r": 0.0, "bounce": 0.0, "pts": 0, "combo": 0, "eff": "accel", "p": 1.0,
		"rarity": "common", "cost": 90,
		"color": Color("#63e6ff"),
		"desc": "3 格長的加速軌。球經過時往下加速、連擊 +2。用它把球壓進下層的洞口。",
	},
	"decel": {
		"name": "減速帶", "tag": "緩", "layer": 2, "w": 3, "h": 1, "shape": "field",
		"r": 0.0, "bounce": 0.0, "pts": 0, "combo": 0, "eff": "decel", "p": 1.0,
		"rarity": "common", "cost": 90,
		"color": Color("#9fb6cc"),
		"desc": "3 格長的阻力帶。球經過時速度剩 62%，讓它在這個區域多撞幾顆釘子。",
	},
	"focus": {
		"name": "聚光燈", "tag": "照", "layer": 2, "w": 3, "h": 3, "shape": "field",
		"r": 0.0, "bounce": 0.0, "pts": 0, "combo": 0, "eff": "focus", "p": 1.8,
		"rarity": "rare", "cost": 220,
		"color": Color("#c3a0ff"),
		"desc": "3×3 的光圈。與它重疊的中層零件分數變 ×1.8。蓋在黃金桿或倍率釘上最強。",
	},
}


# ===== 起始流派（三套起始牌庫，之後可由獎勵／商店增減） =====
const SCHOOLS := [
	{
		"id": "nail", "name": "釘子流", "tag": "密度",
		"desc": "牌庫以釘子為主，用密度換碰撞次數，靠連擊倍率慢慢滾大。",
		"color": Color("#dbe7f5"),
		"deck": [
			"peg", "peg", "peg", "peg", "peg", "peg", "peg", "peg", "peg",
			"peg_big", "peg_big", "peg_big",
			"spring", "spring",
			"combo_peg", "combo_peg",
			"mult_peg", "mult_peg",
			"focus", "focus",
			"hole_1", "hole_1", "wedge",
		],
	},
	{
		"id": "split", "name": "分裂流", "tag": "增殖",
		"desc": "分裂星＋加速道把球灌滿盤面，用分身球製造大量碰撞事件。",
		"color": Color("#8ee6c8"),
		"deck": [
			"splitter", "splitter", "splitter", "splitter", "splitter",
			"peg", "peg", "peg", "peg",
			"spring", "spring",
			"accel", "accel",
			"magnet", "pyramid",
			"gold_peg",
			"hole_1", "hole_1", "wedge",
		],
	},
	{
		"id": "mult", "name": "倍率流", "tag": "倍數",
		"desc": "撞得不多，但每一分都被放大：倍率釘疊倍率，聚光燈再加乘。",
		"color": Color("#ffd166"),
		"deck": [
			"mult_peg", "mult_peg", "mult_peg", "mult_peg", "mult_peg",
			"gold_peg", "gold_peg",
			"focus", "focus", "focus",
			"magnet", "magnet",
			"peg", "peg", "peg", "pyramid", "pyramid",
			"hole_gold", "hole_gold", "wedge",
		],
	},
]


static func def(id: String) -> Dictionary:
	return PARTS.get(id, PARTS["peg"])


static func layer_of(id: String) -> int:
	return int(def(id)["layer"])


static func pocket_mult(id: String) -> float:
	return float(def(id).get("pocket_mult", 1.0))


static func deck_for(school_id: String) -> Array:
	for s in SCHOOLS:
		if String(s["id"]) == school_id:
			var out: Array = []
			out.append_array(s["deck"])
			return out
	var fallback: Array = []
	fallback.append_array(SCHOOLS[0]["deck"])
	return fallback


static func school_def(school_id: String) -> Dictionary:
	for s in SCHOOLS:
		if String(s["id"]) == school_id:
			return s
	return SCHOOLS[0]
