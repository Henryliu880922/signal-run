extends SceneTree
## 檢查每個路線包和車種包：自動駕駛都開得完，地形和外觀也沒有問題。
## 執行方式：godot --headless --path . --script res://tests/pack_tests.gd

const DT := 1.0 / 60.0

var _failures := 0


func _initialize() -> void:
	Quality.choice = "smooth"
	Surfaces.prepare()
	_test_landscape()
	_test_train_looks()
	_test_every_pack()
	print("全部通過" if _failures == 0 else "%d 項失敗" % _failures)
	quit(1 if _failures > 0 else 0)


## 每一條路線、每一種車、兩個方向都讓自動駕駛開一遍。
func _test_every_pack() -> void:
	var kept := [RunConditions.route, RunConditions.train]
	for route: String in Packs.all(Packs.ROUTES):
		RunConditions.choose_route(route)
		var last := RunConditions.to_station
		for train: String in Packs.all(Packs.TRAINS):
			RunConditions.train = train
			var scores := []
			var is_good := true
			for way: Array in [[0, last], [last, 0]]:
				RunConditions.from_station = way[0]
				RunConditions.to_station = way[1]
				var session := DriveSession.new(GameData.load_train(), GameData.load_run_route(), 1.0, {}, 5, ServicePeriod.PEAK)
				_run_automatically(session, 1200.0)
				scores.append(session.score.total())
				is_good = is_good and session.is_finished and session.results.size() == last and session.ats.trip_count == 0 and session.score.total() >= 95
			_check(is_good, "%s・%s：自動駕駛來回都準點停好（%s 分）" % [GameData.load_route()["name"], GameData.load_train()["name"], scores])
	RunConditions.choose_route("coast")
	RunConditions.train = "local"
	var slow: float = GameData.load_run_route()["stations"][-1]["arrive_s"]
	RunConditions.train = "express"
	var fast: float = GameData.load_run_route()["stations"][-1]["arrive_s"]
	_check(slow > fast and fmod(slow, 5.0) == 0.0, "時刻表會配合車種（地方電車 %d 秒，特急 %d 秒）" % [slow, fast])
	RunConditions.choose_route(kept[0])
	RunConditions.train = kept[1]


## 有山有海的路線：軌道上不能有土，隧道裡看得出是隧道，反方向開時海要換邊。
func _test_landscape() -> void:
	var config := Packs.read(Packs.ROUTES, "coast")
	var is_clear := true
	var is_covered := true
	for way: Array in [[0, 2], [2, 0]]:
		var route := Route.new(RoutePlan.route_for(config, way[0], way[1]))
		var world := TrackWorld.new()
		world.geometry = TrackGeometry.new(route)
		var land := Landscape.new(world, route)
		for distance in range(-400, 6600, 20):
			for x: float in [-4.0, -2.0, 0.0, 4.4, 6.0, 8.0]:
				var out := absf(x - Landscape.CENTER_X)
				is_clear = is_clear and land._land(distance, out, signf(x - Landscape.CENTER_X)) < 0.1
				is_covered = is_covered and (land.height_at(distance, x) > 9.0) == route.is_in_tunnel(distance)
		var middle: float = (route.seas[0]["from_m"] + route.seas[0]["to_m"]) / 2.0
		var side: float = 1.0 if way[0] == 0 else -1.0
		_check(not land.is_dry(middle, Landscape.CENTER_X + side * 40.0) and land.is_dry(middle, Landscape.CENTER_X - side * 40.0), "海在%s邊" % ("右" if side > 0.0 else "左"))
		for signal_m: float in route.starting_signals + (config["signals_m"] if way[0] == 0 else config["back"]["signals_m"]):
			is_clear = is_clear and not route.is_in_tunnel(signal_m)
		world.free()
	_check(is_clear and is_covered, "軌道上沒有土，隧道上面有山，隧道裡沒有號誌")
	var line := Route.new(config)
	var rig := CameraRig.new()
	rig.next_view()
	rig.next_view()
	rig._distance = CameraRig.MAX_DISTANCE
	var geometry := TrackGeometry.new(line)
	var is_inside := true
	for yaw in 12:
		rig._yaw = yaw * TAU / 12.0
		rig._pitch = -1.0
		for front in range(1100, 1900, 20):
			var eye := rig.transform_at(front, geometry, line).origin
			if line.tunnel_depth(rig.eye_m) > 0.0:
				var spot := geometry.at(rig.eye_m).affine_inverse() * eye
				is_inside = is_inside and absf(spot.x - Landscape.CENTER_X) < Landscape.BORE_HALF - 0.8 and spot.y < 6.2
	_check(is_inside, "車外視角在隧道裡不會鑽進山裡")
	rig.free()


## 每一種車的外觀和車門。
func _test_train_looks() -> void:
	for key: String in Packs.all(Packs.TRAINS):
		var config := Packs.read(Packs.TRAINS, key)
		var look := TrainLook.of(config)
		var train := FrontTrainModel.new()
		train.build(look.cars, true, FrontTrainModel.TAIL_LIGHT, true, look)
		_check(train._cars.size() == int(config["cars"]) and train._leaves.size() == look.door_count() * 2 and train._pantographs.size() == look.pantograph_cars.size(), "%s：%d 節、一側 %d 個車門、%d 支集電弓" % [config["name"], train._cars.size(), look.door_count(), train._pantographs.size()])
		var nose := TrainBody.new(MeshBatch.new(), false, look)
		var is_inside := true
		for spot in look.nose_line:
			is_inside = is_inside and nose.on_nose(Vector2(0.0, clampf(spot.x, 0.5, 3.7))).origin.z <= FrontTrainModel.CAR_LENGTH_M / 2.0
		var is_fitting := look.door_offset(0) > 0.0 and look.door_offset(look.door_count() - 1) < look.cars * FrontTrainModel.CAR_LENGTH_M
		for door in look.door_spots:
			is_fitting = is_fitting and absf(door) + FrontTrainModel.DOOR_LEAF_M < look.nose_from
			for window in look.windows:
				is_fitting = is_fitting and (window.y < door - FrontTrainModel.DOOR_LEAF_M or window.x > door + FrontTrainModel.DOOR_LEAF_M)
		_check(is_inside and is_fitting, "%s：車頭不超出車長，窗、門和車頭不重疊" % config["name"])
		train.free()
	var short := ServicePeriod.for_cars(ServicePeriod.PEAK, 2)
	_check(ServicePeriod.for_cars(ServicePeriod.PEAK, 4) == ServicePeriod.PEAK and short["first_load"] == 60 and short["waiting"] == Vector2i(17, 24), "短的列車乘客比較少")

func _run_automatically(session: DriveSession, seconds := 900.0) -> void:
	session.train.direction = TrainSim.NEUTRAL
	var autopilot := Autopilot.new()
	autopilot.engage(session.train.notch)
	var ticks := 0
	while not session.is_finished and ticks < int(seconds / DT):
		ticks += 1
		session.train.notch = autopilot.drive(session, DT)
		session.step(DT)


func _check(passed: bool, label: String) -> void:
	print(("通過  " if passed else "失敗  ") + label)
	if not passed:
		_failures += 1
