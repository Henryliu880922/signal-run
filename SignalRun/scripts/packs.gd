class_name Packs
extends RefCounted
## 路線包和車種包。每一包是一個資料夾，放進 packs/ 就會出現在選單上，不用改程式。
## 路線包有 route.json、traffic.json 和 voices/ 的站名廣播，車種包有 train.json。

const FOLDER := "res://packs/"
## 種類對應的資料夾和主要檔案。
const ROUTES := "routes/%s/route.json"
const TRAINS := "trains/%s/train.json"
## 內建的包排在最前面。最佳紀錄的名稱也是照這兩包訂的，不能改名。
const DEFAULT_ROUTE := "demo"
const DEFAULT_TRAIN := "commuter"


## 裝了哪些包，回傳 {資料夾名稱: 內容}。
static func all(kind: String) -> Dictionary:
	var first := DEFAULT_ROUTE if kind == ROUTES else DEFAULT_TRAIN
	var found := { first: read(kind, first) }
	for key in DirAccess.get_directories_at(FOLDER + kind.get_slice("/", 0)):
		if not found.has(key) and FileAccess.file_exists(FOLDER + kind % key):
			found[key] = read(kind, key)
	return found


static func read(kind: String, key: String) -> Dictionary:
	return read_json(FOLDER + kind % key)


## 路線包裡的其他檔案。
static func route_file(route: String, file: String) -> String:
	return FOLDER + "routes/%s/%s" % [route, file]


static func read_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		return parsed
	push_error("無法讀取設定檔：%s" % path)
	return {}
