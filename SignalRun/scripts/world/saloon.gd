class_name Saloon
extends Node3D
## 最前面那節車廂的內部：座椅、吊環、車門、車窗、路線圖和乘客。
## 原點在車廂中心的軌道面上，-Z 是行駛方向。只有「車廂內」視角看得到。

const LAYER := 4

const FLOOR_MARK := Color("e2b93b")
const DOOR := Color("cdd4d6")
const SEAT_BASE := Color("5a6168")
const METAL := Color("b9c1c7")
const FRAME := Color("4a5259")
const LAMP := Color("fffbee")
const SCREEN := Color("14181d")
const SCREEN_TEXT := Color("ffb347")
const INK := Color("20242a")
const PAPER := Color("faf7ec")
const RUBBER := Color("1d2023")
const ORANGE := Color("e27b2c")
## 廣告貼圖上有 4 欄 2 列，每張 2:1。
const ADS := Vector2i(4, 2)

const FLOOR_Y := 1.15
const CEILING_Y := 3.55
const HALF_WIDTH := 1.36
const HALF_LENGTH := 9.6
const SILL_Y := 1.98
const WINDOW_TOP := 2.9
const DOOR_TOP := 3.05
const DOOR_HALF := FrontTrainModel.DOOR_LEAF_M
const SEAT_Y := FLOOR_Y + 0.43
const SEAT_DEPTH := 0.5
const SEAT_PITCH_M := 0.56
const STRAP_X := 0.72
const STRAP_Y := 3.12
const STRAP_PITCH_M := 0.42
## 站著的乘客不擋在中間走道。
const STANDING_X := 0.62

var _batch := MeshBatch.new()
## 窗外側的水滴。
var _rain: RainGlass
var _rain_batch := MeshBatch.new()
var _wet_panes: Array[MeshInstance3D] = []
var _leaves: Array[Array] = []
var _people: Array[MeshInstance3D] = []
var _screens: Array[Label3D] = []
var _shown_count := -1


## rain 是和駕駛室共用的玻璃雨滴。
func build(route: Route, rain: RainGlass) -> void:
	_rain = rain
	_add_shell()
	for side: float in [-1.0, 1.0]:
		_add_side(side)
	_add_ends()
	_add_ceiling_fittings()
	_batch.commit(self, 0.0)
	_add_wet_pane(self, _rain_batch)
	_add_straps()
	_add_doors()
	_add_signs(route)
	_add_people()
	if RunConditions.lights_on():
		_add_lamp()
	for node: VisualInstance3D in find_children("*", "VisualInstance3D", true, false):
		node.layers = 1 << (LAYER - 1)


## load_count 是整列車的人數，這裡只畫一節車廂的份。
## 沒下雨時不用畫窗上的水滴。
func show_wet(is_wet: bool) -> void:
	for pane in _wet_panes:
		pane.visible = is_wet


func _add_wet_pane(parent: Node3D, batch: MeshBatch) -> void:
	var pane := MeshInstance3D.new()
	pane.mesh = batch.to_mesh()
	parent.add_child(pane)
	_wet_panes.append(pane)


func update_from(load_count: int, opening: float, next_name: String) -> void:
	for leaf in _leaves:
		leaf[0].position.z = leaf[1] + leaf[2] * opening * DOOR_HALF * 0.95
	var count := mini(_people.size(), ceili(float(load_count) / FrontTrainModel.CARS))
	if count != _shown_count:
		_shown_count = count
		for i in _people.size():
			_people[i].visible = i < count
	for screen in _screens:
		screen.text = "下一站　%s" % next_name


func _add_shell() -> void:
	# 地板和天花板的圖剛好是一個車寬，靠邊的陰影也畫在圖上。
	var tiles := HALF_LENGTH / HALF_WIDTH
	var floor_place := [Vector3(-HALF_WIDTH, FLOOR_Y, HALF_LENGTH), Vector3(HALF_WIDTH, FLOOR_Y, HALF_LENGTH), Vector3(HALF_WIDTH, FLOOR_Y, -HALF_LENGTH), Vector3(-HALF_WIDTH, FLOOR_Y, -HALF_LENGTH)]
	_picture(floor_place, "in_floor.jpg", Rect2(0, 0, 1, tiles), 0.38)
	var ceiling_place := [Vector3(-HALF_WIDTH, CEILING_Y, -HALF_LENGTH), Vector3(HALF_WIDTH, CEILING_Y, -HALF_LENGTH), Vector3(HALF_WIDTH, CEILING_Y, HALF_LENGTH), Vector3(-HALF_WIDTH, CEILING_Y, HALF_LENGTH)]
	_picture(ceiling_place, "in_ceiling.jpg", Rect2(0, 0, 1, tiles), 0.8)
	for side: float in [-1.0, 1.0]:
		# 一節一節的燈管，外面有金屬框。
		_box(Vector3(side * 0.45, CEILING_Y - 0.02, 0), Vector3(0.27, 0.04, HALF_LENGTH * 2.0 - 0.7), METAL, false, "metal")
		for i in 14:
			_box(Vector3(side * 0.45, CEILING_Y - 0.032, (i - 6.5) * 1.34), Vector3(0.2, 0.03, 1.27), LAMP, true)
		for spot: float in FrontTrainModel.DOOR_SPOTS:
			_box(Vector3(side * (HALF_WIDTH - 0.13), FLOOR_Y + 0.005, spot), Vector3(0.14, 0.01, DOOR_HALF * 2.0), FLOOR_MARK)


## 一側的牆：車門之間是車窗和長椅。
func _add_side(side: float) -> void:
	var x := side * HALF_WIDTH
	_wall(Vector3(x, (DOOR_TOP + CEILING_Y) / 2.0, 0), Vector3(0.08, CEILING_Y - DOOR_TOP, HALF_LENGTH * 2.0))
	var edges: Array[float] = [-HALF_LENGTH]
	for spot: float in FrontTrainModel.DOOR_SPOTS:
		edges.append_array([spot - DOOR_HALF, spot + DOOR_HALF])
	edges.append(HALF_LENGTH)
	for i in range(0, edges.size(), 2):
		_add_bay(x, side, edges[i], edges[i + 1])
	# 車門周圍的橡膠邊和不鏽鋼門框。
	for spot: float in FrontTrainModel.DOOR_SPOTS:
		for way: float in [-1.0, 1.0]:
			_box(Vector3(x - side * 0.045, (FLOOR_Y + DOOR_TOP) / 2.0, spot + way * (DOOR_HALF + 0.015)), Vector3(0.012, DOOR_TOP - FLOOR_Y, 0.03), RUBBER, false, "matte")
			_steel(Vector3(x - side * 0.043, (FLOOR_Y + DOOR_TOP) / 2.0, spot + way * (DOOR_HALF + 0.07)), Vector3(0.012, DOOR_TOP - FLOOR_Y, 0.08))
		_steel(Vector3(x - side * 0.043, DOOR_TOP + 0.03, spot), Vector3(0.012, 0.06, DOOR_HALF * 2.0 + 0.22))


func _add_bay(x: float, side: float, from: float, to: float) -> void:
	var middle := (from + to) / 2.0
	var length := to - from
	_wall(Vector3(x, (FLOOR_Y + SILL_Y) / 2.0, middle), Vector3(0.08, SILL_Y - FLOOR_Y, length))
	_wall(Vector3(x, (WINDOW_TOP + DOOR_TOP) / 2.0, middle), Vector3(0.08, DOOR_TOP - WINDOW_TOP, length))
	var height := WINDOW_TOP - SILL_Y
	var center_y := (WINDOW_TOP + SILL_Y) / 2.0
	var posts: Array[float] = [from + 0.17, to - 0.17]
	for z in posts:
		_wall(Vector3(x, center_y, z), Vector3(0.08, height, 0.34))
	var panes: Array[Vector2] = [Vector2(from + 0.34, to - 0.34)]
	if length > 4.0:
		_wall(Vector3(x, center_y, middle), Vector3(0.08, height, 0.12))
		panes = [Vector2(from + 0.34, middle - 0.06), Vector2(middle + 0.06, to - 0.34)]
	for pane in panes:
		_add_window(x, side, pane.x, pane.y)
	# 長椅：一人一格，椅墊前緣是圓的，椅背略往後靠。
	var seat_length := length - 0.34
	var seats := floori(seat_length / SEAT_PITCH_M)
	for i in seats:
		_add_seat(x, side, from + 0.17 + (i + 0.5) * seat_length / seats, seat_length / seats)
	_steel(Vector3(x - side * 0.2, (FLOOR_Y + SEAT_Y) / 2.0 - 0.06, middle), Vector3(0.24, SEAT_Y - FLOOR_Y - 0.12, seat_length))
	# 椅子下面的暖氣出風口。
	for k in 5:
		_box(Vector3(x - side * 0.323, FLOOR_Y + 0.08 + k * 0.035, middle), Vector3(0.006, 0.014, seat_length - 0.3), RUBBER, false, "matte")
	var seat_x := x - side * (SEAT_DEPTH / 2.0 + 0.04)
	for z: float in [from + 0.13, to - 0.13]:
		_wall(Vector3(seat_x, SEAT_Y + 0.14, z), Vector3(SEAT_DEPTH, 0.8, 0.035))
		_steel(Vector3(seat_x, SEAT_Y + 0.55, z), Vector3(SEAT_DEPTH + 0.01, 0.025, 0.045))
		var pole := Transform3D(Basis.IDENTITY, Vector3(x - side * (SEAT_DEPTH + 0.06), (FLOOR_Y + CEILING_Y) / 2.0, z))
		_batch.tube(pole, 0.017, CEILING_Y - FLOOR_Y, Surfaces.inside(METAL, "steel", _self_light()))
	# 行李架。
	var bar := Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO)
	for k in 5:
		bar.origin = Vector3(x - side * (0.08 + k * 0.08), WINDOW_TOP + 0.09, middle)
		_batch.tube(bar, 0.011 if k < 4 else 0.018, seat_length, Surfaces.inside(METAL, "steel", _self_light()), Color.WHITE, 8)
	for z: float in [from + 0.2, middle, to - 0.2]:
		_box(Vector3(x - side * 0.22, WINDOW_TOP + 0.07, z), Vector3(0.38, 0.03, 0.03), METAL, false, "metal")
	# 行李架上方的廣告。
	var count := maxi(1, floori(length / 1.1))
	for i in count:
		var z := middle + (i - (count - 1) / 2.0) * 0.98
		_add_poster(Transform3D(Basis(Vector3.UP, -side * PI / 2.0), Vector3(x - side * 0.05, 3.3, z)), Vector2(0.84, 0.42), i * 3 + roundi(absf(middle)) + (0 if side < 0.0 else 5))


## 一扇車窗：黑色橡膠邊、鋁框、可以往下開的上半截，還有玻璃。
func _add_window(x: float, side: float, from: float, to: float) -> void:
	var middle := (from + to) / 2.0
	var length := to - from
	var center_y := (WINDOW_TOP + SILL_Y) / 2.0
	for y: float in [SILL_Y, WINDOW_TOP]:
		_steel(Vector3(x - side * 0.04, y, middle), Vector3(0.05, 0.045, length + 0.05))
	_steel(Vector3(x - side * 0.03, SILL_Y + 0.52, middle), Vector3(0.03, 0.03, length))
	for z: float in [from, to]:
		_steel(Vector3(x - side * 0.04, center_y, z), Vector3(0.05, WINDOW_TOP - SILL_Y, 0.04))
		_box(Vector3(x - side * 0.02, center_y, z + signf(middle - z) * 0.028), Vector3(0.03, WINDOW_TOP - SILL_Y, 0.02), RUBBER, false, "matte")
	for y: float in [SILL_Y + 0.03, WINDOW_TOP - 0.03]:
		_box(Vector3(x - side * 0.02, y, middle), Vector3(0.03, 0.02, length), RUBBER, false, "matte")
	_add_glass(x, side, from, to, SILL_Y, WINDOW_TOP)


func _add_glass(x: float, side: float, from: float, to: float, low: float, high: float) -> void:
	var near := Vector3(x, 0, to if side < 0.0 else from)
	var far := Vector3(x, 0, from if side < 0.0 else to)
	var corners := [near + Vector3(0, low, 0), far + Vector3(0, low, 0), far + Vector3(0, high, 0), near + Vector3(0, high, 0)]
	_batch.panel(Transform3D.IDENTITY, corners, Surfaces.inside_glass(), Color.WHITE, Rect2(0, 0, 1, 1))
	RainGlass.add_pane(_rain_batch, _rain.sides, Vector3(x + side * 0.03, low, from), Vector3(0, 0, to - from), Vector3(0, high - low, 0), from + 20.0 + side * 5.0)


## 一個座位。貼圖上半張是椅背，下半張是椅墊。
func _add_seat(x: float, side: float, z: float, width: float) -> void:
	var half := width / 2.0 - 0.004
	var out := -side
	# 剖面由椅墊前緣下方，往上、往後到椅背頂端：[離牆多遠, 高度, 貼圖高度]。
	var section := [
		[0.55, -0.13, 1.0], [0.555, -0.05, 0.95], [0.52, 0.0, 0.89], [0.36, 0.0, 0.72], [0.17, -0.025, 0.52],
		[0.15, 0.05, 0.47], [0.115, 0.30, 0.2], [0.10, 0.47, 0.06], [0.07, 0.505, 0.02], [0.04, 0.50, 0.0],
	]
	var left := -out * half
	for i in section.size() - 1:
		var low: Array = section[i]
		var high: Array = section[i + 1]
		var a := Vector3(x + out * low[0], SEAT_Y + low[1], z)
		var b := Vector3(x + out * high[0], SEAT_Y + high[1], z)
		var across := Vector3(0, 0, left)
		_picture([a - across, a + across, b + across, b - across], "in_seat.jpg", Rect2(0, high[2], 1, low[2] - high[2]), 1.0)


## 貼在牆上的廣告，外面有細框。number 決定是哪一張。
func _add_poster(place: Transform3D, size: Vector2, number: int) -> void:
	var cell := Vector2(posmod(number, ADS.x), posmod(floori(float(number) / ADS.x), ADS.y))
	_batch.box(place, Vector3(size.x + 0.03, size.y + 0.03, 0.012), Surfaces.inside(METAL, "metal", _self_light()))
	var half := size / 2.0
	var corners := [Vector3(-half.x, -half.y, 0.008), Vector3(half.x, -half.y, 0.008), Vector3(half.x, half.y, 0.008), Vector3(-half.x, half.y, 0.008)]
	_batch.panel(place, corners, _skin("in_ads.jpg", 0.0, 0.5), Color.WHITE, Rect2(cell / Vector2(ADS), Vector2.ONE / Vector2(ADS)))


## 天黑後的車廂燈，只照亮這節車廂。
func _add_lamp() -> void:
	for z: float in [-5.0, 5.0]:
		var lamp := OmniLight3D.new()
		lamp.light_color = LAMP
		lamp.light_energy = 0.55
		lamp.light_specular = 0.12
		lamp.omni_range = 14.0
		lamp.omni_attenuation = 0.4
		lamp.light_cull_mask = 1 << (LAYER - 1)
		lamp.position = Vector3(0, CEILING_Y - 0.3, z)
		add_child(lamp)


## 前端是駕駛室的隔間，後端是通往下一節車廂的門。
func _add_ends() -> void:
	for end: float in [-1.0, 1.0]:
		var z := end * HALF_LENGTH
		_wall(Vector3(0, (FLOOR_Y + CEILING_Y) / 2.0, z), Vector3(HALF_WIDTH * 2.0, CEILING_Y - FLOOR_Y, 0.08))
		_steel(Vector3(0, (FLOOR_Y + DOOR_TOP) / 2.0, z - end * 0.05), Vector3(0.86, DOOR_TOP - FLOOR_Y, 0.03))
		for way: float in [-1.0, 1.0]:
			_box(Vector3(way * 0.44, (FLOOR_Y + DOOR_TOP) / 2.0, z - end * 0.05), Vector3(0.025, DOOR_TOP - FLOOR_Y, 0.045), RUBBER, false, "matte")
			_add_poster(Transform3D(Basis(Vector3.UP, 0.0 if end < 0.0 else PI), Vector3(way * 0.88, 2.75, z - end * 0.05)), Vector2(0.72, 0.36), 6 if way < 0.0 else 3)
		# 滅火器和緊急通話器。
		_batch.tube(Transform3D(Basis.IDENTITY, Vector3(-0.72, FLOOR_Y + 0.32, z - end * 0.14)), 0.075, 0.5, Surfaces.inside(Color("c2282a"), "gloss", _self_light()))
		_box(Vector3(0.72, 2.2, z - end * 0.07), Vector3(0.16, 0.26, 0.05), ORANGE)
		_box(Vector3(0, 2.5, z - end * 0.07), Vector3(0.5, 0.8, 0.02), SCREEN, false, "glass")
		_box(Vector3(0.33, 2.1, z - end * 0.08), Vector3(0.04, 0.2, 0.04), METAL, false, "metal")


func _add_ceiling_fittings() -> void:
	for side: float in [-1.0, 1.0]:
		_box(Vector3(side * STRAP_X, STRAP_Y, 0), Vector3(0.035, 0.035, HALF_LENGTH * 2.0 - 0.6), METAL, false, "metal")
	# 吊著橫桿的支架，以及走道上方的吊掛廣告。
	for i in 7:
		for side: float in [-1.0, 1.0]:
			_box(Vector3(side * STRAP_X, (STRAP_Y + CEILING_Y) / 2.0, -9.0 + i * 3.0), Vector3(0.022, CEILING_Y - STRAP_Y, 0.022), METAL, false, "metal")
	for i in 6:
		var z := -7.5 + i * 3.0
		_box(Vector3(0, CEILING_Y - 0.03, z), Vector3(0.8, 0.02, 0.03), METAL, false, "metal")
		for face: float in [0.0, PI]:
			_add_poster(Transform3D(Basis(Vector3.UP, face), Vector3(0, CEILING_Y - 0.23, z + (0.004 if face == 0.0 else -0.004))), Vector2(0.72, 0.36), i * 2 + (0 if face == 0.0 else 1))


func _add_straps() -> void:
	var per_side := floori((HALF_LENGTH * 2.0 - 1.0) / STRAP_PITCH_M)
	var band := BoxMesh.new()
	band.size = Vector3(0.012, 0.24, 0.035)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.055
	ring.outer_radius = 0.075
	ring.rings = 12
	ring.ring_segments = 6
	for part: Array in [[band, -0.12, Color("a9aeb2")], [ring, -0.31, Color("eceae2")]]:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = part[0]
		many.instance_count = per_side * 2
		var turn := Basis(Vector3.BACK, PI / 2.0) if part[0] == ring else Basis.IDENTITY
		for i in many.instance_count:
			var x := STRAP_X if i % 2 == 0 else -STRAP_X
			many.set_instance_transform(i, Transform3D(turn, Vector3(x, STRAP_Y + part[1], -HALF_LENGTH + 0.6 + floori(i / 2.0) * STRAP_PITCH_M)))
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.material_override = _material(part[2])
		add_child(node)


## 左側的門會跟著開關門動作。
func _add_doors() -> void:
	for side: float in [-1.0, 1.0]:
		for spot: float in FrontTrainModel.DOOR_SPOTS:
			for way: float in [-1.0, 1.0]:
				var leaf := _make_leaf(side)
				var closed_z := spot + way * DOOR_HALF / 2.0
				leaf.position = Vector3(side * (HALF_WIDTH + 0.02), 0, closed_z)
				add_child(leaf)
				if side < 0.0:
					_leaves.append([leaf, closed_z, way])


## 一片門：不鏽鋼門板、橡膠邊、玻璃和「小心夾手」的黃色貼條。
func _make_leaf(side: float) -> MeshInstance3D:
	var leaf := MeshBatch.new()
	var steel := _skin("in_steel.jpg", 1.0, 0.4, 0.45)
	var rubber := _material(RUBBER, false, "matte")
	var bottom := 1.98
	var top := 2.85
	for part: Array in [
		[Vector3(0, (FLOOR_Y + bottom) / 2.0, 0), Vector3(0.05, bottom - FLOOR_Y, DOOR_HALF)],
		[Vector3(0, (top + DOOR_TOP) / 2.0, 0), Vector3(0.05, DOOR_TOP - top, DOOR_HALF)],
		[Vector3(0, (top + bottom) / 2.0, -DOOR_HALF / 2.0 + 0.06), Vector3(0.05, top - bottom, 0.12)],
		[Vector3(0, (top + bottom) / 2.0, DOOR_HALF / 2.0 - 0.06), Vector3(0.05, top - bottom, 0.12)],
	]:
		leaf.box(Transform3D(Basis.IDENTITY, part[0]), part[1], steel)
	var width := DOOR_HALF - 0.24
	for y: float in [bottom, top]:
		leaf.box(Transform3D(Basis.IDENTITY, Vector3(0, y, 0)), Vector3(0.058, 0.025, width + 0.02), rubber)
	for way: float in [-1.0, 1.0]:
		leaf.box(Transform3D(Basis.IDENTITY, Vector3(0, (top + bottom) / 2.0, way * width / 2.0)), Vector3(0.058, top - bottom, 0.02), rubber)
		leaf.box(Transform3D(Basis.IDENTITY, Vector3(0, (FLOOR_Y + DOOR_TOP) / 2.0, way * (DOOR_HALF / 2.0 - 0.006))), Vector3(0.056, DOOR_TOP - FLOOR_Y, 0.012), rubber)
	leaf.box(Transform3D(Basis.IDENTITY, Vector3(0, bottom - 0.12, 0)), Vector3(0.054, 0.05, DOOR_HALF - 0.06), _material(FLOOR_MARK))
	var node := MeshInstance3D.new()
	node.mesh = leaf.to_mesh()
	var wet := MeshBatch.new()
	RainGlass.add_pane(wet, _rain.sides, Vector3(side * 0.01, bottom, -width / 2.0), Vector3(0, 0, width), Vector3(0, top - bottom, 0), _wet_panes.size() * 1.7)
	_add_wet_pane(node, wet)
	return node


## 車門上方的路線圖和下一站顯示器。
func _add_signs(route: Route) -> void:
	var names := PackedStringArray()
	for station: Dictionary in route.stations:
		names.append(station["name"])
	for side: float in [-1.0, 1.0]:
		for spot: float in FrontTrainModel.DOOR_SPOTS:
			var holder := Node3D.new()
			holder.position = Vector3(side * (HALF_WIDTH - 0.06), 3.3, spot)
			holder.rotation.y = -side * PI / 2.0
			add_child(holder)
			_add_board(holder, Vector3(-0.34, 0, 0), Vector2(0.62, 0.2), PAPER)
			_add_board(holder, Vector3(0.34, 0, 0), Vector2(0.62, 0.2), SCREEN)
			_add_text(holder, Vector3(-0.34, 0, 0.015), " ─ ".join(names), INK, 0.055)
			_screens.append(_add_text(holder, Vector3(0.34, 0, 0.015), "", SCREEN_TEXT, 0.075))
	var car_number := Node3D.new()
	car_number.position = Vector3(0, 3.25, -HALF_LENGTH + 0.05)
	add_child(car_number)
	_add_text(car_number, Vector3.ZERO, "1 號車　駕駛室", INK, 0.09)


func _add_board(parent: Node3D, place: Vector3, size: Vector2, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size.x, size.y, 0.02)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = place
	node.material_override = _material(color, true)
	parent.add_child(node)


func _add_text(parent: Node3D, place: Vector3, text: String, color: Color, height: float) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = TrackWorld.FONT
	label.font_size = 64
	label.outline_size = 0
	label.pixel_size = height / 64.0
	label.modulate = color
	label.position = place
	parent.add_child(label)
	return label


## 先排好所有座位和站位，再依車上人數決定顯示幾個。
func _add_people() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 12
	var seated: Array[Transform3D] = []
	var standing: Array[Transform3D] = []
	for side: float in [-1.0, 1.0]:
		var facing := Basis(Vector3.UP, -side * PI / 2.0)
		for bay: Vector2 in [Vector2(-9.3, -6.9), Vector2(-5.1, -0.9), Vector2(0.9, 5.1), Vector2(6.9, 9.3)]:
			var seats := floori((bay.y - bay.x) / SEAT_PITCH_M)
			for i in seats:
				seated.append(Transform3D(facing, Vector3(side * (HALF_WIDTH - 0.34), SEAT_Y, bay.x + (i + 0.5) * (bay.y - bay.x) / seats)))
		for i in 7:
			standing.append(Transform3D(Basis(Vector3.UP, random.randf_range(-PI, PI)), Vector3(side * STANDING_X, FLOOR_Y, -8.0 + i * 2.6 + random.randf_range(-0.4, 0.4))))
	_shuffle(seated, random)
	_shuffle(standing, random)
	var clothes := Surfaces.inside_people(_self_light())
	var sitting_meshes := PersonModel.make_all(true, clothes)
	var standing_meshes := PersonModel.make_all(false, clothes)
	# 前面的人多半有位子坐，人越多，站著的比例越高。
	while not seated.is_empty() or not standing.is_empty():
		var sits := standing.is_empty() or (not seated.is_empty() and _people.size() % 3 != 2)
		var node := MeshInstance3D.new()
		node.mesh = (sitting_meshes if sits else standing_meshes)[random.randi_range(0, PersonModel.KINDS - 1)]
		node.transform = seated.pop_back() if sits else standing.pop_back()
		add_child(node)
		_people.append(node)


static func _shuffle(places: Array[Transform3D], random: RandomNumberGenerator) -> void:
	for i in range(places.size() - 1, 0, -1):
		var other := random.randi_range(0, i)
		var kept := places[i]
		places[i] = places[other]
		places[other] = kept


## 同材質的方塊合成一個模型，手機畫起來比較省力。
func _box(place: Vector3, size: Vector3, color: Color, glowing := false, coat := "paint") -> void:
	_batch.box(Transform3D(Basis.IDENTITY, place), size, _material(color, glowing, coat))


func _wall(place: Vector3, size: Vector3) -> void:
	_batch.box(Transform3D(Basis.IDENTITY, place), size, _skin("in_wall.jpg", 1.0, 0.7))


func _steel(place: Vector3, size: Vector3) -> void:
	_batch.box(Transform3D(Basis.IDENTITY, place), size, _skin("in_steel.jpg", 1.0, 0.4, 0.45))


## 四個角貼上圖的一部分。
func _picture(corners: Array, file: String, area: Rect2, rough: float) -> void:
	_batch.panel(Transform3D.IDENTITY, corners, _skin(file, 0.0, rough), Color.WHITE, area)


func _skin(file: String, metres: float, rough: float, metallic := 0.0) -> StandardMaterial3D:
	return Surfaces.inside_picture(file, metres, rough, metallic, _self_light())


## 車廂裡有燈，所以天黑時也要看得清楚。
func _material(color: Color, glowing := false, coat := "paint") -> StandardMaterial3D:
	return Surfaces.inside_glow(color) if glowing else Surfaces.inside(color, coat, _self_light())


func _self_light() -> float:
	return 0.5 if RunConditions.lights_on() else 0.15
