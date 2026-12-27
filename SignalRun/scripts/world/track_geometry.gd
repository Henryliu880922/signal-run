class_name TrackGeometry
extends RefCounted
## 把「路線上的第幾公尺」換算成 3D 位置和方向。

const STEP_M := 5.0
const START_M := -700.0
const EXTRA_M := 900.0
## 彎道半徑，路線檔可以用 radius_m 改。限速區間就是彎道所在位置。
const CURVE_RADIUS_M := 450.0
const EASE_M := 80.0

var end_m: float
## 兩端車站之間的長度，再過去就是機廠。
var line_m: float
var _points := PackedVector3Array()
var _yaws := PackedFloat32Array()
var _pitches := PackedFloat32Array()


func _init(route: Route) -> void:
	end_m = route.length_m + EXTRA_M
	line_m = route.length_m
	var point := Vector3.ZERO
	var yaw := 0.0
	var count := int((end_m - START_M) / STEP_M) + 1
	for i in count:
		var distance := START_M + i * STEP_M
		var pitch := atan(route.gradient_at(distance) / 1000.0)
		_points.append(point)
		_yaws.append(yaw)
		_pitches.append(pitch)
		yaw -= _curvature(route, distance) * STEP_M
		point += Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch)) * STEP_M


## 回傳該處軌道中心的座標系：-Z 是行駛方向，+X 是右側。
func at(distance_m: float) -> Transform3D:
	var raw := clampf((distance_m - START_M) / STEP_M, 0.0, _points.size() - 1.001)
	var i := int(raw)
	var t := raw - i
	var yaw := lerpf(_yaws[i], _yaws[i + 1], t)
	var pitch := lerpf(_pitches[i], _pitches[i + 1], t)
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	return Transform3D(basis, _points[i].lerp(_points[i + 1], t))


func _curvature(route: Route, distance: float) -> float:
	for section: Dictionary in route.speed_limits:
		if distance >= section["from_m"] and distance < section["to_m"]:
			var edge := minf(distance - section["from_m"], section["to_m"] - distance)
			return section.get("turn", 1) * minf(1.0, edge / EASE_M) / section.get("radius_m", CURVE_RADIUS_M)
	return 0.0
