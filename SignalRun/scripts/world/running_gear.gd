class_name RunningGear
extends RefCounted
## 車底：轉向架、彈簧、煞車、機器箱和風缸，還有會轉的車軸。

const FRAME := Color("4f575d")
const DARK := Color("3a4046")
const RUBBER := Color("17191c")
const SPRING := Color("8a3b30")
const STEEL := Color("9aa1a5")
const BOGIES: Array[float] = [-6.8, 6.8]
const AXLES: Array[float] = [-1.05, 1.05]
const WHEEL_Y := TrackWorld.RAIL_TOP + FrontTrainModel.WHEEL_RADIUS
## 沿著車身放的機器箱：[左右, 前後, 長度]。
const BOXES := [[-1, -2.6, 1.5], [-1, -0.6, 1.9], [-1, 1.9, 2.2], [1, -2.2, 2.4], [1, 0.7, 2.0], [1, 2.7, 1.2]]


## 遠遠看的簡單版本，只有方塊。
static func add_far(batch: MeshBatch) -> void:
	var paint := Surfaces.coat("paint")
	for part: Array in BOXES:
		batch.box(_at(part[0] * 0.85, 0.62, part[1]), Vector3(0.8, 0.5, part[2]), paint, DARK.lightened(0.08))
	for bogie in BOGIES:
		for side: float in [-1.0, 1.0]:
			batch.box(_at(side * 0.98, 0.62, bogie), Vector3(0.12, 0.2, 2.7), paint, FRAME)
			batch.box(_at(side * 0.98, 0.84, bogie), Vector3(0.24, 0.24, 0.6), Surfaces.coat("matte"), RUBBER)
			for axle in AXLES:
				batch.box(_at(side * 0.98, 0.72, bogie + axle), Vector3(0.16, 0.24, 0.26), paint, DARK)


static func add_near(batch: MeshBatch) -> void:
	var is_simple := Quality.is_simple()
	for part: Array in BOXES:
		_add_machine(batch, part[0], part[1], part[2], is_simple)
	for bogie in BOGIES:
		_add_bogie(batch, bogie, is_simple)
	# 兩支風缸和沿著車底走的管線。
	for x: float in [-0.3, 0.3]:
		var tank := RoundMesh.new()
		tank.stack(_at(x, 0.62, 3.4), RoundMesh.circle(8 if is_simple else 14), [Vector2(0.05, 0), Vector2(0.15, 0.03), Vector2(0.19, 0.1), Vector2(0.19, 1.0), Vector2(0.15, 1.07), Vector2(0.05, 1.1)], [DARK.lightened(0.2)])
		batch.rounded(Transform3D.IDENTITY, tank, Surfaces.coat("paint"))
	if not is_simple:
		for side: float in [-1.0, 1.0]:
			for k in 2:
				batch.pipe(Transform3D.IDENTITY, [Vector3(side * (1.29 - k * 0.05), 0.86 - k * 0.03, -4.9), Vector3(side * (1.29 - k * 0.05), 0.86 - k * 0.03, 4.9)], 0.016, Surfaces.coat("metal"), STEEL, 6)


## 有圓角、散熱孔、蓋板和鎖扣的機器箱。
static func _add_machine(batch: MeshBatch, side: float, z: float, length: float, is_simple: bool) -> void:
	var wall := Transform3D(Basis(Vector3.UP, side * PI / 2.0), Vector3(side * 0.45, 0.6, z))
	var case := RoundMesh.new()
	case.stack(Transform3D.IDENTITY, RoundMesh.rectangle(Vector2(length, 0.54), 0.04, 1), [Vector2(0, 0), Vector2(0, 0.78), Vector2(-0.02, 0.8)], [DARK.lightened(0.1)])
	var lids := maxi(1, roundi(length / 0.75))
	for i in 0 if is_simple else lids:
		var x := (i + 0.5) * length / lids - length / 2.0
		case.stack(_at(x, 0, 0.8), RoundMesh.rectangle(Vector2(length / lids - 0.08, 0.42), 0.03, 1), [Vector2(0, 0), Vector2(-0.006, 0.014)], [DARK.lightened(0.2)])
		if (i + roundi(z * 10.0)) % 2 == 0:
			for k in 5:
				batch.box(wall * _at(x, -0.12 + k * 0.05, 0.818), Vector3(length / lids - 0.2, 0.02, 0.012), Surfaces.coat("matte"), RUBBER)
		else:
			for way: float in [-0.12, 0.12]:
				batch.box(wall * _at(x + way, 0.15, 0.82), Vector3(0.04, 0.07, 0.014), Surfaces.coat("steel"), STEEL)
	batch.rounded(wall, case, Surfaces.coat("paint"))


static func _add_bogie(batch: MeshBatch, bogie: float, is_simple: bool) -> void:
	var paint := Surfaces.coat("paint")
	var sides := 8 if is_simple else 14
	batch.box(_at(0, 0.66, bogie), Vector3(1.9, 0.18, 0.46), paint, DARK)
	for side: float in [-1.0, 1.0]:
		var wall := Transform3D(Basis(Vector3.UP, side * PI / 2.0), Vector3(side * 0.93, 0, bogie))
		# 側樑中間低、兩端高，像彎下來的弓。
		var low := [Vector2(-1.36, 0.72), Vector2(-0.8, 0.72), Vector2(-0.45, 0.5), Vector2(0.45, 0.5), Vector2(0.8, 0.72), Vector2(1.36, 0.72)]
		for i in low.size() - 1:
			_add_beam(batch, wall, low[i], low[i + 1], paint)
		_add_air_spring(batch, side, bogie, sides, is_simple)
		for axle in AXLES:
			_add_axle_box(batch, wall, axle * -side, sides, is_simple)
		if not is_simple:
			# 防止左右搖晃的避震器。
			batch.pipe(wall, [Vector3(-0.42, 0.78, 0.2), Vector3(0.1, 0.78, 0.2)], 0.035, Surfaces.coat("metal"), STEEL, 8)
			batch.pipe(wall, [Vector3(0.1, 0.78, 0.2), Vector3(0.42, 0.78, 0.2)], 0.018, Surfaces.coat("steel"), STEEL.lightened(0.3), 6)


## 側樑的一段，上下平行，正面朝外。
static func _add_beam(batch: MeshBatch, wall: Transform3D, a: Vector2, b: Vector2, material: Material) -> void:
	var up := Vector3(0, 0.17, 0)
	var out := Vector3(0, 0, 0.14)
	var from := Vector3(a.x, a.y, 0)
	var to := Vector3(b.x, b.y, 0)
	batch.panel(wall, [from + out, to + out, to + out + up, from + out + up], material, FRAME)
	batch.panel(wall, [from + out + up, to + out + up, to + up, from + up], material, FRAME.lightened(0.15))
	batch.panel(wall, [from, to, to + out, from + out], material, FRAME.darkened(0.3))


## 支撐車身的空氣彈簧，一圈一圈的橡膠。
static func _add_air_spring(batch: MeshBatch, side: float, bogie: float, sides: int, is_simple: bool) -> void:
	var profile: Array[Vector2] = [Vector2(0.24, 0.0), Vector2(0.27, 0.05), Vector2(0.24, 0.1), Vector2(0.27, 0.15), Vector2(0.23, 0.21)]
	if is_simple:
		profile = [Vector2(0.25, 0.0), Vector2(0.25, 0.21)]
	var spring := RoundMesh.new()
	spring.stack(Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(side * 0.98, 0.67, bogie)), RoundMesh.circle(sides), profile, [RUBBER], false)
	batch.rounded(Transform3D.IDENTITY, spring, Surfaces.coat("matte"))


## 車軸兩端的軸箱和上面的螺旋彈簧。
static func _add_axle_box(batch: MeshBatch, wall: Transform3D, x: float, sides: int, is_simple: bool) -> void:
	var box := RoundMesh.new()
	box.stack(_at(x, WHEEL_Y, 0.02), RoundMesh.rectangle(Vector2(0.36, 0.26), 0.06, 1), [Vector2(0, 0), Vector2(0, 0.13), Vector2(-0.02, 0.15)], [DARK.lightened(0.1)])
	box.stack(_at(x, WHEEL_Y, 0.17), RoundMesh.circle(sides), [Vector2(0.11, 0), Vector2(0.105, 0.04), Vector2(0.09, 0.05)], [STEEL])
	batch.rounded(wall, box, Surfaces.coat("paint"))
	for way: float in [-0.24, 0.24]:
		var place := wall * _at(x + way, 0, 0.1)
		if is_simple:
			batch.tube(place * _at(0, 0.62, 0), 0.06, 0.24, Surfaces.coat("paint"), SPRING, 6)
			continue
		var coil := []
		for k in 25:
			coil.append(Vector3(0, 0.5 + k * 0.01, 0) + Vector3(0.055, 0, 0).rotated(Vector3.UP, k * TAU / 6.0))
		batch.pipe(place, coil, 0.014, Surfaces.coat("paint"), SPRING, 4)
		batch.tube(place * _at(0, 0.49, 0), 0.08, 0.03, Surfaces.coat("paint"), DARK, 8)


## 一根車軸和兩個車輪，輪盤上的圓孔讓人看得出在轉。
static func make_axle() -> ArrayMesh:
	var is_simple := Quality.is_simple()
	var batch := MeshBatch.new()
	var across := Basis(Vector3.BACK, PI / 2.0)
	var radius := FrontTrainModel.WHEEL_RADIUS
	batch.tube(Transform3D(across, Vector3.ZERO), 0.07, TrackWorld.RAIL_X * 2.0, Surfaces.coat("metal"), Color("6d767e"), 8)
	for side: float in [-1.0, 1.0]:
		var x := side * TrackWorld.RAIL_X
		var wheel := RoundMesh.new()
		# 內側的輪緣比較大，卡在鋼軌內側。
		var profile: Array[Vector2] = [Vector2(0.1, -0.05), Vector2(radius - 0.05, -0.075), Vector2(radius + 0.028, -0.07), Vector2(radius + 0.028, -0.045), Vector2(radius, -0.03), Vector2(radius - 0.006, 0.06), Vector2(radius - 0.06, 0.06), Vector2(radius - 0.075, 0.03), Vector2(0.15, 0.03), Vector2(0.13, 0.07), Vector2(0.09, 0.07)]
		wheel.stack(Transform3D(Basis(Vector3.UP, side * PI / 2.0), Vector3(x, 0, 0)), RoundMesh.circle(14 if is_simple else 24), profile,
				[Color("6b6660"), Color("6b6660"), Color("6b6660"), STEEL, Color("c4c9cc"), STEEL, Color("6b6660"), Color("6b6660"), DARK])
		batch.rounded(Transform3D.IDENTITY, wheel, Surfaces.coat("metal"))
		for i in 4:
			var hole := Vector3(x + side * 0.025, 0, 0) + Vector3(0, 0.24, 0).rotated(Vector3.RIGHT, i * TAU / 4.0)
			batch.tube(Transform3D(across, hole), 0.05, 0.02, Surfaces.coat("matte"), RUBBER, 8)
	return batch.to_mesh()


static func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))
