class_name WindowGlass
extends StaticBody2D
## The pane in a window tile (wall tiles with the "destructible" custom data). A wall (layer 1) for
## walking, the pot and the blood, but bullets go through glass: the first one shatters it. The window
## tile goes, glass flies out along the shot and stays on the floor, and jagged bits stay in the frame.
## An outer window's empty frame still keeps everyone in; an inner one (a room on both sides) can
## be climbed through once it's broken. A punch or a slap breaks it too.
## Put one on every window tile, lying along the wall (rotate it 90 degrees on a vertical wall).
##
## Bullets call WindowGlass.through() every step and WindowGlass.lets_through() when they touch
## something (the hooks in Scripts/Bullet.gd). Window tiles without a WindowGlass shatter the same way.

const CUSTOM_DATA := "destructible"
## Glass in the real world: pale blue and white. The walls material turns it into the walls' colour
## in the delusion.
const GLASS := [Color(0.78, 0.9, 0.95), Color(0.92, 0.97, 1.0), Color(0.6, 0.78, 0.86), Color(1, 1, 1)]

static var _layers: Array[TileMapLayer] = []
static var _layers_scene := 0
static var _panes := {}   # tile position (Vector2i of the cell's top-left / 16) -> WindowGlass

var is_broken := false
## Jagged glass left in the frame: [side, size, offset] per shard.
var _teeth: Array[Vector3] = []


func _ready() -> void:
	add_to_group("glass")
	_panes[_key(global_position)] = self


func _exit_tree() -> void:
	if _panes.get(_key(global_position)) == self:
		_panes.erase(_key(global_position))


## A punch, a slap or anything else that does damage.
func take_damage(_damage: int) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var dir := player.global_position.direction_to(global_position) if player else Vector2.from_angle(rotation + PI / 2.0)
	shatter(dir)


## Breaks the pane: the tile goes and the glass flies along `direction`.
func shatter(direction: Vector2) -> void:
	if is_broken or not is_inside_tree():
		return
	is_broken = true
	var layer := _tile_layer_at(self, global_position)
	if layer:
		layer.erase_cell(layer.local_to_map(layer.to_local(global_position)))
	if _between_rooms():
		# a room on both sides: the empty frame can be climbed through
		var shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
		if shape:
			shape.set_deferred("disabled", true)
	_glass_burst(self, global_position, direction, rotation, material if material else (layer.material if layer else null))
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_teeth.clear()
	for side in [-1.0, 1.0]:
		for i in rng.randi_range(1, 3):
			_teeth.append(Vector3(side, rng.randf_range(1.5, 4.5), rng.randf_range(-2.0, 2.0)))
	queue_redraw()


## Floor (and no wall) on both sides of this window: it's between two rooms, not on the outside.
func _between_rooms() -> bool:
	var level := get_tree().current_scene if is_inside_tree() else null
	var floor_l := level.get_node_or_null("Floor") as TileMapLayer if level else null
	var walls := level.get_node_or_null("Walls") as TileMapLayer if level else null
	if floor_l == null:
		return false
	# cells as the level uses them (16 px from the origin); the Floor layer itself sits half a tile
	# up and left, so its own local_to_map would be off by one
	var cell := _key(global_position)
	# the pane lies along the wall: the rooms are across it
	var across := Vector2i(0, 1) if absf(sin(global_rotation)) < 0.5 else Vector2i(1, 0)
	for side in [across, -across]:
		var c: Vector2i = cell + side
		if floor_l.get_cell_source_id(c) < 0:
			return false
		if walls and walls.get_cell_source_id(c) >= 0:
			return false
	return true


func _draw() -> void:
	if not is_broken:
		return
	# the glass still stuck in the frame at both ends: thin jagged triangles
	for t in _teeth:
		var edge := Vector2(8.0 * t.x, t.z)
		var tip := Vector2(8.0 * t.x - t.y * t.x, t.z * 0.3)
		var c: Color = GLASS[int(absf(t.z * 7.0)) % GLASS.size()]
		c.a = 0.85
		draw_colored_polygon(PackedVector2Array([edge + Vector2(0, -1.2), edge + Vector2(0, 1.2), tip]), c)


# ------------------------------------------------------------------ the bullet hooks
## Called by Bullet every physics step with its ray query and what the ray hit. Glass in the way
## shatters and the bullet flies on: returns what the ray hits after the glass (or nothing).
## Window tiles without collision that the bullet crosses on the way shatter too.
static func through(bullet: Node2D, query: PhysicsRayQueryParameters2D, hit: Dictionary) -> Dictionary:
	var start := query.from
	var end := query.to
	var direction := (end - start).normalized()
	var space := bullet.get_world_2d().direct_space_state
	for i in 6:
		if hit.is_empty():
			break
		var collider: Object = hit.collider
		if collider is WindowGlass:
			(collider as WindowGlass).shatter(direction)
			var exclude := query.exclude
			exclude.append(hit.rid)
			query.exclude = exclude
		elif collider is TileMapLayer and _is_glass_at(collider as TileMapLayer, hit.position + direction * 2.0):
			_shatter_tile(collider as TileMapLayer, hit.position + direction * 2.0, direction)
			query.from = hit.position + direction * 10.0  # past the 6 px band
			if (end - query.from).dot(direction) <= 0.0:
				hit = {}
				break
		else:
			break
		hit = space.intersect_ray(query)
	var stop: Vector2 = hit.position if not hit.is_empty() else end
	_cross_tiles(bullet, start, stop, direction)
	return hit


## Called by Bullet when its area touches a body: true for glass, which the bullet passes through
## (and breaks, if it's still whole).
static func lets_through(bullet: Node2D, body: Node) -> bool:
	if not body is WindowGlass:
		return false
	var dir: Vector2 = bullet.get("direction") if bullet.get("direction") is Vector2 else Vector2.RIGHT
	(body as WindowGlass).shatter(dir)
	return true


# ------------------------------------------------------------------ window tiles
static func _key(at: Vector2) -> Vector2i:
	return Vector2i((at / 16.0).floor())


static func _glass_layers(from: Node) -> Array[TileMapLayer]:
	var scene := from.get_tree().current_scene
	if scene == null:
		return []
	if scene.get_instance_id() != _layers_scene:
		_layers_scene = scene.get_instance_id()
		_layers.clear()
		for node in scene.find_children("*", "TileMapLayer", true, false):
			var layer := node as TileMapLayer
			if layer.tile_set and layer.tile_set.get_custom_data_layer_by_name(CUSTOM_DATA) >= 0:
				_layers.append(layer)
	return _layers.filter(func(l: TileMapLayer) -> bool: return is_instance_valid(l))


static func _tile_layer_at(from: Node, at: Vector2) -> TileMapLayer:
	for layer in _glass_layers(from):
		var data := layer.get_cell_tile_data(layer.local_to_map(layer.to_local(at)))
		if data and data.get_custom_data(CUSTOM_DATA):
			return layer
	return null


## Is there unbroken glass at this point? Only the 6 px band through the middle of the tile counts.
static func _is_glass_at(layer: TileMapLayer, at: Vector2) -> bool:
	var local := layer.to_local(at)
	var cell := layer.local_to_map(local)
	var data := layer.get_cell_tile_data(cell)
	if data == null or not data.get_custom_data(CUSTOM_DATA):
		return false
	var size := Vector2(layer.tile_set.tile_size)
	var in_tile := local - layer.map_to_local(cell) + size * 0.5
	var horizontal := data.get_terrain_peering_bit(TileSet.CELL_NEIGHBOR_RIGHT_SIDE) != -1 \
		or data.get_terrain_peering_bit(TileSet.CELL_NEIGHBOR_LEFT_SIDE) != -1
	var across := in_tile.y if horizontal else in_tile.x
	return across >= size.y * 0.5 - 4.0 and across <= size.y * 0.5 + 4.0


## Window tiles with no collision along a bullet's path.
static func _cross_tiles(bullet: Node2D, from: Vector2, to: Vector2, direction: Vector2) -> void:
	var length := from.distance_to(to)
	if length < 0.01:
		return
	for layer in _glass_layers(bullet):
		var d := 0.0
		while d <= length:
			var p := from + direction * d
			if _is_glass_at(layer, p):
				_shatter_tile(layer, p, direction)
			d += 2.0


static func _shatter_tile(layer: TileMapLayer, at: Vector2, direction: Vector2) -> void:
	var cell := layer.local_to_map(layer.to_local(at))
	var centre := layer.to_global(layer.map_to_local(cell))
	var pane := _panes.get(_key(centre)) as WindowGlass
	if pane and is_instance_valid(pane):
		pane.shatter(direction)
		return
	var data := layer.get_cell_tile_data(cell)
	var horizontal := data != null and data.get_terrain_peering_bit(TileSet.CELL_NEIGHBOR_RIGHT_SIDE) != -1
	layer.erase_cell(cell)
	# no pane object on it: leave one behind for the jagged glass in the frame (no collision)
	var remains := WindowGlass.new()
	remains.collision_layer = 0
	remains.material = layer.material
	layer.add_child(remains)
	remains.global_position = centre
	remains.rotation = 0.0 if horizontal else PI / 2.0
	remains.shatter(direction)


## The glass flying out: shards along the shot (some back towards it), a glint of light, a jolt.
static func _glass_burst(from: Node2D, at: Vector2, direction: Vector2, pane_rotation: float, mat: Material) -> void:
	var dir := direction.normalized() if direction != Vector2.ZERO else Vector2.from_angle(pane_rotation + PI / 2.0)
	var debris := Debris.spawn(from, mat, at)
	var colours := PackedColorArray(GLASS)
	var along := Vector2.from_angle(pane_rotation)
	# shards come from along the whole pane, most of them fly on with the bullet
	for i in 3:
		var spot := at + along * randf_range(-6.0, 6.0)
		debris.bits(colours, 6, spot, dir, Vector2(40, 170), Vector2(1, 3), 0.0, false, 0.7, 8.0, Vector2(20, 90))
	debris.bits(colours, 5, at, -dir, Vector2(20, 70), Vector2(1, 2), 0.0, false, 0.8, 8.0, Vector2(20, 60))
	GunFx.flash(from.get_tree().current_scene, at, Color(0.8, 0.92, 1.0), 0.7, 0.2, 0.1)
	var sfx := from.get_node_or_null("/root/Sfx")
	if sfx:
		sfx.play("window_shatter", at)
	var blood := BloodSystem.find(from)
	if blood:
		blood.shake(1.6)
		blood.hit_stop(0.02)
