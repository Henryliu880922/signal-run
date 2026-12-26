class_name Dashboard
extends Control
## 駕駛台上的儀表：時速表、煞車表、電流表、電壓表、行車資訊螢幕和指示燈。只負責顯示。
## 底板和金屬框是貼圖 dash_panel.jpg，這裡畫會動的部分。位置要和 tools/make_dashboard.py 一致。

const PANEL_SIZE := Vector2(1040, 200)
const GLASS := preload("res://assets/textures/dash_glass.png")
const DARK := Color("0d1014")
const INK := Color("e6edf5")
const DIM := Color("93a0ae")
const NEEDLE := Color("ff5a36")
const HUB := Color("2b2f34")
const LIMIT_COLOR := Color("ff4d4d")
const ATS_COLOR := Color("ffc21f")
const POWER_COLOR := Color("4aa3ff")
const BRAKE_COLOR := Color("ffb03d")
const LAMP_OFF := Color("33383f")
const LAMP_INK := Color("8d98a4")
const SCREEN_INK := Color("cfeaf5")
const GREEN := Color("35d07f")
const MAX_KMH := 120
## 指針從左下轉到右下。
const FROM_ANGLE := deg_to_rad(140.0)
const TO_ANGLE := deg_to_rad(400.0)
const SPEED_CENTER := Vector2(104, 100)
const SPEED_RADIUS := 90.0
const GAUGE_CENTERS: Array[Vector2] = [Vector2(266, 106), Vector2(380, 106), Vector2(494, 106)]
const GAUGE_RADIUS := 52.0
## 把手段位的燈條和 F／N／B，和右邊的把手、方向開關同步。
const NOTCH_AREA := Rect2(212, 14, 336, 26)
const DIRECTION_AREA := Rect2(212, 168, 336, 24)
const DIRECTIONS := [[TrainSim.FORWARD, "F"], [TrainSim.NEUTRAL, "N"], [TrainSim.BACKWARD, "B"]]
const AUTO_LAMP := Rect2(488, 167, 60, 26)
const SCREEN := Rect2(562, 16, 240, 168)
## 車門燈也是開關門的按鈕，佔最上面一整排，下面是其他的燈。
const DOOR_BUTTON := Rect2(814, 16, 212, 52)
const LAMP_AREA := Rect2(814, 72, 212, 112)
const DOOR_BLINKS_PER_S := 1.4
const LAMP_COLUMNS := 2
const LAMP_GAP := 4.0
## 電流表和電壓表的刻度範圍。
const AMPS := Vector2(-1000, 2000)
const VOLTS := Vector2(1000, 1900)
## 緊急煞車時煞車缸的壓力（千帕），錶上最多就到這裡。
const BRAKE_KPA := 440.0
## 指針追上實際數值的速度，越小越慢。
const FOLLOW_PER_S := 4.0

## 自動駕駛的燈，在 F／N／B 那一排的右邊。
var is_auto := false
## 斷路器沒開，螢幕和燈都不亮，只剩指針。
var _is_dark := false

var _kmh := 0.0
var _limit := 0.0
var _ceiling := INF
var _brake := 0.0
var _amps := 0.0
var _volts := 0.0
var _lamps: Array[Array] = []
var _door := ["", LAMP_OFF]
var _is_door_pressable := false
var _clock_s := 0.0
## 把手段數、可用的範圍，以及方向開關。
var _notch := 0
var _notches := Vector2i(-8, 4)
var _direction_now := TrainSim.NEUTRAL
var _is_started := false
var _is_overspeed := false
## 螢幕上的行車資訊，由上往下。
var _info := {}


func update_from(session: DriveSession, delta: float) -> void:
	var train := session.train
	_is_dark = not session.power.is_battery_on
	_kmh = train.speed_mps / TrainSim.KMH
	_notches = Vector2i(train.emergency_notch, train.power_notches)
	# ATS 自己緊急煞車時，儀表也亮緊急。
	_notch = train.emergency_notch if train.is_emergency_braking() else train.notch
	_direction_now = train.direction
	_limit = session.current_limit_kmh()
	_ceiling = session.ats.ceiling_kmh
	_is_overspeed = session.is_overspeed()
	# 電流和電壓慢慢追上實際數值，指針不會一格一格跳。
	var follow := 1.0 - exp(-FOLLOW_PER_S * delta) if _is_started else 1.0
	_is_started = true
	# 氣壓本身就是慢慢變化的，指針直接跟著。
	_brake = train.brake_level()
	_amps = lerpf(_amps, session.power.current_a, follow)
	_volts = lerpf(_volts, session.power.voltage, follow)
	_lamps = [
		["ATS", LIMIT_COLOR if session.ats.is_tripped else ATS_COLOR if session.ats.is_warning or session.ats.is_slowing else LAMP_OFF],
		["超速", LIMIT_COLOR if session.is_overspeed() else LAMP_OFF],
		["可以出發" if _can_depart(session) else "停車中" if train.is_stopped() else "行駛中", GREEN if _can_depart(session) else LAMP_OFF],
		["對向列車", ATS_COLOR if session.oncoming.is_present else LAMP_OFF],
		_supply_lamp(session.power),
		["回生失效" if session.power.is_regen_lost else "回生煞車", ATS_COLOR if session.power.is_regen_lost else GREEN if session.power.is_regenerating else LAMP_OFF],
	]
	_clock_s += delta
	var is_faulty := session.faults.is_active()
	# 故障時，最後一個燈換成故障名稱，紅燈一明一暗。
	if is_faulty:
		var is_dim := fmod(_clock_s * DOOR_BLINKS_PER_S, 1.0) > 0.6
		_lamps[-1] = [Faults.LAMPS[session.faults.current], LIMIT_COLOR.darkened(0.35) if is_dim else LIMIT_COLOR]
	_is_door_pressable = not _is_dark and not session.is_finished and is_door_ready(session.platform)
	_door = _door_lamp(session.platform)
	if _is_dark:
		_door[1] = LAMP_OFF
		# 斷路器跳脫時儀表沒電，只有故障燈用電池，還會亮。
		for i in _lamps.size() - int(is_faulty):
			_lamps[i][1] = LAMP_OFF
	queue_redraw()


## 行車資訊螢幕的內容：limit、next_limit、signal、signal_color、ats、ats_color、gradient、load。
func show_info(info: Dictionary) -> void:
	_info = info


## 現在按車門按鈕有沒有用：停在月台還沒開過門，或門正開著。
static func is_door_ready(platform: PlatformStop) -> bool:
	return platform.state == PlatformStop.DoorState.OPEN or (platform.is_closed() and platform.can_open and not platform.is_served)


## 等著玩家按的時候是黃色，會一明一暗。
func _door_lamp(platform: PlatformStop) -> Array:
	match platform.state:
		PlatformStop.DoorState.OPEN:
			return ["按這裡關門", ATS_COLOR] if platform.is_flow_done() else ["上下車中", LIMIT_COLOR]
		PlatformStop.DoorState.CLOSED:
			return ["按這裡開門", ATS_COLOR] if is_door_ready(platform) else ["車門關好", GREEN]
	return ["開門中" if platform.state == PlatformStop.DoorState.OPENING else "關門中", LIMIT_COLOR]


func _draw_door() -> void:
	var is_waiting: bool = _is_door_pressable and _door[1] == ATS_COLOR
	var is_dim := is_waiting and fmod(_clock_s * DOOR_BLINKS_PER_S, 1.0) > 0.6
	_draw_lamp(DOOR_BUTTON, [_door[0], ATS_COLOR.darkened(0.35) if is_dim else _door[1]], 24)
	if _is_door_pressable:
		draw_rect(DOOR_BUTTON.grow(-1.5), INK, false, 2.0)


func _supply_lamp(power: PowerSupply) -> Array:
	if not power.has_contact():
		return ["沒有電", LIMIT_COLOR]
	return ["電壓偏低", ATS_COLOR] if power.is_low() else ["供電正常", GREEN]


func _can_depart(session: DriveSession) -> bool:
	return session.train.is_stopped() and session.platform.is_closed() and not session.ats.is_tripped \
			and not session.is_waiting_to_depart()


func _draw() -> void:
	_draw_speedometer()
	_draw_gauge(GAUGE_CENTERS[0], "煞車 kPa", str(roundi(_brake * BRAKE_KPA / 5.0) * 5), 0.0, _brake, BRAKE_COLOR)
	_draw_gauge(GAUGE_CENTERS[1], "安培", str(roundi(_amps)), inverse_lerp(AMPS.x, AMPS.y, 0.0), inverse_lerp(AMPS.x, AMPS.y, _amps), POWER_COLOR if _amps >= 0.0 else GREEN)
	_draw_gauge(GAUGE_CENTERS[2], "伏特", str(roundi(_volts)), 0.0, inverse_lerp(VOLTS.x, VOLTS.y, _volts), GREEN if _volts > PowerSupply.LOW_V else ATS_COLOR)
	if not _is_dark:
		_draw_notches()
		_draw_direction()
		_draw_screen()
	_draw_door()
	for i in _lamps.size():
		var rows := ceili(float(_lamps.size()) / LAMP_COLUMNS)
		var cell := (LAMP_AREA.size + Vector2.ONE * LAMP_GAP) / Vector2(LAMP_COLUMNS, rows)
		var place := LAMP_AREA.position + cell * Vector2(i % LAMP_COLUMNS, floori(float(i) / LAMP_COLUMNS))
		_draw_lamp(Rect2(place, cell - Vector2.ONE * LAMP_GAP), _lamps[i])
	draw_texture_rect(GLASS, Rect2(Vector2.ZERO, PANEL_SIZE), false)


func _draw_speedometer() -> void:
	var limit := _limit / MAX_KMH
	# 外圈色帶：超過現在限速的範圍是紅色。
	draw_arc(SPEED_CENTER, SPEED_RADIUS - 5, _angle(limit), _angle(1.0), 40, LIMIT_COLOR, 5, true)
	for kmh in range(0, MAX_KMH + 1, 5):
		var ratio := kmh / float(MAX_KMH)
		var is_major := kmh % 20 == 0
		var is_ten := kmh % 10 == 0
		_draw_tick(SPEED_CENTER, SPEED_RADIUS - 6, ratio, 15 if is_major else 10 if is_ten else 6, INK if is_ten else DIM, 3.0 if is_major else 1.5)
		if is_major:
			_draw_centered(SPEED_CENTER + _direction(ratio) * 57, str(kmh), 17, INK)
	if _ceiling < MAX_KMH:
		_draw_tick(SPEED_CENTER, SPEED_RADIUS, _ceiling / MAX_KMH, 20, ATS_COLOR, 6)
	_draw_centered(SPEED_CENTER + Vector2(0, -24), "km/h", 13, DIM)
	_draw_needle(SPEED_CENTER, 70, minf(1.0, _kmh / MAX_KMH), 11.0)
	# 指針下方的數字時速。
	var box := StyleBoxFlat.new()
	box.bg_color = Color("05080a")
	box.border_color = Color("3a4047")
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	draw_style_box(box, Rect2(SPEED_CENTER + Vector2(-32, 38), Vector2(64, 36)))
	if _is_dark:
		return
	_draw_centered(SPEED_CENTER + Vector2(0, 56), str(roundi(_kmh)), 32, LIMIT_COLOR if _is_overspeed else GREEN)


## 色帶從 zero 畫到 value，readout 是中間的數字。
func _draw_gauge(center: Vector2, title: String, readout: String, zero: float, value: float, color: Color) -> void:
	value = clampf(value, 0.0, 1.0)
	draw_arc(center, GAUGE_RADIUS - 6, _angle(0.0), _angle(1.0), 40, Color(DIM, 0.25), 5, true)
	draw_arc(center, GAUGE_RADIUS - 6, _angle(minf(zero, value)), _angle(maxf(zero, value) + 0.004), 32, color, 5, true)
	for i in 13:
		var is_major := i % 2 == 0
		_draw_tick(center, GAUGE_RADIUS - 8, i / 12.0, 8 if is_major else 4, INK if is_major else DIM, 2.0 if is_major else 1.2)
	_draw_needle(center, GAUGE_RADIUS - 15, value, 7.0)
	_draw_centered(center + Vector2(0, 22), "" if _is_dark else readout, 15, INK)
	_draw_centered(center + Vector2(0, 39), title, 14, INK)


## 段位燈條：左邊是緊急和煞車，中間 N，右邊是加速。從 N 亮到現在的段位，目前這一段最亮。
func _draw_notches() -> void:
	var count := _notches.y - _notches.x + 1
	var width := NOTCH_AREA.size.x / count
	for i in count:
		var value := _notches.x + i
		var area := Rect2(NOTCH_AREA.position + Vector2(i * width + 1.0, 0), Vector2(width - 2.0, NOTCH_AREA.size.y))
		var color := _notch_color(value)
		var is_now := value == _notch
		var is_passed := value != 0 and signi(value) == signi(_notch) and absi(value) < absi(_notch)
		draw_rect(area, color if is_now else Color(color, 0.38) if is_passed else Color("15191d"))
		draw_rect(Rect2(area.position, Vector2(area.size.x, 3)), Color(color, 0.9))
		var text := "EB" if value == _notches.x else "N" if value == 0 else "%s%d" % ["P" if value > 0 else "B", absi(value)]
		_draw_centered(area.get_center() + Vector2(0, 1), text, 15, DARK if is_now else INK if is_passed else LAMP_INK)


func _notch_color(value: int) -> Color:
	if value == _notches.x:
		return LIMIT_COLOR
	return POWER_COLOR if value > 0 else BRAKE_COLOR if value < 0 else INK


func _draw_direction() -> void:
	var cell := Vector2(44, DIRECTION_AREA.size.y)
	for i in DIRECTIONS.size():
		var is_now: bool = DIRECTIONS[i][0] == _direction_now
		var area := Rect2(DIRECTION_AREA.position + Vector2(i * (cell.x + 4.0), 0), cell)
		draw_rect(area, GREEN if is_now else Color("15191d"))
		_draw_centered(area.get_center(), DIRECTIONS[i][1], 19, DARK if is_now else LAMP_INK)
	var color := _notch_color(_notch)
	var text := "惰行" if _notch == 0 else "加速 P%d" % _notch if _notch > 0 else "緊急煞車" if _notch == _notches.x else "煞車 B%d" % -_notch
	_draw_left(DIRECTION_AREA.position + Vector2(162, cell.y / 2.0), text, 20, color)
	_draw_lamp(AUTO_LAMP, ["自動", GREEN if is_auto else LAMP_OFF])


## 行車資訊：限速、前方號誌、ATS 上限、坡度和乘客。
func _draw_screen() -> void:
	if _info.is_empty():
		return
	var left := SCREEN.position.x + 12.0
	var top := SCREEN.position.y
	_draw_left(Vector2(left, top + 26), "限速", 18, DIM)
	_draw_left(Vector2(left + 44, top + 26), _info["limit"], 34, LIMIT_COLOR if _is_overspeed else INK)
	_draw_left(Vector2(left + 118, top + 26), _info["gradient"], 18, SCREEN_INK)
	draw_line(Vector2(left, top + 50), Vector2(SCREEN.end.x - 12, top + 50), Color(DIM, 0.35), 1.0)
	if _info["signal"] != "":
		var lamp := Vector2(left + 11, top + 72)
		draw_circle(lamp, 13, Color(_info["signal_color"], 0.25), true, -1.0, true)
		draw_circle(lamp, 9, _info["signal_color"], true, -1.0, true)
		_draw_left(lamp + Vector2(20, 0), _info["signal"], 22, _info["signal_color"])
	_draw_left(Vector2(left, top + 104), _info["ats"], 20, _info["ats_color"])
	_draw_left(Vector2(left, top + 128), _info["next_limit"], 18, ATS_COLOR)
	_draw_left(Vector2(left, top + 152), _info["load"], 17, DIM)


func _draw_tick(center: Vector2, radius: float, ratio: float, length: float, color: Color, width: float) -> void:
	var direction := _direction(ratio)
	draw_line(center + direction * (radius - 3), center + direction * (radius - 3 - length), color, width, true)


## 前端尖、後端寬的指針，底下有影子。
func _draw_needle(center: Vector2, length: float, ratio: float, hub: float) -> void:
	var forward := _direction(ratio)
	var side := forward.orthogonal() * hub * 0.36
	for part: Array in [[Vector2(2, 4), Color(0, 0, 0, 0.45)], [Vector2.ZERO, NEEDLE]]:
		var origin: Vector2 = center + part[0]
		draw_colored_polygon([origin - forward * hub * 1.8 + side, origin + forward * length + side * 0.2, origin + forward * length - side * 0.2, origin - forward * hub * 1.8 - side], part[1])
	draw_circle(center + Vector2(1, 2), hub + 1.0, Color(0, 0, 0, 0.5), true, -1.0, true)
	draw_circle(center, hub, HUB, true, -1.0, true)
	draw_arc(center, hub - 1.5, PI * 1.05, PI * 1.75, 12, Color(1, 1, 1, 0.5), 1.5, true)


## 指示燈：亮的時候整片發光，沒亮時只看得到淡淡的字。
func _draw_lamp(area: Rect2, lamp: Array, font_size := 19) -> void:
	var is_lit: bool = lamp[1] != LAMP_OFF
	var color: Color = lamp[1]
	var box := StyleBoxFlat.new()
	box.bg_color = color.darkened(0.12) if is_lit else Color("1b1f24")
	box.border_color = color.lightened(0.35) if is_lit else LAMP_OFF
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	if is_lit:
		box.shadow_color = Color(color, 0.35)
		box.shadow_size = 3
	draw_style_box(box, area)
	draw_rect(Rect2(area.position + Vector2(3, 3), Vector2(area.size.x - 6, area.size.y * 0.36)), Color(1, 1, 1, 0.16 if is_lit else 0.04))
	_draw_centered(area.get_center(), lamp[0], font_size, DARK if is_lit else LAMP_INK)


func _draw_left(middle: Vector2, text: String, font_size: int, color: Color) -> void:
	draw_string(get_theme_default_font(), middle + Vector2(0, font_size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw_centered(center: Vector2, text: String, font_size: int, color: Color) -> void:
	var font := get_theme_default_font()
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	draw_string(font, center + Vector2(-text_size.x / 2.0, font_size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _direction(ratio: float) -> Vector2:
	return Vector2.from_angle(_angle(ratio))


func _angle(ratio: float) -> float:
	return lerpf(FROM_ANGLE, TO_ANGLE, clampf(ratio, 0.0, 1.0))
