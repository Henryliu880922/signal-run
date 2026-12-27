class_name MeshBatch
extends RefCounted
## 把很多小形狀合成少數幾個模型。同材質又在同一段路的會合在一起，手機畫起來省力。
## 貼圖座標用公尺計算，所以不管多大的東西，材質的粗細都一樣。

const REGION_M := 200.0

## 依材質和區域分開的工具。
var _tools := {}
## 沒有分區時，所有東西合成一個模型。
var _is_split: bool


func _init(is_split := false) -> void:
	_is_split = is_split


func box(place: Transform3D, size: Vector3, material: Material, color := Color.WHITE) -> void:
	block(place, size, Vector2(size.x, size.z), material, color)


## 上面和下面可以不一樣大的方塊。top 是頂面的寬和深，shift 是頂面往前後左右移多少。
func block(place: Transform3D, size: Vector3, top: Vector2, material: Material, color := Color.WHITE, shift := Vector2.ZERO) -> void:
	var low := Vector3(size.x, size.y, size.z) / 2.0
	var high := Vector3(top.x, size.y, top.y) / 2.0
	var move := Vector3(shift.x, 0, shift.y)
	var a := Vector3(-low.x, -low.y, low.z)
	var b := Vector3(low.x, -low.y, low.z)
	var c := Vector3(low.x, -low.y, -low.z)
	var d := Vector3(-low.x, -low.y, -low.z)
	var e := Vector3(-high.x, high.y, high.z) + move
	var f := Vector3(high.x, high.y, high.z) + move
	var g := Vector3(high.x, high.y, -high.z) + move
	var h := Vector3(-high.x, high.y, -high.z) + move
	for face: Array in [[a, b, f, e], [b, c, g, f], [c, d, h, g], [d, a, e, h], [e, f, g, h], [d, c, b, a]]:
		panel(place, face, material, color)


## 四個角依序是左下、右下、右上、左上（從正面看）。uv 沒給時用公尺當貼圖座標。
func panel(place: Transform3D, corners: Array, material: Material, color := Color.WHITE, uv := Rect2()) -> void:
	var across: Vector3 = corners[1] - corners[0]
	var up: Vector3 = corners[3] - corners[0]
	var area := uv
	if not uv.has_area():
		# 每個東西從材質的不同位置開始貼，才不會看起來都一樣。
		area = Rect2(place.origin.x * 0.37 + corners[0].x, place.origin.z * 0.37 + corners[0].z, across.length(), up.length())
	var spots := []
	for corner: Vector2 in [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]:
		spots.append(area.position + corner * area.size)
	trapezoid(place, corners, material, color, spots)


## 和 panel 一樣，但每個角在貼圖上的位置各自指定，梯形的面才不會歪。
func trapezoid(place: Transform3D, corners: Array, material: Material, color: Color, uvs: Array) -> void:
	var tool := _tool_for(place.origin, material)
	var across: Vector3 = corners[1] - corners[0]
	var slant: Vector3 = corners[2] - corners[0]
	var normal := (place.basis * across.cross(slant)).normalized()
	# Godot 的正面是順時針。
	for i: int in [0, 2, 1, 0, 3, 2]:
		tool.set_normal(normal)
		tool.set_uv(uvs[i])
		tool.set_color(color)
		tool.add_vertex(place * corners[i])


## 加入現成的形狀，例如圓柱和圓球。
func shape(place: Transform3D, mesh: PrimitiveMesh, material: Material, color := Color.WHITE) -> void:
	var tool := _tool_for(place.origin, material)
	var arrays := mesh.get_mesh_arrays()
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		tool.set_normal((place.basis * normals[i]).normalized())
		tool.set_uv(uvs[i])
		tool.set_color(color)
		tool.add_vertex(place * vertices[i])


func tube(place: Transform3D, radius: float, length: float, material: Material, color := Color.WHITE, sides := 10) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = sides
	mesh.rings = 0
	shape(place, mesh, material, color)


## 沿著邊緣的形狀做一段長條，section 由左到右，正面朝外。
func strip(place: Transform3D, section: Array, from_z: float, to_z: float, material: Material, color := Color.WHITE) -> void:
	for i in section.size() - 1:
		var a := Vector3(section[i].x, section[i].y, 0)
		var b := Vector3(section[i + 1].x, section[i + 1].y, 0)
		var near := Vector3(0, 0, maxf(from_z, to_z))
		var far := Vector3(0, 0, minf(from_z, to_z))
		panel(place, [a + near, b + near, b + far, a + far], material, color)


## 一格一格的曲面，光影是圓滑的。grid 由下往上一列一列，每列由左到右（從正面看）。
## uvs 和 grid 一樣大。from 和 to 只做其中幾列，不同材質接在一起時光影才連得起來。
func surface(place: Transform3D, grid: Array, uvs: Array, material: Material, color := Color.WHITE, from := 0, to := -1) -> void:
	var tool := _tool_for(place.origin, material)
	var last_row := grid.size() - 1
	var last: int = grid[0].size() - 1
	var normals := []
	for r in grid.size():
		var line := PackedVector3Array()
		for c in last + 1:
			var across: Vector3 = grid[r][mini(c + 1, last)] - grid[r][maxi(c - 1, 0)]
			var up: Vector3 = grid[mini(r + 1, last_row)][c] - grid[maxi(r - 1, 0)][c]
			line.append((place.basis * across.cross(up)).normalized())
		normals.append(line)
	for r in range(from, last_row if to < 0 else to):
		for c in last:
			for spot: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)]:
				var row := r + spot.x
				var column := c + spot.y
				tool.set_normal(normals[row][column])
				tool.set_uv(uvs[row][column])
				tool.set_color(color)
				tool.add_vertex(place * (grid[row][column] as Vector3))


## 沿著一串點彎過去的圓管，轉彎處是圓滑的。is_loop 時頭尾接起來。
func pipe(place: Transform3D, points: Array, radius: float, material: Material, color := Color.WHITE, sides := 8, is_loop := false) -> void:
	var count := points.size()
	var grid := []
	var uvs := []
	var side := Vector3.ZERO
	var length := 0.0
	for i in count + (1 if is_loop else 0):
		var here: Vector3 = points[i % count]
		var before: Vector3 = points[posmod(i - 1, count)] if is_loop or i > 0 else here
		var after: Vector3 = points[(i + 1) % count] if is_loop or i < count - 1 else here
		var along := (after - before).normalized()
		if side == Vector3.ZERO:
			side = along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT)
		side = (side - along * side.dot(along)).normalized()
		var ring := []
		var ring_uv := []
		for k in sides + 1:
			ring.append(here + side.rotated(along, TAU * k / sides) * radius)
			ring_uv.append(Vector2(k * TAU * radius / sides, length))
		grid.append(ring)
		uvs.append(ring_uv)
		length += here.distance_to(after)
	surface(place, grid, uvs, material, color)


## 加入有圓角的零件。picture_at 給頂點在貼圖上的位置，沒給時用公尺當貼圖座標。
func rounded(place: Transform3D, part: RoundMesh, material: Material, picture_at := Callable()) -> void:
	var tool := _tool_for(place.origin, material)
	var arrays := part.arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		var point := points[i]
		var facing := normals[i].abs()
		var uv := Vector2(point.x, point.y)
		if picture_at.is_valid():
			uv = picture_at.call(point)
		elif facing.x > facing.z and facing.x > facing.y:
			uv = Vector2(point.z, point.y)
		elif facing.y > facing.z:
			uv = Vector2(point.x, point.z)
		tool.set_normal((place.basis * normals[i]).normalized())
		tool.set_uv(uv)
		tool.set_color(colors[i])
		tool.add_vertex(place * point)


func to_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for key: Array in _tools:
		_finish(key, mesh)
	return mesh


## 做成節點放進場景。view_m 是看得到多遠，0 是不限制。
func commit(parent: Node3D, view_m: float) -> void:
	var regions := {}
	for key: Array in _tools:
		if not regions.has(key[1]):
			regions[key[1]] = ArrayMesh.new()
		_finish(key, regions[key[1]])
	for region: Vector2i in regions:
		var node := MeshInstance3D.new()
		node.mesh = regions[region]
		if view_m > 0.0:
			node.visibility_range_end = view_m + REGION_M / 2.0
		parent.add_child(node)
	_tools.clear()


func _finish(key: Array, mesh: ArrayMesh) -> void:
	var tool: SurfaceTool = _tools[key]
	var material: Material = key[0]
	if material is StandardMaterial3D and material.normal_enabled:
		tool.generate_tangents()
	tool.index()
	tool.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, material)


func _tool_for(origin: Vector3, material: Material) -> SurfaceTool:
	var region := Vector2i((Vector2(origin.x, origin.z) / REGION_M).floor()) if _is_split else Vector2i.ZERO
	var key := [material, region]
	if not _tools.has(key):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = tool
	return _tools[key]
