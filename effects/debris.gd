class_name Debris
extends Node2D
## Bits that fly out of something that breaks: chunks cut from its sprite, glass, paper, leaves,
## dirt and water. They arc through the air, spin, bounce off the floor and the walls, slide to a
## stop and stay on the floor for the rest of the run (water drops become little stains).
## One node draws all the pieces of one break, so a level full of broken things stays cheap.
##
##     var d := Debris.spawn(self, sprite.material)      # on the floor, under people and furniture
##     d.chunks(texture, region, centre, direction)      # the sprite cut into pixel chunks
##     d.bits(colours, 12, centre, direction)            # coloured bits: glass, paper, leaves...
##     d.puddle(centre, 9.0, colour)                     # a puddle that spreads and stays
## Extras: Debris.dust(), Debris.sparks(), Debris.flicker() (a light that sputters and dies),
## Debris.fireball() (an oxygen tank going up), Debris.spinner() (a burst extinguisher flying about),
## d.fish() (fish that flop about on the wet floor).

const WALL_MASK := 1
const GRAVITY := 320.0
## How fast pieces lose speed while sliding on the floor (fraction left after one second).
const FLOOR_FRICTION := 0.004
const DRAW_LIFT := 0.6

static var _images := {}

var _pieces: Array[Dictionary] = []
var _puddles: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


## A new debris node at `at`, drawn with `mat` (the category material of what broke, so it changes
## with the two worlds). It goes on the floor: above the floor, decals and blood, under walls,
## furniture and people.
static func spawn(from: Node, mat: Material, at: Vector2) -> Debris:
	var d := Debris.new()
	d.material = mat
	if mat:
		d.add_to_group(TwoWorlds.GROUP)
	var blood := BloodSystem.find(from)
	var parent: Node = blood.get_parent() if blood else from.get_tree().current_scene
	parent.add_child(d)
	if blood:
		parent.move_child(d, blood.get_index() + 1)
	d.global_position = at
	return d


func _ready() -> void:
	_rng.randomize()
	set_physics_process(false)


# ------------------------------------------------------------------ adding pieces
## Cuts `region` of `texture` into small irregular chunks (only where it isn't transparent) and
## throws them out from the sprite's place, mostly along `direction`.
func chunks(texture: Texture2D, region: Rect2, centre: Vector2, direction: Vector2, force := 1.0, height := 5.0) -> void:
	var img := _image_of(texture)
	var y := 0
	while y < int(region.size.y):
		var h := _rng.randi_range(2, 4)
		var x := 0
		while x < int(region.size.x):
			var w := _rng.randi_range(2, 5)
			var cell := Rect2i(int(region.position.x) + x, int(region.position.y) + y, w, h)
			cell = cell.intersection(Rect2i(region))
			if _opaque(img, cell) >= 3:
				var offset := Vector2(x + cell.size.x * 0.5, y + cell.size.y * 0.5) - region.size * 0.5
				var dir := _spray(direction, offset, 0.7)
				_pieces.append(_piece(centre + offset, dir * _rng.randf_range(35.0, 130.0) * force,
					height + _rng.randf_range(0.0, 4.0), _rng.randf_range(30.0, 110.0) * force))
				_pieces[-1].region = Rect2(cell)
				_pieces[-1].texture = texture
			x += w
		y += h
	_wake()


## `count` coloured bits (glass, paper, leaves, dirt, drops). `size` is the size range in pixels,
## `flutter` makes them float down slowly and sway (paper, leaves), `liquid` makes them flat stains
## where they land, `spread` how far from `direction` they fly (radians, 3 = all around).
func bits(colours: PackedColorArray, count: int, centre: Vector2, direction: Vector2, speed := Vector2(40, 140),
		size := Vector2(1, 3), flutter := 0.0, liquid := false, spread := 0.9, height := 6.0, up := Vector2(30, 100)) -> void:
	for i in count:
		var dir := _spray(direction, Vector2.ZERO, spread)
		var p := _piece(centre + Vector2(_rng.randf_range(-3, 3), _rng.randf_range(-3, 3)),
			dir * _rng.randf_range(speed.x, speed.y), height + _rng.randf_range(0.0, 4.0), _rng.randf_range(up.x, up.y))
		var s := _rng.randf_range(size.x, size.y)
		p.size = Vector2(maxf(1.0, roundf(s)), maxf(1.0, roundf(s * _rng.randf_range(0.5, 1.0))))
		p.colour = colours[_rng.randi() % colours.size()]
		p.flutter = flutter * _rng.randf_range(0.7, 1.3)
		p.liquid = liquid
		if liquid:
			p.spin = 0.0
		_pieces.append(p)
	_wake()


## A puddle that spreads out to `radius` over `time` seconds and stays.
func puddle(centre: Vector2, radius: float, colour: Color, time := 1.2) -> void:
	var blobs: Array[Vector3] = []
	for i in 6:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(0.2, 0.6) * radius
		blobs.append(Vector3(cos(a) * r, sin(a) * r, _rng.randf_range(0.45, 0.8) * radius))
	_puddles.append({"pos": centre - global_position, "t": 0.0, "time": time, "blobs": blobs, "colour": colour})
	_wake()


## `count` fish that land on the floor and flop about for a few seconds, then lie still.
func fish(count: int, centre: Vector2, direction: Vector2) -> void:
	var colours := PackedColorArray([Color(0.98, 0.55, 0.15), Color(1.0, 0.7, 0.25), Color(0.9, 0.4, 0.12)])
	for i in count:
		var p := _piece(centre, _spray(direction, Vector2.ZERO, 1.2) * _rng.randf_range(40.0, 110.0), 6.0,
			_rng.randf_range(50.0, 90.0))
		p.size = Vector2(3, 2)
		p.colour = colours[i % colours.size()]
		p.flop = _rng.randf_range(3.5, 6.0)
		_pieces.append(p)
	_wake()


# ------------------------------------------------------------------ extras
## A puff of dust that rolls out and fades. `life`: how long the slowest puffs last (s).
static func dust(from: Node, at: Vector2, direction := Vector2.ZERO, amount := 8, colour := Color(0.78, 0.76, 0.72, 0.5),
		life := 0.7) -> void:
	var puff := Dust.new()
	puff._life = life
	puff.setup(direction, amount, colour)
	puff.z_index = 18
	from.get_tree().current_scene.add_child(puff)
	puff.global_position = at


## Bright sparks spraying out along `normal` (the gun's spark burst).
static func sparks(from: Node, at: Vector2, normal: Vector2) -> void:
	var s := GunFx.Sparks.new()
	s.setup(normal, false)
	s.z_index = 20
	s.material = GunFx.glow()
	from.get_tree().current_scene.add_child(s)
	s.global_position = at


## A light that sputters for `time` seconds and goes out. With `crackle` it throws sparks now and then.
static func flicker(from: Node, at: Vector2, colour: Color, time := 2.0, crackle := true) -> void:
	var f := Flicker.new()
	f.setup(colour, time, crackle)
	from.get_tree().current_scene.add_child(f)
	f.global_position = at


## A fireball `radius` px across at its biggest: a white-hot core, fire that rolls out and turns to
## smoke, embers, and a light that lights up the room.
static func fireball(from: Node, at: Vector2, radius: float) -> void:
	var f := Fireball.new()
	f.setup(radius)
	f.z_index = 21
	f.material = GunFx.glow()
	from.get_tree().current_scene.add_child(f)
	f.global_position = at
	var smoke := Dust.new()
	smoke._life = 1.8
	smoke.setup(Vector2.ZERO, 22, Color(0.16, 0.15, 0.15, 0.55))
	for p in smoke._puffs:
		p.vel *= 2.2
		p.r += 3.0
	smoke.z_index = 19
	from.get_tree().current_scene.add_child(smoke)
	smoke.global_position = at
	GunFx.flash(from.get_tree().current_scene, at, Color(1.0, 0.62, 0.25), 2.4, 0.5, 0.45)


## Whatever `region` of `texture` shows flies off along `direction`, spinning, bouncing off the
## walls and hissing out a white cloud, then lies still where it ends up (a burst extinguisher).
static func spinner(from: Node, mat: Material, texture: Texture2D, region: Rect2, at: Vector2, direction: Vector2,
		time := 1.6) -> Node2D:
	var s := Spinner.new()
	s.material = mat
	if mat:
		s.add_to_group(TwoWorlds.GROUP)
	s.setup(texture, region, direction, time)
	s.z_index = 2
	from.get_tree().current_scene.add_child(s)
	s.global_position = at
	return s


## A looping sound (audio/sfx/<sound>.ogg) on `parent`, heard up to `distance` px, on the SFX bus.
## Starts playing unless `autoplay` is false. Null if there's no such sound.
static func loop_sound(parent: Node, sound: String, volume_db: float, distance: float, autoplay := true) -> AudioStreamPlayer2D:
	var path := "res://audio/sfx/%s.ogg" % sound
	if not ResourceLoader.exists(path):
		return null
	var stream := load(path) as AudioStreamOggVorbis
	if stream == null:
		return null
	stream.loop = true
	var p := AudioStreamPlayer2D.new()
	p.name = "LoopSound"
	p.stream = stream
	p.bus = "SFX"
	p.volume_db = volume_db
	p.max_distance = distance
	p.attenuation = 1.4
	parent.add_child(p)
	if autoplay:
		p.play()
	return p


# ------------------------------------------------------------------ simulation
func _piece(pos: Vector2, vel: Vector2, h: float, vh: float) -> Dictionary:
	return {"pos": pos - global_position, "vel": vel, "h": h, "vh": vh,
		"rot": _rng.randf() * TAU, "spin": _rng.randf_range(-16.0, 16.0),
		"bounce": _rng.randf_range(0.25, 0.45), "flutter": 0.0, "liquid": false,
		"size": Vector2.ONE, "colour": Color.WHITE, "region": Rect2(), "texture": null,
		"phase": _rng.randf() * TAU, "rest": false, "flop": 0.0}


func _spray(direction: Vector2, offset: Vector2, spread: float) -> Vector2:
	var base := direction.normalized() if direction != Vector2.ZERO else Vector2.RIGHT.rotated(_rng.randf() * TAU)
	if offset.length() > 0.5:
		base = (base * 1.4 + offset.normalized()).normalized()  # pieces fly away from the middle too
	return base.rotated(_rng.randfn(0.0, spread))


func _wake() -> void:
	set_physics_process(true)
	queue_redraw()


func _physics_process(delta: float) -> void:
	var space := get_world_2d().direct_space_state
	var moving := false
	for p in _pieces:
		if p.rest:
			if p.flop <= 0.0:
				continue
			# a fish on the floor: a flop now and then, weaker as it tires
			p.flop -= delta
			moving = true
			if _rng.randf() < delta * 3.0:
				p.rest = false
				p.vh = _rng.randf_range(30.0, 60.0) * clampf(p.flop / 3.0, 0.4, 1.0)
				p.vel = Vector2.RIGHT.rotated(_rng.randf() * TAU) * _rng.randf_range(8.0, 30.0)
				p.spin = _rng.randf_range(-14.0, 14.0)
			continue
		moving = true
		var flutter: float = p.flutter
		# height: gravity, or a slow swaying fall for paper and leaves
		p.vh -= GRAVITY * delta * (0.25 if flutter > 0.0 else 1.0)
		if flutter > 0.0:
			p.vh = maxf(p.vh, -18.0)
		p.h += p.vh * delta
		var step: Vector2 = p.vel * delta
		if flutter > 0.0 and p.h > 0.0:
			p.phase += delta * 7.0
			step += p.vel.orthogonal().normalized() * sin(p.phase) * flutter * delta
		# walls: bounce off
		if step.length_squared() > 0.0001:
			var from: Vector2 = global_position + p.pos
			var query := PhysicsRayQueryParameters2D.create(from, from + step, WALL_MASK)
			var hit := space.intersect_ray(query)
			if not hit.is_empty():
				p.pos = hit.position - global_position + hit.normal * 0.8
				p.vel = (p.vel.bounce(hit.normal) if (hit.normal as Vector2).is_normalized() else -p.vel) * 0.35
				p.spin *= -0.5
				step = Vector2.ZERO
		p.pos += step
		p.rot += p.spin * delta
		if p.h > 0.0:
			p.vel *= pow(0.5 if flutter <= 0.0 else 0.08, delta)
			continue
		# on the floor
		p.h = 0.0
		if p.liquid:
			p.rest = true
			p.colour.a *= 0.85
			continue
		if p.vh < -35.0 and flutter <= 0.0:
			p.vh = -p.vh * p.bounce
			p.vel *= 0.6
			p.spin *= 0.6
		else:
			p.vh = 0.0
			p.vel *= pow(FLOOR_FRICTION if flutter <= 0.0 else 0.0001, delta)
			p.spin *= pow(0.02, delta)
			if p.vel.length() < 3.0:
				p.rest = true
				p.rot = snappedf(p.rot, PI / 2.0) if p.texture else p.rot
	for pd in _puddles:
		if pd.t < pd.time:
			pd.t = minf(pd.time, pd.t + delta)
			moving = true
	queue_redraw()
	if not moving:
		set_physics_process(false)


func _draw() -> void:
	for pd in _puddles:
		var k: float = ease(pd.t / pd.time, 0.4)
		for b in pd.blobs:
			draw_circle((pd.pos + Vector2(b.x, b.y) * k).round(), maxf(1.0, b.z * k), pd.colour)
	# shadows under the pieces in the air
	for p in _pieces:
		if p.h > 1.0:
			draw_set_transform(p.pos.round())
			draw_rect(Rect2(-1, 0, 2, 1), Color(0, 0, 0, 0.3))
	for p in _pieces:
		var at: Vector2 = (p.pos + Vector2(0.0, -p.h * DRAW_LIFT)).round()
		draw_set_transform(at, p.rot)
		if p.texture:
			var s: Vector2 = p.region.size
			draw_texture_rect_region(p.texture, Rect2(-s * 0.5, s), p.region)
		else:
			draw_rect(Rect2(-p.size * 0.5, p.size), p.colour)
	draw_set_transform(Vector2.ZERO)


# ------------------------------------------------------------------ helpers
static func _image_of(texture: Texture2D) -> Image:
	var source := texture
	if texture is CanvasTexture:
		source = (texture as CanvasTexture).diffuse_texture
	if source == null:
		return null
	var key := source.get_rid()
	if not _images.has(key):
		var img := source.get_image()
		if img and img.is_compressed():
			img.decompress()
		_images[key] = img
	return _images[key]


static func _opaque(img: Image, cell: Rect2i) -> int:
	if img == null:
		return cell.get_area()
	var n := 0
	for y in range(cell.position.y, cell.end.y):
		for x in range(cell.position.x, cell.end.x):
			if x < img.get_width() and y < img.get_height() and img.get_pixel(x, y).a > 0.5:
				n += 1
	return n


## Dust rolling out from a break: soft grey puffs that grow and fade.
class Dust extends Node2D:
	var _puffs: Array[Dictionary] = []
	var _age := 0.0
	var _life := 0.7
	var _colour := Color.WHITE

	func setup(direction: Vector2, amount: int, colour: Color) -> void:
		_colour = colour
		for i in amount:
			var dir := (direction.normalized() * 0.6 + Vector2.RIGHT.rotated(randf() * TAU)).normalized()
			_puffs.append({"pos": Vector2(randf_range(-3, 3), randf_range(-3, 3)), "vel": dir * randf_range(12.0, 45.0),
				"r": randf_range(1.5, 3.5), "grow": randf_range(4.0, 9.0), "life": randf_range(0.5, 1.0) * _life})

	func _process(delta: float) -> void:
		_age += delta
		if _age >= _life:
			queue_free()
			return
		for p in _puffs:
			p.pos += p.vel * delta
			p.vel *= pow(0.05, delta)
			p.r += p.grow * delta
		queue_redraw()

	func _draw() -> void:
		for p in _puffs:
			var t: float = _age / p.life
			if t < 1.0:
				var c := _colour
				c.a *= 1.0 - t
				draw_circle(p.pos.round(), p.r, c)


## A broken light or screen: the light sputters on and off, then dies. Sparks now and then.
class Flicker extends PointLight2D:
	var _time := 2.0
	var _age := 0.0
	var _next := 0.0
	var _crackle := true
	var _base := 0.9

	func setup(colour: Color, time: float, crackle: bool) -> void:
		_time = time
		_crackle = crackle
		color = colour
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
		var tex := GradientTexture2D.new()
		tex.gradient = g
		tex.width = 96
		tex.height = 96
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		texture = tex
		texture_scale = 1.2
		energy = _base
		height = 20.0

	func _process(delta: float) -> void:
		_age += delta
		if _age >= _time:
			queue_free()
			return
		var fade := 1.0 - _age / _time
		# mostly off, with bright stutters that get rarer as it dies
		energy = (_base * randf_range(0.6, 1.4) if randf() < 0.25 + 0.5 * fade else 0.0) * fade
		_next -= delta
		if _crackle and _next <= 0.0:
			_next = randf_range(0.15, 0.6) / maxf(fade, 0.3)
			Debris.sparks(self, global_position, Vector2.UP.rotated(randf_range(-1.2, 1.2)))


## An explosion: a white flash, fire puffs that roll out, grow and darken, and embers flying out.
class Fireball extends Node2D:
	var _puffs: Array[Dictionary] = []
	var _embers: Array[Dictionary] = []
	var _age := 0.0
	var _radius := 40.0

	func setup(radius: float) -> void:
		_radius = radius
		for i in 26:
			var dir := Vector2.RIGHT.rotated(randf() * TAU)
			_puffs.append({"pos": dir * randf_range(0.0, 4.0), "vel": dir * randf_range(0.6, 1.6) * radius * 1.6,
				"r": randf_range(3.0, 6.0), "grow": randf_range(10.0, 22.0), "life": randf_range(0.35, 0.7)})
		for i in 30:
			var dir := Vector2.RIGHT.rotated(randf() * TAU)
			_embers.append({"pos": Vector2.ZERO, "vel": dir * randf_range(80.0, 260.0), "life": randf_range(0.3, 0.9)})

	func _process(delta: float) -> void:
		_age += delta
		if _age > 1.0:
			queue_free()
			return
		for p in _puffs:
			p.pos += p.vel * delta
			p.vel *= pow(0.004, delta)
			p.r += p.grow * delta
		for e in _embers:
			e.pos += e.vel * delta
			e.vel *= pow(0.05, delta)
		queue_redraw()

	func _draw() -> void:
		if _age < 0.08:
			draw_circle(Vector2.ZERO, _radius * (0.4 + _age * 6.0), Color(1.0, 0.98, 0.85, 1.0 - _age * 8.0))
		for p in _puffs:
			var t: float = _age / p.life
			if t >= 1.0:
				continue
			var col := Color(1.0, 0.9, 0.5).lerp(Color(1.0, 0.45, 0.1), clampf(t * 1.6, 0.0, 1.0))
			col = col.lerp(Color(0.35, 0.12, 0.05), clampf(t * 1.6 - 0.6, 0.0, 1.0))
			col.a = 1.0 - t * t
			draw_circle(p.pos.round(), p.r, col)
		for e in _embers:
			var t: float = _age / e.life
			if t < 1.0:
				draw_rect(Rect2(e.pos.round(), Vector2.ONE * (2.0 if t < 0.4 else 1.0)), Color(1.0, 0.75, 0.3, 1.0 - t))


## A burst extinguisher: flies off spinning, bounces off the walls, hisses a white cloud out
## behind it, slows down and then lies where it stopped.
class Spinner extends Node2D:
	const WALL_MASK := 1
	var _texture: Texture2D
	var _region: Rect2
	var _vel := Vector2.ZERO
	var _spin := 0.0
	var _age := 0.0
	var _time := 1.6
	var _puff_t := 0.0
	var _hiss: AudioStreamPlayer2D

	func _ready() -> void:
		# the jet hisses while it pushes, fading out with it
		_hiss = Debris.loop_sound(self, "obj_extinguisher_hiss_loop", 0.0, 500.0)

	func setup(texture: Texture2D, region: Rect2, direction: Vector2, time: float) -> void:
		_texture = texture
		_region = region
		_time = time
		_vel = direction.normalized().rotated(randf_range(-0.6, 0.6)) * randf_range(150.0, 210.0)
		_spin = randf_range(14.0, 22.0) * (1.0 if randf() < 0.5 else -1.0)

	func _physics_process(delta: float) -> void:
		_age += delta
		if _age > _time + 0.6:
			set_physics_process(false)
			if _hiss:
				_hiss.stop()
			return
		var thrust := clampf(1.0 - _age / _time, 0.0, 1.0)
		if _hiss:
			_hiss.volume_db = linear_to_db(maxf(0.001, sqrt(thrust)))
			_hiss.pitch_scale = 0.85 + 0.25 * thrust
		# the jet keeps pushing it the way it's pointing, so it zigzags about
		_vel += Vector2.RIGHT.rotated(rotation) * 260.0 * thrust * delta
		_vel *= pow(0.25 if thrust > 0.0 else 0.02, delta)
		_spin *= pow(0.5 if thrust > 0.0 else 0.03, delta)
		var step := _vel * delta
		var space := get_world_2d().direct_space_state
		var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(global_position, global_position + step * 1.5, WALL_MASK))
		if not hit.is_empty():
			if _vel.length() > 30.0:
				var sfx := get_node_or_null("/root/Sfx")
				if sfx:
					sfx.play("obj_hit_metal", global_position, linear_to_db(clampf(_vel.length() / 200.0, 0.25, 1.0)))
			_vel = (_vel.bounce(hit.normal) if (hit.normal as Vector2).is_normalized() else -_vel) * 0.6
			_spin = -_spin
			step = Vector2.ZERO
		global_position += step
		rotation += _spin * delta
		_puff_t -= delta
		if thrust > 0.0 and _puff_t <= 0.0:
			_puff_t = 0.035
			Debris.dust(self, global_position - Vector2.RIGHT.rotated(rotation) * 5.0, -Vector2.RIGHT.rotated(rotation), 3,
				Color(0.96, 0.97, 1.0, 0.6), 1.3)

	func _draw() -> void:
		draw_texture_rect_region(_texture, Rect2(-_region.size * 0.5, _region.size), _region)
