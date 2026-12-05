class_name Medkit
extends Area2D
## Heals whoever walks over it, if they have a heal(amount) method. Then it is gone.

@export var amount := 1


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node2D) -> void:
	if body.has_method("heal"):
		body.heal(amount)
		queue_free()
