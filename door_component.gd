extends Node3D
class_name DoorComponent

## Door Component - Reusable door system for any 3D door
## Attach to any Node3D that represents a door

# =============================================================
# SIGNALS
# =============================================================
signal door_opened()
signal door_closed()
signal door_locked()
signal door_unlocked()

# =============================================================
# ENUMS
# =============================================================
enum DoorState {
	CLOSED,
	OPEN,
	OPENING,
	CLOSING,
	LOCKED
}

enum DoorType {
	SLIDING,
	SWINGING,
	ROTATING
}

enum OpenDirection {
	FORWARD,
	BACKWARD,
	LEFT,
	RIGHT,
	UP,
	DOWN
}

# =============================================================
# EXPORTED PROPERTIES
# =============================================================
@export_category("Door Settings")
@export var door_type: DoorType = DoorType.SWINGING
@export var open_direction: OpenDirection = OpenDirection.FORWARD
@export var open_angle: float = 90.0
@export var open_distance: float = 2.0
@export var open_speed: float = 2.0
@export var close_delay: float = 3.0
@export var auto_close: bool = true

@export_category("Lock Settings")
@export var is_locked: bool = false
@export var key_required: bool = false
@export var key_item: ItemData  # Referência direta ao ItemData da chave
@export var key_id: String = ""  # Mantido para compatibilidade
@export var lock_message: String = "This door is locked."

@export_category("Interaction")
@export var interaction_distance: float = 3.0
@export var interaction_message: String = "Press E to open"
@export var locked_message: String = "You need a key"
@export var require_trigger: bool = false
@export var trigger_target_name: String = ""

@export_category("Audio")
@export var open_sound: AudioStream
@export var close_sound: AudioStream
@export var locked_sound: AudioStream
@export var unlock_sound: AudioStream

@export_category("References")
@export var door_mesh: Node3D
@export var hinge_point: Node3D
@export var audio_player: AudioStreamPlayer3D
@export var inventory: InventoryGrid  # Referência ao inventário do jogador


# =============================================================
# PRIVATE VARIABLES
# =============================================================
var current_state: DoorState = DoorState.CLOSED
var original_position: Vector3
var original_rotation: Vector3
var target_position: Vector3
var target_rotation: Vector3
var animation_tween: Tween
var close_timer: Timer
var player_nearby: bool = false
var current_player: Node3D = null
var interaction_area: Area3D
var player_inventory: InventoryGrid = null

# =============================================================
# BUILT-IN FUNCTIONS
# =============================================================
func _ready():
	_initialize_door()
	_setup_interaction_area()

func _process(_delta):
	if require_trigger:
		return
	
	_check_player_proximity()
	_handle_interaction_input()

func _setup_interaction_area():
	# Create Area3D for detecting player proximity
	interaction_area = Area3D.new()
	interaction_area.name = "InteractionArea"
	
	# Create collision shape
	var collision_shape = CollisionShape3D.new()
	collision_shape.name = "CollisionShape"
	var sphere_shape = SphereShape3D.new()
	# Adjust radius to account for the largest scale factor
	var max_scale = max(scale.x, max(scale.y, scale.z))
	sphere_shape.radius = interaction_distance / max_scale
	collision_shape.shape = sphere_shape
	
	# Add to hierarchy
	interaction_area.add_child(collision_shape)
	add_child(interaction_area)
	
	# Reset scale to uniform
	interaction_area.scale = Vector3.ONE
	
	# Connect signals
	interaction_area.body_entered.connect(_on_body_entered)
	interaction_area.body_exited.connect(_on_body_exited)
	
	print(name + ": Interaction area setup complete, radius: ", interaction_distance)
	
# =============================================================
# INITIALIZATION
# =============================================================
func _initialize_door():
	# Store original transforms
	if door_mesh:
		original_position = door_mesh.position
		original_rotation = door_mesh.rotation_degrees
	else:
		original_position = position
		original_rotation = rotation_degrees
	
	# Calculate target transforms
	_calculate_target_transforms()
	
	# Setup audio if not assigned
	if not audio_player:
		_auto_setup_audio()
	
	# Setup close timer
	close_timer = Timer.new()
	close_timer.one_shot = true
	close_timer.wait_time = close_delay
	close_timer.timeout.connect(_on_close_timer_timeout)
	add_child(close_timer)
	
	# Set initial state
	if is_locked:
		current_state = DoorState.LOCKED
	else:
		current_state = DoorState.CLOSED

func _calculate_target_transforms():
	match door_type:
		DoorType.SWINGING:
			match open_direction:
				OpenDirection.LEFT:
					target_rotation = original_rotation + Vector3(0, -open_angle, 0)
				OpenDirection.RIGHT:
					target_rotation = original_rotation + Vector3(0, open_angle, 0)
				OpenDirection.FORWARD:
					target_rotation = original_rotation + Vector3(open_angle, 0, 0)
				OpenDirection.BACKWARD:
					target_rotation = original_rotation + Vector3(-open_angle, 0, 0)
		
		DoorType.SLIDING:
			match open_direction:
				OpenDirection.LEFT:
					target_position = original_position + Vector3(-open_distance, 0, 0)
				OpenDirection.RIGHT:
					target_position = original_position + Vector3(open_distance, 0, 0)
				OpenDirection.UP:
					target_position = original_position + Vector3(0, open_distance, 0)
				OpenDirection.DOWN:
					target_position = original_position + Vector3(0, -open_distance, 0)
				OpenDirection.FORWARD:
					target_position = original_position + Vector3(0, 0, -open_distance)
				OpenDirection.BACKWARD:
					target_position = original_position + Vector3(0, 0, open_distance)

func _auto_setup_audio():
	var player = AudioStreamPlayer3D.new()
	player.name = "DoorAudioPlayer"
	add_child(player)
	audio_player = player

# =============================================================
# PUBLIC FUNCTIONS
# =============================================================
func open_door(force: bool = false):
	if current_state in [DoorState.OPEN, DoorState.OPENING]:
		return
	
	if current_state == DoorState.LOCKED:
		# Tenta destrancar com a chave do inventário
		if key_required and not force:
			if try_unlock_with_key():
				# Destrancou com sucesso, continua para abrir
				pass
			else:
				_play_sound(locked_sound)
				_show_message(locked_message)
				return
	
	if is_locked and not force:
		# Tenta destrancar
		if key_required and try_unlock_with_key():
			pass
		else:
			return
	
	# Stop close timer if running
	close_timer.stop()
	
	# Play open animation
	_animate_door(true)
	
	# Update state
	current_state = DoorState.OPENING
	
	# Play sound
	_play_sound(open_sound)
	
	# Emit signal
	door_opened.emit()

func try_unlock_with_key() -> bool:
	if not player_inventory:
		return false
	
	var has_key = player_inventory.has_item(key_item) if key_item else false
	
	if has_key:
		print(name + ": Door unlocked with key: ", key_item.display_name)
		# Remove a chave do inventário (opcional)
		player_inventory.remove_item(key_item, 1)
		unlock_door()
		_show_message("Door unlocked!")
		return true
	else:
		_show_message("You need: " + key_item.display_name if key_item else "a key")
		return false
		
func unlock_door(key: String = ""):
	is_locked = false
	current_state = DoorState.CLOSED
	_play_sound(unlock_sound)
	door_unlocked.emit()
	return true

func _handle_interaction_input():
	if player_nearby and Input.is_action_just_pressed("interact"):
		match current_state:
			DoorState.CLOSED:
				open_door()
			DoorState.OPEN:
				close_door()
			DoorState.LOCKED:
				# Tenta abrir (que vai tentar destrancar)
				open_door()
				
func close_door(force: bool = false):
	if current_state in [DoorState.CLOSED, DoorState.CLOSING]:
		return
	
	if is_locked and not force:
		return
	
	# Stop current animation
	if animation_tween and animation_tween.is_valid():
		animation_tween.kill()
	
	# Play close animation
	_animate_door(false)
	
	# Update state
	current_state = DoorState.CLOSING
	
	# Play sound
	_play_sound(close_sound)
	
	# Emit signal
	door_closed.emit()

func toggle_door():
	match current_state:
		DoorState.CLOSED, DoorState.LOCKED:
			open_door()
		DoorState.OPEN:
			close_door()

func lock_door():
	is_locked = true
	current_state = DoorState.LOCKED
	door_locked.emit()

# =============================================================
# TRIGGER INTERFACE
# =============================================================
func _on_trigger(_player):
	if not require_trigger:
		return
	
	# Check if this door should respond to this trigger
	var trigger_name = _get_target_name()
	if trigger_target_name and trigger_name != trigger_target_name:
		return
	
	# Open the door
	open_door(true)

func _get_target_name() -> String:
	return name

# =============================================================
# PRIVATE FUNCTIONS
# =============================================================
func _animate_door(is_opening: bool):
	if animation_tween and animation_tween.is_valid():
		animation_tween.kill()
	
	animation_tween = create_tween()
	animation_tween.set_parallel(false)
	
	var target_node = door_mesh if door_mesh else self
	var duration = open_distance / open_speed if door_type == DoorType.SLIDING else abs(open_angle) / (open_speed * 30)
	
	match door_type:
		DoorType.SWINGING:
			if is_opening:
				animation_tween.tween_property(target_node, "rotation_degrees", target_rotation, duration)
			else:
				animation_tween.tween_property(target_node, "rotation_degrees", original_rotation, duration)
		
		DoorType.SLIDING:
			if is_opening:
				animation_tween.tween_property(target_node, "position", target_position, duration)
			else:
				animation_tween.tween_property(target_node, "position", original_position, duration)
	
	# Update state after animation
	animation_tween.finished.connect(_on_animation_finished.bind(is_opening))

func _on_animation_finished(is_opening: bool):
	if is_opening:
		current_state = DoorState.OPEN
		
		# Start auto-close timer
		if auto_close:
			close_timer.start()
	else:
		current_state = DoorState.CLOSED

func _on_close_timer_timeout():
	if current_state == DoorState.OPEN and not player_nearby:
		close_door()

func _check_player_proximity():
	# Simple distance check - override for more complex logic
	if current_player:
		var distance = global_position.distance_to(current_player.global_position)
		player_nearby = distance <= interaction_distance
		
		if player_nearby and current_state == DoorState.OPEN:
			close_timer.stop()

func _play_sound(sound: AudioStream):
	if sound and audio_player:
		audio_player.stream = sound
		audio_player.play()

func _show_message(message: String):
	# Override this for your game's UI system
	print(name + ": " + message)

# =============================================================
# AREA DETECTION
func _on_body_entered(body: Node3D):
	print(name + ": Body entered: ", body.name)
	if body.is_in_group("player"):
		current_player = body
		player_nearby = true
		
		# Tenta encontrar o inventário no jogador
		_find_player_inventory(body)
		
		print(name + ": Player detected nearby")
		
		if current_state == DoorState.OPEN:
			close_timer.stop()

func _find_player_inventory(player: Node3D) -> void:
	# Procura pelo inventário no jogador ou usa o exportado
	if inventory:
		player_inventory = inventory
		return
	
	# Procura recursivamente nos filhos do jogador
	player_inventory = _find_inventory_recursive(player)
	
	if not player_inventory:
		print(name + ": Warning - No inventory found on player!")

func _find_inventory_recursive(node: Node) -> InventoryGrid:
	# Procura por InventoryGrid nos filhos
	for child in node.get_children():
		if child is InventoryGrid:
			return child as InventoryGrid
		
		var found = _find_inventory_recursive(child)
		if found:
			return found
	
	return null

func _on_body_exited(body: Node3D):
	print(name + ": Body exited: ", body.name)
	if body == current_player:
		current_player = null
		player_nearby = false
		print(name + ": Player left area")
		
		if current_state == DoorState.OPEN and auto_close:
			close_timer.start()
