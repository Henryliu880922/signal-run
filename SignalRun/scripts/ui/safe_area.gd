class_name SafeArea
extends MarginContainer
## 讓內容避開手機的鏡頭孔和圓角。


func _ready() -> void:
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)


func _apply_safe_area() -> void:
	var margins := Vector4(28, 20, 28, 20)
	if OS.has_feature("mobile"):
		var screen := Vector2(DisplayServer.window_get_size())
		var safe := Rect2(DisplayServer.get_display_safe_area())
		var ratio := get_viewport().get_visible_rect().size.x / screen.x
		margins.x = maxf(margins.x, safe.position.x * ratio)
		margins.y = maxf(margins.y, safe.position.y * ratio)
		margins.z = maxf(margins.z, (screen.x - safe.end.x) * ratio)
		margins.w = maxf(margins.w, (screen.y - safe.end.y) * ratio)
	add_theme_constant_override("margin_left", int(margins.x))
	add_theme_constant_override("margin_top", int(margins.y))
	add_theme_constant_override("margin_right", int(margins.z))
	add_theme_constant_override("margin_bottom", int(margins.w))
