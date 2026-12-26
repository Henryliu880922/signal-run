class_name BackupPicker
extends Node
## 讓玩家用系統的檔案畫面選備份要存在哪裡，或選一個備份來還原。

signal saved(is_ok: bool)
signal restored(is_ok: bool)

var _fallback: FileDialog


func save_backup() -> void:
	var day := Time.get_date_string_from_system().replace("-", "")
	_pick(DisplayServer.FILE_DIALOG_MODE_SAVE_FILE, "SignalRun-backup-%s.json" % day, ["*.json;JSON;application/json"], _write)


func restore_backup() -> void:
	# 有些檔案程式會認錯備份的類型，所以列出全部檔案，內容不對時再提醒。
	_pick(DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, "", [], _read)


func _pick(mode: DisplayServer.FileDialogMode, file_name: String, filters: PackedStringArray, use: Callable) -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		_pick_in_game(mode, file_name, filters, use)
		return
	# 系統可能在別的執行緒回報，延後到遊戲這邊再處理。
	var on_picked := func(is_picked: bool, paths: PackedStringArray, _filter: int) -> void:
		if is_picked and not paths.is_empty():
			use.call_deferred(paths[0])
	DisplayServer.file_dialog_show("", "", file_name, false, mode, filters, on_picked)


func _pick_in_game(mode: DisplayServer.FileDialogMode, file_name: String, filters: PackedStringArray, use: Callable) -> void:
	if _fallback:
		_fallback.queue_free()
	_fallback = FileDialog.new()
	_fallback.access = FileDialog.ACCESS_FILESYSTEM
	_fallback.file_mode = FileDialog.FILE_MODE_SAVE_FILE if mode == DisplayServer.FILE_DIALOG_MODE_SAVE_FILE else FileDialog.FILE_MODE_OPEN_FILE
	_fallback.filters = filters
	_fallback.current_file = file_name
	_fallback.file_selected.connect(use)
	add_child(_fallback)
	_fallback.popup_centered(Vector2i(900, 560))


func _write(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	saved.emit(file != null and file.store_string(GameSettings.to_backup()))


func _read(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	# 備份只有幾百個字，太大的檔案一定不是。
	var is_small := file != null and file.get_length() < 100_000
	restored.emit(is_small and GameSettings.restore(file.get_buffer(file.get_length()).get_string_from_utf8()))
