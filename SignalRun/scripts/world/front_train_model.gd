class_name FrontTrainModel
extends Node3D
## 列車的模型，前車、對向列車、自己的列車和機廠裡的列車共用。每節車廂分別貼在軌道上。
## 車身由 TrainBody 做，車底由 RunningGear 做。窗框、轉向架這些小零件離遠了就換成簡單的版本。

const CAR_LENGTH_M := 20.0
const TAIL_LIGHT := Color("ff3328")
const HEAD_LIGHT := Color("fff6d8")
const METAL := Color("6d767e")
const UNDER := Color("3a4046")
const INSIDE := Color("fff0c8")
const LEAF_X := 1.424
const DOOR_LEAF_M := 0.65

## 集電弓兩段臂桿的長度。
const ROOF_Y := 3.76
const ARM_M := 1.05
const ARM_BASE_Y := 4.0
const FOLDED_M := 0.2
const WHEEL_RADIUS := 0.41
## 太遠就看不到車輪和小零件，不用畫：[流暢, 其他畫質]。
const AXLE_VIEW_M := 130.0
const DETAIL_VIEW_M := [45.0, 110.0]

var _cars: Array[Node3D] = []
var _axles: Array[Node3D] = []
## 每節車廂都一樣的零件只做一份，好幾列車共用：車軸、遠看的零件，以及每一種車廂近看的零件。
static var _shared := {}
var _look: TrainLook
## 集電弓：[下臂, 上臂, 碰電車線的橫桿]。
var _pantographs: Array[Array] = []
## 車門的左右門片：[節點, 關上時的位置, 打開的方向]。
var _leaves: Array[Array] = []


## rear_light 是靠近後方那一端的燈色：同向列車是紅色車尾燈，對向列車是車頭燈。
## look 沒給時是通勤電車。
func build(car_count: int, lights_on: bool, rear_light := TAIL_LIGHT, has_doors := false, look: TrainLook = null) -> void:
	_look = look if look != null else TrainLook.new()
	var front_light := HEAD_LIGHT if rear_light == TAIL_LIGHT else TAIL_LIGHT
	for i in car_count:
		var car := Node3D.new()
		var batch := MeshBatch.new()
		var body := TrainBody.new(batch, lights_on, _look)
		body.add_shell(i == 0, i == car_count - 1)
		if i == 0:
			body.add_nose(-1.0, front_light)
		else:
			body.add_gangway(-1.0)
		if i == car_count - 1:
			body.add_nose(1.0, rear_light)
		else:
			body.add_gangway(1.0)
		batch.box(_at(0, 0.88, 0), Vector3(2.5, 0.1, CAR_LENGTH_M - 1.6), Surfaces.coat("paint"), UNDER)
		body.add_roof_fittings(_look.pantograph_cars.has(i))
		if has_doors:
			for spot in _look.door_spots:
				_add_doorway(batch, spot, lights_on)
				_add_door(car, spot, lights_on)
		if _look.pantograph_cars.has(i):
			_add_pantograph(car)
		_add_node(car, batch.to_mesh())
		_add_details(car, i == 0, i == car_count - 1, lights_on, has_doors)
		_add_axles(car)
		add_child(car)
		_cars.append(car)
	set_pantograph(1.0)


## front_m 是行駛方向最前面的位置，x 是離本線軌道中心的距離。
func place(front_m: float, geometry: TrackGeometry, x := 0.0) -> void:
	for i in _cars.size():
		_cars[i].transform = geometry.at(front_m - (i + 0.5) * CAR_LENGTH_M).translated_local(Vector3(x, 0, 0))
	var spin := -fmod(front_m / WHEEL_RADIUS, TAU)
	for axle in _axles:
		axle.rotation.x = spin


## opening 是 0（關好）到 1（全開）。
func set_doors(opening: float) -> void:
	for leaf in _leaves:
		leaf[0].position.z = leaf[1] + leaf[2] * opening * DOOR_LEAF_M * 0.95


## raised 是 0（收起）到 1（碰到電車線）。
func set_pantograph(raised: float) -> void:
	var height := lerpf(FOLDED_M, TrackWorld.WIRE_Y - ARM_BASE_Y, raised)
	var angle := asin(height / 2.0 / ARM_M)
	var knee := Vector3(0, ARM_BASE_Y + height / 2.0, cos(angle) * ARM_M)
	for parts in _pantographs:
		parts[0].transform = Transform3D(Basis(Vector3.RIGHT, -angle), Vector3(0, ARM_BASE_Y + height / 4.0, knee.z / 2.0))
		parts[1].transform = Transform3D(Basis(Vector3.RIGHT, angle), Vector3(0, ARM_BASE_Y + height * 0.75, knee.z / 2.0))
		parts[2].position = Vector3(0, ARM_BASE_Y + height - 0.03, 0)


## 超過這個距離就不畫，停著不動的列車才需要。
func set_view(view_m: float) -> void:
	for car in _cars:
		for node: GeometryInstance3D in car.find_children("*", "GeometryInstance3D", true, false):
			node.visibility_range_end = minf(view_m, node.visibility_range_end)


## 只讓指定的攝影機看到這列車。
func set_layer(layer: int) -> void:
	for car in _cars:
		for node: VisualInstance3D in car.find_children("*", "VisualInstance3D", true, false):
			node.layers = layer


## 畫質沒變時，之前做好的零件可以繼續用。回傳這一種車廂的名稱。
static func _prepare_shared(look: TrainLook, front_is_cab: bool, back_is_cab: bool, lights_on: bool) -> String:
	if _shared.get("made_with") != Surfaces.coat("paint"):
		_shared = {"made_with": Surfaces.coat("paint"), "axle": RunningGear.make_axle()}
		var far := MeshBatch.new()
		RunningGear.add_far(far)
		_shared["far"] = far.to_mesh()
	# 車頭蓋住的窗不裝，所以車頭那一節可能和中間的不一樣。
	var ends := look.windows_between(-look.nose_from if front_is_cab else -INF, look.nose_from if back_is_cab else INF)
	var name := "%s %s %s" % [look.side_picture, lights_on, ends]
	if _shared.has(name):
		return name
	# 左側的車門會動的列車，左側的門片另外做。
	for side: float in [-1.0, 1.0]:
		var doors := MeshBatch.new()
		var body := TrainBody.new(doors, lights_on, look)
		for spot in look.door_spots:
			for way: float in [-1.0, 1.0]:
				var center := spot + way * DOOR_LEAF_M / 2.0
				body.add_leaf(_leaf_place(side, 1.4, center), side, center, way)
		_shared[[name, side]] = doors.to_mesh()
	var near := MeshBatch.new()
	var body := TrainBody.new(near, lights_on, look)
	for side: float in [-1.0, 1.0]:
		body.add_windows(side, front_is_cab, back_is_cab)
		for spot in look.door_spots:
			body.add_door_frame(side, spot)
	RunningGear.add_near(near)
	_shared[name] = near.to_mesh()
	return name


func _add_details(car: Node3D, front_is_cab: bool, back_is_cab: bool, lights_on: bool, has_doors: bool) -> void:
	var name := _prepare_shared(_look, front_is_cab, back_is_cab, lights_on)
	var view: float = DETAIL_VIEW_M[0 if Quality.is_simple() else 1]
	_add_node(car, _shared[name]).visibility_range_end = view
	_add_node(car, _shared[[name, 1.0]]).visibility_range_end = view
	if not has_doors:
		_add_node(car, _shared[[name, -1.0]]).visibility_range_end = view
	_add_node(car, _shared["far"]).visibility_range_begin = view


## 每節車廂四根車軸，跟著列車前進轉動。
func _add_axles(car: Node3D) -> void:
	for bogie in RunningGear.BOGIES:
		for offset in RunningGear.AXLES:
			var node := _add_node(car, _shared["axle"])
			node.position = Vector3(0, RunningGear.WHEEL_Y, bogie + offset)
			node.visibility_range_end = AXLE_VIEW_M
			_axles.append(node)


## 門打開時看到的車內：亮的牆、對面的車窗和地板，看起來才有深度。
func _add_doorway(batch: MeshBatch, spot: float, lights_on: bool) -> void:
	batch.box(_at(-1.405, 2.12, spot), Vector3(0.02, 2.22, DOOR_LEAF_M * 2.0 - 0.06), Surfaces.glow(), INSIDE if lights_on else INSIDE.darkened(0.42))
	batch.box(_at(-1.407, 2.45, spot), Vector3(0.02, 0.85, DOOR_LEAF_M * 1.7), Surfaces.glow(), Color("1a222b") if lights_on else Color("9fb4c2"))
	batch.box(_at(-1.407, 1.13, spot), Vector3(0.02, 0.24, DOOR_LEAF_M * 2.0 - 0.06), Surfaces.glow(), Color("7d7f80") if lights_on else Color("5b5f62"))


func _add_pantograph(car: Node3D) -> void:
	var base := MeshBatch.new()
	for side: float in [-0.62, 0.62]:
		base.box(_at(side, ROOF_Y + 0.14, 0.4), Vector3(0.07, 0.07, 1.8), Surfaces.coat("metal"), METAL)
		for z: float in [-0.4, 1.2]:
			base.tube(_at(side, ROOF_Y + 0.05, z), 0.06, 0.2, Surfaces.coat("gloss"), Color("d8d4c8"), 8)
	for z: float in [-0.4, 0.4, 1.2]:
		base.box(_at(0, ROOF_Y + 0.14, z), Vector3(1.3, 0.06, 0.07), Surfaces.coat("metal"), METAL)
	_add_node(car, base.to_mesh())
	var lower := MeshBatch.new()
	lower.tube(Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO), 0.045, ARM_M, Surfaces.coat("metal"), METAL, 8)
	var upper := MeshBatch.new()
	for side: float in [-1.0, 1.0]:
		var bar := Basis(Vector3.UP, side * 0.22) * Basis(Vector3.RIGHT, PI / 2.0)
		upper.tube(Transform3D(bar, Vector3(-side * 0.12, 0, 0)), 0.025, ARM_M * 1.02, Surfaces.coat("metal"), METAL, 6)
	var head := MeshBatch.new()
	for z: float in [-0.14, 0.14]:
		head.box(_at(0, 0, z), Vector3(1.0, 0.04, 0.05), Surfaces.coat("steel"), Color("4e5459"))
		for side: float in [-1.0, 1.0]:
			var horn := Transform3D(Basis(Vector3.BACK, -side * 0.6), Vector3(side * 0.62, -0.08, z))
			head.box(horn, Vector3(0.3, 0.03, 0.03), Surfaces.coat("steel"), Color("4e5459"))
	_pantographs.append([_add_node(car, lower.to_mesh()), _add_node(car, upper.to_mesh()), _add_node(car, head.to_mesh())])


## 左側會動的門片。
func _add_door(car: Node3D, spot: float, lights_on: bool) -> void:
	for way: float in [-1.0, 1.0]:
		var closed_z := spot + way * DOOR_LEAF_M / 2.0
		var batch := MeshBatch.new()
		TrainBody.new(batch, lights_on, _look).add_leaf(_leaf_place(-1.0, LEAF_X, 0.0), -1.0, closed_z, way)
		var leaf := _add_node(car, batch.to_mesh())
		leaf.position = Vector3(0, 0, closed_z)
		_leaves.append([leaf, closed_z, way])


static func _leaf_place(side: float, x: float, z: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, side * PI / 2.0), Vector3(side * x, 0, z))


static func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))


func _add_node(parent: Node3D, mesh: ArrayMesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.visibility_range_end = Quality.view_m()
	parent.add_child(node)
	return node
