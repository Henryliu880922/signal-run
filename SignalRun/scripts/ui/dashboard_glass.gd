class_name DashboardGlass
extends CanvasLayer
## 儀表的數字和指針照螢幕原本的解析度直接畫在畫面上，位置對準駕駛台上的儀表板。3D 畫面畫得粗的時候，儀表一樣清楚。

## 在畫質增強上面、介面下面。
const LAYER := 0
## 儀表板切成幾格，轉頭時才會跟著遠近變形。
const COLUMNS := 12
const ROWS := 3

var _texture: Texture2D
var _panel: Node3D
var _area := Vector2.ONE
var _item: RID
var _uvs := PackedVector2Array()
var _indices := PackedInt32Array()
var _colors := PackedColorArray([Color.WHITE])


## area 是儀表板在 3D 世界裡的大小，單位公尺。
func setup(texture: Texture2D, panel: Node3D, area: Vector2) -> void:
	layer = LAYER
	_texture = texture
	_panel = panel
	_area = area
	var sheet := Node2D.new()
	add_child(sheet)
	_item = sheet.get_canvas_item()
	for row in ROWS + 1:
		for column in COLUMNS + 1:
			_uvs.append(Vector2(float(column) / COLUMNS, float(row) / ROWS))
	for row in ROWS:
		for column in COLUMNS:
			var corner := row * (COLUMNS + 1) + column
			var below := corner + COLUMNS + 1
			_indices.append_array([corner, corner + 1, below, corner + 1, below + 1, below])


## 每個畫面都要重算，列車會晃、駕駛會轉頭。
func update_from(camera: Camera3D) -> void:
	var points := PackedVector2Array()
	for uv in _uvs:
		points.append(camera.unproject_position(_panel.global_transform * Vector3((uv.x - 0.5) * _area.x, (0.5 - uv.y) * _area.y, 0.0015)))
	RenderingServer.canvas_item_clear(_item)
	RenderingServer.canvas_item_add_triangle_array(_item, _indices, points, _colors, _uvs, PackedInt32Array(), PackedFloat32Array(), _texture.get_rid())
