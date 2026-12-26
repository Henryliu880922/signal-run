class_name Route
extends RefCounted
## 路線資料的查詢：車站、限速、坡度。

var length_m: float
## 沒有特別標示時的限速。
var default_limit_kmh: float
var stations: Array
var speed_limits: Array
var gradients: Array
## 月台前端的出發號誌，允許列車離站。
var starting_signals: Array
## 平交道的位置。
var crossings: Array
## 供電的變電所位置。
var substations: Array
## 這一局的起站和訖站編號。
var first_station: int
var last_station: int


func _init(config: Dictionary) -> void:
	length_m = config["length_m"]
	default_limit_kmh = config["speed_limit_kmh"]
	stations = config["stations"]
	speed_limits = config["speed_limits"] + Yard.limits(length_m)
	gradients = config["gradients"]
	starting_signals = config["starting_signals_m"]
	crossings = config["crossings_m"]
	substations = config["substations_m"]
	first_station = config.get("first", 0)
	last_station = config.get("last", stations.size() - 1)


func gradient_at(position_m: float) -> float:
	for section: Dictionary in gradients:
		if position_m >= section["from_m"] and position_m < section["to_m"]:
			return section["permille"]
	return 0.0


## 車尾離開限速區間後，限速才解除。
func limit_at(front_m: float, train_length_m: float) -> float:
	var limit := default_limit_kmh
	for section: Dictionary in speed_limits:
		if front_m >= section["from_m"] and front_m - train_length_m < section["to_m"]:
			limit = minf(limit, section["limit_kmh"])
	return limit


## 列車有任何一段還在彎道上。
func is_on_curve(front_m: float, train_length_m: float) -> bool:
	for section: Dictionary in speed_limits:
		if section["reason"] == "彎道" and front_m >= section["from_m"] and front_m - train_length_m < section["to_m"]:
			return true
	return false


## 這一局會不會開到路線盡頭的車站，後面就是機廠。
func is_ending_at_yard() -> bool:
	return last_station == stations.size() - 1


## 前方指定距離內的下一個限速區間，沒有則回傳空字典。
func next_limit(front_m: float, within_m: float) -> Dictionary:
	for section: Dictionary in speed_limits:
		var distance: float = section["from_m"] - front_m
		if distance > 0.0 and distance <= within_m:
			return section
	return {}
