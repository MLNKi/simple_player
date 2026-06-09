extends PlayerState

func _on_sprinting_state_entered() -> void:
	print("SPRINTING STATE ENTERED")
	player_controller.sprint()

func _on_sprinting_state_processing(_delta: float) -> void:
	if Input.is_action_just_pressed("crouch"):
		print("CROUCH PRESSED WHILE SPRINTING - sending onSliding event")
		player_controller.state_chart.send_event("onSliding")
	elif not Input.is_action_pressed("sprint"):
		print("SPRINT RELEASED - sending onWalking event")
		player_controller.state_chart.send_event("onWalking")
