class_name Windshield
extends Node3D
## 駕駛室的玻璃和兩支雨刷。下雨時玻璃會積水滴，打開雨刷才會刮乾淨。

## 雨刷每刷到一邊就響一次。
signal swiped

## 玻璃的範圍：左右位置和高度，單位公尺。
const GLASS := Rect2(-1.28, CabFrame.SILL_Y + 0.02, 1.76, CabFrame.WINDOW_TOP - CabFrame.SILL_Y - 0.04)
const PIVOTS: Array[float] = [-0.95, -0.1]
const ARM_M := 0.62
const SWING := 1.9
## 停下時幾乎平躺在玻璃下緣。
const REST := 0.03
const CYCLE_S := 1.5
## 開始下雨後多久玻璃全濕，雨停後多久自己乾掉。
const WETTING_S := 4.0
const DRYING_S := 25.0
const LONG_S := 99.0
## 除霧關掉後，玻璃內側慢慢起霧；打開後很快就清楚。
const MISTING_S := 60.0
const CLEARING_S := 6.0
## 玻璃多濕才開始刷。
const WIPE_FROM := 0.25
const RUBBER := Color("17191d")

var rain := RainGlass.new()
## 自動雨刷有沒有打開。玻璃夠濕就會自己刷，乾了就停。
var is_auto := true
## 有沒有電。沒電時雨刷和除霧都不動。
var is_powered := true
var is_on := false
var wetness := 0.0
var is_defogging := true
## 玻璃內側起霧的程度，0 到 1。
var mist := 0.0

var _phase := 0.0
var _running_s := 0.0
var _before_s := LONG_S
var _parked_s := LONG_S
var _arms: Array[Node3D] = []
var _glass := MeshInstance3D.new()


func _init() -> void:
	for item: Array in [
		["cycle_s", CYCLE_S], ["reach_m", ARM_M], ["swing", SWING],
		["pivot_a", Vector2(PIVOTS[0] - GLASS.position.x, 0.0)], ["pivot_b", Vector2(PIVOTS[1] - GLASS.position.x, 0.0)],
	]:
		rain.wiped.set_shader_parameter(item[0], item[1])
	_add_glass()
	for pivot in PIVOTS:
		_add_arm(pivot)
	_show()


## 剛開始就在下雨時，玻璃一開始就是濕的。
func start(raining: bool) -> void:
	wetness = 1.0 if raining else 0.0
	_show()


## light 是天空的顏色，水滴會映出來。speed_mps 往前開是正的，影響水滴怎麼流。
func update_from(raining: bool, light: Color, delta: float, speed_mps := 0.0, is_humid := false) -> void:
	var is_misting := is_humid and not (is_defogging and is_powered)
	mist = move_toward(mist, 1.0 if is_misting else 0.0, delta / (MISTING_S if is_misting else CLEARING_S))
	wetness = move_toward(wetness, 1.0 if raining else 0.0, delta / (WETTING_S if raining else DRYING_S))
	is_on = is_auto and is_powered and wetness > WIPE_FROM
	if is_on or _phase > 0.0:
		_sweep(delta)
	else:
		_parked_s = minf(_parked_s + delta, LONG_S)
	rain.update(wetness, speed_mps, light, delta)
	for material in [rain.wiped, rain.front]:
		material.set_shader_parameter("mist", mist)
	_show()


## 關掉後會刷完這一趟，回到下面才停。
func _sweep(delta: float) -> void:
	if _phase == 0.0 and _parked_s > 0.0:
		_before_s = _parked_s
		_running_s = 0.0
		_parked_s = 0.0
		swiped.emit()
	var next := _phase + delta / CYCLE_S
	_running_s += delta
	if (_phase < 0.5 and next >= 0.5) or (next >= 1.0 and is_on):
		swiped.emit()
	_phase = fmod(next, 1.0) if is_on or next < 1.0 else 0.0
	if _phase == 0.0 and not is_on:
		_parked_s = 0.001


func _show() -> void:
	_glass.visible = wetness > 0.0 or mist > 0.0
	var angle := maxf(REST, SWING * (0.5 - 0.5 * cos(_phase * TAU)))
	for arm in _arms:
		arm.rotation.z = angle
	for item: Array in [["phase", _phase], ["running_s", _running_s], ["before_s", _before_s], ["parked_s", _parked_s]]:
		rain.wiped.set_shader_parameter(item[0], item[1])


## 前窗左邊那片有雨刷，右邊那片和兩側的窗戶沒有。
func _add_glass() -> void:
	var batch := MeshBatch.new()
	var up := Vector3(0, GLASS.size.y, 0)
	var front_z := CabFrame.FRONT_Z - 0.045
	RainGlass.add_pane(batch, rain.wiped, Vector3(GLASS.position.x, GLASS.position.y, front_z), Vector3(GLASS.size.x, 0, 0), up)
	RainGlass.add_pane(batch, rain.front, Vector3(GLASS.end.x + 0.08, GLASS.position.y, front_z), Vector3(CabFrame.HALF_WIDTH - 0.08 - GLASS.end.x - 0.08, 0, 0), up, 3.0)
	for side: float in [-1.0, 1.0]:
		var corner := Vector3(side * (CabFrame.HALF_WIDTH + 0.02), GLASS.position.y, CabFrame.FRONT_Z + 0.18)
		RainGlass.add_pane(batch, rain.sides, corner, Vector3(0, 0, -0.1 - corner.z), up, 7.0 + side * 2.0)
	_glass.mesh = batch.to_mesh()
	add_child(_glass)


## 一支雨刷：細長的臂桿，外側一段是橡膠刮片。
func _add_arm(x: float) -> void:
	var batch := MeshBatch.new()
	var rubber := Surfaces.inside(RUBBER, "matte")
	batch.box(Transform3D(Basis.IDENTITY, Vector3(ARM_M * 0.32, 0.0, 0.012)), Vector3(ARM_M * 0.64, 0.011, 0.012), rubber)
	batch.box(Transform3D(Basis.IDENTITY, Vector3(ARM_M * 0.6, 0.0, 0.0)), Vector3(ARM_M * 0.8, 0.014, 0.012), rubber)
	batch.tube(Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO), 0.02, 0.03, rubber)
	var arm := MeshInstance3D.new()
	arm.mesh = batch.to_mesh()
	arm.position = Vector3(x, GLASS.position.y, CabFrame.FRONT_Z - 0.075)
	add_child(arm)
	_arms.append(arm)
