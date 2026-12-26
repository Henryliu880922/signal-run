class_name MasterController
extends Control
## 右側的直式把手。可以按住上下拖動，也可以直接點某一段。

signal notch_changed(notch: int)

## 手指移動不到半格算點擊，超過就算拖動。
const TAP_SLOP := 0.5

const TRACK_COLOR := Color(0.05, 0.08, 0.13, 0.82)
const TEXT_COLOR := Color("dbe4ef")
const POWER_COLOR := Color("4aa3ff")
const NEUTRAL_COLOR := Color("dbe4ef")
const BRAKE_COLOR := Color("ffb03d")
const EMERGENCY_COLOR := Color("ff4d4d")

var max_notch := 4
var min_notch := -7
var notch := 0:
	set(value):
		var limited := clampi(value, min_notch, max_notch)
		if limited == notch:
			return
		notch = limited
		queue_redraw()
		notch_changed.emit(notch)

var _touch_index := -1
var _drag_from_y := 0.0
var _drag_from_notch := 0
var _is_dragging := false


func notch_name(value: int) -> String:
	if value > 0:
		return "P%d" % value
	if value == 0:
		return "N"
	return "緊急" if value == min_notch else "B%d" % -value


func notch_color(value: int) -> Color:
	if value > 0:
		return POWER_COLOR
	if value == 0:
		return NEUTRAL_COLOR
	return EMERGENCY_COLOR if value == min_notch else BRAKE_COLOR


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _touch_index == -1:
			_touch_index = event.index
			_drag_from_y = event.position.y
			_drag_from_notch = notch
			_is_dragging = false
		elif not event.pressed and event.index == _touch_index:
			_touch_index = -1
			if not _is_dragging and not event.canceled:
				_tap(event.position.y)
	elif event is InputEventScreenDrag and event.index == _touch_index:
		var rows: float = (_drag_from_y - event.position.y) / _notch_height()
		_is_dragging = _is_dragging or absf(rows) >= TAP_SLOP
		if _is_dragging:
			notch = _drag_from_notch + roundi(rows)


func _tap(y: float) -> void:
	# 點在目前的把手上不動作，避免誤觸隔壁段。
	if absf(y - _grip_center_y()) <= _grip_height() / 2.0:
		return
	notch = max_notch - floori(y / _notch_height())


func _draw() -> void:
	var background := StyleBoxFlat.new()
	background.bg_color = TRACK_COLOR
	background.set_corner_radius_all(18)
	draw_style_box(background, Rect2(Vector2.ZERO, size))
	var font := get_theme_default_font()
	var row := _notch_height()
	for value in range(min_notch, max_notch + 1):
		var y := (max_notch - value + 0.5) * row
		draw_rect(Rect2(20, y - 2, 34, 4), Color(notch_color(value), 0.9))
		if value != notch:
			draw_string(font, Vector2(70, y + 9), notch_name(value), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, TEXT_COLOR)
	var grip := StyleBoxFlat.new()
	grip.bg_color = notch_color(notch)
	grip.set_corner_radius_all(12)
	var grip_height := _grip_height()
	var center_y := _grip_center_y()
	draw_style_box(grip, Rect2(8, center_y - grip_height / 2.0, size.x - 16, grip_height))
	draw_string(font, Vector2(8, center_y + 11), notch_name(notch), HORIZONTAL_ALIGNMENT_CENTER, size.x - 16, 32, Color("0e1622"))


func _notch_height() -> float:
	return size.y / (max_notch - min_notch + 1)


func _grip_height() -> float:
	return _notch_height() * 1.25


func _grip_center_y() -> float:
	var half := _grip_height() / 2.0
	return clampf((max_notch - notch + 0.5) * _notch_height(), half, size.y - half)
