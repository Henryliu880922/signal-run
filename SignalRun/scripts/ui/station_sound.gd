class_name StationSound
extends SoundBox
## 車站和其他列車的聲音：車內廣播、車門、月台人聲、平交道警報和對向列車。

signal announced(text: String)

const NEXT_DELAY_M := 180.0
const ARRIVING_M := 800.0
## 站和站很近時，走到一半就播快到站的廣播。
const ARRIVING_PART := 0.45
const VOICE_LEVEL := 0.75
## 車廂裡的說話聲最大多大聲，和幾個人的時候最大聲。
const CHATTER := 0.14
const CHATTER_FULL := 80.0
const CROWD_NEAR_M := 110.0
const CROSSING_NEAR_M := 260.0
const SOUND_SPEED_MPS := 340.0
## 每種語言的檔名前面多這幾個字，日文沒有。
const LANGUAGES: Array[String] = ["", "zh_", "en_"]
## 廣播的風格：先播哪種語言，快到站時有沒有音樂。
const STYLES := {
	"metro": {"name": "台灣捷運", "order": ["zh_", "en_", ""], "melody": true, "note": "快到站時先放音樂，再播國語、英語、日語"},
	"japan": {"name": "日本", "order": ["", "zh_", "en_"], "melody": false, "note": "依序播日語、國語、英語"},
}
const MELODY := "arrival_melody"
## 一句播完，停一下再播下一句。錄音頭尾另有約 0.4 秒空白，加起來是兩秒。音樂後面很快就接廣播。
const GAP_S := 1.6
const MELODY_GAP_S := 0.5
const TEXT := {
	"next": "廣播：下一站，%s",
	"arriving": "廣播：即將抵達%s，左側開門",
	"arrived": "廣播：%s到了",
}

## 在設定裡選的廣播風格。
static var style := "metro"

var _voices := {}
## 已經播過的廣播，每一站各一次。
var _said := {}
var _queue: Array[String] = []
var _speaking: AudioStreamPlayer
## 下一句還要等幾秒。
var _wait_s := 0.0
var _route: Route
## 開車前選的訖站，廣播會說是終點。
var _last_station: int


func _ready() -> void:
	add_loops(["crossing", "passing", "crowd"])
	add_shots(["door_open", "door_close"], 1)
	_load_voice("doors_closing", FOLDER)
	_voices[MELODY] = _add_player(MELODY, 1)


func start_from(session: DriveSession) -> void:
	_route = session.route
	_last_station = _route.last_station
	for i in range(_route.first_station + 1, _route.stations.size()):
		for kind: String in TEXT:
			_load_voice(_file_for(kind, i), Packs.route_file(RunConditions.route, "voices/"))
	session.platform.doors_changed.connect(_on_doors_changed)


## 車上人越多越熱鬧，停在車站開門時再加上月台的聲音。nearness 是離月台多近，0 到 1。
static func talking(platform: PlatformStop, nearness: float) -> float:
	return CHATTER * minf(1.0, platform.load_now() / CHATTER_FULL) + nearness * (0.12 + 0.2 * platform.opening)


## is_among_people 是玩家正在車廂內，只有這時候聽得到人在說話。
func update_from(session: DriveSession, delta: float, is_among_people := false) -> void:
	_update_announcements(session, delta)
	_update_crossings(session, delta)
	var player_m := session.train.position_m
	var passing := 0.0
	if session.oncoming.is_beside(player_m):
		passing = 0.55
	set_loop("passing", passing, 0.8 + (session.oncoming.speed_mps + session.train.speed_mps) / 120.0, delta)
	var crowd := 0.0
	for station: Dictionary in session.route.stations:
		crowd = maxf(crowd, 1.0 - absf(player_m - 40.0 - station["position_m"]) / CROWD_NEAR_M)
	set_loop("crowd", talking(session.platform, crowd) if is_among_people else 0.0, 1.0, delta)


func _update_announcements(session: DriveSession, delta: float) -> void:
	if _speaking != null and not _speaking.playing:
		_wait_s = MELODY_GAP_S if _speaking == _voices[MELODY] else GAP_S
		_speaking = null
	elif _speaking == null:
		_wait_s = maxf(0.0, _wait_s - delta)
	if _speaking == null and _wait_s <= 0.0 and not _queue.is_empty():
		_speaking = _voices[_queue.pop_front()]
		_speaking.volume_db = linear_to_db(VOICE_LEVEL)
		_speaking.play()
	# 回廠和從機廠開出來時是空車，不用廣播。
	if session.is_past_last() or session.next_station == session.route.first_station or session.train.direction != TrainSim.FORWARD:
		return
	var from: float = session.route.stations[session.next_station - 1]["position_m"]
	if _is_arriving(session):
		_announce("arriving", session.next_station)
	elif session.train.position_m - from > NEXT_DELAY_M:
		_announce("next", session.next_station)


func _is_arriving(session: DriveSession) -> bool:
	var stations := session.route.stations
	var leg: float = stations[session.next_station]["position_m"] - stations[session.next_station - 1]["position_m"]
	return session.distance_to_target() < minf(ARRIVING_M, leg * ARRIVING_PART)


func _announce(kind: String, station: int) -> void:
	var file := _file_for(kind, station)
	if _said.has(file) or not _voices.has(file):
		return
	_said[file] = true
	if kind == "arriving" and STYLES[style]["melody"]:
		_queue.append(MELODY)
	_speak(file)
	announced.emit(TEXT[kind] % _route.stations[station]["name"])


## 站名廣播在路線包裡，每條路線都一樣的在共用的聲音裡。
func _load_voice(file: String, folder: String) -> void:
	for language in LANGUAGES:
		_voices[language + file] = _add_player(language + file, 1, folder)


func _speak(file: String) -> void:
	for language: String in STYLES[style]["order"]:
		_queue.append(language + file)


## 中間的車站當訖站時，用另外錄的「終點」廣播。
func _file_for(kind: String, station: int) -> String:
	var is_middle := station > 0 and station < _route.stations.size() - 1
	var file: String = "%s_%s" % [kind, _route.stations[station]["voice"]]
	return file + "_last" if is_middle and station == _last_station else file


func _on_doors_changed(state: PlatformStop.DoorState) -> void:
	match state:
		PlatformStop.DoorState.OPENING:
			play_shot("door_open", 0.6)
		PlatformStop.DoorState.CLOSING:
			play_shot("door_close", 0.6)
			_speak("doors_closing")


## 再播一次最近的廣播，還沒播過就從「下一站」開始。
func repeat_announcement(session: DriveSession) -> void:
	if session.is_past_last() or _speaking != null or not _queue.is_empty():
		return
	var kind := "arriving" if _is_arriving(session) else "next"
	_said.erase(_file_for(kind, session.next_station))
	_announce(kind, session.next_station)


func announce_arrival(station: int) -> void:
	_announce("arrived", station)


func _update_crossings(session: DriveSession, delta: float) -> void:
	var level := 0.0
	var pitch := 1.0
	for crossing in session.crossings:
		var ahead := crossing.position_m - session.train.position_m
		var near := 1.0 - absf(ahead) / CROSSING_NEAR_M
		if crossing.is_warning and near > 0.0:
			level = near * near * 0.5
			# 接近時聲音偏高，通過後變低。
			pitch = 1.0 + clampf(ahead / 20.0, -1.0, 1.0) * session.train.speed_mps * session.train.direction / SOUND_SPEED_MPS
	set_loop("crossing", level, pitch, delta)
