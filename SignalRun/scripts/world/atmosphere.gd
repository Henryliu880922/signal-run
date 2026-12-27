class_name Atmosphere
extends Node3D
## 依天氣和時間設定天空、光線、霧、車頭燈和雨。這個節點會跟著鏡頭移動。

const MOUNTAIN := Color("53708a")
const WATER := Color("1f5a6b")
const RAIN_COLOR := Color(0.80, 0.86, 0.93, 0.6)
const RAIN_FALL_MPS := 9.0
## 眼睛看到的雨是一條線，長度等於這段時間裡移動的距離。
const RAIN_BLUR_S := 0.045
const MAX_STREAK_M := 1.3

var _environment: Environment
var _sun: DirectionalLight3D
## 在隧道裡多暗，0 是外面，1 是完全在隧道裡。
var _shade := 0.0
## 天氣和時間決定的亮度，進隧道時照比例變暗。
var _daylight := { "sun": 0.0, "ambient": 0.0, "fog": 0.0 }
var _rain_material := ShaderMaterial.new()

@onready var _headlight: SpotLight3D = %Headlight
@onready var _rain: CPUParticles3D = %Rain
## 車頭燈相對於駕駛座眼睛位置的擺法，和場景裡設定的一樣。
@onready var _headlight_place: Transform3D = Transform3D(Basis.IDENTITY, CameraRig.EYE) * _headlight.transform


func apply(environment: Environment, sun: DirectionalLight3D, shift: WeatherShift) -> void:
	_environment = environment
	_sun = sun
	sun.rotation_degrees = RunConditions.TIMES[RunConditions.time]["sun_angle"]
	sun.light_color = RunConditions.TIMES[RunConditions.time]["sun_color"]
	if RunConditions.lights_on():
		# 天黑後車廂裡用自己的燈，不會被夕陽染紅。
		sun.light_cull_mask &= ~(1 << (Saloon.LAYER - 1))
	# 車頭燈在車外，不會照到車子裡面。
	_headlight.light_cull_mask &= ~(1 << (CabFrame.LAYER - 1) | 1 << (Saloon.LAYER - 1))
	if Quality.is_simple():
		(environment.sky.sky_material as ShaderMaterial).shader = Surfaces.simple_shader("sky")
	_setup_rain()
	show_weather(shift)


## 天氣轉變時會一直呼叫，顏色、霧和陽光一點一點改變。
func show_weather(shift: WeatherShift) -> void:
	var time: Dictionary = RunConditions.TIMES[RunConditions.time]
	var gray := shift.value("gray")
	var fog := shift.value("fog")
	var sky := _toward_gray(time["sky"], gray)
	var horizon := _toward_gray(time["horizon"], gray)
	var light: Color = time["sun_color"]
	var is_night: bool = RunConditions.time == "night"
	var cover := lerpf(0.22 if is_night else 0.42, 1.0, clampf(gray * 1.25, 0.0, 1.0))
	var sky_material := _environment.sky.sky_material as ShaderMaterial
	var cloud_light := horizon.lerp(light, 0.65) if not is_night else horizon.lightened(0.08)
	for item: Array in [
		["top_color", sky], ["horizon_color", horizon], ["ground_color", horizon.darkened(0.18)], ["sun_color", light],
		["mountain_color", _toward_gray(horizon.lerp(MOUNTAIN, 0.75).darkened(0.7 if is_night else 0.0), gray)],
		["cloud_light", _toward_gray(cloud_light, gray)], ["cloud_shade", _toward_gray(horizon.lerp(sky, 0.45), gray).darkened(0.12)],
	]:
		sky_material.set_shader_parameter(item[0], item[1])
	sky_material.set_shader_parameter("cover", cover)
	sky_material.set_shader_parameter("sun_strength", (0.12 if is_night else 1.0) * maxf(0.0, 1.0 - gray * 1.4))
	sky_material.set_shader_parameter("stars", clampf(1.0 - gray * 1.6, 0.0, 1.0) if is_night else 0.0)
	Surfaces.set_wet(clampf((shift.value("gray") - 0.8) * 10.0, 0.0, 1.0) if shift.nearest() == "rain" else 0.0)
	_environment.ambient_light_color = _toward_gray(time["ambient"], gray * 0.5)
	_daylight = { "sun": time["sun"] * shift.value("sun") * Quality.sun_factor(), "ambient": time["ambient_energy"], "fog": fog }
	_environment.fog_light_color = horizon
	# 霧濃時，天空也要一起變白，遠景才不會有明顯交界。
	_environment.fog_sky_affect = clampf((fog - 0.004) * 60.0, 0.0, 0.85)
	Surfaces.shader("water").set_shader_parameter("horizon", _toward_gray(horizon, 0.15))
	Surfaces.shader("water").set_shader_parameter("deep", WATER.lerp(horizon, 0.12) * maxf(horizon.get_luminance(), 0.12))
	_show_shade()
	_rain.emitting = shift.nearest() == "rain"


## amount 是眼睛在隧道裡多深。
func shade(amount: float) -> void:
	if not is_equal_approx(amount, _shade):
		_shade = amount
		_show_shade()


func _show_shade() -> void:
	_sun.light_energy = _daylight["sun"] * (1.0 - 0.97 * _shade)
	_environment.ambient_light_energy = _daylight["ambient"] * (1.0 - 0.6 * _shade)
	_environment.fog_density = _daylight["fog"] * (1.0 - 0.9 * _shade)


## 玻璃上的水滴映出來的天空亮度。
func sky_light() -> Color:
	# 晚上還有車頭燈和街燈，水滴不會全黑。
	var light := _environment.fog_light_color.lerp(Color.WHITE, 0.22) if RunConditions.lights_on() else _environment.fog_light_color
	return light.darkened(0.78 * _shade)


func light_ahead(is_lit: bool) -> void:
	_headlight.visible = is_lit


## 車頭燈跟著列車，不跟著鏡頭。front 是車頭的位置和方向。
func place_headlight(front: Transform3D) -> void:
	_headlight.global_transform = front * _headlight_place


## 雨跟著鏡頭，但方向以列車為準：開得越快，雨越像從前面斜著飛過來。
## car 是車頭的位置和方向，車子裡面不會下雨。speed_mps 往前開是正的。
func place_rain(eye: Vector3, car: Transform3D, speed_mps: float, is_under_roof: bool) -> void:
	_rain.visible = not is_under_roof
	# 鏡頭跟著車走，所以雨看起來往車尾移動。
	var fall := Vector3(0, -RAIN_FALL_MPS, speed_mps)
	_rain.direction = fall.normalized()
	_rain.initial_velocity_min = fall.length() * 0.9
	_rain.initial_velocity_max = fall.length() * 1.1
	# 從上風處出發，落下一半時剛好經過鏡頭附近。
	_rain.global_transform = Transform3D(car.basis, eye - car.basis * fall * _rain.lifetime * 0.5)
	_rain_material.set_shader_parameter("to_car", car.affine_inverse())
	_rain_material.set_shader_parameter("length_m", minf(fall.length() * RAIN_BLUR_S, MAX_STREAK_M))


func _setup_rain() -> void:
	_rain_material.shader = load("res://shaders/rain.gdshader")
	_rain_material.set_shader_parameter("color", Color(RAIN_COLOR, 0.3) if RunConditions.time == "night" else RAIN_COLOR)
	var streak := QuadMesh.new()
	streak.size = Vector2(1, 1)
	streak.material = _rain_material
	_rain.mesh = streak
	_rain.amount = Quality.rain_drops()
	_rain.top_level = true
	_rain.local_coords = true
	_rain.particle_flag_align_y = true


func _toward_gray(color: Color, amount: float) -> Color:
	var gray := color.get_luminance() * 0.85
	return color.lerp(Color(gray, gray * 1.02, gray * 1.06), amount)
