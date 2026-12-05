class_name CharacterLook
extends Node2D
## How a character looks: an upper body that turns with it, and legs that walk where it goes.
## Put it under the player or an enemy (see Scenes/Player.tscn and Scenes/PigEnemy.tscn). It draws the
## art 1:1, whatever scale the character node has, so the pixel art stays crisp.
##
## - Body sheet: frames side by side, or in a grid (body_columns x body_rows, in reading order).
##   Enemies with 2 frames: frame 0 = gun lowered (peaceful, before the first shot), frame 1 = gun
##   drawn (hostile). The player uses frame 0.
## - Walking body (body_walk_frames, for characters drawn without separate legs, like the penguin):
##   the first body_walk_frames frames are a walk cycle that steps with the character's speed, like
##   the legs do. Frame 0 when standing still.
## - Legs sheet: the walk cycle in a grid, in reading order, like aseprite/legsSheet.ase. The
##   empty frame is the feet passing under the body; it's also used when standing still.
## - Attack sheet (optional): a move played once by play_attack(), e.g. the penguin's slap. It shows
##   instead of the body while it plays. attack_hit is emitted on attack_hit_frame, so the attacker
##   deals the damage when the blow lands (connect to it); attack_finished when it is over.
## - Normal maps make the art catch the level's lights. Set them, or leave them empty and the
##   <sheet>_n.png next to each sheet is used if there is one (see tools/normals.py).
## All of them use the character's category material, so the delusion draws them in its flat colour.
## - Real world: real_world_swaps maps each animal sheet to the drawing of the person it really is
##   (aseprite/humans/). When the level's TwoWorlds shows the real world, everything the look shows
##   (body poses, attack, legs, and the bodies it left on the floor) is drawn with the swap instead, with
##   its own normal map; back in the delusion the animals return. CharacterLook.to_real() does the same
##   mapping for code outside a look (the replay).

signal attack_hit
signal attack_finished

## Every look in the tree (the real-world watcher swaps their textures).
const GROUP := "character_looks"
## On a sprite this look draws (and on the bodies it leaves): the sheet it shows in the delusion.
const SHEET_META := "look_sheet"
## On a body left on the floor: the real-world drawing of it (null: none).
const REAL_META := "look_real_sheet"

@export var body_sheet: Texture2D
@export var body_normal: Texture2D
@export var body_frames: int = 1
## The body sheet's grid. 0 columns = all the frames side by side in body_rows rows.
@export var body_columns: int = 0
@export var body_rows: int = 1
## A walk cycle on the body itself: frames 0 .. body_walk_frames - 1, stepped with the character's
## speed (one cycle per stride_length). 0 = no walk cycle.
@export var body_walk_frames: int = 0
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
@export var category_material: Material
## The body left on the floor when the character dies (head toward +X). It stays for the rest of the run,
## lying along the killing shot, with a pool spreading under it (blood system). In the "bodies" group.
@export var dead_sheet: Texture2D
@export var dead_normal: Texture2D
## Placeholder visuals to hide (the old icon sprites).
@export var hide_nodes: Array[NodePath] = [^"../Sprite2D", ^"../Pistol/Sprite2D"]
## The real world: animal sheet (Texture2D) -> the same sheet drawn as the person it really is
## (Texture2D, same layout: frame size, count and order). Body, pose, attack, cower, dead and legs
## sheets. Their normal maps are found next to them (<name>_n.png).
@export var real_world_swaps: Dictionary = {}

@export_group("Attack")
## A move played once by play_attack(), facing right like the body. Frames in reading order.
@export var attack_sheet: Texture2D
@export var attack_normal: Texture2D
@export var attack_frames: int = 1
## The attack sheet's grid. 0 columns = all the frames side by side in attack_rows rows.
@export var attack_columns: int = 0
@export var attack_rows: int = 1
@export var attack_fps: float = 14.0
## The frame where the blow lands: attack_hit is emitted when it shows.
@export var attack_hit_frame: int = 0

var body: Sprite2D
var legs: Sprite2D
## The attack animation while it plays (hidden otherwise), null without an attack sheet.
var attack: Sprite2D
var _walk: float = 0.0
var _body_walk: float = 0.0
var _legs_straight: Texture2D  # the legs sheets (straight and 45 degrees)
var _legs_diagonal: Texture2D
var _legs_straight_normal: Texture2D
var _legs_diagonal_normal: Texture2D
var _attack_time: float = -1.0  # seconds into the attack; negative when none is playing
var _attack_hit_sent: bool = false
@onready var _mover: CharacterBody2D = get_parent() as CharacterBody2D

static var _lit := {}  # sheet -> its texture with the normal map (shared by every look)
static var _registry := {}  # animal sheet -> human sheet, from every look that has been in the tree
static var _registry_paths := {}  # the same by resource path
static var _real_now := false  # the world the looks show now
static var _watcher: Node  # the level's RealWorldWatcher
static var _searched: Node  # the level last searched for a TwoWorlds


## The real-world version of a texture: the human sheet some look swaps it for, or the texture itself
## if none does. A lit texture (CanvasTexture, as a look's sprites have) comes back lit, with the human
## sheet's normal map. Only looks that have been in the tree are known.
static func to_real(texture: Texture2D) -> Texture2D:
	if texture == null:
		return null
	if texture is CanvasTexture:
		var diffuse := (texture as CanvasTexture).diffuse_texture
		var real := to_real(diffuse)
		return texture if real == diffuse else _lit_texture(real, null)
	var human: Texture2D = _registry.get(texture)
	if human == null and not texture.resource_path.is_empty():
		human = _registry_paths.get(texture.resource_path)
	return human if human else texture


## The sheet with its normal map (the one given, or <sheet>_n.png next to it), made once.
static func _lit_texture(sheet: Texture2D, normal: Texture2D) -> Texture2D:
	if sheet == null:
		return null
	var lit: Texture2D = _lit.get(sheet)
	if lit == null:
		if normal == null and not sheet.resource_path.is_empty():
			var path := sheet.resource_path.get_basename() + "_n.png"
			normal = load(path) as Texture2D if ResourceLoader.exists(path) else null
		lit = sheet
		if normal != null:
			var canvas := CanvasTexture.new()
			canvas.diffuse_texture = sheet
			canvas.normal_texture = normal
			lit = canvas
		_lit[sheet] = lit
	return lit


func _ready() -> void:
	global_scale = Vector2.ONE  # 1:1 pixels, even though the character node is scaled down
	add_to_group(GROUP)
	for animal in real_world_swaps:
		var human := real_world_swaps[animal] as Texture2D
		if animal is Texture2D and human != null:
			_registry[animal] = human
			if not (animal as Texture2D).resource_path.is_empty():
				_registry_paths[(animal as Texture2D).resource_path] = human
	_watch_worlds()
	for path in hide_nodes:
		var node := get_node_or_null(path) as CanvasItem
		if node:
			node.visible = false
	legs = _sprite("Legs", legs_sheet, legs_normal, legs_columns, legs_rows)
	body = _sprite("Body", body_sheet, body_normal, _columns(body_columns, body_frames, body_rows), body_rows)
	attack = _sprite("Attack", attack_sheet, attack_normal,
			_columns(attack_columns, attack_frames, attack_rows), attack_rows)
	if attack:
		attack.visible = false
	if legs:
		legs.frame = legs_idle_frame
		_legs_straight = legs_sheet
		_legs_straight_normal = legs_normal
		_legs_diagonal = legs_sheet_45
		_legs_diagonal_normal = legs_normal_45


func _columns(columns: int, frames: int, rows: int) -> int:
	return columns if columns > 0 else ceili(float(frames) / maxi(rows, 1))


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
	_show(sprite, sheet, normal)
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
	body.frame = 0  # first, so the frame is never out of range while hframes changes
	_show(body, sheet)
	body.hframes = frames
	body.vframes = 1
	body.frame = frame


## Shows a sheet on one of this look's sprites, as the world shown now has it: the animal, or in the
## real world its swap (real_world_swaps), each with its normal map.
func _show(sprite: Sprite2D, sheet: Texture2D, normal: Texture2D = null) -> void:
	sprite.set_meta(SHEET_META, sheet)
	var human: Texture2D = real_world_swaps.get(sheet) if _real_now else null
	sprite.texture = _lit_texture(human, null) if human else _lit_texture(sheet, normal)


## Shows the real world (true) or the delusion (false) on this look's sprites.
func _set_real() -> void:
	for sprite in [body, legs, attack]:
		if sprite != null and (sprite as Sprite2D).has_meta(SHEET_META):
			_show(sprite, (sprite as Sprite2D).get_meta(SHEET_META))


## Finds the level's TwoWorlds (once per level) and puts a watcher on it that swaps the looks and the
## bodies on the floor whenever the world flips.
func _watch_worlds() -> void:
	var level: Node = self
	while level.get_parent() != null and level.get_parent() != get_tree().root:
		level = level.get_parent()
	if level == _searched and (_watcher == null or is_instance_valid(_watcher)):
		return
	_searched = level
	var worlds: TwoWorlds = null
	for child in level.get_children():
		if child is TwoWorlds:
			worlds = child
			break
	if worlds == null:
		for node in level.find_children("*", "Node", true, false):
			if node is TwoWorlds:
				worlds = node
				break
	if worlds == null:
		_watcher = null
		_real_now = false
		return
	var watcher := RealWorldWatcher.new()
	watcher.name = "RealWorldWatcher"
	watcher.worlds = worlds
	_watcher = watcher
	_real_now = worlds.is_real()
	worlds.add_child.call_deferred(watcher)


## Shows the real world (true) or the delusion (false) on every look and every body on the floor.
static func apply_world(tree: SceneTree, real: bool) -> void:
	_real_now = real
	for node in tree.get_nodes_in_group(GROUP):
		(node as CharacterLook)._set_real()
	for node in tree.get_nodes_in_group("bodies"):
		var corpse := node as Sprite2D
		if corpse and corpse.has_meta(REAL_META):
			_show_corpse(corpse, real)


static func _show_corpse(corpse: Sprite2D, real: bool) -> void:
	var human: Texture2D = corpse.get_meta(REAL_META, null)
	if human == null:
		return
	var sheet: Texture2D = human if real else corpse.get_meta(SHEET_META)
	var lit := _lit_texture(sheet, null)
	if corpse.has_meta("gore"):  # punched (Gore): it keeps its torn-up drawing once it has one
		var gore: Dictionary = corpse.get_meta("gore")
		if gore.get("body_texture") != null:
			return
		var img := sheet.get_image()
		if img != null:
			img = img.duplicate() as Image
			if img.is_compressed():
				img.decompress()
			img.convert(Image.FORMAT_RGBA8)
			gore["img"] = img
		gore["normal"] = (lit as CanvasTexture).normal_texture if lit is CanvasTexture else null
	corpse.texture = lit


## Polls the level's TwoWorlds (it has no signal) and swaps the looks when the world flips. Runs while
## the game is paused too, for the replay.
class RealWorldWatcher:
	extends Node
	var worlds: TwoWorlds
	var shown := false

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		# the looks made before it got here showed the world as it was then
		shown = worlds.is_real()
		CharacterLook.apply_world(get_tree(), shown)

	func _process(_delta: float) -> void:
		if not is_instance_valid(worlds):
			return
		var real := worlds.is_real()
		if real != shown:
			shown = real
			CharacterLook.apply_world(get_tree(), real)


## Face the legs toward one of 8 directions, turning only in 90-degree steps (see legs_sheet_45).
func _face_legs(angle: float) -> void:
	var step := posmod(roundi(angle / (PI / 4.0)), 8)
	if _legs_diagonal and step % 2 == 1:
		if legs.get_meta(SHEET_META) != _legs_diagonal:
			_show(legs, _legs_diagonal, _legs_diagonal_normal)
		legs.global_rotation = (step - 1) * PI / 4.0
	elif _legs_diagonal:
		if legs.get_meta(SHEET_META) != _legs_straight:
			_show(legs, _legs_straight, _legs_straight_normal)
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
	corpse.set_meta(REAL_META, real_world_swaps.get(dead_sheet))  # the swap outlives this look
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


## Plays the attack animation once (instead of the body). Returns false if there is no attack sheet
## or one is already playing. Listen to attack_hit to deal the damage when the blow lands.
func play_attack() -> bool:
	if attack == null or is_attacking():
		return false
	_attack_time = 0.0
	_attack_hit_sent = false
	attack.frame = 0
	attack.visible = true
	if body:
		body.visible = false
	return true


func is_attacking() -> bool:
	return _attack_time >= 0.0


## Stops the attack animation early (the hit is not dealt if it hasn't landed yet).
func stop_attack() -> void:
	if not is_attacking():
		return
	_attack_time = -1.0
	attack.visible = false
	if body:
		body.visible = true


# The attack plays in physics time, so attack_hit comes in a physics frame and the attacker can
# query the world (Melee.swing) right there.
func _physics_process(delta: float) -> void:
	if not is_attacking():
		return
	_attack_time += delta
	var frame := int(_attack_time * attack_fps)
	if not _attack_hit_sent and frame >= attack_hit_frame:
		_attack_hit_sent = true
		attack_hit.emit()
	if not is_attacking():  # stopped by whoever listened to attack_hit
		return
	if frame >= attack_frames:
		stop_attack()
		attack_finished.emit()
		return
	attack.frame = frame


func _process(delta: float) -> void:
	if _mover == null:
		return

	var velocity := _mover.velocity
	var speed := velocity.length()

	if body and body_walk_frames > 1:
		# a body that walks by itself (no legs): step through the walk cycle at the character's pace
		if speed > 5.0:
			_body_walk = fposmod(_body_walk + delta * speed / stride_length * body_walk_frames, body_walk_frames)
		else:
			_body_walk = 0.0
		body.frame = int(_body_walk)
	elif body and body_frames > 1:
		# enemies: gun lowered until the shooting starts, drawn after
		var enemy := _mover as Enemy
		var hostile := enemy != null and enemy.current_state != Enemy.State.PEACEFUL
		body.frame = 1 if hostile else 0

	# legs walk where the character goes, at a pace that matches its speed
	if legs == null:
		return
	if speed > 5.0:
		_walk = fposmod(_walk + delta * speed / stride_length * legs_frame_count, legs_frame_count)
		legs.frame = int(_walk)
		_face_legs(velocity.angle())
	else:
		_walk = float(legs_idle_frame)
		legs.frame = legs_idle_frame
