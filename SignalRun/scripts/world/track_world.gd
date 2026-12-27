class_name TrackWorld
extends Node3D
## 用程式搭出路線的 3D 場景：地面、軌道、車站、電車線、房子和樹。

const CHUNK_M := 200.0
const RAIL_TOP := 0.35
const RAIL_X := 0.535
const SIGNAL_X := -2.7
const PLATFORM_LENGTH_M := 100.0
const PLATFORM_TOP := 1.35
## 對向軌道中心在本線右邊多遠。
const OPPOSITE_X := 4.4
const WIRE_Y := 5.5
## 吊著電車線的那條鋼索，比電車線高一點。
const MESSENGER_Y := 6.05
const DROPPER_PITCH_M := 9.0
const MAST_X := 7.4
## 車站有對向月台，電線杆要退到月台外側。
const STATION_MAST_X := 11.4
const STOP_SIGN_X := -2.9
const FONT := preload("res://assets/fonts/NotoSansTC-Medium.ttf")

const POLE := Color("7b838a")
const DARK_STEEL := Color("3c4249")
const PLAIN := Color("ffffff")
const SAFETY_YELLOW := Color("f2c230")
const STOP_ORANGE := Color("e8562a")
const SIGN_BLUE := Color("1f3f73")
const LAMP_LIGHT := Color("fff1d0")
const TRANSFORMER := Color("7d8a86")
const ROOF_COLORS: Array[Color] = [Color("5b6470"), Color("7a4a3c"), Color("49564f"), Color("6b6660")]
const WALL_TINTS: Array[Color] = [Color("ffffff"), Color("eee6da"), Color("dde4ea"), Color("f0ddcb"), Color("d8ddd2")]
const BENCH := Color("3d6e8f")
## 鋼軌的剖面，離鋼軌中心的橫向距離和高度。
const RAIL_LEFT := [Vector2(-0.07, 0.13), Vector2(-0.02, 0.17), Vector2(-0.02, 0.29), Vector2(-0.034, 0.31), Vector2(-0.034, RAIL_TOP - 0.008)]
const RAIL_HEAD := 0.034
## 每一戶和每一層樓的大小，外牆的圖上有 4 戶 4 層。
const BAY_M := 3.0
const STOREY_M := 3.0
const PICTURE_CELLS := 4.0
const GROUND_Y := -0.6
## 都會路線整路都有這麼多房子。
const CITY_TOWN := 0.93
## 左邊的房子要退到馬路後面。
const HOUSE_BACK_M := 17.5

var geometry: TrackGeometry
var _lights_on := false
var _signal_posts: Array[SignalPost] = []
## 不會動的東西先收集起來，最後合成少數幾個模型。
var _batch := MeshBatch.new(true)
var _crossing_models: Array[CrossingModel] = []
var _side_road := SideRoad.new()
var _route: Route
## 有山有海的路線才有。
var _landscape: Landscape


## on_part 在每做完一部分時呼叫，參數是 0 到 1，讓讀條前進。
func build(route: Route, signal_positions: Array[float], lights_on: bool, on_part: Callable) -> void:
	_lights_on = lights_on
	geometry = TrackGeometry.new(route)
	_route = route
	if Landscape.is_needed(route):
		_landscape = Landscape.new(self, route)
		_landscape.add_tunnels(_batch)
	_add_ground()
	for x: float in [0.0, OPPOSITE_X]:
		add_track(_track_from(), _track_to(route), func(_distance: float) -> float: return x)
	_add_troughs(route)
	_add_poles(route)
	await on_part.call(0.15)
	_add_scenery(route)
	await on_part.call(0.35)
	_add_weeds(route)
	await on_part.call(0.45)
	for place: float in route.substations:
		_add_substation(place)
	for station: Dictionary in route.stations:
		_add_station(station)
	if _has_side_road():
		add_child(_side_road)
		_side_road.build(self, route, lights_on)
	await on_part.call(0.65)
	_add_crossings(route)
	for section: Dictionary in route.speed_limits:
		# 起點後面車庫裡的限速不用立牌子。
		if section["from_m"] > -Yard.SHED_M:
			_add_sign(section["from_m"], str(int(section["limit_kmh"])), SAFETY_YELLOW, Color.BLACK)
	_batch.commit(self, Quality.view_m())
	await on_part.call(0.85)
	for end: Array in [[-1.0, 0.0], [1.0, route.length_m]]:
		var yard := YardModel.new()
		add_child(yard)
		yard.build(self, end[0], end[1], lights_on)
	await on_part.call(1.0)
	for signal_m: float in signal_positions:
		var post := SignalPost.new()
		post.transform = geometry.at(signal_m).translated_local(Vector3(SIGNAL_X, 0, 0))
		add_child(post)
		_signal_posts.append(post)


func show_signals(signals: SignalSystem, viewer_m: float) -> void:
	for i in _signal_posts.size():
		_signal_posts[i].show_aspect(signals.aspects[i], absf(signals.positions[i] - viewer_m))


func show_crossings(crossings: Array[Crossing], viewer_m: float, delta: float) -> void:
	if _has_side_road():
		_side_road.show_traffic(viewer_m, delta)
	for i in _crossing_models.size():
		_crossing_models[i].show_state(crossings[i], viewer_m, delta)


## 玩家的眼睛在隧道裡多深，0 在外面，1 完全在裡面。
func tunnel_shade(viewer_m: float) -> float:
	var shade := smoothstep(0.0, Landscape.SHADE_M, _route.tunnel_depth(viewer_m))
	if _landscape != null:
		_landscape.show_shade(shade)
	return shade


func _has_side_road() -> bool:
	return _landscape == null


## 樹和草的位置跟著地形高低。
func _rise(distance: float, x: float) -> float:
	return 0.0 if _landscape == null else _landscape.rise_at(distance, x)


func _is_dry(distance: float, x: float) -> bool:
	return _landscape == null or _landscape.is_dry(distance, x)


func _add_crossings(route: Route) -> void:
	var random := RandomNumberGenerator.new()
	random.randomize()
	for position_on_route: float in route.crossings:
		var model := CrossingModel.new()
		model.transform = geometry.at(position_on_route)
		add_child(model)
		model.build(random, _lights_on)
		model.traffic.meet(_side_road.traffic.junctions[_crossing_models.size()], -SideRoad.CENTER_X)
		_crossing_models.append(model)


## 鐵軌只鋪到兩端機廠的車檔。
func _track_from() -> float:
	return -Yard.TRACK_END_M


func _track_to(route: Route) -> float:
	return route.length_m + Yard.TRACK_END_M


## 離端點車站多遠，還在路線上時是負的。
func _out_of_line(route: Route, distance: float) -> float:
	return maxf(distance - route.length_m, -distance)


func _is_in_yard(route: Route, distance: float) -> bool:
	var out := _out_of_line(route, distance)
	return out > 90.0 and out < Yard.WALL_M + 6.0


## 平交道和變電所旁邊不放房子和樹。
func _is_reserved(route: Route, distance: float) -> bool:
	for place: float in route.crossings + route.substations:
		if absf(distance - place) < 20.0:
			return true
	return false


## 地面是一整條寬帶子，哪裡是草、哪裡是道碴由 ground.gdshader 決定。
func _add_ground() -> void:
	var material := Surfaces.shader("ground")
	for name: String in ["grass", "ballast", "clouds"]:
		material.set_shader_parameter(name, Surfaces.texture(name + ".jpg"))
	material.set_shader_parameter("ballast_bumps", Surfaces.texture("ballast_n.jpg"))
	material.set_shader_parameter("bumps", 1.0 if Quality.has_bumps() else 0.0)
	if _landscape != null:
		_landscape.add_ground(material)
		return
	var right := OPPOSITE_X
	_add_ribbons([[
		Vector2(-300, -1.6), Vector2(-90, GROUND_Y), Vector2(-14, GROUND_Y), Vector2(-6, -0.5), Vector2(-2.6, 0.02),
		Vector2(right + 2.6, 0.02), Vector2(right + 6.0, -0.5), Vector2(right + 14, GROUND_Y), Vector2(right + 90, GROUND_Y), Vector2(right + 300, -1.6),
	]], material, PLAIN, TrackGeometry.START_M, geometry.end_m)


## 一條軌道：鋼軌、枕木和電車線。shift 回傳每個位置的軌道中心離本線多遠。
## 鋼軌的頂面被車輪磨得發亮，側面生鏽。
func add_track(from_m: float, to_m: float, shift: Callable) -> void:
	var sides: Array = []
	var tops: Array = []
	for x: float in [-RAIL_X, RAIL_X]:
		var left: Array = RAIL_LEFT.map(func(point: Vector2) -> Vector2: return point + Vector2(x, 0))
		var right: Array = RAIL_LEFT.map(func(point: Vector2) -> Vector2: return Vector2(x - point.x, point.y))
		right.reverse()
		sides.append_array([left, right])
		tops.append([left[-1], Vector2(x - RAIL_HEAD * 0.6, RAIL_TOP), Vector2(x + RAIL_HEAD * 0.6, RAIL_TOP), right[0]])
	_add_ribbons(sides, Surfaces.photo("rust"), PLAIN, from_m, to_m, shift)
	_add_ribbons(tops, Surfaces.coat("steel"), Color("c4c9ce"), from_m, to_m, shift)
	var wires: Array = []
	for wire: Vector2 in [Vector2(0.012, WIRE_Y), Vector2(0.015, MESSENGER_Y)]:
		var left := Vector2(-wire.x, wire.y)
		wires.append([left, Vector2(0, wire.y + wire.x), Vector2(wire.x, wire.y), left])
	_add_ribbons(wires, Surfaces.coat("metal"), DARK_STEEL, from_m, to_m, shift)
	_add_sleepers(from_m, to_m, shift)
	_add_droppers(from_m, to_m, shift)


## 軌道兩旁的電纜溝，到機廠前面為止。
func _add_troughs(route: Route) -> void:
	var troughs: Array = []
	for x: float in [-3.45, OPPOSITE_X + 3.45]:
		troughs.append([Vector2(x - 0.2, -0.2), Vector2(x - 0.2, 0.1), Vector2(x + 0.2, 0.1), Vector2(x + 0.2, -0.2)])
	_add_ribbons(troughs, Surfaces.photo("concrete"), Color("c9c6c0"), -90.0, route.length_m + 90.0)


## 沿著軌道鋪一條帶子，section 是剖面，由左到右。
func add_ribbon(section: Array, material: Material, color: Color, from_m: float, to_m: float) -> void:
	_add_ribbons([section], material, color, from_m, to_m)


## 沿著軌道鋪長條，sections 是很多條剖面。貼圖座標是橫向距離和沿線距離。
func _add_ribbons(sections: Array, material: Material, color: Color, from_m: float, to_m: float, shift := Callable()) -> void:
	var start := from_m
	while start < to_m:
		var finish := minf(start + CHUNK_M, to_m)
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_color(color)
		var distance := start
		while distance < finish:
			var next := minf(distance + TrackGeometry.STEP_M, finish)
			var near := geometry.at(distance)
			var far := geometry.at(next)
			if shift.is_valid():
				near = near.translated_local(Vector3(shift.call(distance), 0, 0))
				far = far.translated_local(Vector3(shift.call(next), 0, 0))
			for section: Array in sections:
				for i in section.size() - 1:
					var a: Vector2 = section[i]
					var b: Vector2 = section[i + 1]
					var slope := (b - a).normalized()
					tool.set_normal(near.basis * Vector3(-slope.y, slope.x, 0))
					for corner: Array in [[a, 0], [b, 1], [b, 0], [a, 0], [a, 1], [b, 1]]:
						var point: Vector2 = corner[0]
						var is_far: bool = corner[1] == 1
						# 立著的面用高度當貼圖座標，才不會被拉長。
						tool.set_uv(Vector2(point.x if absf(slope.x) > 0.5 else point.y, (next if is_far else distance) - start))
						tool.add_vertex((far if is_far else near) * Vector3(point.x, point.y, 0))
			distance = next
		if material is ShaderMaterial or (material is StandardMaterial3D and material.normal_enabled):
			tool.generate_tangents()
		var node := MeshInstance3D.new()
		node.mesh = tool.commit()
		node.material_override = material
		node.visibility_range_end = Quality.view_m() + CHUNK_M
		add_child(node)
		start += CHUNK_M


func _add_sleepers(from_m: float, to_m: float, shift: Callable) -> void:
	var transforms := _spots_along(from_m, to_m, 0.7, 0.04, shift)
	var sleeper := MeshBatch.new()
	sleeper.block(Transform3D.IDENTITY, Vector3(2.0, 0.17, 0.26), Vector2(1.96, 0.2), Surfaces.photo("concrete"), Color("b9b2a8"))
	for side: float in [-RAIL_X, RAIL_X]:
		for edge: float in [-0.1, 0.1]:
			sleeper.box(Transform3D(Basis.IDENTITY, Vector3(side + edge, 0.1, 0)), Vector3(0.09, 0.05, 0.12), Surfaces.photo("rust"))
	add_copies(transforms, sleeper.to_mesh(), 220.0)


## 吊索和電車線之間的短吊線。
func _add_droppers(from_m: float, to_m: float, shift: Callable) -> void:
	var transforms := _spots_along(from_m, to_m, DROPPER_PITCH_M, (WIRE_Y + MESSENGER_Y) / 2.0, shift)
	var dropper := MeshBatch.new()
	dropper.box(Transform3D.IDENTITY, Vector3(0.018, MESSENGER_Y - WIRE_Y, 0.018), Surfaces.coat("metal"), DARK_STEEL)
	add_copies(transforms, dropper.to_mesh(), 220.0)


## 沿著一條軌道，每隔 pitch_m 一個位置。
func _spots_along(from_m: float, to_m: float, pitch_m: float, height: float, shift: Callable) -> Array[Transform3D]:
	var spots: Array[Transform3D] = []
	var distance := from_m
	while distance < to_m:
		spots.append(geometry.at(distance).translated_local(Vector3(shift.call(distance), height, 0)))
		distance += pitch_m
	return spots


## 變電所：把電力公司的電變成直流 1500 伏特，再送到電車線。
func _add_substation(distance: float) -> void:
	var frame := geometry.at(distance)
	_add_box(frame, Vector3(-19, 1.9, 0), Vector3(7, 5, 11), Surfaces.photo("concrete"), Color("d9d5cc"))
	_add_box(frame, Vector3(-19, 4.5, 0), Vector3(7.4, 0.25, 11.4), Surfaces.coat("paint"), POLE)
	_add_box(frame, Vector3(-15.45, 0.75, 2.5), Vector3(0.1, 2.6, 2.2), Surfaces.coat("metal"), POLE)
	for z: float in [-3.8, -1.6]:
		_add_box(frame, Vector3(-15.46, 2.4, z), Vector3(0.08, 1.0, 1.4), Surfaces.coat("metal"), DARK_STEEL)
	_add_box(frame, Vector3(-14.3, -0.45, 0), Vector3(8.6, 0.2, 14.0), Surfaces.photo("concrete"))
	for z: float in [-3.5, 0.0, 3.5]:
		_add_box(frame, Vector3(-12.5, 0.6, z), Vector3(1.4, 1.9, 1.7), Surfaces.coat("paint"), TRANSFORMER)
		# 散熱片。
		for k in 6:
			_add_box(frame, Vector3(-12.5, 0.6, z - 0.75 + k * 0.3), Vector3(1.9, 1.5, 0.06), Surfaces.coat("paint"), TRANSFORMER)
		for k: float in [-0.35, 0.35]:
			_batch.tube(frame.translated_local(Vector3(-12.5 + k, 1.95, z)), 0.09, 0.8, Surfaces.coat("gloss"), Color("7a4a38"), 8)
	_add_fence(frame, Vector3(-15.7, -0.4, -7), Vector3(-10.7, -0.4, -7))
	_add_fence(frame, Vector3(-15.7, -0.4, 7), Vector3(-10.7, -0.4, 7))
	_add_fence(frame, Vector3(-10.7, -0.4, -7), Vector3(-10.7, -0.4, 7))
	# 送電線從變電所拉到兩條電車線上方。
	_batch.tube(frame.translated_local(Vector3(-9.5, 3.2, 0)), 0.14, 7.4, Surfaces.photo("concrete"))
	_add_box(frame, Vector3((OPPOSITE_X - 12.5) / 2.0, 6.6, 0), Vector3(OPPOSITE_X + 12.5, 0.04, 0.04), Surfaces.coat("metal"), DARK_STEEL)
	_add_box(frame, Vector3(-12.5, 4.5, 0), Vector3(0.04, 4.2, 0.04), Surfaces.coat("metal"), DARK_STEEL)
	for x: float in [0.0, OPPOSITE_X]:
		_add_box(frame, Vector3(x, 6.3, 0), Vector3(0.03, 0.6, 0.03), Surfaces.coat("metal"), DARK_STEEL)
	_add_box(frame, Vector3(-15.3, 3.7, 0), Vector3(0.1, 0.9, 3.0), Surfaces.coat("paint"), SIGN_BLUE)
	var label_frame := frame.translated_local(Vector3(-15.23, 3.7, 0)).rotated_local(Vector3.UP, PI / 2.0)
	add_label(label_frame, Vector3.ZERO, "變電所", Color.WHITE, 0.62)


## 柱子加橫桿的圍籬。
func _add_fence(frame: Transform3D, from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	var turned := frame * Transform3D(Basis(Vector3.UP, atan2(to.x - from.x, to.z - from.z)), from)
	for y: float in [0.25, 0.65, 1.05, 1.45]:
		_add_box(turned, Vector3(0, y, length / 2.0), Vector3(0.03, 0.04, length), Surfaces.coat("metal"), POLE)
	var posts := maxi(1, roundi(length / 2.0))
	for i in posts + 1:
		_add_box(turned, Vector3(0, 0.75, i * length / posts), Vector3(0.06, 1.6, 0.06), Surfaces.coat("metal"), POLE)


## 水泥電線杆，橫桿伸到兩條軌道上方，用礙子吊住電車線。
func _add_poles(route: Route) -> void:
	var masts: Array[Transform3D] = []
	var arms: Array[Transform3D] = []
	var hangers: Array[Transform3D] = []
	# 車庫裡的電車線吊在屋架上，不用電線杆。
	var distance := -Yard.SHED_M + 10.0
	while distance < route.length_m + Yard.SHED_M - 4.0:
		# 隧道裡的電車線吊在頂上。
		if route.is_in_tunnel(distance):
			distance += 45.0
			continue
		var frame := geometry.at(distance)
		var x := MAST_X
		for station: Dictionary in route.stations:
			var ahead: float = distance - station["position_m"]
			if ahead > -PLATFORM_LENGTH_M and ahead < 20.0:
				x = STATION_MAST_X
		masts.append(frame.translated_local(Vector3(x, 3.3, 0)))
		arms.append(frame.translated_local(Vector3(x / 2.0 - 0.2, 6.55, 0)).scaled_local(Vector3(x + 0.4, 1, 1)))
		for wire: float in [0.0, OPPOSITE_X]:
			hangers.append(frame.translated_local(Vector3(wire, 0, 0)))
		distance += 45.0
	var mast := MeshBatch.new()
	mast.tube(Transform3D.IDENTITY, 0.15, 8.0, Surfaces.photo("concrete"), PLAIN, 10)
	var arm := MeshBatch.new()
	for y: float in [0.0, 0.42]:
		arm.box(Transform3D(Basis.IDENTITY, Vector3(0, y, 0)), Vector3(1, 0.07, 0.07), Surfaces.coat("metal"), POLE)
	for i in 10:
		arm.box(Transform3D(Basis.IDENTITY, Vector3(-0.45 + i * 0.1, 0.21, 0)), Vector3(0.006, 0.42, 0.04), Surfaces.coat("metal"), POLE)
	var hanger := MeshBatch.new()
	hanger.tube(Transform3D(Basis.IDENTITY, Vector3(0, 6.3, 0)), 0.07, 0.42, Surfaces.coat("gloss"), Color("d8d4c8"), 8)
	hanger.box(Transform3D(Basis(Vector3.BACK, 0.12), Vector3(0.45, 5.62, 0)), Vector3(0.95, 0.04, 0.04), Surfaces.coat("metal"), POLE)
	hanger.box(Transform3D(Basis.IDENTITY, Vector3(0.92, 6.1, 0)), Vector3(0.05, 0.95, 0.05), Surfaces.coat("metal"), POLE)
	add_copies(masts, mast.to_mesh(), Quality.view_m())
	add_copies(arms, arm.to_mesh(), Quality.view_m())
	add_copies(hangers, hanger.to_mesh(), 250.0)


func _add_scenery(route: Route) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 20261226
	var trees: Array = [[], [], [], []]
	# 有街道建築的素材就用，沒有時用下面的簡單房子。
	var buildings: TownBuildings = TownBuildings.new() if TownBuildings.is_installed() else null
	if buildings != null:
		buildings.plan(self, route, _lights_on)
		buildings.build()
	var distance := TrackGeometry.START_M
	while distance < geometry.end_m:
		for side: float in [-1.0, 1.0]:
			if _is_reserved(route, distance):
				continue
			var here := distance + random.randf_range(-4.0, 4.0)
			var frame := geometry.at(here)
			var town := town_density(route, distance)
			var clear := 9.0 if _is_in_yard(route, distance) else 0.0
			if random.randf() < town:
				if buildings == null:
					_add_building(frame, side, town, random)
				if random.randf() < 0.5 and clear == 0.0:
					_plant(trees[random.randi_range(0, 1)], here, side, random.randf_range(13, 17), random)
			else:
				for i in random.randi_range(2, 4):
					var kind := random.randi_range(0, 3)
					var away := random.randf_range(14 + clear, 70)
					if side < 0.0 and _has_side_road() and _is_on_side_road(away, random):
						continue
					var spot := distance + random.randf_range(-8, 8)
					if buildings != null and buildings.is_taken(side, spot, away + (OPPOSITE_X if side > 0.0 else 0.0)):
						continue
					_plant(trees[kind], spot, side, away, random)
		distance += 14.0
	for kind in trees.size():
		var typed: Array[Transform3D] = []
		typed.assign(trees[kind])
		add_copies(typed, _make_plant("trees.png", kind, 4, Vector2(1, 1), 0.0), Quality.view_m())
	if not Quality.has_shadows():
		_add_tree_shade(trees)


## 左邊的馬路上不種樹；馬路和鐵路中間只留幾棵，才看得到路上的車。
func _is_on_side_road(away: float, random: RandomNumberGenerator) -> bool:
	var from_center := away + SideRoad.CENTER_X
	return absf(from_center) < 6.5 or (from_center < 0.0 and random.randf() < 0.75)


## 右側還有對向軌道，要多退後一點。海裡不種樹。
func _plant(trees: Array, distance: float, side: float, away: float, random: RandomNumberGenerator) -> void:
	var height := random.randf_range(4.5, 9.0)
	var turn := random.randf_range(0, TAU)
	var x := side * away + (OPPOSITE_X if side > 0.0 else 0.0)
	if _is_dry(distance, x):
		trees.append(geometry.at(distance).translated_local(Vector3(x, GROUND_Y - 0.1 + _rise(distance, x), 0)).rotated_local(Vector3.UP, turn).scaled_local(Vector3(height, height, height)))


## 透明的植物卡片：兩片交叉，底部在原點，高 1 公尺。columns 是圖上並排幾株。
func _make_plant(file: String, column: int, columns: int, size: Vector2, lean: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for turn: float in [0.0, PI / 2.0]:
		var across := Vector3(cos(turn), 0, sin(turn)) * size.x / 2.0
		var out := Vector3(-sin(turn), 0, cos(turn)) * lean
		for i: int in [0, 1, 2, 0, 2, 3]:
			var is_right := i == 1 or i == 2
			var is_top := i >= 2
			# 樹葉受光很平均，所以法線大致朝上。
			tool.set_normal((Vector3.UP + across * (1.0 if is_right else -1.0)).normalized())
			tool.set_uv(Vector2((column + (0.995 if is_right else 0.005)) / columns, 0.0 if is_top else 1.0))
			tool.set_color(Color.WHITE if is_top else Color("b8b8b0"))
			tool.add_vertex(across * (1.0 if is_right else -1.0) + (Vector3.UP * size.y + out if is_top else Vector3.ZERO))
	var mesh := tool.commit()
	mesh.surface_set_material(0, Surfaces.leaves(file))
	return mesh


## 沒有開影子時，樹下放一塊暗色，樹才不會像浮在地上。
func _add_tree_shade(trees: Array) -> void:
	var places: Array[Transform3D] = []
	for kind: Array in trees:
		for tree: Transform3D in kind:
			places.append(tree.translated_local(Vector3(0, 0.03, 0)))
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(0.95, 0.95)
	var fade := Gradient.new()
	fade.colors = [Color(0, 0, 0, 0.55), Color(0, 0, 0, 0)]
	var spot := GradientTexture2D.new()
	spot.gradient = fade
	spot.width = 64
	spot.height = 64
	spot.fill = GradientTexture2D.FILL_RADIAL
	spot.fill_from = Vector2(0.5, 0.5)
	spot.fill_to = Vector2(1.0, 0.5)
	var material := StandardMaterial3D.new()
	material.albedo_texture = spot
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = material
	add_copies(places, mesh, Quality.view_m() * 0.5)


## 軌道旁的雜草，只有標準以上的畫質才有。
func _add_weeds(route: Route) -> void:
	if Quality.weeds_m() <= 0.0:
		return
	var random := RandomNumberGenerator.new()
	random.seed = 77
	var places: Array = [[], []]
	var distance := TrackGeometry.START_M
	while distance < geometry.end_m:
		distance += random.randf_range(0.6, 2.4)
		if _is_reserved(route, distance) or _is_at_platform(route, distance) or _is_in_yard(route, distance):
			continue
		var side := -1.0 if random.randf() < 0.5 else 1.0
		var away := random.randf_range(5.6, 12.0)
		var height := random.randf_range(0.35, 1.0)
		var x := -away if side < 0.0 else OPPOSITE_X + away
		if route.is_in_tunnel(distance) or not _is_dry(distance, x):
			continue
		places[random.randi_range(0, 1)].append(geometry.at(distance).translated_local(Vector3(x, GROUND_Y - 0.02 + _rise(distance, x), 0)).rotated_local(Vector3.UP, random.randf_range(0, TAU)).scaled_local(Vector3(height, height, height)))
	for kind in places.size():
		var typed: Array[Transform3D] = []
		typed.assign(places[kind])
		add_copies(typed, _make_plant("weeds.png", kind, 2, Vector2(1.1, 1.0), 0.1), Quality.weeds_m(), 50.0)


func _is_at_platform(route: Route, distance: float) -> bool:
	for station: Dictionary in route.stations:
		var ahead: float = distance - station["position_m"]
		if ahead > -PLATFORM_LENGTH_M and ahead < 15.0:
			return true
	return false


## 離車站近的地方多是公寓和辦公大樓，遠的地方多是兩層樓的住家。
func _add_building(frame: Transform3D, side: float, town: float, random: RandomNumberGenerator) -> void:
	var is_house := random.randf() > town * 0.75
	var bays := Vector2i(random.randi_range(2, 3), random.randi_range(2, 4)) if is_house else Vector2i(random.randi_range(3, 5), random.randi_range(3, 4))
	var storeys := 2 if is_house else random.randi_range(3, 7)
	var picture: String = (["facade_house", "facade_house_b"] if is_house else ["facade_flat", "facade_office", "facade_old"])[random.randi_range(0, 1 if is_house else 2)]
	var size := Vector3(bays.x * BAY_M, storeys * STOREY_M, bays.y * BAY_M)
	var away := random.randf_range(19, 34) if is_house else random.randf_range(24, 58)
	# 左邊的房子蓋在馬路另一側。
	var x := side * (away + size.x / 2.0 - 4.0) + (OPPOSITE_X if side > 0.0 else -HOUSE_BACK_M)
	var place := frame.translated_local(Vector3(x, GROUND_Y - 0.1, 0))
	var tint: Color = WALL_TINTS[random.randi_range(0, WALL_TINTS.size() - 1)]
	_add_walls(place, size, bays, storeys, Surfaces.picture(picture, 0.85, 0.0, _lights_on), tint, random)
	var top := place.translated_local(Vector3(0, size.y, 0))
	if is_house:
		_add_gable_roof(top, size, ROOF_COLORS[random.randi_range(0, ROOF_COLORS.size() - 1)], tint, random.randf() < 0.5)
	else:
		_add_flat_roof(top, size, random)
	# 房子周圍的水泥地。
	_add_box(place, Vector3(0, 0.08, 0), Vector3(size.x + 1.6, 0.16, size.z + 1.6), Surfaces.photo("concrete"), Color("bdbab4"))


## 街道建築周圍的水泥地。
func add_yard(place: Transform3D, size: Vector2) -> void:
	_add_box(place, Vector3(0, 0.03, 0), Vector3(size.x, 0.16, size.y), Surfaces.photo("concrete"), Color("bdbab4"))


func _add_walls(place: Transform3D, size: Vector3, bays: Vector2i, storeys: int, material: Material, tint: Color, random: RandomNumberGenerator) -> void:
	var half := Vector3(size.x, 0, size.z) / 2.0
	var corners := [Vector3(-half.x, 0, half.z), Vector3(half.x, 0, half.z), Vector3(half.x, 0, -half.z), Vector3(-half.x, 0, -half.z)]
	for i in 4:
		var count := bays.x if i % 2 == 0 else bays.y
		var left: Vector3 = corners[i]
		var right: Vector3 = corners[(i + 1) % 4]
		var up := Vector3(0, size.y, 0)
		var uv := Rect2(random.randi_range(0, 3) / PICTURE_CELLS, -storeys / PICTURE_CELLS, count / PICTURE_CELLS, storeys / PICTURE_CELLS)
		_batch.panel(place, [left, right, right + up, left + up], material, tint, uv)


## 平屋頂：女兒牆、水塔、冷氣和樓梯間。
func _add_flat_roof(top: Transform3D, size: Vector3, random: RandomNumberGenerator) -> void:
	var concrete := Surfaces.photo("concrete")
	_add_box(top, Vector3(0, 0.05, 0), Vector3(size.x, 0.1, size.z), concrete, Color("a8a6a0"))
	for side: float in [-1.0, 1.0]:
		_add_box(top, Vector3(side * (size.x / 2.0 - 0.1), 0.4, 0), Vector3(0.24, 0.9, size.z + 0.08), concrete, Color("cfccc4"))
		_add_box(top, Vector3(0, 0.4, side * (size.z / 2.0 - 0.1)), Vector3(size.x + 0.08, 0.9, 0.24), concrete, Color("cfccc4"))
	_add_box(top, Vector3(size.x * 0.2, 1.3, -size.z * 0.18), Vector3(2.8, 2.6, 3.0), concrete, Color("c5c2ba"))
	if random.randf() < 0.6:
		_batch.tube(top.translated_local(Vector3(-size.x * 0.22, 1.9, size.z * 0.15)), 0.95, 1.9, Surfaces.coat("paint"), Color("d5dade"), 14)
		_add_box(top, Vector3(-size.x * 0.22, 0.5, size.z * 0.15), Vector3(1.6, 0.9, 1.6), Surfaces.coat("metal"), POLE)
	for i in random.randi_range(1, 4):
		_add_box(top, Vector3(-size.x * 0.3 + i * 1.3, 0.5, size.z * 0.33), Vector3(0.9, 0.8, 0.4), Surfaces.coat("paint"), Color("d9d9d4"))


## 斜屋頂，兩端的三角牆用油漆。
func _add_gable_roof(top: Transform3D, size: Vector3, color: Color, wall: Color, turned: bool) -> void:
	var frame := top.rotated_local(Vector3.UP, PI / 2.0) if turned else top
	var span := Vector2(size.z, size.x) if turned else Vector2(size.x, size.z)
	var rise := span.x * 0.26
	var out := 0.55
	var drop := rise * out / (span.x / 2.0)
	var tiles := Surfaces.photo("roof_tile")
	var ridge := Vector3(0, rise + 0.12, 0)
	var length := span.y / 2.0 + out
	for side: float in [-1.0, 1.0]:
		var eave := Vector3(side * (span.x / 2.0 + out), 0.12 - drop, 0)
		var near := Vector3(0, 0, side * length)
		_batch.panel(frame, [eave + near, eave - near, ridge - near, ridge + near], tiles, color)
		# 屋簷下面。
		_batch.panel(frame, [eave - near - Vector3(0, 0.14, 0), eave + near - Vector3(0, 0.14, 0), ridge + near - Vector3(0, 0.14, 0), ridge - near - Vector3(0, 0.14, 0)], Surfaces.coat("paint"), Color("d6d0c4"))
		_batch.panel(frame, [eave + near - Vector3(0, 0.14, 0), eave - near - Vector3(0, 0.14, 0), eave - near, eave + near], Surfaces.coat("paint"), Color("e4e0d6"))
		var end := Vector3(0, 0, side * span.y / 2.0)
		var left := Vector3(-side * span.x / 2.0, 0, 0)
		_batch.panel(frame, [end + left, end - left, end + Vector3(0, rise, 0), end + Vector3(0, rise, 0)], Surfaces.coat("paint"), wall.darkened(0.18))
		for edge: float in [-1.0, 1.0]:
			var low := Vector3(edge * (span.x / 2.0 + out), 0.05 - drop, side * length)
			var high := Vector3(0, rise + 0.05, side * length)
			var middle := (low + high) / 2.0
			var board := Transform3D(Basis(Vector3.BACK, atan2(high.y - low.y, high.x - low.x)), middle)
			_batch.box(frame * board, Vector3(low.distance_to(high), 0.2, 0.05), Surfaces.coat("paint"), Color("e4e0d6"))


## 車站附近房子多，兩站之間以樹木為主。
func town_density(route: Route, distance: float) -> float:
	if route.scenery == "city":
		return CITY_TOWN
	var nearest := INF
	for station: Dictionary in route.stations:
		nearest = minf(nearest, absf(distance - station["position_m"]))
	if route.scenery == "coast":
		return clampf(1.0 - nearest / 420.0, 0.0, 0.8)
	return clampf(1.0 - nearest / 700.0, 0.12, 0.85)


## 兩側月台完全對稱：左側給本線，右側給對向列車。
func _add_station(station: Dictionary) -> void:
	var stop: float = station["position_m"]
	for side: float in [-1.0, 1.0]:
		_add_platform(stop, station, side)
	# 停車位置牌立在左側月台邊，和開門的方向同一側；放在停車位置前方，停準時駕駛還看得到。
	var frame := geometry.at(stop + 9.0)
	_batch.tube(frame.translated_local(Vector3(STOP_SIGN_X, PLATFORM_TOP + 0.5, 0)), 0.045, 1.0, Surfaces.coat("metal"), POLE, 8)
	_add_box(frame, Vector3(STOP_SIGN_X, PLATFORM_TOP + 1.3, 0), Vector3(0.9, 0.9, 0.06), Surfaces.coat("paint"), STOP_ORANGE)
	add_label(frame, Vector3(STOP_SIGN_X, PLATFORM_TOP + 1.3, 0.06), "停", Color.WHITE, 0.62)


## 離本線中心的橫向位置：左側月台直接取負，右側月台從對向軌道算起。
func _platform_x(side: float, distance: float) -> float:
	return -distance if side < 0.0 else OPPOSITE_X + distance


func _add_platform(stop: float, station: Dictionary, side: float) -> void:
	var concrete := Surfaces.photo("concrete")
	var paving := Surfaces.photo("asphalt")
	var metal := Surfaces.coat("metal")
	# 月台分成短段，彎道旁也能貼合軌道。
	var segment := 10.0
	var offset := -PLATFORM_LENGTH_M + 10.0
	while offset < 10.0:
		var frame := geometry.at(stop + offset + segment / 2.0)
		_add_box(frame, Vector3(_platform_x(side, 4.05), PLATFORM_TOP / 2.0 - 0.35, 0), Vector3(4.1, PLATFORM_TOP + 0.3, segment), concrete, Color("9c9a95"))
		_add_box(frame, Vector3(_platform_x(side, 3.9), PLATFORM_TOP - 0.1, 0), Vector3(4.4, 0.2, segment), concrete, Color("d4d1ca"))
		_add_box(frame, Vector3(_platform_x(side, 4.35), PLATFORM_TOP + 0.005, 0), Vector3(3.3, 0.01, segment), paving, Color("ece8e0"))
		_add_box(frame, Vector3(_platform_x(side, 1.8), PLATFORM_TOP + 0.005, 0), Vector3(0.12, 0.012, segment), Surfaces.coat("paint"), Color("e9e9e4"))
		_add_box(frame, Vector3(_platform_x(side, 2.55), PLATFORM_TOP + 0.012, 0), Vector3(0.3, 0.02, segment), Surfaces.photo("tactile"))
		_add_fence(frame, Vector3(_platform_x(side, 6.05), PLATFORM_TOP - 0.1, -segment / 2.0), Vector3(_platform_x(side, 6.05), PLATFORM_TOP - 0.1, segment / 2.0))
		if offset >= -70.0 and offset < -10.0:
			_add_canopy(frame, side, segment)
		offset += segment
	for spot: float in [-65.0, -45.5, -25.0]:
		_add_bench(geometry.at(stop + spot), side)
	_add_vending(geometry.at(stop - 34.0), side)
	var x := _platform_x(side, 5.2)
	for board: float in [-80.0, -45.0, 9.0]:
		var frame := geometry.at(stop + board)
		_add_box(frame, Vector3(x, 2.9, 0), Vector3(2.0, 0.9, 0.08), Surfaces.coat("paint"), Color("f4f4f0"))
		_add_box(frame, Vector3(x, 2.62, 0), Vector3(2.01, 0.13, 0.09), Surfaces.coat("paint"), Color("1e7a6e"))
		# 正反兩面都有站名，兩個方向的列車都看得到。
		for face: Transform3D in [frame.translated_local(Vector3(x, 2.9, 0)), frame.translated_local(Vector3(x, 2.9, 0)).rotated_local(Vector3.UP, PI)]:
			add_label(face, Vector3(0, 0.225, 0.06), station["name"], SIGN_BLUE, 0.4)
			add_label(face, Vector3(-0.5, -0.085, 0.06), station["kana"], SIGN_BLUE, 0.17)
			add_label(face, Vector3(0.42, -0.085, 0.06), station["roman"], SIGN_BLUE, 0.19)
		for leg: float in [-0.92, 0.92]:
			_add_box(frame, Vector3(x + leg, 2.35, 0), Vector3(0.07, 2.0, 0.07), metal, POLE)
	if _lights_on:
		_add_platform_lamps(stop, side)


## 月台的遮雨棚：H 型鋼柱、橫樑和浪板屋頂。
func _add_canopy(frame: Transform3D, side: float, segment: float) -> void:
	var metal := Surfaces.coat("metal")
	var out := -side
	var x := _platform_x(side, 4.2)
	var roof := frame * Transform3D(Basis(Vector3.BACK, -out * 0.05), Vector3(x, 4.72, 0))
	_batch.box(roof, Vector3(3.9, 0.06, segment), metal, Color("8f979c"))
	_batch.box(roof.translated_local(Vector3(0, -0.05, 0)), Vector3(3.8, 0.03, segment), Surfaces.coat("paint"), Color("e6e6e0"))
	for k in 13:
		_batch.box(roof.translated_local(Vector3(-1.8 + k * 0.3, 0.05, 0)), Vector3(0.09, 0.06, segment), metal, Color("80888d"))
	_batch.box(roof.translated_local(Vector3(out * 1.95, 0, 0)), Vector3(0.05, 0.28, segment), Surfaces.coat("paint"), Color("1e7a6e"))
	_batch.box(roof.translated_local(Vector3(0, -0.17, 0)), Vector3(3.6, 0.2, 0.12), Surfaces.coat("paint"), Color("cfd6d6"))
	var post := Vector3(_platform_x(side, 5.4), 3.0, 0)
	_add_box(frame, post, Vector3(0.05, 3.4, 0.2), Surfaces.coat("paint"), Color("cfd6d6"))
	for z: float in [-0.1, 0.1]:
		_add_box(frame, post + Vector3(0, 0, z), Vector3(0.2, 3.4, 0.03), Surfaces.coat("paint"), Color("cfd6d6"))
	_add_box(frame, Vector3(post.x, PLATFORM_TOP + 0.5, 0), Vector3(0.22, 0.12, 0.25), Surfaces.coat("paint"), SAFETY_YELLOW)


func _add_bench(frame: Transform3D, side: float) -> void:
	var x := _platform_x(side, 5.65)
	for i in 4:
		var z := (i - 1.5) * 0.52
		_add_box(frame, Vector3(x, PLATFORM_TOP + 0.43, z), Vector3(0.42, 0.05, 0.46), Surfaces.coat("gloss"), BENCH)
		_add_box(frame, Vector3(x + side * 0.22, PLATFORM_TOP + 0.67, z), Vector3(0.05, 0.42, 0.46), Surfaces.coat("gloss"), BENCH)
	for z: float in [-0.8, 0.8]:
		_add_box(frame, Vector3(x, PLATFORM_TOP + 0.2, z), Vector3(0.36, 0.42, 0.05), Surfaces.coat("metal"), POLE)


## 自動販賣機，天黑時會亮。
func _add_vending(frame: Transform3D, side: float) -> void:
	for i in 2:
		var place := frame.translated_local(Vector3(_platform_x(side, 5.62), PLATFORM_TOP + 0.92, i * 1.05)).rotated_local(Vector3.UP, -side * PI / 2.0)
		_batch.box(place, Vector3(1.0, 1.83, 0.7), Surfaces.coat("paint"), Color("c0282c") if i == 0 else Color("e8e8e4"))
		var front := [Vector3(-0.48, -0.88, 0.355), Vector3(0.48, -0.88, 0.355), Vector3(0.48, 0.9, 0.355), Vector3(-0.48, 0.9, 0.355)]
		var picture := Surfaces.picture("vending", 0.3)
		_batch.panel(place, front, Surfaces.vending_lit() if _lights_on else picture, PLAIN if i == 0 else Color("c8d8ff"), Rect2(0, 0, 1, 1))


func _add_platform_lamps(stop: float, side: float) -> void:
	for offset: float in [-65.0, -55.0, -45.0, -35.0, -25.0, -15.0]:
		_add_box(geometry.at(stop + offset), Vector3(_platform_x(side, 3.7), 4.48, 0), Vector3(0.16, 0.06, 4.0), Surfaces.glow(), LAMP_LIGHT)
	# 真正的光源比較耗效能，每側只放一盞。
	var lamp := OmniLight3D.new()
	lamp.light_color = LAMP_LIGHT
	lamp.light_energy = 1.8
	lamp.omni_range = 32.0
	lamp.transform = geometry.at(stop - 40.0).translated_local(Vector3(_platform_x(side, 3.4), 4.0, 0))
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 250.0
	add_child(lamp)


func _add_sign(distance: float, text: String, board: Color, ink: Color) -> void:
	var frame := geometry.at(distance)
	_batch.tube(frame.translated_local(Vector3(2.2, 1.0, 0)), 0.045, 2.0, Surfaces.coat("metal"), POLE, 8)
	_add_box(frame, Vector3(2.2, 2.3, 0), Vector3(0.9, 0.9, 0.05), Surfaces.coat("paint"), board)
	add_label(frame, Vector3(2.2, 2.3, 0.05), text, ink, 0.62 if text.length() < 3 else 0.42)


func add_label(frame: Transform3D, offset: Vector3, text: String, color: Color, height: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.font = FONT
	label.font_size = 96
	label.outline_size = 0
	label.pixel_size = height / 96.0
	label.modulate = color
	label.shaded = true
	label.visibility_range_end = Quality.view_m() * 0.6
	label.transform = frame.translated_local(offset)
	add_child(label)


func _add_box(frame: Transform3D, offset: Vector3, size: Vector3, material: Material, color := PLAIN) -> void:
	_batch.box(frame.translated_local(offset), size, material, color)


## 大量相同的東西分段合併繪製，太遠的段落不畫，減輕手機負擔。
func add_copies(transforms: Array[Transform3D], mesh: Mesh, view_m: float, chunk_m := CHUNK_M) -> void:
	var chunks := {}
	for item in transforms:
		var key := Vector2i((Vector2(item.origin.x, item.origin.z) / chunk_m).floor())
		if not chunks.has(key):
			chunks[key] = []
		chunks[key].append(item)
	for key: Vector2i in chunks:
		var center := Vector3((key.x + 0.5) * chunk_m, 0, (key.y + 0.5) * chunk_m)
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = mesh
		multimesh.instance_count = chunks[key].size()
		for i in multimesh.instance_count:
			var item: Transform3D = chunks[key][i]
			item.origin -= center
			multimesh.set_instance_transform(i, item)
		var node := MultiMeshInstance3D.new()
		node.multimesh = multimesh
		node.position = center
		node.visibility_range_end = view_m + chunk_m
		add_child(node)
