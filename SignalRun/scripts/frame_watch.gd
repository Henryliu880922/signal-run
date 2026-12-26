class_name FrameWatch
extends RefCounted
## 量遊戲實際的每秒畫面數，判斷這支裝置適合調低還是調高畫質。

enum Advice { KEEP, LOWER, RAISE }

## 剛進遊戲時還在準備畫面，先不算。
const WARM_UP_S := 4.0
const WINDOW_S := 3.0
## 低於目標的這個比例算太慢，連續幾段都太慢才調低，避免一時卡頓就改變。
const SLOW_RATIO := 0.85
const SLOW_WINDOWS := 2
## 一直保持在目標附近這麼多段（約 45 秒），才建議調高。
const STEADY_RATIO := 0.97
const STEADY_WINDOWS := 15
## 切到別的 App 再回來時，會有一格特別久，不列入計算。
const LONGEST_FRAME_S := 0.5

var fps := 0.0

var _target_fps: float
var _warm_up_left := WARM_UP_S
var _elapsed_s := 0.0
var _frames := 0
var _slow_windows := 0
var _steady_windows := 0


## refresh_rate 是螢幕更新率，fps_limit 是玩家設的上限；不知道或沒有設時是 0 以下。
func _init(refresh_rate: float, fps_limit := 0) -> void:
	_target_fps = 60.0
	for limit: float in [refresh_rate, float(fps_limit)]:
		if limit > 0.0:
			_target_fps = minf(_target_fps, limit)


func update(delta: float) -> Advice:
	if delta > LONGEST_FRAME_S:
		return Advice.KEEP
	if _warm_up_left > 0.0:
		_warm_up_left -= delta
		return Advice.KEEP
	_elapsed_s += delta
	_frames += 1
	if _elapsed_s < WINDOW_S:
		return Advice.KEEP
	fps = _frames / _elapsed_s
	_elapsed_s = 0.0
	_frames = 0
	_slow_windows = _slow_windows + 1 if fps < _target_fps * SLOW_RATIO else 0
	_steady_windows = _steady_windows + 1 if fps >= _target_fps * STEADY_RATIO else 0
	if _slow_windows >= SLOW_WINDOWS:
		_restart()
		return Advice.LOWER
	if _steady_windows >= STEADY_WINDOWS:
		_restart()
		return Advice.RAISE
	return Advice.KEEP


## 改變畫質後重新開始量。
func _restart() -> void:
	_warm_up_left = WARM_UP_S
	_slow_windows = 0
	_steady_windows = 0
