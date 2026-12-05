extends Node

signal combat_started

var is_combat_active: bool = false


func start_combat() -> void:
	if is_combat_active:
		return

	is_combat_active = true
	combat_started.emit()
