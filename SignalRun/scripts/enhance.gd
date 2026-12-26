class_name Enhance
extends CanvasLayer
## 畫質增強：3D 畫面畫細一點，放大時順著邊緣的方向補，看起來更清楚、顏色更鮮明，燈光可以加上光暈。和「畫質」分開選。

const LEVELS := {
	"off": {"name": "關", "note": "原本的畫面，最順暢"},
	"clear": {"name": "清晰", "note": "線條和遠處更清楚，較耗效能", "glow": false},
	"full": {"name": "清晰＋光暈", "note": "燈光會暈開，最耗效能", "glow": true},
}
const DEFAULT := "off"
## 在 3D 畫面上面、介面下面。
const LAYER := -1
const SHARP := 0.6
const COLOR_BOOST := 1.12
## 天黑時本來就暗，不再壓暗。
const CONTRAST := 0.22
const CONTRAST_DARK := 0.0
const GLOW_STRENGTH := 1.4
const GLOW_STRENGTH_DARK := 3.0
## 多亮才會有光暈。天黑時燈光比較容易暈開，白天只有很亮的地方會。
const GLOW_FROM := 0.8
const GLOW_FROM_DARK := 0.1

static var choice := DEFAULT

var _material := ShaderMaterial.new()


static func describe() -> String:
	return LEVELS[choice]["note"]


## 每一局開始和途中改設定時呼叫。選「關」時什麼都不加，完全不用效能。
static func add_to(game: Node, environment: Environment) -> void:
	for old in game.get_children():
		if old is Enhance:
			old.free()
	environment.glow_enabled = choice != "off" and LEVELS[choice]["glow"]
	if choice == "off":
		return
	environment.glow_intensity = GLOW_STRENGTH_DARK if RunConditions.lights_on() else GLOW_STRENGTH
	environment.glow_bloom = 0.0
	environment.glow_hdr_threshold = GLOW_FROM_DARK if RunConditions.lights_on() else GLOW_FROM
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	game.add_child(Enhance.new())


func _ready() -> void:
	layer = LAYER
	_material.shader = load("res://shaders/enhance.gdshader")
	_material.set_shader_parameter("sharp", SHARP)
	_material.set_shader_parameter("color_boost", COLOR_BOOST)
	_material.set_shader_parameter("contrast", CONTRAST_DARK if RunConditions.lights_on() else CONTRAST)
	var cover := ColorRect.new()
	cover.material = _material
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(cover)
	get_viewport().size_changed.connect(update_step)
	update_step()


## 視窗大小或畫質改變後，重新算 3D 畫面實際畫了幾點。
func update_step() -> void:
	var drawn := (Vector2(get_window().size) * get_viewport().scaling_3d_scale).floor()
	_material.set_shader_parameter("drawn", drawn.max(Vector2.ONE))
