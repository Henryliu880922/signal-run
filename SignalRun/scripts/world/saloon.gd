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
## 一扇車窗大約多長。
const PANE_M := 1.8
## 面向前方的座椅，前後兩排的距離，和左右兩個位子離車廂中間多遠。
const ROW_PITCH_M := 0.94
const ROW_SEATS: Array[float] = [0.6, 1.08]
const ROW_SEAT_M := 0.47
const STRAP_X := 0.72
const STRAP_Y := 3.12
const STRAP_PITCH_M := 0.42
## 站著的乘客不擋在中間走道。
const STANDING_X := 0.62
## 座椅的剖面，由椅墊前緣下方，往上、往後到椅背頂端：(離牆多遠, 高度)，以及貼圖上的高度。
const SEAT_SECTION: Array[Vector2] = [
	Vector2(0.52, -0.14), Vector2(0.55, -0.10), Vector2(0.56, -0.05), Vector2(0.545, -0.01), Vector2(0.50, 0.005), Vector2(0.36, -0.012),
	Vector2(0.22, -0.03), Vector2(0.17, -0.01), Vector2(0.15, 0.06), Vector2(0.115, 0.30), Vector2(0.10, 0.45), Vector2(0.085, 0.49), Vector2(0.055, 0.505), Vector2(0.03, 0.49),
]
const SEAT_PICTURE: Array[float] = [1.0, 0.97, 0.94, 0.91, 0.87, 0.72, 0.56, 0.51, 0.46, 0.2, 0.07, 0.04, 0.02, 0.0]

var _look: TrainLook
var _batch := MeshBatch.new()
var _is_simple := Quality.is_simple()
## 窗外側的水滴。
var _rain: RainGlass
var _rain_batch := MeshBatch.new()
var _wet_panes: Array[MeshInstance3D] = []
var _leaves: Array[Array] = []
var _people: Array[MeshInstance3D] = []
var _screens: Array[Label3D] = []
var _shown_count := -1


## rain 是和駕駛室共用的玻璃雨滴。
func build(route: Route, rain: RainGlass, look: TrainLook) -> void:
	_look = look
	_rain = rain
	_add_shell()
	for side: float in [-1.0, 1.0]:
		_add_side(side)
	_add_ends()
	_add_ceiling_fittings()
	_batch.commit(self, 0.0)
	_add_wet_pane(self, _rain_batch)
	if not _look.has_seat_rows:
		_add_straps()
	_add_doors()
	_add_signs(route)
	_add_people()
	if RunConditions.lights_on():
		_add_lamp()
	for node: VisualInstance3D in find_children("*", "VisualInstance3D", true, false):
		node.layers = 1 << (LAYER - 1)


## 沒下雨時不用畫窗上的水滴。
func show_wet(is_wet: bool) -> void:
	for pane in _wet_panes:
		pane.visible = is_wet


func _add_wet_pane(parent: Node3D, batch: MeshBatch) -> void:
	var pane := MeshInstance3D.new()
	pane.mesh = batch.to_mesh()
	parent.add_child(pane)
	_wet_panes.append(pane)


## load_count 是整列車的人數，這裡只畫一節車廂的份。
func update_from(load_count: int, opening: float, next_name: String) -> void:
	for leaf in _leaves:
		leaf[0].position.z = leaf[1] + leaf[2] * opening * DOOR_HALF * 0.95
	var count := mini(_people.size(), ceili(float(load_count) / _look.cars))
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
			var cover := RoundMesh.new()
			cover.stack(Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(side * 0.45, CEILING_Y - 0.03, (i - 6.5) * 1.34)), RoundMesh.rectangle(Vector2(0.2, 1.27), 0.03, _corner()), [Vector2(0, 0), Vector2(-0.004, 0.018), Vector2(-0.03, 0.03)], [Color.WHITE])
			_batch.rounded(Transform3D.IDENTITY, cover, _material(LAMP, true))
		for spot in _look.door_spots:
			_box(Vector3(side * (HALF_WIDTH - 0.13), FLOOR_Y + 0.005, spot), Vector3(0.14, 0.01, DOOR_HALF * 2.0), FLOOR_MARK)


## 一側的牆：車門之間是車窗和長椅。
func _add_side(side: float) -> void:
	var x := side * HALF_WIDTH
	_wall(Vector3(x, (DOOR_TOP + CEILING_Y) / 2.0, 0), Vector3(0.08, CEILING_Y - DOOR_TOP, HALF_LENGTH * 2.0))
	for bay in _bays():
		_add_bay(x, side, bay.x, bay.y)
	# 車門周圍的橡膠邊和不鏽鋼門框。
	for spot in _look.door_spots:
		for way: float in [-1.0, 1.0]:
			_box(Vector3(x - side * 0.045, (FLOOR_Y + DOOR_TOP) / 2.0, spot + way * (DOOR_HALF + 0.015)), Vector3(0.012, DOOR_TOP - FLOOR_Y, 0.03), RUBBER, false, "matte")
			_steel(Vector3(x - side * 0.043, (FLOOR_Y + DOOR_TOP) / 2.0, spot + way * (DOOR_HALF + 0.07)), Vector3(0.012, DOOR_TOP - FLOOR_Y, 0.08))
		_steel(Vector3(x - side * 0.043, DOOR_TOP + 0.03, spot), Vector3(0.012, 0.06, DOOR_HALF * 2.0 + 0.22))


## 車門之間的每一段牆，由前到後。
func _bays() -> Array[Vector2]:
	var bays: Array[Vector2] = []
	var from := -HALF_LENGTH
	for spot in _look.door_spots:
		bays.append(Vector2(from, spot - DOOR_HALF))
		from = spot + DOOR_HALF
	bays.append(Vector2(from, HALF_LENGTH))
	return bays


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
	# 長的一段分成好幾扇窗，中間隔著窄窄的牆。
	var count_of_panes := maxi(1, roundi((length - 0.68) / PANE_M))
	var pitch := (length - 0.68 + 0.12) / count_of_panes
	for i in count_of_panes:
		var start := from + 0.34 + i * pitch
		_add_window(x, side, start, start + pitch - 0.12)
		if i > 0:
			_wall(Vector3(x, center_y, start - 0.06), Vector3(0.08, height, 0.12))
	var seat_length := length - 0.34
	_add_rack(x, side, from, to, seat_length)
	_add_adverts(x, side, middle, length)
	if _look.has_seat_rows:
		_add_seat_rows(side, from, to)
		return
	# 長椅：一人一格，椅墊前緣是圓的，椅背略往後靠。
	var seats := floori(seat_length / SEAT_PITCH_M)
	for i in seats:
		_add_seat(x, side, from + 0.17 + (i + 0.5) * seat_length / seats, seat_length / seats)
	_steel(Vector3(x - side * 0.2, (FLOOR_Y + SEAT_Y) / 2.0 - 0.06, middle), Vector3(0.24, SEAT_Y - FLOOR_Y - 0.12, seat_length))
	# 椅子下面的暖氣出風口。
	for k in 5:
		_box(Vector3(x - side * 0.323, FLOOR_Y + 0.08 + k * 0.035, middle), Vector3(0.006, 0.014, seat_length - 0.3), RUBBER, false, "matte")
	var seat_x := x - side * (SEAT_DEPTH / 2.0 + 0.04)
	for z: float in [from + 0.13, to - 0.13]:
		_add_seat_end(x, side, z, seat_x)


## 行李架上方的廣告。
func _add_adverts(x: float, side: float, middle: float, length: float) -> void:
	var count := maxi(1, floori(length / 1.1))
	for i in count:
		var z := middle + (i - (count - 1) / 2.0) * 0.98
		_add_poster(Transform3D(Basis(Vector3.UP, -side * PI / 2.0), Vector3(x - side * 0.05, 3.3, z)), Vector2(0.84, 0.42), i * 3 + roundi(absf(middle)) + (0 if side < 0.0 else 5))


## 長椅兩端的圓角隔板，和往外彎的扶手。
func _add_seat_end(x: float, side: float, z: float, seat_x: float) -> void:
	var panel := RoundMesh.new()
	var bevel: Array[Vector2] = [Vector2(-0.008, -0.018), Vector2(0, -0.01), Vector2(0, 0.01), Vector2(-0.008, 0.018)]
	for turn: float in [0.0, PI]:
		panel.stack(Transform3D(Basis(Vector3.UP, turn), Vector3(seat_x, SEAT_Y + 0.14, z)), RoundMesh.rectangle(Vector2(SEAT_DEPTH, 0.86), 0.09, _corner()), bevel, [Color.WHITE])
	_batch.rounded(Transform3D.IDENTITY, panel, _skin("in_wall.jpg", 1.0, 0.7))
	var pole_x := x - side * (SEAT_DEPTH + 0.07)
	var steel := Surfaces.inside(METAL, "steel", _self_light())
	# 中間往走道彎出去一點，比較好握。
	var pole := []
	var pieces := 8 if _is_simple else 16
	for i in pieces + 1:
		var part := float(i) / pieces
		pole.append(Vector3(pole_x - side * 0.07 * pow(sin(PI * part), 2.0), lerpf(FLOOR_Y, CEILING_Y, part), z))
	_batch.pipe(Transform3D.IDENTITY, pole, 0.017, steel, Color.WHITE, _sides())
	# 隔板上緣的扶手，從牆邊彎到扶手桿。
	var top := SEAT_Y + 0.62
	var rail := [Vector3(x - side * 0.03, top, z), Vector3(x - side * 0.36, top, z), Vector3(x - side * 0.45, top - 0.012, z), Vector3(x - side * 0.52, top - 0.05, z), Vector3(pole_x - side * 0.045, top - 0.12, z)]
	_batch.pipe(Transform3D.IDENTITY, rail, 0.015, steel, Color.WHITE, _sides())
	for y: float in [FLOOR_Y, CEILING_Y]:
		var foot := RoundMesh.new()
		var up := 1.0 if y == FLOOR_Y else -1.0
		foot.stack(Transform3D(Basis(Vector3.RIGHT, -up * PI / 2.0), Vector3(pole_x, y, z)), RoundMesh.circle(_sides() + 4), [Vector2(0.045, 0), Vector2(0.042, 0.012), Vector2(0.022, 0.03), Vector2(0.018, 0.05)], [Color.WHITE], false)
		_batch.rounded(Transform3D.IDENTITY, foot, steel)


## 行李架：五根圓管，兩端和中間有彎曲的托架。
func _add_rack(x: float, side: float, from: float, to: float, seat_length: float) -> void:
	var middle := (from + to) / 2.0
	var steel := Surfaces.inside(METAL, "steel", _self_light())
	for k in 5:
		var bar_x := x - side * (0.08 + k * 0.08)
		var half := Vector3(0, 0, seat_length / 2.0)
		var center := Vector3(bar_x, WINDOW_TOP + 0.09 + (0.015 if k == 4 else 0.0), middle)
		_batch.pipe(Transform3D.IDENTITY, [center - half, center + half], 0.011 if k < 4 else 0.018, steel, Color.WHITE, 6 if _is_simple else 8)
	for z: float in [from + 0.2, middle, to - 0.2]:
		var arm := [Vector3(x - side * 0.03, WINDOW_TOP - 0.03, z), Vector3(x - side * 0.10, WINDOW_TOP + 0.03, z), Vector3(x - side * 0.2, WINDOW_TOP + 0.062, z), Vector3(x - side * 0.36, WINDOW_TOP + 0.07, z), Vector3(x - side * 0.42, WINDOW_TOP + 0.085, z), Vector3(x - side * 0.435, WINDOW_TOP + 0.12, z)]
		_batch.pipe(Transform3D.IDENTITY, arm, 0.014, Surfaces.inside(METAL, "metal", _self_light()), Color.WHITE, 6)


## 一扇車窗：黑色橡膠邊、鋁框、可以往下開的上半截，還有玻璃。
func _add_window(x: float, side: float, from: float, to: float) -> void:
	var middle := (from + to) / 2.0
	var length := to - from
	var place := Transform3D(Basis(Vector3.UP, -side * PI / 2.0), Vector3(x - side * 0.035, (WINDOW_TOP + SILL_Y) / 2.0, middle))
	var size := Vector2(length, WINDOW_TOP - SILL_Y)
	# 圓角的鋁框，裡面一圈橡膠壓著玻璃。
	_add_ring(_batch, place, size - Vector2.ONE * 0.05, 0.07, [Vector2(0.055, 0.0), Vector2(0.05, 0.028), Vector2(0.012, 0.028), Vector2(0.0, 0.02)], _skin("in_steel.jpg", 1.0, 0.4, 0.45))
	_add_ring(_batch, place, size - Vector2.ONE * 0.05, 0.07, [Vector2(0.002, 0.021), Vector2(-0.014, 0.014), Vector2(-0.018, -0.03)], _material(RUBBER, false, "matte"))
	_steel(Vector3(x - side * 0.03, SILL_Y + 0.52, middle), Vector3(0.03, 0.03, length - 0.06))
	# 開窗的兩個夾扣。
	for way: float in [-0.25, 0.25]:
		var latch := RoundMesh.new()
		latch.stack(place * Transform3D(Basis.IDENTITY, Vector3(way * length, 0.52 - size.y / 2.0, 0.008)), RoundMesh.rectangle(Vector2(0.09, 0.034), 0.012, 2), [Vector2(0, 0), Vector2(0, 0.014), Vector2(-0.006, 0.02)], [Color.WHITE])
		_batch.rounded(Transform3D.IDENTITY, latch, _material(FRAME, false, "metal"))
	# 收在上面的遮陽簾和拉柄。
	_batch.pipe(Transform3D.IDENTITY, [Vector3(x - side * 0.04, WINDOW_TOP - 0.055, from + 0.06), Vector3(x - side * 0.04, WINDOW_TOP - 0.055, to - 0.06)], 0.026, _material(Color("8fa3ad"), false, "matte"), Color.WHITE, _sides())
	_box(Vector3(x - side * 0.045, WINDOW_TOP - 0.1, middle), Vector3(0.014, 0.022, length - 0.14), METAL, false, "metal")
	_add_glass(x, side, from, to, SILL_Y, WINDOW_TOP)


## 圓角的框。profile 的第一個數字是往外多少。
static func _add_ring(batch: MeshBatch, place: Transform3D, size: Vector2, corner: float, profile: Array[Vector2], material: Material) -> void:
	var ring := RoundMesh.new()
	ring.stack(place, RoundMesh.rectangle(size, corner, 2 if Quality.is_simple() else 5), profile, [Color.WHITE], false)
	batch.rounded(Transform3D.IDENTITY, ring, material)


func _add_glass(x: float, side: float, from: float, to: float, low: float, high: float) -> void:
	var near := Vector3(x, 0, to if side < 0.0 else from)
	var far := Vector3(x, 0, from if side < 0.0 else to)
	var corners := [near + Vector3(0, low, 0), far + Vector3(0, low, 0), far + Vector3(0, high, 0), near + Vector3(0, high, 0)]
	_batch.panel(Transform3D.IDENTITY, corners, Surfaces.inside_glass(), Color.WHITE, Rect2(0, 0, 1, 1))
	RainGlass.add_pane(_rain_batch, _rain.sides, Vector3(x + side * 0.03, low, from), Vector3(0, 0, to - from), Vector3(0, high - low, 0), from + 20.0 + side * 5.0)


## 一個座位，中間微微凹下去，兩側是圓的。貼圖上半張是椅背，下半張是椅墊。
func _add_seat(x: float, side: float, z: float, width: float, place := Transform3D.IDENTITY) -> void:
	var half := width / 2.0
	var columns := [-1.0, -0.6, 0.6, 1.0] if _is_simple else [-1.0, -0.93, -0.7, 0.0, 0.7, 0.93, 1.0]
	var grid := []
	var uvs := []
	for i in SEAT_SECTION.size():
		var here := SEAT_SECTION[i]
		var along := SEAT_SECTION[mini(i + 1, SEAT_SECTION.size() - 1)] - SEAT_SECTION[maxi(i - 1, 0)]
		var inward := Vector2(-along.y, along.x).normalized() * -1.0
		var line := []
		var line_uv := []
		for column: float in columns:
			# 兩側邊緣收圓，中間凹一點。
			var sink := 0.022 * pow(absf(column), 14.0) + 0.012 * (1.0 - column * column)
			var spot := here - inward * sink
			line.append(Vector3(x - side * spot.x, SEAT_Y + spot.y, z + side * column * half))
			line_uv.append(Vector2(column * 0.5 + 0.5, SEAT_PICTURE[i]))
		grid.append(line)
		uvs.append(line_uv)
	_batch.surface(place, grid, uvs, _skin("in_seat.jpg", 0.0, 1.0), _look.seat_tint)


## 一排一排面向行駛方向的座椅，左右各兩個位子，中間是走道。
func _add_seat_rows(side: float, from: float, to: float) -> void:
	for z in _row_spots(from, to):
		for x: float in ROW_SEATS:
			var place := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(side * x, 0, z + 0.32))
			_add_seat(0.0, -1.0, 0.0, ROW_SEAT_M, place)
			# 椅背後面的殼和頭靠。
			var shell := RoundMesh.new()
			shell.stack(Transform3D(Basis(Vector3.RIGHT, -0.1), Vector3(side * x, SEAT_Y + 0.3, z + 0.31)), RoundMesh.rectangle(Vector2(ROW_SEAT_M - 0.02, 0.82), 0.09, _corner()), [Vector2(0, -0.06), Vector2(0, 0.03), Vector2(-0.02, 0.05)], [Color.WHITE])
			_batch.rounded(Transform3D.IDENTITY, shell, _material(SEAT_BASE))
			var rest := RoundMesh.new()
			rest.stack(Transform3D(Basis(Vector3.RIGHT, -0.1) * Basis(Vector3.UP, PI), Vector3(side * x, SEAT_Y + 0.6, z + 0.25)), RoundMesh.rectangle(Vector2(ROW_SEAT_M - 0.08, 0.22), 0.06, _corner()), [Vector2(0, -0.04), Vector2(0, 0.02), Vector2(-0.02, 0.04)], [Color.WHITE])
			_batch.rounded(Transform3D.IDENTITY, rest, _material(Color("ece6d8"), false, "matte"))
		_box(Vector3(side * 0.84, (FLOOR_Y + SEAT_Y) / 2.0 - 0.05, z + 0.02), Vector3(0.8, SEAT_Y - FLOOR_Y - 0.12, 0.4), SEAT_BASE)
		# 靠走道的扶手。
		_box(Vector3(side * 0.345, SEAT_Y + 0.2, z + 0.06), Vector3(0.045, 0.05, 0.42), FRAME)
		_box(Vector3(side * 0.345, SEAT_Y + 0.02, z + 0.2), Vector3(0.04, 0.34, 0.1), FRAME)


## 這一段牆放得下幾排，每一排的位置。
static func _row_spots(from: float, to: float) -> Array[float]:
	var spots: Array[float] = []
	var count := floori((to - from - 0.2) / ROW_PITCH_M)
	for i in count:
		spots.append((from + to) / 2.0 + (i - (count - 1) / 2.0) * ROW_PITCH_M)
	return spots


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
		var bottle := RoundMesh.new()
		bottle.stack(Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(-0.72, FLOOR_Y + 0.07, z - end * 0.14)), RoundMesh.circle(_sides() + 6), [Vector2(0.07, 0), Vector2(0.075, 0.02), Vector2(0.075, 0.4), Vector2(0.06, 0.45), Vector2(0.025, 0.48), Vector2(0.02, 0.52)], [Color.WHITE])
		_batch.rounded(Transform3D.IDENTITY, bottle, Surfaces.inside(Color("c2282a"), "gloss", _self_light()))
		_batch.pipe(Transform3D.IDENTITY, [Vector3(-0.72, FLOOR_Y + 0.57, z - end * 0.14), Vector3(-0.8, FLOOR_Y + 0.55, z - end * 0.14), Vector3(-0.82, FLOOR_Y + 0.42, z - end * 0.14), Vector3(-0.81, FLOOR_Y + 0.22, z - end * 0.14)], 0.01, _material(RUBBER, false, "matte"), Color.WHITE, 6)
		_box(Vector3(0.72, 2.2, z - end * 0.07), Vector3(0.16, 0.26, 0.05), ORANGE)
		_box(Vector3(0, 2.5, z - end * 0.07), Vector3(0.5, 0.8, 0.02), SCREEN, false, "glass")
		_box(Vector3(0.33, 2.1, z - end * 0.08), Vector3(0.04, 0.2, 0.04), METAL, false, "metal")


func _add_ceiling_fittings() -> void:
	if not _look.has_seat_rows:
		for side: float in [-1.0, 1.0]:
			_batch.pipe(Transform3D.IDENTITY, [Vector3(side * STRAP_X, STRAP_Y, 0.3 - HALF_LENGTH), Vector3(side * STRAP_X, STRAP_Y, HALF_LENGTH - 0.3)], 0.019, Surfaces.inside(METAL, "steel", _self_light()), Color.WHITE, _sides())
		# 吊著橫桿的支架，兩端都接到天花板。
		for i in 7:
			for side: float in [-1.0, 1.0]:
				_batch.tube(Transform3D(Basis.IDENTITY, Vector3(side * STRAP_X, (STRAP_Y + CEILING_Y) / 2.0, -9.0 + i * 3.0)), 0.013, CEILING_Y - STRAP_Y, Surfaces.inside(METAL, "steel", _self_light()), Color.WHITE, 6)
				_batch.tube(Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(side * STRAP_X, STRAP_Y, -9.0 + i * 3.0)), 0.027, 0.05, Surfaces.inside(METAL, "metal", _self_light()), Color.WHITE, _sides())
	# 走道上方的吊掛廣告。
	for i in 6:
		var z := -7.5 + i * 3.0
		_box(Vector3(0, CEILING_Y - 0.03, z), Vector3(0.8, 0.02, 0.03), METAL, false, "metal")
		for face: float in [0.0, PI]:
			_add_poster(Transform3D(Basis(Vector3.UP, face), Vector3(0, CEILING_Y - 0.23, z + (0.004 if face == 0.0 else -0.004))), Vector2(0.72, 0.36), i * 2 + (0 if face == 0.0 else 1))


func _add_straps() -> void:
	var per_side := floori((HALF_LENGTH * 2.0 - 1.0) / STRAP_PITCH_M)
	var is_simple := _is_simple
	# 皮帶由上往下：套在橫桿上的環、帶子、束住吊環的塑膠套。
	var band := MeshBatch.new()
	band.box(Transform3D(Basis.IDENTITY, Vector3(0, -0.115, 0)), Vector3(0.007, 0.19, 0.036), _material(Color("c9c3b4"), false, "matte"))
	for part: Array in [[-0.012, 0.05, 0.046], [-0.215, 0.062, 0.024]]:
		var place := Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0, part[0] - part[1] / 2.0, 0))
		if is_simple:
			band.box(Transform3D(Basis.IDENTITY, Vector3(0, part[0], 0)), Vector3(part[2], part[1], 0.044), _material(Color("8d9599")))
			continue
		var sleeve := RoundMesh.new()
		sleeve.stack(place, RoundMesh.rectangle(Vector2(part[2], 0.044), 0.01, 2), [Vector2(-0.004, 0), Vector2(0, 0.006), Vector2(0, part[1] - 0.006), Vector2(-0.004, part[1])], [Color.WHITE])
		band.rounded(Transform3D.IDENTITY, sleeve, _material(Color("8d9599")))
	# 圓角三角形的把手，下面是好握的橫邊。
	var loop := []
	var steps := 2 if is_simple else 5
	for corner: Array in [[Vector2(0, -0.262), 0.022, 0.0], [Vector2(-0.062, -0.365), 0.03, TAU / 3.0], [Vector2(0.062, -0.365), 0.03, TAU * 2.0 / 3.0]]:
		for k in steps + 1:
			var way := Vector2.from_angle(PI / 2.0 + corner[2] + (float(k) / steps - 0.5) * TAU / 3.0)
			var spot: Vector2 = corner[0] + way * corner[1]
			loop.append(Vector3(0, spot.y, spot.x))
	band.pipe(Transform3D.IDENTITY, loop, 0.0105, _material(Color("f0eee6"), false, "gloss"), Color.WHITE, 5 if is_simple else 8, true)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = band.to_mesh()
	many.instance_count = per_side * 2
	var random := RandomNumberGenerator.new()
	random.seed = 5
	for i in many.instance_count:
		var x := STRAP_X if i % 2 == 0 else -STRAP_X
		# 每個吊環轉的角度差一點點，才不會像排版一樣整齊。
		var turn := Basis(Vector3.UP, random.randf_range(-0.12, 0.12))
		many.set_instance_transform(i, Transform3D(turn, Vector3(x, STRAP_Y, -HALF_LENGTH + 0.6 + floori(i / 2.0) * STRAP_PITCH_M)))
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	add_child(node)


## 左側的門會跟著開關門動作。
func _add_doors() -> void:
	for side: float in [-1.0, 1.0]:
		for spot in _look.door_spots:
			for way: float in [-1.0, 1.0]:
				var leaf := _make_leaf(side, way)
				var closed_z := spot + way * DOOR_HALF / 2.0
				leaf.position = Vector3(side * (HALF_WIDTH + 0.02), 0, closed_z)
				add_child(leaf)
				if side < 0.0:
					_leaves.append([leaf, closed_z, way])


## 一片門：不鏽鋼門板、橡膠邊、玻璃和「小心夾手」的黃色貼條。
func _make_leaf(side: float, way: float) -> MeshInstance3D:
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
	var place := Transform3D(Basis(Vector3.UP, -side * PI / 2.0), Vector3(-side * 0.025, (top + bottom) / 2.0, 0))
	_add_ring(leaf, place, Vector2(width - 0.03, top - bottom - 0.03), 0.06, [Vector2(0.03, 0.0), Vector2(0.026, 0.009), Vector2(0.0, 0.009), Vector2(-0.012, -0.01), Vector2(-0.012, -0.05)], rubber)
	# 凹進去的把手。
	var grip := RoundMesh.new()
	grip.stack(place * Transform3D(Basis.IDENTITY, Vector3(-side * way * (DOOR_HALF / 2.0 - 0.055), -0.62, 0)), RoundMesh.rectangle(Vector2(0.045, 0.2), 0.02, 3), [Vector2(0.008, 0), Vector2(0.004, 0.006), Vector2(-0.004, 0.006), Vector2(-0.008, 0.001)], [Color.WHITE, Color.WHITE, Color("30353a")])
	leaf.rounded(Transform3D.IDENTITY, grip, _material(METAL, false, "metal") if _is_simple else Surfaces.inside_tinted(_self_light()))
	for edge: float in [-1.0, 1.0]:
		leaf.box(Transform3D(Basis.IDENTITY, Vector3(0, (FLOOR_Y + DOOR_TOP) / 2.0, edge * (DOOR_HALF / 2.0 - 0.006))), Vector3(0.056, DOOR_TOP - FLOOR_Y, 0.012), rubber)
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
		for spot in _look.door_spots:
			var holder := Node3D.new()
			holder.position = Vector3(side * (HALF_WIDTH - 0.06), 3.3, spot)
			holder.rotation.y = -side * PI / 2.0
			add_child(holder)
			_add_board(holder, Vector3(-0.34, 0, 0), Vector2(0.62, 0.2), PAPER)
			_add_board(holder, Vector3(0.34, 0, 0), Vector2(0.62, 0.2), SCREEN)
			_add_text(holder, Vector3(-0.34, 0, 0.015), " ─ ".join(names), INK, minf(0.055, 0.58 / (names.size() * 4 - 2)))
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
		for whole in _bays():
			if _look.has_seat_rows:
				for z in _row_spots(whole.x, whole.y):
					for x: float in ROW_SEATS:
						seated.append(Transform3D(Basis.IDENTITY, Vector3(side * x, SEAT_Y, z + 0.02)))
				continue
			var bay := whole + Vector2(0.3, -0.25)
			var seats := floori((bay.y - bay.x) / SEAT_PITCH_M)
			for i in seats:
				seated.append(Transform3D(facing, Vector3(side * (HALF_WIDTH - 0.34), SEAT_Y, bay.x + (i + 0.5) * (bay.y - bay.x) / seats)))
		for i in 7 if not _look.has_seat_rows else 0:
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


func _corner() -> int:
	return 2 if _is_simple else 5


## 圓管一圈有幾面。
func _sides() -> int:
	return 6 if _is_simple else 12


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
