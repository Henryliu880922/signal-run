class_name TrainSound
extends SoundBox
## 行車聲音：馬達、滾動和煞車跟著列車狀態連續變化，放氣和把手聲在動作時各響一次。

## 馬達聲的音檔是照這個時速做的。
const MOTOR_BASE_KMH := 40.0
const INVERTER_BASE_HZ := 600.0
## 變頻器換檔：[到這個時速為止, 起點音高, 終點音高]，每過一段音高會掉下來再往上爬。
const INVERTER_BANDS := [
	[8.0, 520.0, 520.0],
	[18.0, 420.0, 900.0],
	[32.0, 560.0, 980.0],
	[55.0, 640.0, 1050.0],
]
## 低於這個時速，電力煞車退出，只剩閘瓦。
const ELECTRIC_BRAKE_MIN_KMH := 6.0
const FRICTION_FADE_KMH := 35.0
## 煞車力停止變化這麼久才放氣，快速拖過好幾段只響一次。
const AIR_SETTLE_S := 0.08
const AIR_MIN_CHANGE := 0.02

var _heard_brake := 0.0
var _last_brake := 0.0
var _settled_s := 0.0
var _was_emergency := false
var _was_filling := false


func _ready() -> void:
	add_loops(["motor", "inverter", "rolling", "brake", "compressor"])
	add_shots(["air_release", "air_apply", "air_emergency", "notch_click", "reverser_clunk", "fault"])


## 列車一開始就煞著車，先記下來，才不會一進遊戲就放氣。
func start_from(train: TrainSim) -> void:
	_last_brake = train.brake_demand()
	_heard_brake = _last_brake
	_was_emergency = train.is_emergency_braking()


func play_notch() -> void:
	play_shot("notch_click", 0.5)


func play_reverser() -> void:
	play_shot("reverser_clunk", 0.8)


## 故障時的蜂鳴器。
func play_fault() -> void:
	play_shot("fault", 0.5)


## 壓縮機打氣的聲音，打滿時放一次氣。
func show_compressor(is_filling: bool, delta: float) -> void:
	set_loop("compressor", 0.4 if is_filling else 0.0, 1.0, delta)
	if _was_filling and not is_filling:
		play_shot("air_release", 0.6)
	_was_filling = is_filling


func update_from(train: TrainSim, delta: float) -> void:
	_update_loops(train, delta)
	_update_air(train, delta)


func _update_loops(train: TrainSim, delta: float) -> void:
	var kmh := train.speed_mps / TrainSim.KMH
	var moving := clampf(kmh / 3.0, 0.0, 1.0)
	var power := train.power_level()
	var brake := train.brake_level()
	var electric := brake * smoothstep(ELECTRIC_BRAKE_MIN_KMH, ELECTRIC_BRAKE_MIN_KMH + 6.0, kmh)
	var load_level := clampf(maxf(power, electric), 0.0, 1.0)

	var motor: float = moving * (0.06 + 0.34 * sqrt(load_level))
	set_loop("motor", motor, clampf(kmh / MOTOR_BASE_KMH, 0.15, 3.0), delta)
	var last_band: float = INVERTER_BANDS.back()[0]
	var inverter := 0.26 * sqrt(load_level) * (1.0 - 0.75 * smoothstep(last_band * 0.6, last_band * 1.3, kmh))
	set_loop("inverter", inverter, inverter_hz(kmh) / INVERTER_BASE_HZ, delta)
	set_loop("rolling", 0.5 * pow(clampf(kmh / 90.0, 0.0, 1.0), 0.8), 0.75 + kmh / 200.0, delta)
	var friction := brake * moving * (1.0 - 0.8 * smoothstep(0.0, FRICTION_FADE_KMH, kmh))
	set_loop("brake", 0.3 * sqrt(friction), 0.85 + kmh / 200.0, delta)


static func inverter_hz(kmh: float) -> float:
	var from := 0.0
	for band: Array in INVERTER_BANDS:
		if kmh < band[0]:
			return lerpf(band[1], band[2], inverse_lerp(from, band[0], kmh))
		from = band[0]
	# 最後一段之後，音高隨車速平順上升。
	return INVERTER_BANDS.back()[2] * minf(kmh / from, 2.0)


func _update_air(train: TrainSim, delta: float) -> void:
	var is_emergency := train.is_emergency_braking()
	var brake := train.brake_demand()
	if is_emergency and not _was_emergency:
		play_shot("air_emergency", 0.8)
		_heard_brake = brake
	_was_emergency = is_emergency
	_settled_s = _settled_s + delta if is_equal_approx(brake, _last_brake) else 0.0
	_last_brake = brake
	var change := brake - _heard_brake
	if _settled_s < AIR_SETTLE_S or absf(change) < AIR_MIN_CHANGE:
		return
	_heard_brake = brake
	# 變化越大，放氣越大聲。
	var level := 0.25 + 0.55 * minf(1.0, absf(change))
	play_shot("air_apply" if change > 0.0 else "air_release", level)
