extends PlayerState

var slide_velocity: Vector3
var slide_timer: float = 0.0
var slide_duration: float = 1.0
var has_slide_ended: bool = false
var initial_speed: float = 0.0
var slide_direction: Vector3 = Vector3.ZERO
var min_slide_time: float = 0.8
var animation_player: AnimationPlayer = null
var keys_pressed_at_start: Array = []

# Smooth cancel variables
var is_cancelling: bool = false
var cancel_timer: float = 0.0
var cancel_duration: float = 0.5
var cancel_start_speed: float = 0.0

func _on_sliding_state_entered() -> void:
	print("SLIDING STATE ENTERED")
	
	slide_velocity = player_controller.velocity
	initial_speed = max(slide_velocity.length(), player_controller.sprint_speed)
	slide_timer = 0.0
	has_slide_ended = false
	is_cancelling = false
	cancel_timer = 0.0
	
	# Lock slide direction to forward
	slide_direction = -player_controller.global_transform.basis.z
	
	# Remember which keys are ALREADY pressed when slide starts
	keys_pressed_at_start.clear()
	for key in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SPACE, KEY_SHIFT, KEY_CTRL, KEY_ALT]:
		if Input.is_key_pressed(key):
			keys_pressed_at_start.append(key)
	
	print("Keys already pressed at start: ", keys_pressed_at_start)
	
	player_controller.sliding()
	
	animation_player = player_controller.get_node_or_null("AnimationPlayer")
	if animation_player and animation_player.has_animation("sliding"):
		animation_player.play("sliding")

func _on_slide_animation_finished() -> void:
	if animation_player:
		animation_player.pause()

func _on_sliding_state_physics_processing(delta: float) -> void:
	if has_slide_ended:
		return
	
	if player_controller.camera:
		player_controller.camera.update_camera_height(delta, -1)
	
	slide_timer += delta
	
	# Handle smooth cancellation
	if is_cancelling:
		cancel_timer += delta
		var cancel_progress = cancel_timer / cancel_duration
		
		# Smoothly decelerate to a stop using ease out
		var current_slide_speed = lerp(cancel_start_speed, 0.0, ease(cancel_progress, 1.0))
		
		# Apply decelerating velocity
		player_controller.velocity.x = slide_direction.x * current_slide_speed
		player_controller.velocity.z = slide_direction.z * current_slide_speed
		player_controller.velocity.y += player_controller.get_gravity().y * delta
		
		player_controller._movement_velocity = player_controller.velocity
		
		# End slide after smooth stop
		if cancel_timer >= cancel_duration:
			has_slide_ended = true
			_end_slide()
		return
	
	# Normal sliding speed decay
	var speed_multiplier = lerp(1.0, 0.5, slide_timer / slide_duration)
	var current_slide_speed = initial_speed * speed_multiplier
	
	# Apply horizontal velocity directly
	player_controller.velocity.x = slide_direction.x * current_slide_speed
	player_controller.velocity.z = slide_direction.z * current_slide_speed
	player_controller.velocity.y += player_controller.get_gravity().y * delta
	
	player_controller._movement_velocity = player_controller.velocity
	
	# Check for slide end conditions
	var should_end_slide = false
	
	if slide_timer >= slide_duration:
		print("SLIDE END: Duration expired")
		should_end_slide = true
	elif current_slide_speed < 1.5 and slide_timer > min_slide_time:
		print("SLIDE END: Speed too low")
		should_end_slide = true
	else:
		# Check if any NEW key was pressed
		for key in [KEY_A, KEY_D, KEY_S, KEY_SPACE, KEY_SHIFT]:
			if Input.is_key_pressed(key) and not keys_pressed_at_start.has(key):
				print("SLIDE CANCEL: New key pressed - ", key, " - decelerating smoothly")
				_start_smooth_cancel(current_slide_speed)
				return
	
	if should_end_slide:
		_start_smooth_cancel(current_slide_speed)

func _start_smooth_cancel(current_speed: float) -> void:
	is_cancelling = true
	cancel_timer = 0.0
	cancel_start_speed = current_speed
	
	# Stop particles immediately
	if player_controller.particles_node:
		player_controller.particles_node.emitting = false

func _end_slide() -> void:
	print("SLIDE ENDING")
	
	player_controller._movement_velocity = player_controller.velocity
	
	if animation_player:
		animation_player.stop()
	
	if not player_controller.is_on_floor():
		player_controller.state_chart.send_event("onAirborne")
	elif Input.is_action_pressed("crouch"):
		player_controller.crouch()
		player_controller.state_chart.send_event("onIdle")
	else:
		player_controller.stand()
		player_controller.state_chart.send_event("onStanding")

func _on_sliding_state_exited() -> void:
	print("SLIDING STATE EXITED - cleaning up")
	
	if animation_player:
		animation_player.stop()
		animation_player = null
	
	slide_velocity = Vector3.ZERO
	has_slide_ended = false
	is_cancelling = false
