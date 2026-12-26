class_name Crossing
extends RefCounted
## 平交道：列車接近時開始警報，過一會兒放下柵欄，所有列車都通過後才打開。

## 以最高時速 110 計算，約在列車到達前 35 秒開始警報（日本的標準值）。
const WARN_DISTANCE_M := 1070.0
## 警報開始後，柵欄先等一下才放，15 秒時完全放下。
const GATE_DELAY_S := 8.0
const GATE_MOVE_S := 7.0
const RAISE_S := 4.0

var position_m: float
var is_warning := false
## 柵欄放下的程度，0 是全開，1 是完全放下。
var closed := 0.0

var _warned_s := 0.0


func _init(position: float) -> void:
	position_m = position


func update(train: TrainSim, oncoming: OncomingTrain, delta: float) -> void:
	is_warning = _is_player_near(train) or _is_oncoming_near(oncoming)
	if is_warning:
		_warned_s += delta
		if _warned_s > GATE_DELAY_S:
			closed = minf(1.0, closed + delta / GATE_MOVE_S)
	else:
		_warned_s = 0.0
		closed = maxf(0.0, closed - delta / RAISE_S)


func _is_player_near(train: TrainSim) -> bool:
	return train.position_m > position_m - WARN_DISTANCE_M and train.position_m - train.length_m < position_m


func _is_oncoming_near(oncoming: OncomingTrain) -> bool:
	return oncoming.is_present and oncoming.head_m < position_m + WARN_DISTANCE_M and oncoming.tail_m() > position_m
