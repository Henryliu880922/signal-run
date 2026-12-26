class_name Records
extends RefCounted
## 把最佳分數和每一趟的成績存在裝置上。

const PATH := "user://records.cfg"
const SECTION := "best"
const HISTORY := "history"
## 最多留下幾趟，超過時從最舊的刪掉。
const KEPT_RUNS := 500
## 一趟成績的欄位和型別。date 是「2026-12-26 16:05:09」，parts 是四個項目的分數。
const RUN_FIELDS := {
	"date": TYPE_STRING, "from": TYPE_STRING, "to": TYPE_STRING,
	"points": TYPE_INT, "parts": TYPE_ARRAY,
	"is_failed": TYPE_BOOL, "is_auto": TYPE_BOOL, "is_record": TYPE_BOOL,
	"weather": TYPE_STRING, "time": TYPE_STRING, "traffic": TYPE_STRING,
	"distance_m": TYPE_FLOAT, "seconds": TYPE_FLOAT,
}


## 沒有紀錄時回傳 -1。
static func best(route_key: String) -> int:
	return _open().get_value(SECTION, route_key, -1)


static func all() -> Dictionary:
	var file := _open()
	var found := {}
	if file.has_section(SECTION):
		for key in file.get_section_keys(SECTION):
			found[key] = file.get_value(SECTION, key)
	return found


## 比舊紀錄高才會存，並回傳是不是新紀錄。
static func submit(route_key: String, points: int) -> bool:
	if points <= best(route_key):
		return false
	var file := _open()
	file.set_value(SECTION, route_key, points)
	file.save(PATH)
	return true


## 每一趟的成績，最新的在最前面。
static func runs() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	found.assign(_open().get_value(HISTORY, "runs", []))
	return found


static func add_run(run: Dictionary) -> void:
	merge_runs([run])


## 加進紀錄並依時間排好。已經有的和看不懂的會略過。
static func merge_runs(added: Array) -> void:
	var by_date := {}
	for run in runs():
		by_date[run["date"]] = run
	for item: Variant in added:
		var run := _checked(item)
		if not run.is_empty() and not by_date.has(run["date"]):
			by_date[run["date"]] = run
	var dates := by_date.keys()
	dates.sort()
	dates.reverse()
	var file := _open()
	file.set_value(HISTORY, "runs", dates.slice(0, KEPT_RUNS).map(func(date: String) -> Dictionary: return by_date[date]))
	file.save(PATH)


static func _open() -> ConfigFile:
	var file := ConfigFile.new()
	file.load(PATH)
	return file


## 備份檔裡的數字都是小數，換回原本的型別。欄位不齊或不合理時回傳空的。
static func _checked(item: Variant) -> Dictionary:
	if not item is Dictionary:
		return {}
	var run := {}
	for key: String in RUN_FIELDS:
		var value: Variant = item.get(key)
		if RUN_FIELDS[key] in [TYPE_INT, TYPE_FLOAT] and (value is float or value is int):
			value = type_convert(value, RUN_FIELDS[key])
		if typeof(value) != RUN_FIELDS[key]:
			return {}
		run[key] = value
	if run["points"] < 0 or run["points"] > Score.MAX_POINTS or run["parts"].size() != Score.FULL.size():
		return {}
	if not run["parts"].all(func(part: Variant) -> bool: return part is int or part is float):
		return {}
	run["parts"] = run["parts"].map(func(part: Variant) -> int: return int(part))
	return run
