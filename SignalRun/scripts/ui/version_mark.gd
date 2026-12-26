class_name VersionMark
extends CanvasLayer
## 每個畫面左下角的版號水印，壓在所有介面上面，但不會擋住點擊。

const COLOR := Color(1, 1, 1, 0.5)
const FONT_SIZE := 13
## 離左邊和下緣的距離。左邊留多一點，避開手機的圓角。
const PLACE := Vector2(48, 1)


func _init() -> void:
	layer = 100


func _ready() -> void:
	var label := Label.new()
	label.text = text()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_color", COLOR)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.35))
	label.add_theme_constant_override("outline_size", 3)
	add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	label.position += Vector2(PLACE.x, -PLACE.y)


static func text() -> String:
	return "出發進行 Signal Run　%s" % ProjectSettings.get_setting("application/config/version")
