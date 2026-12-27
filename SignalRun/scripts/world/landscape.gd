class_name Landscape
extends RefCounted
## 有山有海的路線：地形高低、隧道和海。高度都是和軌道比，單位公尺。
## 平地的路線不會用到這裡，地面由 TrackWorld 鋪成一條平的帶子。

## 兩條軌道的正中間，地形以這裡為準左右對稱。
const CENTER_X := TrackWorld.OPPOSITE_X / 2.0
## 平地的剖面：[離中間多遠, 高度]。
const FLAT: Array[Vector2] = [Vector2(4.8, 0.02), Vector2(8.2, -0.5), Vector2(16.2, TrackWorld.GROUND_Y), Vector2(92.2, TrackWorld.GROUND_Y), Vector2(302.2, -1.6)]
const COLUMNS: Array[float] = [0.0, 4.8, 8.2, 10.0, 12.0, 14.0, 17.0, 21.0, 27.0, 36.0, 50.0, 70.0, 95.0, 130.0, 180.0, 240.0, 302.2]
const ROW_M := 10.0

## 靠近隧道口時，兩旁的山坡從這麼遠開始慢慢逼近。
const CUTTING_M := 260.0
const CUTTING_FROM := 10.0
const HILL_M := 34.0
## 隧道上面的土至少這麼高。
const COVER_M := 10.0
## 隧道的內牆：半寬、直牆的高度、拱頂再高多少。
const BORE_HALF := 5.9
const BORE_WALL := 3.4
const BORE_RISE := 4.8
const PORTAL_HALF := 17.0
const PORTAL_TOP := 10.7
const LAMP_PITCH_M := 20.0
## 進隧道這麼深，眼睛才完全感覺到暗。
const SHADE_M := 45.0

const SEA_Y := -3.4
const SEA_EASE_M := 90.0
const SEA_FAR_M := 600.0
## 離車站這麼遠，遠處才有山。
const WILD_FROM_M := 500.0
const WILD_M := 500.0
const MOUTH := Color("b9b5aa")

var _world: TrackWorld
var _route: Route
var _lining: StandardMaterial3D
var _shadow: StandardMaterial3D


static func is_needed(route: Route) -> bool:
	return route.scenery == "coast"


func _init(world: TrackWorld, route: Route) -> void:
	_world = world
	_route = route


## 離本線中心 x 公尺的地面，比平地高多少。
func rise_at(distance: float, x: float) -> float:
	return height_at(distance, x) - _flat(absf(x - CENTER_X))


func height_at(distance: float, x: float) -> float:
	var out := absf(x - CENTER_X)
	var height := _land(distance, out, signf(x - CENTER_X))
	return maxf(height, _cover(distance, out)) if _route.is_in_tunnel(distance) else height


## 這裡能不能蓋房子或種樹。
func is_dry(distance: float, x: float) -> bool:
	return height_at(distance, x) > SEA_Y + 1.6


func add_ground(material: Material) -> void:
	var from := TrackGeometry.START_M
	for tunnel: Dictionary in _route.tunnels:
		_add_land(from, tunnel["from_m"], material)
		_add_land(tunnel["from_m"], tunnel["to_m"], material)
		_add_floor(tunnel["from_m"], tunnel["to_m"], material)
		from = tunnel["to_m"]
	_add_land(from, _world.geometry.end_m, material)
	for sea: Dictionary in _route.seas:
		_add_sea(sea)


func add_tunnels(batch: MeshBatch) -> void:
	_lining = Surfaces.photo("concrete").duplicate()
	_shadow = StandardMaterial3D.new()
	_shadow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	show_shade(0.0)
	for tunnel: Dictionary in _route.tunnels:
		var from: float = tunnel["from_m"]
		var to: float = tunnel["to_m"]
		var section := []
		for spot in _bore():
			section.append(Vector2(CENTER_X + spot.x, spot.y))
		section.reverse()
		_world.add_ribbon(section, _lining, Color("a8a49a"), from, to)
		# 從外面看進去，隧道裡的地面是暗的。
		_world.add_ribbon([Vector2(CENTER_X - BORE_HALF, TrackWorld.RAIL_TOP + 0.02), Vector2(CENTER_X + BORE_HALF, TrackWorld.RAIL_TOP + 0.02)], _shadow, Color.WHITE, from + 1.0, to - 1.0)
		_add_portal(batch, _world.geometry.at(from), tunnel["name"])
		_add_portal(batch, _world.geometry.at(to).rotated_local(Vector3.UP, PI).translated_local(Vector3(-CENTER_X * 2.0, 0, 0)), tunnel["name"])
		_add_lamps(from, to)


## amount 是玩家的眼睛在隧道裡多深，0 在外面，1 在裡面。
## 在外面時隧道裡看起來很暗，進去之後改由整個場景變暗。
func show_shade(amount: float) -> void:
	if _lining == null:
		return
	_lining.albedo_color = Color(0.2, 0.2, 0.2).lerp(Color.WHITE, amount)
	_shadow.albedo_color = Color(0, 0, 0, 0.8 * (1.0 - amount))


## 平地加上隧道口的山坡、遠處的山和海。side 是 -1（左）或 1（右）。
func _land(distance: float, out: float, side: float) -> float:
	var height := _flat(out)
	var bumps := 1.0 + 0.3 * sin(distance * 0.021 + side * 1.7) * sin(distance * 0.0083 + out * 0.03)
	var near := _tunnel_nearness(distance)
	if near > 0.0:
		var from := lerpf(46.0, CUTTING_FROM, near)
		height += clampf((out - from) * lerpf(0.5, 1.7, near), 0.0, (COVER_M + 2.0) * near) + clampf((out - from - 7.0) * 0.32 * near, 0.0, HILL_M * near) * bumps
	var wet := 0.0
	for sea: Dictionary in _route.seas:
		var part := _between(distance, sea["from_m"], sea["to_m"], SEA_EASE_M)
		if side == sea["side"]:
			wet = maxf(wet, part)
		else:
			# 海的另一邊是山。
			height += clampf((out - 26.0) * 0.55, 0.0, HILL_M) * bumps * part
	var wild := smoothstep(WILD_FROM_M, WILD_FROM_M + WILD_M, _station_distance(distance)) * (1.0 - near) * (1.0 - wet)
	height += clampf((out - 62.0) * 0.3, 0.0, HILL_M) * bumps * wild
	var shore := -clampf((out - 11.5) * 0.75, 0.0, 9.0)
	return lerpf(height, minf(height, _flat(out) + shore), wet)


## 隧道上面的山頂，中間微微隆起。
func _cover(distance: float, out: float) -> float:
	return COVER_M + 5.0 * _tunnel_depth(distance) * maxf(0.0, 1.0 - out / 60.0)


## 在隧道裡多深，兩端是 0，走 100 公尺之後是 1。
func _tunnel_depth(distance: float) -> float:
	return smoothstep(0.0, 100.0, _route.tunnel_depth(distance))


## 0 是離隧道很遠，1 是隧道口和隧道裡。
func _tunnel_nearness(distance: float) -> float:
	return smoothstep(-CUTTING_M, 0.0, _route.tunnel_depth(distance))


func _station_distance(distance: float) -> float:
	var nearest := INF
	for station: Dictionary in _route.stations:
		nearest = minf(nearest, absf(distance - station["position_m"]))
	return nearest


static func _between(distance: float, from: float, to: float, ease_m: float) -> float:
	return smoothstep(from - ease_m, from, distance) * (1.0 - smoothstep(to, to + ease_m, distance))


static func _flat(out: float) -> float:
	for i in FLAT.size():
		if out <= FLAT[i].x:
			return FLAT[i].y if i == 0 else remap(out, FLAT[i - 1].x, FLAT[i].x, FLAT[i - 1].y, FLAT[i].y)
	return FLAT[-1].y


func _add_land(from: float, to: float, material: Material) -> void:
	var xs: Array[float] = []
	for i in range(COLUMNS.size() - 1, 0, -1):
		xs.append(CENTER_X - COLUMNS[i])
	for out in COLUMNS:
		xs.append(CENTER_X + out)
	var is_tunnel := _route.is_in_tunnel((from + to) / 2.0)
	var height := func(distance: float, x: float) -> float:
		var out := absf(x - CENTER_X)
		var land := _land(distance, out, signf(x - CENTER_X))
		return maxf(land, _cover(distance, out)) if is_tunnel else land
	_add_sheet(xs, height, from, to, material)


## 隧道裡面的地面，和外面的道碴接在一起。
func _add_floor(from: float, to: float, material: Material) -> void:
	_add_sheet([CENTER_X - 8.2, CENTER_X - 4.8, CENTER_X + 4.8, CENTER_X + 8.2] as Array[float], func(_distance: float, x: float) -> float: return _flat(absf(x - CENTER_X)), from, to, material)


## 照高度鋪一張面，一段一段做，遠的可以不畫。貼圖座標是橫向距離和沿線距離。
func _add_sheet(xs: Array[float], height: Callable, from: float, to: float, material: Material) -> void:
	var start := from
	while start < to - 0.1:
		var finish := minf(start + TrackWorld.CHUNK_M, to)
		var rows := maxi(1, ceili((finish - start) / ROW_M))
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for r in rows + 1:
			var distance := lerpf(start, finish, float(r) / rows)
			var frame := _world.geometry.at(distance)
			for x in xs:
				var y: float = height.call(distance, x)
				var across: float = height.call(distance, x + 1.0) - height.call(distance, x - 1.0)
				var along: float = height.call(distance + 2.0, x) - height.call(distance - 2.0, x)
				tool.set_normal(frame.basis * Vector3(-across / 2.0, 1.0, along / 4.0).normalized())
				tool.set_uv(Vector2(x, distance - start))
				tool.add_vertex(frame * Vector3(x, y, 0))
		for r in rows:
			for c in xs.size() - 1:
				var here := r * xs.size() + c
				var ahead := here + xs.size()
				for index: int in [here, ahead, ahead + 1, here, ahead + 1, here + 1]:
					tool.add_index(index)
		tool.generate_tangents()
		var node := MeshInstance3D.new()
		node.mesh = tool.commit()
		node.material_override = material
		node.visibility_range_end = Quality.view_m() + TrackWorld.CHUNK_M
		_world.add_child(node)
		start = finish


## 海面是平的，不跟著軌道的坡度。
func _add_sea(sea: Dictionary) -> void:
	var from: float = sea["from_m"] - 300.0
	var to: float = sea["to_m"] + 300.0
	var side: float = sea["side"]
	var level := _world.geometry.at((sea["from_m"] + sea["to_m"]) / 2.0).origin.y + SEA_Y
	var material := Surfaces.shader("water")
	material.set_shader_parameter("ripples", Surfaces.texture("clouds.jpg"))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outs: Array[float] = [12.0, 40.0, 150.0, SEA_FAR_M]
	var rows := ceili((to - from) / 40.0)
	for r in rows + 1:
		var frame := _world.geometry.at(lerpf(from, to, float(r) / rows))
		for out in outs:
			var spot := frame * Vector3(CENTER_X + side * out, 0, 0)
			tool.set_normal(Vector3.UP)
			tool.add_vertex(Vector3(spot.x, level, spot.z))
	for r in rows:
		for c in outs.size() - 1:
			var here := r * outs.size() + c
			var ahead := here + outs.size()
			var order := [here, ahead, ahead + 1, here, ahead + 1, here + 1]
			if side < 0.0:
				order.reverse()
			for index: int in order:
				tool.add_index(index)
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(node)
	# 海堤和上面的護欄。
	var x := CENTER_X + side * 10.6
	_world.add_ribbon([Vector2(x - 0.25, -1.6), Vector2(x - 0.2, 0.35), Vector2(x + 0.2, 0.35), Vector2(x + 0.25, -1.6)], Surfaces.photo("concrete"), Color("c9c6be"), sea["from_m"] - 40.0, sea["to_m"] + 40.0)


## 隧道內牆由左下繞過頂端到右下。
static func _bore(extra := 0.0) -> Array[Vector2]:
	var line: Array[Vector2] = [Vector2(-BORE_HALF - extra, -0.7)]
	var pieces := 8 if Quality.is_simple() else 14
	for i in pieces + 1:
		var turn := PI - PI * i / pieces
		line.append(Vector2(cos(turn) * (BORE_HALF + extra), BORE_WALL + sin(turn) * (BORE_RISE + extra)))
	line.append(Vector2(BORE_HALF + extra, -0.7))
	return line


## 水泥的隧道口，中間挖一個拱形的洞。frame 的 +Z 朝外。
func _add_portal(batch: MeshBatch, frame: Transform3D, title: String) -> void:
	var concrete := Surfaces.photo("concrete")
	var line := _bore()
	var place := frame.translated_local(Vector3(CENTER_X, 0, 0.3))
	for side: float in [-1.0, 1.0]:
		var inner := side * BORE_HALF
		var corners := [Vector3(minf(inner, side * PORTAL_HALF), -1.0, 0), Vector3(maxf(inner, side * PORTAL_HALF), -1.0, 0)]
		batch.panel(place, [corners[0], corners[1], corners[1] + Vector3(0, PORTAL_TOP + 1.0, 0), corners[0] + Vector3(0, PORTAL_TOP + 1.0, 0)], concrete, MOUTH)
	for i in range(1, line.size() - 2):
		var a := Vector3(line[i].x, line[i].y, 0)
		var b := Vector3(line[i + 1].x, line[i + 1].y, 0)
		batch.panel(place, [a, b, Vector3(b.x, PORTAL_TOP, 0), Vector3(a.x, PORTAL_TOP, 0)], concrete, MOUTH)
	# 洞口凸出來的一圈，和牆頂的壓頂。
	var ring := _bore(0.35)
	for i in line.size() - 1:
		var ends := [line[i], line[i + 1], ring[i + 1], ring[i]].map(func(spot: Vector2) -> Vector3: return Vector3(spot.x, spot.y, 0.35))
		batch.panel(place, ends, concrete, MOUTH.lightened(0.2))
		var back := Vector3(0, 0, -1.0)
		batch.panel(place, [ends[1], ends[0], ends[0] + back, ends[1] + back], concrete, MOUTH.darkened(0.35))
		batch.panel(place, [ends[3], ends[2], ends[2] + back * 0.35, ends[3] + back * 0.35], concrete, MOUTH.lightened(0.1))
	batch.box(place.translated_local(Vector3(0, PORTAL_TOP, 0)), Vector3(PORTAL_HALF * 2.0, 0.5, 1.4), concrete, MOUTH.lightened(0.1))
	batch.box(place.translated_local(Vector3(0, 9.4, 0.05)), Vector3(4.6, 0.95, 0.1), Surfaces.coat("paint"), Color("3b4146"))
	_world.add_label(place, Vector3(0, 9.4, 0.12), title, Color("f0ece0"), 0.62)


func _add_lamps(from: float, to: float) -> void:
	var places: Array[Transform3D] = []
	var distance := from + LAMP_PITCH_M / 2.0
	while distance < to:
		for side: float in [-1.0, 1.0]:
			places.append(_world.geometry.at(distance).translated_local(Vector3(CENTER_X + side * (BORE_HALF - 0.16), 3.7, 0)))
		distance += LAMP_PITCH_M
	var lamp := MeshBatch.new()
	lamp.box(Transform3D.IDENTITY, Vector3(0.22, 0.16, 1.3), Surfaces.glow(), TrackWorld.LAMP_LIGHT)
	_world.add_copies(places, lamp.to_mesh(), Quality.view_m())
