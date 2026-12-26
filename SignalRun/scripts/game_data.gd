class_name GameData
extends RefCounted
## 讀取 data/ 裡的列車與路線設定。

const TRAIN_PATH := "res://data/train.json"
const ROUTE_PATH := "res://data/route.json"
const TRAFFIC_PATH := "res://data/traffic.json"


static func load_train() -> Dictionary:
	return _load_json(TRAIN_PATH)


static func load_route() -> Dictionary:
	return _load_json(ROUTE_PATH)


## 依玩家選的起站和訖站準備好的路線。
static func load_run_route() -> Dictionary:
	return RoutePlan.route_for(load_route(), RunConditions.from_station, RunConditions.to_station)


static func record_key() -> String:
	return RoutePlan.record_key(RunConditions.ROUTE_KEY, load_route(), RunConditions.from_station, RunConditions.to_station)


static func load_run_traffic() -> Dictionary:
	return RoutePlan.traffic_for(load_traffic()[RunConditions.traffic], load_route(), load_run_route())


static func load_traffic() -> Dictionary:
	return _load_json(TRAFFIC_PATH)


static func _load_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed
	push_error("無法讀取設定檔：%s" % path)
	return {}
