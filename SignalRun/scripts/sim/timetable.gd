class_name Timetable
extends RefCounted
## 依車種的加速、煞車和最高速度，算出一段路最快要開多久。
## 路線檔裡的時刻是照內建的通勤電車寫的，別種車要多久由這裡換算。

const STEP_M := 10.0
## 調整後的時刻都是這個秒數的倍數。
const ROUND_S := 5.0
## 停車、限速和加速都比極限寬鬆一點，和自動駕駛差不多。
const BRAKE_MPS2 := 0.6
const LIMIT_MARGIN_KMH := 3.0


## 從停妥到停妥要幾秒，不含開關門。
static func run_s(train: Dictionary, route: Route, from_m: float, to_m: float) -> float:
	var length: float = train["cars"] * train["car_length_m"]
	var top: float = train["max_speed_kmh"]
	var count := maxi(2, roundi((to_m - from_m) / STEP_M))
	var step := (to_m - from_m) / count
	var caps := PackedFloat64Array()
	for i in count + 1:
		caps.append((minf(route.limit_at(from_m + i * step, length), top) - LIMIT_MARGIN_KMH) * TrainSim.KMH)
	caps[0] = 0.0
	caps[count] = 0.0
	# 從終點往回推，每個位置最多能開多快才煞得住。
	for i in range(count - 1, -1, -1):
		caps[i] = minf(caps[i], sqrt(caps[i + 1] * caps[i + 1] + 2.0 * BRAKE_MPS2 * step))
	var speed := 0.0
	var total := 0.0
	for i in count:
		var slope := -TrainSim.GRAVITY * route.gradient_at(from_m + (i + 0.5) * step) / 1000.0
		var pull: float = train["max_acceleration_kmhs"] * minf(1.0, train["power_taper_from_kmh"] * TrainSim.KMH / maxf(speed, 0.1))
		var gain: float = (pull - train["running_resistance_kmhs"]) * TrainSim.KMH + slope
		var next := minf(sqrt(maxf(1.0, speed * speed + 2.0 * gain * step)), caps[i + 1])
		total += 2.0 * step / maxf(speed + next, 0.5)
		speed = next
	return total


## 換成 train 這種車的時刻：每一段多花或少花的時間，加到後面每一站。route 是 RoutePlan.route_for 準備好的。
static func fit(route: Dictionary, train: Dictionary, usual: Dictionary) -> Dictionary:
	var fitted := route.duplicate(true)
	var line := Route.new(route)
	var stations: Array = fitted["stations"]
	var late := 0.0
	for i in range(1, stations.size()):
		var from: float = stations[i - 1]["position_m"]
		var to: float = stations[i]["position_m"]
		late += ceilf((run_s(train, line, from, to) - run_s(usual, line, from, to)) / ROUND_S) * ROUND_S
		stations[i]["arrive_s"] += late
		stations[i]["depart_s"] += late
	return fitted
