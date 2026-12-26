class_name StationSound
extends SoundBox
## 車站和其他列車的聲音：車內廣播、車門、月台人聲、平交道警報和對向列車。

signal announced(text: String)

const NEXT_DELAY_M := 180.0
const ARRIVING_M := 800.0
const VOICE_LEVEL := 0.75
const CROWD_NEAR_M := 110.0
const CROSSING_NEAR_M := 260.0
const SOUND_SPEED_MPS := 340.0
## 日文之後接著播中文和英文，檔名前面多這幾個字。
const LANGUAGES: Array[String] = ["", "zh_", "en_"]
const TEXT := {
	"next": "廣播：下一站，%s",
	"arriving": "廣播：即將抵達%s，左側開門",
	"arrived": "廣播：%s到了",
}

var _voices := {}
## 已經播過的廣播，每一站各一次。
var _said := {}
var _queue: Array[String] = []
var _speaking: AudioStreamPlayer
var _route: Route
## 開車前選的訖站，廣播會說是終點。
var _last_station: int


func _ready() -> void:
	add_loops(["crossing", "passing", "crowd"])
	add_shots(["door_open", "door_close"], 1)
	_load_voice("doors_closing")


func start_from(session: DriveSession) -> void:
	_route = session.route
	_last_station = _route.last_station
	for i in range(_route.first_station + 1, _route.stations.size()):
		for kind: String in TEXT:
			_load_voice(_file_for(kind, i))
	session.platform.doors_changed.connect(_on_doors_changed)


func update_from(session: DriveSession, delta: float) -> void:
	_update_announcements(session)
	_update_crossings(session, delta)
	var player_m := session.train.position_m
	var passing := 0.0
	if session.oncoming.is_beside(player_m):
		passing = 0.55
	set_loop("passing", passing, 0.8 + (session.oncoming.speed_mps + session.train.speed_mps) / 120.0, delta)
	var crowd := 0.0
	for station: Dictionary in session.route.stations:
		crowd = maxf(crowd, 1.0 - absf(player_m - 40.0 - station["position_m"]) / CROWD_NEAR_M)
	# 門打開時，月台的聲音會傳進駕駛室。
	set_loop("crowd", crowd * (0.12 + 0.2 * session.platform.opening), 1.0, delta)


func _update_announcements(session: DriveSession) -> void:
	if _speaking != null and not _speaking.playing:
		_speaking = null
	if _speaking == null and not _queue.is_empty():
		_speaking = _voices[_queue.pop_front()]
		_speaking.volume_db = linear_to_db(VOICE_LEVEL)
		_speaking.play()
	# 回廠和從機廠開出來時是空車，不用廣播。
	if session.is_past_last() or session.next_station == session.route.first_station or session.train.direction != TrainSim.FORWARD:
		return
	var from: float = session.route.stations[session.next_station - 1]["position_m"]
	if session.distance_to_target() < ARRIVING_M:
		_announce("arriving", session.next_station)
	elif session.train.position_m - from > NEXT_DELAY_M:
		_announce("next", session.next_station)


func _announce(kind: String, station: int) -> void:
	var file := _file_for(kind, station)
	if _said.has(file) or not _voices.has(file):
		return
	_said[file] = true
	_speak(file)
	announced.emit(TEXT[kind] % _route.stations[station]["name"])


func _load_voice(file: String) -> void:
	for language in LANGUAGES:
		_voices[language + file] = _add_player(language + file, 1)


func _speak(file: String) -> void:
	for language in LANGUAGES:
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
	var kind := "arriving" if session.distance_to_target() < ARRIVING_M else "next"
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
