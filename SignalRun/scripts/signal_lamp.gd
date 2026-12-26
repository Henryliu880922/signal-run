class_name SignalLamp
extends Control
## 畫出三色號誌，由上到下為綠、黃、紅。

const COLORS := {
	"green": Color("35d07f"),
	"yellow": Color("ffc23d"),
	"red": Color("ff4d4d"),
}
const BODY_COLOR := Color("1b2738")
const OFF_COLOR := Color("0b111a")

var aspect := "green":
	set(value):
		aspect = value
		queue_redraw()


func _draw() -> void:
	var body := StyleBoxFlat.new()
	body.bg_color = BODY_COLOR
	body.set_corner_radius_all(int(size.x / 2.0))
	draw_style_box(body, Rect2(Vector2.ZERO, size))
	var step := size.y / COLORS.size()
	var radius := size.x * 0.3
	var index := 0
	for key: String in COLORS:
		var center := Vector2(size.x / 2.0, step * (index + 0.5))
		if key == aspect:
			draw_circle(center, radius * 1.3, Color(COLORS[key], 0.25))
		draw_circle(center, radius, COLORS[key] if key == aspect else OFF_COLOR)
		index += 1
