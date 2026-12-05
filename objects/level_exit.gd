class_name LevelExit
extends Area2D
## The way out. Emits player_exited when the player walks through; the game decides the ending.

signal player_exited(player: PlayerController)


func _ready() -> void:
	add_to_group("exit")  # the Chasers block the way here (ChaserSquad)
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node2D) -> void:
	if body is PlayerController:
		player_exited.emit(body)
