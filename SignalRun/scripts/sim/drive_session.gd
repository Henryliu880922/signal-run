class_name DriveSession
extends RefCounted
## 一局試開：推進時間、判斷到站和終點。

signal station_reached(result: Dictionary)
signal finished
## 開回機廠停好了。
signal yard_reached
## 撞上鐵軌盡頭的車檔。
signal buffer_hit

## 停在目標前後這個距離內才算到站，差更多就要前進或倒車修正。
const STOP_WINDOW_M := 3.0
## 停妥這麼久才確認到站。
const STOP_CONFIRM_S := 1.0
## 超過停車位置這麼遠，就算沒有停這一站。
const MISSED_M := 80.0
## 最多能從起點往後退這麼遠。
const BACK_LIMIT_M := 20.0
## 闖出發號誌後，至少要等這麼久才會轉綠燈。
const DENIED_S := 20.0
## 超過限速這麼多才算超速，避免數字在邊緣閃爍。
const OVERSPEED_MARGIN_KMH := 0.5
## 用這一段以上的煞車停下，乘客會覺得晃。
const ROUGH_STOP_NOTCH := -5

var train: TrainSim
var route: Route
var signals: SignalSystem
var ats := Ats.new()
var front_train: FrontTrain
var score: Score
var platform: PlatformStop
var oncoming: OncomingTrain
var crossings: Array[Crossing] = []
var power: PowerSupply
## 隨機紅燈，只有「暢通」才有，其他路況是 null。
var holds: SignalHolds
## ATS 緊急煞車達到這個次數就失敗。
var max_trips := 3
var faults := Faults.new()
var is_failed := false
## 時刻表的秒數，全程的起站發車時是 0。
var elapsed_s := 0.0
var departed := false
var is_finished := false
## 結算後按「繼續」：可以照樣開車，但不再計分，也不會再結算。
var is_free := false
var next_station: int
var results: Array[Dictionary] = []

## 依車站順序排列，空的代表照原本的時刻。
var _arrive_overrides: Array
## 從機廠開出來的，要先到起站載客。
var is_from_yard := false
var _is_yard_reached := false
var _is_emergency := false
var _random := RandomNumberGenerator.new()
var _stopped_s := 0.0
## 列車目前停靠的車站，-1 代表不在月台。
var platform_station := -1
## 還沒轉綠燈就離站時，出發號誌維持紅燈到這個時間。
var _denied_until_s := -INF


func _init(train_config: Dictionary, route_config: Dictionary, brake_factor := 1.0, traffic: Dictionary = {}, random_seed := -1, period: Dictionary = ServicePeriod.OFF_PEAK, from_yard := false) -> void:
	var random := _random
	if random_seed >= 0:
		random.seed = random_seed
	train = TrainSim.new(train_config, brake_factor)
	route = Route.new(route_config)
	var start: Dictionary = route.stations[route.first_station]
	train.position_m = start["position_m"]
	elapsed_s = start["depart_s"]
	next_station = route.first_station + 1
	power = PowerSupply.new(route.substations, train_config["empty_tons"])
	signals = SignalSystem.new(route_config["signals_m"], route.length_m)
	front_train = FrontTrain.new(traffic.get("front_train", {}))
	_arrive_overrides = traffic.get("arrive_s", [])
	if traffic.get("random_signals", false):
		holds = SignalHolds.new(route, signals, random)
	platform = PlatformStop.new(route.stations.size(), route.last_station, random, ServicePeriod.for_cars(period, train_config["cars"]))
	if from_yard:
		_start_from_yard()
	oncoming = OncomingTrain.new(random, period["oncoming_s"])
	for position: float in route.crossings:
		crossings.append(Crossing.new(position))
	_update_signals(0.0)
	score = Score.new(route.last_station - route.first_station)
	ats.tripped.connect(score.add_signal_trip)
	ats.slowdown_started.connect(score.add_overspeed)
	platform.jammed.connect(faults.report_door)


## 空車從路線端點的機廠出發，乘客都在起站的月台上等。起站在中間時，會先經過前面的車站。
func _start_from_yard() -> void:
	var start: Dictionary = route.stations[0]
	is_from_yard = true
	train.position_m = start["position_m"] + Yard.start_m(train.length_m)
	elapsed_s = start["depart_s"] - Yard.LEAD_S
	next_station = route.first_station
	platform.waiting[route.first_station] = platform.on_board
	platform.on_board = 0


## 這一局會有隨機故障。
func plan_faults(is_dark: bool) -> void:
	faults.plan(route, _random, is_dark)


## 斷路器和集電弓都關著，要先啟動才能開。
func go_cold() -> void:
	power.go_cold()
	train.is_air_low = true


## 有電也有空氣，可以開車了。
func is_ready_to_drive() -> bool:
	return power.is_battery_on and power.is_air_ready()


func step(delta: float) -> void:
	if is_finished:
		return
	var was_moving := not train.is_stopped()
	train.step(delta, route.gradient_at(train.position_m))
	_keep_inside()
	if not train.is_stopped():
		departed = true
		_stopped_s = 0.0
	else:
		_stopped_s += delta
	if departed:
		elapsed_s += delta
	front_train.update(elapsed_s)
	oncoming.update(train.position_m, delta, route.length_m)
	power.update(train, platform.load_now(), int(oncoming.is_present) + int(front_train.is_present), delta)
	if not is_free or faults.is_active():
		faults.update(train, power, platform, delta)
	for crossing in crossings:
		crossing.update(train, oncoming, delta)
	_update_signals(delta)
	ats.update(train, signals, route.length_m + Yard.BUFFER_M if is_heading_to_yard() else INF)
	ats.update_overspeed(train, is_overspeed(), current_limit_kmh(), delta)
	_check_ride(was_moving)
	if not is_free and ats.trip_count >= max_trips and train.is_stopped():
		is_failed = true
		is_finished = true
		finished.emit()
		return
	_update_platform(delta)
	if is_finished:
		return
	if next_station <= route.last_station:
		_check_station()
	elif not _is_yard_reached and is_in_yard() and _stopped_s >= STOP_CONFIRM_S:
		_is_yard_reached = true
		yard_reached.emit()


## 結算後繼續開。訖站後面還有車站的話，也可以開過去。
func continue_free() -> void:
	is_free = true
	is_finished = false
	score.is_locked = true
	front_train.is_present = false
	route.last_station = route.stations.size() - 1


## 全部的車站都開過了，只剩自由行駛。
func is_past_last() -> bool:
	return next_station > route.last_station


## 結算後從終點站往機廠開。
func is_heading_to_yard() -> bool:
	return is_free and is_past_last() and route.is_ending_at_yard()


## 在機廠停好了，可以換到另一端駕駛。
func is_in_yard() -> bool:
	return is_heading_to_yard() and train.is_stopped() and absf(distance_to_target()) <= Yard.WINDOW_M


func _keep_inside() -> void:
	var start: float = route.stations[0 if is_from_yard else route.first_station]["position_m"]
	var back := train.length_m - Yard.BUFFER_M if is_from_yard else -BACK_LIMIT_M
	var inside := clampf(train.position_m, start + back, route.length_m + Yard.BUFFER_M)
	if inside != train.position_m:
		if train.position_m > inside:
			buffer_hit.emit()
		train.position_m = inside
		train.speed_mps = 0.0


## 開門或關門。乘客還沒上下完就關門會扣分。
func toggle_doors() -> void:
	if not power.is_battery_on:
		return
	if platform.state == PlatformStop.DoorState.OPEN:
		if not platform.is_flow_done():
			score.add_poor_service("乘客還沒上下完就關門")
		platform.close(not is_free and faults.will_door_jam(platform_station))
	elif train.notch <= 0 and train.is_stopped():
		platform.open()


## 下一個要停的地方，回廠時是機廠。
func target_station() -> Dictionary:
	if is_heading_to_yard():
		return {"name": Yard.NAME, "position_m": route.length_m + Yard.STOP_M}
	return route.stations[mini(next_station, route.last_station)]


## 停在月台還不能出發：乘客沒上下完、車門沒關好，或發車時間還沒到。這時出發號誌是紅燈。
func is_waiting_to_depart() -> bool:
	if platform_station == -1:
		return false
	return not platform.is_served or not platform.is_closed() \
			or elapsed_s < route.stations[platform_station]["depart_s"]


## 因為隨機紅燈和故障，可以比表定晚的秒數。
func allowance_s() -> float:
	return faults.allowance_s + (holds.allowance_s if holds != null else 0.0)


func target_arrive_s() -> float:
	return arrive_s_at(mini(next_station, route.last_station))


## 某一站的表定到站時間。前車延誤時會改用調整後的時刻。
func arrive_s_at(index: int) -> float:
	return _arrive_overrides[index] if index < _arrive_overrides.size() else route.stations[index]["arrive_s"]


func distance_to_target() -> float:
	return target_station()["position_m"] - train.position_m


func current_limit_kmh() -> float:
	if train.is_reversing():
		return train.max_reverse_mps / TrainSim.KMH
	var limit := route.limit_at(train.position_m, train.length_m)
	var next := signals.next_index(train.position_m)
	if next != -1 and signals.aspects[next] == SignalSystem.Aspect.RED:
		limit = minf(limit, Ats.YELLOW_KMH)
	return limit


## 停在車站附近但不夠準，需要前進或倒車修正。
func needs_adjustment() -> bool:
	var gap := absf(distance_to_target())
	var window := Yard.WINDOW_M if is_heading_to_yard() else STOP_WINDOW_M
	return departed and (not is_past_last() or is_heading_to_yard()) and train.is_stopped() and gap > window and gap <= MISSED_M


func is_overspeed() -> bool:
	return train.speed_mps / TrainSim.KMH > current_limit_kmh() + OVERSPEED_MARGIN_KMH


## 平穩度：玩家自己用緊急煞車，或停下時煞車太重。ATS 和漏氣造成的不算。
func _check_ride(was_moving: bool) -> void:
	if ats.is_tripped or train.is_air_low or not was_moving:
		return
	var is_emergency := train.notch == train.emergency_notch
	if is_emergency and not _is_emergency:
		score.add_rough("使用緊急煞車")
	elif train.is_stopped() and train.notch <= ROUGH_STOP_NOTCH and not is_emergency:
		score.add_rough("停車時煞車太重")
	_is_emergency = is_emergency and not train.is_stopped()


func _check_station() -> void:
	var overshoot := -distance_to_target()
	if absf(overshoot) <= STOP_WINDOW_M:
		if _stopped_s >= STOP_CONFIRM_S:
			_record(true, overshoot)
	elif overshoot > MISSED_M:
		if next_station == route.last_station and not is_free:
			train.speed_mps = 0.0
		_record(false, overshoot)


## 正數是晚到。被紅燈擋住或故障時，容許時間內都算準時。
func _late_s() -> float:
	var late := elapsed_s - _stopped_s - target_arrive_s()
	return late if late < 0.0 else maxf(0.0, late - allowance_s())


func _record(stopped: bool, error_m: float) -> void:
	var station := target_station()
	var result := {
		"name": station["name"],
		"stopped": stopped,
		"error_m": error_m,
		"late_s": _late_s(),
		"depart_s": station["depart_s"],
	}
	# 從機廠開到起站只是去載客，不計分。
	if next_station != route.first_station:
		results.append(result)
		score.add_station(stopped, error_m, result["late_s"])
	next_station += 1
	if stopped:
		platform_station = next_station - 1
		platform.arrive(platform_station)
	station_reached.emit(result)
	# 終點要等乘客都下車才結束；沒停在終點就直接結束。
	if not stopped and is_past_last():
		_finish()


func _update_signals(delta: float) -> void:
	var held := []
	var cautioned := []
	if holds != null:
		holds.update(train.position_m, signals, delta)
		held = holds.remaining.keys()
		cautioned = holds.cautions.keys()
	if is_waiting_to_depart() or elapsed_s < _denied_until_s:
		held.append(_starting_signal_index())
	signals.update(front_train, held, cautioned)


## 目前車站的出發號誌編號。終點站沒有出發號誌，回傳 -1。
func _starting_signal_index() -> int:
	var next := signals.next_index(train.position_m)
	return next if next != -1 and route.starting_signals.has(signals.positions[next]) else -1


func _update_platform(delta: float) -> void:
	platform.update(delta)
	train.is_power_locked = not platform.is_closed()
	if platform_station == -1:
		return
	var station_m: float = route.stations[platform_station]["position_m"]
	if absf(train.position_m - station_m) > STOP_WINDOW_M:
		if is_waiting_to_depart():
			_denied_until_s = maxf(route.stations[platform_station]["depart_s"], elapsed_s + DENIED_S)
		if not platform.is_served:
			score.add_poor_service("沒有開門讓乘客上下車")
		platform.leave()
		platform_station = -1
	elif platform_station == route.last_station and platform.is_flow_done():
		_finish()


func _finish() -> void:
	if is_free:
		return
	is_finished = true
	finished.emit()
