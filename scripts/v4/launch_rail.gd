extends RefCounted
# v6.2 夜市彈珠台「貼軌」發射軌道的幾何與貼軌參數
#
# 球心線＝ ① 右側發射道（直線，x=RAIL_CH_X，y 由 LAUNCH_Y 往上到 ARC_CY）
#          ＋② 上方橢圓拱門（中心 (ARC_CX,ARC_CY)、半寬 RAIL_A、高 RAIL_B、180°）
# 球在軌上時「位置被約束在這條線上、速度只沿切線」，重力只透過切線分量作用，
# 所以爬拱門會自然減速；當 v²/ρ < g·n̂（貼不住外框內壁）或走到左端出口，才切回自由落體。
#
# 貼壁判準：ρ＝該點的曲率半徑，n̂＝重力方向在外框內法線上的分量（拱頂 1、兩端 0）。
# 拱門用 256 段取樣算弧長，畫面上用 64 段畫（每 90° 32 段，符合平滑度要求）。

const G = preload("res://scripts/v4/geom.gd")

const SEGS_DRAW := 64
const SAMPLES := 256

var _cum := PackedFloat64Array()   # 拱門從 t=0 起算的弧長
var _arc_len := 0.0
var _lane_len := 0.0
var total := 0.0
var grav := 980.0 * G.BALL_GRAVITY   # 球實際感受到的重力（px/s²）


func _init() -> void:
	_lane_len = absf(G.LAUNCH_Y - G.ARC_CY)
	var prev := _ell(0.0)
	_cum.append(0.0)
	var acc := 0.0
	for i in range(1, SAMPLES + 1):
		var p := _ell(PI * float(i) / float(SAMPLES))
		acc += p.distance_to(prev)
		prev = p
		_cum.append(acc)
	_arc_len = acc
	total = _lane_len + _arc_len


func _ell(t: float) -> Vector2:
	return Vector2(G.ARC_CX + G.RAIL_A * cos(t), G.ARC_CY - G.RAIL_B * sin(t))


# 球心線上的點（s＝沿軌距離，0＝拉把、total＝左端出口）
func pos_at(s: float) -> Vector2:
	if s <= _lane_len:
		return Vector2(G.RAIL_CH_X, G.LAUNCH_Y - maxf(s, 0.0))
	var u := clampf(s - _lane_len, 0.0, _arc_len)
	var i := _find(u)
	var seg_len := _cum[i + 1] - _cum[i]
	var f := 0.0 if seg_len <= 0.0001 else (u - _cum[i]) / seg_len
	var t := PI * (float(i) + f) / float(SAMPLES)
	return _ell(t)


# 該點的 {pos, tan, rho, nh}：tan＝往拱門方向的單位切線；rho＝曲率半徑（直線＝0）；nh＝重力在內法線上的分量
func frame_at(s: float) -> Dictionary:
	if s <= _lane_len:
		return {"pos": pos_at(s), "tan": Vector2(0, -1), "rho": 0.0, "nh": 0.0}
	var u := clampf(s - _lane_len, 0.0, _arc_len)
	var i := _find(u)
	var seg_len := _cum[i + 1] - _cum[i]
	var f := 0.0 if seg_len <= 0.0001 else (u - _cum[i]) / seg_len
	var t := PI * (float(i) + f) / float(SAMPLES)
	var st := sin(t)
	var ct := cos(t)
	var tan := Vector2(-G.RAIL_A * st, -G.RAIL_B * ct).normalized()
	var rho := pow(G.RAIL_A * G.RAIL_A * st * st + G.RAIL_B * G.RAIL_B * ct * ct, 1.5) / (G.RAIL_A * G.RAIL_B)
	return {"pos": _ell(t), "tan": tan, "rho": rho, "nh": absf(st)}


func _find(u: float) -> int:
	var lo := 0
	var hi := SAMPLES - 1
	while lo < hi:
		var mid := int((lo + hi) / 2)
		if _cum[mid + 1] < u:
			lo = mid + 1
		else:
			hi = mid
	return lo


# 畫面用：拱門球心線的取樣點
func arc_points(n: int) -> Array:
	var out: Array = []
	for i in n + 1:
		out.append(_ell(PI * float(i) / float(n)))
	return out
