class_name Surfaces
extends RefCounted
## 所有 3D 物件共用的材質。同一種材質只做一份，手機一次就能畫完很多東西。
## 顏色多半寫在模型的頂點上，所以不同顏色的東西也能共用同一份材質。

const FOLDER := "res://assets/textures/"
## 照片材質：一張圖涵蓋幾公尺、粗糙度，以及有沒有凹凸圖。
const PHOTOS := {
	"concrete": {"metres": 2.5, "rough": 0.92, "bumps": true},
	"asphalt": {"metres": 2.0, "rough": 0.95, "bumps": false},
	"ballast": {"metres": 2.0, "rough": 1.0, "bumps": true},
	"grass": {"metres": 4.0, "rough": 1.0, "bumps": false},
	"hazard": {"metres": 1.0, "rough": 0.6, "bumps": false},
	"tactile": {"metres": 0.3, "rough": 0.8, "bumps": true},
	"rust": {"metres": 1.2, "rough": 0.9, "bumps": false},
	"roof_tile": {"metres": 2.4, "rough": 0.75, "bumps": false},
	"fabric": {"metres": 0.35, "rough": 1.0, "bumps": false},
}
## 塗漆和金屬：[金屬感, 粗糙度]。
const COATS := {
	"paint": [0.0, 0.62],
	"gloss": [0.25, 0.22],
	"metal": [0.65, 0.42],
	"steel": [0.85, 0.25],
	"glass": [0.35, 0.08],
	"matte": [0.0, 1.0],
}
const COAT_METRES := 1.6
## 下雨時地面顏色變深、變得比較亮。
const WET_DARKER := 0.42
const WET_ROUGH := 0.45

static var _made := {}
static var _wet := 0.0
static var _is_simple := false


## 每一局開始時呼叫，畫質改變後材質要重做。
static func prepare() -> void:
	if _is_simple != Quality.is_simple():
		_is_simple = Quality.is_simple()
		_made.clear()
		_wet = 0.0


static func texture(file: String) -> Texture2D:
	return load(FOLDER + file)


## 照片材質，貼圖座標以公尺計算。
static func photo(name: String) -> StandardMaterial3D:
	var with_bumps: bool = PHOTOS[name]["bumps"] and Quality.has_bumps()
	var key := [name, with_bumps]
	if _made.has(key):
		return _made[key]
	var material := _tinted()
	material.albedo_texture = texture(name + ".jpg")
	material.uv1_scale = Vector3.ONE / PHOTOS[name]["metres"]
	material.roughness = PHOTOS[name]["rough"]
	material.texture_filter = _sharp_filter()
	if with_bumps:
		material.normal_enabled = true
		material.normal_texture = texture(name + "_n.jpg")
	_made[key] = material
	_soak(material, PHOTOS[name]["rough"])
	return material


## 塗漆或金屬表面，帶一點髒污。顏色寫在頂點上。
static func coat(name: String) -> StandardMaterial3D:
	if not _made.has(name):
		var material := _tinted()
		_give_coat(material, name)
		_made[name] = material
	return _made[name]


## 單一顏色的塗漆，給需要單獨移動的零件用。
static func solid(color: Color) -> StandardMaterial3D:
	var key := [color, "solid"]
	if not _made.has(key):
		var material := _new_material()
		_give_coat(material, "paint")
		material.albedo_color = color
		_made[key] = material
	return _made[key]


## 發亮的東西：燈管、車燈、螢幕。
static func glow() -> StandardMaterial3D:
	if not _made.has("glow"):
		var material := _tinted()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_made["glow"] = material
	return _made["glow"]


## 車子裡面的東西。不受霧影響，self_light 是讓暗處也看得清楚的程度。
static func inside(color: Color, coat_name := "paint", self_light := 0.0) -> StandardMaterial3D:
	var key := [color, coat_name, self_light]
	if _made.has(key):
		return _made[key]
	var material := _new_material()
	material.albedo_color = color
	material.disable_fog = true
	if coat_name == "fabric":
		material.albedo_texture = texture("fabric.jpg")
		material.uv1_scale = Vector3.ONE / PHOTOS["fabric"]["metres"]
		material.roughness = 1.0
	else:
		_give_coat(material, coat_name)
	if self_light > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = self_light
	_made[key] = material
	return material


## 車子裡面用整張圖貼的表面，例如地板、座椅和牆板。metres 是一張圖涵蓋幾公尺，0 表示貼滿。
static func inside_picture(file: String, metres: float, rough: float, metallic := 0.0, self_light := 0.0) -> StandardMaterial3D:
	var key := [file, metres, self_light]
	if not _made.has(key):
		var material := _tinted()
		material.albedo_texture = texture(file)
		material.roughness = rough
		material.metallic = metallic
		material.disable_fog = true
		material.texture_filter = _sharp_filter()
		if metres > 0.0:
			material.uv1_scale = Vector3.ONE / metres
		if self_light > 0.0:
			material.emission_enabled = true
			material.emission_texture = material.albedo_texture
			material.emission_energy_multiplier = self_light
		_made[key] = material
	return _made[key]


## 從車內看出去的玻璃，有淡淡的反光。
static func inside_glass() -> StandardMaterial3D:
	if not _made.has("inside_glass"):
		var material := _new_material()
		material.albedo_texture = texture("in_glass.png")
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.disable_fog = true
		_made["inside_glass"] = material
	return _made["inside_glass"]


## 車子裡面的金屬小零件，顏色寫在頂點上。
static func inside_tinted(self_light: float) -> StandardMaterial3D:
	var key := ["inside_tinted", self_light]
	if not _made.has(key):
		var material := _tinted()
		material.roughness = 0.4
		material.metallic = 0.3
		material.disable_fog = true
		material.emission_enabled = self_light > 0.0
		material.emission = Color(0.6, 0.6, 0.6)
		material.emission_energy_multiplier = self_light * 0.4
		_made[key] = material
	return _made[key]


## 車廂裡的乘客，衣服顏色寫在頂點上。
static func inside_people(self_light: float) -> StandardMaterial3D:
	var key := ["people", self_light]
	if not _made.has(key):
		var material := _tinted()
		material.roughness = 1.0
		material.disable_fog = true
		material.emission_enabled = true
		material.emission = Color(0.62, 0.52, 0.44)
		material.emission_energy_multiplier = self_light * 0.5
		_made[key] = material
	return _made[key]


## 駕駛台上有圓角和金屬的零件。is_plate 是畫了影子的底板。
static func desk(is_plate := false) -> ShaderMaterial:
	var key := "desk_plate" if is_plate else "desk"
	if not _made.has(key):
		var material := ShaderMaterial.new()
		material.shader = load("res://shaders/desk.gdshader")
		if is_plate:
			material.set_shader_parameter("picture", texture("dash_desk.jpg"))
		_made[key] = material
	return _made[key]


## 窗外的光和駕駛室裡的燈照在駕駛台上有多亮。
static func light_desk(daylight: Color, lamp: float) -> void:
	for is_plate: bool in [false, true]:
		desk(is_plate).set_shader_parameter("daylight", Vector3(daylight.r, daylight.g, daylight.b))
		desk(is_plate).set_shader_parameter("lamp", lamp)


static func inside_glow(color: Color) -> StandardMaterial3D:
	var key := [color, "glow"]
	if not _made.has(key):
		var material := _new_material()
		material.albedo_color = color
		material.disable_fog = true
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_made[key] = material
	return _made[key]


## 整張圖貼在表面上的東西，例如外牆和車身。is_lit 時，圖上的窗戶會亮。
static func picture(name: String, rough: float, metallic := 0.0, is_lit := false) -> StandardMaterial3D:
	var key := [name, is_lit]
	if _made.has(key):
		return _made[key]
	var material := _tinted()
	material.albedo_texture = texture(name + ".jpg")
	material.roughness = rough
	material.metallic = metallic
	material.texture_filter = _sharp_filter()
	if is_lit:
		material.emission_enabled = true
		material.emission_texture = texture(name + "_lit.jpg")
		material.emission_energy_multiplier = 1.1
	_made[key] = material
	return material


## 車身貼圖上的玻璃，圖案和 picture 一樣，表面更光滑，會映出天空。
static func window(name: String, is_lit: bool) -> StandardMaterial3D:
	var key := [name, is_lit, "window"]
	if not _made.has(key):
		var material: StandardMaterial3D = picture(name, 0.32, 0.15, is_lit).duplicate()
		material.roughness = 0.06
		material.metallic = 0.3
		_made[key] = material
	return _made[key]


## 遠處的街道建築：貼在盒子上的照片，沒有房子的地方不畫。
static func town_photo(folder: String, is_lit: bool) -> StandardMaterial3D:
	var key := ["town_photo", is_lit]
	if not _made.has(key):
		var material := _new_material()
		material.albedo_texture = load(folder + "far.png")
		# 和 town.gdshader 的 TONE 乘上髒污後一樣亮，換成立體模型時才不會閃一下。
		material.albedo_color = Color(0.648, 0.648, 0.648).linear_to_srgb()
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		material.alpha_scissor_threshold = 0.5
		material.roughness = 0.9
		material.metallic_specular = 0.0
		material.emission_enabled = is_lit
		if is_lit:
			material.emission_texture = load(folder + "far_lit.jpg")
			material.emission_energy_multiplier = 1.1
		_made[key] = material
	return _made[key]


## 天黑時，販賣機的正面整片會亮。
static func vending_lit() -> StandardMaterial3D:
	if not _made.has("vending_lit"):
		var material := _tinted()
		material.albedo_texture = texture("vending.jpg")
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_made["vending_lit"] = material
	return _made["vending_lit"]


## 樹葉和草：貼圖透明的地方不畫。
static func leaves(file: String) -> StandardMaterial3D:
	if not _made.has(file):
		var material := _tinted()
		material.albedo_texture = texture(file)
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		material.alpha_scissor_threshold = 0.4
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.roughness = 1.0
		material.metallic_specular = 0.1
		_made[file] = material
	return _made[file]


static func shader(file: String) -> ShaderMaterial:
	if not _made.has(file):
		var material := ShaderMaterial.new()
		material.shader = simple_shader(file) if _is_simple else load("res://shaders/%s.gdshader" % file)
		_made[file] = material
	return _made[file]


## 拿掉著色器開頭的 #define DETAIL，就是省力的版本。
static func simple_shader(file: String) -> Shader:
	var simple := Shader.new()
	simple.code = (load("res://shaders/%s.gdshader" % file) as Shader).code.replace("#define DETAIL", "")
	return simple


## 0 是乾的，1 是完全淋濕。
static func set_wet(amount: float) -> void:
	if is_equal_approx(amount, _wet):
		return
	_wet = amount
	for key: Variant in _made:
		if key is Array and PHOTOS.has(key[0]):
			_soak(_made[key], PHOTOS[key[0]]["rough"])
	shader("ground").set_shader_parameter("wet", amount)


static func _soak(material: StandardMaterial3D, rough: float) -> void:
	material.albedo_color = Color.WHITE.darkened(WET_DARKER * _wet)
	material.roughness = lerpf(rough, WET_ROUGH, _wet)


## 流暢畫質只在頂點上計算光線，也不算反光，手機畫起來輕很多。
static func _new_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	if _is_simple:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return material


static func _sharp_filter() -> BaseMaterial3D.TextureFilter:
	return BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if _is_simple else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


static func _tinted() -> StandardMaterial3D:
	var material := _new_material()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	return material


static func _give_coat(material: StandardMaterial3D, name: String) -> void:
	material.metallic = COATS[name][0]
	material.roughness = COATS[name][1]
	if name != "glass":
		material.albedo_texture = texture("grime.jpg")
		material.uv1_scale = Vector3.ONE / COAT_METRES
