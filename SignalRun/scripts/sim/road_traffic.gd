class_name RoadTraffic
extends RefCounted
## 平交道的車流：兩個方向各一線道（日本靠左行駛）。
## 車輛在停止線前先停一下確認，警報響起時排隊等待，解除後再依序通過。

const ROAD_HALF_M := 110.0
const SPEED_MPS := 9.0
const ACCEL := 2.2
const BRAKE := 4.0
const GAP_M := 2.2
## 通過前在停止線停一下的時間。
const PAUSE_S := 0.8
## 車種長度：小客車、輕型車、貨車、巴士。
const LENGTHS := [4.4, 3.4, 6.0, 9.5]
const KIND_ODDS := [0.5, 0.75, 0.93, 1.0]
const COLOR_COUNT := 6

## 每個方向的車，最前面的排第一。每輛是 {"s", "speed", "kind", "color", "paused_s"}，
## s 是車頭離道路中心的距離，往行駛方向增加。
var lanes: Array[Array] = [[], []]

## 和沿線道路交會的十字路口，以及兩個方向各自離它多遠。沒有的話是 null。
var junction: Junction
var junction_spots := [0.0, 0.0]

## 兩個方向各自的停止線，以及離開軌道區的位置。
var _stop_lines: Array
var _clear_lines: Array
var _interval_s: Vector2
var _next_s := [0.0, 0.0]
var _random: RandomNumberGenerator


func _init(stop_lines: Array, clear_lines: Array, interval_s: Vector2, random: RandomNumberGenerator) -> void:
	_interval_s = interval_s
	_stop_lines = stop_lines
	_clear_lines = clear_lines
	_random = random
	# 一開始路上就有車。
	for i in 300:
		update(false, 0.1)


## 這條路在離軌道 away_m 的左側有十字路口。
func meet(crossroads: Junction, away_m: float) -> void:
	junction = crossroads
	junction_spots = [-away_m, away_m]


func update(is_warning: bool, delta: float) -> void:
	if junction != null:
		junction.is_occupied[Junction.Road.CROSS] = false
	for lane in 2:
		_spawn(lane, delta)
		var ahead_s := INF
		for car: Dictionary in lanes[lane]:
			_drive(car, lane, ahead_s, is_warning, delta)
			ahead_s = car["s"] - LENGTHS[car["kind"]]
		var first: Dictionary = {} if lanes[lane].is_empty() else lanes[lane][0]
		if not first.is_empty() and first["s"] - LENGTHS[first["kind"]] > ROAD_HALF_M:
			lanes[lane].pop_front()


## 有沒有車壓在軌道上。
func is_track_occupied() -> bool:
	for lane in 2:
		for car: Dictionary in lanes[lane]:
			if car["s"] > _stop_lines[lane] + 0.5 and car["s"] - LENGTHS[car["kind"]] < _clear_lines[lane]:
				return true
	return false


func _spawn(lane: int, delta: float) -> void:
	_next_s[lane] -= delta
	if _next_s[lane] > 0.0:
		return
	var cars := lanes[lane]
	if not cars.is_empty() and cars[-1]["s"] - LENGTHS[cars[-1]["kind"]] < -ROAD_HALF_M + 8.0:
		return
	_next_s[lane] = _random.randf_range(_interval_s.x, _interval_s.y)
	cars.append({"s": -ROAD_HALF_M, "speed": SPEED_MPS, "kind": pick_kind(_random), "color": _random.randi_range(0, COLOR_COUNT - 1), "paused_s": 0.0})


func _drive(car: Dictionary, lane: int, ahead_s: float, is_warning: bool, delta: float) -> void:
	var room: float = ahead_s - GAP_M - car["s"]
	var to_line: float = _stop_lines[lane] - car["s"]
	if to_line >= 0.0:
		# 前方要有空位，才不會停在軌道上。
		var has_exit: bool = ahead_s - GAP_M > _clear_lines[lane] + LENGTHS[car["kind"]]
		if is_warning or not has_exit or car["paused_s"] < PAUSE_S:
			room = minf(room, to_line)
		if to_line < 0.6 and car["speed"] < 0.3:
			car["paused_s"] += delta
	if junction != null:
		room = minf(room, _room_to_junction(car, lane, ahead_s))
	follow(car, room, SPEED_MPS, delta)


## 離十字路口的停止線還有多遠，可以通過時是無限遠。
func _room_to_junction(car: Dictionary, lane: int, ahead_s: float) -> float:
	var length: float = LENGTHS[car["kind"]]
	var to_line: float = junction_spots[lane] - Junction.HALF_M - car["s"]
	var exit: float = junction_spots[lane] + Junction.HALF_M
	if to_line < 0.0:
		if car["s"] - length < exit:
			junction.is_occupied[Junction.Road.CROSS] = true
		return INF
	var can_stop: bool = car["speed"] * car["speed"] < 2.0 * SideTraffic.COMFORT_BRAKE * (to_line + 0.3)
	return to_line if can_stop and not (junction.may_enter(Junction.Road.CROSS) and ahead_s - GAP_M > exit + length) else INF


static func pick_kind(random: RandomNumberGenerator) -> int:
	var roll := random.randf()
	var kind := 0
	while roll > KIND_ODDS[kind]:
		kind += 1
	return kind


## 依前方還有多少空間決定車速，並往前開。
static func follow(car: Dictionary, room: float, cruise: float, delta: float) -> void:
	var target := minf(cruise, sqrt(2.0 * BRAKE * 0.7 * maxf(room - 0.2, 0.0)))
	car["speed"] = move_toward(car["speed"], target, (ACCEL if target > car["speed"] else BRAKE * 2.0) * delta)
	car["s"] += minf(car["speed"] * delta, maxf(room, 0.0))
