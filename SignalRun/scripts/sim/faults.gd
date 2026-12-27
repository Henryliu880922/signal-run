class_name Faults
extends RefCounted
## 隨機故障：出發前先抽好哪一段路會故障、是哪一種，列車開到那裡才發生。
## 都是照步驟就能排除的故障，因此晚到的時間不扣分。

signal started
signal fixed

enum Kind { NONE, BREAKER, PANTOGRAPH, AIR, DOOR, HEADLIGHT }

const NAMES := {
	Kind.BREAKER: "斷路器跳脫", Kind.PANTOGRAPH: "集電弓掉下來", Kind.AIR: "空氣管漏氣",
	Kind.DOOR: "車門夾到東西", Kind.HEADLIGHT: "前燈熄滅",
}
## 儀表故障燈上的字。
const LAMPS := {
	Kind.BREAKER: "斷路器跳脫", Kind.PANTOGRAPH: "集電弓故障", Kind.AIR: "空氣管漏氣",
	Kind.DOOR: "車門故障", Kind.HEADLIGHT: "前燈故障",
}
const STEPS := {
	Kind.BREAKER: [Startup.Step.BREAKERS_ON, Startup.Step.PANTOGRAPH_UP],
	Kind.PANTOGRAPH: [Startup.Step.PANTOGRAPH_UP],
	Kind.AIR: [Startup.Step.STOP_LEAK, Startup.Step.AIR],
	Kind.DOOR: [Startup.Step.CLOSE_AGAIN],
	Kind.HEADLIGHT: [Startup.Step.HEADLIGHT_RESET],
}
## 第一段路一定會遇到故障，之後每一站之間再發生的機率。
const CHANCE := 0.8
## 離上一站至少這麼遠、離下一站還有這麼遠才會發生，避開起步和進站。
const AFTER_START_M := 500.0
const BEFORE_STOP_M := 900.0
## 站和站很近時，上面的距離最多佔這一段路的多少。
const SHORT_PARTS := [0.4, 0.5, 0.45]
## 到了預定位置時如果正好在減速或等紅燈，就等車子跑起來再發生。離下一站不到這麼遠時，留到過站之後。
const LATEST_BEFORE_STOP_M := 600.0
const MIN_SPEED_MPS := 8.0
## 除了排除的時間，減速和重新加速也會多花時間。
const LOSS_S := { Kind.BREAKER: 15.0, Kind.PANTOGRAPH: 10.0, Kind.AIR: 55.0, Kind.DOOR: 5.0, Kind.HEADLIGHT: 0.0 }
## 排除得再慢，最多也只容許這麼多秒。
const MAX_EXCUSED_S := 120.0

var current := Kind.NONE
## 因為故障，可以比表定晚到的秒數。
var allowance_s := 0.0
var is_headlight_dead := false

## 路上的故障：{"at_m", "kind"}，依位置排列。
var _on_line: Array[Dictionary] = []
## 會夾到東西的車站編號。
var _door_stations: Array[int] = []
var _active_s := 0.0
var _route: Route


## is_dark 是天黑要開前燈。
func plan(route: Route, random: RandomNumberGenerator, is_dark: bool) -> void:
	var sections := route.last_station - route.first_station
	_route = route
	var last := Kind.NONE
	for i in range(1, sections + 1):
		if i > 1 and random.randf() > CHANCE:
			continue
		var from := route.first_station + i - 1
		var kinds := [Kind.BREAKER, Kind.PANTOGRAPH, Kind.AIR]
		if is_dark:
			kinds.append(Kind.HEADLIGHT)
		# 第一段的故障在路上發生，讓每一局都很快遇到。
		if i > 1:
			kinds.append(Kind.DOOR)
		kinds.erase(last)
		last = kinds[random.randi_range(0, kinds.size() - 1)]
		if last == Kind.DOOR:
			_door_stations.append(from)
			continue
		var start: float = route.stations[from]["position_m"]
		var stop: float = route.stations[from + 1]["position_m"]
		var low := start + minf(AFTER_START_M, (stop - start) * SHORT_PARTS[0])
		var high := stop - minf(BEFORE_STOP_M, (stop - start) * SHORT_PARTS[1])
		_on_line.append({"at_m": random.randf_range(low, maxf(low, high)), "kind": last})


func is_active() -> bool:
	return current != Kind.NONE


func update(train: TrainSim, power: PowerSupply, platform: PlatformStop, delta: float) -> void:
	if not is_active():
		_watch_line(train, power)
		return
	_active_s += delta
	if LOSS_S[current] > 0.0 and _active_s <= MAX_EXCUSED_S:
		allowance_s += delta
	# 停下來之後，自動閥才能把漏氣的管路關掉。
	if current == Kind.AIR and train.is_stopped():
		power.is_leaking = false
	if _is_repaired(power, platform):
		current = Kind.NONE
		fixed.emit()


## 按下關門時問一次：這次會不會夾到東西。每一站最多一次。
func will_door_jam(station: int) -> bool:
	if is_active() or not _door_stations.has(station):
		return false
	_door_stations.erase(station)
	return true


## 車門夾到東西，自己又打開了。
func report_door() -> void:
	_start(Kind.DOOR)


func reset_headlight() -> void:
	is_headlight_dead = false


func _watch_line(train: TrainSim, power: PowerSupply) -> void:
	if _on_line.is_empty() or train.position_m < _on_line[0]["at_m"]:
		return
	if _is_near_station(train.position_m):
		return
	if train.speed_mps < MIN_SPEED_MPS or not power.has_contact() or not power.is_raised or train.is_emergency_braking():
		return
	var kind: Kind = _on_line.pop_front()["kind"]
	match kind:
		Kind.BREAKER:
			power.toggle_battery()
		Kind.PANTOGRAPH:
			power.toggle_pantograph()
		Kind.AIR:
			power.is_leaking = true
		Kind.HEADLIGHT:
			is_headlight_dead = true
	_start(kind)


## 剛離站或快進站時不發生故障。
func _is_near_station(position_m: float) -> bool:
	for i in range(_route.first_station, _route.last_station + 1):
		var here: float = _route.stations[i]["position_m"]
		var ahead := here - position_m
		var before: float = here - _route.stations[i - 1]["position_m"] if i > _route.first_station else INF
		var after: float = _route.stations[i + 1]["position_m"] - here if i < _route.last_station else INF
		if ahead > -minf(AFTER_START_M, after * SHORT_PARTS[0]) and ahead < minf(LATEST_BEFORE_STOP_M, before * SHORT_PARTS[2]):
			return true
	return false


func _start(kind: Kind) -> void:
	current = kind
	allowance_s += LOSS_S[kind]
	_active_s = 0.0
	started.emit()


func _is_repaired(power: PowerSupply, platform: PlatformStop) -> bool:
	match current:
		Kind.BREAKER, Kind.PANTOGRAPH:
			return power.is_battery_on and power.is_raised and power.has_contact()
		Kind.AIR:
			return not power.is_leaking and power.is_air_ready()
		Kind.DOOR:
			return platform.is_closed()
		_:
			return not is_headlight_dead
