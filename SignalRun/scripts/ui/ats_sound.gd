class_name AtsSound
extends AudioStreamPlayer
## 用程式產生 ATS 的提示音：警告是間隔的嗶聲，緊急煞車是急促的高低音。

const RATE := 22050
const VOLUME := 0.25

var _warning: AudioStreamWAV
var _alarm: AudioStreamWAV


func _ready() -> void:
	_warning = _make_loop([[880.0, 0.12], [0.0, 0.38]])
	_alarm = _make_loop([[988.0, 0.14], [740.0, 0.14]])


func update_from(ats: Ats, is_moving: bool) -> void:
	var wanted: AudioStreamWAV = null
	if ats.is_tripped and is_moving:
		wanted = _alarm
	elif ats.is_warning or ats.is_slowing:
		wanted = _warning
	if wanted == null:
		if playing:
			stop()
	elif not playing or stream != wanted:
		stream = wanted
		play()


## notes 的每一項是 [頻率, 秒數]，頻率 0 代表靜音。
func _make_loop(notes: Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	for note: Array in notes:
		var count := int(note[1] * RATE)
		for i in count:
			var edge := minf(1.0, minf(i, count - i) / 100.0)
			var value := sin(TAU * note[0] * i / RATE) * VOLUME * edge
			var at := bytes.size()
			bytes.resize(at + 2)
			bytes.encode_s16(at, int(value * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = floori(bytes.size() / 2.0)
	return wav
