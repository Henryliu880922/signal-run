class_name CameraRig
extends Node
## 四種視角：駕駛室只能小幅度轉頭，車廂內可以轉一整圈、前後走動，
## 車外和月台可以繞著列車自由轉動、拉近拉遠。

signal view_changed(view: View)

enum View { CAB, SALOON, OUTSIDE, PLATFORM }

const NAMES := { View.CAB: "駕駛室", View.SALOON: "車廂內", View.OUTSIDE: "車外", View.PLATFORM: "月台側" }
const EYE := Vector3(-0.35, 2.72, 0.45)
const CAB_YAW := deg_to_rad(28.0)
const CAB_PITCH := deg_to_rad(14.0)
## 站在第一節車廂走道上的眼睛高度，和離車廂中心最遠能走到的地方。
const SALOON_EYE_Y := 2.72
const SALOON_START_Z := 4.6
const SALOON_WALK_M := 8.6
const SALOON_PITCH := deg_to_rad(60.0)
## 自由視角的初始方向和距離：[左右角度, 上下角度, 距離, 看著車頭後方幾公尺]。
const START := {
	View.OUTSIDE: [deg_to_rad(20.0), deg_to_rad(-16.0), 34.0, 62.0],
	View.PLATFORM: [deg_to_rad(-142.0), deg_to_rad(-7.0), 17.0, 14.0],
}
const MIN_PITCH := deg_to_rad(-80.0)
const MAX_PITCH := deg_to_rad(12.0)
const MIN_DISTANCE := 8.0
const MAX_DISTANCE := 90.0
const TARGET_HEIGHT := 2.4
## 不讓鏡頭鑽進地面。
const MIN_HEIGHT := 0.8
## 不讓鏡頭離軌道太遠，免得鑽進房子裡。
const MAX_SIDE := 12.5
## 在隧道裡最多能離本線多遠、多高。
const TUNNEL_SIDE := Vector2(-2.4, 5.9)
const TUNNEL_TOP := 5.0
## 遊戲畫面設計時的高度。平板和摺疊機的畫面比較方，會比這個高。
const SCREEN_HEIGHT := 720.0
## 手指滑過整個畫面高度時轉動的角度。
const TURN_PER_SCREEN := deg_to_rad(150.0)
const WHEEL_STEP := 1.12

var view := View.CAB
## 列車多長，短的列車鏡頭看著比較前面的地方。
var train_m := 80.0
## 眼睛在路線上的位置，用來判斷是不是在隧道裡。
var eye_m := 0.0

var _yaw := 0.0
var _pitch := 0.0
var _distance := 0.0
## 按在畫面上的手指：編號對應位置。
var _touches := {}
## 在車廂內站的位置，負的靠近車頭。
var _walk_z := SALOON_START_Z


func next_view() -> void:
	view = ((view + 1) % View.size()) as View
	reset()
	view_changed.emit(view)


func reset() -> void:
	_touches.clear()
	_yaw = 0.0
	_pitch = 0.0
	_walk_z = SALOON_START_Z
	if START.has(view):
		_yaw = START[view][0]
		_pitch = START[view][1]
		_distance = START[view][2]


## 畫面比較方或直著拿時，上下看到得更多，左右和橫向手機一樣寬。
static func fov_for(base: float, screen_height: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(base) / 2.0) * maxf(1.0, screen_height / SCREEN_HEIGHT)))


## front_m 是車頭在路線上的位置。
func transform_at(front_m: float, geometry: TrackGeometry, route: Route) -> Transform3D:
	eye_m = front_m
	var turn := Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch)
	if view == View.CAB:
		return geometry.at(front_m).translated_local(EYE) * Transform3D(turn, Vector3.ZERO)
	if view == View.SALOON:
		return saloon_at(front_m, geometry) * Transform3D(turn, Vector3(0, SALOON_EYE_Y, _walk_z))
	var target_m: float = front_m - minf(START[view][3], train_m * 0.75)
	var frame := geometry.at(target_m)
	var offset := Vector3(0, TARGET_HEIGHT, 0) + turn * Vector3(0, 0, _distance)
	offset.y = maxf(offset.y, MIN_HEIGHT)
	offset.x = clampf(offset.x, -MAX_SIDE, MAX_SIDE)
	eye_m = target_m - offset.z
	offset = _stay_in_tunnel(offset, route.tunnel_depth(eye_m))
	offset = _stay_in_yard(offset, target_m, geometry.line_m)
	return frame * Transform3D(turn, offset)


## 在機廠時不讓鏡頭穿過車庫的牆和屋頂。
static func _stay_in_yard(offset: Vector3, target_m: float, line_m: float) -> Vector3:
	var wall := Yard.WALL_M - 2.0
	offset.z = clampf(offset.z, target_m - line_m - wall, target_m + wall)
	if Yard.is_under_roof(target_m - offset.z, line_m):
		offset.x = clampf(offset.x, YardModel.LEFT_WALL + 1.0, YardModel.RIGHT_WALL - 1.0)
		offset.y = minf(offset.y, YardModel.EAVE_Y - 0.9)
	return offset


## 第一節車廂的中心。
static func saloon_at(front_m: float, geometry: TrackGeometry) -> Transform3D:
	return geometry.at(front_m - FrontTrainModel.CAR_LENGTH_M / 2.0)


## 靠近隧道時，鏡頭慢慢收到兩條軌道的範圍裡，才不會鑽進山裡。
static func _stay_in_tunnel(offset: Vector3, depth: float) -> Vector3:
	var near := smoothstep(-140.0, -15.0, depth)
	if near <= 0.0:
		return offset
	offset.x = clampf(offset.x, lerpf(-MAX_SIDE, TUNNEL_SIDE.x, near), lerpf(MAX_SIDE, TUNNEL_SIDE.y, near))
	offset.y = minf(offset.y, lerpf(MAX_DISTANCE, TUNNEL_TOP, near))
	return offset


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			if event.double_tap:
				reset()
		else:
			_touches.erase(event.index)
	elif event is InputEventScreenDrag and _touches.has(event.index):
		if _touches.size() == 1:
			_turn(event.relative)
		elif _touches.size() == 2:
			_pinch(event)
		_touches[event.index] = event.position
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom(1.0 / WHEEL_STEP)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(WHEEL_STEP)


func _turn(relative: Vector2) -> void:
	var amount := relative / get_viewport().get_visible_rect().size.y * TURN_PER_SCREEN
	if view == View.CAB:
		# 像轉頭一樣：往左拖就看到右邊。
		_yaw = clampf(_yaw + amount.x * 0.5, -CAB_YAW, CAB_YAW)
		_pitch = clampf(_pitch + amount.y * 0.5, -CAB_PITCH, CAB_PITCH)
	elif view == View.SALOON:
		_yaw = wrapf(_yaw + amount.x, -PI, PI)
		_pitch = clampf(_pitch + amount.y * 0.6, -SALOON_PITCH, SALOON_PITCH)
	else:
		_yaw = wrapf(_yaw - amount.x, -PI, PI)
		_pitch = clampf(_pitch - amount.y, MIN_PITCH, MAX_PITCH)


func _pinch(event: InputEventScreenDrag) -> void:
	for index: int in _touches:
		if index != event.index:
			var before: float = _touches[index].distance_to(_touches[event.index])
			var after: float = _touches[index].distance_to(event.position)
			if before > 1.0 and after > 1.0:
				_zoom(before / after)


func _zoom(factor: float) -> void:
	if view == View.SALOON:
		# 拉近就往看的方向走。
		_walk_z = clampf(_walk_z + log(factor) * 5.0 * signf(cos(_yaw)), -SALOON_WALK_M, SALOON_WALK_M)
	elif view != View.CAB:
		_distance = clampf(_distance * factor, MIN_DISTANCE, MAX_DISTANCE)
