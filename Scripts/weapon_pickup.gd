@tool
class_name WeaponPickup
extends Area2D
## A gun lying on the floor (seen from the side, like the dropped guns in Hotline Miami). The
## player walks over it: he has that gun from now on, with a full magazine, and it goes in his
## hand (PlayerController.give_gun). Picking up a gun he already has refills it.
## It bobs a little over its shadow and glints now and then, so it reads as something to take.
## `weapon` picks the gun; the editor shows it too.

const TEXTURES := {
	"pistol": preload("res://aseprite/weapons/pistol_pickup.png"),
	"smg": preload("res://aseprite/weapons/smg_pickup.png"),
	"shotgun": preload("res://aseprite/weapons/shotgun_pickup.png"),
}
const NORMALS := {
	"pistol": preload("res://aseprite/weapons/pistol_pickup_n.png"),
	"smg": preload("res://aseprite/weapons/smg_pickup_n.png"),
	"shotgun": preload("res://aseprite/weapons/shotgun_pickup_n.png"),
}
const NAMES := {"pistol": "PISTOL", "smg": "SMG", "shotgun": "SHOTGUN"}
const GLINT_TIME := 0.32

@export_enum("smg", "shotgun", "pistol") var weapon: String = "smg":
	set(value):
		weapon = value
		_update_look()
		queue_redraw()

var _time: float = 0.0
var _glint_wait: float = 0.6
var _glint_left: float = 0.0
var _glint_at: Vector2 = Vector2.ZERO
var _taken: bool = false
var _glint: Node2D
## The gun's pixels (for where the glint can go).
var _image: Image


func _ready() -> void:
	_update_look()
	if Engine.is_editor_hint():
		return
	body_entered.connect(_on_body_entered)
	_time = randf() * TAU
	_glint_wait = randf_range(0.3, 1.5)
	_glint = Node2D.new()
	_glint.name = "Glint"
	_glint.z_index = 1
	_glint.material = GunFx.glow()
	_glint.draw.connect(_draw_glint)
	add_child(_glint)


## At run time the sprite shows the gun with its normal map. (In the editor the gun is only drawn,
## not set on the sprite, so the levels don't save a copy of it.)
func _update_look() -> void:
	if Engine.is_editor_hint() or not is_inside_tree():
		return
	var sprite := get_node_or_null("Sprite2D") as Sprite2D
	var texture: Texture2D = TEXTURES.get(weapon)
	if sprite == null or texture == null:
		return
	var lit := CanvasTexture.new()
	lit.diffuse_texture = texture
	lit.normal_texture = NORMALS.get(weapon)
	sprite.texture = lit
	_image = texture.get_image()


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _taken:
		return
	_time += delta
	var sprite := get_node_or_null("Sprite2D") as Sprite2D
	if sprite:
		# floats up and down a pixel over its shadow
		sprite.position.y = -1.0 - roundf(sin(_time * 3.2))
	# a glint now and then on a pixel of the gun
	if _glint_left > 0.0:
		_glint_left -= delta
	else:
		_glint_wait -= delta
		if _glint_wait <= 0.0:
			_glint_wait = randf_range(1.4, 2.6)
			_glint_left = GLINT_TIME
			_glint_at = _gun_pixel()
	queue_redraw()
	if _glint:
		_glint.position = sprite.position if sprite else Vector2.ZERO
		_glint.queue_redraw()


func _draw() -> void:
	var texture: Texture2D = TEXTURES.get(weapon)
	if texture == null:
		return
	if Engine.is_editor_hint():
		draw_texture(texture, -texture.get_size() / 2.0)
		return
	if _taken:
		return
	# the shadow under it: a little smaller while the gun is up
	var sprite := get_node_or_null("Sprite2D") as Sprite2D
	var up := -sprite.position.y if sprite else 1.0
	var size := texture.get_size()
	var half := Vector2(size.x * 0.34 - up, 1.5)
	for y in range(-1, 2):
		var w := roundf(half.x * (1.0 if y == 0 else 0.75))
		draw_rect(Rect2(Vector2(-w, 3.0 + y), Vector2(w * 2.0, 1.0)), Color(0, 0, 0, 0.22))


## A four-pointed sparkle that grows and shrinks.
func _draw_glint() -> void:
	if _glint_left <= 0.0:
		return
	var t := 1.0 - _glint_left / GLINT_TIME
	var arm := roundf(sin(t * PI) * 2.5)
	var c := Color(1.0, 0.97, 0.85, 0.9 * sin(t * PI))
	var p := _glint_at.round()
	_glint.draw_rect(Rect2(p, Vector2.ONE), c)
	for i in range(1, int(arm) + 1):
		var fade := Color(c, c.a * (1.0 - 0.3 * i))
		_glint.draw_rect(Rect2(p + Vector2(i, 0), Vector2.ONE), fade)
		_glint.draw_rect(Rect2(p - Vector2(i, 0), Vector2.ONE), fade)
		_glint.draw_rect(Rect2(p + Vector2(0, i), Vector2.ONE), fade)
		_glint.draw_rect(Rect2(p - Vector2(0, i), Vector2.ONE), fade)


## A random lit pixel of the gun, in this node's space.
func _gun_pixel() -> Vector2:
	if _image == null:
		return Vector2.ZERO
	var size := Vector2(_image.get_width(), _image.get_height())
	for _attempt in 30:
		var p := Vector2i(randi() % _image.get_width(), randi() % _image.get_height())
		if _image.get_pixelv(p).a > 0.5:
			return Vector2(p) - size / 2.0
	return Vector2.ZERO


func _on_body_entered(body: Node2D) -> void:
	if _taken or not (body is PlayerController):
		return
	var player := body as PlayerController
	if player.is_dead or not player.give_gun(weapon):
		return
	_taken = true
	set_deferred("monitoring", false)
	_juice(player)


## The gun jumps into his hands: a flash, sparkles, a ring, its name floating up, a little shake.
func _juice(player: PlayerController) -> void:
	var level := get_tree().current_scene
	var at := global_position
	Sfx.play("pickup_weapon", at)
	if level:
		GunFx.flash(level, at, Color(1.0, 0.92, 0.7), 0.9, 0.3, 0.18)
		for direction in [Vector2.UP, Vector2.DOWN]:
			var sparks := GunFx.Sparks.new()
			sparks.setup(direction, false)
			sparks.z_index = 20
			sparks.material = GunFx.glow()
			level.add_child(sparks)
			sparks.global_position = at
		_ring(level, at)
		_float_name(level, at)
	var blood := BloodSystem.find(self)
	if blood:
		blood.shake(1.5)
	if _glint:
		_glint.visible = false
	queue_redraw()
	# the gun flies into his hand and is gone
	var sprite := get_node_or_null("Sprite2D") as Sprite2D
	if sprite == null:
		queue_free()
		return
	var t := create_tween().set_parallel()
	t.tween_property(sprite, "global_position", player.global_position, 0.12).set_ease(Tween.EASE_IN)
	t.tween_property(sprite, "scale", Vector2.ONE * 0.3, 0.12).from(Vector2.ONE * 1.5)
	t.tween_property(sprite, "modulate:a", 0.0, 0.12)
	t.chain().tween_callback(queue_free)


## A white ring that opens out and fades.
func _ring(level: Node, at: Vector2) -> void:
	var ring := Node2D.new()
	ring.z_index = 20
	ring.material = GunFx.glow()
	level.add_child(ring)
	ring.global_position = at
	ring.set_meta("t", 0.0)
	ring.draw.connect(func() -> void:
		var t: float = ring.get_meta("t")
		ring.draw_arc(Vector2.ZERO, lerpf(5.0, 18.0, t), 0.0, TAU, 24, Color(1.0, 0.95, 0.8, 1.0 - t), 1.0))
	var tween := ring.create_tween()
	tween.tween_method(func(t: float) -> void:
		ring.set_meta("t", t)
		ring.queue_redraw(), 0.0, 1.0, 0.25).set_ease(Tween.EASE_OUT)
	tween.tween_callback(ring.queue_free)


## The gun's name floats up from where it lay and fades.
func _float_name(level: Node, at: Vector2) -> void:
	var label := Label.new()
	label.text = NAMES.get(weapon, weapon.to_upper())
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.6))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	label.add_theme_constant_override("outline_size", 3)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size = Vector2(80, 14)
	label.z_index = 30
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var holder := Node2D.new()
	holder.z_index = 30
	level.add_child(holder)
	holder.global_position = at + Vector2(0, -10)
	holder.add_child(label)
	label.position = Vector2(-40, -7)
	var t := holder.create_tween().set_parallel()
	t.tween_property(holder, "global_position", at + Vector2(0, -24), 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(holder, "modulate:a", 0.0, 0.35).set_delay(0.45)
	t.chain().tween_callback(holder.queue_free)
