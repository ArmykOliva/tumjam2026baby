extends CanvasLayer

## Test scene for the HUD elements (HP bar + revolver).
## H removes 1 HP, J restores 1 HP. The revolver handles its own input
## (left click = shoot, R = reload).

const HUD_MARGIN := 16.0
const HUD_GAP := 24.0  # gap between the HP bar and the revolver

@onready var hp_bar: HPBar = $Root/HPBar
@onready var revolver: Revolver = $Root/Revolver
@onready var honeypot: HoneypotHUD = $Root/HoneypotHUD

func _ready() -> void:
	# HP bar in the upper-left corner; revolver to its right, tops aligned.
	hp_bar.position = Vector2(HUD_MARGIN, HUD_MARGIN)
	revolver.position = Vector2(
		hp_bar.position.x + hp_bar.size.x + HUD_GAP,
		hp_bar.position.y  # top of the revolver in line with the top of the HP bar
	)
	honeypot.position = Vector2(HUD_MARGIN, HUD_MARGIN * 2.0 + hp_bar.size.y)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_H:
				hp_bar.hp = maxi(0, hp_bar.hp - 1)
			KEY_J:
				hp_bar.hp = mini(hp_bar.max_hp, hp_bar.hp + 1)
			KEY_T:
				honeypot.damage()
