class_name PlayerController
extends CharacterBody2D

@export var move_speed: float = 300.0

func _physics_process(_delta: float) -> void:
	handle_movement()
	handle_rotation()
	move_and_slide()


func handle_movement() -> void:
	var direction: Vector2 = Input.get_vector(
		"MoveLeft",
		"MoveRight",
		"MoveUp",
        "MoveDown"
	)
	
	print(direction)

	velocity = direction * move_speed


func handle_rotation() -> void:
	look_at(get_global_mouse_position())
