class_name SignalHolds
extends RefCounted
## 「暢通」時的隨機紅燈：開車前先抽好哪幾架號誌會亮紅燈，列車接近並等一段時間後才放行。
## 放行時先轉黃燈，再轉綠燈，像前面的列車慢慢開遠。
## 紅燈從一開始就亮著，不會在列車面前突然變紅。

## 列車離號誌這麼近，才開始倒數放行。
const NOTICE_M := 400.0
const MIN_HOLD_S := 5.0
const MAX_HOLD_S := 40.0
## 每一站之間出現隨機紅燈的機率。
const CHANCE := 0.7
## 除了等待時間，減速和重新加速也會多花時間。
const SLOWDOWN_LOSS_S := 30.0
## 紅燈放行後，黃燈亮這麼久才轉綠燈。
const CAUTION_S := 5.0

## 還亮著紅燈的號誌：編號對應剩下的秒數。
var remaining := {}
## 已經放行、正在亮黃燈的號誌：編號對應剩下的秒數。
var cautions := {}
## 因為紅燈，可以比表定晚到的秒數，之後每一站都算。
var allowance_s := 0.0

var _hold_s := {}


func _init(route: Route, signals: SignalSystem, random: RandomNumberGenerator) -> void:
	var sections: Array[Array] = []
	for i in range(route.first_station + 1, route.last_station + 1):
		var from: float = route.stations[i - 1]["position_m"]
		var to: float = route.stations[i]["position_m"]
		var candidates := []
		for index in signals.positions.size():
			var position := signals.positions[index]
			if position > from and position < to and not route.starting_signals.has(position):
				candidates.append(index)
		sections.append(candidates)
	var sure := random.randi_range(0, sections.size() - 1)
	for i in sections.size():
		# 至少會有一段遇到紅燈。
		if i == sure or random.randf() < CHANCE:
			var chosen: int = sections[i][random.randi_range(0, sections[i].size() - 1)]
			_hold_s[chosen] = random.randf_range(MIN_HOLD_S, MAX_HOLD_S)
	remaining = _hold_s.duplicate()


func update(front_m: float, signals: SignalSystem, delta: float) -> void:
	for index: int in cautions.keys():
		cautions[index] -= delta
		if cautions[index] <= 0.0:
			cautions.erase(index)
	for index: int in remaining.keys():
		if signals.positions[index] - front_m > NOTICE_M:
			continue
		if remaining[index] == _hold_s[index]:
			allowance_s += _hold_s[index] + SLOWDOWN_LOSS_S
		remaining[index] -= delta
		if remaining[index] <= 0.0:
			remaining.erase(index)
			cautions[index] = CAUTION_S
