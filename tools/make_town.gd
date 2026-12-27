extends SceneTree
## 把 Kobo Assets「Low Poly Japanese Town Buildings」的模型轉成遊戲用的省力版本。
## 用法：godot --rendering-driver opengl3 --path 遊戲專案 --script make_town.gd -- 解壓縮後的 kobo_assets_pack 資料夾
## 近處用的模型：全部合成一個表面，顏色寫在頂點上，不用貼圖。
## 遠處用的模型：把前後左右和屋頂拍成照片，貼在一個盒子上，每棟只有 10 個面。

const OUT := "res://assets/licensed/japanese_town/"
## 名稱: [用哪個檔案, 有沒有簡化版]。
const KINDS := {
	"house_tile": ["tb_house_tile_2f_01", true], "house_tile_b": ["tb_house_tile_2f_01_b", true], "house_tile_c": ["tb_house_tile_2f_01_c", true],
	"house_modern": ["tb_house_modern_2f_01", true], "house_modern_b": ["tb_house_modern_2f_01_b", true], "house_modern_c": ["tb_house_modern_2f_01_c", true],
	"shop_house": ["tb_shop_house_3f_01", true], "shop_house_b": ["tb_shop_house_3f_01_b", true], "shop_house_c": ["tb_shop_house_3f_01_c", true],
	"kanban_shop": ["tb_kanban_shop_2f_01", false], "kanban_shop_b": ["tb_kanban_shop_2f_01_b", false], "kanban_shop_c": ["tb_kanban_shop_2f_01_c", false],
	"pencil": ["tb_pencil_building_6f_01", true], "pencil_b": ["tb_pencil_building_6f_01_b", true],
	"tenant": ["tb_tenant_building_7f_01", true], "tenant_b": ["tb_tenant_building_7f_01_b", true],
	"office": ["tb_office_building_8f_01", true], "office_b": ["tb_office_building_8f_01_b", true],
	"wooden": ["tb_wooden_apartment_2f_01", true], "wooden_b": ["tb_wooden_apartment_2f_01_b", true],
	"warehouse": ["tb_warehouse_workshop_01", true],
	"parking": ["tb_parking_garage_3f_01", true],
	"mansion_5f": ["tb_mansion_5f_01", true], "mansion_5f_b": ["tb_mansion_5f_01_b", true],
	"mansion_10f": ["tb_mansion_10f_01", true],
	"danchi_4f": ["tb_danchi_4f_01", true],
}
const PIXELS_PER_M := 7.0
const ATLAS := Vector2i(2048, 1024)
const GAP := 4
const GRIME_M := 3.2
const CAPTURE := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform float lit = 0.0;
uniform float near_m;
void fragment() {
	float window = step(0.25, COLOR.a) * step(COLOR.a, 0.75);
	float lamp = step(COLOR.a, 0.25);
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	// 凹進去的陽台和門口比較暗。
	float deep = clamp((-VERTEX.z - near_m) / 2.0, 0.0, 1.0);
	vec3 day = paint * (1.0 - 0.4 * deep * (1.0 - max(window, lamp)));
	vec3 glow = paint * (window * vec3(1.0, 0.74, 0.42) + lamp);
	ALBEDO = mix(day, glow, lit);
}
"""

var _palette: Image
var _photo: SubViewport
var _camera: Camera3D
var _model: MeshInstance3D
var _material := ShaderMaterial.new()
var _day := Image.create(ATLAS.x, ATLAS.y, false, Image.FORMAT_RGBA8)
var _lit := Image.create(ATLAS.x, ATLAS.y, false, Image.FORMAT_RGB8)
var _pen := Vector2i(GAP, GAP)
var _row := 0


func _init() -> void:
	await process_frame
	var pack := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_palette = Image.load_from_file(pack + "/palette/palette32_tone.png")
	_setup_photo()
	var sizes := {}
	var shots := []
	for kind: String in KINDS:
		var file: String = KINDS[kind][0]
		var full := _convert(pack + "/models/%s.glb" % file)
		ResourceSaver.save(full, OUT + kind + ".res", ResourceSaver.FLAG_COMPRESS)
		var light := full
		if KINDS[kind][1]:
			light = _convert(pack + "/LODs/%s_LOD1.glb" % file)
			ResourceSaver.save(light, OUT + kind + "_light.res", ResourceSaver.FLAG_COMPRESS)
		var bounds := full.get_aabb()
		sizes[kind] = {"width": snappedf(bounds.size.x, 0.01), "depth": snappedf(bounds.size.z, 0.01), "height": snappedf(bounds.end.y, 0.01), "faces": _faces(full), "light_faces": _faces(light)}
		for side in 5:
			shots.append([kind, full, side])
		print(kind, " ", sizes[kind])
	# 高的先放，貼圖才排得緊。
	shots.sort_custom(func(a: Array, b: Array) -> bool: return _shot_size(a).y > _shot_size(b).y)
	var spots := {}
	for shot: Array in shots:
		spots["%s/%d" % [shot[0], shot[2]]] = await _take(shot[1], shot[2])
	for kind: String in KINDS:
		var full: ArrayMesh = load(OUT + kind + ".res")
		ResourceSaver.save(_far_box(full.get_aabb(), kind, spots), OUT + kind + "_far.res", ResourceSaver.FLAG_COMPRESS)
	print("atlas used ", _pen.y + _row, " of ", ATLAS.y)
	_day.fix_alpha_edges()
	_day.save_png(ProjectSettings.globalize_path(OUT + "far.png"))
	_lit.save_jpg(ProjectSettings.globalize_path(OUT + "far_lit.jpg"), 0.85)
	quit()


## 正面中間的地上當原點，正面朝 +Z。
func _convert(path: String) -> ArrayMesh:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	assert(document.append_from_file(path, state) == OK)
	var root := document.generate_scene(state)
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for node: Node in [root] + root.find_children("*", "", true, false):
		var mesh: Mesh = null
		if node is MeshInstance3D:
			mesh = node.mesh
		elif node is ImporterMeshInstance3D:
			mesh = node.mesh.get_mesh()
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var name := mesh.surface_get_material(i).resource_name
			if name == "Kobo_Shadow":
				continue
			var kind := 0.5 if name.ends_with("_WindowGlow") else (0.0 if name == "Kobo_Emissive" else 1.0)
			var arrays := mesh.surface_get_arrays(i)
			var base := points.size()
			for k in arrays[Mesh.ARRAY_VERTEX].size():
				var point: Vector3 = arrays[Mesh.ARRAY_VERTEX][k]
				var normal: Vector3 = arrays[Mesh.ARRAY_NORMAL][k]
				var uv: Vector2 = arrays[Mesh.ARRAY_TEX_UV][k]
				points.append(point)
				normals.append(normal)
				var color := _palette.get_pixel(clampi(int(uv.x * _palette.get_width()), 0, _palette.get_width() - 1), clampi(int(uv.y * _palette.get_height()), 0, _palette.get_height() - 1))
				colors.append(Color(color, kind))
				var facing := normal.abs()
				uvs.append((Vector2(point.x, point.z) if facing.y > maxf(facing.x, facing.z) else (Vector2(point.z, point.y) if facing.x > facing.z else Vector2(point.x, point.y))) / GRIME_M)
			for k: int in arrays[Mesh.ARRAY_INDEX]:
				indices.append(base + k)
	root.free()
	var low := points[0]
	var high := points[0]
	for point in points:
		low = low.min(point)
		high = high.max(point)
	for k in points.size():
		points[k] -= Vector3((low.x + high.x) / 2.0, 0, high.z)
	var result := []
	result.resize(Mesh.ARRAY_MAX)
	result[Mesh.ARRAY_VERTEX] = points
	result[Mesh.ARRAY_NORMAL] = normals
	result[Mesh.ARRAY_COLOR] = colors
	result[Mesh.ARRAY_TEX_UV] = uvs
	result[Mesh.ARRAY_INDEX] = indices
	var tool := SurfaceTool.new()
	tool.create_from_arrays(result)
	tool.index()
	tool.optimize_indices_for_cache()
	return tool.commit()


func _faces(mesh: ArrayMesh) -> int:
	return mesh.surface_get_array_index_len(0) / 3


func _setup_photo() -> void:
	_photo = SubViewport.new()
	_photo.own_world_3d = true
	_photo.transparent_bg = true
	_photo.msaa_3d = Viewport.MSAA_4X
	_photo.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.near = 0.05
	_camera.far = 100.0
	_model = MeshInstance3D.new()
	var shader := Shader.new()
	shader.code = CAPTURE
	_material.shader = shader
	_model.material_override = _material
	_photo.add_child(_camera)
	_photo.add_child(_model)
	root.add_child(_photo)


## 各面的方向：前、右、後、左、上。
static func _side_basis(side: int) -> Basis:
	return Basis(Vector3.RIGHT, -PI / 2.0) if side == 4 else Basis(Vector3.UP, side * PI / 2.0)


static func _side_size(bounds: AABB, side: int) -> Vector2:
	var height := bounds.end.y
	return [Vector2(bounds.size.x, height), Vector2(bounds.size.z, height), Vector2(bounds.size.x, height), Vector2(bounds.size.z, height), Vector2(bounds.size.x, bounds.size.z)][side]


func _shot_size(shot: Array) -> Vector2i:
	return Vector2i((_side_size(shot[1].get_aabb(), shot[2]) * PIXELS_PER_M).ceil())


## 只拍地面以上。回傳在貼圖上的位置。
func _take(mesh: ArrayMesh, side: int) -> Rect2:
	var bounds := mesh.get_aabb()
	var metres := _side_size(bounds, side)
	var pixels := Vector2i((metres * PIXELS_PER_M).ceil())
	if _pen.x + pixels.x + GAP > ATLAS.x:
		_pen = Vector2i(GAP, _pen.y + _row + GAP)
		_row = 0
	assert(_pen.y + pixels.y + GAP <= ATLAS.y, "貼圖放不下")
	_photo.size = pixels
	_model.mesh = mesh
	var basis := _side_basis(side)
	var center := Vector3(bounds.get_center().x, bounds.end.y / 2.0, bounds.get_center().z)
	var half := Vector3(bounds.size.x, bounds.end.y, bounds.size.z) / 2.0
	var out := absf((basis.z * half).x) + absf((basis.z * half).y) + absf((basis.z * half).z)
	_camera.size = metres.y
	_camera.transform = Transform3D(basis, center + basis.z * (out + 1.0))
	# 招牌和屋簷會突出來，牆面本身不算凹進去。屋頂不用變暗。
	_material.set_shader_parameter("near_m", 100.0 if side == 4 else 2.4)
	for is_lit: bool in [false, true]:
		_material.set_shader_parameter("lit", 1.0 if is_lit else 0.0)
		for i in 3:
			await process_frame
		var picture := _photo.get_texture().get_image()
		if is_lit:
			picture.convert(Image.FORMAT_RGB8)
			_lit.blit_rect(picture, Rect2i(Vector2i.ZERO, pixels), _pen)
		else:
			picture.convert(Image.FORMAT_RGBA8)
			_day.blit_rect(picture, Rect2i(Vector2i.ZERO, pixels), _pen)
	var spot := Rect2(Vector2(_pen) / Vector2(ATLAS), Vector2(pixels) / Vector2(ATLAS))
	_pen.x += pixels.x + GAP
	_row = maxi(_row, pixels.y)
	return spot


func _far_box(bounds: AABB, kind: String, spots: Dictionary) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := Vector3(bounds.get_center().x, bounds.end.y / 2.0, bounds.get_center().z)
	var half := Vector3(bounds.size.x, bounds.end.y, bounds.size.z) / 2.0
	for side in 5:
		# 斜屋頂的房子從上面看不到平的屋頂。
		if side == 4 and (kind.begins_with("house_tile") or kind.begins_with("wooden") or kind.begins_with("warehouse")):
			continue
		var basis := _side_basis(side)
		var size := _side_size(bounds, side)
		var out := absf((basis.z * half).x) + absf((basis.z * half).y) + absf((basis.z * half).z)
		var spot: Rect2 = spots["%s/%d" % [kind, side]]
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			tool.set_normal(basis.z)
			tool.set_color(Color.WHITE)
			tool.set_uv(spot.position + corner * spot.size)
			tool.add_vertex(center + basis * Vector3((corner.x - 0.5) * size.x, (0.5 - corner.y) * size.y, out))
	tool.index()
	return tool.commit()

