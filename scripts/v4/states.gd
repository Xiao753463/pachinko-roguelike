extends RefCounted

# =====================================================================
# v6.0 小豬狀態系統：已全部下線（保留檔案與 API，讓呼叫端不必大改）
#
#   移除的四種狀態＋一種外觀狀態：
#     slime 黏液｜wet 濕透｜fishy 魚腥｜volt 帶電｜heavy 超重
#   理由：一顆球身上掛五種顏色，玩家要記的東西太多。v6.0 之後
#   「球身上只剩刺的數量」，其餘效果一律撞到的當下算完（不留計時器）。
#
#   現在 has() 恆為 false、add() 恆為 false，所以所有舊分支都不會觸發；
#   重力與質量固定回基準值，小豬的外觀也不再放大。
# =====================================================================

const G = preload("res://scripts/v4/geom.gd")
const BASE_MASS := 0.70    # 跟 ball_mgr.BALL_MASS 同值

const KIND := []
const NAME := {}
const COLOR := {}
const LIFE := {}
const WET_GRAV := 1.0
const SLIME_SLOW := 0.62   # 蝸牛／黏鼠板的減速倍率（純物理，不再是狀態）
const HEAVY_MASS := 1.0
const HEAVY_LOOK := 1.0


static func add(_b: Node, _kind: String, _t: float = -1.0) -> bool:
	return false


# 重力與質量固定回基準值（逆風扇結束時也會呼叫這裡還原）
static func apply_physics(b: RigidBody2D) -> void:
	b.mass = BASE_MASS
	if not b.has_meta("fan_left"):
		b.gravity_scale = G.BALL_GRAVITY


static func has(_b: Node, _kind: String) -> bool:
	return false


static func clear(_b: Node, _kind: String) -> void:
	pass


static func refresh(_b: Node, _kind: String) -> void:
	pass


static func list_of(_b: Node) -> Array:
	return []


static func tick(_b: Node, _delta: float) -> void:
	pass


static func look_scale(_b: Node) -> float:
	return 1.0


static func draw(_ci: CanvasItem, _at: Vector2, _r: float, _b: Node, _t: float) -> void:
	pass
