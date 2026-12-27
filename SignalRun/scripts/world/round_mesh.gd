class_name RoundMesh
extends RefCounted
## 做有圓角、倒角和圓弧的零件：先給外圍的形狀，再給由下往上的側面輪廓，一圈一圈接起來。
## 全部合成一個模型。顏色寫在頂點上，透明度那一格是金屬感（給 desk.gdshader 用）。

## 相鄰兩段側面的夾角小於這個，看起來就是圓滑的，不會有稜線。
const SMOOTH := deg_to_rad(40.0)

var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()
var _indices := PackedInt32Array()


## 圓形的外圍，半徑寫在側面輪廓裡。每一項是 [位置, 朝外的方向]。
static func circle(sides: int) -> Array:
	var outline := []
	for i in sides:
		outline.append([Vector2.ZERO, Vector2.from_angle(TAU * i / sides)])
	return outline


## 圓角方形。側面輪廓的第一個數字是往外多大，0 就是 size 的大小。
static func rectangle(size: Vector2, radius: float, corner_sides: int) -> Array:
	var outline := []
	for corner in 4:
		var direction := Vector2.from_angle(PI / 4.0 + corner * PI / 2.0).sign()
		var center := direction * (size / 2.0 - Vector2.ONE * radius)
		for i in corner_sides + 1:
			var normal := Vector2.from_angle(corner * PI / 2.0 + PI / 2.0 * i / corner_sides)
			outline.append([center + normal * radius, normal])
	return outline


## profile 每一點是（往外多少, 高度）。由外側往上、越過頂端再往裡面走，表面就朝外。
## colors 是每一段的顏色，比段數少時沿用最後一個。is_capped 時最後一圈會封起來。
func stack(place: Transform3D, outline: Array, profile: Array[Vector2], colors: Array[Color], is_capped := true) -> void:
	var count := outline.size()
	var slopes: Array[Vector2] = []
	for i in profile.size() - 1:
		var along := (profile[i + 1] - profile[i]).normalized()
		slopes.append(Vector2(along.y, -along.x))
	for i in slopes.size():
		var color := colors[mini(i, colors.size() - 1)]
		var first := _points.size()
		for end in 2:
			var near := slopes[i]
			var other := i - 1 if end == 0 else i + 1
			if other >= 0 and other < slopes.size() and absf(near.angle_to(slopes[other])) < SMOOTH:
				near = (near + slopes[other]).normalized()
			for spot: Array in outline:
				var flat: Vector2 = spot[0] + spot[1] * profile[i + end].x
				var facing: Vector2 = spot[1] * near.x
				_add(place, Vector3(flat.x, flat.y, profile[i + end].y), Vector3(facing.x, facing.y, near.y), color)
		for a in count:
			var b := (a + 1) % count
			_indices.append_array([first + a, first + count + b, first + b, first + a, first + count + a, first + count + b])
	if is_capped:
		var top := _points.size()
		var color := colors[-1]
		for spot: Array in outline:
			var flat: Vector2 = spot[0] + spot[1] * profile[-1].x
			_add(place, Vector3(flat.x, flat.y, profile[-1].y), Vector3.BACK, color)
		for a in range(1, count - 1):
			_indices.append_array([top, top + a + 1, top + a])


## 四方形的平面，整張圖貼滿。
func sheet(place: Transform3D, size: Vector2, color: Color) -> void:
	var first := _points.size()
	for uv: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
		_add(place, Vector3((uv.x - 0.5) * size.x, (0.5 - uv.y) * size.y, 0.0), Vector3.BACK, color, uv)
	_indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])


## 直的邊每隔一段多加點，要貼在弧面上時才彎得過去。
static func divide(outline: Array, step: float) -> Array:
	var all := []
	for i in outline.size():
		var here: Array = outline[i]
		var next: Array = outline[(i + 1) % outline.size()]
		var pieces := maxi(1, ceili(here[0].distance_to(next[0]) / step))
		for k in pieces:
			all.append([here[0].lerp(next[0], float(k) / pieces), here[1].lerp(next[1], float(k) / pieces).normalized()])
	return all


## 把整個零件彎到弧面上。place_at 給平面上一點（Vector2），回傳弧面上那一點的位置和方向。
func bend(place_at: Callable) -> void:
	for i in _points.size():
		var spot: Transform3D = place_at.call(Vector2(_points[i].x, _points[i].y))
		_points[i] = spot * Vector3(0, 0, _points[i].z)
		_normals[i] = (spot.basis * _normals[i]).normalized()


func arrays() -> Array:
	var all := []
	all.resize(Mesh.ARRAY_MAX)
	all[Mesh.ARRAY_VERTEX] = _points
	all[Mesh.ARRAY_NORMAL] = _normals
	all[Mesh.ARRAY_COLOR] = _colors
	all[Mesh.ARRAY_TEX_UV] = _uvs
	all[Mesh.ARRAY_INDEX] = _indices
	return all


func to_node(material: Material) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays())
	mesh.surface_set_material(0, material)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	return node


func triangles() -> int:
	return floori(_indices.size() / 3.0)


func _add(place: Transform3D, point: Vector3, normal: Vector3, color: Color, uv := Vector2(0.5, 0.5)) -> void:
	_points.append(place * point)
	_normals.append((place.basis * normal).normalized())
	_colors.append(color)
	_uvs.append(uv)
