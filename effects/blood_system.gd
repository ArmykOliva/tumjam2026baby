class_name BloodSystem
extends Node2D
## Procedural blood. Honey in the delusion, red blood in the real world: the stains and droplets use
## the "blood" category material, so TwoWorlds colours them like everything else.
##
## - Droplets fly from a hit in an arc, land and leave pixel stains for the rest of the run.
##   They stop at walls.
## - Pools grow under whoever dies.
## - Anything in the "leaves_footprints" group (the player is added automatically) leaves bloody
##   footprints for a few steps after walking through blood.
## - Juice on hits: white flash, screen shake, a tiny freeze-frame.
##
## Put one in the level (above the floor layers, below the walls) and use it from anywhere:
##     BloodSystem.find(self).splatter(position, direction)
##     BloodSystem.find(self).death(position, direction)
## Bullets call hit() for everything in the "bleeds" group (the player is added automatically).
##
## Test keys (debug builds only): F5 = a hit at the mouse, spraying away from the player.
## F6 = a death at the mouse.

const GROUP := "blood_system"
const BLEEDS := "bleeds"
const FOOTPRINTS := "leaves_footprints"
const WALL_MASK := 1  # collision layer 1: walls. Droplets stop there.

@export var blood_material: Material
## F5 / F6 test keys in debug builds.
@export var debug_keys := true
## How far (px) the stain canvas reaches past the floor tiles.
@export var margin := 48
## Stain colours, dark to bright. Drawn red; the delusion turns them into honey.
@export var colours: PackedColorArray = [Color8(96, 6, 8), Color8(136, 12, 14), Color8(176, 26, 24), Color8(206, 46, 40)]

@export_group("Amounts")
@export var droplets_per_hit := 16
@export var droplets_per_death := 42
@export var droplet_speed := Vector2(50, 230)
@export var pool_radius := 9.0
@export var pool_time := 2.5
## Under a body that stays on the floor: a bigger pool that keeps spreading, and drips around it.
@export var body_pool_radius := 16.0
@export var body_pool_time := 7.0
@export var drip_time := 5.0
## Bloody footprints after walking through blood: how many prints, fading out one by one.
@export var footprint_steps := 10
## Distance from one print to the next (left, right, left...), in px.
@export var footprint_stride := 12.0
## How far each print is from the walking line, to its side (px).
@export var footprint_spread := 4.0

@export_group("Juice")
@export var screen_shake_enabled := true
@export var shake_on_hit := 2.5
@export var shake_on_death := 6.0
@export var hit_stop_on_hit := 0.025
@export var hit_stop_on_death := 0.08
@export var flash_time := 0.08

var _img: Image
var _tex: ImageTexture
var _canvas: Sprite2D
var _drops_node: Node2D
var _origin := Vector2.ZERO
var _dirty := false
var _drops: Array[Dictionary] = []
var _pools: Array[Dictionary] = []
var _drips: Array[Dictionary] = []
var _feet := {}
var _shake := 0.0
var _stopped_until := 0.0
var _last_hit_dir := {}  # instance id -> direction of the last hit, for the death splatter
var _rng := RandomNumberGenerator.new()


static func find(from: Node) -> BloodSystem:
	return from.get_tree().get_first_node_in_group(GROUP) as BloodSystem


func _ready() -> void:
	add_to_group(GROUP)
	_rng.randomize()
	_make_canvas()
	get_tree().node_added.connect(_on_node_added)
	for node in get_tree().root.find_children("*", "CharacterBody2D", true, false):
		_on_node_added(node)


# ------------------------------------------------------------------ public API
## Spray from a hit: droplets fly along `direction` (the way the bullet travelled).
func splatter(pos: Vector2, direction: Vector2, amount := 1.0) -> void:
	var dir := direction.normalized() if direction != Vector2.ZERO else Vector2.RIGHT.rotated(_rng.randf() * TAU)
	_stamp_blob(pos, 2.0 + amount, _colour(1))
	var count := int(droplets_per_hit * amount)
	for i in count:
		var back := i < count / 6.0  # a few fly back toward the shooter
		var angle := _rng.randfn(0.0, 0.32) + (PI if back else 0.0)
		var speed := _rng.randf_range(droplet_speed.x, droplet_speed.y) * (0.5 if back else 1.0) * sqrt(amount)
		_spawn_drop(pos, dir.rotated(angle) * speed)


## Everything at once for a death: a splatter in the hit direction, a ring burst and a growing pool.
func death(pos: Vector2, direction := Vector2.ZERO, amount := 1.0) -> void:
	if direction != Vector2.ZERO:
		splatter(pos, direction, amount * 1.6)
	for i in int(droplets_per_death * amount):
		var dir := Vector2.RIGHT.rotated(_rng.randf() * TAU)
		_spawn_drop(pos, dir * _rng.randf_range(droplet_speed.x * 0.4, droplet_speed.y * 0.7))
	pool(pos, pool_radius * sqrt(amount))
	shake(shake_on_death)
	hit_stop(hit_stop_on_death)


## A pool that spreads out under something over `time` seconds (default `pool_time`).
func pool(pos: Vector2, radius := -1.0, time := -1.0) -> void:
	_pools.append({"pos": pos, "r": 0.0, "max": radius if radius > 0.0 else pool_radius,
		"time": time if time > 0.0 else pool_time, "phase": _rng.randf() * 100.0})


## A body on the floor: a big pool that keeps spreading, and drips around it for `drip_time` seconds.
func body_pool(pos: Vector2) -> void:
	pool(pos, body_pool_radius, body_pool_time)
	_drips.append({"pos": pos, "left": drip_time, "wait": 0.0})


## The direction of the last hit on something that bleeds (zero if it was never hit).
func last_hit_direction(body: Node) -> Vector2:
	return _last_hit_dir.get(body.get_instance_id(), Vector2.ZERO)


## Called by bullets (and anything else that hits). Only things that bleed react.
func hit(body: Node, pos: Vector2, direction: Vector2, damage := 1) -> void:
	if not bleeds(body):
		return
	_last_hit_dir[body.get_instance_id()] = direction
	splatter(pos, direction, clampf(0.7 + 0.3 * damage, 0.7, 2.5))
	flash(body)
	shake(shake_on_hit)
	hit_stop(hit_stop_on_hit)


func bleeds(body: Node) -> bool:
	return body != null and body.is_in_group(BLEEDS)


func _unhandled_input(event: InputEvent) -> void:
	if not (debug_keys and OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode != KEY_F5 and event.keycode != KEY_F6:
		return
	var pos := get_global_mouse_position()
	var player := get_tree().get_first_node_in_group(FOOTPRINTS) as Node2D
	var dir := (pos - player.global_position) if player else Vector2.ZERO
	if event.keycode == KEY_F5:
		splatter(pos, dir)
		shake(shake_on_hit)
		hit_stop(hit_stop_on_hit)
	else:
		death(pos, dir)


## White hit flash on a node (and everything under it).
func flash(node: Node) -> void:
	var item := node as CanvasItem
	if item == null:
		return
	item.modulate = Color(4, 4, 4, item.modulate.a)
	var t := item.create_tween()
	t.tween_property(item, "modulate", Color(1, 1, 1, item.modulate.a), flash_time)


func shake(strength: float) -> void:
	if screen_shake_enabled and GameManager.screen_shake:
		_shake = maxf(_shake, strength)


## Freeze the game for a moment. Short and sweet: keep it under 0.1 s.
func hit_stop(duration: float) -> void:
	if duration <= 0.0:
		return
	var now := Time.get_ticks_msec() / 1000.0
	_stopped_until = maxf(_stopped_until, now + duration)
	Engine.time_scale = 0.05


## How much blood is under a point (0..1). Used for footprints; handy for sound too.
func blood_at(pos: Vector2) -> float:
	var p := Vector2i((pos - _origin).floor())
	if p.x < 0 or p.y < 0 or p.x >= _img.get_width() or p.y >= _img.get_height():
		return 0.0
	return _img.get_pixelv(p).a


# ------------------------------------------------------------------ setup
func _make_canvas() -> void:
	# Cover every layer called "Floor" in the level, including the ones inside room scenes.
	var rect := Rect2()
	for node in get_parent().find_children("Floor", "TileMapLayer", true, false):
		var floor_layer := node as TileMapLayer
		var used := floor_layer.get_used_rect()
		if not used.has_area():
			continue
		var tile := Vector2(floor_layer.tile_set.tile_size)
		var r := Rect2(floor_layer.global_position + Vector2(used.position) * tile, Vector2(used.size) * tile)
		rect = r if not rect.has_area() else rect.merge(r)
	if not rect.has_area():
		rect = Rect2(Vector2.ZERO, Vector2(640, 360))
	rect = rect.grow(margin)
	_origin = rect.position.floor()
	_img = Image.create(int(rect.size.x), int(rect.size.y), false, Image.FORMAT_RGBA8)
	_tex = ImageTexture.create_from_image(_img)

	_canvas = Sprite2D.new()
	_canvas.name = "Stains"
	_canvas.texture = _tex
	_canvas.centered = false
	_canvas.global_position = _origin
	_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_canvas.material = blood_material
	_canvas.add_to_group("two_worlds")
	add_child(_canvas)

	_drops_node = Node2D.new()
	_drops_node.name = "Droplets"
	_drops_node.z_index = 50
	_drops_node.material = blood_material
	_drops_node.add_to_group("two_worlds")
	_drops_node.draw.connect(_draw_drops)
	add_child(_drops_node)


func _on_node_added(node: Node) -> void:
	# Daniel's player and enemies bleed without changing his scenes.
	if node is PlayerController:
		node.add_to_group(BLEEDS)
		node.add_to_group(FOOTPRINTS)
	elif node is Enemy:
		node.add_to_group(BLEEDS)
	if node is PlayerController or node is Enemy:
		node.tree_exiting.connect(_on_character_leaving.bind(node))


## Someone who died (Daniel's die() frees the node) leaves a death splatter, and a pool that keeps
## spreading under the body (CharacterLook leaves the body itself on the floor).
func _on_character_leaving(character: Node2D) -> void:
	var dead: bool = (character is Enemy and (character as Enemy).current_state == Enemy.State.DEAD) 		or (character is PlayerController and (character as PlayerController).is_dead)
	if dead:
		death(character.global_position, last_hit_direction(character))
		body_pool(character.global_position)
		# the body hits the floor in a splash (audio/sfx)
		Sfx.play("body_fall", character.global_position)
		Sfx.play("blood_splat", character.global_position, -2.0)
	_last_hit_dir.erase(character.get_instance_id())


# ------------------------------------------------------------------ simulation
func _spawn_drop(pos: Vector2, vel: Vector2) -> void:
	_drops.append({
		"pos": pos, "vel": vel,
		"h": _rng.randf_range(2.0, 7.0), "vh": _rng.randf_range(10.0, 70.0),
		"size": 1 if _rng.randf() < 0.7 else 2,
		"colour": _colour(),
	})


func _physics_process(delta: float) -> void:
	_update_drops(delta)
	_update_pools(delta)
	_update_drips(delta)
	_update_footprints()
	if _dirty:
		_tex.update(_img)
		_dirty = false
	_drops_node.queue_redraw()


func _update_drops(delta: float) -> void:
	var space := get_world_2d().direct_space_state
	var i := _drops.size() - 1
	while i >= 0:
		var d: Dictionary = _drops[i]
		var step: Vector2 = d.vel * delta
		var query := PhysicsRayQueryParameters2D.create(d.pos, d.pos + step, WALL_MASK)
		var wall := space.intersect_ray(query)
		if not wall.is_empty():
			# hit a wall: splash against it
			var at: Vector2 = wall.position - step.normalized() * 1.0
			_stamp_blob(at, d.size + 0.5, d.colour)
			_drops.remove_at(i)
			i -= 1
			continue
		d.pos += step
		d.vel *= pow(0.25, delta)  # air drag
		d.vh -= 260.0 * delta      # gravity on the height
		d.h += d.vh * delta
		if d.h <= 0.0:
			_land(d)
			_drops.remove_at(i)
		i -= 1


func _land(d: Dictionary) -> void:
	var speed: float = d.vel.length()
	if speed > 60.0:
		# fast drops smear into a short streak
		var back: Vector2 = -d.vel.normalized()
		var length := clampf(speed / 40.0, 1.0, 5.0)
		for s in int(length):
			_stamp_blob(d.pos + back * s, maxf(0.5, d.size - s * 0.4), d.colour)
	else:
		_stamp_blob(d.pos, d.size * 0.8, d.colour)


func _update_pools(delta: float) -> void:
	var i := _pools.size() - 1
	while i >= 0:
		var p: Dictionary = _pools[i]
		var grow: float = p.max / p.time * delta * (1.6 - p.r / p.max)  # fast first, then slower
		var r0: float = p.r
		p.r = minf(p.max, p.r + maxf(grow, 0.02))
		_stamp_ring(p.pos, r0, p.r, p.phase)
		if p.r >= p.max:
			_pools.remove_at(i)
		i -= 1


## Slow honey drips around bodies: small blobs, now and then a drop that rolls off a bit.
func _update_drips(delta: float) -> void:
	var i := _drips.size() - 1
	while i >= 0:
		var d: Dictionary = _drips[i]
		d.left -= delta
		d.wait -= delta
		if d.wait <= 0.0:
			d.wait = _rng.randf_range(0.08, 0.3) * (1.0 + 1.5 * (1.0 - d.left / drip_time))
			var at: Vector2 = d.pos + Vector2(_rng.randfn(0.0, 7.0), _rng.randfn(0.0, 7.0))
			_stamp_blob(at, _rng.randf_range(0.6, 1.8), _colour())
			if _rng.randf() < 0.25:
				_spawn_drop(at, Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(8.0, 30.0))
		if d.left <= 0.0:
			_drips.remove_at(i)
		i -= 1


## A shoe print, toe to the right (+x): 5 long, 3 across. Centred on (2, 1).
const PRINT_STRAIGHT: Array[String] = ["..XX.", "X.XXX", "X.XXX"]
## The same print walking diagonally, toe to the bottom right. Centred on (2, 2).
const PRINT_DIAGONAL: Array[String] = ["XX...", "XX...", "..XX.", "..XXX", "...XX"]


## Feet that stepped in blood leave prints for footprint_steps steps: left, right, left..., one
## every footprint_stride px, footprint_spread px to each side of the walking line, turned the way
## they walk, fading out step by step.
func _update_footprints() -> void:
	for node in get_tree().get_nodes_in_group(FOOTPRINTS):
		var body := node as Node2D
		if body == null:
			continue
		var pos := body.global_position
		var f: Dictionary = _feet.get(body, {"last": pos, "from": pos, "dist": 0.0, "left": 0, "side": 1.0})
		_feet[body] = f
		if blood_at(pos) > 0.5:
			if f.left <= 0:
				f.dist = footprint_stride * 0.5  # the first print comes half a stride on
				f.from = pos
			f.left = footprint_steps
		var moved := pos.distance_to(f.last)
		f.last = pos
		if moved < 0.01:
			continue
		if f.left <= 0:
			continue
		f.dist += moved
		if f.dist < footprint_stride:
			continue
		f.dist = fmod(f.dist, footprint_stride)
		# the way he walked since the last print, steadier than a single frame's
		var dir: Vector2 = (pos - f.from).normalized()
		f.from = pos
		if dir == Vector2.ZERO:
			continue
		f.side = -f.side
		var fade := float(f.left) / footprint_steps
		var c := _colour(1)
		c.a = clampf(0.3 + 0.7 * fade, 0.0, 1.0)
		_stamp_print(pos + dir.orthogonal() * footprint_spread * f.side, dir, f.side, c)
		f.left -= 1


## One shoe print at `at`, turned to the nearest of 8 directions (in 90-degree steps of the straight
## or the diagonal print, so the pixels stay clean). The other foot (side < 0) is mirrored.
func _stamp_print(at: Vector2, direction: Vector2, side: float, c: Color) -> void:
	var step := posmod(roundi(direction.angle() / (PI / 4.0)), 8)
	var diagonal := step % 2 == 1
	var shape: Array[String] = PRINT_DIAGONAL if diagonal else PRINT_STRAIGHT
	var centre := Vector2i(2, 2 if diagonal else 1)
	var turns := floori(step / 2.0)
	var origin := at.floor()
	for row in shape.size():
		for col in shape[row].length():
			if shape[row][col] != "X":
				continue
			var p := Vector2i(col, row) - centre
			if side < 0.0:
				p = Vector2i(p.y, p.x) if diagonal else Vector2i(p.x, -p.y)  # mirrored across the walking line
			for _t in turns:
				p = Vector2i(-p.y, p.x)
			_stamp_px(origin + Vector2(p), c)


func _process(delta: float) -> void:
	# freeze-frame runs on real time, so it ends even while the game is slowed
	if Engine.time_scale < 1.0 and Time.get_ticks_msec() / 1000.0 >= _stopped_until:
		Engine.time_scale = 1.0
	var cam := get_viewport().get_camera_2d()
	if cam:
		if _shake > 0.05:
			cam.offset = Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * _shake
			_shake *= pow(0.002, delta / maxf(Engine.time_scale, 0.05))
		elif cam.offset != Vector2.ZERO:
			cam.offset = Vector2.ZERO
			_shake = 0.0


# ------------------------------------------------------------------ drawing into the stain canvas
## "Less Brutal" option: magenta shades (#ff00e6 brightest) instead of red.
const MAGENTA_COLOURS: PackedColorArray = [
	Color8(96, 0, 87), Color8(136, 0, 123), Color8(190, 0, 172), Color8(255, 0, 230)
]

func _colour(index := -1) -> Color:
	if index < 0:
		index = _rng.randi_range(0, colours.size() - 1)
	if GameManager.less_brutal:
		return MAGENTA_COLOURS[clampi(index, 0, MAGENTA_COLOURS.size() - 1)]
	return colours[clampi(index, 0, colours.size() - 1)]


func _stamp_px(world: Vector2, c: Color) -> void:
	var p := Vector2i((world - _origin).floor())
	if p.x < 0 or p.y < 0 or p.x >= _img.get_width() or p.y >= _img.get_height():
		return
	var old := _img.get_pixelv(p)
	if old.a > 0.0 and c.a < 1.0:
		c = Color(c.r, c.g, c.b, maxf(old.a, c.a))
	_img.set_pixelv(p, c)
	_dirty = true


func _stamp_blob(world: Vector2, radius: float, c: Color) -> void:
	var r := int(ceil(radius))
	for y in range(-r, r + 1):
		for x in range(-r, r + 1):
			var d := Vector2(x, y).length()
			if d <= radius or (d <= radius + 0.8 and _rng.randf() < 0.35):  # ragged pixel edge
				_stamp_px(world + Vector2(x, y), c)


func _stamp_ring(centre: Vector2, r0: float, r1: float, phase: float) -> void:
	var r := int(ceil(r1 + 2.0))
	for y in range(-r, r + 1):
		for x in range(-r, r + 1):
			var v := Vector2(x, y)
			var wobble := 1.0 + 0.22 * sin(v.angle() * 3.0 + phase) + 0.12 * sin(v.angle() * 7.0 + phase * 2.0)
			var d := v.length() / wobble
			if d > r0 - 0.5 and d <= r1:
				_stamp_px(centre + v, _colour(0 if d < r1 * 0.6 else 1))


func _draw_drops() -> void:
	for d in _drops:
		var lift: float = d.h * 0.5  # higher drops are drawn a little up-screen, like an arc
		var s: float = d.size
		_drops_node.draw_rect(Rect2(d.pos - Vector2(s, s) * 0.5 - Vector2(0, lift), Vector2(s, s)), d.colour)
