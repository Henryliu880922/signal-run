extends Node3D
## 駕駛畫面：把把手、列車計算、3D 場景和文字接在一起。

const HOME_SCENE := "res://scenes/main.tscn"
## 自己的列車放在這一層，駕駛室視角看不到，車側攝影機和車外視角看得到。
const OWN_TRAIN_LAYER := 2
## 每幾個畫面重畫一次儀表，以及流暢畫質時儀表圖的大小。
const DASHBOARD_EVERY := 2
const DASHBOARD_EVERY_SIMPLE := 3
const DASHBOARD_SMALL := Vector2i(1560, 300)

## 步驟對應到哪一個開關。
const SWITCH_OF := {
	Startup.Step.BREAKERS_ON: CabSwitches.Id.BREAKERS, Startup.Step.BREAKERS_OFF: CabSwitches.Id.BREAKERS,
	Startup.Step.PANTOGRAPH_UP: CabSwitches.Id.PANTOGRAPH, Startup.Step.PANTOGRAPH_DOWN: CabSwitches.Id.PANTOGRAPH,
	Startup.Step.ROOM_LIGHT_ON: CabSwitches.Id.ROOM_LIGHT, Startup.Step.ROOM_LIGHT_OFF: CabSwitches.Id.ROOM_LIGHT,
	Startup.Step.HEADLIGHT_ON: CabSwitches.Id.HEADLIGHT, Startup.Step.HEADLIGHT_OFF: CabSwitches.Id.HEADLIGHT,
	Startup.Step.HEADLIGHT_RESET: CabSwitches.Id.HEADLIGHT,
}

var session: DriveSession
var is_auto := false
## 準備好、可以開始玩了。
var is_prepared := false
## 這一局用過自動駕駛，就不計入最佳紀錄。
var was_auto_used := false

var _autopilot := Autopilot.new()
var _weather: WeatherShift
var _frame_watch := FrameWatch.new(DisplayServer.screen_get_refresh_rate(), Engine.max_fps)
## 把手正由自動駕駛移動，不是玩家在動。
var _is_auto_moving := false
var _is_turning_back := false
## 冷車還沒啟動完。
var _is_starting_up := false
var _loading: LoadingScreen
var _loading_from := 0.0
var _start_s := 0.0
var _start_m := 0.0
var _is_headlight_on := RunConditions.lights_on()

@onready var _world: TrackWorld = %TrackWorld
@onready var _atmosphere: Atmosphere = %Atmosphere
@onready var _camera: Camera3D = %Camera
@onready var _front_model: FrontTrainModel = %FrontTrainModel
@onready var _ats_sound: AtsSound = %AtsSound
@onready var _train_sound: TrainSound = %TrainSound
@onready var _route_sound: RouteSound = %RouteSound
@onready var _station_sound: StationSound = %StationSound
@onready var _oncoming_model: FrontTrainModel = %OncomingModel
@onready var _own_model: FrontTrainModel = %OwnTrainModel
@onready var _crowd: PlatformCrowd = %PlatformCrowd
@onready var _rig: CameraRig = %CameraRig
@onready var _cab: CabFrame = %CabFrame
@onready var _saloon: Saloon = %Saloon
@onready var _dashboard_viewport: SubViewport = %DashboardViewport
@onready var _hud: Hud = %Hud


## 分成幾段準備，每一段之間讓讀條畫出來。準備好之前，遊戲裡的時間不會動。
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_DISABLED
	get_viewport().disable_3d = true
	_loading = LoadingScreen.new()
	_loading_from = _loading.progress()
	_hud.add_child(_loading)
	await _advance(0.0)
	await _prepare()
	# 先擺好鏡頭，在讀條後面畫幾格，第一次畫比較久。
	_process(0.0)
	await _advance(0.85)
	get_viewport().disable_3d = false
	await _advance(0.9)
	await _advance(1.0)
	process_mode = Node.PROCESS_MODE_INHERIT
	is_prepared = true
	_loading.fade_out()
	_greet()


## ratio 是這個場景準備到哪裡，0 到 1。
func _advance(ratio: float) -> void:
	_loading.advance(lerpf(_loading_from, 1.0, ratio))
	await get_tree().process_frame


func _prepare() -> void:
	Quality.apply(get_viewport(), %Sun)
	Enhance.add_to(self, %WorldEnvironment.environment)
	Surfaces.prepare()
	if Quality.is_simple():
		_dashboard_viewport.size = DASHBOARD_SMALL
	session = DriveSession.new(GameData.load_train(), GameData.load_run_route(), RunConditions.brake_factor(), GameData.load_run_traffic(), -1, RunConditions.period(), RunConditions.is_from_yard)
	if RunConditions.fault_choice == "on":
		session.plan_faults(RunConditions.lights_on())
	if RunConditions.is_cold:
		session.go_cold()
		_is_starting_up = true
	var look := TrainLook.of(GameData.load_train())
	await _world.build(session.route, session.signals.positions, RunConditions.lights_on(), func(part: float) -> void: await _advance(lerpf(0.05, 0.5, part)))
	if session.front_train.is_present:
		_front_model.build(roundi(session.front_train.length_m / FrontTrainModel.CAR_LENGTH_M), RunConditions.lights_on())
	_oncoming_model.build(roundi(OncomingTrain.LENGTH_M / FrontTrainModel.CAR_LENGTH_M), RunConditions.lights_on(), FrontTrainModel.HEAD_LIGHT)
	_own_model.build(look.cars, RunConditions.lights_on(), FrontTrainModel.TAIL_LIGHT, true, look)
	_rig.train_m = session.train.length_m
	_own_model.set_layer(OWN_TRAIN_LAYER)
	await _advance(0.55)
	_crowd.build(_world.geometry, session.route, session.platform.waiting, RunConditions.period()["opposite"], look)
	_weather = WeatherShift.new(RunConditions.weather)
	_atmosphere.apply(%WorldEnvironment.environment, %Sun, _weather)
	session.train.direction = TrainSim.NEUTRAL
	var controller := _hud.controller
	controller.max_notch = session.train.power_notches
	controller.min_notch = session.train.emergency_notch
	controller.notch = session.train.notch
	controller.notch_changed.connect(_change_notch)
	await _advance(0.6)
	_train_sound.start_from(session.train)
	_route_sound.start_from(session, RunConditions.weather == "rain")
	_station_sound.start_from(session)
	_station_sound.announced.connect(_hud.show_message)
	session.station_reached.connect(_on_station_reached)
	session.platform.doors_changed.connect(_on_doors_changed)
	session.faults.started.connect(_on_fault_started)
	session.faults.fixed.connect(_on_fault_fixed)
	_rig.view_changed.connect(_show_view)
	await _advance(0.7)
	var fov := _camera.fov
	_cab.build(%Dashboard, _dashboard_viewport.get_texture(), fov)
	_fit_camera(fov)
	get_viewport().size_changed.connect(_fit_camera.bind(fov))
	_hud.build_map(session, _world.geometry)
	_cab.windshield.start(RunConditions.weather == "rain")
	_cab.windshield.swiped.connect(_route_sound.play_wiper)
	_cab.switches.pressed.connect(_press_switch)
	_cab.dashboard_tapped.connect(_tap_dashboard)
	if RunConditions.is_cold:
		_is_headlight_on = false
		_cab.flip_room_light(false)
	_show_power()
	await _advance(0.75)
	_saloon.build(session.route, _cab.windshield.rain, look)
	_show_layers(CameraRig.View.CAB)
	session.score.deducted.connect(_hud.show_deduction)
	session.finished.connect(_finish)
	if Bench.is_wanted():
		var bench := Bench.new()
		bench.process_mode = Node.PROCESS_MODE_ALWAYS
		get_parent().add_child.call_deferred(bench)
		bench.run.call_deferred(self)
	_start_s = session.elapsed_s
	_start_m = session.train.position_m
	_hud.reset_requested.connect(func() -> void: session.ats.reset(session.train))
	_hud.direction_requested.connect(_change_direction)
	_hud.auto_requested.connect(_toggle_auto)
	_hud.door_requested.connect(session.toggle_doors)
	_hud.view_requested.connect(_rig.next_view)
	_hud.restart_requested.connect(_restart)
	_hud.home_requested.connect(_go_home)
	_hud.continue_requested.connect(_continue)
	_hud.pantograph_requested.connect(_toggle_pantograph)
	_hud.turn_back_requested.connect(_turn_back)
	_hud.picture_changed.connect(_change_picture)
	session.yard_reached.connect(_hud.show_message.bind("回到機廠了。可以照步驟收車，或按「換端駕駛」往回開", 10.0))
	session.buffer_hit.connect(_hud.show_message.bind("碰到車檔了，前面是軌道終點"))


## 一開始的操作提示。
func _greet() -> void:
	if RunConditions.is_cold:
		_hud.show_message("照著步驟啟動列車，再開到%s載客" % session.target_station()["name"], 8.0)
	elif session.is_from_yard:
		_hud.show_message("換到另一端駕駛室了。方向切到 F，先開到%s載客" % session.target_station()["name"], 10.0)
	else:
		_hud.show_message("方向切到 F，再把把手往上推，出發進行！", 10.0)


func _on_station_reached(result: Dictionary) -> void:
	if not is_auto or not result["stopped"]:
		_hud.show_station(result)
	if result["stopped"]:
		_crowd.reset_leavers()


func _on_fault_started() -> void:
	_train_sound.play_fault()
	_show_power()


## 自動駕駛時不跳提示，看故障燈就好。
func _on_fault_fixed() -> void:
	_show_power()
	if not is_auto:
		_hud.show_message("故障排除了，可以繼續開")


func _on_doors_changed(state: PlatformStop.DoorState) -> void:
	if state == PlatformStop.DoorState.OPENING and not session.platform.is_flow_done():
		_station_sound.announce_arrival(session.platform_station)
	elif state == PlatformStop.DoorState.CLOSED and not is_auto:
		var depart_s: float = session.route.stations[session.platform_station]["depart_s"]
		if session.elapsed_s < depart_s:
			_hud.show_message("車門關好了，%s 出發號誌轉綠燈" % RunConditions.clock(depart_s), 8.0)
		else:
			_hud.show_message("車門關好了，出發進行！", 8.0)


## 平板轉向、摺疊機打開或分割畫面時，讓駕駛室維持一樣的大小。
func _fit_camera(base: float) -> void:
	Device.fit_orientation()
	_camera.fov = CameraRig.fov_for(base, get_viewport().get_visible_rect().size.y)


func _show_view(view: CameraRig.View) -> void:
	_show_layers(view)
	_hud.show_view(view)


## 在車子裡面看得到內裝，看不到自己的車身；車外視角相反。
func _show_layers(view: CameraRig.View) -> void:
	var is_cab := view == CameraRig.View.CAB
	var is_saloon := view == CameraRig.View.SALOON
	_camera.set_cull_mask_value(OWN_TRAIN_LAYER, not is_cab and not is_saloon)
	_camera.set_cull_mask_value(CabFrame.LAYER, is_cab)
	_camera.set_cull_mask_value(Saloon.LAYER, is_saloon)
	# 從車外看時，自己的列車也有影子。
	%Sun.shadow_caster_mask = 1 if is_cab or is_saloon else 1 | 1 << (OWN_TRAIN_LAYER - 1)


## 儀表不用每個畫面都重畫，指針看起來一樣順。
func _refresh_dashboard() -> void:
	if _rig.view == CameraRig.View.CAB and Engine.get_process_frames() % (DASHBOARD_EVERY_SIMPLE if Quality.is_simple() else DASHBOARD_EVERY) == 0:
		_dashboard_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _change_notch(notch: int) -> void:
	if is_auto and not _is_auto_moving:
		_set_auto(false)
	session.train.notch = notch
	_train_sound.play_notch()


func _toggle_auto() -> void:
	_set_auto(not is_auto)


func _set_auto(enabled: bool) -> void:
	if session.is_finished:
		return
	if enabled and not session.is_ready_to_drive() and not session.faults.is_active():
		_hud.show_auto(false)
		_hud.show_message("列車還沒啟動，先做完步驟")
		return
	is_auto = enabled
	if enabled:
		was_auto_used = true
		_autopilot.engage(session.train.notch)
	_hud.show_auto(enabled)


func _drive_automatically(delta: float) -> void:
	var direction := session.train.direction
	var notch := _autopilot.drive(session, delta)
	if session.train.direction != direction:
		_train_sound.play_reverser()
	_is_auto_moving = true
	_hud.controller.notch = notch
	_is_auto_moving = false
	session.train.notch = notch


func _change_direction(direction: int) -> void:
	if is_auto:
		_set_auto(false)
	if direction == session.train.direction:
		return
	if session.train.can_change_direction():
		session.train.direction = direction
		_train_sound.play_reverser()
	elif not session.train.is_stopped():
		_hud.show_message("停車後才能切換方向")
	else:
		_hud.show_message("先把把手收回 N 或煞車，再切換方向")


func _finish() -> void:
	is_auto = false
	_hud.show_auto(false)
	var is_record := not was_auto_used and not session.is_failed and Records.submit(GameData.record_key(), session.score.total())
	Records.add_run(_describe_run(is_record))
	_hud.show_result(session, is_record, was_auto_used, Records.best(GameData.record_key()))


## 留在「遊戲紀錄」裡的一趟成績。
func _describe_run(is_record: bool) -> Dictionary:
	var route := session.route
	var parts: Array[int] = []
	for item: Score.Item in Score.FULL:
		parts.append(session.score.points_of(item))
	return {
		"date": Time.get_datetime_string_from_system(false, true),
		"from": route.stations[route.first_station]["name"], "to": route.stations[route.last_station]["name"],
		"points": session.score.total(), "parts": parts,
		"is_failed": session.is_failed, "is_auto": was_auto_used, "is_record": is_record,
		"weather": RunConditions.WEATHERS[RunConditions.weather]["name"], "time": RunConditions.TIMES[RunConditions.time]["name"],
		"traffic": GameData.load_traffic()[RunConditions.traffic]["name"],
		"distance_m": maxf(0.0, session.train.position_m - _start_m), "seconds": session.elapsed_s - _start_s,
	}


## 結算後回到這一局繼續開，不再計分。
func _continue() -> void:
	session.continue_free()
	_hud.show_free_run(session.is_heading_to_yard())


## 在機廠走到列車另一端，再開回原本的起站。畫面全黑時才換。
func _turn_back() -> void:
	if not session.is_in_yard() or _is_turning_back:
		return
	_is_turning_back = true
	await _hud.close_curtain("走到另一端駕駛室…")
	RunConditions.turn_back(session.elapsed_s, not session.is_ready_to_drive())
	get_tree().reload_current_scene()


## 停車後才能關，打開則隨時可以。
func _toggle_breakers() -> void:
	if session.power.is_battery_on and not session.train.is_stopped():
		_hud.show_message("停車後才能關斷路器")
		return
	session.power.toggle_battery()
	if is_auto:
		_set_auto(false)
	_show_power()


## 斷路器決定燈、風扇和雨刷有沒有電。
func _show_power() -> void:
	_cab.set_powered(session.power.is_battery_on)
	_atmosphere.light_ahead(_is_headlight_on and session.power.is_battery_on and not session.faults.is_headlight_dead)


## 冷車啟動時，或在機廠停好後，顯示步驟，並讓下一個要按的開關閃爍。
func _guide() -> void:
	if session.train.speed_mps > 0.0:
		_is_starting_up = false
	if session.faults.is_active() and not is_auto and not session.is_finished:
		_guide_repair()
		return
	var is_shutting_down := session.is_in_yard() and not _is_turning_back
	var steps: Array[Startup.Step] = Startup.SHUTDOWN if is_shutting_down else Startup.START
	if session.is_finished or not (is_shutting_down or _is_starting_up):
		_hud.startup_card.hide()
		_cab.switches.point_at(-1)
		_hud.blink_reverser(false)
		return
	var hint := "收車完成，辛苦了。按「離開」回主畫面，也可以換端再開一趟" if is_shutting_down else "啟動完成。把把手往上推，出發進行！"
	_show_steps("收車" if is_shutting_down else "冷車啟動", steps, hint, is_shutting_down)


func _guide_repair() -> void:
	var steps: Array[Startup.Step] = []
	steps.assign(Faults.STEPS[session.faults.current])
	_show_steps("故障：%s" % Faults.NAMES[session.faults.current], steps, "", false)


## 列出步驟，並讓輪到的開關閃爍。all_done 是全部做完時的說明。
func _show_steps(title: String, steps: Array[Startup.Step], all_done: String, is_below_button: bool) -> void:
	var done: Array[bool] = []
	for step in steps:
		done.append(Startup.is_done(step, session, _cab.is_room_lit, _is_headlight_on))
	var next := done.find(false)
	var hint := all_done
	if next != -1:
		hint = Startup.TEXTS[steps[next]][1]
		if steps[next] == Startup.Step.AIR:
			hint += "　%d%%" % floori(session.power.air / PowerSupply.AIR_READY * 100.0)
		elif _rig.view != CameraRig.View.CAB and SWITCH_OF.has(steps[next]):
			hint = "先按「視角」回到駕駛室。" + hint
	_hud.startup_card.show_steps(title, steps, done, next, hint, is_below_button)
	var step: int = steps[next] if next != -1 else -1
	_cab.switches.point_at(SWITCH_OF.get(step, -1))
	_hud.blink_reverser(step in [Startup.Step.FORWARD, Startup.Step.NEUTRAL] and Time.get_ticks_msec() % 600 < 360)


func _toggle_pantograph() -> void:
	if not session.power.is_battery_on:
		_hud.show_message("沒有電，先打開斷路器")
		return
	session.power.toggle_pantograph()
	_hud.show_message("集電弓升起中" if session.power.is_raised else "集電弓降下，沒有電不能加速")


## 駕駛室上方的開關。集電弓和自動跟右邊的按鈕是同一件事。
func _press_switch(id: CabSwitches.Id) -> void:
	if session.is_finished:
		return
	_train_sound.play_notch()
	match id:
		CabSwitches.Id.HEADLIGHT:
			_is_headlight_on = not _is_headlight_on or session.faults.is_headlight_dead
			session.faults.reset_headlight()
			_show_power()
		CabSwitches.Id.ROOM_LIGHT:
			_cab.flip_room_light(not _cab.is_room_lit)
		CabSwitches.Id.FAN:
			_cab.is_fan_on = not _cab.is_fan_on
		CabSwitches.Id.DEFOG:
			_cab.windshield.is_defogging = not _cab.windshield.is_defogging
		CabSwitches.Id.WIPER:
			_toggle_wiper()
		CabSwitches.Id.PANTOGRAPH:
			_toggle_pantograph()
		CabSwitches.Id.AUTO:
			_toggle_auto()
		CabSwitches.Id.ANNOUNCE:
			if session.power.is_battery_on:
				_station_sound.repeat_announcement(session)
		CabSwitches.Id.STOP:
			_hud.controller.notch = _hud.controller.min_notch
		CabSwitches.Id.BREAKERS:
			_toggle_breakers()


## 儀表上的車門燈就是開關門的按鈕，手指不用按得很準。
func _tap_dashboard(spot: Vector2) -> void:
	if Dashboard.DOOR_BUTTON.grow(8.0).has_point(spot) and Dashboard.is_door_ready(session.platform) and not session.is_finished:
		_train_sound.play_notch()
		session.toggle_doors()
		_cab.press_door()


func _show_switches(delta: float) -> void:
	_cab.switches.is_active = _rig.view == CameraRig.View.CAB
	_cab.switches.show_states({
		CabSwitches.Id.HEADLIGHT: _is_headlight_on and not session.faults.is_headlight_dead,
		CabSwitches.Id.ROOM_LIGHT: _cab.is_room_lit,
		CabSwitches.Id.FAN: _cab.is_fan_on,
		CabSwitches.Id.DEFOG: _cab.windshield.is_defogging,
		CabSwitches.Id.WIPER: _cab.windshield.is_auto,
		CabSwitches.Id.PANTOGRAPH: session.power.is_raised,
		CabSwitches.Id.AUTO: is_auto,
	}, delta, session.power.is_battery_on)
	var is_powered := session.power.is_battery_on
	var has_line := session.power.has_contact()
	_cab.switches.show_status(is_powered, is_powered and has_line and not session.power.is_low(), is_powered and (not has_line or session.ats.is_tripped or session.faults.is_active()))


func _toggle_wiper() -> void:
	_cab.windshield.is_auto = not _cab.windshield.is_auto


## 只有天氣選「隨機」時，行駛途中才會改變。
func _update_weather(delta: float) -> void:
	if RunConditions.weather_choice != RunConditions.RANDOM or session.is_finished:
		return
	var was_changing := _weather.is_changing()
	var is_starting := _weather.update(delta)
	if is_starting:
		_hud.show_message("天氣正在轉為%s" % RunConditions.WEATHERS[_weather.to]["name"])
	if is_starting or RunConditions.weather != _weather.nearest():
		RunConditions.weather = _weather.nearest()
		_route_sound.is_raining = RunConditions.weather == "rain"
		_hud.show_conditions()
	if not was_changing and not is_starting:
		return
	_atmosphere.show_weather(_weather)
	session.train.brake_factor = _weather.value("brake")


## 畫質選「自動」時：太慢就馬上調低，很順則從下一局調高，免得開到一半畫面突然變樣。
func _adjust_quality(delta: float) -> void:
	match _frame_watch.update(delta):
		FrameWatch.Advice.LOWER:
			if Quality.lower_auto():
				_change_picture()
				GameSettings.save()
		FrameWatch.Advice.RAISE:
			if Quality.raise_auto():
				GameSettings.save()


## 途中換畫質或畫質增強，馬上重新套用。
func _change_picture() -> void:
	Quality.apply(get_viewport(), %Sun)
	Enhance.add_to(self, %WorldEnvironment.environment)
	_atmosphere.show_weather(_weather)


func _restart() -> void:
	RunConditions.prepare()
	get_tree().paused = false
	get_tree().reload_current_scene()


func _go_home() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(HOME_SCENE)


func _physics_process(delta: float) -> void:
	if is_auto and not session.is_finished:
		_drive_automatically(delta)
	session.step(delta)


func _process(delta: float) -> void:
	# 在兩次計算之間補上位移，畫面才會順。
	var ahead := session.train.direction * session.train.speed_mps * Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second
	var front := session.train.position_m + ahead
	_camera.transform = _rig.transform_at(front, _world.geometry, session.route)
	_atmosphere.shade(_world.tunnel_shade(_rig.eye_m))
	_atmosphere.place_headlight(_world.geometry.at(front))
	_cab.transform = _world.geometry.at(front)
	_cab.update_from(session.train.notch, delta)
	_cab.light_desk(_atmosphere.sky_light())
	_cab.show_dashboard(_rig.view == CameraRig.View.CAB, _camera)
	# 車頭進了車庫或隧道就淋不到雨。
	var is_under_roof := Yard.is_under_roof(front, session.route.length_m) or session.route.is_in_tunnel(front)
	_cab.windshield.update_from(RunConditions.weather == "rain" and not is_under_roof, _atmosphere.sky_light(), delta, session.train.direction * session.train.speed_mps, RunConditions.weather in ["rain", "fog"])
	_refresh_dashboard()
	_guide()
	_show_switches(delta)
	_saloon.visible = _rig.view == CameraRig.View.SALOON
	if _saloon.visible:
		_saloon.transform = CameraRig.saloon_at(front, _world.geometry)
		_saloon.update_from(session.platform.load_now(), session.platform.opening, session.target_station()["name"])
		_saloon.show_wet(_cab.windshield.wetness > 0.0)
	var is_inside := _rig.view <= CameraRig.View.SALOON
	var car := _saloon.transform.translated_local(Vector3(0, 0, -FrontTrainModel.CAR_LENGTH_M / 2.0)) if _saloon.visible else _cab.transform
	_atmosphere.place_rain(_camera.position, car, session.train.direction * session.train.speed_mps, is_under_roof if is_inside else session.route.is_in_tunnel(_rig.eye_m))
	_own_model.place(front, _world.geometry)
	_own_model.set_doors(session.platform.opening)
	_own_model.set_pantograph(session.power.pantograph)
	_update_weather(delta)
	_adjust_quality(delta)
	_oncoming_model.visible = session.oncoming.is_present and session.oncoming.tail_m() < _world.geometry.end_m
	if _oncoming_model.visible:
		_oncoming_model.place(session.oncoming.tail_m(), _world.geometry, TrackWorld.OPPOSITE_X)
	_world.show_crossings(session.crossings, session.train.position_m, delta)
	_crowd.update_from(session.platform, session.platform_station, delta)
	_world.show_signals(session.signals, session.train.position_m)
	if session.front_train.is_present:
		_front_model.place(session.front_train.position_m, _world.geometry)
	_ats_sound.update_from(session.ats, not session.train.is_stopped())
	_train_sound.update_from(session.train, delta)
	_train_sound.show_compressor(session.power.is_filling(), delta)
	_route_sound.update_from(session, delta)
	_station_sound.update_from(session, delta, _rig.view == CameraRig.View.SALOON)
	_hud.update_from(session, _world.geometry, delta)


## 在電腦上試玩用：上下鍵移動把手，空白鍵緊急煞車，F、N、B 切換方向，A 自動駕駛，D 開關門，V 切換視角，P 升降集電弓，W 開關自動雨刷，M 開關地圖，C 在機廠換端，R 是 ATS 復位，Esc 是暫停。
func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed():
		return
	var controller := _hud.controller
	match (event as InputEventKey).keycode:
		KEY_UP:
			controller.notch += 1
		KEY_DOWN:
			controller.notch -= 1
		KEY_SPACE:
			controller.notch = controller.min_notch
		KEY_ESCAPE:
			_hud.set_paused(true)
		KEY_F:
			_change_direction(TrainSim.FORWARD)
		KEY_N:
			_change_direction(TrainSim.NEUTRAL)
		KEY_B:
			_change_direction(TrainSim.BACKWARD)
		KEY_A:
			_toggle_auto()
		KEY_D:
			session.toggle_doors()
		KEY_V:
			_rig.next_view()
		KEY_P:
			_toggle_pantograph()
		KEY_C:
			_turn_back()
		KEY_M:
			_hud.toggle_map()
		KEY_W:
			_toggle_wiper()
		KEY_R:
			session.ats.reset(session.train)
