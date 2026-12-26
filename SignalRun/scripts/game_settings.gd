class_name GameSettings
extends RefCounted
## 玩家的設定：畫質和上次選的行車條件。存在裝置上，也可以連同最佳紀錄一起備份成檔案。

const PATH := "user://settings.cfg"
const SECTION := "settings"
const BACKUP_APP := "signal-run"
const BACKUP_FORMAT := 1
## fps 是 0 時不設上限，跟著手機螢幕的更新率。
const FPS_LIMITS := {
	"auto": {"name": "自動", "fps": 0},
	"30": {"name": "30", "fps": 30},
	"60": {"name": "60", "fps": 60},
}

## 遊戲中要不要顯示每秒畫面數。
static var is_fps_shown := false
## 每秒最多畫幾個畫面。
static var fps_limit := "auto"

## 遊戲中的小地圖：有沒有顯示、位置和大小（沒移動過時是空的）、涵蓋幾公尺。
static var is_map_shown := false
static var map_window := Rect2()
static var map_span_m := Minimap.DEFAULT_SPAN_M

static var _is_loaded := false


## 打開遊戲時讀一次，之後不再重讀。
static func load_once() -> void:
	if _is_loaded:
		return
	_is_loaded = true
	# 第一次打開時，先依這支裝置的規格決定。
	Quality.auto_level = Device.recommended()
	var file := ConfigFile.new()
	if file.load(PATH) != OK:
		return
	var saved := {}
	for key in file.get_section_keys(SECTION) if file.has_section(SECTION) else PackedStringArray():
		saved[key] = file.get_value(SECTION, key)
	_use(saved)
	Quality.auto_level = _known(saved.get("auto_level"), Quality.LEVELS, Quality.auto_level)
	Quality.auto_limit = _known(saved.get("auto_limit"), Quality.LEVELS, Quality.auto_limit)


static func save() -> void:
	var file := ConfigFile.new()
	var current := _current()
	for key: String in current:
		file.set_value(SECTION, key, current[key])
	# 自動量出來的等級只適合這支裝置，不放進備份。
	file.set_value(SECTION, "auto_level", Quality.auto_level)
	file.set_value(SECTION, "auto_limit", Quality.auto_limit)
	file.save(PATH)


static func apply_fps_limit() -> void:
	Engine.max_fps = FPS_LIMITS[fps_limit]["fps"]


static func to_backup() -> String:
	return JSON.stringify({
		"app": BACKUP_APP, "format": BACKUP_FORMAT,
		"settings": _current(), "best": Records.all(), "runs": Records.runs(),
	}, "\t")


## 換成備份裡的設定，最佳紀錄則留下比較高的分數，每趟成績合在一起。不是這個遊戲的備份時不做任何改變，回傳 false。
static func restore(text: String) -> bool:
	var parser := JSON.new()
	if parser.parse(text) != OK or not parser.data is Dictionary:
		return false
	var backup: Dictionary = parser.data
	if backup.get("app") != BACKUP_APP or backup.get("format") != float(BACKUP_FORMAT):
		return false
	if not backup.get("settings") is Dictionary or not backup.get("best") is Dictionary:
		return false
	_use(backup["settings"])
	save()
	for key: String in backup["best"]:
		var points: Variant = backup["best"][key]
		if points is float and points >= 0.0 and points <= Score.MAX_POINTS:
			Records.submit(key, int(points))
	if backup.get("runs") is Array:
		Records.merge_runs(backup["runs"])
	return true


static func _current() -> Dictionary:
	return {
		"quality": Quality.choice,
		"enhance": Enhance.choice,
		"announce": StationSound.style,
		"show_fps": is_fps_shown,
		"fps_limit": fps_limit,
		"map_open": is_map_shown,
		"map_box": [map_window.position.x, map_window.position.y, map_window.size.x, map_window.size.y],
		"map_span": map_span_m,
		"route": RunConditions.route,
		"train": RunConditions.train,
		"weather": RunConditions.weather_choice,
		"time": RunConditions.time_choice,
		"traffic": RunConditions.traffic,
		"start": RunConditions.start_choice,
		"faults": RunConditions.fault_choice,
		"from": RunConditions.from_station,
		"to": RunConditions.to_station,
	}


## 只採用認得的值，其他的維持原樣。
static func _use(saved: Dictionary) -> void:
	Quality.choice = _known(saved.get("quality"), Quality.options(), Quality.choice)
	Enhance.choice = _known(saved.get("enhance"), Enhance.LEVELS, Enhance.choice)
	StationSound.style = _known(saved.get("announce"), StationSound.STYLES, StationSound.style)
	if saved.get("show_fps") is bool:
		is_fps_shown = saved["show_fps"]
	if saved.get("map_open") is bool:
		is_map_shown = saved["map_open"]
	map_window = _window(saved.get("map_box"), map_window)
	var span: Variant = saved.get("map_span")
	if span is float or span is int:
		map_span_m = clampf(span, Minimap.MIN_SPAN_M, Minimap.MAX_SPAN_M)
	fps_limit = _known(saved.get("fps_limit"), FPS_LIMITS, fps_limit)
	apply_fps_limit()
	RunConditions.weather_choice = _known(saved.get("weather"), RunConditions.WEATHERS.merged(RunConditions.RANDOM_OPTION), RunConditions.weather_choice)
	RunConditions.time_choice = _known(saved.get("time"), RunConditions.TIMES.merged(RunConditions.RANDOM_OPTION), RunConditions.time_choice)
	# 還原的裝置可能沒有裝同一包，那就維持原樣。
	var route := _known(saved.get("route"), Packs.all(Packs.ROUTES), RunConditions.route)
	if route != RunConditions.route:
		RunConditions.choose_route(route)
	RunConditions.train = _known(saved.get("train"), Packs.all(Packs.TRAINS), RunConditions.train)
	RunConditions.traffic = _known(saved.get("traffic"), GameData.load_traffic(), RunConditions.traffic)
	RunConditions.start_choice = _known(saved.get("start"), RunConditions.STARTS, RunConditions.start_choice)
	RunConditions.fault_choice = _known(saved.get("faults"), RunConditions.FAULTS, RunConditions.fault_choice)
	var count: int = GameData.load_route()["stations"].size()
	var from := _station(saved.get("from"), count)
	var to := _station(saved.get("to"), count)
	# 存下來的車站編號只適用於同一條路線。
	if from >= 0 and to >= 0 and from != to and saved.get("route", Packs.DEFAULT_ROUTE) == RunConditions.route:
		RunConditions.from_station = from
		RunConditions.to_station = to


static func _known(value: Variant, options: Dictionary, fallback: String) -> String:
	return value if value is String and options.has(value) else fallback


## 四個數字：左、上、寬、高。超出畫面的部分由小地圖自己修正。
static func _window(value: Variant, fallback: Rect2) -> Rect2:
	if not value is Array or value.size() != 4 or not value.all(func(item: Variant) -> bool: return item is float or item is int):
		return fallback
	return Rect2(value[0], value[1], maxf(0.0, value[2]), maxf(0.0, value[3]))


## 不是有效的車站編號時回傳 -1。
static func _station(value: Variant, count: int) -> int:
	if not (value is int or value is float) or value != floorf(value) or value < 0 or value >= count:
		return -1
	return int(value)
