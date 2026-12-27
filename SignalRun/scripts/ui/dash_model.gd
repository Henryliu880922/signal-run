class_name DashModel
extends Node3D
## 立體的儀表板：圓筒形的錶、凸起來的螢幕和按鈕、上方的遮光罩。會動的指針和數字由 DashboardGlass 畫。
## 位置用 Dashboard 的座標（左上角是原點、y 往下），高度往駕駛的方向是正的，單位都一樣。

const BODY := Color("59626c", 0.0)
const TRIM := Color("7c8791", 0.0)
const RUBBER := Color("363b41", 0.0)
const CHROME := Color("d3d8dc", 1.0)
const STEEL := Color("9aa2a9", 0.9)
const FACE_EDGE := Color("050607", 0.0)
const FACE := Color("14161a", 0.0)
const PLATE_COLOR := Color(1.0, 1.0, 1.0, 0.0)

## 底板比儀表的範圍大一圈。
const MARGIN := 12.0
## 錶面、螢幕、段位燈條和按鈕離底板多高。
const FACE_Z := 1.0
const SCREEN_Z := 9.0
const STRIP_Z := 5.0
const LAMP_Z := 8.0
const DOOR_Z := 12.0
const DOOR_PRESSED_Z := 5.0
const SPEED_RIM_Z := 15.0
const GAUGE_RIM_Z := 10.0
const PRESS_S := 0.22

var _pixel := 1.0
var _is_simple := false
var _door: Node3D
var _press_s := 0.0
var _door_drop := 0.0


## pixel 是儀表的一點等於幾公尺。流暢畫質用比較少的面，也不做螺絲。
func build(pixel: float, is_simple: bool) -> void:
	_pixel = pixel
	_is_simple = is_simple
	var plate := RoundMesh.new()
	plate.sheet(_at(Dashboard.PANEL_SIZE / 2.0, 0.0), Dashboard.PANEL_SIZE + Vector2.ONE * MARGIN * 2.0, PLATE_COLOR)
	add_child(plate.to_node(Surfaces.desk(true)))
	var body := RoundMesh.new()
	_add_housing(body)
	_add_dial(body, Dashboard.SPEED_CENTER, Dashboard.SPEED_RADIUS, 7.0, SPEED_RIM_Z)
	for center in Dashboard.GAUGE_CENTERS:
		_add_dial(body, center, Dashboard.GAUGE_RADIUS, 4.6, GAUGE_RIM_Z)
	_add_frame(body, Dashboard.SCREEN, SCREEN_Z, 7.0)
	for area: Rect2 in [Dashboard.NOTCH_AREA, Dashboard.DIRECTION_AREA]:
		_add_frame(body, area, STRIP_Z, 3.0)
	for area in Dashboard.lamp_areas():
		_add_cap(body, area, LAMP_Z)
	if not is_simple:
		for corner: Vector2 in [Vector2(3, 3), Vector2(1037, 3), Vector2(3, 197), Vector2(1037, 197), Vector2(202, 6), Vector2(202, 194)]:
			_add_screw(body, corner)
	add_child(body.to_node(Surfaces.desk()))
	var door := RoundMesh.new()
	_add_cap(door, Dashboard.DOOR_BUTTON, DOOR_Z)
	_door = door.to_node(Surfaces.desk())
	add_child(_door)


## 按下車門按鈕時會真的往下陷。
func press_door() -> void:
	_press_s = PRESS_S


func update_from(delta: float) -> void:
	_press_s = maxf(0.0, _press_s - delta)
	_door_drop = lerpf(_door_drop, DOOR_Z - DOOR_PRESSED_Z if _press_s > 0.0 else 0.0, minf(1.0, delta * 28.0))
	_door.position.z = -_door_drop * _pixel


func pixel() -> float:
	return _pixel


func door_z() -> float:
	return DOOR_Z - _door_drop


## 儀表上的位置和高度，換成這個模型裡的座標。
func spot(point: Vector2, height: float) -> Vector3:
	var middle := point - Dashboard.PANEL_SIZE / 2.0
	return Vector3(middle.x, -middle.y, height) * _pixel


func _at(point: Vector2, height: float) -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3.ONE * _pixel), spot(point, height))


func _sides(many: int) -> int:
	return floori(many / 2.0) if _is_simple else many


## 外殼的圓邊和上方的遮光罩。
func _add_housing(body: RoundMesh) -> void:
	var size := Dashboard.PANEL_SIZE + Vector2.ONE * MARGIN * 2.0
	var middle := Dashboard.PANEL_SIZE / 2.0
	# 圍著底板的一圈圓邊，中間是空的。
	var rim: Array[Vector2] = [Vector2(16, -60), Vector2(16, 2), Vector2(14, 7), Vector2(9, 10), Vector2(4, 9), Vector2(0, 5), Vector2(-1, 0)]
	body.stack(_at(middle, 0.0), RoundMesh.rectangle(size, 10.0, _sides(6)), rim, [BODY, BODY, TRIM, TRIM, BODY, RUBBER], false)
	# 遮光罩：往駕駛的方向伸出來，前緣是圓的橡膠邊。
	var hood := Vector2(size.x + 30.0, 14.0)
	var shape: Array[Vector2] = [Vector2(2, -60), Vector2(2, 18), Vector2(1, 22), Vector2(-2, 24)]
	body.stack(_at(Vector2(middle.x, -MARGIN - 11.0), 0.0), RoundMesh.rectangle(hood, 6.0, _sides(6)), shape, [BODY, RUBBER, RUBBER])


## 圓筒形的錶：外圈是斜邊的鍍鉻環，裡面一圈黑色內壁，底下是錶面。
func _add_dial(body: RoundMesh, center: Vector2, radius: float, rim: float, top: float) -> void:
	var place := _at(center, 0.0)
	var outline := RoundMesh.circle(_sides(72 if radius > 60.0 else 52))
	var outside := radius + rim
	var ring: Array[Vector2] = [
		Vector2(outside, 0), Vector2(outside, top - 5.0), Vector2(outside - rim * 0.22, top - 1.4), Vector2(outside - rim * 0.5, top),
		Vector2(outside - rim * 0.8, top - 1.0), Vector2(outside - rim * 1.05, top - 4.0), Vector2(outside - rim * 1.15, top - 5.0), Vector2(outside - rim * 1.25, FACE_Z),
	]
	body.stack(place, outline, ring, [STEEL, CHROME, CHROME, CHROME, CHROME, RUBBER, RUBBER], false)
	var face: Array[Vector2] = [Vector2(outside - rim * 1.25, FACE_Z), Vector2(radius * 0.8, FACE_Z)]
	body.stack(place, outline, face, [FACE_EDGE], false)
	body.stack(place, outline, [Vector2(radius * 0.8, FACE_Z), Vector2(radius * 0.4, FACE_Z)] as Array[Vector2], [FACE])


## 螢幕和燈條：外框凸起、有圓角和斜邊，中間是黑色的面。
func _add_frame(body: RoundMesh, area: Rect2, top: float, border: float) -> void:
	var outline := RoundMesh.rectangle(area.size, 5.0, _sides(6))
	var side: Array[Vector2] = [Vector2(border + 1.5, 0), Vector2(border, top - 2.0), Vector2(border - 1.5, top), Vector2(1.5, top + 0.6), Vector2(0, top - 0.6)]
	body.stack(_at(area.get_center(), 0.0), outline, side, [BODY, TRIM, TRIM, RUBBER, RUBBER])


## 按鈕的本體，上面的字和燈色另外畫。
func _add_cap(body: RoundMesh, area: Rect2, top: float) -> void:
	var outline := RoundMesh.rectangle(area.size, 5.0, _sides(6))
	var side: Array[Vector2] = [Vector2(1.6, 0), Vector2(1.2, top - 3.0), Vector2(0.2, top - 0.8), Vector2(-1.5, top)]
	body.stack(_at(area.get_center(), 0.0), outline, side, [BODY, TRIM, BODY])


func _add_screw(body: RoundMesh, center: Vector2) -> void:
	var head: Array[Vector2] = [Vector2(5.4, 0), Vector2(5.0, 2.2), Vector2(3.4, 3.4), Vector2(2.6, 3.4), Vector2(2.2, 1.4)]
	body.stack(_at(center, 0.0), RoundMesh.circle(14), head, [STEEL, STEEL, STEEL, RUBBER, RUBBER])
