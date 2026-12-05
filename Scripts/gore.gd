class_name Gore
extends RefCounted
## Punching the bodies on the floor (the "bodies" group: the Sprite2Ds CharacterLook leaves when
## someone dies). Every punch makes a bigger mess:
##   - a burst of blood and a pool that grows each time (the blood system: honey in the delusion),
##   - gibs (aseprite/gibs.png) that fly out, bounce and stay on the floor,
##   - the body jolts, gets shoved a little and flashes,
##   - it gets bloodier (stains drawn over it with the blood material), and after MANGLE_AFTER
##     punches it comes apart: bites torn out of its outline, wounds, bits of bone.
## PlayerController.punch() calls body_in_reach() and punch_body().

const GIBS := preload("res://aseprite/gibs.png")
const GIBS_NORMAL := preload("res://aseprite/gibs_n.png")
const GIB_FRAMES := 6
## About how far a body reaches from its centre (px): a punch that reaches this close counts.
const BODY_RADIUS := 12.0
const WALLS := 1
## Gibs stay on the floor; past this many the oldest ones go.
const MAX_GIBS := 200
## From this punch on, the body comes apart.
const MANGLE_AFTER := 3

const FLESH := Color8(196, 84, 84)
const FLESH_DARK := Color8(120, 18, 24)
const WOUND := Color8(70, 6, 12)
const BONE := Color8(236, 226, 204)

static var _gibs: Array[Node2D] = []
static var _gib_texture: CanvasTexture


## The body closest to `at` that a punch toward `angle` reaches, not behind a wall. Null if none.
static func body_in_reach(from: Node2D, at: Vector2, angle: float, reach: float, arc: float) -> Sprite2D:
	var space := from.get_world_2d().direct_space_state
	var best: Sprite2D = null
	var best_distance := INF
	for node in from.get_tree().get_nodes_in_group("bodies"):
		var body := node as Sprite2D
		if body == null or not body.is_inside_tree():
			continue
		var offset := body.global_position - at
		var distance := offset.length()
		if distance > reach:
			continue
		# standing on it counts whichever way he faces
		if distance > BODY_RADIUS and absf(angle_difference(angle, offset.angle())) > arc / 2.0 + 0.3:
			continue
		if not space.intersect_ray(PhysicsRayQueryParameters2D.create(at, body.global_position, WALLS)).is_empty():
			continue
		if distance < best_distance:
			best = body
			best_distance = distance
	return best


## How many times the body has been punched.
static func punches(body: Node) -> int:
	return body.get_meta("punches", 0)


## A punch on a body, along `direction`. Juicier every time.
static func punch_body(body: Sprite2D, direction: Vector2) -> void:
	var count := punches(body) + 1
	body.set_meta("punches", count)
	var at := body.global_position
	var n := mini(count, 6)
	var blood := BloodSystem.find(body)
	if blood:
		blood.splatter(at + direction * 3.0, direction, 0.7 + 0.25 * n)
		blood.pool(at + Vector2(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0)), 4.0 + 1.6 * mini(count, 8), 1.2)
		blood.shake(2.5 + 0.5 * n)
		blood.hit_stop(0.04)
	_jolt(body, direction)
	_spill_gibs(body, direction, 2 + mini(count, 4), blood)
	# wet, and wetter: once it comes apart the gibs squelch out too (audio/sfx)
	Sfx.play("corpse_punch", at)
	if count >= MANGLE_AFTER:
		Sfx.play("gibs", at, -3.0 + minf(3.0, float(count - MANGLE_AFTER)))
	_mess_up(body, direction, count, blood)
	RunRecorder.note_punch(body, direction)  # the replay shows it


# --- The body jolts -------------------------------------------------------------

static func _jolt(body: Sprite2D, direction: Vector2) -> void:
	var old: Tween = body.get_meta("jolt") if body.has_meta("jolt") else null
	if old and old.is_valid():
		old.kill()
	var parent := body.get_parent() as Node2D
	var shove := parent.global_transform.basis_xform_inv(direction).normalized() if parent else direction
	# it gets shoved a little further every time, and turns a bit
	var rest: Vector2 = body.get_meta("rest_position", body.position) + shove * 1.5
	var rest_rotation: float = body.get_meta("rest_rotation", body.rotation) + randf_range(-0.08, 0.08)
	body.set_meta("rest_position", rest)
	body.set_meta("rest_rotation", rest_rotation)
	body.position = rest + shove * 3.0
	body.rotation = rest_rotation + randf_range(-0.15, 0.15)
	body.scale = Vector2(1.14, 0.86)
	body.modulate = Color(2.6, 2.6, 2.6, body.modulate.a)
	var t := body.create_tween().set_parallel()
	t.tween_property(body, "position", rest, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(body, "rotation", rest_rotation, 0.3).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	t.tween_property(body, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(body, "modulate", Color(1, 1, 1, body.modulate.a), 0.09)
	body.set_meta("jolt", t)


# --- Gibs ----------------------------------------------------------------------

## The gibs sheet with its normal map.
static func gib_texture() -> Texture2D:
	if _gib_texture == null:
		_gib_texture = CanvasTexture.new()
		_gib_texture.diffuse_texture = GIBS
		_gib_texture.normal_texture = GIBS_NORMAL
	return _gib_texture


## Bits fly out along the punch, hop, spin and land on the floor, where they stay.
static func _spill_gibs(body: Sprite2D, direction: Vector2, count: int, blood: BloodSystem) -> void:
	var parent := body.get_parent()
	if parent == null:
		return
	var space := body.get_world_2d().direct_space_state
	for _i in count:
		var gib := Sprite2D.new()
		gib.name = "Gib"
		gib.texture = gib_texture()
		gib.hframes = GIB_FRAMES
		gib.frame = randi() % GIB_FRAMES
		if blood:
			gib.material = blood.blood_material  # red, or honey in the delusion
		gib.add_to_group(TwoWorlds.GROUP)
		gib.add_to_group("gibs")
		# on the floor, just above the body
		parent.add_child(gib)
		parent.move_child(gib, body.get_index() + 1)
		var start := body.global_position + Vector2(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0))
		var dir := direction.rotated(randf_range(-1.1, 1.1))
		var end := start + dir * randf_range(10.0, 34.0)
		var wall := space.intersect_ray(PhysicsRayQueryParameters2D.create(start, end, WALLS))
		if not wall.is_empty():
			end = wall.position - dir * 2.0
		gib.global_position = start
		gib.global_rotation = randf() * TAU
		var time := randf_range(0.25, 0.4)
		var t := gib.create_tween().set_parallel()
		t.tween_property(gib, "global_position", end, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(gib, "global_rotation", gib.global_rotation + randf_range(-10.0, 10.0), time).set_ease(Tween.EASE_OUT)
		# big while it's up in the air, its own size when it lands
		t.tween_property(gib, "scale", Vector2.ONE, time).from(Vector2.ONE * 1.8).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		if blood:
			t.chain().tween_callback(func() -> void:
				if is_instance_valid(blood):
					blood.pool(end, randf_range(1.0, 2.0), 0.3))
		_gibs.append(gib)
	while _gibs.size() > MAX_GIBS:
		var old: Node2D = _gibs.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	_gibs = _gibs.filter(func(g) -> bool: return is_instance_valid(g))  # untyped: some are freed


# --- The body gets messier -----------------------------------------------------

## Blood over the body (an overlay with the blood material, so it's honey in the delusion), and
## from MANGLE_AFTER on, torn bites out of its outline with wounds and bone round them.
static func _mess_up(body: Sprite2D, direction: Vector2, count: int, blood: BloodSystem) -> void:
	var gore := _gore_of(body, blood)
	if gore.is_empty():
		return
	var img: Image = gore.img
	var stains: Image = gore.stains
	var size := Vector2(img.get_width(), img.get_height())
	# where the punch landed, in the texture's pixels: the side of the body facing the player
	var centre := size / 2.0
	var local_dir := body.global_transform.basis_xform_inv(direction).normalized()
	var hit := centre - local_dir * 8.0
	var colours: PackedColorArray = blood.colours if blood else PackedColorArray([Color8(96, 6, 8), Color8(176, 26, 24)])

	# blotches on the body, most of them on the side that was hit
	for _i in 3 + mini(count, 6):
		var p := _solid_pixel_near(img, hit + Vector2(randf_range(-10, 10), randf_range(-10, 10)), 12)
		if p.x < 0:
			continue
		_blot(stains, img, Vector2(p), randf_range(1.0, 2.0 + 0.25 * mini(count, 6)), colours[randi() % colours.size()], true)
	# and a few drips running off it onto the floor round it
	for _i in 1 + int(count / 2.0):
		var edge := _edge_pixel_near(img, hit + Vector2(randf_range(-8, 8), randf_range(-8, 8)), 10)
		if edge.x < 0:
			continue
		var out := Vector2(edge) - local_dir * randf_range(1.0, 3.0)
		_blot(stains, img, out, randf_range(0.8, 1.6), colours[0], false)

	var torn := false
	if count >= MANGLE_AFTER:
		# a bite torn out of the outline, raw round its edge
		for _i in 1 + int((count - MANGLE_AFTER) / 2.0):
			var edge := _edge_pixel_near(img, hit + Vector2(randf_range(-10, 10), randf_range(-10, 10)), 14)
			if edge.x < 0:
				continue
			_tear(img, stains, Vector2(edge), randf_range(1.6, 2.8))
			torn = true
		# an open wound inside
		var p := _solid_pixel_near(img, hit + local_dir * randf_range(2.0, 6.0), 8)
		if p.x >= 0:
			_wound(img, stains, Vector2(p), local_dir.orthogonal().rotated(randf_range(-0.6, 0.6)), 2 + mini(count - MANGLE_AFTER, 3))

	(gore.stains_texture as ImageTexture).update(stains)
	if torn:
		_set_body_image(body, gore)


## The body's gore state, made on the first punch: a copy of its drawing to tear up, and an
## overlay for the blood.
static func _gore_of(body: Sprite2D, blood: BloodSystem) -> Dictionary:
	if body.has_meta("gore"):
		return body.get_meta("gore")
	var diffuse := body.texture
	var normal: Texture2D = null
	if body.texture is CanvasTexture:
		diffuse = (body.texture as CanvasTexture).diffuse_texture
		normal = (body.texture as CanvasTexture).normal_texture
	if diffuse == null:
		return {}
	var img := diffuse.get_image()
	if img == null:
		return {}
	img = img.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var stains := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8)
	var overlay := Sprite2D.new()
	overlay.name = "Gore"
	overlay.texture = ImageTexture.create_from_image(stains)
	overlay.centered = body.centered
	overlay.offset = body.offset
	overlay.hframes = body.hframes
	overlay.vframes = body.vframes
	overlay.frame = body.frame
	if blood:
		overlay.material = blood.blood_material
	overlay.add_to_group(TwoWorlds.GROUP)
	body.add_child(overlay)
	var gore := {"img": img, "stains": stains, "stains_texture": overlay.texture, "overlay": overlay,
		"normal": normal, "body_texture": null}
	body.set_meta("gore", gore)
	return gore


## Shows the torn-up copy of the drawing on the body (with its normal map).
static func _set_body_image(body: Sprite2D, gore: Dictionary) -> void:
	if gore.body_texture == null:
		var image_texture := ImageTexture.create_from_image(gore.img)
		gore.body_texture = image_texture
		if gore.normal:
			var lit := CanvasTexture.new()
			lit.diffuse_texture = image_texture
			lit.normal_texture = gore.normal
			body.texture = lit
		else:
			body.texture = image_texture
	else:
		(gore.body_texture as ImageTexture).update(gore.img)


static func _solid(img: Image, x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height() and img.get_pixel(x, y).a > 0.5


## A pixel of the body near `near` (within `radius`), or (-1, -1).
static func _solid_pixel_near(img: Image, near: Vector2, radius: int) -> Vector2i:
	for _attempt in 24:
		var p := Vector2i((near + Vector2(randf_range(-radius, radius), randf_range(-radius, radius))).round())
		if _solid(img, p.x, p.y):
			return p
	return Vector2i(-1, -1)


## A pixel on the body's outline near `near`, or (-1, -1).
static func _edge_pixel_near(img: Image, near: Vector2, radius: int) -> Vector2i:
	for _attempt in 48:
		var p := Vector2i((near + Vector2(randf_range(-radius, radius), randf_range(-radius, radius))).round())
		if not _solid(img, p.x, p.y):
			continue
		if not _solid(img, p.x + 1, p.y) or not _solid(img, p.x - 1, p.y) \
				or not _solid(img, p.x, p.y + 1) or not _solid(img, p.x, p.y - 1):
			return p
	return Vector2i(-1, -1)


## A ragged blot of colour in the stains, only on the body (or anywhere, `on_body` false).
static func _blot(stains: Image, img: Image, at: Vector2, radius: float, colour: Color, on_body: bool) -> void:
	var r := int(ceil(radius + 1.0))
	for y in range(-r, r + 1):
		for x in range(-r, r + 1):
			var d := Vector2(x, y).length()
			if d > radius and not (d <= radius + 0.8 and randf() < 0.35):
				continue
			var px := int(at.x) + x
			var py := int(at.y) + y
			if px < 0 or py < 0 or px >= stains.get_width() or py >= stains.get_height():
				continue
			if on_body and not _solid(img, px, py):
				continue
			stains.set_pixel(px, py, colour)


## Tears a bite out of the outline: those pixels go, and the edge round the hole turns raw.
static func _tear(img: Image, stains: Image, at: Vector2, radius: float) -> void:
	var r := int(ceil(radius + 2.0))
	for y in range(-r, r + 1):
		for x in range(-r, r + 1):
			var px := int(at.x) + x
			var py := int(at.y) + y
			if px < 0 or py < 0 or px >= img.get_width() or py >= img.get_height():
				continue
			var d := Vector2(x, y).length() * randf_range(0.85, 1.15)  # ragged
			if d <= radius:
				img.set_pixel(px, py, Color(0, 0, 0, 0))
				stains.set_pixel(px, py, Color(0, 0, 0, 0))
			elif d <= radius + 1.5 and _solid(img, px, py):
				stains.set_pixel(px, py, FLESH if randf() < 0.55 else (BONE if randf() < 0.3 else FLESH_DARK))


## An open gash across the body.
static func _wound(img: Image, stains: Image, at: Vector2, along: Vector2, length: int) -> void:
	for i in range(-length, length + 1):
		var p := at + along * i
		var px := int(round(p.x))
		var py := int(round(p.y))
		if not _solid(img, px, py):
			continue
		stains.set_pixel(px, py, WOUND)
		var side := Vector2i((along.orthogonal()).round())
		if _solid(img, px + side.x, py + side.y):
			stains.set_pixel(px + side.x, py + side.y, FLESH_DARK if randf() < 0.7 else FLESH)
		if randf() < 0.25 and _solid(img, px - side.x, py - side.y):
			stains.set_pixel(px - side.x, py - side.y, BONE)
