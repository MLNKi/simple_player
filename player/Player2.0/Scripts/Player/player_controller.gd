class_name PlayerController extends CharacterBody3D
 
@export var debug : bool = false
@export_category("References")
@export var camera : CameraController
@export var camera_effects : Node3D
@export var standing_collision : CollisionShape3D
@export var crouching_collision : CollisionShape3D
@export var crouch_check : ShapeCast3D
@export var interaction_raycast : RayCast3D
@export_category("Movement Settings")
@export_group("Easing")
@export var acceleration : float = 0.2
@export var deceleration : float = 0.3
@export_group("Speed")
@export var default_speed : float = 2.5
@export var sprint_speed : float = 4.5
@export var crouch_speed : float = 7.0
@export_category("Jump Settings")
@export var jump_velocity : float = 3.0
@export var fall_velocity_threshold : float = -4.8
@export_category("Vault Settings")
@export var vault_duration: float = 0.8
@export var vault_height: float = 2.0
@export_category("Fall Damage Settings")
@export var fall_damage_enabled : bool = true
@export var safe_fall_height : float = 3.0
@export var deadly_fall_height : float = 20.0
@export var min_fall_damage : float = 5.0
@export var max_fall_damage : float = 100.0
@export_category("Data Helpers")
@export var data_relative_velocity : Vector3
@export var data_fall_start_height : float
@export var data_current_fall_distance : float

@export var particles_node: GPUParticles3D

@onready var fps_label: Label = $UserInterface/FPSLabel/FPSLabel
@onready var remote_transform_3d: RemoteTransform3D = $RemoteTransform3D
@onready var grabbed_anchor: Marker3D = $CameraController/SpringArm3D/GrabbedAnchor
@onready var object_grabber_shape_cast_3d: ShapeCast3D = $CameraController/ObjectGrabberShapeCast3D
@onready var vault_ray_cast_3d: RayCast3D = $VaultRayCast3D

var _input_dir : Vector2 = Vector2.ZERO
var _movement_velocity : Vector3 = Vector3.ZERO
var previous_velocity : Vector3
var sprint_modifier : float = 0.0
var crouch_modifier : float  = 0.0
var speed : float = 0.0
var current_fall_velocity : float
var current_rotation : float

var grabbed_object : RigidBody3D = null
var is_dead: bool = false

var _was_in_air : bool = false
var _highest_y : float = 0.0
var _air_time : float = 0.0
var vault_start: Vector3
var vault_mid: Vector3
var vault_end: Vector3
var vault_time: float = 0.0
var is_vaulting: bool = false
var can_vault: bool = false
var vault_ledge_point: Vector3 = Vector3.ZERO
var has_jumped_since_grounded: bool = false

func _ready():
	#if not Managers.weapon_manager:
		#Managers.weapon_manager = WeaponManager.new()
		#add_child(Managers.weapon_manager)
	
	if particles_node:
		remote_transform_3d.set_remote_node(particles_node.get_path())

#func _unhandled_input(event: InputEvent) -> void:
	#if event is InputEventMouseMotion and weapon_controller:
		#weapon_controller.update_mouse_movement(event.relative)
		
	#if event.is_action_pressed("test1"):
		#var health_comp = get_node_or_null("HealthComponent")
		#if health_comp:
			#health_comp.take_damage(10.0)

func _input(_event: InputEvent):
	if Input.is_action_just_pressed("interact"):
			if grabbed_object:
				grabbed_object = null
			elif object_grabber_shape_cast_3d.is_colliding():
				var collided = object_grabber_shape_cast_3d.get_collision_result()[0]["collider"] 
				#if collided is RigidObject:
					#if !grabbed_object:
						#try_grabbing(collided)
			#elif Input.is_action_just_pressed("interact_throw"):
				#if grabbed_object:
					#throw_object()		

func try_grabbing(collided:RigidBody3D):
	grabbed_object = collided

func throw_object():
	grabbed_object.apply_force((-camera.global_basis.z * 4.0) + Vector3(0.0, 1.0, false))
	grabbed_object = null

func _physics_process(delta: float) -> void:
	# Handle vault trigger
	if not is_vaulting:
		if Input.is_action_just_pressed("jump") and not is_on_floor():
			if vault_ray_cast_3d and vault_ray_cast_3d.is_colliding():
				print("Vault conditions met")
				_do_vault(vault_ray_cast_3d.get_collision_point())
	if Input.is_action_just_pressed("jump") and is_on_floor() and not is_vaulting:
		jump()
		has_jumped_since_grounded = true

	# Process vault movement manually
	if is_vaulting:
		vault_time += delta
		var t = vault_time / vault_duration
		
		if t >= 1.0:
			# Vault complete
			t = 1.0
			_bezier_move(t, vault_start, vault_mid, vault_end)
			print("Vault finished at: ", global_position)
			is_vaulting = false
			velocity = Vector3.ZERO
		else:
			# Move along the curve
			_bezier_move(t, vault_start, vault_mid, vault_end)
			print("Vault progress: ", t, " Position: ", global_position)
		
		return  # Skip normal physics
	
	# Normal physics code below
	previous_velocity = velocity
	
	if not is_on_floor():
		if not _was_in_air:
			_was_in_air = true
			_highest_y = global_position.y
			_air_time = 0.0
		
		_air_time += delta
		
		if global_position.y > _highest_y:
			_highest_y = global_position.y
		
		data_fall_start_height = _highest_y
		data_current_fall_distance = _highest_y - global_position.y
		
		velocity += get_gravity() * delta
	else:
		if _was_in_air:
			_was_in_air = false
			var fall_distance = _highest_y - global_position.y
			
			if fall_distance > 0.5 and _air_time > 0.1:
				if fall_damage_enabled and fall_distance > safe_fall_height:
					var damage = _calculate_fall_damage(fall_distance)
					var health_comp = get_node_or_null("HealthComponent")
					if health_comp:
						health_comp.take_damage(damage)
			
			_highest_y = 0.0
			_air_time = 0.0
			data_fall_start_height = 0.0
			data_current_fall_distance = 0.0
	
	if Input.is_action_pressed("sprint") and not Input.is_action_pressed("crouch"):
		sprint()
	elif Input.is_action_just_released("sprint"):
		walk()
	
	# Handle crouch input
	if Input.is_action_pressed("crouch"):
		crouch()
	else:
		stand()
		
	var speed_modifier = sprint_modifier + crouch_modifier
	speed = default_speed + speed_modifier
	
	_input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_backwards")
	var current_velocity = Vector2(_movement_velocity.x, _movement_velocity.z)
	var direction = (transform.basis * Vector3(_input_dir.x, 0, _input_dir.y)).normalized()

	if direction:
		current_velocity = lerp(current_velocity, Vector2(direction.x, direction.z) * speed, acceleration)
	else:
		current_velocity = current_velocity.move_toward(Vector2.ZERO, deceleration)

	_movement_velocity = Vector3(current_velocity.x, velocity.y, current_velocity.y)
	velocity = _movement_velocity

	move_and_slide()
	
	if grabbed_object:
		var target_pos: Vector3 = grabbed_anchor.global_position
		var current_pos: Vector3 = grabbed_object.global_position
		var grab_direction = target_pos - current_pos
		var distance = grab_direction.length()
		
		if distance > 0.1:
			var spring_strength = 10.0
			var damping = 0.95
			var required_velocity = grab_direction * spring_strength
			grabbed_object.linear_velocity = grabbed_object.linear_velocity * damping + required_velocity
		
		grabbed_object.angular_velocity *= 0.7

func _calculate_fall_damage(fall_distance: float) -> float:
	if fall_distance <= safe_fall_height:
		return 0.0
	
	if fall_distance >= deadly_fall_height:
		return max_fall_damage
	
	var height_range = deadly_fall_height - safe_fall_height
	var ratio = (fall_distance - safe_fall_height) / height_range
	var curved_ratio = ratio * ratio
	var damage_range = max_fall_damage - min_fall_damage
	var damage = min_fall_damage + (damage_range * curved_ratio)
	
	return damage

func _process(_delta: float) -> void:
	if fps_label:
		fps_label.text = "FPS: " + str(Engine.get_frames_per_second())
	
		##--------------------------------------------------------
	#if vault_ray_cast_3d and vault_ray_cast_3d.is_colliding():
		#fps_label.text += " | Ray HIT"
	#elif vault_ray_cast_3d:
		#fps_label.text += " | Ray MISS"
		##--------------------------------------------------------
		
func update_rotation(rotation_input) -> void:
	global_transform.basis = Basis.from_euler(rotation_input)

func sprint() -> void:
	sprint_modifier = default_speed * 0.7

func walk() -> void:
	sprint_modifier = 0.0

func stand() -> void:
	crouch_modifier = 0.0
	standing_collision.disabled = false
	crouching_collision.disabled = true

func crouch() -> void:
	crouch_modifier = crouch_speed
	standing_collision.disabled = true
	crouching_collision.disabled = false

func jump() -> void:
	velocity.y
	
func sliding() -> void:
	standing_collision.disabled = true
	crouching_collision.disabled = false
	sprint_modifier = default_speed * 0.7
	
	if particles_node:
		particles_node.emitting = true
	
func check_fall_speed() -> bool:
	if current_fall_velocity < fall_velocity_threshold:
		current_fall_velocity = 0.0
		return true
	else:
		current_fall_velocity = 0.0
		return false

func _do_vault(ledge_point: Vector3):
	if is_vaulting:
		return
	
	print("Vault started from: ", global_position)
	is_vaulting = true
	velocity = Vector3.ZERO
	
	var forward = -global_transform.basis.z
	# Make sure the end position is slightly ABOVE the ledge
	vault_start = global_position
	# Add more height and forward distance to clear the ledge
	vault_end = ledge_point + forward * 1.0 + Vector3.UP * 0.5  # Increased forward and up
	vault_mid = vault_start.lerp(vault_end, 0.5) + Vector3.UP * vault_height
	vault_time = 0.0
	
	print("Vault end: ", vault_end)

func _bezier_move(t: float, start: Vector3, mid: Vector3, end: Vector3) -> void:
	var a = start.lerp(mid, t)
	var b = mid.lerp(end, t)
	global_position = a.lerp(b, t)

func _on_health_component_died() -> void:
	is_dead = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await get_tree().create_timer(1.0).timeout
	get_tree().reload_current_scene()
