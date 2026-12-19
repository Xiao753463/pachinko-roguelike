extends RefCounted

# =====================================================================
# ScoreManager：連擊、彈珠倍率、事件紀錄（同一投的所有球共用）
#
# 計分公式（可調）：
#   單次碰撞 = round(零件點數(含群居／成長加成) × 聚光燈加成 × 連擊倍率(≤COMBO_CAP) × HIT_SCALE) × 球種 gain_mul
#   落地     = (這顆球的碰撞總和 + 70×(1+0.06×碰撞次數) + 洞口點數)
#              × 彈珠倍率(≤BALL_MULT_CAP) × 洞口倍率 × 球種 settle_mul × 0.45^分裂層數
#   落地公式的唯一實作在 ball_mgr.gd 的 ball_value()。
#
# 防止倍率爆炸：連擊倍率上限、彈珠倍率上限、同一零件對同一顆球只觸發一次。
# =====================================================================

const HIT_SCALE := 2.4
const COMBO_STEP := 0.05
const COMBO_CAP := 2.6
const BALL_MULT_CAP := 2.2

# 每「投」（含所有分裂球）最多計算的碰撞次數，避免分裂流無限滾分
const SHOT_HIT_CAP := 96

var combo := 0
var combo_best := 0
var ball_mult := 1.0
var shot_total := 0.0
var hits_total := 0
var events: Array = []
# 抗爭道具（v4.65）：game._sync_relics() 寫入；沒有道具時等於原本的公式
var combo_cap := COMBO_CAP        # 接力加成上限（抗議大聲公放寬）
var region_pts := {}              # 區域 → 夥伴被撞時本身聲勢 +N（飼料桶、遮陽棚、撈網）


func begin_shot() -> void:
	combo = 0
	ball_mult = 1.0
	shot_total = 0.0
	hits_total = 0
	events.clear()


func combo_mul() -> float:
	return minf(combo_cap, 1.0 + COMBO_STEP * float(combo))


func add_combo(n: int) -> void:
	combo += n
	combo_best = maxi(combo_best, combo)


# 這隻動物目前的點數：資料 pts ＋群居加成（board 算好快取在 flock_add）＋本關成長（grow_add）
static func part_pts(p: Dictionary, d: Dictionary) -> float:
	return float(d["pts"]) + float(p.get("flock_add", 0.0)) + float(p.get("grow_add", 0.0))


# 抗爭道具的區域加成：只給夥伴（鐵樁、設施不算）
func relic_pts(p: Dictionary, d: Dictionary) -> float:
	if region_pts.is_empty() or bool(p.get("seed", false)):
		return 0.0
	return float(region_pts.get(String(d.get("region", "")), 0.0))


func hit(p: Dictionary, d: Dictionary) -> float:
	var gain := roundf((part_pts(p, d) + relic_pts(p, d)) * float(p["boost"]) * combo_mul() * HIT_SCALE)
	hits_total += 1
	add_combo(int(d["combo"]) + int(p.get("combo_add", 0)))
	if events.size() < 400:
		events.append({"id": String(p["id"]), "gain": gain, "combo": combo})
	return gain


func reset_run() -> void:
	combo = 0
	combo_best = 0
	ball_mult = 1.0
	shot_total = 0.0
	hits_total = 0
	events.clear()


# 碰撞計分是否已達本投上限
func hits_capped() -> bool:
	return hits_total >= SHOT_HIT_CAP
