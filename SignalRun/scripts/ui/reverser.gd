class_name Reverser
extends Control
## 方向開關：F 前進、N 空檔、B 後退。可以點，也可以拖。只負責顯示和送出要求，能不能切換由列車決定。

signal direction_requested(direction: int)

const POSITIONS := [
	[TrainSim.FORWARD, "F", "前進"],
	[TrainSim.NEUTRAL, "N", "空檔"],
	[TrainSim.BACKWARD, "B", "後退"],
]
const TRACK_COLOR := Color(0.05, 0.08, 0.13, 0.82)
const TEXT_COLOR := Color("dbe4ef")
const CHOSEN_COLOR := Color("35d07f")
const CHOSEN_TEXT := Color("0e1622")
## 行駛中不能切換，整個變淡。
const LOCKED_ALPHA := 0.5

var direction := TrainSim.NEUTRAL:
	set(value):
		if value != direction:
			direction = value
			queue_redraw()

var _touch_index := -1
var _touch_row := -1

var is_locked := false:
	set(value):
		if value != is_locked:
			is_locked = value
			modulate.a = LOCKED_ALPHA if is_locked else 1.0


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _touch_index == -1:
			_touch_index = event.index
			_touch_row = -1
			_move_to(event.position.y)
		elif not event.pressed and event.index == _touch_index:
			_touch_index = -1
	elif event is InputEventScreenDrag and event.index == _touch_index:
		_move_to(event.position.y)


## 點擊和拖動都一樣：手指移到哪一格，就要求切到哪一格。
func _move_to(y: float) -> void:
	var row := clampi(floori(y / _row_height()), 0, POSITIONS.size() - 1)
	if row == _touch_row:
		return
	_touch_row = row
	if POSITIONS[row][0] != direction:
		direction_requested.emit(POSITIONS[row][0])


func _draw() -> void:
	var background := StyleBoxFlat.new()
	background.bg_color = TRACK_COLOR
	background.set_corner_radius_all(18)
	draw_style_box(background, Rect2(Vector2.ZERO, size))
	var chosen := StyleBoxFlat.new()
	chosen.bg_color = CHOSEN_COLOR
	chosen.set_corner_radius_all(12)
	var font := get_theme_default_font()
	for i in POSITIONS.size():
		var top := i * _row_height()
		var is_chosen: bool = POSITIONS[i][0] == direction
		if is_chosen:
			draw_style_box(chosen, Rect2(6, top + 5, size.x - 12, _row_height() - 10))
		var color := CHOSEN_TEXT if is_chosen else TEXT_COLOR
		var baseline := top + _row_height() / 2.0
		draw_string(font, Vector2(16, baseline + 12), POSITIONS[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 34, color)
		draw_string(font, Vector2(46, baseline + 8), POSITIONS[i][2], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, color)


func _row_height() -> float:
	return size.y / POSITIONS.size()
