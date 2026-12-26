class_name Hud
extends CanvasLayer
## 駕駛畫面上的文字、把手和結果。只顯示資料，不參與列車計算。

signal restart_requested
signal home_requested
signal reset_requested
signal direction_requested(direction: int)
signal door_requested
signal auto_requested
signal view_requested
signal continue_requested
signal pantograph_requested
signal turn_back_requested
signal picture_changed

const MESSAGE_ABOVE_BOTTOM := 180
const NORMAL := Color("ffffff")
const WARNING := Color("ff6b5e")
const LIMIT_NOTICE_M := 600.0
const ASPECT_TEXT := {
	SignalSystem.Aspect.GREEN: "綠燈",
	SignalSystem.Aspect.YELLOW: "黃燈",
	SignalSystem.Aspect.RED: "紅燈",
}
const MESSAGE_SECONDS := 6.0
## 暫停、視角和地圖按鈕的高度，加上一點空隙。
const MAP_ABOVE_BUTTONS := 94.0
const CURTAIN_S := 0.6

## 平板、摺疊機或直著拿，畫面比手機橫放時高。
var _is_tall := false
var _is_cab_view := true

@onready var controller: MasterController = %MasterController
@onready var _speed: Label = %Speed
@onready var _speed_box: Control = %SpeedBox
@onready var _limit: Label = %Limit
@onready var _next_limit: Label = %NextLimit
@onready var _station: Label = %Station
@onready var _time: Label = %Time
@onready var _reverser: Reverser = %Reverser
@onready var _auto: Button = %AutoButton
@onready var _dashboard: Dashboard = %Dashboard
@onready var _door_panel: DoorPanel = %DoorPanel
@onready var _alert: Label = %Alert
@onready var _signal: Label = %SignalInfo
@onready var _ats: Label = %AtsInfo
@onready var _reset: Button = %ResetButton
@onready var _conditions: Label = %Conditions
@onready var _message: LedTicker = %Message
@onready var _fps: Label = %Fps
@onready var _score: Label = %Score
@onready var _result_heading: Label = %ResultHeading
@onready var _pause_menu: Control = %PauseMenu
@onready var _settings_panel: SettingsPanel = %SettingsPanel
@onready var _pause_button: Button = %PauseButton
@onready var _exit_button: Button = %ExitButton
@onready var _pantograph: Button = %PantographButton
@onready var _minimap: Minimap = %Minimap
@onready var _map_button: Button = %MapButton
@onready var startup_card: StartupCard = %StartupCard
@onready var _turn_back: Button = %TurnBackButton
@onready var _curtain: ColorRect = %Curtain
@onready var _result: Control = %Result
@onready var _result_text: Label = %ResultText


func _ready() -> void:
	_fit_to_screen()
	get_viewport().size_changed.connect(_fit_to_screen)
	%PauseButton.pressed.connect(set_paused.bind(true))
	%ResumeButton.pressed.connect(set_paused.bind(false))
	%PauseSettings.pressed.connect(_settings_panel.open.bind(true))
	_settings_panel.picture_changed.connect(picture_changed.emit)
	_settings_panel.fps_shown_changed.connect(_show_fps)
	%PauseRestart.pressed.connect(restart_requested.emit)
	%PauseHome.pressed.connect(home_requested.emit)
	%ResultRestart.pressed.connect(restart_requested.emit)
	%ResultHome.pressed.connect(home_requested.emit)
	%ResultContinue.pressed.connect(continue_requested.emit)
	_exit_button.pressed.connect(home_requested.emit)
	_exit_button.hide()
	_pantograph.pressed.connect(pantograph_requested.emit)
	_turn_back.pressed.connect(turn_back_requested.emit)
	_turn_back.hide()
	_curtain.hide()
	_map_button.pressed.connect(toggle_map)
	_minimap.layout_changed.connect(_save_map)
	_pause_menu.hide()
	_reverser.direction_requested.connect(direction_requested.emit)
	_door_panel.door_pressed.connect(door_requested.emit)
	%ViewButton.pressed.connect(view_requested.emit)
	_auto.pressed.connect(auto_requested.emit)
	_reset.pressed.connect(reset_requested.emit)
	_reset.hide()
	_speed_box.visible = not _is_cab_view
	_show_switch_buttons()
	_result.hide()
	_show_fps()
	show_conditions()


func _show_fps() -> void:
	_fps.visible = GameSettings.is_fps_shown


## 畫面比較方時，駕駛室留在正中間。提示跟著往上，才不會蓋住儀表板。
func _fit_to_screen() -> void:
	var extra := get_viewport().get_visible_rect().size.y - CameraRig.SCREEN_HEIGHT
	_is_tall = extra > 1.0
	_show_switch_buttons()
	%MessagePlace.add_theme_constant_override("margin_bottom", MESSAGE_ABOVE_BOTTOM + roundi(maxf(0.0, extra) / 2.0))


## 橫放的駕駛室裡，上方就有自動和集電弓的開關，不用再放一次按鈕。畫面比較高時開關離手指遠又小，按鈕留著。
func _show_switch_buttons() -> void:
	_auto.visible = not _is_cab_view or _is_tall
	_pantograph.visible = _auto.visible


func _process(_delta: float) -> void:
	if _fps.visible:
		_fps.text = "%d FPS　畫質 %s" % [roundi(Engine.get_frames_per_second()), Quality.LEVELS[Quality.level()]["name"]]


## 小地圖要等路線建好才能畫。預設放在左下角的按鈕上方。
func build_map(session: DriveSession, geometry: TrackGeometry) -> void:
	_minimap.build(session, geometry)
	_minimap.span_m = GameSettings.map_span_m
	var safe: Control = %SafeArea
	var corner := Vector2(safe.get_theme_constant("margin_left"), get_viewport().get_visible_rect().size.y - safe.get_theme_constant("margin_bottom") - MAP_ABOVE_BUTTONS)
	_minimap.set_window(GameSettings.map_window, corner)
	_show_map(GameSettings.is_map_shown)


func toggle_map() -> void:
	_show_map(not _minimap.visible)
	GameSettings.is_map_shown = _minimap.visible
	GameSettings.save()


func _show_map(is_shown: bool) -> void:
	_minimap.visible = is_shown
	_map_button.set_pressed_no_signal(is_shown)


func _save_map() -> void:
	GameSettings.map_window = _minimap.get_rect()
	GameSettings.map_span_m = _minimap.span_m
	GameSettings.save()


func show_conditions() -> void:
	_conditions.text = RunConditions.describe()


## 結算後按「繼續」：回到遊戲，多一個「離開」按鈕。
func show_free_run(is_to_yard: bool) -> void:
	_result.hide()
	_show_map(GameSettings.is_map_shown)
	_pause_button.show()
	_exit_button.show()
	if is_to_yard:
		show_message("往前開回機廠，不再計分。車門關好就能走", 8.0)
	else:
		show_message("回到遊戲，之後不再計分。按「離開」回主畫面", 8.0)


## 畫面慢慢變黑，完全黑了才算完成。
func close_curtain(text: String) -> void:
	%CurtainText.text = text
	_curtain.modulate.a = 0.0
	_curtain.show()
	var tween := create_tween()
	tween.tween_property(_curtain, "modulate:a", 1.0, CURTAIN_S)
	await tween.finished


## 步驟輪到方向開關時，讓它一明一暗。
func blink_reverser(is_on: bool) -> void:
	_reverser.self_modulate = Color(1.0, 0.85, 0.3) if is_on else Color.WHITE


## 只用燈號表示：按鈕、駕駛台和上方開關的燈都會亮綠色。開始自動駕駛時，還在畫面上的操作提示也收起來。
func show_auto(enabled: bool) -> void:
	_auto.set_pressed_no_signal(enabled)
	_dashboard.is_auto = enabled
	if enabled:
		_message.stop()


func show_view(view: CameraRig.View) -> void:
	_is_cab_view = view == CameraRig.View.CAB
	# 在駕駛室看車上的儀表就好，其他視角看不到駕駛台才用文字。
	_speed_box.visible = not _is_cab_view
	_show_switch_buttons()
	show_message("視角：%s" % CameraRig.NAMES[view] + ("" if _is_cab_view else "　拖動畫面可以轉動"), 3.0)


## 暫停時列車、時間和聲音都會停住。
func set_paused(paused: bool) -> void:
	if _result.visible:
		return
	get_tree().paused = paused
	_pause_menu.visible = paused


func update_from(session: DriveSession, geometry: TrackGeometry, delta: float) -> void:
	var speed := session.train.speed_mps / TrainSim.KMH
	var limit := session.current_limit_kmh()
	_speed.text = "%d" % roundi(speed)
	_speed.modulate = WARNING if session.is_overspeed() else NORMAL
	_alert.text = _describe_alert(session)
	_reset.visible = session.ats.can_reset(session.train) and not session.is_finished
	_turn_back.visible = session.is_in_yard()
	_reverser.direction = session.train.direction
	_reverser.is_locked = not session.train.can_change_direction()
	_dashboard.update_from(session, delta)
	_door_panel.update_from(session, geometry, _is_cab_view)
	_update_signal(session)
	_minimap.update_map()
	_score.text = "%d 分" % session.score.total()
	_pantograph.text = "集電弓\n升起" if session.power.is_raised else "集電弓\n降下"
	_pantograph.set_pressed_no_signal(session.power.is_raised)
	_limit.text = "限速 %d%s" % [int(limit), _describe_gradient(session)]
	_next_limit.text = _describe_next_limit(session)
	_next_limit.visible = _next_limit.text != ""
	_show_on_dashboard(session, limit)
	if session.is_past_last() and not session.is_heading_to_yard():
		_station.text = "自由行駛　不計分" if session.is_free else "終點 %s　請讓乘客下車" % session.target_station()["name"]
		_time.text = RunConditions.clock(session.elapsed_s)
		return
	var station := session.target_station()
	var distance := session.distance_to_target()
	_station.text = "%s　%s" % [station["name"], ("%.1f 公尺" if absf(distance) < 100.0 else "%.0f 公尺") % distance]
	if session.is_heading_to_yard():
		_time.text = "%s　回廠，不計分" % RunConditions.clock(session.elapsed_s)
		return
	_time.text = "%s　表定 %s%s" % [RunConditions.clock(session.elapsed_s), RunConditions.clock(session.target_arrive_s()), _describe_allowance(session)]


func show_message(text: String, seconds := MESSAGE_SECONDS) -> void:
	_message.run(text, seconds)


func show_deduction(points: int, reason: String) -> void:
	show_message("−%d 分　%s" % [points, reason])


func show_station(result: Dictionary) -> void:
	if result["stopped"]:
		show_message("%s到了，%s。請開門" % [result["name"], _describe_error(result["error_m"])], 8.0)
	else:
		show_message("沒有停在%s，繼續開往下一站" % result["name"])


func show_result(session: DriveSession, is_record: bool, was_auto_used: bool, best: int) -> void:
	var lines := PackedStringArray()
	if session.is_failed:
		_result_heading.text = "行車失敗"
		lines.append("ATS 緊急煞車 %d 次，這一局不計分。\n" % session.ats.trip_count)
	else:
		_result_heading.text = "得分 %d" % session.score.total()
		if was_auto_used:
			lines.append("用過自動駕駛，不計入最佳紀錄\n")
		else:
			lines.append(("新紀錄！" if is_record else "最佳紀錄 %d" % best) + "\n")
		for item: Score.Item in Score.FULL:
			lines.append("%s　%d／%d" % [Score.NAMES[item], session.score.points_of(item), Score.FULL[item]])
		lines.append("")
	for result in session.results:
		if result["stopped"]:
			lines.append("%s　%s，%s" % [result["name"], _describe_error(result["error_m"]), _describe_late(result["late_s"])])
		else:
			lines.append("%s　沒有停在停車位置" % result["name"])
	_result_text.text = "\n".join(lines)
	%ResultContinue.text = "開回機廠" if not session.is_failed and session.route.is_ending_at_yard() else "繼續"
	_message.stop()
	_pause_button.hide()
	_show_map(false)
	_result.show()


func _describe_alert(session: DriveSession) -> String:
	if session.is_finished:
		return ""
	if session.ats.is_tripped:
		if not session.train.is_stopped():
			return "ATS 緊急煞車！"
		return "按「復位」就能再開" if session.ats.can_reset(session.train) else "把手拉到煞車，才能復位"
	if session.ats.is_warning:
		return "ATS 警告！看號誌，請減速"
	if session.ats.is_slowing:
		return "超速！ATS 自動減速中"
	if session.is_overspeed():
		return "超速！請減速到 %d 以下" % int(session.current_limit_kmh())
	if not session.power.has_contact() and session.train.notch > 0:
		return "集電弓沒有升起，沒有電"
	if session.train.direction == TrainSim.NEUTRAL and session.train.notch > 0:
		return "方向在 N，把手先收回，再切到 F"
	if not session.platform.is_closed() and session.train.notch > 0:
		return "車門還沒關好，不能出發"
	if session.is_waiting_to_depart() and session.train.notch > 0:
		return "出發號誌還是紅燈"
	if session.needs_adjustment():
		return _describe_adjustment(session.distance_to_target())
	return ""


func _describe_allowance(session: DriveSession) -> String:
	var allowance := roundi(session.allowance_s())
	if allowance <= 0:
		return ""
	var cause := "故障" if session.holds == null or session.holds.allowance_s <= 0.0 else "號誌" if session.faults.allowance_s <= 0.0 else "號誌故障"
	# 換行，免得蓋到前窗上方的開關。
	return "\n%s延誤 +%d 秒" % [cause, allowance]


func _describe_adjustment(distance: float) -> String:
	if distance > 0.0:
		return "還差 %.1f 公尺，再往前一點" % distance
	return "超過 %.1f 公尺，切到 B 倒車" % -distance


func _update_signal(session: DriveSession) -> void:
	var index := session.signals.next_index(session.train.position_m)
	_signal.visible = index != -1
	if index != -1:
		var aspect := session.signals.aspects[index]
		var distance := session.signals.positions[index] - session.train.position_m
		_signal.text = "● %s　%d 公尺" % [ASPECT_TEXT[aspect], int(distance)]
		_signal.modulate = SignalPost.LIT[aspect]
	var ceiling := session.ats.ceiling_kmh
	_ats.visible = ceiling < session.train.max_speed_mps / TrainSim.KMH
	_ats.text = "ATS 上限 %d" % int(ceiling) if _ats.visible else ""
	_ats.modulate = WARNING if session.ats.is_warning or session.ats.is_tripped else NORMAL


## 同樣的行車資訊也顯示在駕駛台的螢幕上。
func _show_on_dashboard(session: DriveSession, limit: float) -> void:
	_dashboard.show_info({
		"limit": str(int(limit)),
		"gradient": _describe_gradient(session).strip_edges(),
		"signal": _signal.text.trim_prefix("● ") if _signal.visible else "",
		"signal_color": _signal.modulate,
		"ats": _ats.text if _ats.visible else "ATS 正常",
		"ats_color": _ats.modulate,
		"next_limit": _next_limit.text,
		"load": "乘客 %d 人" % session.platform.load_now(),
	})


func _describe_gradient(session: DriveSession) -> String:
	var permille := session.route.gradient_at(session.train.position_m)
	if permille == 0.0:
		return ""
	return "　%s %d‰" % ["上坡" if permille > 0.0 else "下坡", absi(int(permille))]


func _describe_next_limit(session: DriveSession) -> String:
	var section := session.route.next_limit(session.train.position_m, LIMIT_NOTICE_M)
	if section.is_empty():
		return ""
	return "%d 公尺後限速 %d" % [int(section["from_m"] - session.train.position_m), int(section["limit_kmh"])]


func _describe_error(error_m: float) -> String:
	if absf(error_m) < 0.05:
		return "剛好停準"
	return "%s %.1f 公尺" % ["超過" if error_m > 0.0 else "還差", absf(error_m)]


func _describe_late(late_s: float) -> String:
	var seconds := roundi(late_s)
	if seconds == 0:
		return "準時"
	return "%s %d 秒" % ["晚" if seconds > 0 else "早", absi(seconds)]
