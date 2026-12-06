class_name Medkit
extends Area2D
## Heals the player who walks over it (amount HP, never past his max_health), then it is gone.
## Easy to find from across a dark room: a pulsing glow under it that the room's dark doesn't
## dim, a small green light on the floor round it, a ring pinging out every PING_EVERY s, and it
## bobs. Not in the level's dark start (LightDirector): it shines once the lights come on.
## Picking it up bursts into a ring and little crosses.

@export var amount: int = 1
@export var glow_color: Color = Color(0.45, 1.0, 0.55)
@export var glow_radius: float = 14.0

## A ring goes out from it this often (s), and takes PING_TIME to fade.
const PING_EVERY := 1.8
const PING_TIME := 0.7

static var _light_texture: GradientTexture2D

var _time: float = 0.0
var _light: PointLight2D
var _sprite: Sprite2D
var _sprite_home := Vector2.ZERO
var _shine: float = 1.0  # how far the level's lights are on (LightDirector.shine)


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	_time = randf() * TAU
	# the glow and the ring: added on, not darkened by the room's light
	var glow := CanvasItemMaterial.new()
	glow.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	glow.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = glow
	_light = PointLight2D.new()
	_light.texture = _glow_texture()
	_light.texture_scale = 0.6
	_light.color = glow_color
	_light.height = 20.0
	add_child(_light)
	_sprite = get_node_or_null("Sprite2D") as Sprite2D
	if _sprite:
		_sprite_home = _sprite.position


func _process(delta: float) -> void:
	_time += delta
	_shine = LightDirector.shine(get_tree())
	var pulse := 0.5 + 0.5 * sin(_time * 3.2)
	_light.energy = (0.55 + 0.35 * pulse) * _shine
	_light.visible = _shine > 0.0
	if _sprite:
		_sprite.position = _sprite_home + Vector2(0.0, roundf(sin(_time * 2.2)))
	queue_redraw()


## The glow, drawn under the sprite (a child, so it draws on top of this), and the ring.
func _draw() -> void:
	if _shine <= 0.0:
		return
	var pulse := 0.5 + 0.5 * sin(_time * 3.2)
	var radius := glow_radius * (0.85 + 0.25 * pulse)
	for i in 4:
		var f := 1.0 - i / 4.0
		draw_circle(Vector2.ZERO, radius * f, Color(glow_color, (0.07 + 0.09 * pulse) * (1.0 + i * 0.4) * _shine))
	var ping := fmod(_time, PING_EVERY) / PING_TIME
	if ping < 1.0:
		var grow := 1.0 - pow(1.0 - ping, 2.0)
		draw_arc(Vector2.ZERO, 7.0 + 13.0 * grow, 0.0, TAU, 28, Color(glow_color, 0.55 * (1.0 - ping) * _shine), 1.0)


static func _glow_texture() -> GradientTexture2D:
	if _light_texture == null:
		_light_texture = GradientTexture2D.new()
		_light_texture.width = 64
		_light_texture.height = 64
		_light_texture.fill = GradientTexture2D.FILL_RADIAL
		_light_texture.fill_from = Vector2(0.5, 0.5)
		_light_texture.fill_to = Vector2(1.0, 0.5)
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_light_texture.gradient = g
	return _light_texture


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
