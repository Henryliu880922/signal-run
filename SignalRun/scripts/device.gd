class_name Device
extends RefCounted
## 看這支裝置的繪圖晶片和記憶體，推薦適合的畫質。只是起點，選「自動」時之後還會依實際順暢度調整。

const GB := 1024.0 * 1024.0 * 1024.0
## 系統回報的記憶體會比標示的少一點，4 GB 的手機大約回報 3.6。
const LOW_MEMORY_GB := 3.3
const FINE_MEMORY_GB := 5.2
## 各家晶片的編號，到多少才適合標準和精緻。ADRENO_FINE 依序是 6、7、8 開頭的。
const ADRENO_STANDARD := 630
const ADRENO_FINE := [650, 730, 825]
const MALI_STANDARD: Array[int] = [68, 71, 72, 76, 77, 610, 615, 620, 625]
const MALI_FINE: Array[int] = [78, 710, 715, 720, 725, 925]

static var _level := ""


static func recommended() -> String:
	if _level.is_empty():
		_level = level_for(gpu_name(), memory_gb())
	return _level


static func gpu_name() -> String:
	return RenderingServer.get_video_adapter_name()


static func memory_gb() -> float:
	return maxf(0.0, OS.get_memory_info()["physical"] / GB)


## memory 是 0 代表不知道。
static func level_for(gpu: String, memory: float) -> String:
	if memory > 0.0 and memory < LOW_MEMORY_GB:
		return "smooth"
	var level := _level_of_gpu(gpu.to_lower())
	return "standard" if level == "fine" and memory > 0.0 and memory < FINE_MEMORY_GB else level


static func describe() -> String:
	var parts := PackedStringArray([gpu_name() if not gpu_name().is_empty() else "不明晶片"])
	if memory_gb() > 0.0:
		parts.append("記憶體 %.1f GB" % memory_gb())
	var refresh := DisplayServer.screen_get_refresh_rate()
	if is_finite(refresh) and refresh > 0.0:
		parts.append("螢幕 %d Hz" % roundi(refresh))
	return "這支裝置：%s" % "・".join(parts)


## 不認得的晶片一律從標準開始。
static func _level_of_gpu(gpu: String) -> String:
	var number := _number_in(gpu)
	if gpu.contains("adreno"):
		# 同一代裡面，編號後兩位大的才是高階。
		for i in ADRENO_FINE.size():
			var family := 600 + i * 100
			if number >= ADRENO_FINE[i] and number < family + 100:
				return "fine"
		return "standard" if number >= ADRENO_STANDARD else "smooth"
	if gpu.contains("mali") or gpu.contains("immortalis"):
		if gpu.contains("immortalis") or MALI_FINE.has(number):
			return "fine"
		return "standard" if MALI_STANDARD.has(number) else "smooth"
	if gpu.contains("xclipse"):
		return "fine" if number >= 900 else "standard"
	if gpu.contains("powervr"):
		return "standard" if gpu.contains("bxm") or gpu.contains("dxt") else "smooth"
	return "standard"


## 名稱裡第一個兩位數以上的數字，例如 Adreno (TM) 740 是 740。
static func _number_in(text: String) -> int:
	var finder := RegEx.create_from_string("\\d{2,}")
	var found := finder.search(text)
	return found.get_string().to_int() if found != null else 0
