class_name PlatformStop
extends RefCounted
## 停站作業：開門、乘客先下後上、關門。門沒關好之前，列車不能加速。

signal doors_changed(state: DoorState)
## 關門時夾到東西，又打開了。
signal jammed

enum DoorState { CLOSED, OPENING, OPEN, CLOSING }

const OPEN_S := 1.8
## 按下關門後，先響提示音再關。
const CLOSE_CHIME_S := 2.2
const CLOSE_S := 2.2
## 夾到東西時，門關到剩這麼開就彈開。
const JAM_OPENING := 0.3
## 整列車每秒能上下的人數。
const FLOW_PER_S := 4.0
## 終點站所有人一起下車，走得比較快。
const LAST_FLOW_PER_S := 8.0

var state := DoorState.CLOSED
## 車門打開的程度，0 是關好，1 是全開。
var opening := 0.0
var on_board: int
## 這一站要下車和上車的人數，以及已經完成的人數。
var leaving := 0
var boarding := 0
var left := 0.0
var boarded := 0.0
## 停妥在月台、可以開門時為 true。
var can_open := false
## 這一站已經開過門。
var is_served := false
## 每一站在月台上等車的人數，依車站順序。
var waiting: Array[int] = []

var _chime_s := 0.0
var _will_jam := false
var _random: RandomNumberGenerator
var _leaving_range: Vector2i


func _init(station_count: int, last_station: int, random: RandomNumberGenerator, period: Dictionary) -> void:
	_random = random
	_leaving_range = period["leaving"]
	on_board = period["first_load"]
	var waiting_range: Vector2i = period["waiting"]
	for i in station_count:
		# 終點站沒有人要上車。
		waiting.append(0 if i == last_station else random.randi_range(waiting_range.x, waiting_range.y))


func arrive(station: int) -> void:
	boarding = waiting[station]
	leaving = on_board if boarding == 0 else mini(on_board, _random.randi_range(_leaving_range.x, _leaving_range.y))
	left = 0.0
	boarded = 0.0
	is_served = false
	can_open = true


func leave() -> void:
	can_open = false


func open() -> void:
	if can_open and not is_served and state == DoorState.CLOSED:
		is_served = true
		_set_state(DoorState.OPENING)


func close(will_jam := false) -> void:
	if state == DoorState.OPEN:
		_will_jam = will_jam
		_chime_s = CLOSE_CHIME_S
		_set_state(DoorState.CLOSING)


func update(delta: float) -> void:
	match state:
		DoorState.OPENING:
			opening = minf(1.0, opening + delta / OPEN_S)
			if opening >= 1.0:
				_set_state(DoorState.OPEN)
		DoorState.OPEN:
			if left < leaving:
				left = minf(leaving, left + (LAST_FLOW_PER_S if boarding == 0 else FLOW_PER_S) * delta)
			else:
				boarded = minf(boarding, boarded + FLOW_PER_S * delta)
		DoorState.CLOSING:
			_chime_s -= delta
			if _chime_s <= 0.0:
				opening = maxf(0.0, opening - delta / CLOSE_S)
				if _will_jam and opening <= JAM_OPENING:
					_will_jam = false
					_set_state(DoorState.OPENING)
					jammed.emit()
				elif opening <= 0.0:
					on_board = load_now()
					_set_state(DoorState.CLOSED)


func is_closed() -> bool:
	return state == DoorState.CLOSED


func is_flow_done() -> bool:
	return is_served and left >= leaving and boarded >= boarding


## 現在車上的人數。
func load_now() -> int:
	return on_board if state == DoorState.CLOSED else on_board - int(left) + int(boarded)


func _set_state(value: DoorState) -> void:
	state = value
	doors_changed.emit(state)
