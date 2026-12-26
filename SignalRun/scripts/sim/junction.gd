class_name Junction
extends RefCounted
## 沿線道路和平交道道路的十字路口，兩邊輪流放行。

enum Road { SIDE, CROSS }

## 沿線道路車多，綠燈比較久。
const GREEN_S: Array[float] = [16.0, 9.0]
## 換邊時兩邊都先停，讓路口裡的車開走。
const CLEAR_S := 3.0
## 路口中心到停止線的距離。
const HALF_M := 4.4

var position_m: float
## 路口裡有沒有這條路的車，由兩邊的車流各自更新。
var is_occupied: Array[bool] = [false, false]

var _green := Road.SIDE
var _time_s := 0.0


func _init(position: float) -> void:
	position_m = position


func update(delta: float) -> void:
	_time_s += delta
	if _time_s >= GREEN_S[_green] + CLEAR_S:
		_time_s = 0.0
		_green = Road.CROSS if _green == Road.SIDE else Road.SIDE


func may_enter(road: Road) -> bool:
	return road == _green and _time_s < GREEN_S[_green] and not is_occupied[1 - road]
