class_name PlayerController
extends CharacterBody2D

@export var move_speed: float = 300.0

@onready var pistol: Pistol = $Pistol

@export var max_health: int = 5

var health: int
var is_dead: bool = false

func _ready() -> void:
	health = max_health

func _physics_process(_delta: float) -> void:
	if is_dead:
		return
		
	handle_movement()
	handle_rotation()
	move_and_slide()
	handle_attack()


func handle_movement() -> void:
	var direction: Vector2 = Input.get_vector(
		"MoveLeft",
		"MoveRight",
		"MoveUp",
        "MoveDown"
	)

	velocity = direction * move_speed


func handle_rotation() -> void:
	look_at(get_global_mouse_position())
	

func handle_attack() -> void:
	if Input.is_action_just_pressed("Shoot"):
		pistol.shoot()

	if Input.is_action_just_pressed("Reload"):
		pistol.reload()
		
func take_damage(damage: int) -> void:
	if is_dead:
		return

	health -= damage

	if health <= 0:
		die()


func die() -> void:
	is_dead = true
	velocity = Vector2.ZERO

	print("Player died!")

	queue_free()
