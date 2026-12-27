class_name CabSwitches
extends Node3D
## 前窗上方的立體開關。點一下就會撥動，並發出 pressed；開關的位置和燈號永遠照列車現在的狀態顯示。
## 名稱和框線畫在 cab_switches.jpg 上，位置要和 tools/make_interior.py 一致。

signal pressed(id: Id)

enum Id { HEADLIGHT, ROOM_LIGHT, FAN, DEFOG, WIPER, PANTOGRAPH, AUTO, ANNOUNCE, STOP, BREAKERS }

const SIZE := Vector3(1.6, 0.2, 0.05)
const PIVOT_Y := -0.0156
const LAMP_PLACE := Vector2(-0.0469, -0.0125)
## 面板貼圖的大小，下面的位置都是貼圖上的像素。
const PICTURE := Vector2(2048, 256)
const SWITCH_W := 168.0
const STOP_X := 1948.0
## 斷路器：數字是安培數，點任何一個都是六個一起。25 那一個是紅色把手。
const BREAKER_X := 1376.0
const BREAKER_STEP := 64.0
const BREAKERS := 6
const RED_BREAKER := 3
const BREAKER_Y := 109.0
## 一個接一個扳動的間隔。
const BREAKER_LAG_S := 0.07
## 提示下一步要按哪裡的框，每秒閃幾次。
const FRAME := Color("ffd23f")
const BLINKS_PER_S := 1.6
## 電源、充電、故障三顆燈，由上往下。
const STATUS_FROM := Vector2(1763, 58)
const STATUS_STEP := 70.0
const LEVER_M := 0.062
## 撥上去和撥下來的角度。
const TILT := deg_to_rad(38.0)
const FLIP_SPEED := 16.0
## 廣播撥上去會自己彈回來，緊急停車按下去也會。
const SPRING_S := 0.35
const STOP_DEPTH := 0.014
## 手指點在開關中心這個範圍內都算，以相鄰開關的距離為準。
const TAP_REACH := 0.62
const GREEN := Color("46e08a")
const LAMP_OFF := Color("20332a")
const RED := Color("c8261f")
const TAP_SLOP := 14.0

## 只有在駕駛室視角才能操作。
var is_active := true

var _levers: Array[Node3D] = []
var _lamps: Array[MeshInstance3D] = []
var _is_on := {}
var _breakers: Array[Node3D] = []
var _is_battery_on := true
var _breaker_s := 10.0
var _frames: Array[MeshInstance3D] = []
var _wanted := -1
var _blink_s := 0.0
var _status_lamps: Array[MeshInstance3D] = []
var _status: Array[bool] = [false, false, false]
## 按下後還要多久才彈回來。
var _held_s := {}
var _touch_index := -1
var _touch_id := -1
var _touch_from := Vector2.ZERO


func build(self_light: float) -> void:
	var fixed := MeshBatch.new()
	var body := RoundMesh.new()
	var many := 0 if Quality.is_simple() else 1
	var housing: Array[Vector2] = [Vector2(0.012, -SIZE.z / 2.0), Vector2(0.012, SIZE.z / 2.0 - 0.004), Vector2(0.009, SIZE.z / 2.0 + 0.003), Vector2(0.004, SIZE.z / 2.0 + 0.004), Vector2(0.0, SIZE.z / 2.0)]
	body.stack(Transform3D.IDENTITY, RoundMesh.rectangle(Vector2(SIZE.x, SIZE.y), 0.004, 3), housing, [DashModel.BODY, DashModel.TRIM, DashModel.TRIM, DashModel.RUBBER])
	var half := SIZE / 2.0
	var corners := [Vector3(-half.x, -half.y, half.z + 0.001), Vector3(half.x, -half.y, half.z + 0.001), Vector3(half.x, half.y, half.z + 0.001), Vector3(-half.x, half.y, half.z + 0.001)]
	fixed.panel(Transform3D.IDENTITY, corners, Surfaces.inside_picture("cab_switches.jpg", 0.0, 0.6, 0.0, self_light), Color.WHITE, Rect2(0, 0, 1, 1))
	var outward := Basis(Vector3.RIGHT, PI / 2.0)
	for id: int in Id.values():
		if id == Id.BREAKERS:
			continue
		var place := Transform3D(Basis.IDENTITY, center_of(id))
		if id == Id.STOP:
			var ring: Array[Vector2] = [Vector2(0.054, 0.0), Vector2(0.053, 0.012), Vector2(0.050, 0.016), Vector2(0.038, 0.016), Vector2(0.035, 0.012), Vector2(0.033, 0.002)]
			body.stack(place, RoundMesh.circle(20 + 20 * many), ring, [DashModel.STEEL, DashModel.CHROME, DashModel.RUBBER])
			_levers.append(_add_stop_button(place.origin))
			_lamps.append(null)
			continue
		# 墊圈、六角螺帽和撥桿的球形底座。
		body.stack(place, RoundMesh.circle(16 + 12 * many), [Vector2(0.029, 0.0), Vector2(0.028, 0.004), Vector2(0.025, 0.005)] as Array[Vector2], [DashModel.STEEL])
		body.stack(place, RoundMesh.circle(6), [Vector2(0.0245, 0.005), Vector2(0.0245, 0.012), Vector2(0.0225, 0.0145)] as Array[Vector2], [DashModel.CHROME])
		body.stack(place, RoundMesh.circle(14 + 10 * many), [Vector2(0.0165, 0.014), Vector2(0.0160, 0.021), Vector2(0.0135, 0.023), Vector2(0.0115, 0.019)] as Array[Vector2], [DashModel.CHROME, DashModel.CHROME, DashModel.RUBBER])
		_levers.append(_add_lever(place.origin))
		_lamps.append(_add_lamp(place.origin + Vector3(LAMP_PLACE.x, LAMP_PLACE.y - PIVOT_Y, 0.002), outward))
		body.stack(place.translated(Vector3(LAMP_PLACE.x, LAMP_PLACE.y - PIVOT_Y, 0.0)), RoundMesh.circle(16), [Vector2(0.0135, 0.0), Vector2(0.0130, 0.005), Vector2(0.0105, 0.005), Vector2(0.0100, 0.002)] as Array[Vector2], [DashModel.CHROME, DashModel.CHROME, DashModel.RUBBER], false)
		_is_on[id] = false
	for i in BREAKERS:
		var spot := _breaker_at(i)
		var well: Array[Vector2] = [Vector2(0.004, 0.0), Vector2(0.003, 0.009), Vector2(0.001, 0.010), Vector2(-0.003, 0.010), Vector2(-0.004, 0.003)]
		body.stack(Transform3D(Basis.IDENTITY, spot), RoundMesh.rectangle(Vector2(0.030, 0.078), 0.004, 2), well, [DashModel.BODY, DashModel.TRIM, DashModel.BODY, DashModel.FACE_EDGE])
		var handle := RoundMesh.new()
		var paddle: Array[Vector2] = [Vector2(0.0, 0.002), Vector2(-0.001, 0.021), Vector2(-0.003, 0.0245)]
		handle.stack(Transform3D.IDENTITY, RoundMesh.rectangle(Vector2(0.019, 0.034), 0.003, 2), paddle, [Color("d8382c", 0.0) if i == RED_BREAKER else Color("d9dde0", 0.0)])
		_breakers.append(_place(handle, spot))
	for i in _status.size():
		_status_lamps.append(_add_lamp(_at(STATUS_FROM + Vector2(0, i * STATUS_STEP)) + Vector3(0, 0, 0.002), outward))
	fixed.commit(self, 0.0)
	_place(body, Vector3.ZERO)
	_frames = [_add_frame(Vector2(SWITCH_W - 14.0, 232.0)), _add_frame(Vector2(BREAKERS * BREAKER_STEP - 14.0, 232.0))]


## 第 id 個開關在面板上的位置。
static func center_of(id: int) -> Vector3:
	if id == Id.BREAKERS:
		return (_breaker_at(0) + _breaker_at(BREAKERS - 1)) / 2.0
	var x := STOP_X if id == Id.STOP else (id + 0.5) * SWITCH_W
	return Vector3((x / PICTURE.x - 0.5) * SIZE.x, PIVOT_Y, SIZE.z / 2.0 + 0.001)


static func _breaker_at(index: int) -> Vector3:
	return _at(Vector2(BREAKER_X + index * BREAKER_STEP, BREAKER_Y))


## 貼圖上的位置換成面板表面的位置。
static func _at(pixel: Vector2) -> Vector3:
	return Vector3((pixel.x / PICTURE.x - 0.5) * SIZE.x, (0.5 - pixel.y / PICTURE.y) * SIZE.y, SIZE.z / 2.0 + 0.001)


## 電源：斷路器打開了。充電：集電弓送來的電壓夠。故障：架線沒有電，或 ATS 緊急煞車還沒復位。
func show_status(is_powered: bool, is_charging: bool, is_faulty: bool) -> void:
	var now: Array[bool] = [is_powered, is_charging, is_faulty]
	for i in now.size():
		if now[i] != _status[i]:
			_status[i] = now[i]
			_status_lamps[i].material_override = Surfaces.inside_glow(LAMP_OFF if not now[i] else RED if i == 2 else GREEN)


## states 是每個開關現在開著還是關著，沒列出的不變。沒有電時開關照樣能撥，但燈不亮。
func show_states(states: Dictionary, delta: float, is_battery_on := true) -> void:
	var is_changed := is_battery_on != _is_battery_on
	if is_changed:
		_is_battery_on = is_battery_on
		_breaker_s = 0.0
	for id: int in states:
		if is_changed or _is_on.get(id) != states[id]:
			_is_on[id] = states[id]
			_lamps[id].material_override = Surfaces.inside_glow(GREEN if states[id] and is_battery_on else LAMP_OFF)
	_move_breakers(delta)
	_blink(delta)
	var follow := minf(1.0, delta * FLIP_SPEED)
	for id in _levers.size():
		_held_s[id] = maxf(0.0, _held_s.get(id, 0.0) - delta)
		var is_held: bool = _held_s[id] > 0.0
		if id == Id.STOP:
			_levers[id].position.z = lerpf(_levers[id].position.z, center_of(id).z - (STOP_DEPTH if is_held else 0.0), follow)
			continue
		var is_up: bool = is_held if id == Id.ANNOUNCE else _is_on[id]
		_levers[id].rotation.x = lerpf(_levers[id].rotation.x, -TILT if is_up else TILT, follow)


## 讓下一步要按的開關閃黃框，-1 是都不閃。
func point_at(id: int) -> void:
	if id != _wanted:
		_wanted = id
		_blink_s = 0.0


func _blink(delta: float) -> void:
	_blink_s += delta
	var is_bright := fmod(_blink_s * BLINKS_PER_S, 1.0) < 0.6
	_frames[0].visible = is_bright and _wanted >= 0 and _wanted < Id.STOP
	_frames[1].visible = is_bright and _wanted == Id.BREAKERS
	if _frames[0].visible:
		_frames[0].position.x = center_of(_wanted).x


## 打開時把手在上面，關掉時在下面，由左到右一個接一個。
func _move_breakers(delta: float) -> void:
	_breaker_s += delta
	var side := 1.0 if _is_battery_on else -1.0
	for i in _breakers.size():
		if _breaker_s >= i * BREAKER_LAG_S:
			var follow := minf(1.0, delta * FLIP_SPEED)
			_breakers[i].position.y = lerpf(_breakers[i].position.y, _breaker_at(i).y + 0.014 * side, follow)
			_breakers[i].rotation.x = lerpf(_breakers[i].rotation.x, -0.35 * side, follow)


## 點到哪一個開關，沒點到時是 -1。spots 是每個開關在畫面上的位置。
static func hit(spot: Vector2, spots: Array[Vector2]) -> int:
	var reach := spots[0].distance_to(spots[1]) * TAP_REACH
	var nearest := -1
	for id in spots.size():
		if spot.distance_to(spots[id]) < reach:
			reach = spot.distance_to(spots[id])
			nearest = id
	return nearest


func press(id: int) -> void:
	_held_s[id] = SPRING_S
	pressed.emit(id)


## 按下和放開在同一個開關上才算，拖動畫面轉頭時不會誤觸。
func _unhandled_input(event: InputEvent) -> void:
	if not is_active or event is not InputEventScreenTouch:
		return
	if event.pressed:
		_touch_index = event.index
		_touch_from = event.position
		# 六個斷路器排在最後面，點哪一個都一樣。
		_touch_id = mini(hit(event.position, _spots_on_screen()), Id.BREAKERS)
	elif event.index == _touch_index:
		_touch_index = -1
		if _touch_id != -1 and event.position.distance_to(_touch_from) < TAP_SLOP:
			press(_touch_id)
		_touch_id = -1


func _spots_on_screen() -> Array[Vector2]:
	var camera := get_viewport().get_camera_3d()
	var spots: Array[Vector2] = []
	for id in Id.BREAKERS:
		spots.append(camera.unproject_position(global_transform * center_of(id)))
	for i in BREAKERS:
		spots.append(camera.unproject_position(global_transform * _breaker_at(i)))
	return spots


## 金屬撥桿，像球棒一樣前端比較粗。往外指，原點在轉軸。
func _add_lever(spot: Vector3) -> Node3D:
	var bat := RoundMesh.new()
	var shape: Array[Vector2] = [
		Vector2(0.0055, 0.0), Vector2(0.0060, LEVER_M * 0.4), Vector2(0.0090, LEVER_M * 0.75), Vector2(0.0112, LEVER_M * 0.95),
		Vector2(0.0108, LEVER_M * 1.05), Vector2(0.0080, LEVER_M * 1.12), Vector2(0.0035, LEVER_M * 1.16),
	]
	bat.stack(Transform3D.IDENTITY, RoundMesh.circle(10 if Quality.is_simple() else 20), shape, [DashModel.CHROME])
	return _place(bat, spot)


## 蘑菇頭按鈕，邊緣往內收。
func _add_stop_button(spot: Vector3) -> Node3D:
	var button := RoundMesh.new()
	var red := Color("e2342a", 0.0)
	var shape: Array[Vector2] = [
		Vector2(0.026, 0.004), Vector2(0.026, 0.026), Vector2(0.038, 0.028), Vector2(0.0425, 0.031), Vector2(0.0430, 0.036),
		Vector2(0.0400, 0.042), Vector2(0.0330, 0.047), Vector2(0.0220, 0.0505), Vector2(0.0090, 0.052),
	]
	button.stack(Transform3D.IDENTITY, RoundMesh.circle(20 if Quality.is_simple() else 40), shape, [DashModel.STEEL, DashModel.RUBBER, red])
	return _place(button, spot)


func _place(mesh: RoundMesh, spot: Vector3) -> MeshInstance3D:
	var node := mesh.to_node(Surfaces.desk())
	node.position = spot
	add_child(node)
	return node


func _add_lamp(spot: Vector3, outward: Basis) -> MeshInstance3D:
	var batch := MeshBatch.new()
	batch.tube(Transform3D(outward, Vector3.ZERO), 0.010, 0.008, Surfaces.inside_glow(LAMP_OFF), Color.WHITE, 14)
	return _add_node(batch, spot)


## 空心的黃框，size_px 是貼圖上的大小。
func _add_frame(size_px: Vector2) -> MeshInstance3D:
	var batch := MeshBatch.new()
	var glow := Surfaces.inside_glow(FRAME)
	var half := size_px / PICTURE * Vector2(SIZE.x, SIZE.y) / 2.0
	for side: float in [-1.0, 1.0]:
		batch.box(Transform3D(Basis.IDENTITY, Vector3(side * half.x, 0, 0)), Vector3(0.006, half.y * 2.0 + 0.006, 0.006), glow)
		batch.box(Transform3D(Basis.IDENTITY, Vector3(0, side * half.y, 0)), Vector3(half.x * 2.0, 0.006, 0.006), glow)
	var node := _add_node(batch, Vector3(center_of(Id.BREAKERS).x, 0, SIZE.z / 2.0 + 0.002))
	node.hide()
	return node


func _add_node(batch: MeshBatch, spot: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = batch.to_mesh()
	node.position = spot
	add_child(node)
	return node
