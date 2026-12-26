class_name CabFrame
extends Node3D
## 駕駛室的立體內裝：窗框、側窗、操作台、天花板、開關和操作把手。
## 原點在車頭的軌道中心，駕駛的眼睛在 CameraRig.EYE。轉頭時看得到兩側。

## 只有駕駛室視角看得到這一層。
const LAYER := 3

const WALL_DARK := Color("a8aca4")
const FRAME := Color("2b3036")
const DESK := Color("3c4650")
const DESK_TOP := Color("4d5964")
const CEILING := Color("e8ebe4")
const METAL := Color("9aa3ab")
const BLACK := Color("17191d")
const LAMP := Color("fff4d6")
const BLIND := Color("2f3b34")
const RED := Color("c23a32")

## 沒列出的顏色都是一般塗漆。
const COATS := { METAL: "metal", FRAME: "gloss", BLACK: "gloss", RED: "gloss", BLIND: "matte" }

const FLOOR_Y := 1.2
const CEILING_Y := 3.5
const HALF_WIDTH := 1.36
const FRONT_Z := -0.95
const BACK_Z := 1.3
const SILL_Y := 2.3
const WINDOW_TOP := 3.2
## 儀表板中心離眼睛的距離和高度，以及往後仰的角度。
const PANEL_DISTANCE := 0.72
const PANEL_DROP := 0.263
const PANEL_TILT := deg_to_rad(-20.0)
## 畫面上方左邊的站名和右邊的分數佔多寬。
const LEFT_TEXTS := 285.0
const RIGHT_TEXTS := 345.0
## 畫面左右兩側被按鈕和把手蓋住的寬度，儀表板放在中間看得到的地方。
const LEFT_BUTTONS := 296.0
const RIGHT_BUTTONS := 184.0
## 主控把手在儀表板右邊。
const LEVER_PLACE := Vector3(0.44, SILL_Y - 0.12, -0.36)
const FAN_SPEED := 14.0
const LEVER_STEP := deg_to_rad(5.0)

var _lever: Node3D
var _fan: Node3D
var _walls := MeshBatch.new()

## 點了儀表板的某個地方，spot 是儀表上的座標，和 Dashboard 的位置常數一樣。
signal dashboard_tapped(spot: Vector2)

const TAP_SLOP := 14.0

var windshield := Windshield.new()
var switches := CabSwitches.new()
## 室內燈和風扇的開關。
var is_room_lit := false
var is_fan_on := true
## 斷路器有沒有打開。
var is_powered := true
var _room_light := OmniLight3D.new()
var _room_lamp: MeshInstance3D
var _fan_speed := 0.0
var _dashboard_panel: Node3D
var _dashboard_stand: MeshInstance3D
var _dashboard_pixel := 1.0
var _switch_pixel := 1.0
var _touch_index := -1
var _touch_from := Vector2.ZERO


func build(dashboard: Texture2D, camera_fov: float) -> void:
	_add_shell()
	_add_front()
	_add_desk()
	_add_dashboard(dashboard, camera_fov)
	_add_fittings()
	_add_switches(camera_fov)
	fit_to_screen()
	get_viewport().size_changed.connect(fit_to_screen)
	_walls.commit(self, 0.0)
	add_child(windshield)
	for node: VisualInstance3D in find_children("*", "VisualInstance3D", true, false):
		node.layers = 1 << (LAYER - 1)


## 只有在駕駛室視角才能按。拖動畫面轉頭時不算。
func _unhandled_input(event: InputEvent) -> void:
	if not switches.is_active or event is not InputEventScreenTouch:
		return
	if event.pressed:
		_touch_index = event.index
		_touch_from = event.position
	elif event.index == _touch_index:
		_touch_index = -1
		if event.position.distance_to(_touch_from) < TAP_SLOP:
			dashboard_tapped.emit(_dashboard_spot(event.position))


## 畫面上的位置對應到儀表上的哪裡。
func _dashboard_spot(screen: Vector2) -> Vector2:
	var camera := get_viewport().get_camera_3d()
	var place := _dashboard_panel.global_transform
	var hit: Variant = Plane(place.basis.z.normalized(), place.origin).intersects_ray(camera.project_ray_origin(screen), camera.project_ray_normal(screen))
	if hit == null:
		return Vector2.INF
	var local: Vector3 = place.affine_inverse() * (hit as Vector3)
	return Vector2(local.x, -local.y) / _dashboard_pixel + Dashboard.PANEL_SIZE / 2.0


func update_from(notch: int, delta: float) -> void:
	_lever.rotation.x = lerp_angle(_lever.rotation.x, -notch * LEVER_STEP, minf(1.0, delta * 14.0))
	_fan_speed = move_toward(_fan_speed, FAN_SPEED if is_fan_on and is_powered else 0.0, delta * FAN_SPEED * 0.6)
	_fan.rotation.z += delta * _fan_speed


func flip_room_light(is_on: bool) -> void:
	is_room_lit = is_on
	_show_room_light()


func set_powered(is_on: bool) -> void:
	if is_on == is_powered:
		return
	is_powered = is_on
	windshield.is_powered = is_on
	_show_room_light()


func _show_room_light() -> void:
	var is_lit := is_room_lit and is_powered
	_room_light.visible = is_lit
	_room_lamp.material_override = Surfaces.inside_glow(LAMP) if is_lit else Surfaces.inside(LAMP, "paint")


## 側牆、側窗、地板和天花板。
func _add_shell() -> void:
	var depth := BACK_Z - FRONT_Z
	var middle := (BACK_Z + FRONT_Z) / 2.0
	_add_wall(Vector3(0, FLOOR_Y, middle), Vector3(HALF_WIDTH * 2.0, 0.06, depth), WALL_DARK)
	_add_wall(Vector3(0, CEILING_Y, middle), Vector3(HALF_WIDTH * 2.0, 0.06, depth), CEILING)
	_room_lamp = _add_box(Vector3(0.1, CEILING_Y - 0.04, -0.25), Vector3(0.9, 0.03, 0.14), LAMP)
	_add_room_light()
	flip_room_light(RunConditions.lights_on())
	for side: float in [-1.0, 1.0]:
		var x := side * HALF_WIDTH
		_add_wall(Vector3(x, (FLOOR_Y + SILL_Y) / 2.0, middle), Vector3(0.06, SILL_Y - FLOOR_Y, depth))
		_add_wall(Vector3(x, (WINDOW_TOP + CEILING_Y) / 2.0, middle), Vector3(0.06, CEILING_Y - WINDOW_TOP, depth))
		# 窗戶前後的柱子，中間是側窗。
		_add_wall(Vector3(x, (SILL_Y + WINDOW_TOP) / 2.0, FRONT_Z + 0.09), Vector3(0.07, WINDOW_TOP - SILL_Y, 0.18))
		_add_wall(Vector3(x, (SILL_Y + WINDOW_TOP) / 2.0, 0.4), Vector3(0.07, WINDOW_TOP - SILL_Y, 1.0))
		for y: float in [SILL_Y, WINDOW_TOP]:
			_add_box(Vector3(x - side * 0.02, y, -0.43), Vector3(0.06, 0.035, 0.7), FRAME)
		_add_box(Vector3(x - side * 0.02, (SILL_Y + WINDOW_TOP) / 2.0, -0.42), Vector3(0.04, WINDOW_TOP - SILL_Y, 0.025), FRAME)
		# 側窗玻璃。
		var from := 0.0 if side < 0.0 else 1.0
		var ends := [Vector3(x, 0, lerpf(-0.1, FRONT_Z + 0.18, from)), Vector3(x, 0, lerpf(FRONT_Z + 0.18, -0.1, from))]
		var low := Vector3(0, SILL_Y, 0)
		var high := Vector3(0, WINDOW_TOP, 0)
		_walls.panel(Transform3D.IDENTITY, [ends[0] + low, ends[1] + low, ends[1] + high, ends[0] + high], Surfaces.inside_glass(), Color.WHITE, Rect2(0, 0, 1, 1))
		# 側窗下的扶手。
		_add_box(Vector3(x - side * 0.09, SILL_Y - 0.12, -0.35), Vector3(0.03, 0.03, 0.5), METAL)


## 室內燈，很暗，只照亮駕駛室裡面。
func _add_room_light() -> void:
	var light := _room_light
	light.light_color = LAMP
	light.light_energy = 0.35
	light.omni_range = 3.0
	light.light_cull_mask = 1 << (LAYER - 1)
	light.position = Vector3(0.1, CEILING_Y - 0.25, 0.1)
	add_child(light)


## 前窗的窗框、中柱和遮陽簾。
func _add_front() -> void:
	_add_wall(Vector3(0, (WINDOW_TOP + CEILING_Y) / 2.0, FRONT_Z), Vector3(HALF_WIDTH * 2.0, CEILING_Y - WINDOW_TOP, 0.06))
	_add_box(Vector3(0, WINDOW_TOP, FRONT_Z + 0.02), Vector3(HALF_WIDTH * 2.0, 0.04, 0.06), FRAME)
	_add_wall(Vector3(0, (FLOOR_Y + SILL_Y) / 2.0, FRONT_Z), Vector3(HALF_WIDTH * 2.0, SILL_Y - FLOOR_Y, 0.06), WALL_DARK)
	_add_box(Vector3(0, SILL_Y, FRONT_Z + 0.02), Vector3(HALF_WIDTH * 2.0, 0.05, 0.07), FRAME)
	for x: float in [-HALF_WIDTH + 0.08, 0.52, HALF_WIDTH - 0.08]:
		_add_box(Vector3(x, (SILL_Y + WINDOW_TOP) / 2.0, FRONT_Z), Vector3(0.1, WINDOW_TOP - SILL_Y, 0.08), FRAME)
	# 捲起來的遮陽簾。
	_add_box(Vector3(-0.42, WINDOW_TOP - 0.04, FRONT_Z + 0.07), Vector3(1.6, 0.07, 0.05), BLIND)
	_add_box(Vector3(-0.42, WINDOW_TOP - 0.085, FRONT_Z + 0.07), Vector3(1.6, 0.015, 0.03), METAL)


func _add_desk() -> void:
	_add_box(Vector3(0, SILL_Y - 0.02, -0.83), Vector3(HALF_WIDTH * 2.0, 0.04, 0.24), DESK_TOP)
	var slope := _add_box(Vector3(0, SILL_Y - 0.13, -0.64), Vector3(HALF_WIDTH * 2.0, 0.03, 0.3), DESK)
	slope.rotation_degrees.x = 48.0
	_add_box(Vector3(0, SILL_Y - 0.27, -0.42), Vector3(HALF_WIDTH * 2.0, 0.05, 0.3), DESK_TOP)
	_add_box(Vector3(0, 1.62, -0.42), Vector3(HALF_WIDTH * 2.0, 0.8, 0.22), DESK)
	# 主控把手，會跟著段數前後動。
	_add_box(LEVER_PLACE + Vector3(0, -0.06, 0), Vector3(0.24, 0.12, 0.26), DESK)
	_add_box(LEVER_PLACE, Vector3(0.2, 0.06, 0.24), BLACK)
	_lever = Node3D.new()
	_lever.position = LEVER_PLACE
	add_child(_lever)
	_add_box(Vector3(0, 0.1, 0), Vector3(0.03, 0.2, 0.03), METAL, false, _lever)
	_add_box(Vector3(0, 0.21, 0), Vector3(0.2, 0.04, 0.045), BLACK, false, _lever)


## 儀表板裝在駕駛台上，略往後仰。底板受光，數字和指示燈自己會亮。
func _add_dashboard(texture: Texture2D, camera_fov: float) -> void:
	var pixel := 2.0 * PANEL_DISTANCE * tan(deg_to_rad(camera_fov) / 2.0) / CameraRig.SCREEN_HEIGHT
	var panel := Node3D.new()
	panel.position = CameraRig.EYE + Vector3((LEFT_BUTTONS - RIGHT_BUTTONS) / 2.0 * pixel, -PANEL_DROP, -PANEL_DISTANCE)
	panel.rotation.x = PANEL_TILT
	add_child(panel)
	_dashboard_panel = panel
	_dashboard_pixel = pixel
	var area := Dashboard.PANEL_SIZE * pixel
	var plate := StandardMaterial3D.new()
	plate.albedo_texture = Surfaces.texture("dash_panel.jpg")
	plate.roughness = 1.0
	plate.metallic_specular = 0.15
	plate.albedo_color = Color(0.6, 0.6, 0.6)
	plate.disable_fog = true
	# 天黑後有儀表燈，看得到底板和金屬框。
	plate.emission_enabled = true
	plate.emission_texture = plate.albedo_texture
	plate.emission_energy_multiplier = 0.55 if RunConditions.lights_on() else 0.3
	var lit := StandardMaterial3D.new()
	lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lit.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lit.disable_fog = true
	lit.albedo_texture = texture
	for layer: Array in [[plate, 0.0], [lit, 0.0015]]:
		var mesh := QuadMesh.new()
		mesh.size = area
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = layer[0]
		node.position.z = layer[1]
		panel.add_child(node)
	# 外殼：背板、上方的遮光罩和兩側。
	_add_box(Vector3(0, 0, -0.032), Vector3(area.x + 0.05, area.y + 0.04, 0.06), BLACK, false, panel)
	_add_box(Vector3(0, area.y / 2.0 + 0.012, 0.012), Vector3(area.x + 0.05, 0.016, 0.05), DESK, false, panel)
	for side: float in [-1.0, 1.0]:
		_add_box(Vector3(side * (area.x / 2.0 + 0.014), 0, 0.004), Vector3(0.022, area.y + 0.04, 0.03), DESK, false, panel)
	# 錶框是立體的金屬圈，轉頭時會跟著反光。
	_add_bezel(panel, Dashboard.SPEED_CENTER, Dashboard.SPEED_RADIUS, pixel)
	for center in Dashboard.GAUGE_CENTERS:
		_add_bezel(panel, center, Dashboard.GAUGE_RADIUS, pixel)
	# 支撐儀表板的台座。
	_dashboard_stand = _add_box(Vector3(panel.position.x, 2.13, panel.position.z - 0.07), Vector3(area.x, 0.5, 0.14), DESK)


func _add_bezel(panel: Node3D, center: Vector2, radius: float, pixel: float) -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = radius * pixel
	ring.outer_radius = (radius + 6.0) * pixel
	ring.rings = 40
	ring.ring_segments = 8
	var node := MeshInstance3D.new()
	node.mesh = ring
	node.material_override = Surfaces.inside(METAL, "steel", 0.12)
	var place := (center - Dashboard.PANEL_SIZE / 2.0) * pixel
	node.position = Vector3(place.x, -place.y, 0.001)
	node.rotation.x = PI / 2.0
	panel.add_child(node)


## 前窗上方的開關面板，下緣往後收，正對駕駛的眼睛。放在左上角文字和右上角分數之間，畫面比較窄時縮小。
func _add_switches(camera_fov: float) -> void:
	var place := Vector3(CameraRig.EYE.x, WINDOW_TOP + 0.04, FRONT_Z + 0.13)
	_switch_pixel = 2.0 * (CameraRig.EYE.z - place.z) * tan(deg_to_rad(camera_fov) / 2.0) / CameraRig.SCREEN_HEIGHT
	place.x += (LEFT_TEXTS - RIGHT_TEXTS) / 2.0 * _switch_pixel
	switches.transform = Transform3D(Basis(Vector3.RIGHT, 0.3), place)
	switches.build(0.35 if RunConditions.lights_on() else 0.12)
	add_child(switches)


## 儀表板和開關照畫面寬度縮放。平板轉向、摺疊機打開時會再算一次。
func fit_to_screen() -> void:
	var width := get_viewport().get_visible_rect().size.x
	_dashboard_panel.scale = Vector3.ONE * minf(1.0, (width - LEFT_BUTTONS - RIGHT_BUTTONS) / Dashboard.PANEL_SIZE.x)
	_dashboard_stand.scale.x = _dashboard_panel.scale.x
	switches.scale = Vector3.ONE * minf(1.0, (width - LEFT_TEXTS - RIGHT_TEXTS) * _switch_pixel / CabSwitches.SIZE.x)


## 風扇、無線電話筒和滅火器。
func _add_fittings() -> void:
	_fan = Node3D.new()
	_fan.position = Vector3(0.66, CEILING_Y - 0.2, -0.72)
	add_child(_fan)
	for i in 3:
		var blade := _add_box(Vector3.ZERO, Vector3(0.2, 0.05, 0.01), METAL, false, _fan)
		blade.rotation_degrees.z = i * 60.0
	_add_box(Vector3(0.66, CEILING_Y - 0.1, -0.76), Vector3(0.05, 0.16, 0.05), BLACK)
	# 左側牆的無線電。
	_add_box(Vector3(-HALF_WIDTH + 0.07, SILL_Y - 0.02, -0.62), Vector3(0.08, 0.16, 0.16), BLACK)
	_add_box(Vector3(-HALF_WIDTH + 0.13, SILL_Y + 0.0, -0.62), Vector3(0.045, 0.2, 0.055), DESK_TOP)
	_add_box(Vector3(-HALF_WIDTH + 0.115, SILL_Y + 0.05, -0.55), Vector3(0.01, 0.02, 0.02), RED, true)
	# 右側牆的滅火器。
	_add_box(Vector3(HALF_WIDTH - 0.12, 1.75, -0.2), Vector3(0.14, 0.42, 0.14), RED)


## 有接縫和鉚釘的烤漆牆板。tint 用來分出牆、天花板和地板。
func _add_wall(place: Vector3, size: Vector3, tint := Color.WHITE) -> void:
	_walls.box(Transform3D(Basis.IDENTITY, place), size, Surfaces.inside_picture("cab_wall.jpg", 1.0, 0.75, 0.0, 0.05), tint)


func _add_box(place: Vector3, size: Vector3, color: Color, glowing := false, parent: Node3D = self) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = Surfaces.inside_glow(color) if glowing else Surfaces.inside(color, COATS.get(color, "paint"))
	node.position = place
	parent.add_child(node)
	return node
