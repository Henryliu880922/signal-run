class_name DashboardGlass
extends CanvasLayer
## 儀表的數字、燈色和立體指針。照螢幕原本的解析度畫，每一點都對準 3D 儀表板的位置，所以 3D 畫面畫得粗時一樣清楚，轉頭時也有遠近。

## 在畫質增強上面、介面下面。
const LAYER := 0
const REFLECTION := preload("res://assets/textures/dash_glass.png")
## 錶面的圓邊分成幾段。
const DIAL_SIDES := 48
## 指針、軸心和錶面玻璃在錶面上面多高。
const NEEDLE_Z := 8.0
const RIDGE_Z := 2.6
const HUB_Z := 14.0
const NEEDLE := Color("ff5a36")
const NEEDLE_LIGHT := Color("ff8a63")
const NEEDLE_DARK := Color("c33a1b")
const HUB_SIDE := Color("0c0e10")
const HUB_LIGHT := Color("7d868e")
const HUB_DARK := Color("1d2125")
const SHADOW := Color(0, 0, 0, 0.5)
const SHADOW_SHIFT := Vector2(5, 8)
## 光從左上方來。
const LIGHT := Vector2(-0.5, -0.87)
## 邊緣淡出的寬度，斜的指針才不會有鋸齒。
const SOFT_PX := 1.1

var _texture: Texture2D
var _model: DashModel
var _dashboard: Dashboard
var _item: RID
var _camera: Camera3D
var _to_screen: Transform3D

var _points := PackedVector2Array()
var _uvs := PackedVector2Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()


func setup(dashboard: Dashboard, texture: Texture2D, model: DashModel) -> void:
	layer = LAYER
	_dashboard = dashboard
	_texture = texture
	_model = model
	var sheet := Node2D.new()
	add_child(sheet)
	_item = sheet.get_canvas_item()


## 每個畫面都要重算，列車會晃、駕駛會轉頭。
func update_from(camera: Camera3D) -> void:
	_camera = camera
	_to_screen = _model.global_transform
	RenderingServer.canvas_item_clear(_item)
	for needle in _dashboard.needles():
		_add_face(needle["center"], needle["radius"], needle["rim"])
	_add_patch(Dashboard.SCREEN, DashModel.SCREEN_Z)
	_add_patch(Dashboard.NOTCH_AREA, DashModel.STRIP_Z)
	_add_patch(Dashboard.DIRECTION_AREA, DashModel.STRIP_Z)
	_add_patch(Dashboard.DOOR_BUTTON, _model.door_z())
	for area in Dashboard.lamp_areas():
		_add_patch(area, DashModel.LAMP_Z)
	_flush(_texture)
	for needle in _dashboard.needles():
		_add_needle(needle)
	_flush(null)
	for needle in _dashboard.needles():
		_add_face(needle["center"], needle["radius"], needle["rim"])
	_add_patch(Dashboard.SCREEN, DashModel.SCREEN_Z)
	_flush(REFLECTION)


func _flush(texture: Texture2D) -> void:
	RenderingServer.canvas_item_add_triangle_array(_item, _indices, _points, _colors, _uvs, PackedInt32Array(), PackedFloat32Array(), texture.get_rid() if texture != null else RID())
	_points.clear()
	_uvs.clear()
	_colors.clear()
	_indices.clear()


func _project(point: Vector2, height: float) -> Vector2:
	return _camera.unproject_position(_to_screen * _model.spot(point, height))


func _add_vertex(point: Vector2, height: float) -> void:
	_points.append(_project(point, height))
	_uvs.append(point / Dashboard.PANEL_SIZE)
	_colors.append(Color.WHITE)


func _add_patch(area: Rect2, height: float) -> void:
	var first := _points.size()
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
		_add_vertex(area.position + area.size * corner, height)
	_indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])


## 錶面。斜著看時，靠近自己這一側的外框會擋住一部分，擋住的地方不畫。
func _add_face(center: Vector2, radius: float, rim_z: float) -> void:
	var opening := _seen_through(center, rim_z)
	var middle: Vector2 = opening[0]
	var limit: float = radius * opening[1]
	var first := _points.size()
	_add_vertex(center, DashModel.FACE_Z)
	for i in DIAL_SIDES:
		var along := Vector2.from_angle(TAU * i / DIAL_SIDES)
		_add_vertex(center + along * reach(along, middle, limit, radius), DashModel.FACE_Z)
		_indices.append_array([first, first + 1 + i, first + 1 + (i + 1) % DIAL_SIDES])


## 從眼睛穿過錶框的開口，投到錶面上是哪一個圓：[離錶中心多遠, 放大幾倍]。
func _seen_through(center: Vector2, rim_z: float) -> Array:
	var eye := _to_screen.affine_inverse() * _camera.global_position / _model.pixel()
	var from := Vector2(eye.x, -eye.y) + Dashboard.PANEL_SIZE / 2.0
	var grow := (eye.z - DashModel.FACE_Z) / (eye.z - rim_z)
	return [(center - from) * (grow - 1.0), grow]


## 從錶中心往 along 的方向，走多遠會碰到錶面的邊，或碰到圓心在 middle、半徑 limit 的開口。
static func reach(along: Vector2, middle: Vector2, limit: float, radius: float) -> float:
	var forward := along.dot(middle)
	var inside := limit * limit - middle.length_squared() + forward * forward
	return clampf(forward + sqrt(maxf(0.0, inside)), 0.0, radius)


## 指針是中間凸起的長條，一半迎著光、一半背光，下面有影子和圓柱形的軸心。
func _add_needle(needle: Dictionary) -> void:
	var center: Vector2 = needle["center"]
	var hub: float = needle["hub"]
	var forward := Vector2.from_angle(needle["angle"])
	var side := forward.orthogonal()
	var tail := center - forward * hub * 1.9
	var tip: Vector2 = center + forward * needle["length"]
	var wide := hub * 0.36
	var outline := [tail + side * wide, tip + side * 0.9, tip - side * 0.9, tail - side * wide]
	var shade: Array[Vector2] = []
	for point: Vector2 in outline:
		shade.append(_project(point + SHADOW_SHIFT * 0.6, DashModel.FACE_Z))
	_add_soft(shade, [SHADOW, SHADOW, SHADOW, SHADOW])
	_add_disc(center + SHADOW_SHIFT * 0.7, hub + 2.5, DashModel.FACE_Z, SHADOW, SHADOW)
	for half: float in [1.0, -1.0]:
		var is_lit := (side * half).dot(LIGHT) > 0.0
		var color := NEEDLE_LIGHT if is_lit else NEEDLE_DARK
		var facet: Array[Vector2] = [
			_project(tail, NEEDLE_Z + RIDGE_Z), _project(tip, NEEDLE_Z), _project(tip + side * 0.9 * half, NEEDLE_Z), _project(tail + side * wide * half, NEEDLE_Z),
		]
		_add_soft(facet, [color, color, NEEDLE.lerp(color, 0.6), NEEDLE.lerp(color, 0.6)])
	# 軸心由下往上疊，斜著看才有厚度。
	for step in 4:
		_add_disc(center, hub + 1.0 - step * 0.25, lerpf(NEEDLE_Z - 3.0, HUB_Z, step / 4.0), HUB_SIDE, HUB_SIDE)
	_add_disc(center, hub, HUB_Z, HUB_LIGHT, HUB_DARK)
	_add_disc(center, hub * 0.72, HUB_Z, HUB_DARK.lerp(HUB_LIGHT, 0.35), HUB_DARK.lerp(HUB_LIGHT, 0.12))


## 左上角亮、右下角暗的圓。
func _add_disc(center: Vector2, radius: float, height: float, light: Color, dark: Color) -> void:
	var sides := 20
	var ring: Array[Vector2] = []
	var colors: Array[Color] = []
	for i in sides:
		var along := Vector2.from_angle(TAU * i / sides)
		ring.append(_project(center + along * radius, height))
		colors.append(dark.lerp(light, along.dot(LIGHT) * 0.5 + 0.5))
	_add_soft(ring, colors)


## 凸多邊形，外面多一圈淡出。
func _add_soft(shape: Array[Vector2], colors: Array[Color]) -> void:
	var count := shape.size()
	var first := _points.size()
	var middle := Vector2.ZERO
	for point in shape:
		middle += point / count
	for i in count:
		var before := (shape[i] - shape[i - 1]).normalized()
		var after := (shape[(i + 1) % count] - shape[i]).normalized()
		var out := (before.orthogonal() + after.orthogonal()).normalized()
		if out.dot(shape[i] - middle) < 0.0:
			out = -out
		for part in 2:
			_points.append(shape[i] + out * SOFT_PX * (part - 0.5))
			_uvs.append(Vector2.ZERO)
			_colors.append(colors[i] if part == 0 else Color(colors[i], 0.0))
	for i in range(1, count - 1):
		_indices.append_array([first, first + i * 2, first + i * 2 + 2])
	for i in count:
		var a := first + i * 2
		var b := first + (i + 1) % count * 2
		_indices.append_array([a, a + 1, b + 1, a, b + 1, b])
