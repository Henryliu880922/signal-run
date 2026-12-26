class_name WeatherShift
extends RefCounted
## 選「隨機」天氣時，行駛途中天氣會慢慢改變，例如晴天轉陰、再下起雨。

const MIN_STAY_S := 35.0
const MAX_STAY_S := 80.0
const CHANGE_S := 12.0
## 天氣只會變成相近的一種，不會從大太陽直接下大雨。
const NEXT := {
	"clear": ["cloudy"],
	"cloudy": ["clear", "rain", "fog"],
	"rain": ["cloudy"],
	"fog": ["cloudy"],
}

var from: String
var to: String
## 0 是還在 from，1 是完全變成 to。
var progress := 1.0

var _stay_s: float
var _random := RandomNumberGenerator.new()


func _init(start: String, random_seed := -1) -> void:
	if random_seed >= 0:
		_random.seed = random_seed
	from = start
	to = start
	_stay_s = _random.randf_range(MIN_STAY_S, MAX_STAY_S)


## 天氣開始轉變的那一刻回傳 true。
func update(delta: float) -> bool:
	if is_changing():
		progress = minf(1.0, progress + delta / CHANGE_S)
		return false
	_stay_s -= delta
	if _stay_s > 0.0:
		return false
	_stay_s = _random.randf_range(MIN_STAY_S, MAX_STAY_S)
	from = to
	to = NEXT[from][_random.randi_range(0, NEXT[from].size() - 1)]
	progress = 0.0
	return true


func is_changing() -> bool:
	return progress < 1.0


## 現在比較接近哪一種天氣。
func nearest() -> String:
	return to if progress >= 0.5 else from


## 兩種天氣之間的數值，例如霧的濃度和煞車力。
func value(key: String) -> float:
	return lerpf(RunConditions.WEATHERS[from][key], RunConditions.WEATHERS[to][key], progress)
