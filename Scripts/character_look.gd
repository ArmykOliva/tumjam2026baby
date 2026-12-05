class_name CharacterLook
extends Node2D
## How a character looks: an upper body that turns with it, and legs that walk where it goes.
## Put it under the player or an enemy (see Scenes/Player.tscn and Scenes/PigEnemy.tscn). It draws the
## art 1:1, whatever scale the character node has, so the pixel art stays crisp.
##
## - Body sheet: frames side by side. Enemies: frame 0 = gun lowered (peaceful, before the first
##   shot), frame 1 = gun drawn (hostile). The player uses frame 0.
## - Legs sheet: the walk cycle in a grid, in reading order, like aseprite/legsSheet.ase. The
##   empty frame is the feet passing under the body; it's also used when standing still.
## - Normal maps (optional, *_n.png next to the sheets) make the art catch the level's lights.
## Both use the character's category material, so the delusion draws them in its flat colour.

@export var body_sheet: Texture2D
@export var body_normal: Texture2D
@export var body_frames: int = 1
@export var legs_sheet: Texture2D
@export var legs_normal: Texture2D
## The same legs sheet turned 45 degrees the pixel-art way (tools/rotsprite.py). The legs face the nearest
## of 8 directions and only ever turn in 90-degree steps, so they stay clean: straight directions use
## legs_sheet, diagonals use this one. Without it the legs turn freely (and thin feet can break up).
@export var legs_sheet_45: Texture2D
@export var legs_normal_45: Texture2D
@export var legs_columns: int = 5
@export var legs_rows: int = 5
@export var legs_frame_count: int = 21
@export var legs_idle_frame: int = 10
## How far the character moves during one full walk cycle (two steps), in pixels. Smaller = faster steps.
@export var stride_length: float = 60.0
## The legs turn toward where the character goes, but at most this far from where the body faces
## (degrees), so the hips stay under the shoulders: the body is narrow front to back, and legs turned
## fully sideways stuck out in front of and behind it. Moving away from where it faces, the legs face
## forward and walk backward (backpedal).
@export_range(0.0, 90.0) var legs_turn_limit: float = 45.0
@export var category_material: Material
## The body left on the floor when the character dies (head toward +X). It stays for the rest of the run,
## lying along the killing shot, with a pool spreading under it (blood system). In the "bodies" group.
@export var dead_sheet: Texture2D
@export var dead_normal: Texture2D
## Placeholder visuals to hide (the old icon sprites).
@export var hide_nodes: Array[NodePath] = [^"../Sprite2D", ^"../Pistol/Sprite2D"]

var body: Sprite2D
var legs: Sprite2D
var _walk: float = 0.0
## Walking backward (backpedaling). Kept until the direction is clearly forward again, so it doesn't
## flicker when moving at right angles to the aim.
var _backward: bool = false
var _legs_straight: Texture2D
var _legs_diagonal: Texture2D
var _poses := {}  # sheet -> its texture with the normal map
@onready var _mover: CharacterBody2D = get_parent() as CharacterBody2D


func _ready() -> void:
	global_scale = Vector2.ONE  # 1:1 pixels, even though the character node is scaled down
	for path in hide_nodes:
		var node := get_node_or_null(path) as CanvasItem
		if node:
			node.visible = false
	legs = _sprite("Legs", legs_sheet, legs_normal, legs_columns, legs_rows)
	body = _sprite("Body", body_sheet, body_normal, body_frames, 1)
	if legs:
		legs.frame = legs_idle_frame
		_legs_straight = legs.texture
		if legs_sheet_45:
			_legs_diagonal = _texture(legs_sheet_45, legs_normal_45)


func _sprite(node_name: String, sheet: Texture2D, normal: Texture2D, columns: int, rows: int) -> Sprite2D:
	if sheet == null:
		return null
	var sprite := _make_sprite(sheet, normal)
	sprite.name = node_name
	sprite.hframes = columns
	sprite.vframes = rows
	add_child(sprite)
	return sprite


func _make_sprite(sheet: Texture2D, normal: Texture2D) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = _texture(sheet, normal)
	sprite.material = category_material
	sprite.add_to_group(TwoWorlds.GROUP)
	return sprite


## Recoil: the body jolts back a couple of pixels and settles (GunFx calls it on every shot).
func kick(amount: float = 2.0) -> void:
	if body == null:
		return
	body.position.x = -amount
	var t := create_tween()
	t.tween_property(body, "position:x", 0.0, 0.09).set_ease(Tween.EASE_OUT)


## Show another body sheet (a pose), e.g. the player with or without the pot. Its normal map is found
## next to it (<name>_n.png, see tools/normals.py).
func show_body(sheet: Texture2D, frames: int = 1, frame: int = 0) -> void:
	if body == null or sheet == null:
		return
	var texture: Texture2D = _poses.get(sheet)
	if texture == null:
		var normal_path := sheet.resource_path.get_basename() + "_n.png"
		var normal: Texture2D = load(normal_path) if ResourceLoader.exists(normal_path) else null
		texture = _texture(sheet, normal)
		_poses[sheet] = texture
	body.frame = 0  # first, so the frame is never out of range while hframes changes
	body.texture = texture
	body.hframes = frames
	body.frame = frame


func _texture(sheet: Texture2D, normal: Texture2D) -> Texture2D:
	if normal == null:
		return sheet
	var lit := CanvasTexture.new()
	lit.diffuse_texture = sheet
	lit.normal_texture = normal
	return lit


## Face the legs toward one of 8 directions, turning only in 90-degree steps (see legs_sheet_45).
func _face_legs(angle: float) -> void:
	var step := posmod(roundi(angle / (PI / 4.0)), 8)
	if _legs_diagonal and step % 2 == 1:
		legs.texture = _legs_diagonal
		legs.global_rotation = (step - 1) * PI / 4.0
	elif _legs_diagonal:
		legs.texture = _legs_straight
		legs.global_rotation = step * PI / 4.0
	else:
		legs.global_rotation = angle


func _is_dead() -> bool:
	if _mover is Enemy:
		return (_mover as Enemy).current_state == Enemy.State.DEAD
	if _mover is PlayerController:
		return (_mover as PlayerController).is_dead
	return false


# Daniel's die() frees the character. This node leaves the tree just before its parent does, while
# the parent is still there to read: leave the body (and for the player, a camera) in the level.
func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE and _mover != null and _is_dead():
		_leave_body()


func _leave_body() -> void:
	var level := get_tree().current_scene
	if level == null or dead_sheet == null:
		return
	var blood := BloodSystem.find(self)
	var direction := blood.last_hit_direction(_mover) if blood else Vector2.ZERO
	if direction == Vector2.ZERO:
		direction = -Vector2.from_angle(_mover.global_rotation)  # no hit known: falls backward
	var corpse := _make_sprite(dead_sheet, dead_normal)
	corpse.name = "Body"
	corpse.add_to_group("bodies")  # every body on the floor, e.g. for the replay or a body count
	# on the floor: above the blood, under the walls, furniture and everyone still standing
	var parent: Node = blood.get_parent() if blood else level
	var index: int = blood.get_index() + 1 if blood else 0
	corpse.position = (parent as Node2D).to_local(_mover.global_position) if parent is Node2D else _mover.global_position
	corpse.rotation = direction.angle()
	parent.add_child.call_deferred(corpse)
	parent.move_child.call_deferred(corpse, index)

	# the player's camera goes away with the player: leave one where he fell
	var cam := _mover.get_node_or_null("Camera2D") as Camera2D
	if cam and cam.is_current():
		var stay := Camera2D.new()
		stay.position = (level as Node2D).to_local(cam.global_position) if level is Node2D else cam.global_position
		stay.zoom = cam.zoom
		level.add_child.call_deferred(stay)
		stay.make_current.call_deferred()


func _process(delta: float) -> void:
	if _mover == null:
		return

	# enemies: gun lowered until the shooting starts, drawn after
	if body and body_frames > 1:
		var enemy := _mover as Enemy
		var hostile := enemy != null and enemy.current_state != Enemy.State.PEACEFUL
		body.frame = 1 if hostile else 0

	# legs walk where the character goes, at a pace that matches its speed
	if legs == null:
		return
	var velocity := _mover.velocity
	var speed := velocity.length()
	if speed > 5.0:
		var facing := _mover.global_rotation
		var off := angle_difference(facing, velocity.angle())  # where it goes, from where it faces
		# backpedal past 90 degrees from the facing, with 15 degrees of slack either way
		if absf(off) > deg_to_rad(105.0):
			_backward = true
		elif absf(off) < deg_to_rad(75.0):
			_backward = false
		if _backward:
			off = angle_difference(facing, velocity.angle() + PI)
		var limit := deg_to_rad(legs_turn_limit)
		var step := delta * speed / stride_length * legs_frame_count
		_walk = fposmod(_walk + (-step if _backward else step), legs_frame_count)
		legs.frame = int(_walk)
		_face_legs(facing + clampf(off, -limit, limit))
	else:
		_walk = float(legs_idle_frame)
		legs.frame = legs_idle_frame
		_backward = false
