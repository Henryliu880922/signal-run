class_name OncomingTrain
extends RefCounted
## 對向軌道的列車。一次最多一列，交會後隔一段時間再來下一列。

const LENGTH_M := 80.0
## 從看不到的地方出現，駛過車尾後消失。
const APPEAR_AHEAD_M := 1200.0
const VANISH_BEHIND_M := 250.0
## 靠近路線盡頭時改從終點站開出來，但太近會看到它突然出現，就不再來車。
const MIN_AHEAD_M := 800.0
const MIN_SPEED_MPS := 20.0
const MAX_SPEED_MPS := 29.0
const FIRST_WAIT_S := 15.0

var is_present := false
## 對向列車的車頭，也就是離玩家較近的一端。
var head_m := 0.0
var speed_mps := 0.0

var _wait_s := FIRST_WAIT_S
var _interval_s: Vector2
var _random: RandomNumberGenerator


func _init(random: RandomNumberGenerator, interval_s: Vector2) -> void:
	_interval_s = interval_s
	_random = random


func update(player_m: float, delta: float, line_end_m := INF) -> void:
	if is_present:
		head_m -= speed_mps * delta
		if tail_m() < player_m - VANISH_BEHIND_M:
			is_present = false
			_wait_s = _random.randf_range(_interval_s.x, _interval_s.y)
		return
	_wait_s -= delta
	# 自己還在機廠裡時也不來車。
	if _wait_s <= 0.0 and player_m > -MIN_AHEAD_M / 8.0 and line_end_m - player_m >= MIN_AHEAD_M:
		is_present = true
		head_m = minf(player_m + APPEAR_AHEAD_M, line_end_m)
		speed_mps = _random.randf_range(MIN_SPEED_MPS, MAX_SPEED_MPS)


func tail_m() -> float:
	return head_m + LENGTH_M


## 駕駛室旁邊正好有對向列車經過。
func is_beside(player_m: float) -> bool:
	return is_present and head_m <= player_m and tail_m() >= player_m
