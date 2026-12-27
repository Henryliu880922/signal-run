class_name YardModel
extends Node3D
## 端點車站後面的機廠：道岔、停車線、車庫、停著的列車，以及車檔和牆上的黃黑警示牌。
## 路線兩端各有一座，樣子一樣，位置用「離車站幾公尺」表示。

const RAIL_TOP := TrackWorld.RAIL_TOP
## 停車線在本線左邊，車庫一共蓋住四條軌道。
const PARKED_CARS := 4
const SIDINGS: Array[float] = [-4.4, -8.8]
const TRACKS: Array[float] = [-8.8, -4.4, 0.0, TrackWorld.OPPOSITE_X]
const LEFT_WALL := -11.7
const RIGHT_WALL := 7.5
const EAVE_Y := 7.2
const RIDGE_Y := 9.4
const FRAME_PITCH_M := 9.6
const GANTRY_X := -11.6
const GANTRY_PITCH_M := 45.0
const STEEL_WALL := Color("a9b4b6")
const ROOF := Color("6f7f86")
const FRAME := Color("5d6f78")
const YELLOW := Color("f2c230")

var _world: TrackWorld
## 1 是路線終點後面，-1 是起點後面。
var _way := 1.0
var _base_m := 0.0
var _batch := MeshBatch.new(true)


func build(world: TrackWorld, way: float, base_m: float, lights_on: bool) -> void:
	_world = world
	_way = way
	_base_m = base_m
	_add_side_tracks()
	_add_ground()
	_add_gantries()
	_add_shed(lights_on)
	for x in TRACKS:
		_add_buffer(x)
	_batch.commit(self, Quality.view_m())
	_add_parked_trains(lights_on)


## 離車站 out_m 公尺、軌道中心右邊 x 的位置。+Z 朝向車站，所以牌子的正面都對著開進來的列車。
func _at(out_m: float, x: float, y: float) -> Transform3D:
	var frame := _world.geometry.at(_base_m + _way * out_m).translated_local(Vector3(x, y, 0))
	return frame if _way > 0.0 else frame.rotated_local(Vector3.UP, PI)


func _box(out_m: float, x: float, y: float, size: Vector3, material: Material, color := Color.WHITE) -> void:
	_batch.box(_at(out_m, x, y), size, material, color)


## 軌道從 from_m 開始，在 60 公尺內由 start_x 平移到 end_x。
static func _shift(out_m: float, from_m: float, start_x: float, end_x: float) -> float:
	return lerpf(start_x, end_x, smoothstep(from_m, from_m + 60.0, out_m))


func _add_side_tracks() -> void:
	var paths := [
		[55.0, 115.0, 0.0, TrackWorld.OPPOSITE_X],
		[110.0, Yard.TRACK_END_M, 0.0, SIDINGS[0]],
		[180.0, Yard.TRACK_END_M, SIDINGS[0], SIDINGS[1]],
	]
	for path: Array in paths:
		var shift := func(distance: float) -> float: return _shift((distance - _base_m) * _way, path[0], path[2], path[3])
		var ends := [_base_m + _way * path[0], _base_m + _way * path[1]]
		_world.add_track(minf(ends[0], ends[1]), maxf(ends[0], ends[1]), shift)


## 停車線下面的道碴，以及車庫後面的草地。
func _add_ground() -> void:
	var ballast := Surfaces.photo("ballast")
	var out := 100.0
	while out < Yard.WALL_M:
		_box(out + 10.0, -7.7, -0.24, Vector3(11.0, 0.5, 20.0), ballast, Color("c9c2ba"))
		out += 20.0
	_box(Yard.WALL_M + 60.0, 2.0, -0.2, Vector3(17.0, 0.5, 118.0), Surfaces.photo("grass"), Color("b9b2ac"))


## 跨過停車線的門型架，吊著電車線。
func _add_gantries() -> void:
	var out := 160.0
	while out < Yard.SHED_M - 5.0:
		_batch.tube(_at(out, GANTRY_X, 3.3), 0.15, 8.0, Surfaces.photo("concrete"))
		for y: float in [6.55, 6.97]:
			_box(out, GANTRY_X / 2.0, y, Vector3(-GANTRY_X, 0.07, 0.07), Surfaces.coat("metal"), FRAME)
		for i in 12:
			_box(out, -0.4 - i, 6.76, Vector3(0.05, 0.42, 0.05), Surfaces.coat("metal"), FRAME)
		for x: float in SIDINGS:
			_batch.tube(_at(out, x, 6.3), 0.07, 0.42, Surfaces.coat("gloss"), Color("d8d4c8"), 8)
		out += GANTRY_PITCH_M


func _add_shed(lights_on: bool) -> void:
	var paint := Surfaces.coat("paint")
	var concrete := Surfaces.photo("concrete")
	var length := Yard.WALL_M - Yard.SHED_M
	var middle := (Yard.WALL_M + Yard.SHED_M) / 2.0
	var width := RIGHT_WALL - LEFT_WALL
	var center := (RIGHT_WALL + LEFT_WALL) / 2.0
	for x: float in [LEFT_WALL, RIGHT_WALL]:
		_box(middle, x, 1.2, Vector3(0.25, 2.6, length), concrete, Color("c8c4bb"))
		_box(middle, x, 6.2, Vector3(0.16, 2.0, length), paint, STEEL_WALL)
		# 高處的一排採光窗。
		_box(middle, x, 3.85, Vector3(0.08, 2.7, length), Surfaces.coat("glass"), Color("9db7c4"))
		var post := 0.0
		while post <= length:
			_box(Yard.SHED_M + post, x, 3.6, Vector3(0.3, 7.2, 0.3), paint, FRAME)
			post += FRAME_PITCH_M / 2.0
	_add_back_wall(center, width)
	_add_roof(center, width, middle, length)
	# 正面上方的山牆和機廠的名牌。
	var front := Surfaces.coat("paint")
	_box(Yard.SHED_M, center, 7.0, Vector3(width, 0.9, 0.2), front, STEEL_WALL)
	_add_gable(Yard.SHED_M, center, width)
	_box(Yard.SHED_M - 0.16, center, 7.9, Vector3(5.2, 1.3, 0.1), paint, TrackWorld.SIGN_BLUE)
	_world.add_label(_at(Yard.SHED_M - 0.24, center, 7.9), Vector3.ZERO, Yard.NAME, Color.WHITE, 0.95)
	# 軌道之間的檢修走道，邊緣漆成黃色。
	for x: float in [-6.6, -2.2, 2.2]:
		_box(middle, x, 0.2, Vector3(1.3, 0.5, length - 6.0), concrete, Color("bdb9b0"))
		for side: float in [-1.0, 1.0]:
			_box(middle, x + side * 0.58, 0.456, Vector3(0.12, 0.012, length - 6.0), paint, YELLOW)
	_add_lamps(center, middle, length, lights_on)


## 後牆：下半部是水泥，中間一整條黃黑斜紋，每條軌道正前方各有一面警示牌。
func _add_back_wall(center: float, width: float) -> void:
	var out := Yard.WALL_M
	_box(out, center, 1.6, Vector3(width, 3.4, 0.25), Surfaces.photo("concrete"), Color("c8c4bb"))
	_box(out, center, 5.3, Vector3(width, 4.0, 0.16), Surfaces.coat("paint"), STEEL_WALL)
	_add_gable(out, center, width)
	_box(out - 0.15, center, 1.0, Vector3(width - 0.4, 0.55, 0.05), Surfaces.photo("hazard"))
	for x in TRACKS:
		_add_warning(_at(out - 0.2, x, 3.1), Vector2(3.0, 1.5))


func _add_gable(out_m: float, center: float, width: float) -> void:
	var place := _at(out_m, center, 0)
	for turn: float in [0.0, PI]:
		var half := width / 2.0
		var corners := [Vector3(-half, EAVE_Y, 0.08), Vector3(half, EAVE_Y, 0.08), Vector3(0, RIDGE_Y, 0.08), Vector3(0, RIDGE_Y, 0.08)]
		_batch.panel(place.rotated_local(Vector3.UP, turn), corners, Surfaces.coat("paint"), STEEL_WALL)


func _add_roof(center: float, width: float, middle: float, length: float) -> void:
	var half := width / 2.0 + 0.5
	var angle := atan2(RIDGE_Y - EAVE_Y, width / 2.0)
	for side: float in [-1.0, 1.0]:
		var place := _at(middle, center, (EAVE_Y + RIDGE_Y) / 2.0).translated_local(Vector3(side * width / 4.0, 0.05, 0))
		_batch.box(place.rotated_local(Vector3.BACK, -side * angle), Vector3(half / cos(angle), 0.12, length + 1.2), Surfaces.coat("metal"), ROOF)
	# 屋架。
	var out := 0.0
	while out <= length:
		_box(Yard.SHED_M + out, center, EAVE_Y - 0.1, Vector3(width, 0.22, 0.16), Surfaces.coat("paint"), FRAME)
		_box(Yard.SHED_M + out, center, (EAVE_Y + RIDGE_Y) / 2.0, Vector3(0.14, RIDGE_Y - EAVE_Y, 0.14), Surfaces.coat("paint"), FRAME)
		out += FRAME_PITCH_M


func _add_lamps(center: float, middle: float, length: float, lights_on: bool) -> void:
	for x: float in [-6.6, -2.2, 2.2]:
		for i in 5:
			var out := Yard.SHED_M + (i + 0.5) * length / 5.0
			_box(out, x, 6.75, Vector3(0.34, 0.1, 4.2), Surfaces.coat("paint"), FRAME)
			_box(out, x, 6.68, Vector3(0.2, 0.06, 4.0), Surfaces.glow(), TrackWorld.LAMP_LIGHT)
	# 屋頂下比外面暗，天黑時才需要亮一點的燈。
	var lamp := OmniLight3D.new()
	lamp.light_color = TrackWorld.LAMP_LIGHT
	lamp.light_energy = 2.2 if lights_on else 0.9
	lamp.omni_range = 34.0
	lamp.transform = _at(middle + 8.0, center + 2.0, 6.0)
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 300.0
	add_child(lamp)


## 鐵軌盡頭的車檔，上面立著黃黑警示牌。
func _add_buffer(x: float) -> void:
	var out := Yard.BUFFER_M
	var metal := Surfaces.coat("paint")
	for side: float in [-TrackWorld.RAIL_X, TrackWorld.RAIL_X]:
		_box(out, x + side, 0.85, Vector3(0.16, 1.1, 0.2), metal, Color("8c2f2a"))
		var brace := _at(out + 0.6, x + side, 0.8).rotated_local(Vector3.RIGHT, -0.75)
		_batch.box(brace, Vector3(0.12, 0.14, 1.6), metal, Color("8c2f2a"))
		_batch.tube(_at(out - 0.05, x + side, 1.7), 0.04, 1.0, Surfaces.coat("metal"), TrackWorld.POLE, 8)
	_box(out - 0.12, x, 1.08, Vector3(2.3, 0.42, 0.18), Surfaces.photo("hazard"))
	_add_warning(_at(out - 0.14, x, 1.95), Vector2(1.9, 0.95))


func _add_warning(place: Transform3D, size: Vector2) -> void:
	_batch.box(place, Vector3(size.x + 0.06, size.y + 0.06, 0.05), Surfaces.coat("metal"), TrackWorld.POLE)
	var half := size / 2.0
	var corners := [Vector3(-half.x, -half.y, 0.03), Vector3(half.x, -half.y, 0.03), Vector3(half.x, half.y, 0.03), Vector3(-half.x, half.y, 0.03)]
	_batch.panel(place, corners, Surfaces.picture("track_end", 0.6), Color.WHITE, Rect2(0, 0, 1, 1))


## 停車線上休息的列車，集電弓收起來。流暢畫質只放一列。
func _add_parked_trains(lights_on: bool) -> void:
	var count := SIDINGS.size() if Quality.has_shadows() else 1
	for i in count:
		var train := FrontTrainModel.new()
		add_child(train)
		train.build(PARKED_CARS, lights_on)
		train.set_pantograph(0.0)
		var length := PARKED_CARS * FrontTrainModel.CAR_LENGTH_M
		var out := Yard.STOP_M - i * 6.0
		train.place(_base_m + out if _way > 0.0 else _base_m - out + length, _world.geometry, SIDINGS[i])
		train.set_view(Quality.view_m())
