@tool
class_name WeaponPickup
extends Area2D
## A gun lying on the floor (seen from the side, like the dropped guns in Hotline Miami). The
## player walks over it: he has that gun from now on, with a full magazine, and it goes in his
## hand (PlayerController.give_gun). Picking up a gun he already has refills it.
## It bobs a little over its shadow and glints now and then, so it reads as something to take;
## a warm halo under it that the room's dark doesn't dim, a little light on the floor and a ring
## pinging out every PING_EVERY s show it from across a dark room.
## `weapon` picks the gun; the editor shows it too. `mags` > 0: it comes with that many magazines
## (one in it, the rest spare) instead of full, and says so ("PICKED UP SMG - 2 MAGS"). A boss's
## gun is dropped like that when it dies (drop(), MiniBoss); checkpoints keep dropped guns.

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
const SCENE := "res://Scenes/WeaponPickup.tscn"
## Dropped guns (by a boss) are in this group, for the checkpoints.
const DROPPED := "dropped_guns"
const GLINT_TIME := 0.32
## The halo, the light and the ring: warm, honey-white (the medkits' are green).
const HALO := Color(1.0, 0.82, 0.45)
const HALO_RADIUS := 13.0
const PING_EVERY := 1.6
const PING_TIME := 0.7

@export_enum("smg", "shotgun", "pistol") var weapon: String = "smg":
	set(value):
		weapon = value
		_update_look()
		queue_redraw()

## Magazines it comes with (0: a full gun).
@export var mags: int = 0

var _time: float = 0.0
var _glint_wait: float = 0.6
var _glint_left: float = 0.0
var _glint_at: Vector2 = Vector2.ZERO
var _taken: bool = false
var _glint: Node2D
var _halo: Node2D
var _light: PointLight2D
var _shine: float = 1.0  # how far the level's lights are on (LightDirector.shine): none in the dark start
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
	# the halo and the ring, under the gun (drawn before it)
	_halo = Node2D.new()
	_halo.name = "Halo"
	_halo.material = GunFx.glow()
	_halo.draw.connect(_draw_halo)
	add_child(_halo)
	move_child(_halo, 0)
	_light = PointLight2D.new()
	_light.name = "Light"
	_light.color = HALO
	_light.height = 20.0
	_light.texture_scale = 0.55
	var tex := GradientTexture2D.new()
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	tex.gradient = g
	_light.texture = tex
	add_child(_light)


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
	_shine = LightDirector.shine(get_tree())
	if _halo:
		_halo.queue_redraw()
	if _light:
		_light.energy = (0.5 + 0.3 * (0.5 + 0.5 * sin(_time * 3.2))) * _shine
		_light.visible = _shine > 0.0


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


## The warm halo under it, pulsing, and the ring now and then.
func _draw_halo() -> void:
	if _taken or _shine <= 0.0:
		return
	var pulse := 0.5 + 0.5 * sin(_time * 3.2)
	var radius := HALO_RADIUS * (0.85 + 0.2 * pulse)
	for i in 4:
		var f := 1.0 - i / 4.0
		_halo.draw_circle(Vector2.ZERO, radius * f, Color(HALO, (0.05 + 0.07 * pulse) * (1.0 + i * 0.4) * _shine))
	var ping := fmod(_time, PING_EVERY) / PING_TIME
	if ping < 1.0:
		var grow := 1.0 - pow(1.0 - ping, 2.0)
		_halo.draw_arc(Vector2.ZERO, 8.0 + 13.0 * grow, 0.0, TAU, 28, Color(HALO, 0.5 * (1.0 - ping) * _shine), 1.0)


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
	if player.is_dead or not player.give_gun(weapon, mags):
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
	if _halo:
		_halo.visible = false
	if _light:
		_light.visible = false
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


## "PICKED UP SMG" ("- 2 MAGS" with magazines) floats up from where it lay and fades, in the
## game's pixel font with a dark shadow, on a layer the level's darkness doesn't dim.
func _float_name(level: Node, at: Vector2) -> void:
	var text: String = "PICKED UP " + str(NAMES.get(weapon, weapon.to_upper()))
	if mags > 0:
		text += " - %d MAG%s" % [mags, "" if mags == 1 else "S"]
	var layer := CanvasLayer.new()
	layer.follow_viewport_enabled = true
	layer.layer = 2
	level.add_child(layer)
	var holder := Node2D.new()
	layer.add_child(holder)
	holder.position = (at + Vector2(0, -12)).round()
	for shadow in [true, false]:
		var label := PixelLabel.new()
		label.pixel_scale = 1
		label.text = text
		label.color = Color(0.12, 0.08, 0.02, 0.9) if shadow else Color(1.0, 0.88, 0.45)
		holder.add_child(label)
		label.position = (-label.size / 2.0).round() + (Vector2(1, 1) if shadow else Vector2.ZERO)
	holder.scale = Vector2(0.4, 0.4)
	var t := holder.create_tween()
	t.tween_property(holder, "scale", Vector2(1.2, 1.2), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(holder, "scale", Vector2.ONE, 0.08)
	t.tween_property(holder, "position", holder.position + Vector2(0, -12), 1.3).set_trans(Tween.TRANS_SINE)
	t.parallel().tween_property(holder, "modulate:a", 0.0, 0.4).set_delay(1.0)
	t.tween_callback(layer.queue_free)


## Drops a gun on the floor at `at` (a boss's, when it dies): it pops up out of him and lands.
## `quiet`: no pop and no sound (a checkpoint putting it back).
static func drop(level: Node, kind: String, magazines: int, at: Vector2, quiet := false) -> WeaponPickup:
	var scene := load(SCENE) as PackedScene
	if scene == null or level == null:
		return null
	var pickup := scene.instantiate() as WeaponPickup
	pickup.weapon = kind
	pickup.mags = magazines
	pickup.add_to_group(DROPPED)
	var parent: Node = level.get_node_or_null("Pickups")
	(parent if parent else level).add_child(pickup)
	pickup.global_position = at
	if quiet:
		return pickup
	var sprite := pickup.get_node_or_null("Sprite2D") as Node2D
	if sprite:
		sprite.scale = Vector2.ZERO
		pickup.create_tween().tween_property(sprite, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play("obj_hit_metal", at)
	return pickup
