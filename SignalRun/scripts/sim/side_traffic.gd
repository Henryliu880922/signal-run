class_name SideTraffic
extends RefCounted
## 沿著鐵路的雙向道路。只計算列車附近的車，離得太遠的就拿掉，前後再補上新的。

const SPEED_MPS := 12.5
## 每輛車開快或開慢一點，看起來才自然。
const SPEED_SPREAD := 0.15
## 用這個減速度還停得下來，才會在路口前停車。
const COMFORT_BRAKE := 3.5
## 路口塞住時，一條車道最多排這麼多車。
const MAX_CARS := 18

## 兩個方向的車，最前面的排第一。0 和列車同方向，1 是反方向。
## 每輛是 {"s", "speed", "cruise", "kind", "color"}，s 是車頭往行駛方向的距離。
var lanes: Array[Array] = [[], []]
var junctions: Array[Junction] = []

var _range_m: float
var _gap_m: Vector2
var _from_m: float
var _to_m: float
var _front_gap := [0.0, 0.0]
var _back_gap := [0.0, 0.0]
var _random: RandomNumberGenerator


## interval_s 是兩輛車的間隔秒數，range_m 是列車前後多遠以內才有車。
func _init(crossings: Array, from_m: float, to_m: float, interval_s: Vector2, range_m: float, random: RandomNumberGenerator) -> void:
	_from_m = from_m
	_to_m = to_m
	_gap_m = interval_s * SPEED_MPS + Vector2(8, 8)
	_range_m = range_m
	_random = random
	for position: float in crossings:
		junctions.append(Junction.new(position))


## 某一條車道的方向：1 和列車相同，-1 相反。
static func way_of(lane: int) -> float:
	return 1.0 if lane == 0 else -1.0


func update(viewer_m: float, delta: float) -> void:
	for junction in junctions:
		junction.update(delta)
		junction.is_occupied[Junction.Road.SIDE] = false
	for lane in 2:
		_refill(lane, viewer_m)
		var ahead_s := INF
		for car: Dictionary in lanes[lane]:
			_drive(car, lane, ahead_s, delta)
			ahead_s = car["s"] - RoadTraffic.LENGTHS[car["kind"]]


## 拿掉範圍外的車，兩頭空出來的地方補新車。
func _refill(lane: int, viewer_m: float) -> void:
	var cars := lanes[lane]
	var way := way_of(lane)
	var ends := [way * clampf(viewer_m - _range_m, _from_m, _to_m), way * clampf(viewer_m + _range_m, _from_m, _to_m)]
	var back: float = ends.min()
	var front: float = ends.max()
	while not cars.is_empty() and cars[0]["s"] > front + 1.0:
		cars.pop_front()
	while not cars.is_empty() and cars[-1]["s"] < back - 1.0:
		cars.pop_back()
	if cars.is_empty() and front - back > _gap_m.y:
		cars.append(_new_car(_random.randf_range(back, back + _gap_m.y)))
	if cars.is_empty():
		return
	while cars[0]["s"] + _front_gap[lane] < front:
		cars.push_front(_new_car(cars[0]["s"] + maxf(_front_gap[lane], _gap_m.x)))
		_front_gap[lane] = _random.randf_range(_gap_m.x, _gap_m.y)
	while cars[-1]["s"] - _back_gap[lane] > back and cars.size() < MAX_CARS:
		cars.append(_new_car(cars[-1]["s"] - maxf(_back_gap[lane], _gap_m.x)))
		_back_gap[lane] = _random.randf_range(_gap_m.x, _gap_m.y)


func _new_car(s: float) -> Dictionary:
	var cruise := SPEED_MPS * _random.randf_range(1.0 - SPEED_SPREAD, 1.0 + SPEED_SPREAD)
	return {"s": s, "speed": cruise, "cruise": cruise, "kind": RoadTraffic.pick_kind(_random), "color": _random.randi_range(0, RoadTraffic.COLOR_COUNT - 1)}


func _drive(car: Dictionary, lane: int, ahead_s: float, delta: float) -> void:
	var room: float = ahead_s - RoadTraffic.GAP_M - car["s"]
	var length: float = RoadTraffic.LENGTHS[car["kind"]]
	for junction in junctions:
		var middle := way_of(lane) * junction.position_m
		var to_line: float = middle - Junction.HALF_M - car["s"]
		var has_exit: bool = ahead_s - RoadTraffic.GAP_M > middle + Junction.HALF_M + length
		var can_stop: bool = car["speed"] * car["speed"] < 2.0 * COMFORT_BRAKE * (to_line + 0.3)
		if to_line >= 0.0 and can_stop and not (junction.may_enter(Junction.Road.SIDE) and has_exit):
			room = minf(room, to_line)
		elif to_line < 0.0 and car["s"] - length < middle + Junction.HALF_M:
			junction.is_occupied[Junction.Road.SIDE] = true
	RoadTraffic.follow(car, room, car["cruise"], delta)
