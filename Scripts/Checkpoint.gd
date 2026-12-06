extends Node
## Checkpoints (autoload "Checkpoint").
##   - Reaching a story room (Story beats in IDS) saves one, while he's alive.
##   - Dying, then Enter (GameManager.restart reloads the level): he's back at the last checkpoint.
##     Everyone killed before it stays dead, their bodies and blood stay; everyone else is back at
##     their start spots. His health, guns and ammo, the pot and its honey, the fight, the counters
##     (kills, harm), the music layer and the lights are as they were. Guns a boss dropped and he
##     hadn't picked up yet lie where they were (WeaponPickup.drop).
##   - A new game (the menu or the intro) or the restart after the ending starts from the beginning.

const IDS := ["pickup_room", "after_penguins", "boss_smg", "pigs_arrive", "smg_room", "cafeteria", "storeroom",
		"patients_room", "boss_shotgun", "gallery", "pharmacy", "waiting_room", "exit_near"]
## GameManager state that a respawn must not bring back.
const SKIP_GAME_VARS := ["is_game_over", "game_over_reason", "ending", "debug_harm", "bonus_health",
		"screen_shake"]

## The last checkpoint, or empty.
var saved: Dictionary = {}

var _scene: Node
## Enemies and patients the level started with (paths from the level root).
var _initial: Array[NodePath] = []
## Enemies sent by each enemy door this life: door path -> Array of enemies.
var _door_spawns: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	GameManager.escaped.connect(func(_ending: String) -> void: clear())
	var story := get_node_or_null("/root/Story")
	if story and story.has_signal("beat_triggered"):
		story.beat_triggered.connect(_on_beat)


func _process(_delta: float) -> void:
	var scene := get_tree().current_scene
	if scene == null or scene == _scene:
		return
	_scene = scene
	_on_scene(scene)


## The saved bodies are copies outside the tree: free them before the engine shuts down (left to
## the exit they could crash it).
func _exit_tree() -> void:
	clear()


func clear() -> void:
	for body in saved.get("bodies", []):
		if is_instance_valid(body):
			body.free()
	saved = {}


# --- scenes -----------------------------------------------------------------------------------

func _on_scene(scene: Node) -> void:
	_door_spawns.clear()
	_initial.clear()
	if get_tree().get_first_node_in_group("player") == null:
		clear()  # the menu, the intro: a new game
		return
	for node in _characters(scene):
		_initial.append(scene.get_path_to(node))
	for door in scene.find_children("*", "", true, false):
		if door is EnemyDoor:
			var path := scene.get_path_to(door)
			_door_spawns[path] = []
			(door as EnemyDoor).enemy_spawned.connect(func(enemy: Enemy) -> void:
				_door_spawns[path].append(enemy))
	if not saved.is_empty() and saved.get("scene", "") == scene.scene_file_path:
		_restore(scene)


func _characters(scene: Node) -> Array[Node]:
	var out: Array[Node] = []
	for node in scene.find_children("*", "CharacterBody2D", true, false):
		if node is Enemy or node is Patient:
			out.append(node)
	return out


## Untyped on purpose: dead enemies are freed objects, and a typed argument errors on those.
func _alive(node) -> bool:
	if node == null or not is_instance_valid(node) or not (node as Node).is_inside_tree():
		return false
	if node is Enemy:
		return (node as Enemy).current_state != Enemy.State.DEAD
	return true


# --- saving -----------------------------------------------------------------------------------

func _on_beat(id: String) -> void:
	if id in IDS:
		save(id)


func save(id: String) -> void:
	var scene := get_tree().current_scene
	var player := get_tree().get_first_node_in_group("player") as PlayerController
	if scene == null or player == null or player.is_dead or GameManager.is_game_over:
		return
	var old_bodies: Array = saved.get("bodies", [])
	var data := {"scene": scene.scene_file_path, "id": id}

	data["position"] = player.global_position
	data["rotation"] = player.rotation
	data["health"] = player.health
	data["has_had_pot"] = player.has_had_pot
	var guns := []
	for gun in player.guns:
		guns.append({"kind": gun.kind, "ammo": gun.ammo, "reserve": gun.reserve})
	data["guns"] = guns
	data["gun"] = player.gun.kind if player.gun else "pistol"

	var pot := Honeypot.find(get_tree())
	if pot:
		data["pot_carried"] = player.carried_pot == pot
		data["pot_position"] = pot.global_position
		data["pot_hp"] = pot.hp

	# who is dead: before this life (already saved) and in it
	var dead: Array = (saved.get("dead", []) as Array).duplicate() if saved.get("scene", "") == data.scene else []
	for path in _initial:
		var node := scene.get_node_or_null(path)
		if not _alive(node) and not dead.has(path):
			dead.append(path)
	data["dead"] = dead
	var doors := {}
	for path in _door_spawns:
		var door := scene.get_node_or_null(path) as EnemyDoor
		if door == null:
			continue
		var killed := 0
		for enemy in _door_spawns[path]:
			if not _alive(enemy):
				killed += 1
		var before: int = saved.get("doors", {}).get(path, 0) if saved.get("scene", "") == data.scene else 0
		doors[path] = before + killed
	data["doors"] = doors
	# guns a boss dropped that are still lying there
	var drops := []
	for pickup in get_tree().get_nodes_in_group(WeaponPickup.DROPPED):
		if is_instance_valid(pickup) and not pickup.get("_taken"):
			drops.append({"weapon": pickup.weapon, "mags": pickup.mags, "position": pickup.global_position})
	data["drops"] = drops

	# the bodies on the floor and the blood: copies, put back after the reload
	var bodies := []
	for body in get_tree().get_nodes_in_group("bodies"):
		if body is Node2D and scene.is_ancestor_of(body):
			var copy := (body as Node2D).duplicate()
			copy.set_meta("checkpoint_transform", (body as Node2D).global_transform)
			bodies.append(copy)
	data["bodies"] = bodies
	var blood := _blood(scene)
	if blood and blood.get("_img") is Image:
		data["blood"] = (blood.get("_img") as Image).duplicate()

	var game := {}
	for prop in GameManager.get_script().get_script_property_list():
		var name: String = prop.name
		if name.begins_with("_") or name in SKIP_GAME_VARS or not (prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		game[name] = GameManager.get(name)
	data["game"] = game
	data["music_layer"] = Music.layer
	# the story beats that have played (so a respawn doesn't play them again)
	var story := get_node_or_null("/root/Story")
	if story:
		data["story_fired"] = (story.get("_fired") as Dictionary).duplicate()

	for body in old_bodies:
		if is_instance_valid(body):
			body.free()
	saved = data
	Sfx.play("ui_checkpoint")


func _blood(scene: Node) -> BloodSystem:
	for node in scene.find_children("*", "", true, false):
		if node is BloodSystem:
			return node
	return null


# --- respawning -------------------------------------------------------------------------------

func _restore(scene: Node) -> void:
	var player := get_tree().get_first_node_in_group("player") as PlayerController
	if player == null:
		return
	# the dead stay dead (freed while alive, so they leave no second body)
	for path in saved.get("dead", []):
		var node := scene.get_node_or_null(path)
		if node:
			node.queue_free()
	for path in saved.get("doors", {}):
		var door := scene.get_node_or_null(path) as EnemyDoor
		if door:
			door.spawned = mini(saved.doors[path], door.enemies.size())

	for drop in saved.get("drops", []):
		WeaponPickup.drop(scene, drop.weapon, drop.mags, drop.position, true)

	# their bodies and the blood
	var blood := _blood(scene)
	var floor_parent: Node = blood.get_parent() if blood else scene
	for body in saved.get("bodies", []):
		if not is_instance_valid(body):
			continue
		var copy := (body as Node2D).duplicate()
		floor_parent.add_child(copy)
		if blood:
			floor_parent.move_child(copy, blood.get_index() + 1)
		copy.global_transform = body.get_meta("checkpoint_transform")
	if blood and saved.has("blood"):
		var image: Image = (saved.blood as Image).duplicate()
		var current = blood.get("_img")
		if current is Image and (current as Image).get_size() == image.get_size():
			blood.set("_img", image)
			var texture = blood.get("_tex")
			if texture is ImageTexture:
				(texture as ImageTexture).update(image)

	# him
	player.global_position = saved.position
	player.rotation = saved.rotation
	player.health = saved.health
	for entry in saved.get("guns", []):
		if entry.kind != "pistol":
			player.give_gun(entry.kind)
		var gun := player.gun_node(entry.kind)
		if gun:
			gun.ammo = entry.ammo
			gun.reserve = entry.get("reserve", gun.reserve)
	player.switch_to(saved.get("gun", "pistol"))
	player.has_had_pot = saved.get("has_had_pot", false)

	# the pot
	var pot := Honeypot.find(get_tree())
	if pot and saved.has("pot_hp"):
		pot.hp = saved.pot_hp
		if saved.get("pot_carried", false):
			pot.global_position = player.global_position
			pot._pick_up(player)
		else:
			pot.global_position = saved.pot_position

	# the counters, the fight
	var game: Dictionary = saved.get("game", {})
	var fighting: bool = game.get("is_combat_active", false)
	for name in game:
		if name != "is_combat_active":
			GameManager.set(name, game[name])
	if fighting:
		GameManager.start_combat()

	# the music picks up at its layer, without counting the old kills again
	Music.set("_kills_seen", Music.call("_kill_count"))
	Music.set("_pending_flashes", 0)
	Music.set_layer(int(saved.get("music_layer", -1)))

	# the story: beats already played stay played, the pickup moment and the reactions to old
	# kills don't come again
	var story := get_node_or_null("/root/Story")
	if story:
		var fired: Dictionary = (story.get("_fired") as Dictionary)
		fired.merge(saved.get("story_fired", {}), true)
		story.set("_had_pot", player.has_had_pot)
		var patients = GameManager.get("patients_killed")
		if patients is int:
			story.set("_patients_seen", patients)

	# the lights: on at once if he had the pot (no dark start, no wave)
	if player.has_had_pot:
		for node in scene.find_children("*", "", true, false):
			if node.get_script() and node.has_method("start_wave"):
				node.start_wave(player.global_position)
				node.set("wave_clock", 999.0)
