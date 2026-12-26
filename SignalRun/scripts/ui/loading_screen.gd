class_name LoadingScreen
extends ColorRect
## 準備列車時蓋住整個畫面的讀條。從主畫面開始載入，到駕駛室準備好才淡出，中間換場景時接著原來的進度。

const BACK := Color(0.02, 0.03, 0.05)
const TRACK := Color("1b242e")
const FILL := Color("35d07f")
const BAR_SIZE := Vector2(460, 10)
const FADE_S := 0.6
## 在主畫面載入場景佔全部的多少。
const SCENE_SHARE := 0.25

## 換場景前已經做到哪裡，0 到 1。
static var _carried := 0.0

var _progress := 0.0
var _label := Label.new()
var _percent := Label.new()


func _init(text := "準備列車中…") -> void:
	color = BACK
	process_mode = Node.PROCESS_MODE_ALWAYS
	_label.text = text
	_label.add_theme_font_size_override("font_size", 34)
	_percent.add_theme_font_size_override("font_size", 20)
	_percent.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
	_progress = _carried
	_carried = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for item: Array in [[_label, -70.0], [_percent, 28.0]]:
		var label: Label = item[0]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(label)
		label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		label.grow_horizontal = Control.GROW_DIRECTION_BOTH
		label.position.y += item[1]
	advance(_progress)


## 只會往前，不會倒退。
func advance(ratio: float) -> void:
	_progress = clampf(maxf(_progress, ratio), 0.0, 1.0)
	_percent.text = "%d%%" % roundi(_progress * 100.0)
	queue_redraw()


func progress() -> float:
	return _progress


## 換場景之前呼叫，下一個讀條會接著這個進度。
func carry_on() -> void:
	_carried = _progress


func fade_out() -> void:
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, FADE_S)
	tween.tween_callback(queue_free)


func _draw() -> void:
	var place := Rect2((size - BAR_SIZE) / 2.0, BAR_SIZE)
	draw_rect(place, TRACK)
	draw_rect(Rect2(place.position, Vector2(BAR_SIZE.x * _progress, BAR_SIZE.y)), FILL)
