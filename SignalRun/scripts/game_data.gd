class_name GameData
extends RefCounted
## 玩家選的路線包和車種包裡的設定。


static func load_train() -> Dictionary:
	return Packs.read(Packs.TRAINS, RunConditions.train)


static func load_route() -> Dictionary:
	return Packs.read(Packs.ROUTES, RunConditions.route)


## 依玩家選的起站、訖站和車種準備好的路線。
static func load_run_route() -> Dictionary:
	var route := RoutePlan.route_for(load_route(), RunConditions.from_station, RunConditions.to_station)
	if RunConditions.train == Packs.DEFAULT_TRAIN:
		return route
	return Timetable.fit(route, load_train(), Packs.read(Packs.TRAINS, Packs.DEFAULT_TRAIN))


## 每一種車在每一段路線各有自己的最佳紀錄。內建的車種沿用原本的名稱。
static func record_key() -> String:
	var key := RoutePlan.record_key(RunConditions.route, load_route(), RunConditions.from_station, RunConditions.to_station)
	return key if RunConditions.train == Packs.DEFAULT_TRAIN else "%s@%s" % [key, RunConditions.train]


static func load_run_traffic() -> Dictionary:
	return RoutePlan.traffic_for(load_traffic()[RunConditions.traffic], load_route(), load_run_route())


static func load_traffic() -> Dictionary:
	return Packs.read_json(Packs.route_file(RunConditions.route, "traffic.json"))
