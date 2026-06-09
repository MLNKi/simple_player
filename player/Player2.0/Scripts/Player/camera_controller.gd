class_name CameraController extends Node3D

@export var debug : bool = false
@export_category("References")
@export var player_controller : PlayerController
@export var component_mouse_capture : MouseCaptureComponent
@export_category("Camera Settings")
@export_group("Camera Tilt")
@export_range(-90, -60) var tilt_lower_limit : int = -90
@export_range(60, 90) var tilt_upper_limit : int = 90
@export_group("Crouch Vertical Movement")
@export var crouch_offset : float = 0.0
@export var crouch_speed : float = 3.0
@export_group("Camera Offset")
@export var camera_offset : Vector3 = Vector3(0, 1.2, 0)

var _rotation : Vector3

const DEFAULT_HEIGHT : float = 2.0

func _ready():
	position = camera_offset  # Set initial position

func _process(_delta : float) -> void:
	update_camera_rotation(component_mouse_capture._mouse_input)

func update_camera_rotation(input: Vector2) -> void:
	#_rotation = _rotation_input
	_rotation.x += input.y
	_rotation.y += input.x
	_rotation.x = clamp(_rotation.x, deg_to_rad(tilt_lower_limit), deg_to_rad(tilt_upper_limit))

	var _player_rotation = Vector3(0.0, _rotation.y, 0.0)
	var _camera_rotation = Vector3(_rotation.x, 0.0, 0.0)

	# ✅ Preserve position when setting rotation
	var current_position = position
	transform.basis = Basis.from_euler(_camera_rotation)
	position = current_position
	
	player_controller.update_rotation(_player_rotation)

	rotation.z = 0.0
	#
	#_rotation = 0.0
	#_tilt_input = 0.0

func update_camera_height(delta: float, direction: int) -> void:
	var target_height = camera_offset.y + (crouch_offset if direction > 0 else 0.0)  # Changed 0 to 0.0
	position.y = move_toward(position.y, target_height, crouch_speed * delta)
