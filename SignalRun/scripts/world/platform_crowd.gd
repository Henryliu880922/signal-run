class_name PlatformCrowd
extends Node3D
## 月台上的乘客：等車的人排在車門旁，開門後先下後上。

const FLOOR_Y := TrackWorld.PLATFORM_TOP
const VIEW_M := 320.0
## 走近到這個距離才畫五官。
const FACE_VIEW_M := 45.0
const DOOR_X := -1.3
const EXIT_X := -5.3
## 上車走到車門的時間；下車先走到月台內側，再往出口走。
const BOARD_S := 1.1
const STEP_OFF_S := 1.6
const WALK_S := 5.0
const WALK_M := 7.0
## 同時看得到的下車乘客上限，避免終點站一次畫太多人。
const MAX_LEAVERS := 36

var _geometry: TrackGeometry
var _look: TrainLook
var _stops: Array[float] = []
var _meshes: Array[ArrayMesh] = []
var _faces: Array[ArrayMesh] = []
## 每一站等車的人：節點、車門位置、原本站的位置、已經走了幾秒。
var _waiting: Array[Array] = []
var _leavers: Array[Dictionary] = []
var _random := RandomNumberGenerator.new()


func build(geometry: TrackGeometry, route: Route, waiting: Array[int], opposite_count: int, look: TrainLook) -> void:
	_look = look
	_geometry = geometry
	_random.seed = 4
	_meshes = PersonModel.make_all(false, Surfaces.coat("matte"), false)
	_faces = PersonModel.make_faces(Surfaces.coat("matte"))
	for i in route.stations.size():
		var stop: float = route.stations[i]["position_m"]
		_stops.append(stop)
		var people := []
		for k in waiting[i]:
			var door := stop - _door_offset(k)
			var x := -2.9 - 0.6 * floori(float(k) / _look.door_count()) - _random.randf_range(0.0, 0.3)
			var along := door + _random.randf_range(0.7, 1.5) * (1.0 if k % 2 == 0 else -1.0)
			var node := _add_person()
			_put(node, along, x, -PI / 2.0 + _random.randf_range(-0.5, 0.5))
			people.append({"node": node, "door": door, "along": along, "x": x, "walked": 0.0})
		_waiting.append(people)
		for k in opposite_count:
			_put(_add_person(), stop - _random.randf_range(5.0, 80.0), _random.randf_range(7.2, 9.6), _random.randf_range(-PI, 0.0))
	for k in MAX_LEAVERS:
		var node := _add_person()
		node.hide()
		_leavers.append({"node": node, "walked": -1.0})


func update_from(platform: PlatformStop, station: int, delta: float) -> void:
	if station >= 0 and platform.is_served:
		_update_waiting(_waiting[station], platform.boarded, delta)
		for k in mini(_leavers.size(), ceili(platform.left)):
			if _leavers[k]["walked"] < 0.0:
				_leavers[k] = {"node": _leavers[k]["node"], "walked": 0.0, "door": _stops[station] - _door_offset(k)}
				_leavers[k]["node"].show()
	for person in _leavers:
		if person["walked"] >= 0.0 and person["node"].visible:
			_walk_away(person, delta)


## 離站後，下一站可以重新使用這些下車的人。
func reset_leavers() -> void:
	for person in _leavers:
		person["walked"] = -1.0
		person["node"].hide()


func _update_waiting(people: Array, boarded: float, delta: float) -> void:
	for k in mini(people.size(), ceili(boarded)):
		var person: Dictionary = people[k]
		var node: Node3D = person["node"]
		if not node.visible:
			continue
		person["walked"] += delta
		var t: float = person["walked"] / BOARD_S
		_put(node, lerpf(person["along"], person["door"], minf(1.0, t * 1.6)), lerpf(person["x"], DOOR_X, t), -PI / 2.0)
		node.visible = t < 1.0


func _walk_away(person: Dictionary, delta: float) -> void:
	person["walked"] += delta
	var walked: float = person["walked"]
	var x := lerpf(DOOR_X, EXIT_X, minf(1.0, walked / STEP_OFF_S))
	var forward := maxf(0.0, walked - STEP_OFF_S) / WALK_S
	_put(person["node"], person["door"] + forward * WALK_M, x, PI / 2.0 if forward == 0.0 else 0.0)
	person["node"].visible = forward < 1.0


## 第 k 個人用哪一個車門，回傳離車頭的距離。
func _door_offset(k: int) -> float:
	return _look.door_offset(k * 5 % _look.door_count())


## turn 是面向的角度，0 是行駛方向，-PI / 2 是面向右側。
func _put(node: Node3D, along_m: float, x: float, turn: float) -> void:
	node.transform = _geometry.at(along_m).translated_local(Vector3(x, FLOOR_Y, 0)).rotated_local(Vector3.UP, turn)


func _add_person() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var kind := _random.randi_range(0, _meshes.size() - 1)
	node.mesh = _meshes[kind]
	node.visibility_range_end = VIEW_M
	var face := MeshInstance3D.new()
	face.mesh = _faces[kind]
	face.visibility_range_end = FACE_VIEW_M
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(face)
	add_child(node)
	return node
