extends SceneTree
## 檢查街道建築的位置：不重疊，不擋到鐵軌、馬路、平交道和變電所。
## 執行：godot --headless --path . --script res://tests/town_tests.gd
## 沒有 assets/licensed 時，只檢查遊戲會改用原本的房子。

const CLEAR_TRACK_M := 14.0

var _failures := 0


func _init() -> void:
	await process_frame
	Quality.choice = "smooth"
	Surfaces.prepare()
	for key: String in Packs.all(Packs.ROUTES):
		RunConditions.choose_route(key)
		print("── ", GameData.load_route()["name"])
		await _test_route()
	print("全部通過" if _failures == 0 else "有 %d 項沒通過" % _failures)
	quit(_failures)


func _test_route() -> void:
	var route: Route = Route.new(GameData.load_run_route())
	var world := TrackWorld.new()
	root.add_child(world)
	await world.build(route, [], false, func(_part: float) -> void: pass)
	var copies := world.find_children("*", "GeometryInstance3D", true, false).size()
	_check(copies > 0, "場景做得出來（%d 個模型）" % copies)
	if TownBuildings.is_installed():
		_test_places(world, route)
	else:
		print("略過  沒有 assets/licensed，用原本的簡單房子")
	world.queue_free()


func _test_places(world: TrackWorld, route: Route) -> void:
	var town := TownBuildings.new()
	town.plan(world, route, false)
	var areas: Array[PackedVector2Array] = []
	var kinds := {}
	for key: Vector2i in town._chunks:
		for kind: String in town._chunks[key]:
			var size := TownBuildings._size_of(kind)
			for place: Transform3D in town._chunks[key][kind]:
				kinds[kind] = kinds.get(kind, 0) + 1
				var area := PackedVector2Array()
				for corner: Vector2 in [Vector2(-0.5, 0), Vector2(0.5, 0), Vector2(0.5, -1), Vector2(-0.5, -1)]:
					var point := place * Vector3(corner.x * size.x, 0, corner.y * size.z)
					area.append(Vector2(point.x, point.z))
				areas.append(area)
	print("共 %d 棟：%s" % [areas.size(), kinds])
	var overlaps := 0
	for i in areas.size():
		for k in range(i + 1, areas.size()):
			if areas[i][0].distance_to(areas[k][0]) < 60.0 and not Geometry2D.intersect_polygons(areas[i], areas[k]).is_empty():
				overlaps += 1
	_check(overlaps == 0, "房子沒有重疊（%d 組）" % overlaps)
	var nearest := INF
	var road := INF
	var crossing := INF
	var distance := TrackGeometry.START_M
	while distance < world.geometry.end_m:
		var frame := world.geometry.at(distance)
		var line := Vector2(frame.origin.x, frame.origin.z)
		var side := frame * Vector3(SideRoad.CENTER_X, 0, 0)
		for area in areas:
			if area[0].distance_to(line) > 90.0:
				continue
			for i in 4:
				nearest = minf(nearest, Geometry2D.get_closest_point_to_segment(line, area[i], area[(i + 1) % 4]).distance_to(line))
				road = minf(road, Geometry2D.get_closest_point_to_segment(Vector2(side.x, side.z), area[i], area[(i + 1) % 4]).distance_to(Vector2(side.x, side.z)))
		distance += 5.0
	for place: float in route.crossings:
		for x in range(-60, 70, 3):
			var point := world.geometry.at(place) * Vector3(x, 0, 0)
			for area in areas:
				for i in 4:
					var spot := Vector2(point.x, point.z)
					crossing = minf(crossing, Geometry2D.get_closest_point_to_segment(spot, area[i], area[(i + 1) % 4]).distance_to(spot))
	_check(nearest > CLEAR_TRACK_M, "離本線最近 %.1f 公尺" % nearest)
	_check(road > SideRoad.HALF_WIDTH_M + 0.5, "離馬路中心最近 %.1f 公尺" % road)
	_check(crossing > CrossingModel.ROAD_WIDTH_M / 2.0 + 2.0, "離平交道的馬路中心最近 %.1f 公尺" % crossing)


func _check(is_good: bool, text: String) -> void:
	print("通過  " if is_good else "沒過  ", text)
	if not is_good:
		_failures += 1
