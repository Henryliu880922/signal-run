class_name SideRoad
extends Node3D
## 沿著鐵路左邊的馬路，和平交道的道路交叉，路上有來往的車。

## 馬路中心離本線多遠。變電所在馬路和鐵路中間。
const CENTER_X := -27.0
const HALF_WIDTH_M := 3.2
const LANE_X := 1.6
## 比平交道的道路低一點點，交叉的地方才不會閃爍。
const ROAD_Y := CrossingModel.LAND_ROAD_Y - 0.015
const LINE_Y := ROAD_Y + 0.02
const DASH_PITCH_M := 8.0
## 車子只在列車前後這個範圍內出現，畫質低時近一點、少一點。
const MAX_RANGE_M := 380.0
const SMOOTH_RANGE_M := 260.0
const SPARSE := 1.0
const SMOOTH_SPARSE := 1.8

var traffic: SideTraffic

var _geometry: TrackGeometry
var _cars: CarPool


func build(world: TrackWorld, route: Route, lights_on: bool) -> void:
	_geometry = world.geometry
	var from := TrackGeometry.START_M
	var to := _geometry.end_m
	world.add_ribbon([Vector2(CENTER_X - HALF_WIDTH_M - 0.4, ROAD_Y - 0.4), Vector2(CENTER_X - HALF_WIDTH_M, ROAD_Y), Vector2(CENTER_X + HALF_WIDTH_M, ROAD_Y), Vector2(CENTER_X + HALF_WIDTH_M + 0.4, ROAD_Y - 0.4)], Surfaces.photo("asphalt"), Color.WHITE, from, to)
	var paint := Surfaces.coat("matte")
	for side: float in [-1.0, 1.0]:
		var x := CENTER_X + side * (HALF_WIDTH_M - 0.25)
		world.add_ribbon([Vector2(x - 0.06, LINE_Y), Vector2(x + 0.06, LINE_Y)], paint, CrossingModel.LINE, from, to)
	_add_dashes(world, route, from, to, paint)
	_cars = CarPool.new(lights_on)
	add_child(_cars)
	var is_smooth := Quality.level() == "smooth"
	var interval: Vector2 = RunConditions.period()["road_s"]
	var random := RandomNumberGenerator.new()
	random.randomize()
	traffic = SideTraffic.new(route.crossings, from + 20.0, to - 20.0, interval * (SMOOTH_SPARSE if is_smooth else SPARSE), SMOOTH_RANGE_M if is_smooth else MAX_RANGE_M, random)


func show_traffic(viewer_m: float, delta: float) -> void:
	traffic.update(viewer_m, delta)
	_cars.begin()
	for lane in 2:
		var way := SideTraffic.way_of(lane)
		for car: Dictionary in traffic.lanes[lane]:
			var middle: float = way * (car["s"] - RoadTraffic.LENGTHS[car["kind"]] / 2.0)
			var place := _geometry.at(middle).translated_local(Vector3(CENTER_X - way * LANE_X, ROAD_Y, 0))
			_cars.show_car(car, place.rotated_local(Vector3.UP, way * PI / 2.0))
	_cars.finish()


## 中間的虛線，路口裡面不畫。
func _add_dashes(world: TrackWorld, route: Route, from: float, to: float, paint: Material) -> void:
	var dash := MeshBatch.new()
	dash.box(Transform3D.IDENTITY, Vector3(0.14, 0.01, 3.5), paint, CrossingModel.LINE)
	var places: Array[Transform3D] = []
	var distance := from + 4.0
	while distance < to:
		var is_clear := route.crossings.all(func(place: float) -> bool: return absf(place - distance) > 7.0)
		if is_clear:
			places.append(_geometry.at(distance).translated_local(Vector3(CENTER_X, LINE_Y, 0)))
		distance += DASH_PITCH_M
	world.add_copies(places, dash.to_mesh(), minf(300.0, Quality.view_m()))
