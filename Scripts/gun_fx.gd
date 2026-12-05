class_name GunFx
extends RefCounted
## Juice for every shot:
##   - a muzzle flash (fx/muzzle_flash.png) with a flash of warm light that throws wall shadows,
##   - a tracer on the bullet that carries a small light,
##   - a brass casing that flips out of the gun and stays on the floor,
##   - a kick: the shooter's body jolts back, and the screen shakes on the player's own shots,
##   - sparks, dust and a little flash where a bullet hits a wall or furniture.
## Pistol.spawn_bullet() calls shot(), Bullet calls impact(). Hits on people are the blood system's job.

const FLASH := preload("res://fx/muzzle_flash.png")
const CASING := preload("res://fx/casing.png")
const WALLS := 1
## Casings stay on the floor; past this many the oldest ones go.
const MAX_CASINGS := 250

static var _light_texture: GradientTexture2D
static var _glow: CanvasItemMaterial
static var _casings: Array[Node2D] = []


## Everything that happens at the gun when it fires.
static func shot(pistol: Node2D, muzzle: Node2D, bullet: Node2D, by_player: bool) -> void:
	var level := pistol.get_tree().current_scene
	if level == null:
		return
	var at := muzzle.global_position
	var aim := muzzle.global_rotation

	# muzzle flash: three frames in 60 ms
	var flash := Sprite2D.new()
	flash.texture = FLASH
	flash.hframes = 3
	flash.centered = false
	flash.offset = Vector2(0, -8)
	flash.material = glow()
	flash.z_index = 20
	level.add_child(flash)
	flash.global_position = at
	flash.global_rotation = aim
	var t := flash.create_tween()
	t.tween_property(flash, "frame", 2, 0.06).from(0)
	t.tween_callback(flash.queue_free)

	# a flash of light that lights up the room for a moment
	_flash_light(level, at, Color(1.0, 0.78, 0.42), 1.5, 0.6, 0.09, true)

	# tracer: a glowing streak behind the bullet (Scripts/bullet_tracer.gd) and a small light on it
	var icon := bullet.get_node_or_null("Sprite2D") as CanvasItem
	if icon:
		icon.visible = false
	BulletTracer.attach(bullet, by_player)
	var light_color := Color(1.0, 0.85, 0.55) if by_player else Color(1.0, 0.45, 0.25)
	var bullet_light := _light(light_color, 0.6, 0.26, false)
	bullet.add_child(bullet_light)
	bullet_light.global_scale = Vector2.ONE

	_eject_casing(level, pistol, at, aim)

	# kick
	var look := pistol.get_parent().get_node_or_null("Look") as CharacterLook
	if look:
		look.kick()
	if by_player:
		var blood := BloodSystem.find(pistol)
		if blood:
			blood.shake(1.4)


## A bullet hit something. Walls, furniture and breakables spark and puff dust; people just bleed.
static func impact(from: Node, at: Vector2, direction: Vector2, body: Node) -> void:
	var level := from.get_tree().current_scene
	if level == null or (body and body.is_in_group(BloodSystem.BLEEDS)):
		return
	if body is ChaserShield:
		_shield_impact(level, from, at, direction, body as ChaserShield)
		return
	var back := at - direction.normalized() * 1.5
	var sparks := Sparks.new()
	sparks.setup(-direction, false)
	sparks.z_index = 20
	sparks.material = glow()
	level.add_child(sparks)
	sparks.global_position = back
	var dust := Sparks.new()
	dust.setup(-direction, true)
	dust.z_index = 19
	level.add_child(dust)
	dust.global_position = back
	var star := ImpactStar.new()
	star.z_index = 21
	star.material = BulletTracer.flat()  # additive would vanish on the white floors
	star.rotation = randf() * TAU
	level.add_child(star)
	star.global_position = back
	_flash_light(level, back, Color(1.0, 0.85, 0.6), 1.2, 0.35, 0.08, false)


## A bullet clangs off a Shield Chaser's shield: a spray of metal sparks, a ricochet streak, a
## big starburst and a white flash of light, a jolt of screen shake and a split-second freeze.
## (The shield itself shakes: ChaserShield.take_damage.) Breaking it hits harder.
static func _shield_impact(level: Node, from: Node, at: Vector2, direction: Vector2, shield: ChaserShield) -> void:
	var dir := direction.normalized()
	var back := at - dir * 1.5
	var breaks := shield.hp <= 1  # this hit breaks it (take_damage comes right after)
	var facing := Vector2.from_angle(shield.global_rotation)  # the shield's outer face
	var normal := facing if facing.dot(dir) < 0.0 else -facing

	var sparks := Sparks.new()
	sparks.setup(normal, false, true, 2.0 if breaks else 1.0)
	sparks.z_index = 21
	sparks.material = BulletTracer.flat()
	level.add_child(sparks)
	sparks.global_position = back

	var star := ImpactStar.new()
	star.z_index = 22
	star.material = BulletTracer.flat()
	star.rotation = randf() * TAU
	star.scale = Vector2.ONE * (2.2 if breaks else 1.6)
	level.add_child(star)
	star.global_position = back

	_ricochet(level, from, back, dir.bounce(normal).rotated(randf_range(-0.5, 0.5)))
	if breaks:
		_ricochet(level, from, back, dir.bounce(normal).rotated(randf_range(-1.2, 1.2)))
	_flash_light(level, back, Color(1.0, 0.95, 0.8), 2.0 if breaks else 1.6, 0.5, 0.1, false)

	var blood := BloodSystem.find(from)
	if blood:
		blood.shake(3.5 if breaks else 2.0)
		blood.hit_stop(0.07 if breaks else 0.035)


## A short streak that glances off a hard surface and flies on a little way.
static func _ricochet(level: Node, from: Node, at: Vector2, direction: Vector2) -> void:
	var end := at + direction * randf_range(30.0, 55.0)
	var wall := from.get_tree().root.get_world_2d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters2D.create(at, end, WALLS))
	if not wall.is_empty():
		end = wall.position
	var carrier := Node2D.new()
	level.add_child(carrier)
	carrier.global_position = at
	carrier.global_rotation = direction.angle()
	BulletTracer.attach(carrier, true)
	var t := carrier.create_tween()
	t.tween_property(carrier, "global_position", end, at.distance_to(end) / 900.0)
	t.tween_callback(carrier.queue_free)


## Additive, unaffected by the level's lights: flashes and sparks glow.
static func glow() -> CanvasItemMaterial:
	if _glow == null:
		_glow = CanvasItemMaterial.new()
		_glow.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_glow.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return _glow


static func _light(color: Color, energy: float, size: float, shadows: bool) -> PointLight2D:
	if _light_texture == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
		_light_texture = GradientTexture2D.new()
		_light_texture.gradient = g
		_light_texture.width = 128
		_light_texture.height = 128
		_light_texture.fill = GradientTexture2D.FILL_RADIAL
		_light_texture.fill_from = Vector2(0.5, 0.5)
		_light_texture.fill_to = Vector2(1.0, 0.5)
	var light := PointLight2D.new()
	light.texture = _light_texture
	light.texture_scale = size * 4.0
	light.color = color
	light.energy = energy
	light.height = 24.0
	light.shadow_enabled = shadows
	light.shadow_filter = PointLight2D.SHADOW_FILTER_PCF5
	return light


static func _flash_light(level: Node, at: Vector2, color: Color, energy: float, size: float, time: float, shadows: bool) -> void:
	var light := _light(color, energy, size, shadows)
	level.add_child(light)
	light.global_position = at
	var t := light.create_tween()
	t.tween_property(light, "energy", 0.0, time).set_ease(Tween.EASE_OUT)
	t.tween_callback(light.queue_free)


## A casing flips out to the right of the gun, spins, bounces once and stays on the floor.
static func _eject_casing(level: Node, pistol: Node2D, at: Vector2, aim: float) -> void:
	var casing := Sprite2D.new()
	casing.texture = CASING
	# on the floor: above the blood, under walls, furniture and people (like the bodies)
	var blood := BloodSystem.find(pistol)
	var parent: Node = blood.get_parent() if blood else level
	parent.add_child(casing)
	if blood:
		parent.move_child(casing, blood.get_index() + 1)
	var right := Vector2.from_angle(aim + PI / 2.0)
	var start := at - Vector2.from_angle(aim) * 6.0
	var end := start + right.rotated(randf_range(-0.5, 0.4)) * randf_range(10.0, 20.0) - Vector2.from_angle(aim) * randf_range(0.0, 6.0)
	var space := pistol.get_world_2d().direct_space_state
	var wall := space.intersect_ray(PhysicsRayQueryParameters2D.create(start, end, WALLS))
	if not wall.is_empty():
		end = wall.position - (end - start).normalized() * 2.0
	casing.global_position = start
	casing.global_rotation = randf() * TAU
	var t := casing.create_tween().set_parallel(true)
	t.tween_property(casing, "global_position", end, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(casing, "global_rotation", casing.global_rotation + randf_range(8.0, 16.0) * signf(randf() - 0.5), 0.28).set_ease(Tween.EASE_OUT)
	t.tween_property(casing, "scale", Vector2.ONE, 0.28).from(Vector2.ONE * 1.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	# The list is static, so it outlives the level: after a restart it still holds the old level's
	# casings, already freed. Drop those first. (Typed as Node2D, the check itself errored on them.)
	_casings.assign(_casings.filter(func(c: Variant) -> bool: return is_instance_valid(c)))
	_casings.append(casing)
	while _casings.size() > MAX_CASINGS:
		_casings.pop_front().queue_free()


## A white-hot starburst where a bullet hits a wall: four rays that shrink away in a few frames.
class ImpactStar extends Node2D:
	const LIFE := 0.07
	var _age: float = 0.0

	func _process(delta: float) -> void:
		_age += delta
		if _age >= LIFE:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var t := _age / LIFE
		var long := lerpf(6.0, 2.0, t)
		var short := long * 0.55
		var color := Color(1.0, 0.85, 0.25, 1.0 - t * 0.5)
		var edge := Color(BulletTracer.EDGE, BulletTracer.EDGE.a * (1.0 - t))
		for ray in [Vector2(long, 0), Vector2(0, long), Vector2(short, short) * 0.7, Vector2(short, -short) * 0.7]:
			draw_line(-ray, ray, edge, 3.0)
		for ray in [Vector2(long, 0), Vector2(0, long), Vector2(short, short) * 0.7, Vector2(short, -short) * 0.7]:
			draw_line(-ray, ray, color, 1.0)
		draw_rect(Rect2(-1, -1, 2, 2), Color.WHITE)


## Pixel sparks (bright, fast) or dust (grey, slow) flying back off a wall.
class Sparks extends Node2D:
	var _bits: Array[Dictionary] = []
	var _age: float = 0.0
	var _life: float = 0.2
	var _dust: bool = false
	var _metal: bool = false

	## metal: hot orange sparks, more and faster, with a dark edge so they show on white floors
	## (a bullet off a shield); `amount` scales how many.
	func setup(normal: Vector2, dust: bool, metal: bool = false, amount: float = 1.0) -> void:
		_dust = dust
		_metal = metal
		_life = 0.45 if dust else (0.3 if metal else 0.18)
		var count := 5 if dust else (14 if metal else 8)
		for i in int(count * amount):
			var dir := normal.normalized().rotated(randf_range(-1.2, 1.2))
			var speed := randf_range(10.0, 30.0) if dust else (randf_range(110.0, 260.0) if metal else randf_range(70.0, 160.0))
			_bits.append({"pos": Vector2.ZERO, "vel": dir * speed, "life": randf_range(0.6, 1.0) * _life})

	func _process(delta: float) -> void:
		_age += delta
		if _age >= _life:
			queue_free()
			return
		for b in _bits:
			b.pos += b.vel * delta
			b.vel *= pow(0.02 if not _dust else 0.3, delta)
		queue_redraw()

	func _draw() -> void:
		for b in _bits:
			var t: float = _age / b.life
			if t >= 1.0:
				continue
			if _dust:
				draw_rect(Rect2(b.pos.round(), Vector2.ONE * (2.0 if t < 0.5 else 1.0)), Color(0.75, 0.74, 0.7, 0.55 * (1.0 - t)))
			elif _metal:
				var tail: Vector2 = b.pos - b.vel.normalized() * minf(5.0, b.vel.length() * 0.03)
				draw_line(tail.round(), b.pos.round(), Color(BulletTracer.EDGE, BulletTracer.EDGE.a * (1.0 - t)), 3.0)
				draw_line(tail.round(), b.pos.round(), Color(1.0, 0.95 - 0.5 * t, 0.4 - 0.35 * t, 1.0 - t * 0.7), 1.0)
			else:
				var tail: Vector2 = b.pos - b.vel.normalized() * minf(3.0, b.vel.length() * 0.02)
				draw_line(tail.round(), b.pos.round(), Color(1.0, 0.9 - 0.4 * t, 0.5 - 0.4 * t, 1.0 - t), 1.0)
