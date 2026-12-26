class_name Score
extends RefCounted
## 100 分制的評分：從滿分開始，依項目扣分。每一項最多扣到該項的配分。

signal deducted(points: int, reason: String)

enum Item { TIME, STOP, SMOOTH, SAFETY }

const NAMES := {
	Item.TIME: "準點",
	Item.STOP: "停車位置",
	Item.SMOOTH: "平穩服務",
	Item.SAFETY: "安全",
}
const FULL := { Item.TIME: 30, Item.STOP: 30, Item.SMOOTH: 20, Item.SAFETY: 20 }
const MAX_POINTS := 100

const ON_TIME_S := 15.0
const LATE_STEP_S := 5.0
const STOP_PERFECT_M := 0.5
const STOP_ZERO_M := 3.0
const ROUGH_POINTS := 4
const SERVICE_POINTS := 5
const SIGNAL_TRIP_POINTS := 10
const OVERSPEED_POINTS := 5

var _lost := { Item.TIME: 0, Item.STOP: 0, Item.SMOOTH: 0, Item.SAFETY: 0 }
## 準點和停車位置的配分，平均分給每個要停的車站。
var _per_station: int
## 結算之後就不再扣分。
var is_locked := false


func _init(station_count: int) -> void:
	_per_station = floori(float(FULL[Item.STOP]) / station_count)


func total() -> int:
	var points := 0
	for item: Item in FULL:
		points += points_of(item)
	return points


func points_of(item: Item) -> int:
	return FULL[item] - _lost[item]


func add_station(stopped: bool, error_m: float, late_s: float) -> void:
	if not stopped:
		_deduct(Item.STOP, _per_station, "沒有停在車站")
		_deduct(Item.TIME, _per_station, "沒有停在車站")
		return
	var miss := inverse_lerp(STOP_PERFECT_M, STOP_ZERO_M, absf(error_m))
	_deduct(Item.STOP, roundi(clampf(miss, 0.0, 1.0) * _per_station), "停車位置有誤差")
	var steps := ceili(maxf(0.0, absf(late_s) - ON_TIME_S) / LATE_STEP_S)
	_deduct(Item.TIME, mini(steps, _per_station), "沒有準點")


func add_rough(reason: String) -> void:
	_deduct(Item.SMOOTH, ROUGH_POINTS, reason)


## 乘客沒有上下完，或根本沒開門。
func add_poor_service(reason: String) -> void:
	_deduct(Item.SMOOTH, SERVICE_POINTS, reason)


func add_signal_trip() -> void:
	_deduct(Item.SAFETY, SIGNAL_TRIP_POINTS, "ATS 緊急煞車")


func add_overspeed() -> void:
	_deduct(Item.SAFETY, OVERSPEED_POINTS, "超速，ATS 自動減速")


func _deduct(item: Item, points: int, reason: String) -> void:
	var actual := mini(points, points_of(item))
	if actual <= 0 or is_locked:
		return
	_lost[item] += actual
	deducted.emit(actual, reason)
