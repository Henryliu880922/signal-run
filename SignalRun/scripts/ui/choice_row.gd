class_name ChoiceRow
extends BoxContainer
## 一排只能選一個的按鈕，例如天氣或時間。也可以直著排。

signal chosen(key: String)

var _buttons := {}


## 可以重複呼叫，舊的按鈕會換掉。
func setup(options: Dictionary, selected: String) -> void:
	for old: Button in _buttons.values():
		remove_child(old)
		old.queue_free()
	_buttons.clear()
	var group := ButtonGroup.new()
	for key: String in options:
		var button := Button.new()
		button.text = options[key]["name"]
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = key == selected
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(118, 60)
		button.theme_type_variation = &"ChoiceButton"
		button.pressed.connect(chosen.emit.bind(key))
		add_child(button)
		_buttons[key] = button


## 由程式改選另一個，不會發出 chosen。
func select(key: String) -> void:
	for other: String in _buttons:
		_buttons[other].set_pressed_no_signal(other == key)
