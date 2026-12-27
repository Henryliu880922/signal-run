class_name SettingsPanel
extends ColorRect
## 設定畫面，左邊選分類，右邊是那一類的設定。主畫面和遊戲裡的暫停選單共用，改了就存起來。

## 畫質或畫質增強改了，遊戲中要馬上換掉。
signal picture_changed
signal fps_shown_changed
## 從備份還原後，主畫面的行車條件也要重新顯示。
signal restored

const FPS_OPTIONS := { "on": {"name": "開"}, "off": {"name": "關"} }
const PRIVACY_URL := "https://henryliu880922.github.io/App-policies/signalrun/"
## 日文語音的授權規定要在遊戲裡標示。
const VOICE_CREDIT := "月台人聲：HTS Voice \"Mei\"，Nagoya Institute of Technology，CC BY 3.0"
const BACKUP_HINT := "把設定和遊戲紀錄存成一個檔案，換手機或重新安裝後可以還原"
## 分類的名稱。每一類對應場景裡 Pages 下面同名的一頁。
const CATEGORIES := {
	"Picture": {"name": "畫面"},
	"Speed": {"name": "效能"},
	"Sound": {"name": "聲音"},
	"Backup": {"name": "備份"},
	"About": {"name": "關於"},
}

@onready var _categories: ChoiceRow = %Categories
@onready var _quality_row: ChoiceRow = %QualityRow
@onready var _enhance_row: ChoiceRow = %EnhanceRow
@onready var _announce_row: ChoiceRow = %AnnounceRow
@onready var _fps_row: ChoiceRow = %FpsRow
@onready var _fps_limit_row: ChoiceRow = %FpsLimitRow
@onready var _note: Label = %BackupNote
@onready var _backup_picker: BackupPicker = %BackupPicker


func _ready() -> void:
	%VersionLabel.text = "出發進行 Signal Run　測試版 %s" % ProjectSettings.get_setting("application/config/version")
	%CreditLabel.text = VOICE_CREDIT
	_categories.chosen.connect(_show_page)
	%PrivacyButton.pressed.connect(_open_privacy)
	%CloseSettings.pressed.connect(hide)
	%BackupButton.pressed.connect(_backup_picker.save_backup)
	%RestoreButton.pressed.connect(_backup_picker.restore_backup)
	_backup_picker.saved.connect(_on_backup_saved)
	_backup_picker.restored.connect(_on_backup_restored)
	_quality_row.setup(Quality.options_with_advice(), Quality.choice)
	_quality_row.chosen.connect(_choose_quality)
	_enhance_row.setup(Enhance.LEVELS, Enhance.choice)
	_enhance_row.chosen.connect(_choose_enhance)
	_announce_row.setup(StationSound.STYLES, StationSound.style)
	_announce_row.chosen.connect(_choose_announce)
	_fps_row.setup(FPS_OPTIONS, _fps_key())
	_fps_row.chosen.connect(_choose_fps)
	_fps_limit_row.setup(GameSettings.FPS_LIMITS, GameSettings.fps_limit)
	_fps_limit_row.chosen.connect(_choose_fps_limit)


## 開車途中不能還原備份，因為備份也會換掉這一趟的路線和天氣。
func open(is_driving := false) -> void:
	_show_notes()
	%DeviceLabel.text = Device.describe()
	%DrivingNote.visible = is_driving
	%PrivacyNote.text = ""
	_note.text = BACKUP_HINT
	var shown := CATEGORIES.duplicate()
	if is_driving:
		shown.erase("Backup")
	_categories.setup(shown, "Picture")
	_show_page("Picture")
	show()


func _show_page(key: String) -> void:
	for page: Control in %Pages.get_children():
		page.visible = page.name == key


func _show_notes() -> void:
	%QualityNote.text = Quality.describe()
	%EnhanceNote.text = Enhance.describe()
	%AnnounceNote.text = StationSound.STYLES[StationSound.style]["note"]


## 用手機的瀏覽器打開。打不開時把網址寫出來。
func _open_privacy() -> void:
	if OS.shell_open(PRIVACY_URL) != OK:
		%PrivacyNote.text = "打不開瀏覽器，隱私權政策在 %s" % PRIVACY_URL


func _choose_quality(key: String) -> void:
	Quality.choose(key)
	_show_notes()
	GameSettings.save()
	picture_changed.emit()


func _choose_enhance(key: String) -> void:
	Enhance.choice = key
	_show_notes()
	GameSettings.save()
	picture_changed.emit()


func _choose_announce(key: String) -> void:
	StationSound.style = key
	_show_notes()
	GameSettings.save()


func _choose_fps(key: String) -> void:
	GameSettings.is_fps_shown = key == "on"
	GameSettings.save()
	fps_shown_changed.emit()


func _choose_fps_limit(key: String) -> void:
	GameSettings.fps_limit = key
	GameSettings.apply_fps_limit()
	GameSettings.save()


func _fps_key() -> String:
	return "on" if GameSettings.is_fps_shown else "off"


func _on_backup_saved(is_ok: bool) -> void:
	_note.text = "備份好了" if is_ok else "備份沒有存成功，請換一個位置再試"


func _on_backup_restored(is_ok: bool) -> void:
	if not is_ok:
		_note.text = "這個檔案不是 Signal Run 的備份，設定沒有改變"
		return
	_show_notes()
	_note.text = "還原好了"
	_quality_row.select(Quality.choice)
	_enhance_row.select(Enhance.choice)
	_announce_row.select(StationSound.style)
	_fps_row.select(_fps_key())
	_fps_limit_row.select(GameSettings.fps_limit)
	restored.emit()
