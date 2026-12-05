extends CanvasLayer

## Test scene for the HUD elements (HP bar + revolver).
## H removes 1 HP, J restores 1 HP. The revolver handles its own input
## (left click = shoot, R = reload).

@onready var hp_bar: HPBar = $Root/HPBar
@onready var revolver: Revolver = $Root/Revolver

func _ready() -> void:
	var s := get_viewport().get_visible_rect().size
	hp_bar.position = Vector2(s.x * 0.1, s.y * 0.1)
	revolver.position = Vector2(s.x * 0.7, s.y * 0.3)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_H:
				hp_bar.hp = maxi(0, hp_bar.hp - 1)
			KEY_J:
				hp_bar.hp = mini(hp_bar.max_hp, hp_bar.hp + 1)
