class_name StartupCard
extends PanelContainer
## 冷車啟動和收車的步驟提示：做完的變綠，輪到的是黃色，下面說明怎麼做。

const DONE := Color("35d07f")
const NOW := Color("f2c230")
const LATER := Color("9eb8d6")
const FONT_SIZE := 22

## 上緣的位置。收車時上面有「換端駕駛」按鈕，要往下讓。
const TOP := 140
const TOP_BELOW_BUTTON := 222

var _is_open := true
var _shown := ""

@onready var _title: Label = %StartupTitle
@onready var _steps: GridContainer = %StartupSteps
@onready var _hint: Label = %StartupHint
@onready var _toggle: Button = %StartupToggle


func _ready() -> void:
	_toggle.pressed.connect(_toggle_open)
	hide()


## done 和 steps 一樣長。next 是輪到的那一步，全部做完時是 -1。
func show_steps(title: String, steps: Array[Startup.Step], done: Array[bool], next: int, hint: String, is_below_button: bool) -> void:
	show()
	(get_parent() as MarginContainer).add_theme_constant_override("margin_top", TOP_BELOW_BUTTON if is_below_button else TOP)
	_title.text = title
	_hint.text = hint
	var now := "%s %s %d" % [steps, done, next]
	if now == _shown:
		return
	_shown = now
	for old in _steps.get_children():
		_steps.remove_child(old)
		old.queue_free()
	for i in steps.size():
		var label := Label.new()
		label.text = "%s %d %s" % ["●" if done[i] else "○", i + 1, Startup.TEXTS[steps[i]][0]]
		label.custom_minimum_size.x = 190
		label.add_theme_font_size_override("font_size", FONT_SIZE)
		label.add_theme_color_override("font_color", DONE if done[i] else NOW if i == next else LATER)
		_steps.add_child(label)


func _toggle_open() -> void:
	_is_open = not _is_open
	_steps.visible = _is_open
	_hint.visible = _is_open
	_toggle.text = "收起" if _is_open else "看步驟"
