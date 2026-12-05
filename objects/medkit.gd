class_name Medkit
extends Area2D
## Heals the player who walks over it (amount HP, never past his max_health), then it is gone.
## A soft pulsing glow under it shows it from across the room; picking it up bursts into a ring
## and little crosses.

@export var amount: int = 1
@export var glow_color: Color = Color(0.45, 1.0, 0.55)
@export var glow_radius: float = 11.0

var _time: float = 0.0


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	_time = randf() * TAU


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


## The glow, drawn under the sprite (a child, so it draws on top of this).
func _draw() -> void:
	var pulse := 0.5 + 0.5 * sin(_time * 3.2)
	var radius := glow_radius * (0.85 + 0.25 * pulse)
	for i in 4:
		var f := 1.0 - i / 4.0
		draw_circle(Vector2.ZERO, radius * f, Color(glow_color, (0.05 + 0.07 * pulse) * (1.0 + i * 0.4)))


func _on_body_entered(body: Node2D) -> void:
	if body is PlayerController and body.has_method("heal"):
		body.heal(amount)
		Sfx.play("pickup_medkit", global_position)
		_burst()
		queue_free()


## The pickup: a ring that spreads out and fades, and crosses flying up.
func _burst() -> void:
	var level := get_tree().current_scene
	if level == null:
		return
	var fx := MedkitBurst.new()
	fx.color = glow_color
	fx.top_level = true
	fx.z_index = 25
	level.add_child(fx)
	fx.global_position = global_position
	var blood := BloodSystem.find(self)
	if blood:
		blood.shake(1.5)


class MedkitBurst extends Node2D:
	const TIME := 0.5
	var color: Color
	var _t: float = 0.0
	var _crosses: Array[Vector2] = []

	func _ready() -> void:
		for i in 6:
			_crosses.append(Vector2.from_angle(i * TAU / 6.0 + randf() * 0.4))

	func _process(delta: float) -> void:
		_t += delta
		if _t >= TIME:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var f := _t / TIME
		var grow := 1.0 - pow(1.0 - f, 3.0)
		var alpha := 1.0 - f
		draw_arc(Vector2.ZERO, 4.0 + 20.0 * grow, 0.0, TAU, 32, Color(color, alpha), 2.0)
		draw_circle(Vector2.ZERO, 10.0 * (1.0 - f), Color(1, 1, 1, alpha * 0.5))
		for dir in _crosses:
			var at := (dir * (6.0 + 16.0 * grow) + Vector2(0, -8.0 * f)).round()
			var c := Color(color, alpha)
			draw_rect(Rect2(at + Vector2(-1, -3), Vector2(2, 6)), c)
			draw_rect(Rect2(at + Vector2(-3, -1), Vector2(6, 2)), c)
