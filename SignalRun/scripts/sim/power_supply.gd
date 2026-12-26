class_name PowerSupply
extends RefCounted
## 直流 1500 伏特的架線供電：變電所送電，列車用集電弓取電，煞車時把電送回去。
## 離變電所越遠、用電越多，電壓就越低。附近沒有其他列車用電時，回生的電送不出去，改由空氣煞車補足。

const NOMINAL_V := 1500.0
const NO_LOAD_V := 1590.0
const MAX_V := 1780.0
## 變電所內部和每公里架線的電阻（歐姆）。
const SOURCE_OHM := 0.02
const LINE_OHM_PER_KM := 0.035
## 冷氣、照明等用電，和其他列車平均用掉的電流（安培）。
const AUXILIARY_A := 80.0
const OTHER_TRAIN_A := 300.0
## 沒有其他列車時，架線只收得下一點點電；每多一列車可以多收一些。
const ACCEPT_ALONE_A := 400.0
const ACCEPT_PER_TRAIN_A := 1100.0
const MOTOR_EFFICIENCY := 0.88
const REGEN_EFFICIENCY := 0.75
## 低於這個速度，只用空氣煞車。
const REGEN_FROM_MPS := 2.0
const PASSENGER_TONS := 0.06
const PANTOGRAPH_S := 2.5
## 電壓表指針追上實際電壓的速度。
const FOLLOW_PER_S := 6.0
const LOW_V := 1520.0
## 壓縮機把空氣打滿要多久，到多少才鬆得開煞車。真的電車要好幾分鐘，這裡縮短。
const FILL_S := 30.0
const AIR_READY := 0.8
## 漏氣時多久會漏光，最少還剩多少。
const LEAK_S := 4.0
const AIR_LEFT := 0.15

var voltage := NO_LOAD_V
## 正數是用電，負數是送回架線。
var current_a := 0.0
## 集電弓升起的程度，1 是碰到架線。
var pantograph := 1.0
var is_raised := true
## 斷路器都打開了，電燈、儀表和控制電路才有電。
var is_battery_on := true
## 總風缸的空氣，1 是滿的。
var air := 1.0
## 空氣管漏氣，壓縮機再怎麼打也補不回來。
var is_leaking := false
## 正在把電送回架線。
var is_regenerating := false
## 送回去的電沒有人用，只好改用空氣煞車。
var is_regen_lost := false

var _substations: Array
var _empty_tons: float


func _init(substations: Array, empty_tons: float) -> void:
	_substations = substations
	_empty_tons = empty_tons


func update(train: TrainSim, passengers: int, other_trains: int, delta: float) -> void:
	if is_leaking:
		air = maxf(minf(air, AIR_LEFT), air - delta / LEAK_S)
	elif has_contact():
		air = minf(1.0, air + delta / FILL_S)
	train.is_air_low = not is_air_ready()
	pantograph = move_toward(pantograph, 1.0 if is_raised else 0.0, delta / PANTOGRAPH_S)
	is_regenerating = false
	is_regen_lost = false
	var wanted_v := 0.0
	current_a = 0.0
	if has_contact():
		wanted_v = _update_current(train, passengers, other_trains)
	voltage = lerpf(voltage, wanted_v, minf(1.0, FOLLOW_PER_S * delta))
	train.supply_factor = clampf(voltage / NOMINAL_V, 0.0, 1.0) if has_contact() else 0.0


func has_contact() -> bool:
	return pantograph >= 1.0


func is_low() -> bool:
	return voltage < LOW_V


## 正在打氣。
func is_filling() -> bool:
	return has_contact() and air < 1.0


func is_air_ready() -> bool:
	return air >= AIR_READY


## 斷路器沒開時，集電弓升不起來。
func toggle_pantograph() -> void:
	is_raised = not is_raised and is_battery_on


## 關掉斷路器，集電弓也會跟著降下。
func toggle_battery() -> void:
	is_battery_on = not is_battery_on
	if not is_battery_on:
		is_raised = false


## 停了一夜的車：沒有電，也沒有空氣。
func go_cold() -> void:
	is_battery_on = false
	is_raised = false
	pantograph = 0.0
	voltage = 0.0
	air = 0.0


func distance_to_substation(position_m: float) -> float:
	var nearest := INF
	for place: float in _substations:
		nearest = minf(nearest, absf(place - position_m))
	return nearest


## 回傳這一刻應有的電壓。
func _update_current(train: TrainSim, passengers: int, other_trains: int) -> float:
	var tons := _empty_tons + passengers * PASSENGER_TONS
	var kilowatts := tons * train.effort_mps2 * train.speed_mps
	var ohm := SOURCE_OHM + LINE_OHM_PER_KM * distance_to_substation(train.position_m) / 1000.0
	current_a = AUXILIARY_A
	if kilowatts >= 0.0:
		current_a += kilowatts * 1000.0 / MOTOR_EFFICIENCY / maxf(voltage, 900.0)
	elif train.speed_mps > REGEN_FROM_MPS and not train.is_emergency_braking():
		var offered := -kilowatts * 1000.0 * REGEN_EFFICIENCY / maxf(voltage, 900.0)
		var accepted := ACCEPT_ALONE_A + ACCEPT_PER_TRAIN_A * other_trains
		current_a -= minf(offered, accepted)
		is_regen_lost = offered > accepted
		is_regenerating = not is_regen_lost
		return lerpf(NO_LOAD_V, MAX_V, minf(1.0, offered / accepted))
	return NO_LOAD_V - ohm * (current_a + OTHER_TRAIN_A * other_trains)
