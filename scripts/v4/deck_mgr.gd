extends RefCounted

# =====================================================================
# DeckManager：牌庫（v4.17 起沒有抽牌堆／棄牌堆之分）
#
# 一張卡的生命週期：
#   draw_pile（＝玩家擁有的收藏，全部顯示在下方手牌列）
#     └──放上機台──> 從 draw_pile 移除（這關不能再看到同一張，不會出現第二個分裂器）
#   進新關卡：機台上的零件圖紙回到 draw_pile（跨關不會少牌）
#   商店買牌：直接加進 draw_pile
#
# discard_pile 只為舊介面相容而保留，正常情況永遠是空的。
# =====================================================================

var draw_pile: Array = []
var discard_pile: Array = []
var rng := RandomNumberGenerator.new()


func _init(cards: Array = [], seed_value: int = 0) -> void:
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.seed = Time.get_ticks_usec()
	draw_pile.clear()
	draw_pile.append_array(cards)
	_shuffle(draw_pile)


func draw(n: int) -> Array:
	var hand: Array = []
	for i in n:
		if draw_pile.is_empty():
			_reshuffle()
		if draw_pile.is_empty():
			break
		hand.append(String(draw_pile.pop_back()))
	return hand


func discard(id: String) -> void:
	discard_pile.append(id)


func return_card(id: String) -> void:
	draw_pile.append(id)


func add(cards: Array) -> void:
	for c in cards:
		draw_pile.append(String(c))
	_shuffle(draw_pile)


func remove_one(id: String) -> bool:
	var i := draw_pile.find(id)
	if i < 0:
		i = discard_pile.find(id)
		if i < 0:
			return false
		discard_pile.remove_at(i)
		return true
	draw_pile.remove_at(i)
	return true


func _reshuffle() -> void:
	if discard_pile.is_empty():
		return
	draw_pile.append_array(discard_pile)
	discard_pile.clear()
	_shuffle(draw_pile)


func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func total_cards() -> int:
	return draw_pile.size() + discard_pile.size()
