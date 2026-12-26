class_name RunConditions
extends RefCounted
## 玩家在開始畫面選的天氣、時間和路況。重新開始時會沿用，選「隨機」的會重抽，隨機天氣在行駛途中還會改變。

## brake 是煞車力倍率，fog 是霧的濃度，gray 是天空變灰的程度，sun 是陽光倍率。
const WEATHERS := {
	"clear": {"name": "晴天", "brake": 1.0, "fog": 0.0013, "gray": 0.0, "sun": 1.0},
	"cloudy": {"name": "陰天", "brake": 1.0, "fog": 0.0024, "gray": 0.75, "sun": 0.3},
	"rain": {"name": "雨天", "brake": 0.9, "fog": 0.007, "gray": 0.9, "sun": 0.15},
	"fog": {"name": "起霧", "brake": 1.0, "fog": 0.018, "gray": 0.85, "sun": 0.2},
}
const TIMES := {
	"morning": {
		"name": "早晨", "start_h": 7.0, "lights": false,
		"sky": Color("6f9fd0"), "horizon": Color("f6dcc0"), "sun_color": Color("ffdfb8"),
		"sun": 1.1, "sun_angle": Vector3(-20, -60, 0), "ambient": Color("cfd6e6"), "ambient_energy": 0.4,
	},
	"day": {
		"name": "白天", "start_h": 9.0, "lights": false,
		"sky": Color("5c94d1"), "horizon": Color("c7dbeb"), "sun_color": Color("ffffff"),
		"sun": 1.3, "sun_angle": Vector3(-38, -45, 0), "ambient": Color("ccdef2"), "ambient_energy": 0.42,
	},
	"noon": {
		"name": "中午", "start_h": 12.0, "lights": false,
		"sky": Color("4f8fd6"), "horizon": Color("cfe2f0"), "sun_color": Color("fffdf5"),
		"sun": 1.35, "sun_angle": Vector3(-72, -20, 0), "ambient": Color("d4e2f2"), "ambient_energy": 0.44,
	},
	"dusk": {
		"name": "黃昏", "start_h": 17.5, "lights": true,
		"sky": Color("454a80"), "horizon": Color("f0935a"), "sun_color": Color("ffae78"),
		"sun": 0.9, "sun_angle": Vector3(-9, 60, 0), "ambient": Color("a895b0"), "ambient_energy": 0.38,
	},
	"night": {
		"name": "夜晚", "start_h": 19.0, "lights": true,
		"sky": Color("04060f"), "horizon": Color("111a2e"), "sun_color": Color("9fb4e0"),
		"sun": 0.06, "sun_angle": Vector3(-45, -35, 0), "ambient": Color("6f86b8"), "ambient_energy": 0.32,
	},
}

## 出發方式。冷車是停了一夜的車，要自己打開電源、升集電弓、打氣。
const STARTS := {
	"ready": {"name": "直接開車"},
	"cold": {"name": "冷車啟動"},
}

const FAULTS := {
	"on": {"name": "隨機"},
	"off": {"name": "關"},
}

## 選單上的「隨機」，每一局開始時才抽。
const RANDOM := "random"
const RANDOM_OPTION := { RANDOM: {"name": "隨機"} }

## 玩家在選單上選的項目，可能是「隨機」。
static var weather_choice := RANDOM
static var time_choice := "day"
static var start_choice := "ready"
static var fault_choice := "on"
## 這一局實際的天氣和時間。
static var weather := "clear"
static var time := "day"
## 選的路線包和車種包。
static var route := Packs.DEFAULT_ROUTE
static var train := Packs.DEFAULT_TRAIN
## 對應路線包 traffic.json 裡的項目。
static var traffic := "clear"
## 起站和訖站在 route.json 裡的編號。
static var from_station := 0
static var to_station := 2
## 這一局是不是從機廠開出來。
static var is_from_yard := false
## 這一局開始時，列車是不是還沒啟動。
static var is_cold := false
## 換端往回開時，時鐘接著走，不從頭開始。
static var clock_shift_s := 0.0


## 換路線時，起訖站改成全程，路況沒有的話用第一種。
static func choose_route(key: String) -> void:
	route = key
	from_station = 0
	to_station = (GameData.load_route()["stations"] as Array).size() - 1
	var kinds := GameData.load_traffic().keys()
	if not kinds.has(traffic):
		traffic = kinds[0]


## 每一局開始前呼叫：選「隨機」的項目重新抽一次。
static func prepare() -> void:
	weather = WEATHERS.keys().pick_random() if weather_choice == RANDOM else weather_choice
	time = TIMES.keys().pick_random() if time_choice == RANDOM else time_choice
	is_cold = start_choice == "cold"
	is_from_yard = is_cold
	clock_shift_s = 0.0


## 冷車停在哪一站後面的機廠。起站在路線中間時，要從後方的端點空車開過去。
static func yard_station() -> String:
	var stations: Array = GameData.load_route()["stations"]
	return stations[0 if from_station < to_station else -1]["name"]


## 在機廠換端：從剛才的終點站開回原本的起站。now_s 是這一局時刻表的秒數，天氣和時間都接著用。收過車的話，is_shut_down 是 true。
static func turn_back(now_s: float, is_shut_down := false) -> void:
	is_cold = is_shut_down
	var stations: Array = GameData.load_route()["stations"]
	var end := stations.size() - 1 if from_station < to_station else 0
	to_station = from_station
	from_station = end
	is_from_yard = true
	var plan := GameData.load_run_route()
	var start_s: float = plan["stations"][plan["first"]]["depart_s"] - Yard.LEAD_S
	clock_shift_s += snappedf(now_s + Yard.CHANGE_ENDS_S - start_s, 10.0)


## 遊戲裡的時鐘，例如 12:01:50。seconds 是時刻表的秒數。
static func clock(seconds: float) -> String:
	var total := int(TIMES[time]["start_h"] * 3600.0 + clock_shift_s) + floori(seconds)
	return "%02d:%02d:%02d" % [floori(total / 3600.0) % 24, floori(total / 60.0) % 60, total % 60]


## 依開車時間決定現在是尖峰還是離峰。
static func period() -> Dictionary:
	return ServicePeriod.at(TIMES[time]["start_h"] + clock_shift_s / 3600.0)


static func brake_factor() -> float:
	return WEATHERS[weather]["brake"]


static func lights_on() -> bool:
	return TIMES[time]["lights"]


static func describe() -> String:
	return "%s・%s・%s" % [WEATHERS[weather]["name"], TIMES[time]["name"], period()["name"]]
