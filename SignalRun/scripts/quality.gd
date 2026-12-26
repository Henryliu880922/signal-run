class_name Quality
extends RefCounted
## 畫質的三個等級，也可以選「自動」，依這支裝置跑得順不順來決定。解析度只影響 3D 畫面，文字和按鈕一樣清楚。

## lines 是 3D 畫面最多畫幾條線高，螢幕比較細時會先縮小再放大。sharp_lines 是開了畫質增強時的線高。simple 是用省力的打光和材質，view_m 是看得到多遠，rain 是雨滴數量，
## bumps 是表面凹凸，weeds_m 是看得到多遠的雜草。
const LEVELS := {
	"smooth": {
		"name": "流暢", "note": "3D 畫面較粗、看得較近，手機比較不會卡和發熱",
		"lines": 540, "sharp_lines": 720, "simple": true, "view_m": 450.0, "rain": 350, "bumps": false, "weeds_m": 0.0, "msaa": Viewport.MSAA_DISABLED, "shadows": false,
	},
	"standard": {
		"name": "標準", "note": "畫面和順暢度平衡",
		"lines": 900, "sharp_lines": 1080, "simple": false, "view_m": 700.0, "rain": 700, "bumps": true, "weeds_m": 90.0, "msaa": Viewport.MSAA_DISABLED, "shadows": false,
	},
	"fine": {
		"name": "精緻", "note": "有影子、邊緣平滑、看得更遠，比較耗電",
		"lines": 1440, "sharp_lines": 1440, "simple": false, "view_m": 1000.0, "rain": 1000, "bumps": true, "weeds_m": 160.0, "msaa": Viewport.MSAA_4X, "shadows": true,
	},
}
const DEFAULT := "standard"
const BEST := "fine"
const AUTO := "auto"
const AUTO_OPTION := { AUTO: {"name": "自動", "note": "依這支手機的順暢度調整，現在是「%s」"} }
const SHADOW_M := 160.0
## 手機用的繪圖方式會把有影子的陽光另外疊上去，畫面會過亮，所以把陽光調弱。
const SHADOWED_SUN := 0.33

## 玩家選的項目，可能是「自動」。
static var choice := AUTO
## 選「自動」時目前用的等級，和這支裝置跑得動的最高等級。
static var auto_level := DEFAULT
static var auto_limit := BEST


static func level() -> String:
	return auto_level if choice == AUTO else choice


static func options() -> Dictionary:
	return AUTO_OPTION.merged(LEVELS)


static func describe() -> String:
	if choice == AUTO:
		return AUTO_OPTION[AUTO]["note"] % LEVELS[level()]["name"]
	var order := LEVELS.keys()
	if order.find(choice) > order.find(Device.recommended()):
		return "比這支裝置建議的「%s」高，可能會卡、會發熱" % LEVELS[Device.recommended()]["name"]
	return LEVELS[choice]["note"]


## 標出這支裝置建議的等級。
static func options_with_advice() -> Dictionary:
	var all := options().duplicate(true)
	all[Device.recommended()]["name"] += "（建議）"
	return all


## 重新選「自動」時，從建議的等級開始再試一次。
static func choose(key: String) -> void:
	choice = key
	if key == AUTO:
		auto_level = Device.recommended()
		auto_limit = BEST


## 太慢時降一級，並記住不要再升回來。已經是最低時回傳 false。
static func lower_auto() -> bool:
	var index := LEVELS.keys().find(auto_level)
	if choice != AUTO or index <= 0:
		return false
	auto_level = LEVELS.keys()[index - 1]
	auto_limit = auto_level
	return true


## 很順時升一級，下一局開始才會用到。已經到上限時回傳 false。
static func raise_auto() -> bool:
	if choice != AUTO or auto_level == auto_limit:
		return false
	auto_level = LEVELS.keys()[LEVELS.keys().find(auto_level) + 1]
	return true


static func view_m() -> float:
	return LEVELS[level()]["view_m"]


static func rain_drops() -> int:
	return LEVELS[level()]["rain"]


static func is_simple() -> bool:
	return LEVELS[level()]["simple"]


static func has_bumps() -> bool:
	return LEVELS[level()]["bumps"]


static func weeds_m() -> float:
	return LEVELS[level()]["weeds_m"]


static func has_shadows() -> bool:
	return LEVELS[level()]["shadows"]


static func sun_factor() -> float:
	return SHADOWED_SUN if LEVELS[level()]["shadows"] else 1.0


## 螢幕越細，3D 畫面縮得越多，手機才畫得完。
static func scale_for(window_height: int) -> float:
	return clampf(float(LEVELS[level()]["lines" if Enhance.choice == "off" else "sharp_lines"]) / maxi(window_height, 1), 0.25, 1.0)


static func apply(viewport: Viewport, sun: DirectionalLight3D) -> void:
	viewport.scaling_3d_scale = scale_for(viewport.get_window().size.y)
	var is_enhanced := Enhance.choice != "off"
	# 增強時由 Enhance 自己放大，要拿到沒有糊過的點。
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_NEAREST if is_enhanced else Viewport.SCALING_3D_MODE_BILINEAR
	viewport.msaa_3d = maxi(LEVELS[level()]["msaa"], Viewport.MSAA_2X if is_enhanced else Viewport.MSAA_DISABLED) as Viewport.MSAA
	sun.shadow_enabled = LEVELS[level()]["shadows"]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = SHADOW_M
	# 只有車外的東西會有影子，駕駛室和車廂的內裝不算。
	sun.shadow_caster_mask = 1
