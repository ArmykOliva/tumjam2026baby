class_name LevelExit
extends Area2D
## The way out. Emits player_exited when the player walks through; the game decides the ending.

signal player_exited(player: Node2D)


func _ready() -> void:
	body_entered.connect(func(body: Node2D) -> void: player_exited.emit(body))
