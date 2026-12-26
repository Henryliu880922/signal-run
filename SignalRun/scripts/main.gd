extends Control
## 主畫面。第一層是遊戲名稱，第二層選路線和行車條件，設定按鈕兩層都有。

const GAME_SCENE := "res://scenes/game.tscn"
const FPS_OPTIONS := { "on": {"name": "開"}, "off": {"name": "關"} }
const PRIVACY_URL := "https://henryliu880922.github.io/App-policies/signalrun/"
## 日文語音的授權規定要在遊戲裡標示。
const VOICE_CREDIT := "日文廣播語音：HTS Voice \"Mei\"，Nagoya Institute of Technology，CC BY 3.0"
const BACKUP_HINT := "把設定和遊戲紀錄存成一個檔案，換手機或重新安裝後可以還原"

@onready var _title_page: Control = %TitlePage
@onready var _setup_page: Control = %SetupPage
@onready var _settings_panel: Control = %SettingsPanel
@onready var _route_row: ChoiceRow = %RouteRow
@onready var _from_row: ChoiceRow = %FromRow
@onready var _to_row: ChoiceRow = %ToRow
@onready var _weather_row: ChoiceRow = %WeatherRow
@onready var _time_row: ChoiceRow = %TimeRow
@onready var _traffic_row: ChoiceRow = %TrafficRow
@onready var _start_row: ChoiceRow = %StartRow
@onready var _fault_row: ChoiceRow = %FaultRow
@onready var _route_label: Label = %RouteLabel
@onready var _version_label: Label = %VersionLabel
@onready var _quality_row: ChoiceRow = %QualityRow
@onready var _enhance_row: ChoiceRow = %EnhanceRow
@onready var _fps_row: ChoiceRow = %FpsRow
@onready var _fps_limit_row: ChoiceRow = %FpsLimitRow
@onready var _quality_note: Label = %QualityNote
@onready var _backup_note: Label = %BackupNote
@onready var _backup_picker: BackupPicker = %BackupPicker


func _ready() -> void:
	GameSettings.load_once()
	_version_label.text = "測試版 %s\n%s" % [ProjectSettings.get_setting("application/config/version"), VOICE_CREDIT]
	%PrivacyButton.pressed.connect(_open_privacy)
	%StartButton.pressed.connect(_show_setup.bind(true))
	%BackButton.pressed.connect(_show_setup.bind(false))
	%DepartButton.pressed.connect(_depart)
	%SettingsButton.pressed.connect(_open_settings)
	%RecordsButton.pressed.connect(%RecordsPanel.open)
	%CloseSettings.pressed.connect(_settings_panel.hide)
	%BackupButton.pressed.connect(_backup_picker.save_backup)
	%RestoreButton.pressed.connect(_backup_picker.restore_backup)
	_backup_picker.saved.connect(_on_backup_saved)
	_backup_picker.restored.connect(_on_backup_restored)
	_quality_row.setup(Quality.options_with_advice(), Quality.choice)
	_quality_row.chosen.connect(_choose_quality)
	_enhance_row.setup(Enhance.LEVELS, Enhance.choice)
	_enhance_row.chosen.connect(_choose_enhance)
	_fps_row.setup(FPS_OPTIONS, _fps_key())
	_fps_row.chosen.connect(_choose_fps)
	_fps_limit_row.setup(GameSettings.FPS_LIMITS, GameSettings.fps_limit)
	_fps_limit_row.chosen.connect(_choose_fps_limit)
	_setup_choices()
	# 開發用的效能檢查，直接用固定的條件進遊戲。
	if Bench.is_wanted():
		RunConditions.weather = "clear"
		get_tree().change_scene_to_file.call_deferred(GAME_SCENE)


## 用手機的瀏覽器打開。打不開時把網址寫出來。
func _open_privacy() -> void:
	if OS.shell_open(PRIVACY_URL) != OK:
		_backup_note.text = "打不開瀏覽器，隱私權政策在 %s" % PRIVACY_URL


func _open_settings() -> void:
	_quality_note.text = Quality.describe()
	%EnhanceNote.text = Enhance.describe()
	%DeviceLabel.text = Device.describe()
	_backup_note.text = BACKUP_HINT
	_settings_panel.show()


func _choose_quality(key: String) -> void:
	Quality.choose(key)
	_quality_note.text = Quality.describe()
	GameSettings.save()


func _choose_enhance(key: String) -> void:
	Enhance.choice = key
	%EnhanceNote.text = Enhance.describe()
	GameSettings.save()


func _choose_fps(key: String) -> void:
	GameSettings.is_fps_shown = key == "on"
	GameSettings.save()


func _choose_fps_limit(key: String) -> void:
	GameSettings.fps_limit = key
	GameSettings.apply_fps_limit()
	GameSettings.save()


func _fps_key() -> String:
	return "on" if GameSettings.is_fps_shown else "off"


func _on_backup_saved(is_ok: bool) -> void:
	_backup_note.text = "備份好了" if is_ok else "備份沒有存成功，請換一個位置再試"


func _on_backup_restored(is_ok: bool) -> void:
	if not is_ok:
		_backup_note.text = "這個檔案不是 Signal Run 的備份，設定沒有改變"
		return
	_open_settings()
	_backup_note.text = "還原好了"
	_quality_row.select(Quality.choice)
	_enhance_row.select(Enhance.choice)
	_fps_row.select(_fps_key())
	_fps_limit_row.select(GameSettings.fps_limit)
	_from_row.select(str(RunConditions.from_station))
	_to_row.select(str(RunConditions.to_station))
	_weather_row.select(RunConditions.weather_choice)
	_time_row.select(RunConditions.time_choice)
	_traffic_row.select(RunConditions.traffic)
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
	var route := GameData.load_route()
	# 目前只有一條路線，之後的新路線會加在這一排。
	_route_row.setup({RunConditions.ROUTE_KEY: route}, RunConditions.ROUTE_KEY)
	var stops := {}
	for i in route["stations"].size():
		stops[str(i)] = route["stations"][i]
	_from_row.setup(stops, str(RunConditions.from_station))
	_from_row.chosen.connect(_choose_from)
	_to_row.setup(stops, str(RunConditions.to_station))
	_to_row.chosen.connect(_choose_to)
	_show_run()
	_weather_row.setup(RunConditions.WEATHERS.merged(RunConditions.RANDOM_OPTION), RunConditions.weather_choice)
	_weather_row.chosen.connect(func(key: String) -> void: RunConditions.weather_choice = key)
	_time_row.setup(RunConditions.TIMES.merged(RunConditions.RANDOM_OPTION), RunConditions.time_choice)
	_time_row.chosen.connect(func(key: String) -> void: RunConditions.time_choice = key)
	_traffic_row.setup(GameData.load_traffic(), RunConditions.traffic)
	_traffic_row.chosen.connect(func(key: String) -> void: RunConditions.traffic = key)
	_start_row.setup(RunConditions.STARTS, RunConditions.start_choice)
	_start_row.chosen.connect(_choose_start)
	_fault_row.setup(RunConditions.FAULTS, RunConditions.fault_choice)
	_fault_row.chosen.connect(func(key: String) -> void: RunConditions.fault_choice = key)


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
	_route_label.text = "%s（%.1f 公里）" % [" → ".join(names), length / 1000.0] + ("　最佳紀錄 %d 分" % best if best >= 0 else "") + place
