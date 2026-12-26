class_name SignalPost
extends Node3D
## 路邊的三色號誌，由上到下為綠、黃、紅。

const LENS_RADIUS_M := 0.22
const LENS_SPACING_M := 0.6
## 距離超過這個值後把燈稍微放大，遠處才不會完全看不到。
const FULL_SIZE_DISTANCE_M := 180.0
const MAX_ENLARGE := 1.8
const HOUSING := Color("20242b")
const POLE := Color("6d757f")
const OFF := Color("0b0d10")
const LIT := {
	SignalSystem.Aspect.GREEN: Color("2bf08a"),
	SignalSystem.Aspect.YELLOW: Color("ffc21f"),
	SignalSystem.Aspect.RED: Color("ff3b30"),
}

var _lenses := {}
var _aspect := -1


func _init() -> void:
	_add_box(Vector3(0, 2.2, 0), Vector3(0.14, 4.8, 0.14), POLE)
	_add_box(Vector3(0, 4.9, 0), Vector3(0.75, 2.0, 0.2), HOUSING)
	var height := 4.9 + LENS_SPACING_M
	for aspect: SignalSystem.Aspect in LIT:
		var mesh := CylinderMesh.new()
		mesh.top_radius = LENS_RADIUS_M
		mesh.bottom_radius = LENS_RADIUS_M
		mesh.height = 0.04
		mesh.radial_segments = 20
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var lens := MeshInstance3D.new()
		lens.mesh = mesh
		lens.material_override = material
		lens.rotation_degrees.x = 90
		lens.position = Vector3(0, height, 0.13)
		add_child(lens)
		_lenses[aspect] = lens
		# 燈上方的遮陽罩。
		_add_box(Vector3(0, height + LENS_RADIUS_M * 1.2, 0.24), Vector3(LENS_RADIUS_M * 2.2, 0.03, 0.3), HOUSING)
		height -= LENS_SPACING_M


func show_aspect(aspect: SignalSystem.Aspect, distance_m: float) -> void:
	var lit_lens: MeshInstance3D = _lenses[aspect]
	var enlarge := clampf(distance_m / FULL_SIZE_DISTANCE_M, 1.0, MAX_ENLARGE)
	lit_lens.scale = Vector3(enlarge, 1.0, enlarge)
	if aspect == _aspect:
		return
	_aspect = aspect
	for key: SignalSystem.Aspect in _lenses:
		var lens: MeshInstance3D = _lenses[key]
		var is_lit := key == aspect
		var material: StandardMaterial3D = lens.material_override
		material.albedo_color = LIT[key] if is_lit else OFF
		# 起霧時燈光也會被霧遮住，其他天氣保持清楚。
		material.disable_fog = is_lit and RunConditions.weather != "fog"
		if not is_lit:
			lens.scale = Vector3.ONE


func _add_box(offset: Vector3, size: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = Surfaces.solid(color)
	node.position = offset
	add_child(node)
