class_name Minimap
extends Control
## 小地圖和時刻表。上面是每一站的到達和發車時間，下面是路線、車站、號誌、平交道和列車的位置，上方是行駛方向。
## 拖上面的標題可以移動，拖右下角可以改變大小；地圖裡一指拖動、兩指或滾輪縮放，點兩下回到自己的列車。

## 玩家放開手指，位置、大小或縮放有改變。
signal layout_changed

const BACKGROUND := Color(0.055, 0.086, 0.133, 0.84)
const TABLE := Color(0.055, 0.086, 0.133, 0.96)
const HEADER := Color(0.12, 0.25, 0.45, 0.95)
const INK := Color("e6edf5")
const TRACK := Color("9fb0c2")
## 隧道的路段蓋上一層淡淡的灰色。
const TUNNEL := Color(0.75, 0.8, 0.86, 0.3)
const CURVE := Color("f2c230")
const PLATFORM := Color("e6edf5")
const CROSSING := Color("ffb03d")
const OWN := Color("35d07f")
const ONCOMING := Color("4aa3ff")
const FRONT := Color("ff8a4c")
const HEADER_H := 38.0
const HANDLE := 40.0
const ROW_H := 24.0
const TIME_W := 74.0
const TEXT_SIZE := 17
const DEFAULT_SIZE := Vector2(236, 270)
const MIN_SIZE := Vector2(228, 230)
const MAX_SIZE := Vector2(620, 600)
## 地圖高度涵蓋幾公尺，數字越小放得越大。
const DEFAULT_SPAN_M := 1100.0
const MIN_SPAN_M := 200.0
const MAX_SPAN_M := 5200.0
const BUTTON_ZOOM := 1.5
const WHEEL_ZOOM := 1.2
const POINT_STEP_M := 20.0
const PLATFORM_M := TrackWorld.PLATFORM_LENGTH_M
const SCALES_M: Array[int] = [20, 50, 100, 200, 500, 1000]

enum Grab { NONE, MOVE, RESIZE, MAP }

var span_m := DEFAULT_SPAN_M
## 是不是跟著自己的列車。拖動地圖後會停止跟隨。
var is_following := true

var _session: DriveSession
var _geometry: TrackGeometry
var _points := PackedVector2Array()
var _bounds := Rect2()
var _center := Vector2.ZERO
var _grab := Grab.NONE
## 按著的手指：編號對應位置（整個畫面的座標，視窗移動時才不會跳）。
var _touches := {}


func _ready() -> void:
	get_viewport().size_changed.connect(_keep_on_screen)


func build(session: DriveSession, geometry: TrackGeometry) -> void:
	_session = session
	_geometry = geometry
	var distance := -Yard.TRACK_END_M
	while distance <= session.route.length_m + Yard.TRACK_END_M:
		_points.append(_place(distance))
		distance += POINT_STEP_M
	_bounds = Rect2(_points[0], Vector2.ZERO)
	for point in _points:
		_bounds = _bounds.expand(point)
	_center = _place(session.train.position_m)


## saved 是上次的位置和大小，沒有存過時放在 fallback。
func set_window(saved: Rect2, fallback: Vector2) -> void:
	size = saved.size if saved.has_area() else DEFAULT_SIZE
	position = saved.position if saved.has_area() else fallback - Vector2(0, DEFAULT_SIZE.y)
	_keep_on_screen()


func update_map() -> void:
	if not visible:
		return
	if is_following:
		_center = _place(_session.train.position_m)
	queue_redraw()


func zoom(factor: float) -> void:
	span_m = clampf(span_m * factor, MIN_SPAN_M, MAX_SPAN_M)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_press(event)
		elif _touches.erase(event.index) and _touches.is_empty():
			_grab = Grab.NONE
			layout_changed.emit()
		accept_event()
	elif event is InputEventScreenDrag and _touches.has(event.index):
		_drag(event)
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		zoom(1.0 / WHEEL_ZOOM if event.button_index == MOUSE_BUTTON_WHEEL_UP else WHEEL_ZOOM)
		layout_changed.emit()
		accept_event()


func _press(event: InputEventScreenTouch) -> void:
	var spot: Vector2 = event.position
	_touches[event.index] = position + spot
	if _touches.size() > 1:
		return
	_grab = Grab.MAP
	if spot.y < HEADER_H:
		match floori((size.x - spot.x) / HEADER_H):
			0: zoom(1.0 / BUTTON_ZOOM)
			1: zoom(BUTTON_ZOOM)
			2: is_following = true
			_:
				_grab = Grab.MOVE
				return
		_grab = Grab.NONE
	elif spot.y < _map_top():
		_grab = Grab.MOVE
	elif spot.x > size.x - HANDLE and spot.y > size.y - HANDLE:
		_grab = Grab.RESIZE
	elif event.double_tap:
		is_following = true


func _drag(event: InputEventScreenDrag) -> void:
	var before: Vector2 = _touches[event.index]
	var now: Vector2 = position + event.position
	_touches[event.index] = now
	var moved := now - before
	match _grab:
		Grab.MOVE:
			position += moved
			_keep_on_screen()
		Grab.RESIZE:
			size = (size + moved).clamp(MIN_SIZE, MAX_SIZE)
			_keep_on_screen()
		Grab.MAP:
			if _touches.size() == 1:
				is_following = false
				_center = (_center - moved / _pixels_per_m()).clamp(_bounds.position, _bounds.end)
			else:
				_pinch(event.index, before, now)


func _pinch(index: int, before: Vector2, now: Vector2) -> void:
	for other: int in _touches:
		if other != index:
			var from: float = before.distance_to(_touches[other])
			var to: float = now.distance_to(_touches[other])
			if from > 1.0 and to > 1.0:
				zoom(from / to)
			return


## 標題一定要留在畫面裡，才拖得回來。
func _keep_on_screen() -> void:
	var screen := get_viewport_rect().size
	size = size.clamp(MIN_SIZE, MAX_SIZE).min(screen)
	position = position.clamp(Vector2.ZERO, screen - size)


## 時刻表下緣，再往下才是地圖。
func _map_top() -> float:
	return HEADER_H + ROW_H * (_session.route.last_station - _session.route.first_station + 2) + 6.0


func _pixels_per_m() -> float:
	return (size.y - _map_top()) / span_m


## 路線上某個位置在地圖平面上的座標，單位公尺。side 是往右偏多少。
func _place(distance_m: float, side := 0.0) -> Vector2:
	var point := _geometry.at(distance_m) * Vector3(side, 0, 0)
	return Vector2(point.x, point.z)


func _to_map(point: Vector2) -> Vector2:
	return (point - _center) * _pixels_per_m() + Vector2(size.x / 2.0, (size.y + _map_top()) / 2.0)


## 沿著路線往右的方向，用來把號誌和站名放在軌道旁邊。
func _right_at(distance_m: float) -> Vector2:
	return (_place(distance_m, 1.0) - _place(distance_m)).normalized()


func _draw() -> void:
	if _session == null:
		return
	var frame := StyleBoxFlat.new()
	frame.bg_color = BACKGROUND
	frame.set_corner_radius_all(14)
	draw_style_box(frame, Rect2(Vector2.ZERO, size))
	_draw_track()
	_draw_yards()
	_draw_places()
	_draw_trains()
	_draw_scale()
	_draw_timetable()
	_draw_header()


func _draw_track() -> void:
	var gap := maxf(TrackWorld.OPPOSITE_X * _pixels_per_m(), 4.0)
	for side: float in [1.0, 0.0]:
		var line := PackedVector2Array()
		for i in _points.size():
			var next := _points[mini(i + 1, _points.size() - 1)] - _points[maxi(i - 1, 0)]
			line.append(_to_map(_points[i]) + next.orthogonal().normalized() * -gap * side)
		draw_polyline(line, TRACK if side == 0.0 else Color(TRACK, 0.4), 3.0 if side == 0.0 else 2.0, true)
	for tunnel: Dictionary in _session.route.tunnels:
		var line := PackedVector2Array()
		var distance: float = tunnel["from_m"]
		while distance < tunnel["to_m"]:
			line.append(_to_map(_place(distance)) + _right_at(distance) * gap / 2.0)
			distance += POINT_STEP_M
		draw_polyline(line, TUNNEL, gap + 12.0)
	for section: Dictionary in _session.route.speed_limits:
		# 機廠另外畫，不標限速。
		if section["reason"] == Yard.NAME:
			continue
		var line := PackedVector2Array()
		var distance: float = section["from_m"]
		while distance < section["to_m"]:
			line.append(_to_map(_place(distance)))
			distance += POINT_STEP_M
		draw_polyline(line, CURVE, 4.0, true)
		var middle: float = (section["from_m"] + section["to_m"]) / 2.0
		_write(_to_map(_place(middle)) + _right_at(middle) * (gap + 10.0), "%d" % int(section["limit_kmh"]), CURVE, 15)


## 路線兩端的機廠：一個方框和名字。
func _draw_yards() -> void:
	var gap := maxf(TrackWorld.OPPOSITE_X * _pixels_per_m(), 4.0)
	for end: Array in [[-Yard.TRACK_END_M, -Yard.SHED_M], [_session.route.length_m + Yard.SHED_M, _session.route.length_m + Yard.TRACK_END_M]]:
		var right := _right_at(end[0])
		var corners := PackedVector2Array()
		for corner: Array in [[0, -1.0], [1, -1.0], [1, 1.0], [0, 1.0], [0, -1.0]]:
			corners.append(_to_map(_place(end[corner[0]])) + right * (gap * 0.5 + corner[1] * (gap + 7.0)))
		draw_polyline(corners, PLATFORM, 2.5, true)
		var is_target: bool = _session.is_heading_to_yard() and end[0] > 0.0
		_write((corners[2] + corners[3]) / 2.0 + right * 10.0, Yard.NAME, OWN if is_target else INK, 18)


func _draw_places() -> void:
	var route := _session.route
	var pixels := _pixels_per_m()
	var gap := maxf(TrackWorld.OPPOSITE_X * pixels, 4.0)
	for position_m: float in route.crossings:
		var spot := _to_map(_place(position_m)) + _right_at(position_m) * gap / 2.0
		for arm: Vector2 in [Vector2(6, 6), Vector2(6, -6)]:
			draw_line(spot - arm, spot + arm, CROSSING, 2.5, true)
	for i in _session.signals.positions.size():
		var place: float = _session.signals.positions[i]
		var spot := _to_map(_place(place)) - _right_at(place) * 9.0
		draw_circle(spot, 5.5, Color.BLACK)
		draw_circle(spot, 4.0, SignalPost.LIT[_session.signals.aspects[i]])
	for i in route.stations.size():
		var stop: float = route.stations[i]["position_m"]
		var right := _right_at(stop)
		var top := _to_map(_place(stop))
		var bottom := _to_map(_place(stop - PLATFORM_M))
		for offset: float in [-6.0, gap + 6.0]:
			draw_line(top + right * offset, bottom + right * offset, PLATFORM, 5.0)
		if top.distance_to(bottom) < 8.0:
			draw_circle(top + right * gap / 2.0, 6.0, PLATFORM)
		var is_target: bool = i == _session.next_station
		_write((top + bottom) / 2.0 + right * (gap + 15.0), route.stations[i]["name"], OWN if is_target else INK, 18)


func _draw_trains() -> void:
	var gap := maxf(TrackWorld.OPPOSITE_X * _pixels_per_m(), 4.0)
	if _session.oncoming.is_present:
		_draw_train(_session.oncoming.head_m, _session.oncoming.tail_m(), ONCOMING, gap)
	if _session.front_train.is_present:
		_draw_train(_session.front_train.position_m, _session.front_train.position_m - _session.front_train.length_m, FRONT, 0.0)
	var front := _session.train.position_m
	_draw_train(front, front - _session.train.length_m, OWN, 0.0)


## 列車是一條粗線，車頭是三角形。
func _draw_train(head_m: float, tail_m: float, color: Color, offset: float) -> void:
	var right := _right_at(head_m)
	var head := _to_map(_place(head_m)) + right * offset
	var tail := _to_map(_place(tail_m)) + right * offset
	var forward := right.orthogonal() * (1.0 if head_m > tail_m else -1.0)
	draw_line(tail, head, Color.BLACK, 9.0)
	draw_line(tail, head, color, 6.0)
	draw_colored_polygon([head + forward * 13.0, head - right * 9.0 - forward * 3.0, head + right * 9.0 - forward * 3.0], Color.BLACK)
	draw_colored_polygon([head + forward * 10.0, head - right * 6.5 - forward * 1.5, head + right * 6.5 - forward * 1.5], color)


## 左下角的比例尺。
func _draw_scale() -> void:
	var length := SCALES_M[0]
	for candidate in SCALES_M:
		if candidate * _pixels_per_m() <= size.x * 0.32:
			length = candidate
	var from := Vector2(12, size.y - 10)
	var to := from + Vector2(length * _pixels_per_m(), 0)
	draw_line(from, to, INK, 2.0)
	for end: Vector2 in [from, to]:
		draw_line(end, end - Vector2(0, 6), INK, 2.0)
	_write(from + Vector2(0, -16), "%d 公尺" % length, INK, 14)
	for i in 3:
		draw_line(size - Vector2(8 + i * 7.0, 6), size - Vector2(6, 8 + i * 7.0), Color(INK, 0.75), 2.0)


## 只列這一趟會停的站。已經過的變暗，下一站是綠色。
func _draw_timetable() -> void:
	var route := _session.route
	draw_rect(Rect2(0, HEADER_H, size.x, _map_top() - HEADER_H), TABLE)
	draw_line(Vector2(0, _map_top()), Vector2(size.x, _map_top()), Color(INK, 0.35), 1.0)
	var y := HEADER_H + ROW_H * 0.8
	_draw_row(y, "站名", "到達", "發車", Color(INK, 0.6))
	for i in range(route.first_station, route.last_station + 1):
		y += ROW_H
		var is_next := i == _session.next_station
		if is_next:
			draw_rect(Rect2(6, y - ROW_H * 0.76, size.x - 12, ROW_H), Color(OWN, 0.16))
		_draw_row(y, route.stations[i]["name"],
			RunConditions.clock(_session.arrive_s_at(i)) if i > route.first_station else "",
			RunConditions.clock(route.stations[i]["depart_s"]) if i < route.last_station else "",
			OWN if is_next else Color(INK, 0.45) if i < _session.next_station else INK)


func _draw_row(y: float, station: String, arrive: String, depart: String, color: Color) -> void:
	var font := get_theme_default_font()
	draw_string(font, Vector2(12, y), station, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, color)
	draw_string(font, Vector2(size.x - TIME_W * 2.0 - 12, y), arrive, HORIZONTAL_ALIGNMENT_RIGHT, TIME_W, TEXT_SIZE, color)
	draw_string(font, Vector2(size.x - TIME_W - 8, y), depart, HORIZONTAL_ALIGNMENT_RIGHT, TIME_W, TEXT_SIZE, color)


func _draw_header() -> void:
	var bar := StyleBoxFlat.new()
	bar.bg_color = HEADER
	bar.corner_radius_top_left = 14
	bar.corner_radius_top_right = 14
	draw_style_box(bar, Rect2(0, 0, size.x, HEADER_H))
	draw_string(get_theme_default_font(), Vector2(12, 25), "地圖・時刻表", HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, INK)
	var half := HEADER_H / 2.0
	var plus := Vector2(size.x - half, half)
	var minus := plus - Vector2(HEADER_H, 0)
	var target := minus - Vector2(HEADER_H, 0)
	draw_line(plus - Vector2(8, 0), plus + Vector2(8, 0), INK, 3.0)
	draw_line(plus - Vector2(0, 8), plus + Vector2(0, 8), INK, 3.0)
	draw_line(minus - Vector2(8, 0), minus + Vector2(8, 0), INK, 3.0)
	# 準心：亮的時候表示正在跟著列車。
	var aim := OWN if is_following else INK
	draw_arc(target, 8.0, 0.0, TAU, 20, aim, 2.5, true)
	draw_circle(target, 3.0, aim)


## 標題列會蓋住超出的部分，左右超出則由 clip_contents 裁掉。
func _write(place: Vector2, text: String, color: Color, font_size: int) -> void:
	var font := get_theme_default_font()
	var spot := place + Vector2(0, font_size * 0.36)
	draw_string_outline(font, spot, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color(0, 0, 0, 0.75))
	draw_string(font, spot, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
