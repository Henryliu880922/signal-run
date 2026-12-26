class_name FrontTrainModel
extends Node3D
## 列車的模型，前車、對向列車和自己的列車共用。每節車廂分別貼在軌道上。
## 車身是一圈弧形的外殼，窗戶、車門和色帶畫在貼圖上。

const CAR_LENGTH_M := 20.0
const PLAIN := Color("ffffff")
const UNDER := Color("3a4046")
const ROOF := Color("a3a9ac")
const COOLER := Color("c3c8c9")
const TAIL_LIGHT := Color("ff3328")
const HEAD_LIGHT := Color("fff6d8")
const METAL := Color("6d767e")
const INSIDE := Color("fff0c8")
## 車身的剖面，由左下往上到車頂中央，右側左右相反。
const SHELL := [Vector2(-1.36, 0.92), Vector2(-1.4, 1.05), Vector2(-1.4, 3.15), Vector2(-1.35, 3.4), Vector2(-1.22, 3.56)]
const ROOF_LINE := [Vector2(-1.22, 3.56), Vector2(-0.85, 3.7), Vector2(0, 3.76), Vector2(0.85, 3.7), Vector2(1.22, 3.56)]
## 車身貼圖從這個高度開始，涵蓋 2.9 公尺高。
const PICTURE_BOTTOM := 0.9
const PICTURE_HEIGHT := 2.9
const HALF_BODY_M := CAR_LENGTH_M / 2.0 - 0.3
const LEAF_X := -1.43
const CARS := 4
## 每節車廂的車門，離車廂中心的距離。
const DOOR_SPOTS := [-6.0, 0.0, 6.0]
const DOOR_COUNT := CARS * 3
const DOOR_LEAF_M := 0.65

## 裝集電弓的車廂，以及兩段臂桿的長度。
const PANTOGRAPH_CARS := [1, 2]
const ROOF_Y := 3.76
const ARM_M := 1.05
const ARM_BASE_Y := 4.0
const FOLDED_M := 0.2
const WHEEL_RADIUS := 0.41
## 太遠就看不到車輪，不用畫。
const AXLE_VIEW_M := 130.0

var _cars: Array[Node3D] = []
var _axles: Array[Node3D] = []
var _axle_mesh: ArrayMesh
## 集電弓：[下臂, 上臂, 碰電車線的橫桿]。
var _pantographs: Array[Array] = []
## 車門的左右門片：[節點, 關上時的位置, 打開的方向]。
var _leaves: Array[Array] = []


## 第 index 個車門離車頭的距離。
static func door_offset(index: int) -> float:
	return (floori(index / 3.0) + 0.5) * CAR_LENGTH_M + DOOR_SPOTS[index % 3]


## rear_light 是靠近後方那一端的燈色：同向列車是紅色車尾燈，對向列車是車頭燈。
func build(car_count: int, lights_on: bool, rear_light := TAIL_LIGHT, has_doors := false) -> void:
	var front_light := HEAD_LIGHT if rear_light == TAIL_LIGHT else TAIL_LIGHT
	for i in car_count:
		var car := Node3D.new()
		var batch := MeshBatch.new()
		_add_shell(batch, lights_on)
		_add_end(batch, -1.0, i == 0, front_light, lights_on)
		_add_end(batch, 1.0, i == car_count - 1, rear_light, lights_on)
		_add_underfloor(batch)
		_add_roof_fittings(batch, PANTOGRAPH_CARS.has(i))
		if has_doors:
			for spot: float in DOOR_SPOTS:
				# 門打開時看到的車內。
				batch.box(_at(-1.405, 2.12, spot), Vector3(0.02, 2.22, DOOR_LEAF_M * 2.0), Surfaces.glow(), INSIDE if lights_on else INSIDE.darkened(0.42))
				# 對面車窗和地板，看起來才有深度。
				batch.box(_at(-1.407, 2.45, spot), Vector3(0.02, 0.85, DOOR_LEAF_M * 1.7), Surfaces.glow(), Color("1a222b") if lights_on else Color("9fb4c2"))
				batch.box(_at(-1.407, 1.13, spot), Vector3(0.02, 0.24, DOOR_LEAF_M * 2.0), Surfaces.glow(), Color("7d7f80") if lights_on else Color("5b5f62"))
				_add_door(car, spot, lights_on)
		if PANTOGRAPH_CARS.has(i):
			_add_pantograph(car)
		_add_node(car, batch)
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


## 兩側和車頂。貼圖依高度對齊，所以弧形的部分也接得起來。
func _add_shell(batch: MeshBatch, lights_on: bool) -> void:
	var skin := Surfaces.picture("train_side", 0.32, 0.15, lights_on)
	for side: float in [-1.0, 1.0]:
		for i in SHELL.size() - 1:
			var low: Vector2 = SHELL[i]
			var high: Vector2 = SHELL[i + 1]
			# 從外面看，左邊在車尾還是車頭，兩側相反。
			var left_z := side * HALF_BODY_M
			var corners := [
				Vector3(-side * low.x, low.y, left_z), Vector3(-side * low.x, low.y, -left_z),
				Vector3(-side * high.x, high.y, -left_z), Vector3(-side * high.x, high.y, left_z),
			]
			batch.panel(Transform3D.IDENTITY, corners, skin, PLAIN, _picture_area(0.015, 0.985, low.y, high.y))
	batch.strip(Transform3D.IDENTITY, ROOF_LINE, HALF_BODY_M, -HALF_BODY_M, Surfaces.coat("paint"), ROOF)


static func _picture_area(from_u: float, to_u: float, low: float, high: float) -> Rect2:
	var top := 1.0 - (high - PICTURE_BOTTOM) / PICTURE_HEIGHT
	return Rect2(from_u, top, to_u - from_u, (high - low) / PICTURE_HEIGHT)


## 車廂的一端：最前和最後是駕駛室的臉，中間是連接走道。way 是 -1（前）或 1（後）。
func _add_end(batch: MeshBatch, way: float, is_cab: bool, light: Color, lights_on: bool) -> void:
	var outline: Array = SHELL.duplicate()
	outline.append_array(ROOF_LINE.slice(1))
	for i in range(SHELL.size() - 2, -1, -1):
		outline.append(Vector2(-SHELL[i].x, SHELL[i].y))
	var face := Transform3D(Basis(Vector3.UP, 0.0 if way > 0.0 else PI), Vector3(0, 0, way * HALF_BODY_M))
	var material: Material = Surfaces.picture("train_front", 0.25, 0.15, lights_on) if is_cab else Surfaces.coat("paint")
	# 一層一層由下往上貼滿整個端面。
	var half := outline.size() / 2
	for i in half:
		var low: Vector2 = outline[i]
		var high: Vector2 = outline[i + 1]
		if is_equal_approx(low.y, high.y):
			continue
		var corners := [Vector3(low.x, low.y, 0), Vector3(-low.x, low.y, 0), Vector3(-high.x, high.y, 0), Vector3(high.x, high.y, 0)]
		var area := _picture_area(0.0, 1.0, low.y, high.y)
		if is_cab:
			batch.trapezoid(face, corners, material, PLAIN, [_face_uv(low.x, low.y), _face_uv(-low.x, low.y), _face_uv(-high.x, high.y), _face_uv(high.x, high.y)])
		else:
			batch.panel(face, corners, material, Color("d5d5cd"), area)
	if is_cab:
		for side: float in [-1.0, 1.0]:
			batch.box(face.translated_local(Vector3(side * 0.98, 1.76, 0.02)), Vector3(0.36, 0.1, 0.05), Surfaces.glow(), light)
		# 排障器、連結器和兩側扶手。
		batch.block(face.translated_local(Vector3(0, 0.66, -0.12)), Vector3(2.5, 0.5, 0.3), Vector2(2.7, 0.24), Surfaces.coat("paint"), UNDER)
		batch.box(face.translated_local(Vector3(0, 0.86, 0.12)), Vector3(0.3, 0.26, 0.42), Surfaces.coat("metal"), METAL)
	else:
		batch.box(face.translated_local(Vector3(0, 2.1, 0.15)), Vector3(1.15, 2.15, 0.3), Surfaces.coat("matte"), Color("24272b"))
		batch.box(face.translated_local(Vector3(0, 0.86, 0.15)), Vector3(0.24, 0.22, 0.3), Surfaces.coat("metal"), METAL)


static func _face_uv(x: float, y: float) -> Vector2:
	return Vector2((x + 1.4) / 2.8, 1.0 - (y - PICTURE_BOTTOM) / PICTURE_HEIGHT)


## 每節車廂四根車軸，跟著列車前進轉動。輪盤上的圓孔讓人看得出在轉。
func _add_axles(car: Node3D) -> void:
	if _axle_mesh == null:
		var batch := MeshBatch.new()
		var across := Basis(Vector3.BACK, PI / 2.0)
		batch.tube(Transform3D(across, Vector3.ZERO), 0.07, TrackWorld.RAIL_X * 2.0, Surfaces.coat("metal"), METAL, 8)
		for side: float in [-1.0, 1.0]:
			var x := side * TrackWorld.RAIL_X
			batch.tube(Transform3D(across, Vector3(x, 0, 0)), WHEEL_RADIUS, 0.12, Surfaces.coat("steel"), Color("8d9397"), 16)
			for i in 4:
				var hole := Vector3(x, 0, 0) + Vector3(0, 0.24, 0).rotated(Vector3.RIGHT, i * TAU / 4.0)
				batch.tube(Transform3D(across, hole), 0.06, 0.13, Surfaces.coat("matte"), Color("24272b"), 8)
		_axle_mesh = batch.to_mesh()
	for bogie: float in [-6.8, 6.8]:
		for offset: float in [-1.05, 1.05]:
			var node := MeshInstance3D.new()
			node.mesh = _axle_mesh
			node.position = Vector3(0, TrackWorld.RAIL_TOP + WHEEL_RADIUS, bogie + offset)
			node.visibility_range_end = AXLE_VIEW_M
			car.add_child(node)
			_axles.append(node)


## 車底的機器箱和轉向架。
func _add_underfloor(batch: MeshBatch) -> void:
	var paint := Surfaces.coat("paint")
	batch.box(_at(0, 0.88, 0), Vector3(2.5, 0.1, CAR_LENGTH_M - 0.8), paint, UNDER)
	for part: Array in [[-0.85, -2.6, 1.5], [-0.85, -0.6, 1.9], [-0.85, 1.9, 2.2], [0.85, -2.2, 2.4], [0.85, 0.7, 2.0], [0.85, 2.7, 1.2]]:
		batch.box(_at(part[0], 0.62, part[1]), Vector3(0.8, 0.5, part[2]), paint, UNDER.lightened(0.08))
	for bogie: float in [-6.8, 6.8]:
		for side: float in [-1.0, 1.0]:
			batch.box(_at(side * 0.92, 0.62, bogie), Vector3(0.12, 0.2, 2.7), paint, METAL)
			batch.box(_at(side * 0.92, 0.8, bogie), Vector3(0.24, 0.24, 0.6), Surfaces.coat("matte"), Color("17191c"))
			for axle: float in [-1.05, 1.05]:
				batch.box(_at(side * 0.95, 0.72, bogie + axle), Vector3(0.16, 0.24, 0.26), paint, UNDER)
		batch.box(_at(0, 0.7, bogie), Vector3(1.8, 0.2, 0.5), paint, UNDER)


## 車頂的冷氣和通風器。
func _add_roof_fittings(batch: MeshBatch, has_pantograph: bool) -> void:
	var paint := Surfaces.coat("paint")
	for z: float in ([-6.2, 6.2] if has_pantograph else [-4.8, 4.8]):
		batch.block(_at(0, ROOF_Y + 0.12, z), Vector3(1.9, 0.36, 2.9), Vector2(1.6, 2.6), paint, COOLER)
		for side: float in [-0.4, 0.4]:
			batch.tube(_at(side, ROOF_Y + 0.31, z), 0.28, 0.03, Surfaces.coat("matte"), Color("4c5256"), 12)
	if not has_pantograph:
		for z: float in [-1.2, 1.2]:
			batch.block(_at(0, ROOF_Y + 0.05, z), Vector3(0.8, 0.2, 0.9), Vector2(0.6, 0.7), paint, COOLER)


func _add_pantograph(car: Node3D) -> void:
	var base := MeshBatch.new()
	for side: float in [-0.62, 0.62]:
		base.box(_at(side, ROOF_Y + 0.14, 0.4), Vector3(0.07, 0.07, 1.8), Surfaces.coat("metal"), METAL)
		for z: float in [-0.4, 1.2]:
			base.tube(_at(side, ROOF_Y + 0.05, z), 0.06, 0.2, Surfaces.coat("gloss"), Color("d8d4c8"), 8)
	for z: float in [-0.4, 0.4, 1.2]:
		base.box(_at(0, ROOF_Y + 0.14, z), Vector3(1.3, 0.06, 0.07), Surfaces.coat("metal"), METAL)
	_add_node(car, base)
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
	_pantographs.append([_add_node(car, lower), _add_node(car, upper), _add_node(car, head)])


## 左側的門片，圖案直接取自車身貼圖上同一個位置。
func _add_door(car: Node3D, spot: float, lights_on: bool) -> void:
	var skin := Surfaces.picture("train_side", 0.32, 0.15, lights_on)
	var low := 0.98
	var high := 3.26
	for side: float in [-1.0, 1.0]:
		var closed_z := spot + side * DOOR_LEAF_M / 2.0
		var half := DOOR_LEAF_M / 2.0
		var batch := MeshBatch.new()
		var from_u := _side_u(closed_z - half)
		batch.box(_at(0.012, (low + high) / 2.0, 0), Vector3(0.02, high - low, DOOR_LEAF_M), Surfaces.coat("paint"), Color("c3c8c8"))
		batch.panel(Transform3D.IDENTITY, [Vector3(0, low, -half), Vector3(0, low, half), Vector3(0, high, half), Vector3(0, high, -half)], skin, PLAIN, _picture_area(from_u, _side_u(closed_z + half), low, high))
		var leaf := _add_node(car, batch)
		leaf.position = Vector3(LEAF_X, 0, closed_z)
		_leaves.append([leaf, closed_z, side])


## 左側車身上某個位置在貼圖上的橫向座標。
static func _side_u(z: float) -> float:
	return 0.5 + z / CAR_LENGTH_M


static func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))


func _add_node(parent: Node3D, batch: MeshBatch) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = batch.to_mesh()
	node.visibility_range_end = Quality.view_m()
	parent.add_child(node)
	return node
