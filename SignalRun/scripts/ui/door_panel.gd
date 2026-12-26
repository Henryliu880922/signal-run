class_name DoorPanel
extends VBoxContainer
## 停在月台時出現。駕駛室裡是車側攝影機畫面，開關門按儀表上的車門燈；其他視角看不到儀表，改用這裡的按鈕。

signal door_pressed

const CAMERA_PLACE := Vector3(-2.7, 3.3, 0)
const LOOK_PLACE := Vector3(-2.2, 1.7, 0)
## 攝影機裝在車尾往前看，月台在畫面左邊，和駕駛看到的方向一致。
const CAMERA_BACK_M := 81.0
const LOOK_AHEAD_M := 26.0

@onready var _screen: Control = %DoorScreen
@onready var _camera: Camera3D = %DoorCamera
@onready var _viewport: SubViewport = %DoorViewport
@onready var _button: Button = %DoorButton


func _ready() -> void:
	_button.pressed.connect(door_pressed.emit)
	hide()


func update_from(session: DriveSession, geometry: TrackGeometry, is_cab_view: bool) -> void:
	var platform := session.platform
	visible = not session.is_finished and (platform.can_open or not platform.is_closed())
	var is_filming := visible and is_cab_view
	_screen.visible = is_filming
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_filming else SubViewport.UPDATE_DISABLED
	if not visible:
		return
	var front := session.train.position_m
	var eye := geometry.at(front - CAMERA_BACK_M) * CAMERA_PLACE
	_camera.look_at_from_position(eye, geometry.at(front - CAMERA_BACK_M + LOOK_AHEAD_M) * LOOK_PLACE)
	_button.visible = not is_cab_view
	_button.disabled = false
	match platform.state:
		PlatformStop.DoorState.OPEN:
			_button.text = "關門" if platform.is_flow_done() else "上下車中，關門"
		PlatformStop.DoorState.CLOSED:
			_button.text = "開門"
			_button.visible = not is_cab_view and not platform.is_served
		_:
			_button.text = "開門中" if platform.state == PlatformStop.DoorState.OPENING else "關門中"
			_button.disabled = true
