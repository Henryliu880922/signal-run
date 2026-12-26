class_name Bench
extends Node
## 開發用：在手機上量出哪一部分最吃效能。只有使用者資料夾裡有 bench 這個檔案時才會執行，那個檔案只能用偵錯安裝的電腦放進去。
## 每次關掉或換掉一部分，量平均一個畫面要幾毫秒，結果印在紀錄裡，量完就刪掉那個檔案。

const TRIGGER := "user://bench"
const SETTLE_S := 1.0
const MEASURE_S := 2.0

var _game: Node3D
var _viewport: Viewport


static func is_wanted() -> bool:
	return FileAccess.file_exists(TRIGGER)


func run(game: Node3D) -> void:
	_game = game
	_viewport = game.get_viewport()
	DirAccess.remove_absolute(TRIGGER)
	print("BENCH ", Device.describe(), " quality ", Quality.level(), " window ", DisplayServer.window_get_size())
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(_viewport.get_viewport_rid(), true)
	RenderingServer.viewport_set_measure_render_time(game.get_node("%DashboardViewport").get_viewport_rid(), true)
	await _wait(6.0)
	while not game.is_prepared:
		await get_tree().process_frame
	await _wait(2.0)
	var world: Node = game.get_node("%TrackWorld")
	var hud: CanvasLayer = game.get_node("%Hud")
	var dash: SubViewport = game.get_node("%DashboardViewport")
	var environment: Environment = game.get_node("%WorldEnvironment").environment
	var normal := _viewport.scaling_3d_scale
	await _measure("clear, stopped")
	for scale: float in [0.7, 0.4]:
		_viewport.scaling_3d_scale = scale
		await _measure("scale %.2f" % scale)
	_viewport.scaling_3d_scale = normal
	environment.fog_enabled = false
	await _measure("no fog")
	environment.fog_enabled = true
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	await _measure("no tonemap")
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var camera: Camera3D = game.get_node("%Camera")
	var far := camera.far
	camera.far = 200.0
	await _measure("view 200 m")
	camera.far = far
	world.hide()
	await _measure("no world")
	world.show()
	RunConditions.weather = "rain"
	game._atmosphere.show_weather(WeatherShift.new("rain"))
	game._cab.windshield.start(true)
	await _measure("rain, stopped")
	var glass: MeshInstance3D = game._cab.windshield._glass
	var glass_layers := glass.layers
	glass.layers = 0
	await _measure("rain without glass drops")
	glass.layers = glass_layers
	game.get_node("%Rain").layers = 0
	await _measure("rain without falling rain")
	game.get_node("%Rain").layers = 1
	var full: Shader = load("res://shaders/rain_glass.gdshader")
	var rain: RainGlass = game._cab.windshield.rain
	var cheap := rain.wiped.shader
	for material: ShaderMaterial in [rain.wiped, rain.front, rain.sides]:
		material.shader = full
	await _measure("rain with old glass", 3.0)
	for material: ShaderMaterial in [rain.wiped, rain.front, rain.sides]:
		material.shader = cheap
	game._set_auto(true)
	for part in 6:
		await _measure("rain, driving %d" % (part + 1), 2.5)
		print("BENCH speed %.0f km/h at %.0f m" % [game.session.train.speed_mps * 3.6, game.session.train.position_m])
	game._set_auto(false)
	# 從這裡開始越關越多，最後什麼都不畫，看剩下多少。
	_viewport.disable_3d = true
	await _measure("+ no 3d")
	hud.hide()
	await _measure("+ no hud")
	game.process_mode = Node.PROCESS_MODE_DISABLED
	dash.render_target_update_mode = SubViewport.UPDATE_DISABLED
	await _measure("+ no scripts, no dashboard")
	for sound: Node in game.find_children("*", "AudioStreamPlayer", true, false):
		sound.stop()
	await _measure("+ no sound (empty)")
	print("BENCH done")
	queue_free()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _measure(label: String, settle_s := SETTLE_S) -> void:
	await _wait(settle_s)
	var frames := Engine.get_frames_drawn()
	var from := Time.get_ticks_usec()
	var process_s := 0.0
	var physics_s := 0.0
	var cpu_ms := 0.0
	var gpu_ms := 0.0
	var samples := 0
	while Time.get_ticks_usec() - from < MEASURE_S * 1000000.0:
		await get_tree().process_frame
		process_s += Performance.get_monitor(Performance.TIME_PROCESS)
		physics_s += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		cpu_ms += RenderingServer.viewport_get_measured_render_time_cpu(_viewport.get_viewport_rid()) + RenderingServer.get_frame_setup_time_cpu()
		gpu_ms += RenderingServer.viewport_get_measured_render_time_gpu(_viewport.get_viewport_rid())
		samples += 1
	var spent_ms := (Time.get_ticks_usec() - from) / 1000.0
	print("BENCH %-28s %6.1f ms/frame  process %5.1f  physics %4.1f  draw cpu %5.1f  gpu %5.1f  draws %d  tris %d" % [
		label, spent_ms / maxi(1, Engine.get_frames_drawn() - frames), process_s / samples * 1000.0, physics_s / samples * 1000.0, cpu_ms / samples, gpu_ms / samples,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
	])
