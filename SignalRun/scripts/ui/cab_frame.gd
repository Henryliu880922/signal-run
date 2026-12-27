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
const PANEL_DROP := 0.252
const PANEL_TILT := deg_to_rad(-35.0)
## 往後仰時下緣離眼睛比較近，縮小一點才放得進畫面。
const PANEL_SCALE := 0.95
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
var _glass := DashboardGlass.new()
var switches := CabSwitches.new()
## 室內燈和風扇的開關。
var is_room_lit := false
var is_fan_on := true
## 斷路器有沒有打開。
var is_powered := true
var _room_light := OmniLight3D.new()
var _room_lamp: MeshInstance3D
var _fan_speed := 0.0
var _dash := DashModel.new()
var _dashboard_stand: MeshInstance3D
var _switch_pixel := 1.0
var _touch_index := -1
var _touch_from := Vector2.ZERO


func build(dashboard: Dashboard, texture: Texture2D, camera_fov: float) -> void:
	_add_shell()
	_add_front()
	_add_desk()
	_add_dashboard(dashboard, texture, camera_fov)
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
	var place := _dash.global_transform
	var hit: Variant = Plane(place.basis.z.normalized(), place.origin).intersects_ray(camera.project_ray_origin(screen), camera.project_ray_normal(screen))
	if hit == null:
		return Vector2.INF
	var local: Vector3 = place.affine_inverse() * (hit as Vector3)
	return Vector2(local.x, -local.y) / _dash.pixel() + Dashboard.PANEL_SIZE / 2.0


## 儀表的字畫在螢幕上，只有駕駛室視角要畫。
func show_dashboard(is_shown: bool, camera: Camera3D) -> void:
	_glass.visible = is_shown
	if is_shown:
		_glass.update_from(camera)


func update_from(notch: int, delta: float) -> void:
	_dash.update_from(delta)
	_lever.rotation.x = lerp_angle(_lever.rotation.x, -notch * LEVER_STEP, minf(1.0, delta * 14.0))
	_fan_speed = move_toward(_fan_speed, FAN_SPEED if is_fan_on and is_powered else 0.0, delta * FAN_SPEED * 0.6)
	_fan.rotation.z += delta * _fan_speed


## 儀表板和把手照窗外的光線變亮變暗。天黑時靠儀表燈和室內燈。
func light_desk(sky: Color) -> void:
	var is_lit := is_room_lit and is_powered
	var daylight := sky.lerp(Color.WHITE * sky.get_luminance(), 0.6)
	Surfaces.light_desk(daylight * (0.35 if RunConditions.lights_on() else 1.0), (0.22 if is_powered else 0.08) + (0.3 if is_lit else 0.0))


func press_door() -> void:
	_dash.press_door()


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
		_add_turned(Vector3(x - side * 0.09, SILL_Y - 0.12, -0.35), Basis.IDENTITY, [Vector2(0.004, -0.262), Vector2(0.013, -0.255), Vector2(0.015, -0.24), Vector2(0.015, 0.24), Vector2(0.013, 0.255), Vector2(0.004, 0.262)], [DashModel.STEEL])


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
	_add_lever()


## 主控把手，會跟著段數前後動。底座側邊的刻度一格是一段：橘色是煞車，白色是 N，藍色是加速。
func _add_lever() -> void:
	var up := Basis(Vector3.RIGHT, -PI / 2.0)
	var sides := 6 if Quality.is_simple() else 12
	var base := RoundMesh.new()
	var box: Array[Vector2] = [Vector2(0.004, -0.13), Vector2(0.0, 0.012), Vector2(-0.004, 0.022), Vector2(-0.014, 0.026)]
	base.stack(Transform3D(up, LEVER_PLACE), RoundMesh.rectangle(Vector2(0.24, 0.27), 0.025, sides), box, [DashModel.BODY, DashModel.TRIM, DashModel.TRIM, DashModel.BODY])
	# 把手滑動的長槽，四周是金屬邊。
	var slot: Array[Vector2] = [Vector2(0.010, 0.026), Vector2(0.008, 0.031), Vector2(0.003, 0.031), Vector2(0.0, 0.027)]
	base.stack(Transform3D(up, LEVER_PLACE), RoundMesh.rectangle(Vector2(0.036, 0.20), 0.016, sides), slot, [DashModel.STEEL, DashModel.CHROME, DashModel.RUBBER, DashModel.FACE_EDGE])
	for notch in range(-8, 5):
		var color := Color("e6edf5", 0.0) if notch == 0 else Color("e2473a", 0.0) if notch == -8 else Color("ffb03d", 0.0) if notch < 0 else Color("4aa3ff", 0.0)
		var mark: Array[Vector2] = [Vector2(0.0, 0.026), Vector2(0.0, 0.028)]
		var place := LEVER_PLACE + Vector3(-0.058, 0.0, notch * 0.0145 + 0.026)
		base.stack(Transform3D(up, place), RoundMesh.rectangle(Vector2(0.034 if notch == 0 else 0.022, 0.005), 0.001, 1), mark, [color])
	add_child(base.to_node(Surfaces.desk()))
	_lever = Node3D.new()
	_lever.position = LEVER_PLACE + Vector3(0, -0.02, 0)
	add_child(_lever)
	var arm := RoundMesh.new()
	var round_sides := 12 if Quality.is_simple() else 24
	# 橡膠防塵套、金屬桿、橫握把和中間的安全按鈕。
	var boot: Array[Vector2] = [Vector2(0.021, 0.03), Vector2(0.023, 0.055), Vector2(0.018, 0.060), Vector2(0.020, 0.068), Vector2(0.015, 0.073), Vector2(0.016, 0.081), Vector2(0.010, 0.086)]
	arm.stack(Transform3D(up, Vector3.ZERO), RoundMesh.circle(round_sides), boot, [DashModel.RUBBER])
	var rod: Array[Vector2] = [Vector2(0.0095, 0.08), Vector2(0.008, 0.205), Vector2(0.014, 0.212), Vector2(0.014, 0.225)]
	arm.stack(Transform3D(up, Vector3.ZERO), RoundMesh.circle(round_sides), rod, [DashModel.CHROME, DashModel.STEEL, DashModel.STEEL])
	var grip: Array[Vector2] = [Vector2(0.008, -0.100), Vector2(0.015, -0.096), Vector2(0.0185, -0.088)]
	for i in 8:
		var x := -0.082 + i * 0.0205
		grip.append_array([Vector2(0.0195, x), Vector2(0.0195, x + 0.014), Vector2(0.0172, x + 0.0155), Vector2(0.0172, x + 0.019)])
	grip.append_array([Vector2(0.0185, 0.088), Vector2(0.015, 0.096), Vector2(0.008, 0.100)])
	arm.stack(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 0.235, 0)), RoundMesh.circle(round_sides), grip, [DashModel.RUBBER])
	var button: Array[Vector2] = [Vector2(0.013, 0.248), Vector2(0.013, 0.257), Vector2(0.010, 0.261), Vector2(0.004, 0.2625)]
	arm.stack(Transform3D(up, Vector3.ZERO), RoundMesh.circle(round_sides), button, [DashModel.STEEL, Color("d8382c", 0.0)])
	_lever.add_child(arm.to_node(Surfaces.desk()))


## 儀表板裝在駕駛台上，往後仰，看得到按鈕和錶框的側面。
func _add_dashboard(dashboard: Dashboard, texture: Texture2D, camera_fov: float) -> void:
	var pixel := 2.0 * PANEL_DISTANCE * tan(deg_to_rad(camera_fov) / 2.0) / CameraRig.SCREEN_HEIGHT
	_dash.position = CameraRig.EYE + Vector3((LEFT_BUTTONS - RIGHT_BUTTONS) / 2.0 * pixel, -PANEL_DROP, -PANEL_DISTANCE)
	_dash.rotation.x = PANEL_TILT
	_dash.build(pixel, Quality.is_simple())
	add_child(_dash)
	_glass.setup(dashboard, texture, _dash)
	add_child(_glass)
	# 支撐儀表板的台座。
	_dashboard_stand = _add_box(Vector3(_dash.position.x, 2.10, _dash.position.z - 0.11), Vector3(Dashboard.PANEL_SIZE.x * pixel, 0.5, 0.14), DESK)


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
	_dash.scale = Vector3.ONE * PANEL_SCALE * minf(1.0, (width - LEFT_BUTTONS - RIGHT_BUTTONS) / Dashboard.PANEL_SIZE.x)
	_dashboard_stand.scale.x = _dash.scale.x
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
	var up := Basis(Vector3.RIGHT, -PI / 2.0)
	_add_turned(Vector3(HALF_WIDTH - 0.12, 1.75, -0.2), up, [Vector2(0.066, -0.2), Vector2(0.07, -0.19), Vector2(0.07, 0.12), Vector2(0.062, 0.155), Vector2(0.040, 0.18), Vector2(0.022, 0.19), Vector2(0.022, 0.215)], [Color("d23b30", 0.0)])
	_add_turned(Vector3(HALF_WIDTH - 0.12, 1.75, -0.2), up, [Vector2(0.017, 0.215), Vector2(0.017, 0.25), Vector2(0.010, 0.256)], [DashModel.RUBBER])
	_add_turned(Vector3(HALF_WIDTH - 0.12, 1.75, -0.2), up, [Vector2(0.0712, 0.0), Vector2(0.0712, 0.07)], [Color("e9e6dc", 0.0)])


## 圓柱形的東西：扶手、滅火器。profile 是（半徑, 高度）。
func _add_turned(place: Vector3, turn: Basis, profile: Array[Vector2], colors: Array[Color]) -> void:
	var mesh := RoundMesh.new()
	mesh.stack(Transform3D(turn, place), RoundMesh.circle(12 if Quality.is_simple() else 24), profile, colors)
	add_child(mesh.to_node(Surfaces.desk()))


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
