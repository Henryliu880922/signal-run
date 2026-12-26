class_name Autopilot
extends RefCounted
## 自動駕駛：遵守限速和號誌，在車站停準、開關門，時間到再發車。
## 只決定把手段數、方向和車門，實際的加減速仍由 TrainSim 計算。

## 進站和減速用的減速度，以及對號誌用的較保守的減速度（公尺／秒²）。
const STATION_BRAKE := 0.6
const SIGNAL_BRAKE := 0.42
const STOP_AIM_M := 0.1
## 在紅燈前這麼遠停下。
const RED_GAP_M := 45.0
const YELLOW_GAP_M := 40.0
## 比限速和 ATS 上限低多少（公里／時）。
const CRUISE_MARGIN_KMH := 3.0
const ATS_MARGIN_KMH := 8.0
## 停過頭或停太前面時，用這個速度修正。
const CREEP_MPS := 1.5
## 每隔這麼久才換一次段，像人在操作，也避免一直喀喀響。
const THINK_S := 0.6
const THINK_NEAR_S := 0.2
const LOOK_AHEAD_M := 1500.0
const HOLD_NOTCH := -4
const DOOR_WAIT_S := 1.0
## 故障時，每個開關之間像人一樣停頓一下。
const REPAIR_S := 5.0

var _wait_s := 0.0
var _door_wait_s := 0.0
var _repair_s := 0.0
var _notch := 0
## 目前最嚴格的目標：速度上限，和要用的減速度。
var _target_mps := 0.0
var _curve_brake := 0.0


## 重新接手時呼叫，notch 是把手目前的位置。
func engage(notch: int) -> void:
	_notch = notch
	_wait_s = 0.0
	_door_wait_s = 0.0


## 回傳這一刻把手應該在哪一段。
func drive(session: DriveSession, delta: float) -> int:
	var train := session.train
	if session.faults.is_active():
		_repair(session, delta)
	if session.ats.is_tripped:
		_notch = HOLD_NOTCH
		train.notch = _notch
		session.ats.reset(train)
		return _notch
	if train.is_stopped() and _must_wait(session, delta):
		_notch = mini(_notch, HOLD_NOTCH)
		return _notch
	if not session.power.is_raised and not session.faults.is_active():
		session.power.toggle_pantograph()
	var remaining := session.distance_to_target()
	if train.is_stopped() and not _face(train, remaining):
		_notch = HOLD_NOTCH
		return _notch
	_wait_s -= delta
	if _wait_s > 0.0:
		return _notch
	var distance := remaining * train.direction
	_wait_s = THINK_NEAR_S if distance < 60.0 else THINK_S
	_plan(session, distance)
	_notch = _choose_notch(train)
	return _notch


## 依序扳回該按的開關。漏氣和車門不用另外處理，等空氣打滿、乘客離開後會自己恢復。
func _repair(session: DriveSession, delta: float) -> void:
	_repair_s += delta
	if _repair_s < REPAIR_S:
		return
	_repair_s = 0.0
	if not session.power.is_battery_on:
		session.power.toggle_battery()
	elif not session.power.is_raised:
		session.power.toggle_pantograph()
	else:
		session.faults.reset_headlight()


## 停在月台：開門、等乘客、關門，再等到發車時間。
func _must_wait(session: DriveSession, delta: float) -> bool:
	var platform := session.platform
	if platform.can_open and not platform.is_served:
		_door_wait_s += delta
		if _door_wait_s >= DOOR_WAIT_S:
			session.train.notch = HOLD_NOTCH
			session.toggle_doors()
		return true
	_door_wait_s = 0.0
	if not platform.is_closed():
		if platform.state == PlatformStop.DoorState.OPEN and platform.is_flow_done() and _is_time_to_close(session):
			session.toggle_doors()
		return true
	if session.is_past_last() and not session.is_heading_to_yard():
		return true
	# 停進範圍內但還沒確認到站時，先不要動。
	if session.departed and absf(session.distance_to_target()) <= DriveSession.STOP_WINDOW_M:
		return true
	# 等出發號誌轉綠燈。
	return session.is_waiting_to_depart()


func _is_time_to_close(session: DriveSession) -> bool:
	var closing_s := PlatformStop.CLOSE_CHIME_S + PlatformStop.CLOSE_S
	return session.elapsed_s >= _depart_s(session) - closing_s


## 晚到時不等表定時間，乘客上下完就走。
func _depart_s(session: DriveSession) -> float:
	return session.route.stations[session.platform_station]["depart_s"]


## 依照車站在前面或後面切換方向，已經朝正確方向時回傳 true。
func _face(train: TrainSim, remaining: float) -> bool:
	var wanted := TrainSim.FORWARD if remaining > 0.0 else TrainSim.BACKWARD
	if train.direction == wanted:
		return true
	train.notch = HOLD_NOTCH
	if train.can_change_direction():
		train.direction = wanted
	return false


func _plan(session: DriveSession, distance: float) -> void:
	var train := session.train
	_target_mps = (session.current_limit_kmh() - CRUISE_MARGIN_KMH) * TrainSim.KMH
	_curve_brake = 0.0
	_add_curve(distance - STOP_AIM_M, 0.0, STATION_BRAKE)
	if train.is_reversing():
		_target_mps = minf(_target_mps, CREEP_MPS)
		return
	for section: Dictionary in session.route.speed_limits:
		var ahead: float = section["from_m"] - train.position_m
		if ahead > 0.0:
			_add_curve(ahead, (section["limit_kmh"] - CRUISE_MARGIN_KMH) * TrainSim.KMH, STATION_BRAKE)
	for i in session.signals.positions.size():
		var ahead := session.signals.positions[i] - train.position_m
		if ahead <= 0.0 or ahead > LOOK_AHEAD_M:
			continue
		match session.signals.aspects[i]:
			SignalSystem.Aspect.RED:
				_add_curve(ahead - RED_GAP_M, 0.0, SIGNAL_BRAKE)
			SignalSystem.Aspect.YELLOW:
				_add_curve(ahead - YELLOW_GAP_M, (Ats.YELLOW_KMH - CRUISE_MARGIN_KMH) * TrainSim.KMH, SIGNAL_BRAKE)
	if session.ats.ceiling_kmh < INF:
		_target_mps = minf(_target_mps, maxf(0.0, session.ats.ceiling_kmh - ATS_MARGIN_KMH) * TrainSim.KMH)


## 在 distance 公尺內要降到 end_mps，現在最多能開多快。
func _add_curve(distance: float, end_mps: float, brake: float) -> void:
	var speed := sqrt(end_mps * end_mps + 2.0 * brake * maxf(distance, 0.0))
	if speed < _target_mps:
		_target_mps = speed
		_curve_brake = brake


func _choose_notch(train: TrainSim) -> int:
	var gap := _target_mps - train.speed_mps
	# 煞車有延遲，快碰到減速曲線時就先開始煞。
	if _curve_brake > 0.0 and gap < 0.6 + train.speed_mps * 0.02:
		var wanted := (_curve_brake - gap * 0.45) / train.max_service_brake() * train.brake_notches
		# 差不到半段就維持原來的段數。
		if _notch < 0 and absf(-wanted - _notch) < 0.65:
			return _notch
		return clampi(-roundi(wanted), -train.brake_notches, 0)
	if gap < -0.3:
		return clampi(floori(gap * 1.5), -train.brake_notches, -1)
	# 加速到目標附近就惰行，掉了一些再補。
	if gap > minf(1.6, _target_mps * 0.5) or (_notch > 0 and gap > 0.5):
		return clampi(ceili(gap * 1.2), 1, train.power_notches)
	return 0
