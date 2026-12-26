class_name FrontTrain
extends RefCounted
## 照時間表行駛的前車。每一段都從停止起步，再慢慢停下。

var length_m: float
## 車頭位置。沒有前車時，is_present 是 false。
var position_m := 0.0
var is_present := false

var _moves: Array


func _init(config: Dictionary) -> void:
	if config.is_empty():
		return
	is_present = true
	length_m = config["length_m"]
	position_m = config["start_m"]
	_moves = config["moves"]


func update(elapsed_s: float) -> void:
	for move: Dictionary in _moves:
		if elapsed_s < move["from_s"]:
			return
		var progress := smoothstep(move["from_s"], move["to_s"], elapsed_s)
		position_m = lerpf(move["from_m"], move["to_m"], progress)


func tail_m() -> float:
	return position_m - length_m
