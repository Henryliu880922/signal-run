class_name PersonModel
extends RefCounted
## 乘客的模型：頭、五官、頭髮、上衣、手臂、褲子或裙子、鞋子，有的人還背包包。
## 面向 -Z。站著的人原點在腳底，坐著的人原點在椅面。整個人只用一份材質。

const CLOTHES: Array[Color] = [Color("35506e"), Color("8c3f3f"), Color("d6d2c4"), Color("4a5b45"), Color("2b2d33"), Color("b98a4a"), Color("6a7f94"), Color("e8e6e0")]
const PANTS: Array[Color] = [Color("23262d"), Color("3a4a63"), Color("5b5348"), Color("2e3338")]
const HAIR: Array[Color] = [Color("1b1613"), Color("2c211a"), Color("4a3524"), Color("8d8a86")]
const SKIN: Array[Color] = [Color("e6bf9f"), Color("d9aa85"), Color("efcfb4")]
const SHOE := Color("1c1c1f")
const KINDS := 12
const EYE_WHITE := Color("f4f1ea")
const GLASSES := Color("24262a")
## 頭的中心比肩膀高多少，以及頭的寬、高、深（半徑）。
const HEAD_ABOVE_HIP := 0.71
const HEAD_RADII := Vector3(0.088, 0.122, 0.105)
const HEAD_Z := -0.015


static func make_all(is_sitting: bool, material: Material, has_face := true) -> Array[ArrayMesh]:
	var meshes: Array[ArrayMesh] = []
	for i in KINDS:
		meshes.append(make(i, is_sitting, material, has_face))
	return meshes


## 只有五官，給站著的人用。月台上人多，走近才需要畫。
static func make_faces(material: Material) -> Array[ArrayMesh]:
	var meshes: Array[ArrayMesh] = []
	for i in KINDS:
		var batch := MeshBatch.new()
		var look := _look(i)
		_add_face(batch, 0.86 + HEAD_ABOVE_HIP, i, look["skin"], look["hair"], material)
		meshes.append(batch.to_mesh())
	return meshes


## 同一個編號的褲子、膚色和髮色每次都一樣。
static func _look(number: int) -> Dictionary:
	var random := RandomNumberGenerator.new()
	random.seed = 100 + number
	return {
		"pants": PANTS[random.randi_range(0, PANTS.size() - 1)],
		"skin": SKIN[random.randi_range(0, SKIN.size() - 1)],
		"hair": HAIR[random.randi_range(0, HAIR.size() - 1)],
	}


## 同一個編號每次做出來的人都一樣。
static func make(number: int, is_sitting: bool, material: Material, has_face := true) -> ArrayMesh:
	var look := _look(number)
	var batch := MeshBatch.new()
	var shirt: Color = CLOTHES[number % CLOTHES.size()]
	var pants: Color = look["pants"]
	var skin: Color = look["skin"]
	var hair: Color = look["hair"]
	var has_skirt := number % 3 == 1
	var hip := 0.08 if is_sitting else 0.86
	for side: float in [-1.0, 1.0]:
		var x := side * 0.09
		var leg := skin if has_skirt else pants
		if is_sitting:
			_limb(batch, Vector3(x, 0.07, 0.0), Vector3(x, 0.06, -0.44), 0.075, 0.06, pants, material)
			_limb(batch, Vector3(x, 0.06, -0.43), Vector3(x, -0.36, -0.46), 0.055, 0.042, leg, material)
			_block(batch, Vector3(x, -0.40, -0.51), Vector3(0.085, 0.07, 0.24), SHOE, material)
			_limb(batch, Vector3(side * 0.215, 0.5, 0.0), Vector3(side * 0.23, 0.26, -0.06), 0.05, 0.042, shirt, material)
			_limb(batch, Vector3(side * 0.23, 0.26, -0.06), Vector3(side * 0.08, 0.17, -0.28), 0.042, 0.032, shirt, material)
			_ball(batch, Vector3(side * 0.07, 0.17, -0.3), Vector3(0.04, 0.04, 0.05), skin, material)
		else:
			_limb(batch, Vector3(x, hip, 0), Vector3(x, 0.46, 0.01), 0.08, 0.06, leg, material)
			_limb(batch, Vector3(x, 0.46, 0.01), Vector3(x, 0.06, 0.02), 0.058, 0.042, leg, material)
			_block(batch, Vector3(x, 0.035, -0.03), Vector3(0.085, 0.07, 0.25), SHOE, material)
			var bent := side > 0.0 and number % 2 == 0
			var elbow := Vector3(side * 0.245, hip + 0.22, 0.02)
			# 有些人拿著手機，手臂彎起來。
			var hand := Vector3(0.1, hip + 0.32, -0.26) if bent else Vector3(side * 0.25, hip - 0.03, -0.03)
			_limb(batch, Vector3(side * 0.205, hip + 0.49, 0), elbow, 0.05, 0.043, shirt, material)
			_limb(batch, elbow, hand, 0.042, 0.032, shirt, material)
			_ball(batch, hand, Vector3(0.04, 0.05, 0.04), skin, material)
			if bent:
				_block(batch, hand + Vector3(0, 0.05, -0.03), Vector3(0.07, 0.13, 0.012), Color("15171b"), material)
	if has_skirt and not is_sitting:
		_limb(batch, Vector3(0, hip + 0.12, 0), Vector3(0, 0.44, 0), 0.13, 0.21, pants, material)
	# 上半身由腰往肩膀變寬。
	_limb(batch, Vector3(0, hip - 0.03, 0), Vector3(0, hip + 0.18, 0), 0.155, 0.145, pants if not has_skirt else shirt, material, 0.72)
	_limb(batch, Vector3(0, hip + 0.08, 0), Vector3(0, hip + 0.46, 0), 0.15, 0.2, shirt, material, 0.62)
	_ball(batch, Vector3(0, hip + 0.47, 0), Vector3(0.225, 0.075, 0.115), shirt, material)
	_limb(batch, Vector3(0, hip + 0.5, 0), Vector3(0, hip + 0.62, -0.01), 0.052, 0.05, skin, material)
	var head := hip + HEAD_ABOVE_HIP
	_ball(batch, Vector3(0, head, HEAD_Z), HEAD_RADII, skin, material, 14)
	# 下巴和臉頰。
	_ball(batch, Vector3(0, head - 0.062, -0.042), Vector3(0.058, 0.058, 0.064), skin, material, 12)
	_ball(batch, Vector3(0, head + 0.035, 0.018), Vector3(0.1, 0.115, 0.108), hair, material, 12)
	if has_face:
		_add_face(batch, head, number, skin, hair, material)
	if number % 3 == 1:
		_ball(batch, Vector3(0, head - 0.07, 0.06), Vector3(0.095, 0.17, 0.065), hair, material)
	if number % 4 == 0 and not is_sitting:
		_block(batch, Vector3(0, hip + 0.28, 0.2), Vector3(0.29, 0.4, 0.15), Color("2f3b4a"), material)
	elif number % 4 == 2:
		_block(batch, Vector3(0.0 if is_sitting else 0.31, 0.2 if is_sitting else hip - 0.1, -0.22 if is_sitting else 0.0), Vector3(0.3, 0.24, 0.11) if is_sitting else Vector3(0.1, 0.26, 0.32), Color("6b4a33"), material)
	return batch.to_mesh()


## 眼睛、眉毛、鼻子、嘴巴和耳朵。每個人的間距、眉毛和嘴巴略有不同，有的人戴眼鏡。
static func _add_face(batch: MeshBatch, head: float, number: int, skin: Color, hair: Color, material: Material) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 500 + number
	var eye_x := random.randf_range(0.031, 0.036)
	var brow_tilt := random.randf_range(-0.05, 0.16)
	var mouth_width := random.randf_range(0.019, 0.026)
	var is_woman := number % 3 == 1
	var iris := Color("2a1a12").lerp(Color("4d3222"), random.randf())
	var lip := skin.lerp(Color("b2473f"), 0.62 if is_woman else 0.36)
	for side: float in [-1.0, 1.0]:
		var x := side * eye_x
		_ball(batch, _on_face(head, x, 0.008, -0.003), Vector3(0.0155, 0.0085, 0.007), EYE_WHITE, material, 6)
		_ball(batch, _on_face(head, x, 0.008, 0.002), Vector3(0.0075, 0.0082, 0.004), iris, material, 6)
		# 上眼皮。
		var lid := Transform3D(Basis(Vector3.UP, -side * 0.38), _on_face(head, x, 0.0165, 0.001))
		batch.box(lid, Vector3(0.031, 0.0045 if is_woman else 0.003, 0.007), material, hair.darkened(0.4))
		var brow := Transform3D(Basis(Vector3.UP, -side * 0.38) * Basis(Vector3.BACK, -side * brow_tilt), _on_face(head, x * 1.06, 0.036, 0.0))
		batch.box(brow, Vector3(0.034, 0.005 if is_woman else 0.0075, 0.007), material, hair)
		_ball(batch, Vector3(side * 0.087, head - 0.008, 0.002), Vector3(0.011, 0.026, 0.017), skin.darkened(0.06), material, 6)
		# 鼻翼。
		_ball(batch, _on_face(head, side * 0.009, -0.034, 0.003), Vector3(0.0085, 0.0075, 0.009), skin.darkened(0.05), material, 6)
		if number % 5 == 3:
			for edge: float in [-1.0, 1.0]:
				_block(batch, _on_face(head, x, 0.007 + edge * 0.0165, 0.012), Vector3(0.042, 0.0028, 0.003), GLASSES, material)
				_block(batch, _on_face(head, x, 0.007, 0.012) + Vector3(edge * 0.021, 0, 0), Vector3(0.0028, 0.034, 0.003), GLASSES, material)
			_block(batch, Vector3(side * 0.084, head + 0.012, -0.045), Vector3(0.003, 0.004, 0.1), GLASSES, material)
	_ball(batch, _on_face(head, 0, -0.012, 0.0), Vector3(0.0085, 0.028, 0.012), skin, material, 6)
	_ball(batch, _on_face(head, 0, -0.032, 0.007), Vector3(0.0115, 0.0095, 0.012), skin.lightened(0.03), material, 6)
	_ball(batch, _on_face(head, 0, -0.0615, 0.004), Vector3(mouth_width, 0.0042, 0.006), lip.darkened(0.12), material, 6)
	_ball(batch, _on_face(head, 0, -0.0685, 0.004), Vector3(mouth_width * 0.82, 0.0052, 0.007), lip, material, 6)


## 臉的表面上的一點，out 是再往前凸出多少。嘴巴附近的臉由下巴那顆球決定。
static func _on_face(head: float, x: float, y: float, out: float) -> Vector3:
	var inside := 1.0 - pow(x / HEAD_RADII.x, 2.0) - pow(y / HEAD_RADII.y, 2.0)
	var chin := 1.0 - pow(x / 0.058, 2.0) - pow((y + 0.062) / 0.058, 2.0)
	var depth := maxf(HEAD_RADII.z * sqrt(maxf(inside, 0.0)) - HEAD_Z, 0.064 * sqrt(maxf(chin, 0.0)) + 0.042)
	return Vector3(x, head + y, -depth - out)


## 從一點到另一點的圓柱，兩端粗細不同。flat 是前後壓扁的程度。
static func _limb(batch: MeshBatch, from: Vector3, to: Vector3, from_radius: float, to_radius: float, color: Color, material: Material, flat := 1.0) -> void:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = from_radius
	mesh.top_radius = to_radius
	mesh.height = from.distance_to(to)
	mesh.radial_segments = 8
	mesh.rings = 0
	var turn := Basis(Quaternion(Vector3.UP, from.direction_to(to)))
	batch.shape(Transform3D(turn, (from + to) / 2.0).scaled_local(Vector3(1, 1, flat)), mesh, material, color)


static func _ball(batch: MeshBatch, place: Vector3, radii: Vector3, color: Color, material: Material, sides := 10) -> void:
	var mesh := SphereMesh.new()
	mesh.radial_segments = sides
	mesh.rings = floori(sides / 2.0)
	batch.shape(Transform3D(Basis.from_scale(radii * 2.0), place), mesh, material, color)


static func _block(batch: MeshBatch, place: Vector3, size: Vector3, color: Color, material: Material) -> void:
	batch.box(Transform3D(Basis.IDENTITY, place), size, material, color)
