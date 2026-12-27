class_name TrainLook
extends RefCounted
## 每一種列車的外觀：車頭的弧度、車燈、車門和車窗的位置，還有車廂裡的座椅。
## 車身的顏色畫在 train_side 和 train_front 開頭的貼圖上，窗和門的位置要和 tools/make_trains.py 一致。
## 車種包的 train.json 用 look 指定，沒寫就是通勤電車。

const COMMUTER := "commuter"

## 貼圖的檔名。
var side_picture := "train_side"
var front_picture := "train_front"
var cars := 4
## 每節車廂的車門，離車廂中心的距離。
var door_spots: Array[float] = [-6.0, 0.0, 6.0]
## 側面的車窗，沿車身方向的範圍（左側，右側對稱）。
var windows: Array[Vector2] = [Vector2(-9.2, -7.0), Vector2(-5.0, -3.05), Vector2(-2.95, -1.0), Vector2(1.0, 2.95), Vector2(3.05, 5.0), Vector2(7.0, 9.2)]
## 裝集電弓的車廂。
var pantograph_cars: Array[int] = [1, 2]

## 車頭從離車廂中心多遠的地方開始往前收圓。
var nose_from := 9.2
## 越大，車頭的轉角越方。
var nose_corner := 3.0
## 車頭最前面的位置，由下往上：[高度, 離車廂中心多遠]。擋風玻璃略往後仰。
var nose_line: Array[Vector2] = [
	Vector2(0.4, 9.8), Vector2(0.92, 9.95), Vector2(1.5, 10.0), Vector2(1.85, 9.97), Vector2(3.1, 9.74),
	Vector2(3.45, 9.62), Vector2(3.62, 9.46), Vector2(3.76, 9.22),
]
## 擋風玻璃，以及外面那一圈黑框的範圍（大小是 0 就沒有框）。
var panes: Array[Rect2] = [Rect2(-1.16, 1.97, 0.79, 1.08), Rect2(-0.29, 1.97, 0.58, 1.08), Rect2(0.37, 1.97, 0.79, 1.08)]
var mask := Rect2(-1.24, 1.86, 2.48, 1.64)
## 一側的車燈：燈座中心和大小，然後是每一顆燈 [離中間多遠, 高度, 半徑, 是不是頭燈]。
var lamp_base := Rect2(0.62, 1.635, 0.62, 0.17)
var lamps: Array[Array] = [[0.99, 1.72, 0.058, true], [1.13, 1.72, 0.058, true], [0.76, 1.72, 0.05, false]]
## 車頭中間有沒有逃生門、扶手和露在外面的連結器。
var has_end_door := true
var roof := Color("a3a9ac")

## 座椅面向行駛方向，一排一排的。false 是靠牆的長椅。
var has_seat_rows := false
var seat_tint := Color.WHITE


static func of(train: Dictionary) -> TrainLook:
	var look := TrainLook.new()
	match train.get("look", COMMUTER):
		"express":
			look._make_express()
		"local":
			look._make_local()
	look.cars = int(train["cars"])
	return look


## 流線型：車頭從很後面就開始往前傾，一整片擋風玻璃，兩個車門。
func _make_express() -> void:
	side_picture = "train_side_express"
	front_picture = "train_front_express"
	door_spots = [-5.5, 5.5]
	windows = [Vector2(-9.3, -7.2), Vector2(-4.4, -2.7), Vector2(-2.55, -0.85), Vector2(-0.7, 0.7), Vector2(0.85, 2.55), Vector2(2.7, 4.4), Vector2(7.2, 9.3)]
	nose_from = 7.0
	nose_corner = 2.5
	nose_line = [
		Vector2(0.4, 9.86), Vector2(0.92, 10.0), Vector2(1.25, 9.98), Vector2(1.6, 9.78), Vector2(1.95, 9.4), Vector2(2.4, 8.78),
		Vector2(2.8, 8.2), Vector2(3.1, 7.8), Vector2(3.4, 7.42), Vector2(3.62, 7.16), Vector2(3.76, 7.02),
	]
	panes = [Rect2(-1.0, 2.12, 2.0, 0.86)]
	mask = Rect2()
	lamp_base = Rect2(0.6, 1.47, 0.52, 0.14)
	lamps = [[0.78, 1.54, 0.055, true], [0.92, 1.54, 0.055, true], [1.04, 1.54, 0.042, false]]
	has_end_door = false
	roof = Color("8e979e")
	has_seat_rows = true
	seat_tint = Color("c98a72")


## 方方的車頭，兩個車門，車窗比較小、比較多。
func _make_local() -> void:
	side_picture = "train_side_local"
	front_picture = "train_front_local"
	door_spots = [-6.0, 6.0]
	windows = [Vector2(-9.1, -7.05), Vector2(-4.9, -3.5), Vector2(-3.3, -1.9), Vector2(-1.7, -0.1), Vector2(0.1, 1.7), Vector2(1.9, 3.3), Vector2(3.5, 4.9), Vector2(7.05, 9.1)]
	pantograph_cars = [1]
	nose_from = 9.55
	nose_corner = 5.0
	nose_line = [
		Vector2(0.4, 9.86), Vector2(0.92, 9.96), Vector2(1.5, 10.0), Vector2(1.85, 9.99), Vector2(3.1, 9.94),
		Vector2(3.45, 9.86), Vector2(3.62, 9.74), Vector2(3.76, 9.57),
	]
	panes = [Rect2(-1.16, 2.08, 0.74, 0.86), Rect2(-0.27, 2.08, 0.54, 0.86), Rect2(0.42, 2.08, 0.74, 0.86)]
	mask = Rect2()
	lamp_base = Rect2(0.7, 1.33, 0.42, 0.24)
	lamps = [[0.82, 1.45, 0.085, true], [1.01, 1.45, 0.055, false]]
	roof = Color("7f8583")
	seat_tint = Color("8fa3c4")


## 整列車的車門數，只算一側。
func door_count() -> int:
	return cars * door_spots.size()


## 第 index 個車門離車頭的距離。
func door_offset(index: int) -> float:
	var per_car := door_spots.size()
	return (floori(float(index) / per_car) + 0.5) * FrontTrainModel.CAR_LENGTH_M + door_spots[index % per_car]


## 這一端是車頭時，會被車頭蓋住的窗就不裝。
func windows_between(from: float, to: float) -> Array[Vector2]:
	return windows.filter(func(window: Vector2) -> bool: return window.x >= from - 0.01 and window.y <= to + 0.01)
