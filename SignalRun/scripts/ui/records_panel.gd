class_name RecordsPanel
extends ColorRect
## 遊戲紀錄：上面是累計，下面是每一趟的成績，最新的在最前面。

const SHOWN_RUNS := 100
const INK := Color("e6edf5")
const SOFT := Color("9eb8d6")
const GOLD := Color("f2c230")
const RED := Color("ff6b5e")
const FONT_SIZE := 24
const SMALL := 20

@onready var _summary: Label = %RecordsSummary
@onready var _list: GridContainer = %RecordsList
@onready var _scroll: ScrollContainer = %RecordsScroll
@onready var _empty: Label = %RecordsEmpty


func _ready() -> void:
	%CloseRecords.pressed.connect(hide)


func open() -> void:
	var runs := Records.runs()
	_summary.text = describe_total(runs)
	_empty.visible = runs.is_empty()
	_scroll.visible = not runs.is_empty()
	_scroll.scroll_vertical = 0
	for old in _list.get_children():
		_list.remove_child(old)
		old.queue_free()
	for run in runs.slice(0, SHOWN_RUNS):
		_add_run(run)
	show()


static func describe_total(runs: Array[Dictionary]) -> String:
	var distance := 0.0
	var seconds := 0.0
	for run in runs:
		distance += run["distance_m"]
		seconds += run["seconds"]
	var minutes := floori(seconds / 60.0)
	var duration := "%d 分鐘" % minutes if minutes < 60 else "%d 小時 %d 分鐘" % [floori(minutes / 60.0), minutes % 60]
	return "開過 %d 趟　共 %.1f 公里　駕駛 %s" % [runs.size(), distance / 1000.0, duration]


func _add_run(run: Dictionary) -> void:
	# 2026-12-26 16:05:09 顯示成 12/26 16:05。
	_add(run["date"].substr(5, 11).replace("-", "/"), SOFT, SMALL)
	_add("%s → %s" % [run["from"], run["to"]], INK)
	if run["is_failed"]:
		_add("失敗", RED)
	else:
		_add("%d 分" % run["points"], GOLD if run["is_record"] else INK)
	var note := "自動駕駛" if run["is_auto"] else "新紀錄" if run["is_record"] else ""
	_add(note, GOLD if run["is_record"] else SOFT, SMALL)
	var parts := PackedStringArray()
	for item: Score.Item in Score.FULL:
		parts.append("%s %d" % [Score.NAMES[item].left(2), run["parts"][item]])
	_add("ATS 緊急煞車太多次" if run["is_failed"] else "　".join(parts), SOFT, SMALL)
	_add("%s・%s・%s" % [run["weather"], run["time"], run["traffic"]], SOFT, SMALL)


func _add(text: String, color: Color, font_size := FONT_SIZE) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	_list.add_child(label)
