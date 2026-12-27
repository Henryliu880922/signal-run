extends Control
## 主畫面。第一層是遊戲名稱，第二層選路線和行車條件，設定按鈕兩層都有。

const GAME_SCENE := "res://scenes/game.tscn"

@onready var _title_page: Control = %TitlePage
@onready var _setup_page: Control = %SetupPage
@onready var _settings_panel: SettingsPanel = %SettingsPanel
@onready var _route_row: ChoiceRow = %RouteRow
@onready var _train_row: ChoiceRow = %TrainRow
@onready var _from_row: ChoiceRow = %FromRow
@onready var _to_row: ChoiceRow = %ToRow
@onready var _weather_row: ChoiceRow = %WeatherRow
@onready var _time_row: ChoiceRow = %TimeRow
@onready var _traffic_row: ChoiceRow = %TrafficRow
@onready var _start_row: ChoiceRow = %StartRow
@onready var _fault_row: ChoiceRow = %FaultRow
@onready var _route_label: Label = %RouteLabel


func _ready() -> void:
	GameSettings.load_once()
	Device.fit_orientation()
	get_viewport().size_changed.connect(Device.fit_orientation)
	%StartButton.pressed.connect(_show_setup.bind(true))
	%BackButton.pressed.connect(_show_setup.bind(false))
	%DepartButton.pressed.connect(_depart)
	%SettingsButton.pressed.connect(_settings_panel.open)
	_settings_panel.restored.connect(_show_restored)
	%RecordsButton.pressed.connect(%RecordsPanel.open)
	%QuitButton.pressed.connect(%QuitPanel.show)
	%StayButton.pressed.connect(%QuitPanel.hide)
	%LeaveButton.pressed.connect(get_tree().quit)
	_setup_choices()
	# 開發用的效能檢查，直接用固定的條件進遊戲。
	if Bench.is_wanted():
		RunConditions.weather = "clear"
		get_tree().change_scene_to_file.call_deferred(GAME_SCENE)


## 備份裡也有上次選的行車條件。
func _show_restored() -> void:
	_route_row.select(RunConditions.route)
	_train_row.select(RunConditions.train)
	_setup_route()
	_weather_row.select(RunConditions.weather_choice)
	_time_row.select(RunConditions.time_choice)
	_start_row.select(RunConditions.start_choice)
	_fault_row.select(RunConditions.fault_choice)
	_show_run()


func _depart() -> void:
	GameSettings.save()
	RunConditions.prepare()
	var loading := LoadingScreen.new()
	add_child(loading)
	ResourceLoader.load_threaded_request(GAME_SCENE)
	var done := []
	while ResourceLoader.load_threaded_get_status(GAME_SCENE, done) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		loading.advance(done[0] * LoadingScreen.SCENE_SHARE)
		await get_tree().process_frame
	loading.advance(LoadingScreen.SCENE_SHARE)
	await get_tree().process_frame
	loading.carry_on()
	get_tree().change_scene_to_packed(ResourceLoader.load_threaded_get(GAME_SCENE))


func _show_setup(is_setup: bool) -> void:
	_title_page.visible = not is_setup
	_setup_page.visible = is_setup


func _setup_choices() -> void:
	_route_row.setup(Packs.all(Packs.ROUTES), RunConditions.route)
	_route_row.chosen.connect(_choose_route)
	var trains := Packs.all(Packs.TRAINS)
	_train_row.setup(trains, RunConditions.train)
	_train_row.chosen.connect(_choose_train)
	# 只有一種車時不用選。
	%TrainLine.visible = trains.size() > 1
	_from_row.chosen.connect(_choose_from)
	_to_row.chosen.connect(_choose_to)
	_traffic_row.chosen.connect(func(key: String) -> void: RunConditions.traffic = key)
	_setup_route()
	_weather_row.setup(RunConditions.WEATHERS.merged(RunConditions.RANDOM_OPTION), RunConditions.weather_choice)
	_weather_row.chosen.connect(func(key: String) -> void: RunConditions.weather_choice = key)
	_time_row.setup(RunConditions.TIMES.merged(RunConditions.RANDOM_OPTION), RunConditions.time_choice)
	_time_row.chosen.connect(func(key: String) -> void: RunConditions.time_choice = key)
	_start_row.setup(RunConditions.STARTS, RunConditions.start_choice)
	_start_row.chosen.connect(_choose_start)
	_fault_row.setup(RunConditions.FAULTS, RunConditions.fault_choice)
	_fault_row.chosen.connect(func(key: String) -> void: RunConditions.fault_choice = key)


## 車站和路況的選項跟著路線改變。
func _setup_route() -> void:
	var stops := {}
	var stations: Array = GameData.load_route()["stations"]
	for i in stations.size():
		stops[str(i)] = stations[i]
	_from_row.setup(stops, str(RunConditions.from_station), true)
	_to_row.setup(stops, str(RunConditions.to_station), true)
	_traffic_row.setup(GameData.load_traffic(), RunConditions.traffic)
	_show_run()


func _choose_route(key: String) -> void:
	RunConditions.choose_route(key)
	_setup_route()


func _choose_train(key: String) -> void:
	RunConditions.train = key
	_show_run()


## 起站和訖站選到同一站時，另一邊換成原本的站，等於對調。
func _choose_from(key: String) -> void:
	if int(key) == RunConditions.to_station:
		RunConditions.to_station = RunConditions.from_station
		_to_row.select(str(RunConditions.to_station))
	RunConditions.from_station = int(key)
	_show_run()


func _choose_to(key: String) -> void:
	if int(key) == RunConditions.from_station:
		RunConditions.from_station = RunConditions.to_station
		_from_row.select(str(RunConditions.from_station))
	RunConditions.to_station = int(key)
	_show_run()


func _choose_start(key: String) -> void:
	RunConditions.start_choice = key
	_show_run()


## 顯示這一趟經過的車站、距離和最佳紀錄。
func _show_run() -> void:
	var route := GameData.load_run_route()
	var stations: Array = route["stations"].slice(route["first"], route["last"] + 1)
	var names := PackedStringArray()
	for station: Dictionary in stations:
		names.append(station["name"])
	var length: float = stations[-1]["position_m"] - stations[0]["position_m"]
	var place := ""
	if RunConditions.start_choice == "cold":
		place = "　從%s的機廠啟動" % RunConditions.yard_station()
	var best := Records.best(GameData.record_key())
	_route_label.text = "%s（%.1f 公里，%d 節車廂）" % [" → ".join(names), length / 1000.0, GameData.load_train()["cars"]] + ("　最佳紀錄 %d 分" % best if best >= 0 else "") + place
