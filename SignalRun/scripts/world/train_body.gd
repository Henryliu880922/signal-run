class_name TrainBody
extends RefCounted
## 列車的車身：兩側和車頂的弧形外殼、有弧度的車頭、車廂之間的走道，還有窗框和車門。
## 車身的窗戶和色帶畫在貼圖上，窗框、車燈和扶手是立體的零件，貼著弧面做出來。

const PLAIN := Color("ffffff")
const UNDER := Color("3a4046")
const ROOF := Color("a3a9ac")
const METAL := Color("6d767e")
const STEEL := Color("c9cfd2")
const TRIM := Color("4b5257")
const RUBBER := Color("1b1d20")
const LAMP_OFF := Color("4a5258")
const RED_OFF := Color("4d1613")

## 車身剖面的右半邊，由下往上到車頂中央：[離中心多遠, 高度]。
const OUTLINE: Array[Vector2] = [
	Vector2(1.36, 0.92), Vector2(1.4, 1.05), Vector2(1.4, 3.08), Vector2(1.385, 3.26), Vector2(1.325, 3.43),
	Vector2(1.21, 3.56), Vector2(0.98, 3.66), Vector2(0.55, 3.73), Vector2(0.0, 3.76),
]
## 從這一點往上是車頂的顏色。
const ROOF_FROM := 5
const PICTURE_BOTTOM := 0.9
const PICTURE_HEIGHT := 2.9
const HALF_BODY_M := FrontTrainModel.CAR_LENGTH_M / 2.0 - 0.3
## 車頭從這裡開始往前收圓。
const NOSE_FROM_M := 9.2
## 越大，車頭的轉角越方。
const NOSE_CORNER := 3.0
## 車頭最前面的位置，由下往上：[高度, 離車廂中心多遠]。擋風玻璃略往後仰。
const NOSE_LINE: Array[Vector2] = [
	Vector2(0.4, 9.8), Vector2(0.92, 9.95), Vector2(1.5, 10.0), Vector2(1.85, 9.97), Vector2(3.1, 9.74),
	Vector2(3.45, 9.62), Vector2(3.62, 9.46), Vector2(3.76, NOSE_FROM_M + 0.02),
]
const NOSE_ROWS: Array[float] = [0.92, 1.05, 1.5, 1.9, 2.3, 2.7, 3.08, 3.26, 3.43, 3.56, 3.66, 3.73, 3.755]
const SKIRT_ROWS: Array[float] = [0.4, 0.6, 0.8, 0.92]

## 側面的車窗，沿車身方向的範圍（左側，右側對稱）。
const WINDOWS: Array[Vector2] = [
	Vector2(-9.2, -7.0), Vector2(-5.0, -3.05), Vector2(-2.95, -1.0), Vector2(1.0, 2.95), Vector2(3.05, 5.0), Vector2(7.0, 9.2),
]
const WINDOW_LOW := 1.95
const WINDOW_HIGH := 2.95
const DOOR_LOW := 0.98
const DOOR_HIGH := 3.26
## 門片裡的小窗，離門片中心。
const DOOR_PANE := Rect2(-0.205, 1.92, 0.41, 1.03)

var _batch: MeshBatch
var _is_lit: bool
var _is_simple := Quality.is_simple()


func _init(batch: MeshBatch, is_lit: bool) -> void:
	_batch = batch
	_is_lit = is_lit


## 兩側和車頂。車頭那一端要留位置給弧形的車頭。
func add_shell(front_is_cab: bool, back_is_cab: bool) -> void:
	var from := -NOSE_FROM_M if front_is_cab else -HALF_BODY_M
	var to := NOSE_FROM_M if back_is_cab else HALF_BODY_M
	for side: float in [-1.0, 1.0]:
		var left := from if side < 0.0 else to
		var right := to if side < 0.0 else from
		var grid := []
		var uvs := []
		for spot in OUTLINE:
			grid.append([Vector3(side * spot.x, spot.y, left), Vector3(side * spot.x, spot.y, right)])
			uvs.append([side_uv(side, left, spot.y), side_uv(side, right, spot.y)])
		_batch.surface(Transform3D.IDENTITY, grid, uvs, _skin(), PLAIN, 0, ROOF_FROM)
		_batch.surface(Transform3D.IDENTITY, grid, _in_metres(grid), Surfaces.coat("paint"), ROOF, ROOF_FROM)
		# 車頂邊緣的雨水溝。
		_batch.box(_at(side * 1.225, 3.575, (from + to) / 2.0), Vector3(0.05, 0.035, to - from), Surfaces.coat("paint"), ROOF.darkened(0.25))


## 中間的車廂端面和連接走道的伸縮篷。
func add_gangway(way: float) -> void:
	var face := Transform3D(Basis(Vector3.UP, 0.0 if way > 0.0 else PI), Vector3(0, 0, way * HALF_BODY_M))
	var grid := []
	for spot in OUTLINE:
		grid.append([Vector3(-spot.x, spot.y, 0), Vector3(spot.x, spot.y, 0)])
	_batch.surface(face, grid, _in_metres(grid), Surfaces.coat("paint"), Color("bcbdb6"))
	var profile: Array[Vector2] = [Vector2(0, 0)]
	var folds := 1 if _is_simple else 4
	for i in folds:
		profile.append(Vector2(0.0, (i + 0.35) * 0.3 / folds))
		profile.append(Vector2(-0.05, (i + 0.65) * 0.3 / folds))
		profile.append(Vector2(0.0, (i + 1.0) * 0.3 / folds))
	var bellows := RoundMesh.new()
	bellows.stack(_at(0, 2.1, 0), RoundMesh.rectangle(Vector2(1.2, 2.2), 0.14, _corner()), profile, [Color("2a2d31")], false)
	_batch.rounded(face, bellows, Surfaces.coat("matte"))
	_batch.box(face.translated_local(Vector3(0, 0.78, 0.15)), Vector3(0.24, 0.22, 0.3), Surfaces.coat("metal"), METAL)


## 弧形的車頭。light 是這一端亮的燈：白色是頭燈，紅色是尾燈。
func add_nose(way: float, light: Color) -> void:
	var face := Transform3D(Basis(Vector3.UP, 0.0 if way > 0.0 else PI), Vector3.ZERO)
	var picture := Surfaces.picture("train_front", 0.25, 0.15, _is_lit)
	_add_curve(face, NOSE_ROWS, picture, PLAIN, 0, 9)
	_add_curve(face, NOSE_ROWS, Surfaces.coat("paint"), ROOF, 9)
	_add_curve(face, SKIRT_ROWS, Surfaces.coat("paint"), UNDER)
	# 三片擋風玻璃，微微浮在車身上，會反光。
	for pane: Vector2 in [Vector2(-1.16, -0.37), Vector2(-0.29, 0.29), Vector2(0.37, 1.16)]:
		_add_pane(face, Rect2(pane.x, 1.97, pane.y - pane.x, 1.08))
		_add_ring(face, Rect2(pane.x, 1.96, pane.y - pane.x, 1.1), 0.05, 0.022, 0.014, RUBBER, "matte")
	_add_ring(face, Rect2(-1.24, 1.86, 2.48, 1.64), 0.17, 0.03, 0.02, TRIM, "metal")
	for side: float in [-1.0, 1.0]:
		_add_lights(face, side, light)
	_add_wipers(face)
	_add_face_details(face)


## 平面座標上的一點，在車頭弧面上的位置。Z 軸朝外。
static func on_nose(spot: Vector2) -> Transform3D:
	var here := _nose_point(spot.x, spot.y)
	var across := _nose_point(spot.x + 0.01, spot.y) - _nose_point(spot.x - 0.01, spot.y)
	var up := _nose_point(spot.x, spot.y + 0.01) - _nose_point(spot.x, spot.y - 0.01)
	var out := across.cross(up).normalized()
	var right := (across - up.normalized() * across.dot(up.normalized())).normalized()
	return Transform3D(Basis(right, out.cross(right), out), here)


static func _nose_point(x: float, y: float) -> Vector3:
	var width := _look_up(OUTLINE, y, true)
	var front := _look_up(NOSE_LINE, y, false)
	var part := clampf(absf(x) / maxf(width, 0.01), 0.0, 1.0)
	return Vector3(x, y, NOSE_FROM_M + (front - NOSE_FROM_M) * pow(1.0 - pow(part, NOSE_CORNER), 1.0 / NOSE_CORNER))


## 依高度查表，點和點之間接起來。車身剖面的高度寫在 y，車頭的寫在 x。
static func _look_up(line: Array[Vector2], height: float, is_outline: bool) -> float:
	for i in line.size():
		var here := line[i] if is_outline else Vector2(line[i].y, line[i].x)
		if height <= here.y:
			if i == 0:
				return here.x
			var before := line[i - 1] if is_outline else Vector2(line[i - 1].y, line[i - 1].x)
			return lerpf(before.x, here.x, (height - before.y) / (here.y - before.y))
	return 0.0 if is_outline else NOSE_FROM_M


func _add_curve(face: Transform3D, rows: Array[float], material: Material, color: Color, from := 0, to := -1) -> void:
	var columns := 12 if _is_simple else 24
	var grid := []
	var uvs := []
	for y in rows:
		var width := _look_up(OUTLINE, y, true)
		var line := []
		var line_uv := []
		for c in columns + 1:
			var turn := sin(PI * (float(c) / columns - 0.5))
			var x := signf(turn) * pow(absf(turn), 2.0 / NOSE_CORNER) * width
			line.append(_nose_point(x, y))
			line_uv.append(front_uv(Vector3(x, y, 0)))
		grid.append(line)
		uvs.append(line_uv)
	_batch.surface(face, grid, uvs, material, color, from, to)


func _add_pane(face: Transform3D, area: Rect2) -> void:
	var grid := []
	var uvs := []
	var columns := 2 if _is_simple else 5
	for y: float in [0.0, 0.5, 1.0]:
		var line := []
		var line_uv := []
		for c in columns + 1:
			var spot := area.position + area.size * Vector2(float(c) / columns, y)
			line.append(on_nose(spot) * Vector3(0, 0, 0.012))
			line_uv.append(front_uv(Vector3(spot.x, spot.y, 0)))
		grid.append(line)
		uvs.append(line_uv)
	_batch.surface(face, grid, uvs, _glass("train_front"), PLAIN)


## 貼著弧面的圓角框。
func _add_ring(face: Transform3D, area: Rect2, corner: float, width: float, height: float, color: Color, coat: String) -> void:
	var ring := RoundMesh.new()
	var outline := RoundMesh.divide(RoundMesh.rectangle(area.size, corner, _corner()), 0.5 if _is_simple else 0.2)
	ring.stack(_flat(area.get_center()), outline, _ring_profile(width, height), [color], false)
	ring.bend(on_nose)
	_batch.rounded(face, ring, Surfaces.coat(coat))


## 一邊的車燈：黑色燈座、兩顆頭燈和一顆紅色尾燈。
func _add_lights(face: Transform3D, side: float, light: Color) -> void:
	var is_head := light == FrontTrainModel.HEAD_LIGHT
	var housing := RoundMesh.new()
	housing.stack(_flat(Vector2(side * 0.93, 1.72)), RoundMesh.divide(RoundMesh.rectangle(Vector2(0.62, 0.17), 0.08, _corner() + 1), 0.2),
			[Vector2(0.012, 0.0), Vector2(0.004, 0.028), Vector2(-0.012, 0.028), Vector2(-0.018, 0.012)], [STEEL, STEEL, RUBBER])
	housing.bend(on_nose)
	_batch.rounded(face, housing, Surfaces.coat("gloss"))
	for part: Array in [[0.99, 0.058, true], [1.13, 0.058, true], [0.76, 0.05, false]]:
		var is_on: bool = part[2] == is_head
		var color := light if is_on else (LAMP_OFF if part[2] else RED_OFF)
		var place := face * on_nose(Vector2(side * part[0], 1.72))
		var sides := 10 if _is_simple else 18
		var radius: float = part[1]
		var rim := RoundMesh.new()
		rim.stack(Transform3D.IDENTITY, RoundMesh.circle(sides), [Vector2(radius + 0.01, 0.01), Vector2(radius + 0.006, 0.034), Vector2(radius - 0.004, 0.034), Vector2(radius - 0.006, 0.02)], [STEEL], false)
		_batch.rounded(place, rim, Surfaces.coat("steel"))
		var lens := RoundMesh.new()
		lens.stack(Transform3D.IDENTITY, RoundMesh.circle(sides), [Vector2(radius - 0.004, 0.02), Vector2(radius * 0.7, 0.03), Vector2(radius * 0.3, 0.034)], [color])
		_batch.rounded(place, lens, Surfaces.glow() if is_on else Surfaces.coat("gloss"))


func _add_wipers(face: Transform3D) -> void:
	for side: float in [-1.0, 1.0]:
		var line := [Vector2(side * 0.62, 1.9), Vector2(side * 0.72, 2.2), Vector2(side * 0.84, 2.52)]
		var arm := []
		for spot: Vector2 in line:
			arm.append(on_nose(spot) * Vector3(0, 0, 0.045))
		_batch.pipe(face, arm, 0.011, Surfaces.coat("matte"), RUBBER, 4 if _is_simple else 6)
		var blade := []
		for k in 4:
			blade.append(on_nose(Vector2(side * (0.76 + k * 0.045), 2.12 + k * 0.24)) * Vector3(0, 0, 0.03))
		_batch.pipe(face, blade, 0.013, Surfaces.coat("matte"), RUBBER, 4)
		var hub := RoundMesh.new()
		hub.stack(Transform3D.IDENTITY, RoundMesh.circle(8), [Vector2(0.035, 0.0), Vector2(0.03, 0.05)], [RUBBER])
		_batch.rounded(face * on_nose(line[0]), hub, Surfaces.coat("matte"))


## 逃生門的縫、扶手、連結器、排障器和車頂的天線。
func _add_face_details(face: Transform3D) -> void:
	var steel := Surfaces.coat("steel")
	for side: float in [-1.0, 1.0]:
		var seam := []
		for y: float in [0.94, 1.2, 1.5, 1.84]:
			seam.append(on_nose(Vector2(side * 0.33, y)) * Vector3(0, 0, 0.002))
		_batch.pipe(face, seam, 0.006, Surfaces.coat("matte"), RUBBER, 4)
		var grip := []
		for spot: Vector3 in [Vector3(0.42, 1.36, 0.0), Vector3(0.42, 1.37, 0.05), Vector3(0.42, 1.78, 0.05), Vector3(0.42, 1.79, 0.0)]:
			grip.append(on_nose(Vector2(side * spot.x, spot.y)) * Vector3(0, 0, spot.z))
		_batch.pipe(face, grip, 0.012, steel, STEEL, 6)
		# 駕駛室側門旁的扶手。
		var rail := [Vector3(1.4, 1.35, 9.32), Vector3(1.46, 1.37, 9.32), Vector3(1.46, 2.5, 9.32), Vector3(1.4, 2.52, 9.32)]
		_batch.pipe(face, rail.map(func(spot: Vector3) -> Vector3: return Vector3(spot.x * side, spot.y, spot.z - 0.12)), 0.014, steel, STEEL, 6)
		# 空氣軟管。
		_batch.pipe(face, [Vector3(side * 0.34, 0.86, 9.9), Vector3(side * 0.36, 0.74, 10.06), Vector3(side * 0.36, 0.56, 10.08), Vector3(side * 0.33, 0.44, 9.98)], 0.024, Surfaces.coat("matte"), RUBBER, 6)
	var shank := RoundMesh.new()
	shank.stack(Transform3D(Basis.IDENTITY, Vector3(0, 0.76, 9.7)), RoundMesh.rectangle(Vector2(0.2, 0.18), 0.03, 1), [Vector2(0, 0), Vector2(0, 0.38), Vector2(0.07, 0.42), Vector2(0.07, 0.58), Vector2(0.05, 0.6)], [METAL])
	shank.stack(Transform3D(Basis.IDENTITY, Vector3(-0.05, 0.76, 10.3)), RoundMesh.circle(10), [Vector2(0.06, 0), Vector2(0.03, 0.07)], [METAL.darkened(0.3)])
	_batch.rounded(face, shank, Surfaces.coat("metal"))
	var plough := RoundMesh.new()
	plough.stack(Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0, 0.36, 9.72)), RoundMesh.rectangle(Vector2(2.1, 0.22), 0.05, 1), [Vector2(0, 0), Vector2(0, 0.05), Vector2(-0.01, 0.06)], [Color("8d9599")])
	_batch.rounded(face, plough, Surfaces.coat("paint"))
	_batch.block(face.translated_local(Vector3(0.45, 3.86, 8.6)), Vector3(0.05, 0.24, 0.26), Vector2(0.02, 0.1), Surfaces.coat("paint"), RUBBER)


## 側面的窗框和玻璃。side 是 -1（左）或 1（右）。
func add_windows(side: float) -> void:
	for window in WINDOWS:
		var area := Rect2(window.x, WINDOW_LOW, window.y - window.x, WINDOW_HIGH - WINDOW_LOW)
		_add_side_glass(_on_side(side, 1.404), side, area, 0.0)
		_add_side_ring(_on_side(side, 1.4), area, 0.07, 0.035, 0.016, TRIM, "metal")
		if not _is_simple:
			# 上半截可以往下拉的窗，中間有一條橫框。
			_batch.box(_on_side(side, 1.405) * _at(area.get_center().x, WINDOW_LOW + 0.62, 0), Vector3(area.size.x, 0.028, 0.018), Surfaces.coat("metal"), TRIM)


## 門框、門檻和上面的滴水條。
func add_door_frame(side: float, spot: float) -> void:
	var wall := _on_side(side, 1.4)
	_add_side_ring(wall, Rect2(spot - 0.67, DOOR_LOW - 0.02, 1.34, DOOR_HIGH - DOOR_LOW + 0.03), 0.05, 0.03, 0.012, TRIM, "metal")
	_batch.box(wall * _at(spot, DOOR_HIGH + 0.075, 0.02), Vector3(1.62, 0.03, 0.06), Surfaces.coat("paint"), STEEL)
	_batch.box(wall * _at(spot, 0.95, 0.025), Vector3(1.42, 0.05, 0.07), Surfaces.coat("steel"), STEEL)


## 一片門：微微凸出的門板、圓角小窗、橡膠邊和把手。原點在門片中央的地面高度，center 是它在車身上的位置。
func add_leaf(place: Transform3D, side: float, center: float, way: float) -> void:
	var half := FrontTrainModel.DOOR_LEAF_M / 2.0
	var middle := (DOOR_LOW + DOOR_HIGH) / 2.0
	var mirror := -side
	var picture_at := func(point: Vector3) -> Vector2: return side_uv(side, center + point.x * mirror, point.y)
	var leaf := RoundMesh.new()
	leaf.stack(_at(0, middle, 0), RoundMesh.rectangle(Vector2(half * 2.0 - 0.008, DOOR_HIGH - DOOR_LOW), 0.03, 1), [Vector2(0, -0.02), Vector2(0, 0.018), Vector2(-0.006, 0.024)], [PLAIN])
	_batch.rounded(place, leaf, _skin(), picture_at)
	_add_side_glass(place * _at(0, 0, 0.027), side, DOOR_PANE, center)
	_add_side_ring(place * _at(0, 0, 0.024), DOOR_PANE, 0.07, 0.022, 0.012, RUBBER, "matte")
	# 門片中間對齊處的橡膠。
	_batch.box(place * _at(-way * mirror * (half - 0.012), middle, 0.018), Vector3(0.024, DOOR_HIGH - DOOR_LOW, 0.024), Surfaces.coat("matte"), RUBBER)
	if not _is_simple:
		var grip := RoundMesh.new()
		grip.stack(_at(-way * mirror * (half - 0.09), 1.72, 0.022), RoundMesh.rectangle(Vector2(0.05, 0.16), 0.02, 2), [Vector2(0.004, 0), Vector2(0, 0.012), Vector2(-0.012, 0.012), Vector2(-0.016, 0.004)], [STEEL, STEEL, RUBBER])
		_batch.rounded(place, grip, Surfaces.coat("gloss"))


## 車頂的冷氣、通風器和走道上的防滑板。
func add_roof_fittings(has_pantograph: bool) -> void:
	var cooler := Color("c3c8c9")
	for z: float in ([-6.2, 6.2] if has_pantograph else [-4.8, 4.8]):
		var place := Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0, 3.7, z))
		var unit := RoundMesh.new()
		unit.stack(Transform3D.IDENTITY, RoundMesh.rectangle(Vector2(1.95, 3.0), 0.22, _corner()), [Vector2(0, 0), Vector2(0, 0.17), Vector2(-0.05, 0.27), Vector2(-0.14, 0.32)], [cooler])
		for side: float in [-0.45, 0.45]:
			for along: float in [-0.72, 0.72]:
				var fan := _at(side, along, 0.32)
				unit.stack(fan, RoundMesh.circle(10 if _is_simple else 16), [Vector2(0.31, 0), Vector2(0.3, 0.035), Vector2(0.26, 0.035), Vector2(0.25, 0.01)], [cooler.darkened(0.15), cooler.darkened(0.15), Color("33383c")])
				if not _is_simple:
					for k in 3:
						_batch.box(place * fan * Transform3D(Basis(Vector3.BACK, k * PI / 3.0), Vector3(0, 0, 0.03)), Vector3(0.54, 0.012, 0.01), Surfaces.coat("metal"), cooler)
		_batch.rounded(place, unit, Surfaces.coat("paint"))
		if not _is_simple:
			for side: float in [-1.0, 1.0]:
				for k in 5:
					_batch.box(_at(side * 0.98, 3.75 + k * 0.026, z), Vector3(0.012, 0.012, 2.3), Surfaces.coat("matte"), UNDER)
	for z: float in ([] if has_pantograph else [-1.2, 1.2]):
		var vent := RoundMesh.new()
		vent.stack(Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0, 3.72, z)), RoundMesh.rectangle(Vector2(0.8, 0.9), 0.1, _corner()), [Vector2(0, 0), Vector2(0, 0.1), Vector2(-0.07, 0.17)], [cooler])
		_batch.rounded(Transform3D.IDENTITY, vent, Surfaces.coat("paint"))


func _add_side_glass(wall: Transform3D, side: float, area: Rect2, center: float) -> void:
	var end := area.end
	var corners := [Vector3(area.position.x, area.position.y, 0), Vector3(end.x, area.position.y, 0), Vector3(end.x, end.y, 0), Vector3(area.position.x, end.y, 0)]
	_batch.trapezoid(wall, corners, _glass("train_side"), PLAIN, corners.map(func(spot: Vector3) -> Vector2: return side_uv(side, center - side * spot.x, spot.y)))


func _add_side_ring(wall: Transform3D, area: Rect2, corner: float, width: float, height: float, color: Color, coat: String) -> void:
	var ring := RoundMesh.new()
	ring.stack(_flat(area.get_center()), RoundMesh.rectangle(area.size, corner, _corner()), _ring_profile(width, height), [color], false)
	_batch.rounded(wall, ring, Surfaces.coat(coat))


## 側面牆上的座標：x 沿著車身往右（從外面看），y 是高度，z 朝外。
static func _on_side(side: float, x: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, side * PI / 2.0), Vector3(side * x, 0, 0))


static func _ring_profile(width: float, height: float) -> Array[Vector2]:
	return [Vector2(width, 0), Vector2(width - height * 0.4, height), Vector2(0.0, height), Vector2(-height * 0.3, 0)]


## 車身側面某個位置在貼圖上的座標。
static func side_uv(side: float, z: float, y: float) -> Vector2:
	return Vector2(0.5 - side * z / FrontTrainModel.CAR_LENGTH_M, 1.0 - (y - PICTURE_BOTTOM) / PICTURE_HEIGHT)


static func front_uv(spot: Vector3) -> Vector2:
	return Vector2((spot.x + 1.4) / 2.8, 1.0 - (spot.y - PICTURE_BOTTOM) / PICTURE_HEIGHT)


static func _in_metres(grid: Array) -> Array:
	return grid.map(func(line: Array) -> Array: return line.map(func(spot: Vector3) -> Vector2: return Vector2(spot.x + spot.y, spot.z + spot.y * 0.3)))


func _skin() -> Material:
	return Surfaces.picture("train_side", 0.32, 0.15, _is_lit)


func _glass(picture: String) -> Material:
	return Surfaces.window(picture, _is_lit)


func _corner() -> int:
	return 2 if _is_simple else 4


static func _flat(center: Vector2) -> Transform3D:
	return _at(center.x, center.y, 0)


static func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))
