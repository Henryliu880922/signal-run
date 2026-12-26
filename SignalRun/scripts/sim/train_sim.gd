class_name TrainSim
extends RefCounted
## 列車的加減速計算。位置是車頭在路線上的公尺數，不依賴畫面。

const KMH := 1.0 / 3.6
const GRAVITY := 9.8
const FORWARD := 1
const NEUTRAL := 0
const BACKWARD := -1
## ATS 自動減速時的力道，佔最大常用煞車的比例。
const ATS_SLOWDOWN := 0.6
## 煞車缸的氣壓不會馬上到位：充氣、放氣和緊急煞車時，追上目標的快慢（秒），以及最慢每秒至少變化全壓的多少。
## B7 大約 2 秒到底，緊急煞車比較快，從 B7 全鬆大約 3 秒。
const APPLY_S := 0.75
const RELEASE_S := 1.05
const EMERGENCY_S := 0.45
const LEAST_PER_S := 0.12

var position_m := 0.0
## 不分前後，一律是正數。行駛方向看 direction。
var speed_mps := 0.0
## 方向開關的位置：前進、空檔或後退。
var direction := FORWARD
## 目前的加速度，會逐漸追上把手要求的力道。
var effort_mps2 := 0.0
## 正數是加速 P1 起，0 是惰行，負數是煞車 B1 起，最低一段是緊急煞車。
var notch := 0:
	set(value):
		notch = clampi(value, emergency_notch, power_notches)

## ATS 介入時為 true，不管把手在哪一段都緊急煞車。
var emergency_override := false
## ATS 因超速而自動減速時為 true。
var slowdown_override := false
## 總風缸空氣不夠時為 true，煞車鬆不開。
var is_air_low := false
## 車門沒關好時為 true，不能加速。
var is_power_locked := false
## 架線送來的電有多少，0 是沒電，1 是正常。
var supply_factor := 1.0
## 天氣造成的煞車力倍率，1 是正常。
var brake_factor := 1.0

var power_notches: int
var brake_notches: int
var emergency_notch: int
var length_m: float
var max_speed_mps: float
var max_reverse_mps: float

var _max_accel: float
var _max_brake: float
var _emergency_brake: float
var _taper_from: float
var _resistance: float
var _response: float


func _init(config: Dictionary, weather_brake := 1.0) -> void:
	brake_factor = weather_brake
	power_notches = int(config["power_notches"])
	brake_notches = int(config["brake_notches"])
	emergency_notch = -brake_notches - 1
	length_m = config["cars"] * config["car_length_m"]
	max_speed_mps = config["max_speed_kmh"] * KMH
	max_reverse_mps = config["max_reverse_kmh"] * KMH
	_max_accel = config["max_acceleration_kmhs"] * KMH
	_max_brake = config["max_service_brake_kmhs"] * KMH
	_emergency_brake = config["emergency_brake_kmhs"] * KMH
	_taper_from = config["power_taper_from_kmh"] * KMH
	_resistance = config["running_resistance_kmhs"] * KMH
	_response = config["response_kmhs_per_s"] * KMH
	notch = -brake_notches


func step(delta: float, gradient_permille: float) -> void:
	_follow_target(delta)
	if speed_mps <= 0.0 and effort_mps2 <= 0.0:
		speed_mps = 0.0
		return
	var slope := -GRAVITY * direction * gradient_permille / 1000.0
	var next_speed := maxf(0.0, speed_mps + (effort_mps2 + slope - _resistance) * delta)
	position_m += direction * (speed_mps + next_speed) * 0.5 * delta
	speed_mps = next_speed


## 馬達很快就有力，煞車要等空氣進出煞車缸，所以比較慢。煞車完全鬆開後才會開始加速。
func _follow_target(delta: float) -> void:
	var target := _target_effort()
	if effort_mps2 >= 0.0 and target >= 0.0:
		effort_mps2 = move_toward(effort_mps2, target, _response * delta)
		return
	# 收掉動力和開始煞車同時進行。
	var from := minf(effort_mps2, 0.0)
	var wanted := minf(target, 0.0)
	var follow_s := RELEASE_S if wanted > from else EMERGENCY_S if is_emergency_braking() else APPLY_S
	var pace := maxf(absf(wanted - from) / follow_s, _emergency_brake * brake_factor * LEAST_PER_S)
	effort_mps2 = move_toward(from, wanted, pace * delta)


## 停妥而且把手不在加速段，才能切換方向。
func can_change_direction() -> bool:
	return is_stopped() and notch <= 0


func is_reversing() -> bool:
	return direction == BACKWARD


func is_stopped() -> bool:
	return speed_mps <= 0.0


## 常用煞車拉到底的減速度。
func max_service_brake() -> float:
	return _max_brake * brake_factor


func is_emergency_braking() -> bool:
	return emergency_override or is_air_low or notch == emergency_notch


## 目前加速的力道，0 到 1。
func power_level() -> float:
	return clampf(effort_mps2 / _max_accel, 0.0, 1.0)


## 目前煞車的力道，0 到 1，1 是緊急煞車。
func brake_level() -> float:
	return clampf(-effort_mps2 / (_emergency_brake * brake_factor), 0.0, 1.0)


## 把手或 ATS 要求的煞車力道，0 到 1。
func brake_demand() -> float:
	return clampf(-_target_effort() / (_emergency_brake * brake_factor), 0.0, 1.0)


func _target_effort() -> float:
	if is_emergency_braking():
		return -_emergency_brake * brake_factor
	if slowdown_override:
		return -max_service_brake() * maxf(ATS_SLOWDOWN, float(-notch) / brake_notches)
	if notch < 0:
		return max_service_brake() * notch / brake_notches
	var top_speed := max_reverse_mps if is_reversing() else max_speed_mps
	if notch == 0 or direction == NEUTRAL or is_power_locked or speed_mps >= top_speed:
		return 0.0
	var effort := _max_accel * supply_factor * notch / power_notches
	# 速度越高，馬達能提供的加速越小。
	return effort * minf(1.0, _taper_from / maxf(speed_mps, 0.1))
