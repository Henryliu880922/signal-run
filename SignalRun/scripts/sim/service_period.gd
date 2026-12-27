class_name ServicePeriod
extends RefCounted
## 尖峰和離峰。依遊戲裡的時鐘決定，尖峰時乘客、車流和對向列車都比較多。

## 時段，單位是小時：早上 7 到 9 點、傍晚 17 到 19 點。
const PEAK_HOURS: Array[Vector2] = [Vector2(7, 9), Vector2(17, 19)]

## waiting 是每站等車人數，leaving 是下車人數，first_load 是起站時車上的人數，
## opposite 是對向月台的人數。oncoming_s 和 road_s 是下一列對向列車、下一輛車的間隔秒數。
## 人數要讓乘客在表定停車時間內上下完。
const PEAK := {
	"name": "尖峰", "waiting": Vector2i(34, 48), "leaving": Vector2i(22, 34), "first_load": 120,
	"opposite": 20, "oncoming_s": Vector2(12, 35), "road_s": Vector2(2, 6),
}
const OFF_PEAK := {
	"name": "離峰", "waiting": Vector2i(10, 22), "leaving": Vector2i(6, 16), "first_load": 46,
	"opposite": 7, "oncoming_s": Vector2(30, 75), "road_s": Vector2(4, 13),
}

const USUAL_CARS := 4


static func at(hour: float) -> Dictionary:
	for span in PEAK_HOURS:
		if hour >= span.x and hour < span.y:
			return PEAK
	return OFF_PEAK


## 上面的人數是 4 節車廂的。短的列車，等車和上下車的人也比較少。
static func for_cars(period: Dictionary, cars: int) -> Dictionary:
	if cars == USUAL_CARS:
		return period
	var part := float(cars) / USUAL_CARS
	var scaled := period.duplicate()
	scaled["first_load"] = roundi(period["first_load"] * part)
	for key: String in ["waiting", "leaving"]:
		scaled[key] = Vector2i((Vector2(period[key]) * part).ceil())
	return scaled
