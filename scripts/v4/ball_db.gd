extends RefCounted

# =====================================================================
# 球種資料庫（資料驅動，新增球種只要在這裡加一筆）
#
# 每顆球除了 v4 的基本物理，還帶一個「球種」：
#   r     半徑（大肥珠特別大，會卡在窄縫限制走位）
#   mass  質量（越大越不容易被彈開）
#   bounce 覆寫物理材質的彈性（大肥珠很悶）
#   eff   行為：oil 沿路留油、fat 巨大化、blade 削路障耐久、spider 可拉蜘蛛絲
#   color 球體顏色、tag 單字標記（畫在 HUD 的球數列上）
# =====================================================================

const BASIC := "basic"
const OIL := "oil"
const FAT := "fat"
const BLADE := "blade"
const SPIDER := "spider"

const SPECIALS := [OIL, FAT, BLADE, SPIDER]

const TYPES := {
	"basic": {
		"name": "基本珠", "tag": "基", "color": Color("#f2f7ff"),
		"r": 25.0, "mass": 0.8, "bounce": 0.0, "eff": "",
		"desc": "標準彈珠。沒有特殊能力，但最穩定。",
	},
	"oil": {
		"name": "油膩珠", "tag": "油", "color": Color("#ffd45e"),
		"r": 25.0, "mass": 0.85, "bounce": 0.0, "eff": "oil",
		"desc": "沿路滴油：油痕讓後面的球更滑（速度 +8%），低機率亂彈一次，踩過就消失。",
	},
	"fat": {
		"name": "大肥珠", "tag": "肥", "color": Color("#ff9ec2"),
		"r": 40.0, "mass": 2.6, "bounce": -0.35, "eff": "fat",
		"desc": "半徑 40 的重球。反彈被吃掉、撞不開，容易卡在窄縫裡限制走位。",
	},
	"blade": {
		"name": "刀珠", "tag": "刀", "color": Color("#9fe8ff"),
		"r": 26.0, "mass": 0.9, "bounce": 0.0, "eff": "blade", "chip": 3,
		"desc": "帶刀輪：撞到路障一次削 3 點耐久（一般球只削 1），路障爆掉還會給分。",
	},
	"spider": {
		"name": "蜘蛛珠", "tag": "蛛", "color": Color("#c9a6ff"),
		"r": 22.0, "mass": 0.7, "bounce": 0.0, "eff": "spider",
		"desc": "飛行中可以指定一次方向，射出蜘蛛絲把球拉過去——救球、改路線用。",
	},
}


static func def(id: String) -> Dictionary:
	return TYPES.get(id, TYPES["basic"])


static func radius(id: String) -> float:
	return float(def(id).get("r", 25.0))


static func eff(id: String) -> String:
	return String(def(id).get("eff", ""))


static func tint(id: String) -> Color:
	return (def(id).get("color", Color("#f2f7ff")) as Color)
