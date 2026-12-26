class_name Yard
extends RefCounted
## 路線兩端車站後面的機廠：位置、限速和換端。距離都從端點車站的停車位置往外算，單位公尺。

const NAME := "機廠"
## 車頭要停在這裡，後面依序是車檔、鐵軌盡頭和車庫後牆。
const STOP_M := 430.0
const BUFFER_M := 436.0
const TRACK_END_M := 438.0
const WALL_M := 446.0
## 車庫屋頂從這裡開始。
const SHED_M := 388.0
## 離停車位置多近才算停好。
const WINDOW_M := 5.0
## 進機廠要先減速，靠近車庫再減一次。
const LIMITS := [[60.0, 300.0, 45], [300.0, TRACK_END_M, 25]]
## 從機廠往回開時，慢的路段到這裡為止，車尾才不會拖到車站。
const NEAR_M := 110.0
## 比起站發車時間早這麼多，從機廠開出來。
const LEAD_S := 150.0
## 走到另一端駕駛室要花的時間。
const CHANGE_ENDS_S := 60.0


## 兩端機廠的限速，格式和 route.json 的一樣。
static func limits(route_length_m: float) -> Array:
	var sections := []
	for limit: Array in LIMITS:
		sections.append(_section(-limit[1], -maxf(limit[0], NEAR_M), limit[2]))
		sections.append(_section(route_length_m + limit[0], route_length_m + limit[1], limit[2]))
	return sections


## 換端後車頭的位置，也就是原本的車尾。數字是負的，因為在起站後面。
static func start_m(train_length_m: float) -> float:
	return train_length_m - STOP_M


static func is_under_roof(front_m: float, route_length_m: float) -> bool:
	return maxf(front_m - route_length_m, -front_m) > SHED_M


static func _section(from_m: float, to_m: float, limit_kmh: int) -> Dictionary:
	return {"from_m": from_m, "to_m": to_m, "limit_kmh": limit_kmh, "reason": NAME, "turn": 0}
