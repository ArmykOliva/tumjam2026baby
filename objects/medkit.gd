class_name Medkit
extends Area2D
## Heals the player who walks over it, then it is gone.
## Calls heal(amount) on the PlayerController. Until the player has a heal() method,
## the medkit just stays where it is.

@export var amount: int = 1


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node2D) -> void:
	if body is PlayerController and body.has_method("heal"):
		body.heal(amount)
		queue_free()
