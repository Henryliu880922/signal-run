extends SceneTree
## 自動檢查設定檔和列車計算是否符合企劃。
## 執行：godot --headless --path . --script res://tests/run_tests.gd

const DT := 1.0 / 60.0

var _failures := 0


func _init() -> void:
	# 等畫面準備好，才能檢查會用到螢幕大小的東西。
	await process_frame
	_test_route()
	_test_train()
	_test_braking()
	_test_overspeed()
	_test_score()
	_test_ride_and_fail()
	_test_direction()
	_test_overshoot_and_reverse()
	_test_sounds()
	_test_route_sounds()
	_test_limits()
	_test_overrun()
	_test_signals()
	_test_ats_curve()
	for weather: String in RunConditions.WEATHERS:
		for traffic: String in GameData.load_traffic():
			for random_seed in (4 if traffic == "clear" else 1):
				_test_full_run(weather, traffic, random_seed)
	_test_doors()
	_test_departure_signal()
	_test_road_traffic()
	_test_conditions()
	_test_sections()
	_test_continue()
	_test_power()
	_test_weather_shift()
	_test_crossing_and_oncoming()
	_test_holds()
	_test_camera()
	_test_settings_backup()
	await _test_settings_while_driving()
	_test_packs()
	_test_dashboard()
	_test_auto_quality()
	_test_device()
	_test_side_road()
	_test_faults()
	_test_door_fault()
	_test_windshield()
	_test_train_body()
	_test_surfaces()
	_test_minimap()
	_test_cab_switches()
	_test_startup()
	_test_yard()
	_test_faces()
	for random_seed in 12:
		_test_autopilot(random_seed)
	_test_autopilot_recovers()
	_test_never_passes_red()
	print("全部通過" if _failures == 0 else "%d 項失敗" % _failures)
	quit(1 if _failures > 0 else 0)


func _test_route() -> void:
	var route := GameData.load_route()
	_check(route["stations"].size() == 3, "路線有 3 個車站")
	_check(route["signals_m"].size() == 9, "路線有 9 架號誌")
	_check(route["stations"][-1]["position_m"] == route["length_m"], "終點站在路線盡頭")
	var previous := -1.0
	var ordered := true
	for position: float in route["signals_m"]:
		ordered = ordered and position > previous and position < route["length_m"]
		previous = position
	_check(ordered, "號誌依行駛方向排列，且都在路線內")
	for i in range(1, route["stations"].size()):
		var stop: float = route["stations"][i]["position_m"]
		var has_home := false
		for position: float in route["signals_m"]:
			has_home = has_home or (position < stop - 90.0 and position > stop - 150.0)
		_check(has_home, "%s 月台前面有號誌" % route["stations"][i]["name"])


func _test_train() -> void:
	var train := GameData.load_train()
	_check(train["power_notches"] == 4 and train["brake_notches"] == 7, "把手有 P1–P4 和 B1–B7")
	_check(train["max_speed_kmh"] > GameData.load_route()["speed_limit_kmh"], "列車可以開得比限速快")


func _test_braking() -> void:
	var dry := _braking_distance(1.0)
	var wet := _braking_distance(RunConditions.WEATHERS["rain"]["brake"])
	_check(dry > 170.0 and dry < 215.0, "時速 80 用 B7 煞停約需 %.0f 公尺" % dry)
	_check(wet > dry * 1.05 and wet < dry * 1.15, "雨天煞停距離變長（%.0f 公尺）" % wet)
	var train := TrainSim.new(GameData.load_train())
	for i in 600:
		train.step(DT, -25.0)
	_check(train.is_stopped(), "煞車停妥後，在下坡不會溜走")


func _braking_distance(brake_factor: float) -> float:
	var train := TrainSim.new(GameData.load_train(), brake_factor)
	train.speed_mps = 80.0 / 3.6
	train.notch = -train.brake_notches
	while not train.is_stopped():
		train.step(DT, 0.0)
	return train.position_m


func _test_overspeed() -> void:
	var session := DriveSession.new(GameData.load_train(), GameData.load_route())
	var train := session.train
	train.notch = train.power_notches
	var top := 0.0
	while train.position_m < 1700.0 and not session.ats.is_slowing:
		session.step(DT)
		top = maxf(top, train.speed_mps * 3.6)
	_check(top > 112.0, "可以超過 110（到 %.0f km/h）" % top)
	_check(session.ats.is_slowing, "超速 3 秒後 ATS 自動減速")
	while session.ats.is_slowing:
		session.step(DT)
	_check(train.speed_mps * 3.6 > 109.0 and train.speed_mps * 3.6 <= 110.0, "減到限速以下就放開，不會煞停")
	_check(session.score.points_of(Score.Item.SAFETY) == 15, "超速被減速扣 5 分")


func _test_score() -> void:
	var perfect := Score.new(2)
	perfect.add_station(true, 0.3, -10.0)
	perfect.add_station(true, -0.5, 15.0)
	_check(perfect.total() == 100, "停準又準點是 100 分")
	var late := Score.new(2)
	late.add_station(true, 0.0, 26.0)
	_check(late.points_of(Score.Item.TIME) == 27, "晚 26 秒扣 3 分")
	var off := Score.new(2)
	off.add_station(true, 3.0, 0.0)
	_check(off.points_of(Score.Item.STOP) == 15, "誤差 3 公尺，該站停車 0 分")
	var missed := Score.new(2)
	missed.add_station(false, 20.0, 0.0)
	missed.add_station(false, 20.0, 0.0)
	for i in 9:
		missed.add_rough("")
		missed.add_signal_trip()
	_check(missed.total() == 0, "分數最低是 0，不會變負數")


func _test_ride_and_fail() -> void:
	var session := DriveSession.new(GameData.load_train(), GameData.load_route())
	var train := session.train
	for stop_notch: int in [-5, -3, train.emergency_notch]:
		train.notch = train.power_notches
		for i in 300:
			session.step(DT)
		train.notch = stop_notch
		while not train.is_stopped():
			session.step(DT)
	_check(session.score.points_of(Score.Item.SMOOTH) == 12, "B5 停車和緊急煞車各扣 4 分，B3 不扣")
	var parked := {"front_train": {"length_m": 80, "start_m": 800, "moves": []}}
	session = DriveSession.new(GameData.load_train(), GameData.load_route(), 1.0, parked)
	train = session.train
	var ticks := 0
	while not session.is_finished and ticks < 60 * 600:
		ticks += 1
		train.notch = train.power_notches
		if session.ats.is_tripped and train.is_stopped():
			train.notch = -1
			session.ats.reset(train)
		session.step(DT)
	_check(session.is_failed and session.ats.trip_count == 3, "ATS 緊急煞車 3 次就失敗")


func _test_direction() -> void:
	var train := TrainSim.new(GameData.load_train())
	train.direction = TrainSim.NEUTRAL
	train.notch = train.power_notches
	for i in 300:
		train.step(DT, 0.0)
	_check(train.is_stopped() and train.position_m == 0.0, "N 檔推加速也不會動")
	_check(not train.can_change_direction(), "把手在加速段時不能切換方向")
	train.notch = 0
	_check(train.can_change_direction(), "停車又收回把手，就能切換方向")
	train.direction = TrainSim.BACKWARD
	train.notch = train.power_notches
	for i in 1800:
		train.step(DT, 0.0)
	_check(train.position_m < 0.0, "B 檔會往後退")
	_check(train.speed_mps * 3.6 > 20.0 and train.speed_mps * 3.6 < 26.0, "倒車最高約 25 km/h")
	_check(not train.can_change_direction(), "行駛中不能切換方向")


func _test_overshoot_and_reverse() -> void:
	var session := DriveSession.new(GameData.load_train(), GameData.load_route())
	var train := session.train
	session.departed = true
	train.position_m = 1812.0
	for i in 180:
		session.step(DT)
	_check(session.next_station == 1 and session.needs_adjustment(), "停過頭 12 公尺還不算到站，會提示倒車")
	train.direction = TrainSim.BACKWARD
	var ticks := 0
	while session.next_station == 1 and ticks < 60 * 120:
		ticks += 1
		var left := train.position_m - 1800.0
		if left < 0.6:
			train.notch = -3
		else:
			train.notch = 1 if train.speed_mps < minf(2.0, left * 0.25) else -2
		session.step(DT)
	_check(session.next_station == 2 and session.results[0]["stopped"], "倒車修正後算到站（誤差 %.1f 公尺）" % session.results[0]["error_m"])
	_check(session.ats.trip_count == 0, "倒車不會觸發 ATS")
	train.direction = TrainSim.BACKWARD
	train.position_m = -15.0
	train.notch = train.power_notches
	for i in 1200:
		session.step(DT)
	_check(train.position_m >= -20.0, "不會倒車超出起點")


func _test_sounds() -> void:
	for key: String in ["motor", "inverter", "rolling", "brake", "curve", "rain", "crossing", "passing", "crowd"]:
		var wav: AudioStreamWAV = load("%s%s_loop.wav" % [SoundBox.FOLDER, key])
		SoundBox.make_endless(wav)
		_check(wav.loop_mode == AudioStreamWAV.LOOP_FORWARD and wav.loop_end > wav.mix_rate, "%s 聲音會循環播放" % key)
	for key: String in ["air_release", "air_apply", "air_emergency", "notch_click", "reverser_clunk", "fault", "rail_joint", "wiper", "signal_better", "signal_worse", "door_open", "door_close", "doors_closing"]:
		var wav: AudioStreamWAV = load(SoundBox.FOLDER + key + ".wav")
		_check(wav.loop_mode == AudioStreamWAV.LOOP_DISABLED, "%s 聲音只響一次" % key)
	var train := TrainSim.new(GameData.load_train())
	train.notch = -3
	var light := train.brake_demand()
	train.notch = -7
	_check(train.brake_demand() > light and light > 0.0, "煞車越重，放氣判斷的力道越大")
	train.notch = train.power_notches
	_check(train.brake_demand() == 0.0, "加速時沒有煞車力道")
	train.emergency_override = true
	_check(train.is_emergency_braking() and is_equal_approx(train.brake_demand(), 1.0), "ATS 緊急煞車也會放氣")


func _test_route_sounds() -> void:
	var route := Route.new(GameData.load_route())
	_check(not route.is_on_curve(2499.0, 80.0) and route.is_on_curve(2500.0, 80.0), "進彎道才有彎道聲")
	_check(route.is_on_curve(2979.0, 80.0) and not route.is_on_curve(2981.0, 80.0), "車尾離開彎道後聲音才停")
	var hits := 0
	for i in 1000:
		if RouteSound.crossed_joint(i * 0.1, (i + 1) * 0.1, 2.0):
			hits += 1
	_check(hits == 4, "100 公尺壓過 4 個接縫")
	_check(RouteSound.crossed_joint(2.1, 1.9, 2.0), "倒車壓過接縫也有聲音")
	var session := DriveSession.new(GameData.load_train(), GameData.load_route(), 1.0, GameData.load_traffic()["delayed"])
	session.train.position_m = 2000.0
	_check(RouteSound.next_aspect(session) == SignalSystem.Aspect.YELLOW, "前車延誤時，提示音看得到前方黃燈")


func _test_limits() -> void:
	var route := Route.new(GameData.load_route())
	_check(route.limit_at(2499.0, 80.0) == 110.0, "進彎前限速 110")
	_check(route.limit_at(2500.0, 80.0) == 75.0, "進彎後限速 75")
	_check(route.limit_at(2979.0, 80.0) == 75.0, "車尾還在彎道時仍限速 75")
	_check(route.limit_at(2980.0, 80.0) == 110.0, "車尾出彎後恢復 110")


func _test_overrun() -> void:
	var session := DriveSession.new(GameData.load_train(), GameData.load_route())
	session.train.notch = session.train.power_notches
	for i in int(600 / DT):
		session.step(DT)
	_check(session.is_finished, "完全不煞車也會在終點結束")
	_check(not session.results[-1]["stopped"], "衝過終點不算停準")


## 用簡單規則從北山開到高浜，確認表定時間做得到、也停得準。
func _test_full_run(weather: String, traffic: String, random_seed: int) -> void:
	var brake: float = RunConditions.WEATHERS[weather]["brake"]
	var session := DriveSession.new(GameData.load_train(), GameData.load_route(), brake, GameData.load_traffic()[traffic], random_seed)
	print("—— %s、%s、第 %d 種 ——" % [RunConditions.WEATHERS[weather]["name"], GameData.load_traffic()[traffic]["name"], random_seed])
	var train := session.train
	var top_over := 0.0
	var ticks := 0
	while not session.is_finished and ticks < int(900 / DT):
		ticks += 1
		var waiting: bool = train.is_stopped() and session.next_station > 1 \
				and session.elapsed_s < session.results[-1]["depart_s"]
		if train.is_stopped() and session.platform.can_open:
			train.notch = -train.brake_notches
			if not session.platform.is_served or (session.platform.is_flow_done() and session.platform.state == PlatformStop.DoorState.OPEN):
				session.toggle_doors()
		if not session.platform.is_closed():
			waiting = true
		train.notch = -train.brake_notches if waiting else _drive(session)
		session.step(DT)
		top_over = maxf(top_over, train.speed_mps * 3.6 - session.current_limit_kmh())
	_check(session.is_finished, "能從北山開到高浜")
	_check(top_over < 1.0, "全程沒有明顯超速（最多超過 %.1f km/h）" % maxf(0.0, top_over))
	_check(session.ats.trip_count == 0, "ATS 沒有介入")
	_check(session.score.total() >= 90, "照規矩開可以拿高分（%d 分）" % session.score.total())
	for result in session.results:
		print("      %s：停車誤差 %+.2f 公尺，比表定 %+.0f 秒" % [result["name"], result["error_m"], result["late_s"]])
		_check(result["stopped"] and absf(result["error_m"]) < 1.0, "%s 停準" % result["name"])
		_check(absf(result["late_s"]) <= 15.0, "%s 準點（誤差 15 秒內）" % result["name"])


func _drive(session: DriveSession) -> int:
	var train := session.train
	var target := session.current_limit_kmh() / 3.6 - 0.6
	var limit := session.route.next_limit(train.position_m, 600.0)
	if not limit.is_empty():
		target = minf(target, _approach(limit["from_m"] - train.position_m, limit["limit_kmh"] / 3.6 - 0.6))
	target = minf(target, _approach(session.distance_to_target() - 0.1, 0.0))
	if session.ats.ceiling_kmh < INF:
		target = minf(target, (session.ats.ceiling_kmh - 7.0) / 3.6)
	var gap := target - train.speed_mps
	if gap > 0.4:
		return train.power_notches
	if gap > 0.0:
		return 0
	return maxi(-train.brake_notches, -4 + int(gap * 6.0))


func _approach(distance: float, end_speed: float) -> float:
	return sqrt(end_speed * end_speed + 2.0 * 0.6 * maxf(distance, 0.0))


func _test_signals() -> void:
	var signals := SignalSystem.new(GameData.load_route()["signals_m"], 4200.0)
	var front := FrontTrain.new({"length_m": 80, "start_m": 3000, "moves": []})
	signals.update(front)
	var red := SignalSystem.Aspect.RED
	var yellow := SignalSystem.Aspect.YELLOW
	var green := SignalSystem.Aspect.GREEN
	_check(signals.aspects.slice(4, 9) == [green, yellow, red, green, green], "前車後方依序是紅、黃、綠")
	front.position_m = 3440.0
	signals.update(front)
	_check(signals.aspects.slice(5, 9) == [yellow, red, red, green], "前車跨在兩個區間時，兩架都是紅燈")


func _test_ats_curve() -> void:
	var signals := SignalSystem.new([1000.0], 4200.0)
	signals.aspects[0] = SignalSystem.Aspect.RED
	var ats := Ats.new()
	_check(absf(1000.0 - 464.0 - _distance_for_ceiling(ats, 80.0)) < 1.5, "時速 80 時，約在紅燈前 464 公尺開始要求減速")
	_check(ats._braking_curve(0.0, 45.0) == 45.0, "黃燈以 45 通過")


func _distance_for_ceiling(ats: Ats, kmh: float) -> float:
	var position := 0.0
	while ats._braking_curve(1000.0 - position - Ats.RED_MARGIN_M, 0.0) > kmh:
		position += 0.5
	return position


## 用亂開、一直全速、前車不動等情況硬闖，確認永遠不會越過紅燈。
func _test_never_passes_red() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 1
	var parked := {"front_train": {"length_m": 80, "start_m": 3000, "moves": []}}
	var delayed: Dictionary = GameData.load_traffic()["delayed"]
	var passed_red := 0
	var trips := 0
	var closest := INF
	var runs := 36
	for run in runs:
		var brake := 0.9 if run % 2 == 0 else 1.0
		var traffic := parked if run % 3 == 0 else delayed
		if run % 3 == 2:
			traffic = {"front_train": {"length_m": 80, "start_m": random.randf_range(500, 4000), "moves": []}}
		if run % 4 == 1:
			traffic = GameData.load_traffic()["clear"]
		var full_power := run < 9
		var session := DriveSession.new(GameData.load_train(), GameData.load_route(), brake, traffic, run)
		session.max_trips = 1000000
		var train := session.train
		for tick in 30 * 420:
			if session.is_finished:
				break
			if full_power:
				train.notch = train.power_notches
			elif tick % 60 == 0:
				train.notch = random.randi_range(-3, train.power_notches)
			if session.ats.is_tripped and train.is_stopped():
				train.notch = -1
				session.ats.reset(train)
			if not full_power and tick % 900 == 0 and train.is_stopped():
				train.notch = 0
				train.direction = TrainSim.BACKWARD if random.randf() < 0.3 else TrainSim.FORWARD
			var before := session.signals.next_index(train.position_m)
			var was_red := before != -1 and session.signals.aspects[before] == SignalSystem.Aspect.RED
			session.step(1.0 / 30.0)
			if was_red:
				var gap := session.signals.positions[before] - train.position_m
				closest = minf(closest, gap)
				if gap <= 0.0:
					passed_red += 1
		trips += session.ats.trip_count
	_check(trips > 0, "亂開時 ATS 有介入（%d 次）" % trips)
	_check(passed_red == 0, "%d 種亂開方式都沒有闖紅燈（最近停在紅燈前 %.1f 公尺）" % [runs, closest])


func _stopped_at_hashimoto() -> DriveSession:
	var session := DriveSession.new(GameData.load_train(), GameData.load_route(), 1.0, {}, 3)
	session.departed = true
	session.train.position_m = 1799.8
	session.train.notch = -4
	for i in 90:
		session.step(DT)
	return session


func _test_doors() -> void:
	var session := _stopped_at_hashimoto()
	var platform := session.platform
	_check(platform.can_open and platform.is_closed(), "停準後可以開門")
	session.toggle_doors()
	for i in 180:
		session.step(DT)
	session.train.notch = session.train.power_notches
	for i in 120:
		session.step(DT)
	_check(session.train.is_stopped(), "車門開著時推加速也不會動")
	session.train.notch = -4
	for i in 60 * 30:
		session.step(DT)
	_check(platform.is_flow_done(), "30 秒內乘客可以上下完")
	var expected := ServicePeriod.OFF_PEAK["first_load"] - platform.leaving + platform.boarding
	session.toggle_doors()
	for i in 300:
		session.step(DT)
	_check(platform.is_closed() and platform.on_board == expected, "關門後車上 %d 人，人數正確" % platform.on_board)
	_check(session.score.points_of(Score.Item.SMOOTH) == 20, "正常開關門不扣分")
	session.toggle_doors()
	_check(platform.is_closed(), "同一站不會再開第二次門")
	session = _stopped_at_hashimoto()
	session.toggle_doors()
	for i in 150:
		session.step(DT)
	session.toggle_doors()
	_check(session.score.points_of(Score.Item.SMOOTH) == 15, "乘客沒上下完就關門扣 5 分")
	session = _stopped_at_hashimoto()
	session.train.notch = 4
	for i in 360:
		session.step(DT)
	_check(session.score.points_of(Score.Item.SMOOTH) == 15 and not session.platform.can_open, "沒開門就離站扣 5 分")
	session = DriveSession.new(GameData.load_train(), GameData.load_route())
	session.toggle_doors()
	_check(session.platform.is_closed(), "不在月台不能開門")


func _test_departure_signal() -> void:
	var session := _stopped_at_hashimoto()
	var red := SignalSystem.Aspect.RED
	_check(session.signals.aspects[4] == red, "停在月台時，出發號誌是紅燈")
	session.toggle_doors()
	while not session.platform.is_flow_done():
		session.step(DT)
	session.toggle_doors()
	while not session.platform.is_closed():
		session.step(DT)
	session.step(DT)
	_check(session.elapsed_s < 140.0 and session.signals.aspects[4] == red, "門關好但發車時間還沒到，仍是紅燈")
	while session.elapsed_s < 140.0:
		session.step(DT)
	session.step(DT)
	_check(session.signals.aspects[4] == SignalSystem.Aspect.GREEN, "發車時間到了轉綠燈")
	_check(session.ats.trip_count == 0, "停在月台時的紅燈不會觸發 ATS")
	session = _stopped_at_hashimoto()
	session.train.notch = 4
	for i in 60 * 30:
		session.step(DT)
	_check(session.ats.trip_count > 0 and session.train.position_m < 1860.0, "紅燈就出發會被 ATS 擋下（停在 %.0f 公尺，號誌在 1860）" % session.train.position_m)
	session.train.notch = -4
	session.ats.reset(session.train)
	while session.elapsed_s < 141.0:
		session.step(DT)
	_check(session.signals.aspects[4] == SignalSystem.Aspect.GREEN and not session.ats.is_tripped, "被擋下後，發車時間到了會轉綠燈，不會卡住")


func _test_conditions() -> void:
	RunConditions.time_choice = "dusk"
	RunConditions.weather_choice = RunConditions.RANDOM
	var seen := {}
	for i in 200:
		RunConditions.prepare()
		seen[RunConditions.weather] = true
	_check(seen.size() == 4 and RunConditions.time == "dusk", "隨機天氣會抽到四種，沒選隨機的時間不變")
	_check(RunConditions.clock(110.0) == "17:31:50", "黃昏從 17:30 開始計時")
	_check(RunConditions.period() == ServicePeriod.PEAK, "黃昏是尖峰")
	for expected: Array in [["morning", "07:00:00", "尖峰"], ["day", "09:00:00", "離峰"], ["noon", "12:00:00", "離峰"], ["night", "19:00:00", "離峰"]]:
		RunConditions.time = expected[0]
		_check(RunConditions.clock(0.0) == str(expected[1]) and RunConditions.period()["name"] == expected[2], "%s 開始，屬於%s" % [expected[1], expected[2]])
	# 尖峰人最多時，也要能在表定停車時間內上下完再關門。
	var most: int = ServicePeriod.PEAK["waiting"].y + ServicePeriod.PEAK["leaving"].y
	var needed := most / PlatformStop.FLOW_PER_S + PlatformStop.OPEN_S + PlatformStop.CLOSE_CHIME_S + PlatformStop.CLOSE_S
	var middle: Dictionary = GameData.load_route()["stations"][1]
	_check(needed < middle["depart_s"] - middle["arrive_s"], "尖峰停站 %.0f 秒做得完" % needed)
	RunConditions.time_choice = "day"
	RunConditions.weather_choice = "clear"
	RunConditions.prepare()


## 六種起訖站，自動駕駛都要能開完；反方向的路線要和原本的左右前後相反。
func _test_sections() -> void:
	var config := GameData.load_route()
	for pair: Vector2i in [Vector2i(0, 1), Vector2i(1, 2), Vector2i(2, 0), Vector2i(2, 1), Vector2i(1, 0)]:
		for kind: String in ["clear", "delayed"]:
			var route := RoutePlan.route_for(config, pair.x, pair.y)
			var session := DriveSession.new(GameData.load_train(), route, 1.0, RoutePlan.traffic_for(GameData.load_traffic()[kind], config, route), 3)
			var stops := absi(pair.x - pair.y)
			_run_automatically(session)
			_check(session.is_finished and session.results.size() == stops and session.results[-1]["name"] == config["stations"][pair.y]["name"]
					and session.ats.trip_count == 0 and session.score.total() >= 90,
					"%s開到%s（%s）：%d 分" % [config["stations"][pair.x]["name"], config["stations"][pair.y]["name"], kind, session.score.total()])
	var back := Route.new(RoutePlan.route_for(config, 2, 0))
	_check(back.gradient_at(750.0) == 25.0 and back.limit_at(1500.0, 80.0) == 75.0, "反方向時，下坡變上坡，彎道位置對應")
	_check(config["stations"][0]["name"] == "北山", "換算反方向不會改到原本的資料")
	_check(RoutePlan.record_key("demo", config, 0, 2) == "demo" and RoutePlan.record_key("demo", config, 2, 0) != "demo", "全程沿用原本的最佳紀錄")


func _run_automatically(session: DriveSession, seconds := 900.0) -> void:
	session.train.direction = TrainSim.NEUTRAL
	var autopilot := Autopilot.new()
	autopilot.engage(session.train.notch)
	var ticks := 0
	while not session.is_finished and ticks < int(seconds / DT):
		ticks += 1
		session.train.notch = autopilot.drive(session, DT)
		session.step(DT)


## 結算後按「繼續」，還能開車，分數不變，也不會再結算一次。
func _test_continue() -> void:
	var session := DriveSession.new(GameData.load_train(), RoutePlan.route_for(GameData.load_route(), 0, 1), 1.0, {}, 3)
	_run_automatically(session)
	var points := session.score.total()
	session.continue_free()
	_run_automatically(session, 260.0)
	_check(not session.is_finished and session.results[-1]["name"] == "高浜", "只開到橋本，繼續後可以再開到高浜")
	session.train.notch = session.train.emergency_notch
	session.score.add_rough("")
	_check(session.score.total() == points, "繼續開的時候分數不變")
	session.platform.close()
	session.train.direction = TrainSim.FORWARD
	for i in 60 * 60:
		session.train.notch = session.train.power_notches
		session.step(DT)
	_check(session.train.position_m <= session.route.length_m + Yard.BUFFER_M and session.is_past_last(), "開過終點後，不會衝過鐵軌盡頭")


func _test_power() -> void:
	var session := DriveSession.new(GameData.load_train(), GameData.load_route())
	var train := session.train
	train.notch = train.power_notches
	for i in 60 * 12:
		session.step(DT)
	_check(session.power.voltage < PowerSupply.NO_LOAD_V - 20.0 and session.power.current_a > 900.0, "加速時電流變大、電壓下降（%.0f 安培、%.0f 伏特）" % [session.power.current_a, session.power.voltage])
	var speed := train.speed_mps
	session.power.toggle_pantograph()
	for i in 60 * 5:
		session.step(DT)
	_check(train.speed_mps <= speed + 1.0 and session.power.voltage < 1.0 and train.effort_mps2 <= 0.0, "集電弓降下後沒有電，不能加速")
	session.power.toggle_pantograph()
	for i in 60 * 5:
		session.step(DT)
	_check(train.effort_mps2 > 0.5, "集電弓升起後恢復加速")
	var train_a := TrainSim.new(GameData.load_train())
	train_a.speed_mps = 25.0
	train_a.notch = -7
	for i in 60:
		train_a.step(DT, 0.0)
	var alone := PowerSupply.new([0.0], 136.0)
	var shared := PowerSupply.new([0.0], 136.0)
	for i in 60:
		alone.update(train_a, 60, 0, DT)
		shared.update(train_a, 60, 2, DT)
	_check(alone.is_regen_lost and shared.is_regenerating and shared.current_a < alone.current_a, "附近有其他列車時，回生的電才送得出去")
	_check(alone.voltage < 1800.0, "回生時電壓不超過 1800 伏特")


func _test_weather_shift() -> void:
	var shift := WeatherShift.new("clear", 4)
	var seen := {}
	var last_fog := shift.value("fog")
	var is_smooth := true
	for i in 60 * 1200:
		shift.update(DT)
		seen[shift.nearest()] = true
		is_smooth = is_smooth and absf(shift.value("fog") - last_fog) < 0.0002
		last_fog = shift.value("fog")
	_check(seen.size() == 4 and is_smooth, "隨機天氣會慢慢變化，四種都會出現")


func _test_road_traffic() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 5
	var traffic := RoadTraffic.new([-5.6, -10.0], [8.4, 4.0], ServicePeriod.PEAK["road_s"], random)
	var crossed := 0
	var bad := 0
	var overlaps := 0
	var longest := 0
	var was_occupied := false
	for i in 60 * 600:
		# 每 100 秒有 45 秒在警報。
		var cycle := fmod(i * DT, 100.0)
		traffic.update(cycle < 45.0, DT)
		var occupied := traffic.is_track_occupied()
		crossed += 1 if occupied and not was_occupied else 0
		was_occupied = occupied
		# 警報 15 秒後柵欄完全放下，這時軌道上不能有車。
		bad += 1 if occupied and cycle > 12.0 and cycle < 45.0 else 0
		for lane in traffic.lanes:
			longest = maxi(longest, lane.size())
			for k in range(1, lane.size()):
				if lane[k]["s"] > lane[k - 1]["s"] - RoadTraffic.LENGTHS[lane[k - 1]["kind"]]:
					overlaps += 1
	_check(crossed > 30, "柵欄打開時車輛會通過平交道（10 分鐘 %d 批）" % crossed)
	_check(bad == 0, "柵欄放下時軌道上沒有車")
	_check(overlaps == 0 and longest < 20, "車輛排隊時不會重疊")


func _test_crossing_and_oncoming() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 1
	var train := TrainSim.new(GameData.load_train())
	var oncoming := OncomingTrain.new(random, ServicePeriod.OFF_PEAK["oncoming_s"])
	var crossing := Crossing.new(2000.0)
	train.speed_mps = 110.0 / 3.6
	var warned_s := 0.0
	while train.position_m < 2000.0:
		train.position_m += train.speed_mps * DT
		crossing.update(train, oncoming, DT)
		warned_s += DT if crossing.is_warning else 0.0
	_check(absf(warned_s - 35.0) < 1.0 and crossing.closed == 1.0, "時速 110 時，平交道在 %.0f 秒前開始警報，列車到達時柵欄已放下" % warned_s)
	train.position_m = 2081.0
	for i in 300:
		crossing.update(train, oncoming, DT)
	_check(crossing.closed == 0.0 and not crossing.is_warning, "車尾通過後柵欄打開")
	train.position_m = 0.0
	var met := false
	for i in 60 * 90:
		oncoming.update(0.0, DT)
		met = met or oncoming.is_beside(0.0)
	_check(met, "會和對向列車交會")


func _test_holds() -> void:
	var route := Route.new(GameData.load_route())
	var seen := {}
	for random_seed in 200:
		var random := RandomNumberGenerator.new()
		random.seed = random_seed
		var signals := SignalSystem.new(GameData.load_route()["signals_m"], route.length_m)
		var holds := SignalHolds.new(route, signals, random)
		_failures += 0 if holds.remaining.size() in [1, 2] else 1
		for index: int in holds.remaining:
			seen[index] = true
	_check(seen.size() == 7 and not seen.has(0) and not seen.has(4), "隨機紅燈會出現在每一架號誌，出發號誌除外")
	var session := DriveSession.new(GameData.load_train(), GameData.load_route(), 1.0, GameData.load_traffic()["clear"], 1)
	var index: int = session.holds.remaining.keys()[0]
	var order := []
	session.train.position_m = session.signals.positions[index] - 200.0
	for i in 60 * 60:
		session._update_signals(DT)
		if order.is_empty() or order[-1] != session.signals.aspects[index]:
			order.append(session.signals.aspects[index])
	_check(order == [SignalSystem.Aspect.RED, SignalSystem.Aspect.YELLOW, SignalSystem.Aspect.GREEN], "隨機紅燈放行時，依序是紅、黃、綠")
	var first := DriveSession.new(GameData.load_train(), GameData.load_route(), 1.0, {})
	_check(first.holds == null, "前車延誤時沒有另外的隨機紅燈")


func _test_camera() -> void:
	var rig := CameraRig.new()
	var line := Route.new(GameData.load_route())
	var geometry := TrackGeometry.new(line)
	var eye := rig.transform_at(500.0, geometry, line).origin
	_check(eye.distance_to(geometry.at(500.0) * CameraRig.EYE) < 0.01, "駕駛室視角在駕駛座")
	rig.next_view()
	var inside := CameraRig.saloon_at(500.0, geometry).affine_inverse() * rig.transform_at(500.0, geometry, line).origin
	_check(absf(inside.x) < Saloon.HALF_WIDTH and inside.y > Saloon.FLOOR_Y and inside.y < Saloon.CEILING_Y, "車廂內視角在車廂裡面")
	rig._zoom(0.0001)
	_check(absf(rig._walk_z) <= CameraRig.SALOON_WALK_M, "在車廂裡走動不會穿過兩端的牆")
	rig.next_view()
	rig._pitch = CameraRig.MAX_PITCH
	rig._distance = CameraRig.MAX_DISTANCE
	_check(rig.transform_at(500.0, geometry, line).origin.y > 0.5, "車外視角不會鑽進地面")
	rig._zoom(0.0001)
	_check(rig._distance == CameraRig.MIN_DISTANCE, "拉近有下限")
	rig.next_view()
	rig.next_view()
	_check(rig.view == CameraRig.View.CAB, "四種視角輪流切換")
	rig.free()


## 自動駕駛從頭開到尾，隨機紅燈、延誤和雨天都要停準、準點、不觸發 ATS。
func _test_autopilot(random_seed: int) -> void:
	var brake: float = RunConditions.WEATHERS["rain" if random_seed % 2 == 1 else "clear"]["brake"]
	var traffic := "delayed" if random_seed % 6 == 5 else "clear"
	var session := DriveSession.new(GameData.load_train(), GameData.load_route(), brake, GameData.load_traffic()[traffic], random_seed, ServicePeriod.PEAK if random_seed % 4 < 2 else ServicePeriod.OFF_PEAK)
	session.train.direction = TrainSim.NEUTRAL
	var autopilot := Autopilot.new()
	autopilot.engage(session.train.notch)
	var changes := 0
	var ticks := 0
	while not session.is_finished and ticks < int(900 / DT):
		ticks += 1
		var notch := autopilot.drive(session, DT)
		changes += 1 if notch != session.train.notch else 0
		session.train.notch = notch
		session.step(DT)
	var summary := PackedStringArray()
	for result in session.results:
		summary.append("%+.1f 公尺 %+.0f 秒" % [result["error_m"], result["late_s"]])
	_check(session.is_finished and session.ats.trip_count == 0 and session.score.total() >= 90,
			"自動駕駛第 %d 種（%s）：%d 分，%s，換段 %d 次，警告後緊急煞車 %d 次" % [random_seed, traffic, session.score.total(), "、".join(summary), changes, session.ats.trip_count])


## 玩家停過頭、或速度太快時才交給自動駕駛，也要能處理。
func _test_autopilot_recovers() -> void:
	var session := DriveSession.new(GameData.load_train(), GameData.load_route())
	var autopilot := Autopilot.new()
	session.departed = true
	session.train.position_m = 1815.0
	autopilot.engage(session.train.notch)
	for i in 60 * 60:
		session.train.notch = autopilot.drive(session, DT)
		session.step(DT)
	_check(session.results.size() == 1 and session.results[0]["stopped"], "停過頭 15 公尺，自動駕駛會倒車修正")
	session = DriveSession.new(GameData.load_train(), GameData.load_route(), 1.0, {"front_train": {"length_m": 80, "start_m": 1000, "moves": []}})
	session.departed = true
	session.train.position_m = 100.0
	session.train.speed_mps = 90.0 / 3.6
	autopilot.engage(4)
	for i in 60 * 90:
		session.train.notch = autopilot.drive(session, DT)
		session.step(DT)
	_check(session.train.is_stopped() and session.train.position_m < 600.0 and not session.ats.is_tripped, "太快時交給自動駕駛，會停在紅燈前並完成復位（停在 %.0f 公尺，紅燈在 600）" % session.train.position_m)


## 真的開一局，檢查途中改設定，和不同視角聽到的聲音。會用到設定檔，檢查完放回原樣。
func _test_settings_while_driving() -> void:
	# 檢查時沒有真的視窗，給它手機橫放的大小。
	var old_size := root.size
	root.size = Vector2i(1280, 720)
	var kept: Variant = FileAccess.get_file_as_bytes(GameSettings.PATH) if FileAccess.file_exists(GameSettings.PATH) else null
	var before := GameSettings.to_backup()
	Quality.choose("smooth")
	Enhance.choice = "off"
	GameSettings.is_fps_shown = false
	GameSettings.is_map_shown = false
	RunConditions.start_choice = "ready"
	RunConditions.prepare()
	change_scene_to_file("res://scenes/game.tscn")
	await process_frame
	while current_scene == null or not current_scene.is_prepared:
		await process_frame
	var game := current_scene
	var hud: Node = game._hud
	_check(hud._auto.visible and not hud._pantograph.visible and not hud._minimap.visible, "駕駛室畫面有自動按鈕，不重複放集電弓開關，地圖先收起來")
	var ticker: LedTicker = hud._message
	hud.show_message("測試", 1.0)
	ticker._process(1.5)
	var is_running := ticker.visible
	ticker._process(3.0)
	_check(is_running and not ticker.visible, "跑馬燈會完整跑過一次才收起來")
	hud.set_paused(true)
	hud.get_node("%PauseSettings").pressed.emit()
	var panel: SettingsPanel = hud.get_node("%SettingsPanel")
	_check(panel.visible and paused and panel._categories._buttons.keys() == ["Picture", "Speed", "Sound", "About"], "暫停時可以打開設定，備份只在主畫面")
	for key: String in panel._categories._buttons:
		panel._categories._buttons[key].pressed.emit()
		var pages := panel.get_node("%Pages").get_children().filter(func(page: Control) -> bool: return page.visible)
		_check(pages.size() == 1 and pages[0].name == key, "設定分類「%s」只顯示自己那一頁" % SettingsPanel.CATEGORIES[key]["name"])
	var layers := func() -> int: return game.get_children().filter(func(node: Node) -> bool: return node is Enhance).size()
	panel._choose_enhance("clear")
	panel._choose_enhance("full")
	_check(layers.call() == 1 and root.scaling_3d_mode == Viewport.SCALING_3D_MODE_NEAREST and game.get_node("%WorldEnvironment").environment.glow_enabled, "途中打開畫質增強會馬上套用")
	panel._choose_enhance("off")
	panel._choose_fps("on")
	_check(layers.call() == 0 and root.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR and hud._fps.visible, "途中關掉畫質增強、打開 FPS 會馬上套用")
	panel.get_node("%CloseSettings").pressed.emit()
	hud.set_paused(false)
	var heard := {}
	for view: int in CameraRig.View.values():
		while game._rig.view != view:
			game._rig.next_view()
		for i in 240:
			game._station_sound.update_from(game.session, DT, game._rig.view == CameraRig.View.SALOON)
		await process_frame
		heard[view] = game._station_sound.is_loop_heard("crowd")
	# 點在畫面上的車門按鈕，要對到儀表上的同一個位置。
	while game._rig.view != CameraRig.View.CAB:
		game._rig.next_view()
	await process_frame
	await process_frame
	var cab: CabFrame = game._cab
	var button := Dashboard.DOOR_BUTTON.get_center()
	var tapped: Vector2 = cab._dashboard_spot(game._camera.unproject_position(cab._dash.global_transform * cab._dash.spot(button, DashModel.DOOR_Z)))
	_check(Dashboard.DOOR_BUTTON.has_point(tapped), "點立體的車門按鈕會對到同一顆按鈕")
	_check(heard.keys().all(func(view: int) -> bool: return heard[view] == (view == CameraRig.View.SALOON)), "只有車廂內視角聽得到人說話")
	paused = false
	unload_current_scene()
	root.size = old_size
	await process_frame
	GameSettings.restore(before)
	if kept == null:
		DirAccess.remove_absolute(GameSettings.PATH)
	else:
		var file := FileAccess.open(GameSettings.PATH, FileAccess.WRITE)
		file.store_buffer(kept)


## 會用到裝置上的設定和紀錄檔，檢查完放回原樣。
func _test_settings_backup() -> void:
	var kept := {}
	for path: String in [GameSettings.PATH, Records.PATH]:
		kept[path] = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null
		DirAccess.remove_absolute(path)
	var before := GameSettings.to_backup()
	Quality.choose("fine")
	Enhance.choice = "full"
	StationSound.style = "japan"
	GameSettings.is_fps_shown = true
	GameSettings.fps_limit = "30"
	GameSettings.is_map_shown = true
	GameSettings.map_window = Rect2(300, 40, 260, 240)
	GameSettings.map_span_m = 2000.0
	RunConditions.weather_choice = "rain"
	RunConditions.time_choice = "night"
	RunConditions.from_station = 2
	RunConditions.to_station = 0
	Records.submit("test", 80)
	var run := {"date": "2026-01-02 03:04:05", "from": "甲", "to": "乙", "points": 88, "parts": [25, 28, 15, 20], "is_failed": false, "is_auto": false, "is_record": true, "weather": "晴天", "time": "白天", "traffic": "暢通", "distance_m": 4200.0, "seconds": 300.0}
	Records.add_run(run)
	Records.add_run(run.merged({"date": "2026-01-03 00:00:00", "points": 70}, true))
	_check(Records.runs().size() == 2 and Records.runs()[0]["points"] == 70 and Records.runs()[1] == run, "每一趟都留下成績，新的在前面")
	_check(RecordsPanel.describe_total(Records.runs()) == "開過 2 趟　共 8.4 公里　駕駛 10 分鐘", "遊戲紀錄會算出累計")
	var backup := GameSettings.to_backup()
	GameSettings.restore(before)
	_check(Quality.choice == Quality.AUTO and not GameSettings.is_fps_shown and Records.best("test") == 80, "還原舊備份會換回設定，紀錄不會被刪掉")
	DirAccess.remove_absolute(Records.PATH)
	_check(GameSettings.restore(backup) and GameSettings.is_fps_shown and Engine.max_fps == 30 and Quality.level() == "fine" and RunConditions.weather_choice == "rain" and RunConditions.time_choice == "night" and RunConditions.from_station == 2 and RunConditions.to_station == 0 and Records.best("test") == 80 and Records.runs().size() == 2 and Records.runs()[1] == run, "備份可以完整還原設定、最佳紀錄和每趟成績")
	_check(Enhance.choice == "full", "備份也會記住畫質增強")
	_check(StationSound.style == "japan", "備份也會記住廣播風格")
	GameSettings.restore(before)
	_check(Enhance.choice == Enhance.DEFAULT, "畫質增強預設是關")
	_check(StationSound.style == "metro", "廣播預設是台灣捷運風格")
	var plain := Environment.new()
	var stage := Node.new()
	Enhance.add_to(stage, plain)
	_check(stage.get_child_count() == 0 and not plain.glow_enabled, "畫質增強選「關」時什麼都不加")
	stage.free()
	GameSettings.restore(backup)
	_check(GameSettings.is_map_shown and GameSettings.map_window == Rect2(300, 40, 260, 240) and GameSettings.map_span_m == 2000.0, "備份也會記住小地圖")
	Records.submit("test", 95)
	Records.add_run(run.merged({"date": "2026-01-04 00:00:00"}, true))
	GameSettings.restore(backup)
	_check(Records.best("test") == 95 and Records.runs().size() == 3, "還原時留下比較高的分數，成績不會重複也不會不見")
	Records.merge_runs([3, {}, run.merged({"date": "x", "points": 900}, true), run.merged({"date": "y", "parts": ["a", 1, 1, 1]}, true)])
	_check(Records.runs().size() == 3, "看不懂的成績會略過")
	var all_refused := true
	for text: String in ["", "abc", "[]", "{}", '{"app":"other","format":1,"settings":{},"best":{}}', '{"app":"signal-run","format":1,"settings":[],"best":{}}']:
		all_refused = all_refused and not GameSettings.restore(text)
	_check(all_refused and Quality.level() == "fine", "不是備份的檔案不會改到設定")
	GameSettings.restore('{"app":"signal-run","format":1,"settings":{"quality":"x","weather":3,"from":1,"to":1,"time":null},"best":{"test":900}}')
	_check(Quality.level() == "fine" and RunConditions.weather_choice == "rain" and RunConditions.from_station == 2 and Records.best("test") == 95, "備份裡不合理的值會略過")
	GameSettings.restore(before)
	for path: String in kept:
		DirAccess.remove_absolute(path)
		if kept[path] != null:
			FileAccess.open(path, FileAccess.WRITE).store_buffer(kept[path])
	var total := 0
	for item: Score.Item in Score.FULL:
		total += Score.FULL[item]
	_check(total == Score.MAX_POINTS, "各項配分加起來是滿分")


## 用固定的每秒畫面數跑幾秒，回傳第一個建議和花了多久。
func _advice_after(fps: float, seconds: float) -> Array:
	var watch := FrameWatch.new(120.0)
	for i in int(seconds * fps):
		var advice := watch.update(1.0 / fps)
		if advice != FrameWatch.Advice.KEEP:
			return [advice, i / fps]
	return [FrameWatch.Advice.KEEP, seconds]


func _test_packs() -> void:
	var broken := ""
	for key: String in Packs.all(Packs.ROUTES):
		RunConditions.choose_route(key)
		var stations: Array = GameData.load_route()["stations"]
		if RunConditions.to_station != stations.size() - 1 or GameData.load_traffic().is_empty():
			broken += " %s" % key
		for station: Dictionary in stations:
			for language in StationSound.LANGUAGES:
				for kind: String in StationSound.TEXT:
					var file := Packs.route_file(key, "voices/%s%s_%s.wav" % [language, kind, station["voice"]])
					if not ResourceLoader.exists(file):
						broken += " " + file
	for key: String in Packs.all(Packs.TRAINS):
		if not Packs.read(Packs.TRAINS, key).has("max_speed_kmh"):
			broken += " %s" % key
	_check(broken.is_empty(), "每個路線包和車種包都完整%s" % broken)
	var orders := []
	for style: String in StationSound.STYLES:
		var languages: Array = StationSound.STYLES[style]["order"].duplicate()
		languages.sort()
		orders.append(languages)
	_check(orders == [["", "en_", "zh_"], ["", "en_", "zh_"]] and ResourceLoader.exists(SoundBox.FOLDER + StationSound.MELODY + ".wav"), "每種廣播風格都會播三種語言，到站音樂也在")
	RunConditions.choose_route(Packs.DEFAULT_ROUTE)
	_check(GameData.record_key() == "demo", "內建的路線和車種沿用原本的最佳紀錄")
	RunConditions.train = "other"
	_check(GameData.record_key() == "demo@other", "別的車種有自己的最佳紀錄")
	RunConditions.train = Packs.DEFAULT_TRAIN
	var kept := GameSettings.to_backup()
	GameSettings.restore('{"app":"signal-run","format":1,"settings":{"route":"gone","train":"gone","from":1,"to":0},"best":{}}')
	_check(RunConditions.route == "demo" and RunConditions.train == "commuter" and RunConditions.from_station == 0 and RunConditions.to_station == 2, "備份裡的路線沒有安裝時，維持原本的選擇")
	GameSettings.restore(kept)


func _test_auto_quality() -> void:
	var slow := _advice_after(35.0, 60.0)
	_check(slow[0] == FrameWatch.Advice.LOWER and slow[1] < 12.0, "只有 35 FPS 時，%.0f 秒後建議調低畫質" % slow[1])
	_check(_advice_after(54.0, 120.0)[0] == FrameWatch.Advice.KEEP, "54 FPS 時維持原來的畫質")
	_check(_advice_after(60.0, 60.0)[0] == FrameWatch.Advice.RAISE, "一直很順時建議調高畫質")
	var limited := FrameWatch.new(60.0, 30)
	var is_steady := true
	for i in 30 * 40:
		is_steady = is_steady and limited.update(1.0 / 30.0) == FrameWatch.Advice.KEEP
	_check(is_steady, "上限設 30 時，30 FPS 不算太慢")
	var watch := FrameWatch.new(60.0)
	var is_kept := true
	for i in 60 * 30:
		is_kept = is_kept and watch.update(2.0 if i % 600 == 0 else 1.0 / 60.0) == FrameWatch.Advice.KEEP
	_check(is_kept, "切到別的 App 再回來，不會誤判成太慢")
	Quality.choose(Quality.AUTO)
	_check(Quality.raise_auto() and Quality.level() == "fine" and not Quality.raise_auto(), "自動畫質可以升到精緻為止")
	_check(Quality.lower_auto() and Quality.level() == "standard" and not Quality.raise_auto(), "精緻太慢時降回標準，不會再升上去")
	_check(Quality.lower_auto() and not Quality.lower_auto() and Quality.level() == "smooth", "最低降到流暢")
	Quality.choose("standard")
	_check(not Quality.lower_auto() and Quality.level() == "standard", "自己選的畫質不會被自動改掉")
	Quality.choose(Quality.AUTO)


func _test_windshield() -> void:
	var glass := Windshield.new()
	var swipes := [0]
	glass.swiped.connect(func() -> void: swipes[0] += 1)
	var pass_time := func(seconds: float, raining: bool) -> void:
		for i in roundi(seconds / DT):
			glass.update_from(raining, Color.WHITE, DT)
	pass_time.call(1.0, false)
	_check(swipes[0] == 0 and glass._phase == 0.0, "沒下雨時雨刷不會動")
	pass_time.call(10.0, true)
	_check(glass.is_on and glass.wetness == 1.0 and swipes[0] >= 4, "下雨後玻璃變濕，雨刷自己開始刷")
	pass_time.call(Windshield.CYCLE_S * 3.25, true)
	_check(swipes[0] >= 6 and glass.is_on, "下雨時雨刷來回刷")
	_check(glass._running_s > Windshield.CYCLE_S * 3.0 and glass._parked_s == 0.0, "連續刷的時候玻璃保持乾淨")
	glass.is_auto = false
	pass_time.call(Windshield.CYCLE_S, true)
	_check(glass._phase == 0.0 and glass._parked_s > 0.0, "關掉自動雨刷，會回到下面才停")
	glass.is_auto = true
	pass_time.call(3.0, true)
	pass_time.call(Windshield.DRYING_S + 1.0, false)
	_check(not glass.is_on and glass._phase == 0.0 and glass.wetness == 0.0, "雨停後玻璃會乾，雨刷自己停")
	glass.free()


func _test_startup() -> void:
	var session := DriveSession.new(GameData.load_train(), GameData.load_route(), 1.0, {}, 5, ServicePeriod.OFF_PEAK, true)
	session.go_cold()
	var wait := func(seconds: float) -> void:
		for i in roundi(seconds / DT):
			session.step(DT)
	session.train.notch = session.train.power_notches
	session.power.toggle_pantograph()
	wait.call(5.0)
	_check(session.train.is_stopped() and not session.power.is_raised and not session.is_ready_to_drive(), "冷車沒開斷路器，集電弓升不起來，也不會動")
	session.power.toggle_battery()
	wait.call(5.0)
	_check(session.train.is_stopped() and session.power.air == 0.0, "只開斷路器，還沒有空氣")
	session.power.toggle_pantograph()
	wait.call(PowerSupply.PANTOGRAPH_S + 3.0)
	_check(session.power.has_contact() and session.power.is_filling() and session.train.is_stopped(), "集電弓升起後開始打氣，壓力不夠時煞車鬆不開")
	wait.call(PowerSupply.FILL_S)
	_check(session.is_ready_to_drive() and session.train.speed_mps > 0.0 and session.score.total() == 100, "空氣夠了就能開車，啟動不扣分")
	var is_all_done := true
	for step in Startup.START:
		is_all_done = is_all_done and Startup.is_done(step, session, true, true)
	_check(is_all_done and not Startup.is_done(Startup.Step.BREAKERS_OFF, session, false, false), "啟動步驟都完成")
	session.train.notch = -7
	wait.call(20.0)
	session.train.direction = TrainSim.NEUTRAL
	session.power.toggle_battery()
	wait.call(PowerSupply.PANTOGRAPH_S + 1.0)
	is_all_done = true
	for step in Startup.SHUTDOWN:
		is_all_done = is_all_done and Startup.is_done(step, session, false, false)
	_check(is_all_done and not session.is_ready_to_drive(), "關掉斷路器後集電弓降下，收車完成")
	var kept := [RunConditions.start_choice, RunConditions.from_station, RunConditions.to_station]
	RunConditions.start_choice = "cold"
	RunConditions.from_station = 1
	for to: int in [0, 2]:
		RunConditions.to_station = to
		RunConditions.prepare()
		var run := DriveSession.new(GameData.load_train(), GameData.load_run_route(), 1.0, {}, 6, RunConditions.period(), RunConditions.is_from_yard)
		var start_m := run.train.position_m
		_run_automatically(run)
		_check(start_m < -300.0 and run.is_finished and run.results.size() == 1 and run.ats.trip_count == 0 and run.score.total() >= 90, "起站是橋本時，從%s的機廠空車開過去載客：%d 分" % [RunConditions.yard_station(), run.score.total()])
	RunConditions.start_choice = kept[0]
	RunConditions.from_station = kept[1]
	RunConditions.to_station = kept[2]
	RunConditions.prepare()


func _test_cab_switches() -> void:
	_check(VersionMark.text().ends_with(ProjectSettings.get_setting("application/config/version")), "版號水印跟著專案的版本")
	var spots: Array[Vector2] = []
	for id: int in CabSwitches.Id.values():
		spots.append(Vector2(400 + id * 95, 90))
	_check(CabSwitches.hit(Vector2(595, 100), spots) == 2 and CabSwitches.hit(Vector2(595, 300), spots) == -1, "點到開關附近才算，點窗外不會誤觸")
	var switches := CabSwitches.new()
	switches.build(0.1)
	switches.show_states({CabSwitches.Id.WIPER: true}, 1.0)
	_check(switches._levers[CabSwitches.Id.WIPER].rotation.x < 0.0 and switches._levers[CabSwitches.Id.FAN].rotation.x > 0.0, "開關的位置跟著列車狀態")
	switches.free()
	var glass := Windshield.new()
	glass.is_defogging = false
	for i in 60 * 70:
		glass.update_from(true, Color.WHITE, DT, 0.0, true)
	var fogged := glass.mist
	glass.is_defogging = true
	for i in 60 * 7:
		glass.update_from(true, Color.WHITE, DT, 0.0, true)
	_check(fogged == 1.0 and glass.mist == 0.0, "雨天關掉除霧會起霧，打開就變清楚")
	glass.free()
	_check(RainGlass.front_flow_at(0.0) == 1.0 and RainGlass.front_flow_at(100.0 / 3.6) < 0.0, "停車時水滴往下流，開快時被風往上推")


func _test_minimap() -> void:
	var session := DriveSession.new(GameData.load_train(), GameData.load_route(), 1.0, {}, 1)
	var map := Minimap.new()
	root.add_child(map)
	map.build(session, TrackGeometry.new(session.route))
	map.set_window(Rect2(5000, -50, 10, 10), Vector2.ZERO)
	var screen := map.get_viewport_rect()
	_check(screen.encloses(map.get_rect()) and map.size == Minimap.MIN_SIZE, "小地圖一定留在畫面裡，也不會太小")
	map.set_window(Rect2(200, 100, 240, 260), Vector2.ZERO)
	_drag_map(map, 0, Vector2(20, 10), Vector2(60, 40))
	_check(map.position == Vector2(260, 140) and map.is_following, "拖標題可以移動小地圖")
	_drag_map(map, 0, Vector2(235, 255), Vector2(80, 60))
	_check(map.size == Vector2(320, 320) and map.position == Vector2(260, 140), "拖右下角可以改變大小")
	var center := map._center
	_drag_map(map, 0, Vector2(100, 200), Vector2(0, 50))
	_check(not map.is_following and map._center.y < center.y, "在地圖裡拖動可以看別的地方")
	var span := map.span_m
	_touch_map(map, 0, Vector2(100, 200), true)
	_drag_map(map, 1, Vector2(200, 200), Vector2(100, 0))
	_touch_map(map, 0, Vector2(100, 200), false)
	_check(is_equal_approx(map.span_m, span / 2.0), "兩指張開可以放大")
	_touch_map(map, 0, Vector2(map.size.x - Minimap.HEADER_H * 1.5, 10), true)
	_touch_map(map, 0, Vector2(map.size.x - Minimap.HEADER_H * 1.5, 10), false)
	_check(map.span_m > span / 2.0, "按減號可以縮小")
	_touch_map(map, 0, Vector2(map.size.x - Minimap.HEADER_H * 2.5, 10), true)
	_touch_map(map, 0, Vector2(map.size.x - Minimap.HEADER_H * 2.5, 10), false)
	map.update_map()
	_check(map.is_following and map._center == center, "按準心會回到自己的列車")
	map.zoom(0.0001)
	_check(map.span_m == Minimap.MIN_SPAN_M, "放大有上限")
	map.free()


func _touch_map(map: Minimap, index: int, place: Vector2, pressed: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = index
	touch.position = place
	touch.pressed = pressed
	map._gui_input(touch)


## 一指從 from 拖一段距離。分成兩次，因為視窗移動後座標也會跟著變。
func _drag_map(map: Minimap, index: int, from: Vector2, amount: Vector2) -> void:
	_touch_map(map, index, from, true)
	var target := map.position + from
	for step in 2:
		target += amount / 2.0
		var drag := InputEventScreenDrag.new()
		drag.index = index
		drag.position = target - map.position
		map._gui_input(drag)
	_touch_map(map, index, target - map.position, false)


## 從終點站開回機廠、換端，再從機廠開到起站載客，一路開到訖站。
func _test_yard() -> void:
	var session := DriveSession.new(GameData.load_train(), GameData.load_route(), 1.0, {}, 5)
	_run_automatically(session)
	session.continue_free()
	_check(session.is_heading_to_yard() and session.target_station()["name"] == Yard.NAME, "終點站結算後，下一個目標是機廠")
	var arrivals := [0]
	session.yard_reached.connect(func() -> void: arrivals[0] += 1)
	_run_automatically(session, 200.0)
	_check(session.is_in_yard() and arrivals[0] == 1 and session.ats.trip_count == 0, "自動駕駛會停進機廠（還差 %.1f 公尺）" % session.distance_to_target())
	session.train.direction = TrainSim.FORWARD
	for i in 60 * 30:
		session.train.notch = session.train.power_notches
		session.step(DT)
	_check(session.train.position_m <= session.route.length_m + Yard.BUFFER_M, "機廠裡繼續加速也不會衝過車檔")

	var from := RunConditions.from_station
	var to := RunConditions.to_station
	RunConditions.prepare()
	RunConditions.from_station = 1
	RunConditions.to_station = 2
	var before := RunConditions.clock(400.0)
	RunConditions.turn_back(400.0)
	_check(RunConditions.from_station == 2 and RunConditions.to_station == 1 and RunConditions.is_from_yard, "換端後由終點站開回原本的起站")
	var back := DriveSession.new(GameData.load_train(), GameData.load_run_route(), 1.0, {}, 6, RunConditions.period(), true)
	_check(RunConditions.clock(back.elapsed_s) > before, "換端後時鐘接著走（%s → %s）" % [before, RunConditions.clock(back.elapsed_s)])
	_check(back.train.position_m < 0.0 and back.platform.on_board == 0, "從機廠出發時是空車")
	_run_automatically(back)
	_check(back.is_finished and back.results.size() == 1 and back.ats.trip_count == 0 and back.score.total() >= 90, "從機廠載客再開到訖站：%d 分" % back.score.total())
	RunConditions.prepare()
	RunConditions.from_station = from
	RunConditions.to_station = to
	_check(not RunConditions.is_from_yard and RunConditions.clock_shift_s == 0.0, "重新選路線時，時鐘恢復原本的開車時間")


func _test_faces() -> void:
	var cloth := Surfaces.coat("matte")
	var plain := PersonModel.make(3, false, cloth, false).surface_get_array_index_len(0)
	_check(PersonModel.make(3, false, cloth).surface_get_array_index_len(0) > plain and PersonModel.make_faces(cloth).size() == PersonModel.KINDS, "每一種乘客都有五官")


func _test_train_body() -> void:
	var body := TrainBody.new(MeshBatch.new(), false, TrainLook.new())
	var nose := body.on_nose(Vector2(0.0, 1.5)).origin
	var corner := body.on_nose(Vector2(1.39, 1.5)).origin
	_check(nose.z <= FrontTrainModel.CAR_LENGTH_M / 2.0 and corner.z < nose.z - 0.3 and corner.z >= TrainLook.new().nose_from, "車頭是有弧度的，而且不超出車長")
	var kept := Quality.choice
	var faces: Array[int] = []
	for quality: String in ["smooth", "fine"]:
		Quality.choice = quality
		Surfaces.prepare()
		var train := FrontTrainModel.new()
		train.build(2, false, FrontTrainModel.TAIL_LIGHT, true)
		train.set_doors(1.0)
		_check(train._leaves.size() == 12 and is_equal_approx(absf(train._leaves[0][0].position.z - train._leaves[0][1]), FrontTrainModel.DOOR_LEAF_M * 0.95), "%s：左側每一片門都會打開" % quality)
		var count := 0
		for node: MeshInstance3D in train.find_children("*", "MeshInstance3D", true, false):
			count += floori(node.mesh.get_faces().size() / 3.0)
		faces.append(count)
		train.free()
	Quality.choice = kept
	Surfaces.prepare()
	_check(faces[0] < faces[1] * 0.7, "流暢畫質的列車比較省力（%d 面，精緻 %d 面）" % faces)


func _test_surfaces() -> void:
	var all_there := true
	for name: String in Surfaces.PHOTOS:
		all_there = all_there and Surfaces.photo(name).albedo_texture != null
	for name: String in ["facade_flat", "facade_office", "facade_old", "facade_house", "facade_house_b", "train_side", "train_front"]:
		all_there = all_there and Surfaces.picture(name, 0.5, 0.0, true).emission_texture != null
	_check(all_there, "每一種材質的圖都找得到，窗戶也有夜晚的燈光")
	var dry := Surfaces.photo("asphalt").albedo_color.r
	Surfaces.set_wet(1.0)
	_check(Surfaces.photo("asphalt").albedo_color.r < dry, "下雨時地面變深")
	Surfaces.set_wet(0.0)
	_check(is_equal_approx(Surfaces.photo("asphalt").albedo_color.r, dry), "雨停後地面恢復")


func _test_dashboard() -> void:
	var session := DriveSession.new(GameData.load_train(), GameData.load_route())
	var dashboard := Dashboard.new()
	dashboard.update_from(session, DT)
	session.power.current_a = 1500.0
	var largest_step := 0.0
	for i in 120:
		var before := dashboard._amps
		dashboard.update_from(session, DT)
		largest_step = maxf(largest_step, dashboard._amps - before)
	session.train.notch = 3
	session.train.direction = TrainSim.FORWARD
	dashboard.update_from(session, DT)
	_check(dashboard._notch == 3 and dashboard._direction_now == TrainSim.FORWARD, "儀表的段位和方向跟把手同步")
	session.train.emergency_override = true
	dashboard.update_from(session, DT)
	_check(dashboard._notch == session.train.emergency_notch, "ATS 緊急煞車時，儀表也顯示緊急")
	var needles := dashboard.needles()
	_check(needles.size() == 4 and is_equal_approx(needles[0]["angle"], Dashboard.FROM_ANGLE) and needles[1]["angle"] > needles[2]["angle"] - TAU, "立體指針照儀表的數值轉動")
	var body := RoundMesh.new()
	body.stack(Transform3D.IDENTITY, RoundMesh.circle(24), [Vector2(2, 0), Vector2(2, 3), Vector2(1, 4)] as Array[Vector2], [Color.WHITE])
	var is_outward := true
	for i in body._points.size():
		is_outward = is_outward and body._normals[i].dot(body._points[i] - Vector3(0, 0, 1.0)) > 0.0
	for i in range(0, body._indices.size(), 3):
		var a := body._points[body._indices[i]]
		var facing := (body._points[body._indices[i + 2]] - a).cross(body._points[body._indices[i + 1]] - a)
		is_outward = is_outward and facing.dot(body._normals[body._indices[i]]) > 0.0
	_check(is_outward, "立體零件的表面都朝外")
	_check(is_equal_approx(DashboardGlass.reach(Vector2.RIGHT, Vector2.ZERO, 40.0, 50.0), 40.0) and is_equal_approx(DashboardGlass.reach(Vector2.RIGHT, Vector2(20, 0), 60.0, 50.0), 50.0) and is_equal_approx(DashboardGlass.reach(Vector2.LEFT, Vector2(20, 0), 60.0, 50.0), 40.0), "斜著看時，錶面被外框擋住的部分不會畫出來")
	_check(largest_step < 110.0 and absf(dashboard._amps - 1500.0) < 5.0, "電流突然變大時，指針慢慢追上（每格最多 %.0f 安培）" % largest_step)
	dashboard.free()


func _test_device() -> void:
	_check(not Device.is_large(Vector2i(2400, 1080), 420) and Device.is_large(Vector2i(1600, 2560), 320) and Device.is_large(Vector2i(2208, 1840), 420), "手機固定橫向，平板和摺疊機可以轉")
	_check(is_equal_approx(CameraRig.fov_for(55.0, 720.0), 55.0) and is_equal_approx(CameraRig.fov_for(55.0, 600.0), 55.0) and CameraRig.fov_for(55.0, 960.0) > 65.0, "畫面比較方時上下看得更多，手機不變")
	Quality.choose("smooth")
	_check(Quality.scale_for(1080) < 0.6 and Quality.scale_for(480) == 1.0 and Quality.is_simple(), "流暢畫質在高解析度的手機上會縮小 3D 畫面")
	var cheap_rain := RainGlass.new()
	_check(not cheap_rain.wiped.shader.code.contains("#define DETAIL") and cheap_rain.wiped.get_shader_parameter("drops") != null, "流暢畫質用省力的水滴")
	Quality.choose(Quality.AUTO)
	var missing := 0
	for file: String in ["next_kitayama", "arriving_hashimoto", "arrived_hashimoto_last", "arriving_takahama", "doors_closing"]:
		for language in StationSound.LANGUAGES:
			missing += 0 if ResourceLoader.exists((SoundBox.FOLDER if file == "doors_closing" else Packs.route_file("demo", "voices/")) + language + file + ".wav") else 1
	_check(missing == 0, "日文、中文和英文廣播都有")
	var expected := {
		"Adreno (TM) 740": "fine", "Adreno (TM) 830": "fine", "Adreno (TM) 650": "fine", "Adreno (TM) 642L": "standard", "Adreno (TM) 710": "standard",
		"Adreno (TM) 619": "smooth", "Adreno (TM) 506": "smooth", "Mali-G78 MP14": "fine", "Immortalis-G715": "fine", "Mali-G68 MC4": "standard",
		"Mali-G57 MC2": "smooth", "Mali-T830": "smooth", "Samsung Xclipse 940": "fine", "PowerVR Rogue GE8320": "smooth", "別的晶片": "standard",
	}
	var wrong := expected.keys().filter(func(gpu: String) -> bool: return Device.level_for(gpu, 7.4) != expected[gpu])
	_check(wrong.is_empty(), "依手機晶片推薦畫質 %s" % ", ".join(wrong))
	_check(Device.level_for("Adreno (TM) 740", 2.7) == "smooth" and Device.level_for("Adreno (TM) 740", 3.6) == "standard" and Device.level_for("Adreno (TM) 740", 0.0) == "fine", "記憶體少的手機，建議的畫質會低一點")


## 沿線道路和平交道的車一起跑，路口裡不能撞在一起。
func _test_side_road() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 8
	var side := SideTraffic.new([865.0], -600.0, 5000.0, ServicePeriod.PEAK["road_s"], 380.0, random)
	var cross := RoadTraffic.new([-5.6, -10.0], [8.4, 4.0], ServicePeriod.PEAK["road_s"], random)
	cross.meet(side.junctions[0], 27.0)
	var overlaps := 0
	var both := 0
	var turns := [0, 0]
	var was := [false, false]
	var most := 0
	for i in 60 * 600:
		side.update(700.0, DT)
		cross.update(fmod(i * DT, 100.0) < 45.0, DT)
		var now := side.junctions[0].is_occupied
		both += 1 if now[0] and now[1] and i > 1200 else 0
		for road in 2:
			turns[road] += 1 if now[road] and not was[road] else 0
			was[road] = now[road]
		for lane: Array in side.lanes + cross.lanes:
			most = maxi(most, lane.size())
			for k in range(1, lane.size()):
				overlaps += 1 if lane[k]["s"] > lane[k - 1]["s"] - RoadTraffic.LENGTHS[lane[k - 1]["kind"]] else 0
	_check(both == 0 and overlaps == 0, "沿線道路和平交道的車在路口輪流通過，不會重疊（同時 %d、重疊 %d）" % [both, overlaps])
	_check(turns[0] > 20 and turns[1] > 20 and most < 40, "兩條路的車都過得去（%d、%d 批，一條車道最多 %d 輛）" % [turns[0], turns[1], most])
	# 列車高速經過整條路線時，前後一直都有車。
	var fewest := 99
	for i in 60 * 130:
		side.update(i * DT * 30.0, DT)
		fewest = mini(fewest, side.lanes[0].size() + side.lanes[1].size())
	_check(fewest > 4, "列車開到哪裡，旁邊的路上都有車（最少 %d 輛）" % fewest)


func _test_faults() -> void:
	var seen := {}
	var worst := 100
	var bad := ""
	for number in 24:
		var is_dark := number % 2 == 0
		var from_yard := number % 3 == 0
		var session := DriveSession.new(GameData.load_train(), GameData.load_route(), 1.0, {}, 100 + number, ServicePeriod.OFF_PEAK, from_yard)
		session.plan_faults(is_dark)
		var happened := [0, 0]
		session.faults.started.connect(func() -> void:
			happened[0] += 1
			seen[session.faults.current] = true)
		session.faults.fixed.connect(func() -> void: happened[1] += 1)
		_run_automatically(session)
		worst = mini(worst, session.score.total())
		if happened[0] == 0 or happened[0] != happened[1] or not session.is_finished or session.ats.trip_count > 0 or session.results.size() != 2:
			bad += " %d:%s" % [number, happened]
	_check(bad.is_empty() and seen.size() == 5, "每一局都會遇到故障，五種都出現過，自動駕駛都能排除%s" % bad)
	_check(worst >= 95, "故障耽誤的時間不扣分（最低 %d 分）" % worst)
	var early := true
	for number in 30:
		var session := DriveSession.new(GameData.load_train(), GameData.load_route(), 1.0, {}, 300 + number, ServicePeriod.OFF_PEAK)
		session.plan_faults(false)
		var places := []
		session.faults.started.connect(func() -> void: places.append(session.train.position_m))
		# 到了預定位置時開得太慢，等開快了再發生。
		session.train.position_m = 950.0
		session.train.speed_mps = 2.0
		session.faults.update(session.train, session.power, session.platform, DT)
		early = early and places.is_empty()
		session.train.speed_mps = 15.0
		session.faults.update(session.train, session.power, session.platform, DT)
		early = early and places == [950.0]
	_check(early, "第一段路一定會遇到故障，錯過時會延後，不會消失")
	var calm := DriveSession.new(GameData.load_train(), GameData.load_route(), 1.0, {}, 100, ServicePeriod.OFF_PEAK)
	_run_automatically(calm)
	_check(calm.faults.allowance_s == 0.0, "關掉隨機故障就不會發生")


func _test_door_fault() -> void:
	var platform := PlatformStop.new(3, 2, RandomNumberGenerator.new(), ServicePeriod.OFF_PEAK)
	var jams := [0]
	platform.jammed.connect(func() -> void: jams[0] += 1)
	platform.arrive(1)
	platform.open()
	var wait := func() -> void:
		for i in 60 * 60:
			platform.update(DT)
	wait.call()
	platform.close(true)
	wait.call()
	_check(jams[0] == 1 and platform.state == PlatformStop.DoorState.OPEN and platform.is_flow_done(), "車門夾到東西會再打開")
	platform.close()
	wait.call()
	_check(jams[0] == 1 and platform.is_closed(), "再關一次就關好了")


func _check(passed: bool, label: String) -> void:
	print(("通過  " if passed else "失敗  ") + label)
	if not passed:
		_failures += 1
