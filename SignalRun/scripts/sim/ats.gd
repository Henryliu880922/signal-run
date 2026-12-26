class_name Ats
extends RefCounted
## 列車自動停止裝置：持續計算號誌允許的最高速度，超過就緊急煞車到停止。
## 超過路線或彎道限速時先提醒，一段時間內沒減速，就自動煞到限速以下。

signal tripped
signal slowdown_started

const YELLOW_KMH := 45.0
## 計算煞車距離時用的保守減速度，雨天和下坡也煞得住。
const PLANNED_BRAKE_KMHS := 2.0
## 紅燈前預留的距離。
const RED_MARGIN_M := 20.0
const WARNING_MARGIN_KMH := 5.0
## 到車檔前最多能剩下的時速。
const BUFFER_KMH := 10.0
## 超速後給玩家自己減速的時間。
const OVERSPEED_GRACE_S := 3.0

## 目前號誌允許的最高時速，INF 代表沒有限制。
var ceiling_kmh := INF
var is_warning := false
var is_tripped := false
var trip_count := 0
var is_slowing := false

var _overspeed_s := 0.0


## buffer_m 是鐵軌盡頭車檔的位置，回廠時才需要防護。
func update(train: TrainSim, signals: SignalSystem, buffer_m := INF) -> void:
	# 倒車是遠離前方號誌，不受它限制。
	ceiling_kmh = INF if train.is_reversing() else minf(_ceiling(train.position_m, signals), _braking_curve(buffer_m - train.position_m, BUFFER_KMH))
	var speed := train.speed_mps / TrainSim.KMH
	is_warning = not is_tripped and speed > 0.0 and speed > ceiling_kmh - WARNING_MARGIN_KMH
	if not is_tripped and speed > ceiling_kmh:
		is_tripped = true
		is_warning = false
		trip_count += 1
		train.emergency_override = true
		tripped.emit()


func update_overspeed(train: TrainSim, is_overspeed: bool, limit_kmh: float, delta: float) -> void:
	_overspeed_s = _overspeed_s + delta if is_overspeed else 0.0
	if is_slowing:
		is_slowing = train.speed_mps / TrainSim.KMH > limit_kmh
	elif _overspeed_s >= OVERSPEED_GRACE_S and not is_tripped:
		is_slowing = true
		slowdown_started.emit()
	train.slowdown_override = is_slowing


func can_reset(train: TrainSim) -> bool:
	return is_tripped and train.is_stopped() and train.notch < 0


func reset(train: TrainSim) -> void:
	if can_reset(train):
		is_tripped = false
		train.emergency_override = false


func _ceiling(front_m: float, signals: SignalSystem) -> float:
	var ceiling := INF
	var next := signals.next_index(front_m)
	if next == -1:
		return ceiling
	# 下一架是紅燈，表示現在這個區間是看著黃燈進來的。
	if signals.aspects[next] == SignalSystem.Aspect.RED:
		ceiling = YELLOW_KMH
	for i in range(next, signals.positions.size()):
		var distance := signals.positions[i] - front_m
		match signals.aspects[i]:
			SignalSystem.Aspect.RED:
				return minf(ceiling, _braking_curve(distance - RED_MARGIN_M, 0.0))
			SignalSystem.Aspect.YELLOW:
				ceiling = minf(ceiling, _braking_curve(distance, YELLOW_KMH))
	return ceiling


## 在 distance 公尺內要降到 end_kmh，現在最多能開多快。
func _braking_curve(distance: float, end_kmh: float) -> float:
	var brake := PLANNED_BRAKE_KMHS * TrainSim.KMH
	var end_speed := end_kmh * TrainSim.KMH
	return sqrt(end_speed * end_speed + 2.0 * brake * maxf(distance, 0.0)) / TrainSim.KMH
