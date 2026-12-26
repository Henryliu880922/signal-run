class_name CrossingModel
extends Node3D
## 平交道的模型：鐵軌間的鋪面、兩側道路、柵欄、警示燈和來往的車輛。

const ROAD_WIDTH_M := 7.0
const LANE_Z := 1.75
const PLAIN := Color("ffffff")
const LINE := Color("dcdcd4")
const PANEL := Color("6f6a63")
const POST := Color("f2c230")
const DARK := Color("1c1f24")
const LAMP_ON := Color("ff3328")
const LAMP_OFF := Color("3a1512")
## 柵欄離本線軌道中心的位置，右邊還有對向軌道。
const LEFT_X := -4.0
const RIGHT_X := 8.4
## 軌道區的鋪面比鐵軌頂面低，鐵軌才看得清楚。
const TRACK_ROAD_Y := 0.2
const LAND_ROAD_Y := -0.42
const RAMP_M := 9.0
const RAISED_DEG := 82.0
## 給列車看的指示燈：黑底的 X 形燈，亮著代表平交道正常擋車。
const TRAIN_LAMP := Color("ffd23c")
const TRAIN_LAMP_OFF := Color("2a2718")
const TRAIN_LAMP_Y := 3.6
const TRAIN_LAMP_X := -2.75
const BLINK_S := 0.45

var traffic: RoadTraffic

var _arms: Array[Node3D] = []
var _lamps: Array[StandardMaterial3D] = []
var _train_lamps: Array[Node3D] = []
var _train_lamp_material: StandardMaterial3D
var _time_s := 0.0
var _cars: CarPool
## 道路和柵欄柱等不會動的部分。
var _batch := MeshBatch.new()


func build(random: RandomNumberGenerator, lights_on: bool) -> void:
	_cars = CarPool.new(lights_on)
	add_child(_cars)
	_add_track_panels()
	_add_road(LEFT_X, -1.0)
	_add_road(RIGHT_X, 1.0)
	_add_post(LEFT_X, -1.0)
	_add_post(RIGHT_X, 1.0)
	_add_train_lamps()
	_batch.commit(self, Quality.view_m())
	traffic = RoadTraffic.new([LEFT_X - 1.6, -(RIGHT_X + 1.6)], [RIGHT_X, -LEFT_X], RunConditions.period()["road_s"], random)


## viewer_m 是看的人在路線上的位置，用來讓遠處的指示燈稍微大一點。
func show_state(crossing: Crossing, viewer_m: float, delta: float) -> void:
	_time_s += delta
	for arm in _arms:
		arm.rotation_degrees.x = RAISED_DEG * (1.0 - crossing.closed)
	var is_first := fmod(_time_s, BLINK_S * 2.0) < BLINK_S
	for i in _lamps.size():
		_lamps[i].albedo_color = LAMP_ON if crossing.is_warning and (i % 2 == 0) == is_first else LAMP_OFF
	_show_train_lamps(crossing, absf(crossing.position_m - viewer_m), is_first)
	traffic.update(crossing.is_warning, delta)
	_show_cars()


## 鐵軌之間和兩側鋪橡膠板，留出車輪溝，鐵軌和平常一樣露出來。
func _add_track_panels() -> void:
	var gap := TrackWorld.RAIL_X
	var rubber := Surfaces.photo("concrete")
	for center: float in [0.0, TrackWorld.OPPOSITE_X]:
		for i in 4:
			_fix(Vector3(center, TRACK_ROAD_Y - 0.03, (i - 1.5) * ROAD_WIDTH_M / 4.0), Vector3((gap - 0.12) * 2.0, 0.06, ROAD_WIDTH_M / 4.0 - 0.03), rubber, PANEL)
	var edges := [LEFT_X, -gap - 0.07, gap + 0.07, TrackWorld.OPPOSITE_X - gap - 0.07, TrackWorld.OPPOSITE_X + gap + 0.07, RIGHT_X]
	for i in range(0, edges.size(), 2):
		var width: float = edges[i + 1] - edges[i]
		_fix(Vector3((edges[i] + edges[i + 1]) / 2.0, TRACK_ROAD_Y - 0.03, 0), Vector3(width, 0.06, ROAD_WIDTH_M), Surfaces.photo("asphalt"))


## 從軌道旁慢慢降到地面，再往兩側延伸出去。
func _add_road(from_x: float, side: float) -> void:
	var asphalt := Surfaces.photo("asphalt")
	var paint := Surfaces.coat("matte")
	var drop := TRACK_ROAD_Y - LAND_ROAD_Y
	var slope := Transform3D(Basis(Vector3.BACK, -side * atan(drop / RAMP_M)), Vector3(from_x + side * RAMP_M / 2.0, (TRACK_ROAD_Y + LAND_ROAD_Y) / 2.0 - 0.1, 0))
	_batch.box(slope, Vector3(sqrt(RAMP_M * RAMP_M + drop * drop), 0.2, ROAD_WIDTH_M), asphalt)
	var far := RoadTraffic.ROAD_HALF_M + 10.0
	var from_flat := absf(from_x) + RAMP_M
	_fix(Vector3(side * (from_flat + far) / 2.0, LAND_ROAD_Y - 0.1, 0), Vector3(far - from_flat, 0.2, ROAD_WIDTH_M), asphalt)
	var x := from_flat + 3.0
	while x < far:
		_fix(Vector3(side * x, LAND_ROAD_Y + 0.01, 0), Vector3(3.0, 0.02, 0.14), paint, LINE)
		x += 7.0
	for edge: float in [-1.0, 1.0]:
		var z := edge * (ROAD_WIDTH_M / 2.0 - 0.3)
		_fix(Vector3(side * (from_flat + far) / 2.0, LAND_ROAD_Y + 0.01, z), Vector3(far - from_flat, 0.02, 0.12), paint, LINE)
		_batch.box(slope.translated_local(Vector3(0, 0.105, z)), Vector3(RAMP_M, 0.02, 0.12), paint, LINE)
	var line_x := from_x + side * 1.4
	_fix(Vector3(line_x, _road_y(line_x) + 0.02, side * LANE_Z), Vector3(0.35, 0.03, ROAD_WIDTH_M / 2.0 - 0.3), paint, LINE)


static func _road_y(x: float) -> float:
	var outside := maxf(LEFT_X - x, x - RIGHT_X)
	return lerpf(TRACK_ROAD_Y, LAND_ROAD_Y, clampf(outside / RAMP_M, 0.0, 1.0))


func _show_cars() -> void:
	_cars.begin()
	for lane in 2:
		var heading := 1.0 if lane == 0 else -1.0
		for car: Dictionary in traffic.lanes[lane]:
			var length: float = RoadTraffic.LENGTHS[car["kind"]]
			var front_x: float = heading * car["s"]
			var back_x: float = heading * (car["s"] - length)
			var front_y := _road_y(front_x)
			var back_y := _road_y(back_x)
			var turn := Basis.from_euler(Vector3(0, 0.0 if lane == 0 else PI, atan((front_y - back_y) / length)))
			_cars.show_car(car, Transform3D(turn, Vector3((front_x + back_x) / 2.0, (front_y + back_y) / 2.0, -heading * LANE_Z)))
	_cars.finish()


func _fix(place: Vector3, size: Vector3, material: Material, color := PLAIN) -> void:
	_batch.box(Transform3D(Basis.IDENTITY, place), size, material, color)


## 柵欄機設在來車的左側，警示燈朝向馬路，橫桿放下時擋住整條路。
func _add_post(x: float, side: float) -> void:
	var post := Node3D.new()
	post.position = Vector3(x, 0, side * (ROAD_WIDTH_M / 2.0 + 0.6))
	# 轉向之後，模型的 +X 朝著來車，-Z 朝著路中央。
	post.rotation.y = 0.0 if side > 0.0 else PI
	add_child(post)
	_add_box(post, Vector3(0, 1.9, 0), Vector3(0.18, 3.8, 0.18), POST)
	for angle: float in [-45.0, 45.0]:
		var board := _add_box(post, Vector3(0.12, 3.5, 0), Vector3(0.05, 0.22, 1.5), POST)
		board.rotation_degrees.x = angle
	for offset: float in [-0.45, 0.45]:
		var lamp := _add_box(post, Vector3(0.12, 2.6, offset), Vector3(0.12, 0.34, 0.34), LAMP_OFF, true)
		_lamps.append(lamp.material_override)
	var arm := Node3D.new()
	arm.position = Vector3(0.3, 1.1, 0)
	post.add_child(arm)
	var piece := (ROAD_WIDTH_M + 0.4) / 6.0
	for i in 6:
		_add_box(arm, Vector3(0, 0, -(i + 0.5) * piece - 0.3), Vector3(0.1, 0.12, piece), POST if i % 2 == 0 else DARK)
	_arms.append(arm)


## 兩個方向的列車各有一盞，設在平交道前方的軌道左側。
func _add_train_lamps() -> void:
	_train_lamp_material = StandardMaterial3D.new()
	_train_lamp_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var from_road := ROAD_WIDTH_M / 2.0 + 2.5
	for place: Vector3 in [Vector3(TRAIN_LAMP_X, 0, from_road), Vector3(TrackWorld.OPPOSITE_X - TRAIN_LAMP_X, 0, -from_road)]:
		var post := Node3D.new()
		post.position = place
		post.rotation.y = 0.0 if place.z > 0.0 else PI
		add_child(post)
		_add_box(post, Vector3(0, TRAIN_LAMP_Y / 2.0, 0), Vector3(0.12, TRAIN_LAMP_Y, 0.12), DARK)
		var face := Node3D.new()
		face.position = Vector3(0, TRAIN_LAMP_Y, 0.1)
		post.add_child(face)
		_add_box(face, Vector3.ZERO, Vector3(0.95, 0.95, 0.1), DARK)
		for angle: float in [-45.0, 45.0]:
			var bar := _add_box(face, Vector3(0, 0, 0.07), Vector3(0.95, 0.15, 0.04), TRAIN_LAMP)
			bar.rotation_degrees.z = angle
			bar.material_override = _train_lamp_material
		_train_lamps.append(face)


## 警報開始時閃爍，柵欄完全放下後一直亮著。
func _show_train_lamps(crossing: Crossing, distance_m: float, is_blink_on: bool) -> void:
	var is_lit := crossing.is_warning and (crossing.closed >= 1.0 or is_blink_on)
	_train_lamp_material.albedo_color = TRAIN_LAMP if is_lit else TRAIN_LAMP_OFF
	_train_lamp_material.disable_fog = is_lit and RunConditions.weather != "fog"
	for face in _train_lamps:
		face.scale = Vector3.ONE * clampf(distance_m / SignalPost.FULL_SIZE_DISTANCE_M, 1.0, SignalPost.MAX_ENLARGE)


func _add_box(parent: Node3D, offset: Vector3, size: Vector3, color: Color, glowing := false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _add_mesh(parent, mesh, offset, color, glowing)


func _add_mesh(parent: Node3D, mesh: Mesh, offset: Vector3, color: Color, glowing: bool) -> MeshInstance3D:
	var material: StandardMaterial3D
	if glowing:
		# 閃爍的燈要各自換顏色，不能共用材質。
		material = StandardMaterial3D.new()
		material.albedo_color = color
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		material = Surfaces.solid(color)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = offset
	node.visibility_range_end = Quality.view_m()
	parent.add_child(node)
	return node
