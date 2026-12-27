class_name RouteSound
extends SoundBox
## 路況聲音：鋼軌接縫、彎道、隧道、下雨，以及前方號誌變化的提示音。

const RAIL_LENGTH_M := 25.0
## 駕駛室聽得到的輪子，離車頭的距離和音量。
const AXLES := [[2.0, 0.5], [4.1, 0.5], [15.8, 0.28], [17.9, 0.28], [22.0, 0.16], [24.1, 0.16]]
const JOINT_FULL_KMH := 60.0
const CURVE_FROM_KMH := 15.0
const CURVE_FULL_KMH := 60.0
## 鋼軌淋濕後，彎道的摩擦聲會變小。
const WET_CURVE := 0.45
const RAIN_LEVEL := 0.3
## 進隧道後轟隆聲慢慢變大，開得越快越大聲。
const TUNNEL_LEVEL := 0.5
const TUNNEL_EASE_M := 25.0
const TUNNEL_FULL_KMH := 100.0
const CHIME_LEVEL := 0.4
const WIPER_LEVEL := 0.3

var is_raining := false

var _last_position_m := 0.0
var _last_aspect := SignalSystem.Aspect.GREEN


func _ready() -> void:
	add_loops(["curve", "rain", "tunnel"])
	for i in AXLES.size():
		_shots["axle%d" % i] = _add_player("rail_joint", 2)
	add_shots(["signal_better", "signal_worse"])
	add_shots(["wiper"], 2)


func start_from(session: DriveSession, raining: bool) -> void:
	is_raining = raining
	_last_position_m = session.train.position_m
	_last_aspect = next_aspect(session)


func update_from(session: DriveSession, delta: float) -> void:
	var train := session.train
	var kmh := train.speed_mps / TrainSim.KMH
	_play_joints(train.position_m, kmh)
	var curve := 0.0
	if session.route.is_on_curve(train.position_m, train.length_m):
		curve = smoothstep(CURVE_FROM_KMH, CURVE_FULL_KMH, kmh) * (WET_CURVE if is_raining else 1.0)
	set_loop("curve", 0.22 * curve, 0.92 + kmh / 750.0, delta)
	var inside := clampf(session.route.tunnel_depth(train.position_m) / TUNNEL_EASE_M, 0.0, 1.0)
	set_loop("tunnel", TUNNEL_LEVEL * inside * sqrt(clampf(kmh / TUNNEL_FULL_KMH, 0.0, 1.0)), 0.8 + kmh / 300.0, delta)
	# 隧道裡淋不到雨。
	set_loop("rain", RAIN_LEVEL * (1.0 - inside) if is_raining else 0.0, 1.0, delta)
	_play_signal_change(next_aspect(session))


## 雨刷每刷到一邊響一次。
func play_wiper() -> void:
	play_shot("wiper", WIPER_LEVEL)


## 前方號誌的燈號，沒有號誌時當作綠燈。
static func next_aspect(session: DriveSession) -> SignalSystem.Aspect:
	var next := session.signals.next_index(session.train.position_m)
	return SignalSystem.Aspect.GREEN if next == -1 else session.signals.aspects[next]


## 離車頭 offset_m 的輪子，這段移動有沒有壓過接縫。
static func crossed_joint(from_m: float, to_m: float, offset_m: float) -> bool:
	return floori((from_m - offset_m) / RAIL_LENGTH_M) != floori((to_m - offset_m) / RAIL_LENGTH_M)


func _play_joints(position_m: float, kmh: float) -> void:
	var loudness := sqrt(clampf(kmh / JOINT_FULL_KMH, 0.05, 1.0))
	for i in AXLES.size():
		if crossed_joint(_last_position_m, position_m, AXLES[i][0]):
			play_shot("axle%d" % i, AXLES[i][1] * loudness)
	_last_position_m = position_m


func _play_signal_change(aspect: SignalSystem.Aspect) -> void:
	if aspect != _last_aspect:
		# 燈號的編號越大，限制越嚴。
		play_shot("signal_worse" if aspect > _last_aspect else "signal_better", CHIME_LEVEL)
	_last_aspect = aspect
