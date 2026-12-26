class_name SignalSystem
extends RefCounted
## 依前車佔用的閉塞區間和臨時紅燈，決定每架號誌的燈號。

enum Aspect { GREEN, YELLOW, RED }

## 最後一個區間在終點停車位置再往前這麼遠結束。
const END_MARGIN_M := 30.0

var positions: Array[float] = []
var aspects: Array[Aspect] = []

var _end_m: float


func _init(signal_positions: Array, route_length_m: float) -> void:
	_end_m = route_length_m + END_MARGIN_M
	for position: float in signal_positions:
		positions.append(position)
		aspects.append(Aspect.GREEN)


## held 是臨時顯示紅燈的號誌編號，cautioned 是暫時顯示黃燈的。
func update(front: FrontTrain, held: Array = [], cautioned: Array = []) -> void:
	for i in range(positions.size() - 1, -1, -1):
		var block_end := positions[i + 1] if i + 1 < positions.size() else _end_m
		var is_occupied := front.is_present and front.position_m > positions[i] and front.tail_m() < block_end
		if is_occupied or held.has(i):
			aspects[i] = Aspect.RED
		elif cautioned.has(i) or (i + 1 < positions.size() and aspects[i + 1] == Aspect.RED):
			aspects[i] = Aspect.YELLOW
		else:
			aspects[i] = Aspect.GREEN


## 前方第一架號誌的編號，沒有則回傳 -1。
func next_index(front_m: float) -> int:
	for i in positions.size():
		if positions[i] > front_m:
			return i
	return -1
