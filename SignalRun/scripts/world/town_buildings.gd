class_name TownBuildings
extends RefCounted
## 鐵路旁的日本街道建築。模型是 Kobo Assets 的授權素材，放在 assets/licensed/japanese_town/，不能放上公開的 GitHub。
## 沒有這個資料夾時 is_installed 是 false，TrackWorld 會改用原本的簡單房子。
## 近處是立體模型，遠處換成貼了照片的盒子，一整段路只要畫一次。

const FOLDER := "res://assets/licensed/japanese_town/"
## 前排：靠近車站多是商店和窄大樓，離車站遠的多是住家。數字是抽中的機會。
const HOMES := {
	"house_tile": 3, "house_tile_b": 3, "house_tile_c": 3, "house_modern": 3, "house_modern_b": 3, "house_modern_c": 3,
	"shop_house": 1, "kanban_shop": 1, "wooden": 1, "wooden_b": 1, "warehouse": 1,
}
const SHOPS := {
	"shop_house": 3, "shop_house_b": 3, "shop_house_c": 3, "kanban_shop": 2, "kanban_shop_b": 2, "kanban_shop_c": 2,
	"pencil": 2, "pencil_b": 2, "tenant": 1, "tenant_b": 1, "house_modern_b": 1, "house_tile": 1, "parking": 1,
}
## 後排的大樓，只在車站附近，照順序輪流用。
const TOWERS := ["office", "mansion_5f", "tenant", "danchi_4f", "office_b", "mansion_5f_b", "mansion_10f", "tenant_b"]
const TOWER_PITCH_M := 88.0
const TOWER_TOWN := 0.55
const SHOP_TOWN := 0.6
## 房子正面離本線多遠。左邊在馬路外側，右邊在對向軌道外側。
const FRONT_LEFT := 32.8
const FRONT_RIGHT := 21.0
const TOWER_BACK_M := 21.0
## 一小段路的近處模型一起出現、一起消失。
const CHUNK_M := 80.0
## 面數超過這麼多的，流暢畫質只用遠處的樣子。
const SIMPLE_MAX_FACES := 5000
## 原本的模型超過這麼多面時，每種畫質都用簡化版，離鐵路遠看不出差別。
const FULL_MAX_FACES := 10000
const NEAR_M := { "smooth": 90.0, "standard": 170.0, "fine": 240.0 }

var _world: TrackWorld
var _route: Route
var _lights_on: bool
var _random := RandomNumberGenerator.new()
## 每一段路: {模型名稱: 位置}。
var _chunks := {}
## 已經有房子的範圍：[哪一側, 從幾公尺, 到幾公尺, 離本線多遠, 到多遠]。
var _taken: Array[Array] = []
## 每一段路已經蓋了房子的四個角。
var _plots := {}


static func is_installed() -> bool:
	return ResourceLoader.exists(FOLDER + "house_tile.res") and ResourceLoader.exists(FOLDER + "far.png")


func plan(world: TrackWorld, route: Route, lights_on: bool) -> void:
	_world = world
	_route = route
	_lights_on = lights_on
	_random.seed = 20261227
	for side: float in [-1.0, 1.0]:
		_plan_front(side)
		_plan_towers(side)


## 這裡是不是房子，或離房子太近，不能種樹。
func is_taken(side: float, distance: float, away: float) -> bool:
	for area in _taken:
		if area[0] == side and distance > area[1] - 2.0 and distance < area[2] + 2.0 and away > area[3] - 2.0 and away < area[4] + 2.0:
			return true
	return false


func _plan_front(side: float) -> void:
	var distance := TrackGeometry.START_M + 20.0
	var front := FRONT_LEFT if side < 0.0 else FRONT_RIGHT
	while distance < _world.geometry.end_m - 40.0:
		var town := _world.town_density(_route, distance)
		if _random.randf() > town:
			distance += _random.randf_range(8.0, 16.0)
			continue
		var kind := _pick(SHOPS if town > SHOP_TOWN else HOMES)
		var size := _size_of(kind)
		var is_home := kind.begins_with("house") or kind.begins_with("wooden")
		var set_back := _random.randf_range(1.0, 4.0) if is_home else _random.randf_range(0.0, 0.8)
		# 彎道內側的房子會靠得比較近，所以留一點空間。
		var gap := _random.randf_range(2.0, 5.0) if is_home else _random.randf_range(1.0, 2.2)
		var middle := distance + size.x / 2.0
		if _is_clear(middle, size.x / 2.0):
			_put(kind, side, middle, front + set_back, size)
		distance += size.x + gap


func _plan_towers(side: float) -> void:
	var distance := TrackGeometry.START_M + (60.0 if side < 0.0 else 85.0)
	var front := (FRONT_LEFT if side < 0.0 else FRONT_RIGHT) + TOWER_BACK_M
	var turn := 0 if side < 0.0 else 3
	while distance < _world.geometry.end_m - 60.0:
		if _world.town_density(_route, distance) > TOWER_TOWN:
			var kind: String = TOWERS[turn % TOWERS.size()]
			var size := _size_of(kind)
			var away := front + _random.randf_range(0.0, 8.0)
			if _is_clear(distance, size.x / 2.0) and _is_free(side, distance, away, size):
				_put(kind, side, distance, away, size)
				turn += 1
		distance += TOWER_PITCH_M + _random.randf_range(-8.0, 8.0)


## 前面有很深的停車場時，後面放不下大樓。
func _is_free(side: float, middle: float, away: float, size: Vector3) -> bool:
	for area in _taken:
		if area[0] == side and middle + size.x / 2.0 > area[1] and middle - size.x / 2.0 < area[2] and away < area[4] + 1.5 and away + size.z > area[3]:
			return false
	return true


## 彎道內側的房子會越靠越近，碰到已經蓋好的就不蓋。
func _is_crowded(plot: PackedVector2Array, chunk: int) -> bool:
	for near in range(chunk - 1, chunk + 2):
		for other: PackedVector2Array in _plots.get(near, []):
			if plot[0].distance_squared_to(other[0]) < 3600.0 and not Geometry2D.intersect_polygons(plot, other).is_empty():
				return true
	if not _plots.has(chunk):
		_plots[chunk] = []
	_plots[chunk].append(plot)
	return false


## 平交道的馬路和變電所旁邊要空出來。
func _is_clear(middle: float, half: float) -> bool:
	for place: float in _route.crossings + _route.substations:
		if absf(middle - place) < half + 12.0:
			return false
	return true


## 正面朝向鐵路，房子不會跟著坡度傾斜。
func _put(kind: String, side: float, middle: float, away: float, size: Vector3) -> void:
	var track := _world.geometry.at(middle)
	var ahead := -track.basis.z
	var across := Vector3(-ahead.z, 0, ahead.x).normalized()
	var facing := -side * across
	var place := Transform3D(Basis(Vector3.UP.cross(facing), Vector3.UP, facing), track.origin + side * away * across + Vector3(0, TrackWorld.GROUND_Y - 0.05, 0))
	var plot := PackedVector2Array()
	for corner: Vector2 in [Vector2(-0.5, 0), Vector2(0.5, 0), Vector2(0.5, -1), Vector2(-0.5, -1)]:
		var spot := place * Vector3(corner.x * size.x, 0, corner.y * size.z)
		plot.append(Vector2(spot.x, spot.z))
	if _is_crowded(plot, floori(middle / CHUNK_M)):
		return
	_taken.append([side, middle - size.x / 2.0, middle + size.x / 2.0, away, away + size.z])
	var key := Vector2i(floori(middle / CHUNK_M), int(side))
	if not _chunks.has(key):
		_chunks[key] = {}
	if not _chunks[key].has(kind):
		_chunks[key][kind] = []
	_chunks[key][kind].append(place)
	_world.add_yard(place.translated_local(Vector3(0, 0, -size.z / 2.0)), Vector2(size.x + 1.0, size.z + 2.4))


func build() -> void:
	var near_m: float = NEAR_M[Quality.level()]
	var walls := Surfaces.shader("town")
	walls.set_shader_parameter("grime", Surfaces.texture("grime.jpg"))
	walls.set_shader_parameter("night", 1.0 if _lights_on else 0.0)
	var photo := Surfaces.town_photo(FOLDER, _lights_on)
	for key: Vector2i in _chunks:
		_build_chunk(_chunks[key], near_m, walls, photo)
	_chunks.clear()


func _build_chunk(kinds: Dictionary, near_m: float, walls: Material, photo: Material) -> void:
	var origin: Vector3 = kinds.values()[0][0].origin
	var bounds := AABB()
	for kind: String in kinds:
		for place: Transform3D in kinds[kind]:
			var one := place.translated(-origin) * _far_mesh(kind).get_aabb()
			bounds = one if bounds.size == Vector3.ZERO else bounds.merge(one)
	# 近處和遠處的模型用同樣的範圍，切換的距離才會一樣，不會重疊或破洞。
	var far := SurfaceTool.new()
	var always := SurfaceTool.new()
	var has_far := false
	var has_always := false
	for kind: String in kinds:
		var mesh := _near_mesh(kind)
		for place: Transform3D in kinds[kind]:
			if mesh == null:
				always.append_from(_far_mesh(kind), 0, place.translated(-origin))
				has_always = true
			else:
				far.append_from(_far_mesh(kind), 0, place.translated(-origin))
				has_far = true
		if mesh != null:
			var copies := MultiMesh.new()
			copies.transform_format = MultiMesh.TRANSFORM_3D
			copies.mesh = mesh
			copies.instance_count = kinds[kind].size()
			for i in copies.instance_count:
				copies.set_instance_transform(i, kinds[kind][i].translated(-origin))
			var node := MultiMeshInstance3D.new()
			node.multimesh = copies
			node.material_override = walls
			_place(node, origin, bounds, 0.0, near_m)
	if has_far:
		_place(_boxes(far, photo), origin, bounds, near_m, Quality.view_m() + CHUNK_M)
	if has_always:
		_place(_boxes(always, photo), origin, bounds, 0.0, Quality.view_m() + CHUNK_M)


func _boxes(tool: SurfaceTool, photo: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = photo
	return node


func _place(node: GeometryInstance3D, origin: Vector3, bounds: AABB, from_m: float, to_m: float) -> void:
	node.position = origin
	node.custom_aabb = bounds
	node.visibility_range_begin = from_m
	node.visibility_range_end = to_m
	_world.add_child(node)


func _pick(chances: Dictionary) -> String:
	var total := 0
	for chance: int in chances.values():
		total += chance
	var left := _random.randi_range(1, total)
	for kind: String in chances:
		left -= chances[kind]
		if left <= 0:
			return kind
	return chances.keys()[0]


## 寬、高、深。遠處用的盒子和模型一樣大。
static func _size_of(kind: String) -> Vector3:
	return _far_mesh(kind).get_aabb().size


static func _far_mesh(kind: String) -> ArrayMesh:
	return load(FOLDER + kind + "_far.res")


## 流暢畫質用簡化版，還是太重的回傳 null，只用遠處的樣子。
static func _near_mesh(kind: String) -> ArrayMesh:
	var mesh: ArrayMesh = load(FOLDER + kind + ".res")
	if (Quality.is_simple() or faces_of(mesh) > FULL_MAX_FACES) and ResourceLoader.exists(FOLDER + kind + "_light.res"):
		mesh = load(FOLDER + kind + "_light.res")
	return null if Quality.is_simple() and faces_of(mesh) > SIMPLE_MAX_FACES else mesh


static func faces_of(mesh: ArrayMesh) -> int:
	return mesh.surface_get_array_index_len(0) / 3
