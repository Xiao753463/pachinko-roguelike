extends RefCounted

# =====================================================================
# 零件資料庫（資料驅動，新增零件只要在這裡加一筆）
#
# 分層：
#   上層（L_TOP   ）＝輔助圖層：不碰撞，磁力／聚光燈強化中層
#   中層（L_MID   ）＝碰撞圖層：唯一會跟彈珠實體碰撞的圖層
#   下層（L_BOTTOM）＝經過圖層：彈珠穿過時給加速／倍率／結算洞口
#
# 通用零件系統：每一筆零件都只描述
#   shape  形狀       circle 圓釘｜rect 長條｜poly 多邊形（三角板…）｜arc 弧形板
#                     badge 大靶｜field 場｜zone 洞口帶｜rotor 機械旋轉體
#   w,h    尺寸（格）   r 半徑｜bar_r 桿厚｜poly 輪廓點｜arc 圓弧參數
#   rot    可旋轉角度   bounce 碰撞效果（反彈）
#   eff    行為        得分／連擊／倍率／分裂／傳送／加速／倍率帶／洞口…
# 形狀→碰撞體與外框都交給 PartGeom 算，所以加一筆資料就能多一種零件。
# =====================================================================

const L_BOTTOM := 0
const L_MID := 1
const L_TOP := 2
const G = preload("res://scripts/v4/geom.gd")

const LAYER_NAME := ["下層・經過", "中層・碰撞", "上層・輔助"]
const LAYER_SHORT := ["下", "中", "上"]
const LAYER_COLOR := [Color("#4fd6c0"), Color("#dbe7f5"), Color("#c3a0ff")]

# 分類（給懸浮說明用）
const CAT_FIXED := "固定碰撞件"
const CAT_BUMPER := "主動彈射件"
const CAT_MACHINE := "機械裝置"
const CAT_SCORE := "得分裝置"
const CAT_SPECIAL := "特殊裝置"
const CAT_AUX := "輔助裝置"
const CAT_POCKET := "洞口裝置"
const CAT_FIELD := "經過效果"

const PARTS := {
	# ---------------- 中層：固定碰撞件 ----------------
	"peg": {
		"name": "圓釘", "tag": "釘", "cat": CAT_FIXED, "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 19.0, "bounce": 0.72, "pts": 5, "combo": 1, "eff": "score", "p": 1.0,
		"rarity": "common", "cost": 40,
		"color": Color("#cfe0f2"),
		"desc": "最便宜的固定碰撞件。撞一次 +5 分、連擊 +1，鋪得越密撞得越多。",
	},
	"peg_big": {
		"name": "大圓釘", "tag": "大", "cat": CAT_FIXED, "layer": 1, "w": 1, "h": 1, "shape": "circle",
		"r": 27.0, "bounce": 0.85, "pts": 11, "combo": 1, "eff": "score", "p": 1.0,
		"rarity": "common", "cost": 60,
		"color": Color("#b9cde3"),
		"desc": "又粗又彈。+11 分，反彈強，球路容易被彈歪。",
	},
	"plate": {
		"name": "長條板", "tag": "條", "cat": CAT_FIXED, "layer": 1, "w": 3, "h": 1, "shape": "rect",
		"bar_r": 13.0, "r": 0.0, "bounce": 0.70, "pts": 9, "combo": 1, "eff": "score", "p": 1.0,
		"rarity": "common", "cost": 60,
		"color": Color("#8fd3ff"),
		"desc": "3 格長的平板。+9 分，擋球兼導流，旋轉 90° 就變直板。",
	},
	"wedge": {
		"name": "三角板", "tag": "角", "cat": CAT_FIXED, "layer": 1, "w": 2, "h": 2, "shape": "poly",
		"poly": [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1)],
		"r": 0.0, "bounce": 0.92, "pts": 6, "combo": 1, "eff": "score", "p": 1.0,
		"rarity": "common", "cost": 70,
		"color": Color("#79c8ff"),
		"desc": "2×2 直角三角形。斜邊把球往單一方向帶，旋轉 90° 就能換方向（四面都能放）。",
	},
	"pyramid": {
		"name": "三角尖", "tag": "尖", "cat": CAT_FIXED, "layer": 1, "w": 2, "h": 2, "shape": "poly",
		"poly": [Vector2(0, -1), Vector2(1, 1), Vector2(-1, 1)],
		"r": 0.0, "bounce": 1.0, "pts": 9, "combo": 2, "eff": "score", "p": 1.0,
		"rarity": "rare", "cost": 140,
		"color": Color("#ff9ed8"),
		"desc": "2×2 等腰三角。尖點把球分向左右兩側，連擊 +2，適合擺在球道分流口。",
	},
	"arc_plate": {
		"name": "弧形板", "tag": "弧", "cat": CAT_FIXED, "layer": 1, "w": 2, "h": 2, "shape": "arc",
		"arc": {"r0": 0.52, "r1": 1.0, "deg": 150.0},
		"r": 0.0, "bounce": 0.96, "pts": 8, "combo": 2, "eff": "score", "p": 1.0,
		"rarity": "rare", "cost": 150,
		"color": Color("#9d8bff"),
		"desc": "2×2 圓弧導板。凹面會把球順著弧線甩出去，旋轉就能決定往哪邊掃（四方向皆可）。",
	},

	# ---------------- 中層：主動彈射件 ----------------
	"mushroom": {
		"name": "蘑菇彈擊器", "tag": "菇", "cat": CAT_BUMPER, "layer": 1, "w": 1, "h": 1, "shape": "badge",
		"r": 19.0, "bounce": 0.55, "kick": 430.0, "pts": 6, "combo": 2, "eff": "kick", "p": 1.0,
		"rarity": "rare", "cost": 170,
		"color": Color("#ff6b9d"),
		"desc": "撞到會「彈」：額外推力把球推離圓心，連擊 +2。適合塞在狹縫把球踢回盤面。",
	},
	"spring_kick": {
		"name": "彈簧彈射器", "tag": "彈", "cat": CAT_BUMPER, "layer": 1, "w": 2, "h": 1, "shape": "rect",
		"bar_r": 14.0, "r": 0.0, "bounce": 1.35, "kick": 620.0, "pts": 10, "combo": 1, "eff": "kick", "p": 1.0,
		"rarity": "rare", "cost": 190,
		"color": Color("#ff9f6b"),
		"desc": "2 格彈簧。反彈係數最高、還額外彈射，撞一次就被彈很遠，用來把球送進指定區域。",
	},

	# ---------------- 中層：機械裝置 ----------------
	"rotor": {
		"name": "旋轉靶", "tag": "旋", "cat": CAT_MACHINE, "layer": 1, "w": 3, "h": 1, "shape": "rotor",
		"bar_r": 19.0, "r": 0.0, "bounce": 0.52, "pts": 7, "combo": 2, "eff": "rotor", "p": 1.0,
		"spin": 1.0, "rarity": "rare", "cost": 160,
		"color": Color("#7fd4ff"),
		"desc": "3 格長、持續旋轉的靶（可轉 90° 放直的）。撞到連擊 +2，並把球往切線方向甩出去。",
	},
	"lever": {
		"name": "擺動槓桿", "tag": "擺", "cat": CAT_MACHINE, "layer": 1, "w": 3, "h": 1, "shape": "rotor",
		"bar_r": 13.0, "r": 0.0, "bounce": 0.60, "pts": 9, "combo": 2, "eff": "swing", "p": 1.0,
		"spin": 1.0, "swing_amp": 42.0, "swing_speed": 2.4, "rarity": "epic", "cost": 210,
		"color": Color("#ffd166"),
		"desc": "3 格長、來回擺動的槓桿。擺動時把球掃向兩側，撞到額外彈射並 +9 分。",
	},
	"wheel": {
		"name": "轉盤", "tag": "盤", "cat": CAT_MACHINE, "layer": 1, "w": 2, "h": 2, "shape": "rotor",
		"bar_r": 15.0, "blades": 2, "r": 0.0, "bounce": 0.70, "pts": 8, "combo": 2, "eff": "wheel", "p": 1.0,
		"spin": 1.0, "rarity": "epic", "cost": 200,
		"color": Color("#56d99a"),
		"desc": "2×2 的旋轉圓盤。四片葉輪持續轉，撞到 +8 分、連擊 +2，還會沿切線帶球。",
	},

	# ---------------- 中層：得分裝置 ----------------
	"score_target": {
		"name": "得分靶", "tag": "靶", "cat": CAT_SCORE, "layer": 1, "w": 2, "h": 2, "shape": "badge",
		"r": 38.0, "bounce": 0.62, "pts": 18, "combo": 1, "eff": "score", "p": 1.0,
		"rarity": "rare", "cost": 180,
		"color": Color("#ffb4d1"),
		"desc": "2×2 高分靶。撞一次 +18 分，擺在球路交會處一顆球能打好幾次。",
	},
	"mult_peg": {
		"name": "倍率靶", "tag": "倍", "cat": CAT_SCORE, "layer": 1, "w": 2, "h": 2, "shape": "badge",
		"r": 40.0, "bounce": 0.55, "pts": 3, "combo": 1, "eff": "mult", "p": 1.0,
		"mult_step": 1.18,
		"rarity": "rare", "cost": 180,
		"color": Color("#ffd166"),
		"desc": "2×2 倍率靶。撞到後這顆彈珠總分 ×1.18（同一顆靶對同一顆球只算一次，倍率上限 ×2.2）。",
	},
	"gold_peg": {
		"name": "金幣靶", "tag": "金", "cat": CAT_SCORE, "layer": 1, "w": 2, "h": 1, "shape": "rect",
		"bar_r": 19.0, "r": 0.0, "bounce": 0.62, "pts": 16, "combo": 1, "eff": "score", "p": 1.0,
		"rarity": "epic", "cost": 220,
		"color": Color("#ffe066"),
		"desc": "2 格金幣桿。一次 +16 分，橫擺在球路交會處最好用。",
	},
	"combo_peg": {
		"name": "連擊太陽", "tag": "連", "cat": CAT_SCORE, "layer": 1, "w": 2, "h": 2, "shape": "badge",
		"r": 40.0, "bounce": 0.7, "pts": 5, "combo": 3, "eff": "score", "p": 1.0,
		"rarity": "rare", "cost": 150,
		"color": Color("#ff8fb1"),
		"desc": "2×2 太陽徽章。一撞連擊 +3。連擊倍率是全局的，越早撞到越划算。",
	},

	# ---------------- 中層：特殊裝置 ----------------
	"splitter": {
		"name": "分裂器", "tag": "分", "cat": CAT_SPECIAL, "layer": 1, "w": 2, "h": 2, "shape": "badge",
		"r": 40.0, "bounce": 0.72, "pts": 10, "combo": 1, "eff": "split", "p": 0.6,
		"rarity": "epic", "cost": 260,
		"color": Color("#8ee6c8"),
		"desc": "2×2 分裂器。撞到時 60% 機率分裂出分身球（分身最多再分 2 層，場上最多 6 顆）。",
	},
	"portal": {
		"name": "傳送門", "tag": "門", "cat": CAT_SPECIAL, "layer": 1, "w": 2, "h": 2, "shape": "badge",
		"r": 36.0, "bounce": 0.30, "pts": 12, "combo": 2, "eff": "portal", "p": 1.0,
		"rarity": "legend", "cost": 320,
		"color": Color("#8bd0ff"),
		"desc": "2×2 傳送門。球撞進來會被傳到另一顆傳送門（沒有的話隨機換位），逃離死角最好用。",
	},

	# ---------------- 上層：輔助圖層（不碰撞） ----------------
	"magnet": {
		"name": "磁鐵", "tag": "磁", "cat": CAT_SPECIAL, "layer": 2, "w": 3, "h": 3, "shape": "field",
		"r": 118.0, "bounce": 0.0, "pts": 0, "combo": 0, "eff": "magnet", "p": 1500.0,
		"rarity": "rare", "cost": 200,
		"color": Color("#ff6b9d"),
		"desc": "3×3 引力場（上層，不碰撞）：附近彈珠被持續吸過來，整條球路都會被拉彎。",
	},
	"focus": {
		"name": "聚光燈", "tag": "照", "cat": CAT_AUX, "layer": 2, "w": 3, "h": 3, "shape": "field",
		"r": 0.0, "bounce": 0.0, "pts": 0, "combo": 0, "eff": "focus", "p": 1.8,
		"rarity": "rare", "cost": 220,
		"color": Color("#c3a0ff"),
		"desc": "3×3 光環（上層）：與它重疊的中層零件分數 ×1.8。蓋在得分靶或倍率靶上最強。",
	},

	# ---------------- 下層：經過效果（球穿過就生效） ----------------
	"accel": {
		"name": "加速道", "tag": "速", "cat": CAT_FIELD, "layer": 0, "w": 3, "h": 1, "shape": "field",
		"r": 0.0, "bounce": 0.0, "pts": 0, "combo": 2, "eff": "accel", "p": 1.0,
		"rarity": "common", "cost": 90,
		"color": Color("#63e6ff"),
		"desc": "下層 3 格加速帶。球穿過時往下加速、連擊 +2，把球壓進洞口。",
	},
	"decel": {
		"name": "減速帶", "tag": "緩", "cat": CAT_FIELD, "layer": 0, "w": 3, "h": 1, "shape": "field",
		"r": 0.0, "bounce": 0.0, "pts": 0, "combo": 0, "eff": "decel", "p": 1.0,
		"rarity": "common", "cost": 90,
		"color": Color("#9fb6cc"),
		"desc": "下層 3 格阻力帶。球穿過時速度剩 62%，讓它在這區多撞幾顆釘子。",
	},
	"boost": {
		"name": "倍率帶", "tag": "倍", "cat": CAT_FIELD, "layer": 0, "w": 2, "h": 1, "shape": "field",
		"r": 0.0, "bounce": 0.0, "pts": 0, "combo": 1, "eff": "boost", "p": 1.0,
		"mult_step": 1.10,
		"rarity": "rare", "cost": 170,
		"color": Color("#ffd166"),
		"desc": "下層 2 格倍率帶。球穿過時這顆球的總分 ×1.10（上限 ×2.2），不用撞也會生效。",
	},

	# ---------------- 下層：洞口帶 ----------------
	"hole_1": {
		"name": "獎勵洞", "tag": "獎", "cat": CAT_POCKET, "layer": 0, "w": 2, "h": 1, "shape": "zone",
		"r": 0.0, "bounce": 0.0, "pts": 90, "combo": 0, "eff": "pocket", "p": 1.0,
		"pocket_mult": 1.0,
		"rarity": "common", "cost": 60,
		"color": Color("#4fd6c0"),
		"desc": "2 格寬獎勵洞。球落在這裡額外 +90 分。",
	},
	"hole_copy": {
		"name": "複製洞", "tag": "複", "cat": CAT_POCKET, "layer": 0, "w": 2, "h": 1, "shape": "zone",
		"r": 0.0, "bounce": 0.0, "pts": 60, "combo": 0, "eff": "pocket_copy",
		"pocket_mult": 1.0,
		"rarity": "epic", "cost": 260,
		"color": Color("#8ee6c8"),
		"desc": "2 格寬複製洞。球進洞後複製出一顆分身球重新落下（分身最多 2 層，場上最多 6 顆）。",
	},
	"hole_chain": {
		"name": "連鎖洞", "tag": "鏈", "cat": CAT_POCKET, "layer": 0, "w": 2, "h": 1, "shape": "zone",
		"r": 0.0, "bounce": 0.0, "pts": 140, "combo": 0, "eff": "pocket_chain", "p": 1.0,
		"pocket_mult": 1.5,
		"rarity": "rare", "cost": 180,
		"color": Color("#c3a0ff"),
		"desc": "2 格寬連鎖洞。+140 分、總分 ×1.5，進洞時連擊 +6 繼續滾倍率。",
	},
	"hole_gold": {
		"name": "黃金洞口", "tag": "金洞", "cat": CAT_POCKET, "layer": 0, "w": 3, "h": 1, "shape": "zone",
		"r": 0.0, "bounce": 0.0, "pts": 160, "combo": 0, "eff": "pocket", "p": 1.0,
		"pocket_mult": 2.0,
		"rarity": "legend", "cost": 320,
		"color": Color("#ffc857"),
		"desc": "3 格寬大洞口。球落在這裡：整顆球總分 ×2，再加 160 分。",
	},
}


# ===== 起始流派（三套起始牌庫，之後可由獎勵／商店增減） =====
const SCHOOLS := [
	{
		"id": "nail", "name": "鋼釘流", "tag": "密度",
		"desc": "開局只有 3 顆圓釘、3 顆大圓釘、2 塊三角板：靠最便宜的釘子鋪密度，用碰撞次數換分。",
		"color": Color("#dbe7f5"),
		"deck": [
			"peg", "peg", "peg",
			"peg_big", "peg_big", "peg_big",
			"wedge", "wedge",
		],
	},
	{
		"id": "split", "name": "分裂流", "tag": "增殖",
		"desc": "開局只有 1 顆分裂器＋3 顆圓釘＋1 個蘑菇彈擊器：先把分裂器擺在球路交會處，滾出分身。",
		"color": Color("#8ee6c8"),
		"deck": [
			"splitter",
			"peg", "peg", "peg",
			"mushroom",
		],
	},
	{
		"id": "mult", "name": "倍率流", "tag": "倍數",
		"desc": "開局只有 2 個得分靶＋2 個倍率靶＋3 顆圓釘：每一分都靠倍率放大，零件少但單次很痛。",
		"color": Color("#ffd166"),
		"deck": [
			"score_target", "score_target",
			"mult_peg", "mult_peg",
			"peg", "peg", "peg",
		],
	},
]


static var _scaled: Dictionary = {}


# 零件資料的 w,h 是以「設計格」為單位；實際盤面用 G.GS 倍密度，
# 這裡統一把 w,h 乘上密度，其他模組照舊用 d["w"], d["h"] 就好。
static func def(id: String) -> Dictionary:
	if G.GS <= 1:
		return PARTS.get(id, PARTS["peg"])
	if _scaled.is_empty():
		for k in PARTS.keys():
			var src: Dictionary = PARTS[k]
			var d := src.duplicate(true)
			d["w"] = maxi(1, int(src.get("w", 1)) * G.GS)
			d["h"] = maxi(1, int(src.get("h", 1)) * G.GS)
			_scaled[k] = d
	return _scaled.get(id, _scaled["peg"])


static func layer_of(id: String) -> int:
	return int(def(id)["layer"])


static func pocket_mult(id: String) -> float:
	return float(def(id).get("pocket_mult", 1.0))


static func deck_for(school_id: String) -> Array:
	for s in SCHOOLS:
		if String(s["id"]) == school_id:
			return (s["deck"] as Array).duplicate()
	return (SCHOOLS[0]["deck"] as Array).duplicate()
static func school_def(school_id: String) -> Dictionary:
	for s in SCHOOLS:
		if String(s["id"]) == school_id:
			return s
	return SCHOOLS[0]