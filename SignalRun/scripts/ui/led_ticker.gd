class_name LedTicker
extends Control
## 車上那種 LED 跑馬燈：提示的字由右往左跑，跑完就收起來。

const SPEED := 230.0
const FONT_SIZE := 30
const BACK := Color(0.03, 0.035, 0.045, 0.92)
const FRAME := Color("39424f")
const INK := Color("ffb02e")
## 燈點之間的細縫。
const DOT := 3.0
const GAP := Color(0.03, 0.035, 0.045, 0.5)

var _text := ""
var _text_width := 0.0
## 字往左跑了多遠。
var _offset := 0.0
var _left_s := 0.0


func _ready() -> void:
	clip_contents = true
	mouse_filter = MOUSE_FILTER_IGNORE
	hide()


## 至少會完整跑過一次，還有時間就再跑一次，不會跑到一半消失。
func run(text: String, seconds: float) -> void:
	_text = text
	_text_width = _font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	_offset = 0.0
	_left_s = seconds
	show()
	queue_redraw()


func stop() -> void:
	hide()


func _process(delta: float) -> void:
	if not visible:
		return
	_left_s -= delta
	_offset += SPEED * delta
	if _offset > size.x + _text_width:
		if _left_s <= 0.0:
			stop()
		_offset = 0.0
	queue_redraw()


func _font() -> Font:
	return get_theme_default_font()


func _draw() -> void:
	var font := _font()
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	var baseline := (size.y + font.get_ascent(FONT_SIZE) - font.get_descent(FONT_SIZE)) / 2.0
	draw_string(font, Vector2(size.x - _offset, baseline), _text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, INK)
	var lines := PackedVector2Array()
	for i in int(size.x / DOT):
		lines.append_array([Vector2(i * DOT, 0.0), Vector2(i * DOT, size.y)])
	for i in int(size.y / DOT):
		lines.append_array([Vector2(0.0, i * DOT), Vector2(size.x, i * DOT)])
	draw_multiline(lines, GAP, 0.8)
	draw_rect(Rect2(Vector2.ONE, size - Vector2.ONE * 2.0), FRAME, false, 2.0)
