class_name RoutePlan
extends RefCounted
## 依玩家選的起站和訖站，準備這一局的路線和路況。
## 路線檔只寫一個方向，反方向由這裡把位置換算過來。

## 比參考的那一段短時，前車讓路的時間不會跟著變短，表定時刻要多留一點。
const SHORT_EXTRA_S := 160.0


## from 和 to 是 route.json 裡的車站編號。回傳的路線一律往數字大的方向開。
static func route_for(config: Dictionary, from: int, to: int) -> Dictionary:
	var route := config if from < to else _reversed(config)
	var last := (config["stations"] as Array).size() - 1
	route = route.duplicate(true)
	route["first"] = from if from < to else last - from
	route["last"] = to if from < to else last - to
	return route


## 前車的時刻是照「全程的最後一段」寫的，換成這一局的最後一段。
static func traffic_for(traffic: Dictionary, config: Dictionary, route: Dictionary) -> Dictionary:
	if not traffic.has("front_train"):
		return traffic
	var last: int = route["last"]
	var from: Dictionary = config["stations"][-2]
	var to: Dictionary = config["stations"][-1]
	var new_from: Dictionary = route["stations"][last - 1]
	var new_to: Dictionary = route["stations"][last]
	var scale: float = (new_to["position_m"] - new_from["position_m"]) / (to["position_m"] - from["position_m"])
	var place := func(m: float) -> float: return new_from["position_m"] + (m - from["position_m"]) * scale
	var when := func(s: float) -> float: return new_from["depart_s"] + s - from["depart_s"]
	var result := traffic.duplicate(true)
	var front: Dictionary = result["front_train"]
	front["start_m"] = place.call(front["start_m"])
	for move: Dictionary in front["moves"]:
		move["from_m"] = place.call(move["from_m"])
		move["to_m"] = place.call(move["to_m"])
		move["from_s"] = when.call(move["from_s"])
		move["to_s"] = when.call(move["to_s"])
	var delay: float = traffic["arrive_s"][-1] - to["arrive_s"] + maxf(0.0, 1.0 - scale) * SHORT_EXTRA_S
	var arrivals := []
	for i in last + 1:
		arrivals.append(route["stations"][i]["arrive_s"] + (delay if i == last else 0.0))
	result["arrive_s"] = arrivals
	return result


## 每一種起訖站各有自己的最佳紀錄，全程沿用原本的名稱。
static func record_key(route_key: String, config: Dictionary, from: int, to: int) -> String:
	if from == 0 and to == (config["stations"] as Array).size() - 1:
		return route_key
	return "%s_%d_%d" % [route_key, from, to]


static func _reversed(config: Dictionary) -> Dictionary:
	var length: float = config["length_m"]
	var back: Dictionary = config["back"]
	var route := config.duplicate(true)
	var stations: Array = route["stations"]
	stations.reverse()
	for i in stations.size():
		stations[i]["position_m"] = length - stations[i]["position_m"]
		stations[i]["arrive_s"] = back["arrive_s"][i]
		stations[i]["depart_s"] = back["depart_s"][i]
	route["signals_m"] = back["signals_m"]
	route["starting_signals_m"] = back["starting_signals_m"]
	for key: String in ["speed_limits", "gradients", "tunnels", "sea"]:
		if not route.has(key):
			continue
		for section: Dictionary in route[key]:
			var start: float = section["from_m"]
			section["from_m"] = length - section["to_m"]
			section["to_m"] = length - start
			if section.has("permille"):
				section["permille"] = -section["permille"]
			if section.has("turn"):
				section["turn"] = -section["turn"]
			if section.has("side"):
				section["side"] = -section["side"]
		(route[key] as Array).reverse()
	for key: String in ["crossings_m", "substations_m"]:
		route[key] = (route[key] as Array).map(func(m: float) -> float: return length - m)
		(route[key] as Array).reverse()
	return route
