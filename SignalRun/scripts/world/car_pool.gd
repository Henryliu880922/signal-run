class_name CarPool
extends Node3D
## 馬路上的車輛模型。車種和顏色相同的共用一個模型，開走的車留著給下一輛用。
## 每一刻先呼叫 begin，再對每輛車呼叫 show_car，最後呼叫 finish。

const DARK := Color("1c1f24")
const CHROME := Color("aab0b5")
const GLASS := Color("1a2229")
const HEAD_LIGHT := Color("fff2c4")
const TAIL_LIGHT := Color("e0281e")
const CAR_COLORS: Array[Color] = [Color("e4e7ea"), Color("35639c"), Color("a33b34"), Color("3f7d64"), Color("2a2d33"), Color("b9bec4")]
const TRUCK_BOX := Color("d9dcd6")
## 車種的寬和高，順序和 RoadTraffic.LENGTHS 相同。
const CAR_SIZES := [Vector2(1.7, 1.45), Vector2(1.45, 1.7), Vector2(2.0, 2.6), Vector2(2.4, 3.0)]
const TIRE := Color("191a1c")
## 車種的車輪半徑，以及車軸離車子中心多遠（車長的比例）。
const WHEEL_RADIUS := [0.32, 0.32, 0.4, 0.45]
const AXLE_AT := 0.31
const SPOKES := 5
## 太遠就看不到車輪，不用畫。
const WHEEL_VIEW_M := 130.0

var _lights_on: bool
var _bodies := {}
var _axles := {}
## 編號對應正在用的模型，以及車種和顏色對應閒置的模型。
var _shown := {}
var _spare := {}
var _seen := {}


func _init(lights_on: bool) -> void:
	_lights_on = lights_on


func begin() -> void:
	_seen.clear()


## 車頭朝 place 的 +X。car 要有 "s"（開了多遠）、"kind" 和 "color"。
func show_car(car: Dictionary, place: Transform3D) -> void:
	# 每輛車第一次出現時給一個編號。
	if not car.has("id"):
		car["id"] = randi()
	var id: int = car["id"]
	_seen[id] = true
	if not _shown.has(id):
		_shown[id] = _take_model(Vector2i(car["kind"], car["color"]))
	var body: Node3D = _shown[id]["node"]
	body.transform = place
	var spin := -fmod(car["s"] / WHEEL_RADIUS[car["kind"]], TAU)
	for axle: Node3D in body.get_children():
		axle.rotation.z = spin


func finish() -> void:
	for id: int in _shown.keys():
		if not _seen.has(id):
			var model: Dictionary = _shown[id]
			model["node"].hide()
			_spare.get_or_add(model["key"], []).append(model["node"])
			_shown.erase(id)


func _take_model(key: Vector2i) -> Dictionary:
	var spare: Array = _spare.get(key, [])
	var node: Node3D = _add_car(key) if spare.is_empty() else spare.pop_back()
	node.show()
	return {"node": node, "key": key}


func _add_car(key: Vector2i) -> MeshInstance3D:
	if not _bodies.has(key):
		_bodies[key] = _make_body(key.x, CAR_COLORS[key.y])
	if not _axles.has(key.x):
		_axles[key.x] = _make_axle(key.x)
	var body := _add_node(self, _bodies[key], Quality.view_m())
	for end: float in [-AXLE_AT, AXLE_AT]:
		var axle := _add_node(body, _axles[key.x], minf(WHEEL_VIEW_M, Quality.view_m()))
		axle.position = Vector3(end * RoadTraffic.LENGTHS[key.x], WHEEL_RADIUS[key.x], 0)
	return body


func _add_node(parent: Node3D, mesh: Mesh, view_m: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.visibility_range_end = view_m
	parent.add_child(node)
	return node


## 左右兩個車輪，鋼圈上有輪輻，轉動時才看得出來。
func _make_axle(kind: int) -> ArrayMesh:
	var axle := MeshBatch.new()
	var radius: float = WHEEL_RADIUS[kind]
	for side: float in [-1.0, 1.0]:
		var z: float = side * (CAR_SIZES[kind].x / 2.0 - 0.1)
		var place := Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, 0, z))
		axle.tube(place, radius, 0.22, Surfaces.coat("matte"), TIRE, 16)
		axle.tube(place.translated_local(Vector3(0, side * 0.005, 0)), radius * 0.62, 0.23, Surfaces.coat("steel"), CHROME, 12)
		for i in SPOKES:
			var spoke := Transform3D(Basis(Vector3.BACK, i * TAU / SPOKES), Vector3(0, 0, z + side * 0.118))
			axle.box(spoke.translated_local(Vector3(0, radius * 0.4, 0)), Vector3(radius * 0.17, radius * 0.3, 0.01), Surfaces.coat("matte"), DARK)
	return axle.to_mesh()


## 車頭朝 +X。
func _make_body(kind: int, color: Color) -> ArrayMesh:
	var car := MeshBatch.new()
	var length: float = RoadTraffic.LENGTHS[kind]
	var width: float = CAR_SIZES[kind].x
	var height: float = CAR_SIZES[kind].y
	var nose := length / 2.0
	match kind:
		0:
			_hull(car, length, width, 0.26, 0.86, color)
			_cabin(car, -0.25, 0.86, height, Vector2(length * 0.62, width - 0.12), Vector2(length * 0.36, width - 0.42), -0.1, color)
		1:
			_hull(car, length, width, 0.24, 0.92, color)
			_cabin(car, -0.18, 0.92, height, Vector2(length * 0.88, width - 0.08), Vector2(length * 0.72, width - 0.28), -0.12, color)
		2:
			_put(car, Vector3(0, 0.62, 0), Vector3(length - 0.4, 0.2, width * 0.5), "paint", DARK)
			car.block(_at(nose - 0.8, 1.05, 0), Vector3(1.6, 1.0, width), Vector2(1.55, width), Surfaces.coat("gloss"), color)
			_cabin(car, nose - 0.82, 1.55, 2.15, Vector2(1.52, width - 0.02), Vector2(1.2, width - 0.14), -0.14, color)
			_put(car, Vector3(-0.9, 0.55 + height / 2.0, 0), Vector3(length - 1.9, height - 0.55, width), "paint", TRUCK_BOX)
			_put(car, Vector3(-0.9, 0.85, 0), Vector3(length - 1.88, 0.12, width + 0.03), "metal", CHROME)
		3:
			_put(car, Vector3(0, 0.95, 0), Vector3(length, 1.1, width), "gloss", TRUCK_BOX)
			_put(car, Vector3(0, 1.1, 0), Vector3(length + 0.02, 0.35, width + 0.02), "gloss", color)
			car.block(_at(0, 1.95, 0), Vector3(length - 0.06, 0.9, width - 0.04), Vector2(length - 0.2, width - 0.14), Surfaces.coat("glass"), GLASS)
			car.block(_at(0, 2.68, 0), Vector3(length - 0.1, 0.56, width - 0.08), Vector2(length - 0.4, width - 0.5), Surfaces.coat("gloss"), TRUCK_BOX)
			var pillars := 6
			for i in pillars:
				_put(car, Vector3(lerpf(-nose + 0.5, nose - 0.9, i / (pillars - 1.0)), 1.95, 0), Vector3(0.12, 0.92, width), "gloss", TRUCK_BOX)
	var lamp := Surfaces.glow() if _lights_on else Surfaces.coat("gloss")
	var lamp_y := 0.68 if kind < 2 else 0.75
	for side: float in [-1.0, 1.0]:
		car.box(_at(nose - 0.02, lamp_y, side * (width / 2.0 - 0.24)), Vector3(0.08, 0.14, 0.34), lamp, HEAD_LIGHT)
		car.box(_at(-nose + 0.02, lamp_y + 0.06, side * (width / 2.0 - 0.2)), Vector3(0.08, 0.16, 0.26), lamp, TAIL_LIGHT)
	_put(car, Vector3(nose, 0.45, 0), Vector3(0.05, 0.12, 0.36), "paint", Color("f2f2ea"))
	_put(car, Vector3(-nose, 0.55, 0), Vector3(0.05, 0.14, 0.36), "paint", Color("f2f2ea"))
	return car.to_mesh()


## 轎車的下半部：底部和引擎蓋往內收，看起來比較圓。
func _hull(car: MeshBatch, length: float, width: float, bottom: float, top: float, color: Color) -> void:
	var gloss := Surfaces.coat("gloss")
	var middle := lerpf(bottom, top, 0.6)
	car.block(_at(0, (bottom + middle) / 2.0, 0), Vector3(length - 0.24, middle - bottom, width - 0.12), Vector2(length, width), gloss, color)
	car.block(_at(0, (middle + top) / 2.0, 0), Vector3(length, top - middle, width), Vector2(length - 0.32, width - 0.1), gloss, color)
	_put(car, Vector3(0, bottom + 0.05, 0), Vector3(length - 0.16, 0.12, width - 0.04), "matte", DARK)
	# 輪拱的暗處。
	for x: float in [-length * AXLE_AT, length * AXLE_AT]:
		_put(car, Vector3(x, 0.42, 0), Vector3(0.78, 0.5, width - 0.02), "matte", DARK)


## 上寬下窄的玻璃車艙，加上車頂和柱子。lean 是車頂往車尾移多少。
func _cabin(car: MeshBatch, x: float, bottom: float, top: float, low: Vector2, high: Vector2, lean: float, color: Color) -> void:
	var height := top - bottom
	car.block(_at(x, (bottom + top) / 2.0 - 0.03, 0), Vector3(low.x, height - 0.06, low.y), high, Surfaces.coat("glass"), GLASS, Vector2(lean, 0))
	car.block(_at(x + lean, top - 0.035, 0), Vector3(high.x + 0.06, 0.07, high.y + 0.05), high - Vector2(0.16, 0.14), Surfaces.coat("gloss"), color)
	# 車門之間的柱子。
	car.block(_at(x + lean * 0.5, (bottom + top) / 2.0 - 0.03, 0), Vector3(0.09, height - 0.05, low.y + 0.015), Vector2(0.09, high.y + 0.015), Surfaces.coat("gloss"), color)


func _put(car: MeshBatch, place: Vector3, size: Vector3, coat: String, color: Color) -> void:
	car.box(Transform3D(Basis.IDENTITY, place), size, Surfaces.coat(coat), color)


static func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))
