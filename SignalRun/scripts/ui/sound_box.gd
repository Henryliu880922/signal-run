class_name SoundBox
extends Node
## 一組音效的共用工具：循環播放的聲音用音量和音高控制，單次的聲音隨叫隨響。

const FOLDER := "res://assets/sounds/"
const SILENT_DB := -60.0
## 音量每秒最多變化的幅度，避免突然出現或中斷的雜音。
const FADE_PER_S := 5.0

var _loops := {}
var _levels := {}
var _shots := {}


func add_loops(names: Array[String]) -> void:
	for key in names:
		var player := _add_player(key + "_loop", 1)
		player.volume_db = SILENT_DB
		make_endless(player.stream)
		player.play()
		_loops[key] = player
		_levels[key] = 0.0


## voices 是同一個聲音最多能重疊幾次。
func add_shots(names: Array[String], voices := 3) -> void:
	for key in names:
		_shots[key] = _add_player(key, voices)


func set_loop(key: String, level: float, pitch: float, delta: float) -> void:
	_levels[key] = move_toward(_levels[key], level, FADE_PER_S * delta)
	var player: AudioStreamPlayer = _loops[key]
	player.volume_db = maxf(SILENT_DB, linear_to_db(_levels[key]))
	player.pitch_scale = pitch


func is_loop_heard(key: String) -> bool:
	return _levels[key] > 0.0


func play_shot(key: String, level: float) -> void:
	var player: AudioStreamPlayer = _shots[key]
	player.volume_db = linear_to_db(level)
	player.play()


## 不管匯入設定是什麼，都從頭到尾一直循環。
static func make_endless(wav: AudioStreamWAV) -> void:
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = roundi(wav.get_length() * wav.mix_rate)


func _add_player(file: String, voices: int, folder := FOLDER) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = load(folder + file + ".wav")
	player.max_polyphony = voices
	add_child(player)
	return player
