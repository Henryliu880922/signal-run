class_name RainGlass
extends RefCounted
## 玻璃上的雨滴。駕駛室的前窗、側窗和車廂的窗戶共用同樣的雨，水滴的畫法在 rain_glass.gdshader。
## 車停著時水滴往下流；開快時風把前窗的水滴往上推，側窗的水滴往車尾斜著流。

## 水滴往下流的速度，以及開到多快時前窗的水滴會停住不流。
const FALL_MPS := 0.075
const HOVER_MPS := 60.0 / 3.6
const MAX_FLOW := 1.6
## 側窗水滴的斜度，每一公尺／秒增加多少，最多多斜。
const SLANT_PER_MPS := 0.09
const MAX_SLANT := 1.8

## 有雨刷的那一片、其他朝前的玻璃，以及側面的窗戶。
var wiped := ShaderMaterial.new()
var front := ShaderMaterial.new()
var sides := ShaderMaterial.new()

var _clock_s := 0.0
var _front_flow_m := 0.0
var _side_flow_m := 0.0


func _init() -> void:
	var is_simple := Quality.is_simple()
	var code: Shader = Surfaces.simple_shader("rain_glass") if is_simple else load("res://shaders/rain_glass.gdshader")
	for material: ShaderMaterial in [wiped, front, sides]:
		material.shader = code
		if is_simple:
			for picture: String in ["drops", "runs"]:
				material.set_shader_parameter(picture, Surfaces.texture(picture + ".png"))


## speed_mps 往前開是正的，倒車是負的。light 是天空的顏色。
func update(wetness: float, speed_mps: float, light: Color, delta: float) -> void:
	_clock_s += delta
	var front_flow := front_flow_at(speed_mps)
	var side_flow := minf(1.0 + absf(speed_mps) / HOVER_MPS, MAX_FLOW)
	_front_flow_m += front_flow * FALL_MPS * delta
	_side_flow_m += side_flow * FALL_MPS * delta
	for material: ShaderMaterial in [wiped, front, sides]:
		var is_side := material == sides
		material.set_shader_parameter("wet", wetness)
		material.set_shader_parameter("clock_s", _clock_s)
		material.set_shader_parameter("light", light)
		material.set_shader_parameter("flow_m", _side_flow_m if is_side else _front_flow_m)
		material.set_shader_parameter("flow_now", clampf(side_flow if is_side else front_flow, -1.0, 1.0))
	sides.set_shader_parameter("slant", clampf(speed_mps * SLANT_PER_MPS, -MAX_SLANT, MAX_SLANT))


## 前窗水滴的流向：1 是正常往下，0 是被風托住，負的是往上。
static func front_flow_at(speed_mps: float) -> float:
	var push := maxf(speed_mps, 0.0) / HOVER_MPS
	return maxf(1.0 - push * push, -MAX_FLOW)


## 做一片玻璃。across 和 up 是兩個邊，側窗的 across 要朝車尾。
## start_m 是貼圖從哪裡開始，每一片不同，才不會每扇窗的雨滴都一樣。
static func add_pane(batch: MeshBatch, material: ShaderMaterial, corner: Vector3, across: Vector3, up: Vector3, start_m := 0.0) -> void:
	var from := Vector2(start_m, 0)
	var to := from + Vector2(across.length(), up.length())
	var uvs := [from, Vector2(to.x, 0), to, Vector2(from.x, to.y)]
	batch.trapezoid(Transform3D.IDENTITY, [corner, corner + across, corner + across + up, corner + up], material, Color.WHITE, uvs)
