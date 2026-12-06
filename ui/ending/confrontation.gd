class_name Confrontation
extends CanvasLayer
## The end (narrative.md, Ending). He walks out of the exit with the pot, and the other (his alter
## ego) is standing out there in the void, waiting under one cold light.
##   1. meet() (LevelExit): he walks out and stops in front of him, the camera closes in, they talk.
##      He still thinks it's honey. "Look at what you're holding." Then the reveal plays
##      (EndingReveal: the real world breaks through, the trail of the dead, the close-up of her).
##   2. The replay (Run): the other says each moment to his face, in the dialogue box with his
##      close-up, instead of the captions (commentate()).
##   3. resume() (Run): outside again, in the real world. The last talk: the other's close-up grows,
##      solid and sharp, leaning into his grin; the player's shrinks into the dark, out of focus. He
##      sets her down; the other raises a gun on him: "You won't fail us again." "I'm sorry..."
##      The scene flickers and the other is gone: he is alone with the gun at his own head. The
##      bulb pops. The shot: black, only the blood, running down; it turns to honey; the title;
##      the menu (outro()).
## The other is the plain art through ui/ending/alter_ego.gdshader (his dark and dither move, a
## haze drifts through him, smoke rises off him); the player's close-up through
## ui/ending/player_closeup.gdshader (the glints in his eyes won't sit still).
## The secret ending has no other: Run plays the reveal and the replay, then calls outro().
## Runs while the game is paused (the reveal and the replay pause it).

const GROUP := "confrontation"
const DIALOGUE := preload("res://dialogue/dialogue.tscn")
const PLAYER_FACE := "res://ui/ending/closeup_player.png"
const OTHER_FACE := "res://ui/ending/closeup_other_%d.png"
const HIM_CARRYING := preload("res://aseprite/humans/player_pot_real.png")  # frame 0: her on his shoulder
const HIM_LOWERED := preload("res://aseprite/playerGunLowered_nopot.png")
const HIM_GUN_RAISE := preload("res://ui/ending/player_gun_raise.png")  # on the way up
const HIM_GUN_HEAD := preload("res://ui/ending/player_gun_head.png")
const OTHER_BODY := preload("res://ui/ending/other_topdown.png")
const OTHER_AIMING := preload("res://aseprite/playerHoldingGun_nopot.png")  # through his shader too
const ALTER_EGO := preload("res://ui/ending/alter_ego.gdshader")
const PLAYER_LOOK := preload("res://ui/ending/player_closeup.gdshader")
const LOGO := preload("res://ui/GameLogo.png")
const RING := preload("res://audio/sfx/tinnitus.wav")
const STATIC := "res://audio/sfx/obj_tv_static_loop.ogg"
const CHEWING := "res://audio/sfx/eat_chew.ogg"
const HEARTBEAT := preload("res://audio/sfx/heartbeat.wav")
const VOID_HUM := "res://audio/sfx/amb_void_loop.ogg"
const MENU := "res://ui/menu.tscn"
## The menu's own grey and its logo at half size (it draws at 1280x720): the title becomes the menu.
const MENU_GREY := Color(0.52, 0.52, 0.52)
const MENU_SIZE := Vector2i(1280, 720)  # ui/menu.gd DESIGN_SIZE
const MENU_PULSE_META := "menu_pulse"  # ui/menu.gd PULSE_META
## Out of the door (px from the doorway): where he stops, where the other stands.
const STOP_OUT := 26.0
const OTHER_OUT := 80.0
const WALK_TIME := 1.3
const ZOOM := 2.0
const ZOOM_TIME := 1.6
## How close the camera is on him at the end, when the gun is at his head.
const GUN_ZOOM := 5.5
## The close-ups stand partly off the screen edges.
const PERSON_X := -0.11
## The teeth in his close-up (uv) that stay white.
const TEETH := Vector4(0.39, 0.47, 0.625, 0.685)

var ending: String = "good"
## What he did, counted at the door (judge()): "" as usual, "innocents" (every mother in there is
## dead: he can't believe it, and the replay jumps at him at each of them), "massacre" (everyone is
## dead and three quarters of the place smashed: "You are hungry.", and he eats her).
var verdict: String = ""
## Debug (F8, Run): the next ending plays as this verdict.
static var force_verdict: String = ""
## He met the other at the door (meet()): the rest is commentate() and resume().
var met: bool = false
var harm: int = 0

var _black: ColorRect
var _player: PlayerController
var _pot: Node2D
var _cam: Camera2D
var _light: PointLight2D
var _other: Sprite2D
var _him: Sprite2D
var _baby: Sprite2D
var _heart: AudioStreamPlayer
var _hum: AudioStreamPlayer
var _beat_every: float = 1.3
var _beat_left: float = 0.4
var _beating: bool = false
var _talk_box: Node  # the dialogue on screen now
var _other_face: ShaderMaterial
var _player_face: ShaderMaterial
var _lean: int = 0
var _commentary: Node
var _moments: Array = []
var _commentary_text: String = ""
var _replay: ReplayPlayer
var _comment_at: int = -1
var _comment_want: int = 0
var _advancing: bool = false


static func find(tree: SceneTree) -> Confrontation:
	return tree.get_first_node_in_group(GROUP) as Confrontation


func setup(the_ending: String, the_harm: int) -> void:
	ending = the_ending
	harm = the_harm


func _init() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(GROUP)


func _ready() -> void:
	_black = ColorRect.new()
	_black.color = Color(0, 0, 0, 0)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_black.size = get_viewport().get_visible_rect().size
	add_child(_black)
	_heart = _audio(HEARTBEAT, -10.0)
	var hum_stream := load(VOID_HUM) as AudioStream
	if hum_stream is AudioStreamOggVorbis:
		(hum_stream as AudioStreamOggVorbis).loop = true
	_hum = _audio(hum_stream, -80.0)


func _audio(stream: AudioStream, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = "SFX"
	p.volume_db = db
	add_child(p)
	return p


func _process(delta: float) -> void:
	if not _beating:
		return
	_beat_left -= delta
	if _beat_left <= 0.0:
		_beat_left = _beat_every
		_heart.play()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


# --- 1. outside the door --------------------------------------------------------------------------

## He walks out of the exit and stops in front of the other; the camera closes in; they talk.
## Returns when the talk is over (LevelExit plays the reveal then).
func meet(player: PlayerController, pot: Node2D, exit: Node2D) -> void:
	met = true
	_player = player
	_pot = pot
	verdict = force_verdict if force_verdict != "" else judge(get_tree())
	print("Confrontation: verdict '%s'" % verdict)
	var tree := get_tree()
	tree.paused = true
	_hide_hud()
	var level := tree.current_scene
	var out := _outward(exit)
	var door := exit.global_position
	if player.global_position.distance_to(door) > 90.0:
		player.global_position = door - out * 14.0  # (F7 from anywhere: start at the door)
	_carry_pot()
	player.update_sprites(0.0)  # his drawing with her on his shoulder (F7 picks her up while paused)
	var stop := door + out * STOP_OUT
	var other_at := door + out * OTHER_OUT
	var body := player.get("sprite") as Sprite2D
	var body_scale := body.global_scale if body else Vector2.ONE

	# the other: there already, facing the door
	_other = Sprite2D.new()
	_other.texture = OTHER_BODY
	_other.material = _alter_ego({"shade_base": 0.9, "shade_slope": Vector2(0.0, 0.8),
			"shade_centre": Vector2(0.5, 0.5), "haze_size": 8.0, "smoke_reach": 3.0, "smoke": 0.5})
	_other.modulate = Color(0.85, 0.85, 0.9)
	_other.global_position = other_at
	_other.rotation = (-out).angle()
	_other.scale = body_scale
	level.add_child(_other)
	# one cold light over the two of them
	_light = PointLight2D.new()
	_light.texture = _pool_texture(Color.WHITE, 128)
	_light.texture_scale = 1.6
	_light.color = Color(0.82, 0.87, 1.0)
	_light.energy = 0.0
	_light.global_position = (stop + other_at) / 2.0
	level.add_child(_light)

	# the camera: from where the view is now, in on the two of them
	var seen := tree.root.get_viewport().get_camera_2d()
	_cam = Camera2D.new()
	_cam.process_mode = Node.PROCESS_MODE_ALWAYS
	level.add_child(_cam)
	_cam.global_position = seen.get_screen_center_position() if seen else player.global_position
	_cam.zoom = seen.zoom if seen else Vector2.ONE
	_cam.make_current()

	_hum.play()
	create_tween().tween_property(_hum, "volume_db", -18.0, 2.5)
	var walk := create_tween().set_parallel()
	walk.tween_property(_light, "energy", 1.1, 1.2)
	walk.tween_property(player, "rotation", _turn_to(player.rotation, out.angle()), 0.35)
	var from := player.global_position
	walk.tween_method(func(k: float) -> void:
		player.global_position = from.lerp(stop, k)
		_carry_pot(), 0.0, 1.0, WALK_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	var push := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	push.tween_property(_cam, "global_position", (stop + other_at) / 2.0, ZOOM_TIME)
	push.tween_property(_cam, "zoom", Vector2.ONE * ZOOM, ZOOM_TIME)
	await push.finished
	_beating = true
	await _wait(0.5)
	await _talk(_first_talk())
	_beating = false


## The pot stays on his shoulder as he walks and turns (the game is paused: nothing else moves
## it), drawn by his sprite. F7 picks it up while paused: its own update hasn't run yet.
func _carry_pot() -> void:
	if not is_instance_valid(_pot):
		return
	if _pot.has_method("_follow_carrier"):
		_pot.call("_follow_carrier")
	if _pot.has_method("_update_sprite"):
		_pot.call("_update_sprite", 0.0)  # hidden while carried, the crib's rails left behind


## Out of the doorway: the side with no floor.
func _outward(exit: Node2D) -> Vector2:
	var floor_l := get_tree().current_scene.get_node_or_null("Floor") as TileMapLayer
	var at := exit.global_position
	if floor_l:
		for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
			var inside := floor_l.get_cell_source_id(floor_l.local_to_map(floor_l.to_local(at - d * 24.0))) >= 0
			var outside := floor_l.get_cell_source_id(floor_l.local_to_map(floor_l.to_local(at + d * 24.0))) >= 0
			if inside and not outside:
				return d
	return Vector2.RIGHT.rotated(exit.global_rotation + PI / 2.0)


## "massacre": every mother and everyone else dead, and three quarters of the breakables smashed;
## "innocents": every mother dead; "" otherwise. Patients leave the tree when they die, enemies
## stay, dead.
static func judge(tree: SceneTree) -> String:
	var innocents := tree.get_nodes_in_group(Patient.GROUP).is_empty() and GameManager.patients_killed > 0
	if not innocents:
		return ""
	for e in tree.get_nodes_in_group("enemies"):
		if e is Enemy and (e as Enemy).current_state != Enemy.State.DEAD:
			return "innocents"
	var total := 0
	var broken := 0
	for b in tree.current_scene.find_children("*", "Breakable", true, false):
		total += 1
		broken += 1 if (b as Breakable).is_broken else 0
	return "massacre" if total > 0 and broken >= total * 0.75 else "innocents"


static func _turn_to(from: float, to: float) -> float:
	return from + wrapf(to - from, -PI, PI)


func _hide_hud() -> void:
	for node in get_tree().current_scene.find_children("*", "CanvasLayer", true, false):
		var l := node as CanvasLayer
		if l.layer > 0 and l != self and not is_ancestor_of(l) and not l is Voices:
			l.visible = false


# --- 2. the replay --------------------------------------------------------------------------------

## The replay's words are his: each moment's line in the dialogue box with his close-up, moved on
## by the footage (a click skips a moment there, and his line with it).
func commentate(replay: ReplayPlayer) -> void:
	replay.captions = false
	replay.skippable = false  # it plays as it is: clicking only broke it
	replay.rewind = false  # straight into the first moment, no run backwards over the dead
	var moments := RunRecorder.best_moments()
	var text := "<define_R " + OTHER_FACE % 1 + ">"
	for i in moments.size():
		var line := String(moments[i].get("comment", ""))
		if line == "":
			line = "..."
		var face := 3 if moments[i].get("worst", false) else (1 if i == 0 else 2)
		text += "<person R><name THE OTHER>" + _face(face) + line
		text += "<end>" if i == moments.size() - 1 else "<next>"
	_commentary_text = text
	_moments = moments
	_replay = replay
	_comment_at = -1
	_comment_want = 0
	replay.comment_due.connect(_on_comment_due)


func _on_comment_due(_comment: String, index: int) -> void:
	_comment_want = maxi(_comment_want, index)
	if _advancing or not is_instance_valid(_replay):
		return
	_advancing = true
	if _commentary == null:
		# his first word: the box comes up (in the replay: it hides the level's layers, and this
		# one goes with it)
		_commentary = _dialogue(_commentary_text, false)
		_replay.add_child(_commentary)
		_comment_at = 0
	while _comment_at < _comment_want and is_instance_valid(_commentary):
		await _next_line(_commentary)
		_comment_at += 1
	_advancing = false
	if verdict != "" and index < _moments.size():
		var key: Dictionary = _moments[index].get("key", {})
		if key.get("type", "") == "kill" and key.get("kind", "") == "patient":
			_jumpscare()


## A mother dies in the replay and he is in his face: his grin fills the screen, red, shaking,
## a bang and a burst of static. Half a second.
func _jumpscare() -> void:
	if not is_instance_valid(_replay):
		return
	var view := get_viewport().get_visible_rect().size
	var layer := CanvasLayer.new()
	layer.layer = 60
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_replay.add_child(layer)
	var red := ColorRect.new()
	red.color = Color(0.5, 0.0, 0.02, 0.9)
	red.size = view
	red.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(red)
	var face := TextureRect.new()
	face.texture = load(OTHER_FACE % 4)
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_SCALE
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.material = _alter_ego({"keep_white": TEETH, "zoom": 1.3, "fray": 0.0, "mist": 0.0, "smoke": 0.0,
			"waver": 2.0, "haze": 0.5})
	face.size = Vector2.ONE * view.y * 1.5
	var home := (view - face.size) / 2.0 + Vector2(0.0, face.size.y * 0.06)
	face.position = home
	layer.add_child(face)
	Sfx.play("ending_impact", null, 6.0)
	var noise := _audio(load(STATIC), 2.0)
	noise.play()
	var t := 0.0
	while t < 0.5:
		await get_tree().process_frame
		t += get_process_delta_time()
		face.position = home + Vector2(randf_range(-14.0, 14.0), randf_range(-10.0, 10.0))
		red.color.a = 0.9 if randf() < 0.7 else 0.4
		face.modulate = Color(1.0, 0.75, 0.75) if randf() < 0.5 else Color.WHITE
	noise.stop()
	noise.queue_free()
	layer.queue_free()


## The rest of the line, then the next one.
func _next_line(d: Node) -> void:
	if not is_instance_valid(d):
		return
	if bool(d.get("_typing")):
		d.call("advance")
		await get_tree().process_frame
	if is_instance_valid(d):
		d.call("advance")
		await get_tree().process_frame


# --- 3. after the replay --------------------------------------------------------------------------

## Outside again, in the real world: the last talk, the gun, the shot, the end.
func resume() -> void:
	visible = true
	_black.color = Color.BLACK
	_show_world()
	RealGrade.make(self)
	_beat_every = 1.0
	_beating = true
	var music := get_node_or_null("/root/Music")
	if music and music.has_method("_fade_out_all"):
		music.call("_fade_out_all", 1.6)
	await _wait(0.4)
	var fade := create_tween()
	fade.tween_property(_black, "color:a", 0.0, 1.2)
	await fade.finished
	await _wait(0.4)
	await _talk(_last_talk())
	if verdict == "massacre":
		await _eat_her()
	await _alone_with_the_gun()
	await _the_shot()


## What the replay hid comes back, the way it is now. He and she are drawn here from now on.
func _show_world() -> void:
	var tree := get_tree()
	var level := tree.current_scene
	for group in ["enemies", Patient.GROUP, "bodies", "gibs"]:
		for node in tree.get_nodes_in_group(group):
			if node is CanvasItem:
				(node as CanvasItem).visible = true
	for node in level.find_children("*", "BloodSystem", true, false):
		(node as CanvasItem).visible = true
	if _cam:
		_cam.make_current()
	var body := _player.get("sprite") as Sprite2D if _player else null
	_him = Sprite2D.new()
	_him.texture = HIM_CARRYING
	_him.hframes = 2
	_him.frame = 0
	if body:
		_him.global_transform = body.global_transform
	elif _player:
		_him.global_position = _player.global_position
	# plain drawings, no normal maps: out of the lights, or the cold light burns them white
	_him.light_mask = 0
	level.add_child(_him)
	_baby = Sprite2D.new()
	_baby.light_mask = 0
	_baby.texture = EndingReveal.baby_texture(harm)
	_baby.scale = _him.scale * 0.8
	_baby.visible = false
	var side := Vector2.from_angle(_him.rotation + PI / 2.0)
	_baby.global_position = _him.global_position + side * 14.0 - Vector2.from_angle(_him.rotation) * 4.0
	_baby.rotation = _him.rotation - 0.5
	level.add_child(_baby)
	level.move_child(_baby, _him.get_index())
	if _player:
		_player.visible = false
	if is_instance_valid(_pot):
		_pot.visible = false


# --- talking --------------------------------------------------------------------------------------

func _dialogue(text: String, clicks: bool) -> Node:
	var d := DIALOGUE.instantiate()
	d.dialogue_text = text
	d.next_scene = ""
	d.layer = 40
	d.process_mode = Node.PROCESS_MODE_ALWAYS
	d.set("person_x_ratio", PERSON_X)
	d.set("takes_clicks", clicks)
	d.event.connect(_on_event)
	d.ready.connect(func() -> void:
		var right := d.get("right_person") as TextureRect
		var left := d.get("left_person") as TextureRect
		_other_face = _alter_ego({"keep_white": TEETH})
		right.material = _other_face
		_player_face = ShaderMaterial.new()
		_player_face.shader = PLAYER_LOOK
		left.material = _player_face, CONNECT_ONE_SHOT)
	return d


func _talk(text: String) -> void:
	var d := _dialogue(text, true)
	add_child(d)
	_talk_box = d
	await d.dialogue_finished
	_talk_box = null
	d.queue_free()


func _on_event(event_name: String) -> void:
	match event_name:
		"flicker":
			var t := create_tween()
			for i in 3:
				t.tween_property(_light, "energy", 0.15, 0.04)
				t.tween_property(_light, "energy", 1.1, 0.06)
		"lean":
			_lean_in()
		"baby_down":
			# he sets her down on the ground beside him
			_him.texture = HIM_LOWERED
			_him.hframes = 1
			_him.frame = 0
			_baby.visible = true
			_baby.modulate.a = 0.0
			create_tween().tween_property(_baby, "modulate:a", 1.0, 0.3)
		"other_aims":
			# he raises a gun on him
			_other.texture = OTHER_AIMING
			Sfx.play("slide_rack")
			_beat_every = 0.6


## "You are hungry." He bends over her on the ground and eats: bites, blood flying, the chewing
## and the tearing, the camera close on it, shaking. Then he straightens up, and she is gone.
func _eat_her() -> void:
	var level := get_tree().current_scene
	var her := _baby.global_position
	var push := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	push.tween_property(_cam, "global_position", _him.global_position.lerp(her, 0.5), 1.2)
	push.tween_property(_cam, "zoom", Vector2.ONE * GUN_ZOOM, 1.2)
	await push.finished
	await _wait(0.5)
	# down over her
	var toward := her - _him.global_position
	var bend := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	bend.tween_property(_him, "rotation", _turn_to(_him.rotation, toward.angle()), 0.5)
	bend.tween_property(_him, "global_position", _him.global_position + toward * 0.55, 0.7)
	await bend.finished
	var blood := BloodDrops.new()
	level.add_child(blood)
	level.move_child(blood, _baby.get_index())
	blood.global_position = her
	var chew := _audio(load(CHEWING), -1.0)
	chew.play()
	Sfx.play("eat_tear", null, 2.0)
	_beat_every = 0.45
	var dir := Vector2.from_angle(_him.rotation)
	var rest := _him.global_position
	for i in 10:
		# a bite: he jerks down into her, and the blood flies
		var jerk := create_tween()
		jerk.tween_property(_him, "global_position", rest + dir * 2.5, 0.05)
		jerk.tween_property(_him, "global_position", rest, 0.14)
		blood.burst(randi_range(8, 16), dir)
		_baby.scale *= 0.9
		_baby.modulate = _baby.modulate.lerp(Color(0.55, 0.08, 0.08), 0.25)
		_shake(1.2)
		if i % 3 == 1:
			Sfx.play("eat_wet", null, -1.0)
		if i % 2 == 0:
			Sfx.play("corpse_punch", null, -5.0, 0.75)
		await _wait(randf_range(0.36, 0.58))
	_baby.visible = false
	create_tween().tween_property(chew, "volume_db", -40.0, 1.2)
	await _wait(1.0)
	chew.stop()
	# he straightens up
	var up := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	up.tween_property(_him, "global_position", rest - toward * 0.3, 0.8)
	await up.finished
	await _wait(1.0)


## A few frames of the camera jolting (px).
func _shake(amount: float) -> void:
	for i in 5:
		_cam.offset = Vector2(randf_range(-amount, amount), randf_range(-amount, amount))
		await get_tree().process_frame
	_cam.offset = Vector2.ZERO


## The other holds the gun on him, and the scene flickers: the other blinks out, and the gun was in
## his own hand all along, coming up to his own head. He is alone under the light. The camera
## closes in on him. Then the bulb pops.
func _alone_with_the_gun() -> void:
	_beat_every = 0.5
	var push := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	push.tween_property(_cam, "global_position", _him.global_position.lerp(_other.global_position, 0.2), 1.2)
	push.tween_property(_cam, "zoom", Vector2.ONE * GUN_ZOOM, 1.2)
	await push.finished
	await _wait(0.4)
	# [the other there, his pose, hold (s)]
	for step: Array in [[false, HIM_LOWERED, 0.07], [true, HIM_LOWERED, 0.14], [false, HIM_GUN_RAISE, 0.06],
			[true, HIM_GUN_RAISE, 0.05], [false, HIM_GUN_RAISE, 0.12], [true, HIM_GUN_HEAD, 0.04],
			[false, HIM_GUN_HEAD, 0.0]]:
		_other.visible = step[0]
		_light.energy = 1.1 if step[0] else 0.3
		_him.texture = step[1]
		_him.hframes = 1
		_him.frame = 0
		if step[2] > 0.0:
			await _wait(step[2])
	_light.energy = 1.1
	# alone, the gun at his head; the view settles on him
	create_tween().tween_property(_cam, "global_position", _him.global_position, 1.0) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await _wait(1.4)
	# the bulb pops: a flare, then nearly nothing
	Sfx.play("obj_break_lamp")
	_beat_every = 0.35
	var pop := create_tween()
	pop.tween_property(_light, "energy", 2.4, 0.03)
	pop.tween_property(_light, "energy", 0.0, 0.06)
	pop.parallel().tween_property(_black, "color:a", 0.85, 0.09)
	await _wait(1.0)


## One step closer to him: his close-up grows and comes into focus, solid now (the holes, the
## smoke, the mist and the waver go), and leans into the grin; the player's shrinks and goes dark and soft.
func _lean_in() -> void:
	if _talk_box == null:
		return
	_lean += 1
	var k := float(_lean)
	_talk_box.call("set_person_look", "R", minf(1.35, 1.0 + 0.07 * k), 1.0, 1.4)
	_talk_box.call("set_person_look", "L", maxf(0.7, 1.0 - 0.06 * k), maxf(0.35, 1.0 - 0.14 * k), 1.4)
	var t := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# from the shader's own values to solid in three steps
	for u: Array in [["fray", 0.4, 0.0], ["smoke", 0.8, 0.0], ["mist", 0.9, 0.0], ["haze", 1.1, 0.35],
			["waver", 1.0, 0.0]]:
		_ease_uniform(t, _other_face, u[0], lerpf(u[1], u[2], minf(1.0, (k - 1.0) / 3.0)),
				lerpf(u[1], u[2], minf(1.0, k / 3.0)))
	_ease_uniform(t, _other_face, "zoom", minf(1.6, 1.0 + 0.12 * (k - 1.0)), minf(1.6, 1.0 + 0.12 * k))
	_ease_uniform(t, _player_face, "blur", minf(1.0, 0.22 * (k - 1.0)), minf(1.0, 0.22 * k))


func _ease_uniform(t: Tween, mat: ShaderMaterial, uniform: String, from: float, to: float) -> void:
	if mat == null:
		return
	t.tween_method(func(v: float) -> void: mat.set_shader_parameter(uniform, v), from, to, 1.4)


# --- what they say --------------------------------------------------------------------------------

func _face(n: int) -> String:
	return "<face_R " + OTHER_FACE % clampi(n, 0, 4) + ">"


func _cast(other_face: int) -> String:
	return "<define_L " + PLAYER_FACE + "><define_R " + OTHER_FACE % other_face + ">"


## Outside the door. He still thinks it's honey.
func _first_talk() -> String:
	var t := _cast(0)
	if harm >= 4:
		t += "<person L><name YOU>I... I'm sorry.\nThe honeypot, it's...<next>"
		t += "<person R><name THE OTHER>" + _face(1) + "<event flicker>YOU IDIOT!\nTHIS WAS OUR ONLY CHANCE!<next>"
		t += "<person L><name YOU>Let me try again!\nThis time I'll-<next>"
		t += "<person R><name THE OTHER>" + _face(3) + "<event flicker>HAHAHA!\nYou have NO idea what you've done.<end>"
	else:
		t += "<person R><name THE OTHER>There you are.<next>"
		t += "<person R>" + _face(1) + "And you brought it back.\nIn one piece, this time.<next>"
		t += "<person L><name YOU>I did what you said.<next>"
		t += "<person R><name THE OTHER>" + _face(2) + "You always do.<next>"
		t += "<person R>" + _face(3) + "<event flicker>HAHAHA.\nYou have NO idea what you've done.<end>"
	return t


## After the replay: he leans in with every line, raises a gun on him, and the player gives in.
func _last_talk() -> String:
	var t := _cast(2)
	t += "<person L><name YOU>I...<next>"
	if verdict != "":
		t += "<person R><name THE OTHER>" + _face(0) + "<event flicker>What the fuck is wrong with you?<next>"
	if verdict == "massacre":
		t += "<person R><event lean>" + _face(1) + "You're absolutely insane.<next>"
		t += "<person R><event lean>You killed everyone.\nEvery single one of them.<next>"
		t += "<person R><event lean>" + _face(2) + "And you destroyed everything.<next>"
		t += "<person L><name YOU>...<next>"
		t += "<person R><name THE OTHER><event lean>" + _face(3) + "Look at her.<event baby_down><next>"
		t += "<person R><event lean>" + _face(4) + "You are hungry.<end>"
		return t
	t += "<person R><name THE OTHER><event lean>" + _face(3) + "You couldn't bear your own suffering.\nSo you spilled it onto everyone around you.<next>"
	if harm >= 4:
		t += "<person R><event lean>And all of that for nothing.<event baby_down>\nLook at her.<next>"
	else:
		t += "<person R><event lean>And all of that for nothing.<event baby_down>\nShe'll grow up anyway. Just not with you.<next>"
	t += "<person L><name YOU>You did this.\nYou and that pill.<next>"
	t += "<person R><name THE OTHER><event lean>" + _face(4) + "I'm not even here.\nI'm the part of you that wanted it.<next>"
	t += "<person R><event lean><event other_aims>You won't fail us again.<next>"
	t += "<person L><name YOU>I'm sorry...<end>"
	return t


# --- the end --------------------------------------------------------------------------------------

func _the_shot() -> void:
	await _wait(0.5)
	_beating = false
	# the shot: one white frame and then nothing
	Sfx.play("pistol_shot", null, 4.0)
	var white := ColorRect.new()
	white.color = Color.WHITE
	white.size = _black.size
	white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(white)
	_black.color = Color.BLACK
	_hum.stop()
	await _wait(0.06)
	white.queue_free()
	var ring := _audio(RING, 0.0)
	ring.play()
	create_tween().tween_property(ring, "volume_db", -40.0, 6.0)
	var blood := Splatter.new()
	blood.position = _black.size / 2.0 + Vector2(-20, -10)
	add_child(blood)
	await _wait(2.2)
	# the blood turns to honey
	await blood.turn(2.4)
	await _wait(0.8)
	await outro(blood)


## The title and the menu (the secret ending comes straight here).
func outro(blood: Splatter = null) -> void:
	visible = true
	if _black.color.a < 1.0:
		var dark := create_tween()
		dark.tween_property(_black, "color", Color.BLACK, 0.6)
		await dark.finished
	# The title is the menu's own: drawn at the menu's size (it draws at 1280x720, the game at
	# 640x360), in the same place, moving the same way, so when the menu takes over it simply is
	# the menu. The screen is all black here: nothing else shows the switch.
	var win := get_window()
	var was := Vector2(win.content_scale_size)
	if was.x > 0.0 and was.x < MENU_SIZE.x:
		win.content_scale_size = MENU_SIZE
		var k := Vector2(MENU_SIZE) / was
		_black.size = Vector2(MENU_SIZE)
		if blood:
			blood.position *= k
			blood.scale *= k
	var title := MenuTitle.new()
	title.setup(LOGO, Vector2(MENU_SIZE))
	title.modulate.a = 0.0
	add_child(title)
	var t := create_tween().set_parallel()
	t.tween_property(title, "modulate:a", 1.0, 1.8).set_delay(0.4)
	t.tween_property(_black, "color", MENU_GREY, 2.2)
	if blood:
		t.tween_property(blood, "modulate:a", 0.0, 1.6)
	await t.finished
	await _wait(1.6)
	Engine.set_meta(MENU_PULSE_META, title.pulse)  # the menu's logo sways on from here
	var game := get_node_or_null("/root/GameManager")
	if game:
		game.call("reset_run")
	var checkpoint := get_node_or_null("/root/Checkpoint")
	if checkpoint:
		checkpoint.call("clear")
	get_tree().paused = false
	get_tree().change_scene_to_file(MENU)


# --- helpers --------------------------------------------------------------------------------------

## The other's look (alter_ego.gdshader), with these uniforms changed.
func _alter_ego(params: Dictionary = {}) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = ALTER_EGO
	for key: String in params:
		mat.set_shader_parameter(key, params[key])
	return mat


func _pool_texture(colour: Color, size: int) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	gradient.colors = PackedColorArray([colour, Color(colour, colour.a * 0.55), Color(colour, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.width = size
	tex.height = size
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	return tex


## Blood from her, in world pixels: drops flung out from each bite that skid to a stop and stay, and a
## pool under her that grows with every bite. Out of the lights, like his drawing.
class BloodDrops extends Node2D:
	const DARK := Color8(90, 6, 12)
	const RED := Color8(150, 18, 26)
	var _drops: Array = []  # [pos, vel]
	var _pool: float = 2.0

	func _init() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		light_mask = 0
		z_index = 0

	func burst(count: int, away: Vector2) -> void:
		_pool += 0.7
		for i in count:
			var dir := away.rotated(randf_range(-1.4, 1.4)).normalized()
			_drops.append([Vector2.ZERO, dir * randf_range(20.0, 75.0)])
		queue_redraw()

	func _process(delta: float) -> void:
		var moving := false
		for d in _drops:
			var v: Vector2 = d[1]
			if v.length() > 0.5:
				d[0] += v * delta
				d[1] = v * maxf(0.0, 1.0 - 7.0 * delta)
				moving = true
		if moving:
			queue_redraw()

	func _draw() -> void:
		var r := int(_pool)
		for y in range(-r, r + 1):
			for x in range(-r - 1, r + 2):
				if Vector2(x * 0.8, y).length() <= _pool:
					draw_rect(Rect2(Vector2(x, y), Vector2.ONE), DARK)
		for d in _drops:
			draw_rect(Rect2((d[0] as Vector2).floor(), Vector2.ONE), RED)


## The menu's logo as the menu draws it (ui/menu.gd): centred, swaying side to side, with three
## darker copies under it sliding the other way (the Hotline Miami echo). Same numbers as there.
class MenuTitle extends Control:
	const WOBBLE := 24.0
	const SPEED := 2.0
	const ECHO_PHASE := 3.0 * PI / 2.0
	## darkness, swing, drop (px)
	const ECHOES := [[0.12, 50.0, 35.0], [0.25, 36.0, 30.0], [0.5, 18.0, 25.0]]
	var pulse: float = 0.0
	var _base: Vector2
	var _logo: TextureRect
	var _echoes: Array[TextureRect] = []

	func setup(texture: Texture2D, screen: Vector2) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_base = ((screen - texture.get_size()) / 2.0)
		for e in ECHOES:
			var echo := _rect(texture)
			echo.modulate = Color(e[0], e[0], e[0])
			_echoes.append(echo)
		_logo = _rect(texture)
		_place()

	func _rect(texture: Texture2D) -> TextureRect:
		var r := TextureRect.new()
		r.texture = texture
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(r)
		return r

	func _process(delta: float) -> void:
		pulse += delta
		_place()

	func _place() -> void:
		var wobble := sin(pulse * SPEED) * WOBBLE
		_logo.position = _base + Vector2(wobble, 0.0)
		for i in _echoes.size():
			var e: Array = ECHOES[i]
			_echoes[i].position = _base + Vector2(sin(pulse * SPEED + ECHO_PHASE) * float(e[1]) + wobble, float(e[2]))


## The blood on the black: a burst, flung drops and streaks, drips running down. Drawn in 2 px
## pixels; turn() takes it from blood to honey.
class Splatter extends Node2D:
	const PX := 2.0
	const RED := [Color8(70, 6, 12), Color8(120, 14, 24), Color8(170, 32, 40)]
	const GOLD := [Color8(150, 92, 0), Color8(214, 150, 0), Color8(255, 217, 26)]
	var _cells: Dictionary = {}  # Vector2i -> tone 0..2
	var _drips: Array = []  # [x cell, top cell, length now, length max, speed, width]
	var _honey: float = 0.0
	var _t: float = 0.0

	func _ready() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 6661
		# the burst: overlapping round blobs
		var blobs: Array = []
		for i in 22:
			var a := rng.randf() * TAU
			var d := rng.randf_range(0.0, 16.0)
			blobs.append([Vector2(cos(a), sin(a)) * d, rng.randf_range(5.0, 13.0)])
		for y in range(-34, 35):
			for x in range(-40, 41):
				var p := Vector2(x, y)
				var best := -1.0
				for b in blobs:
					var k: float = 1.0 - p.distance_to(b[0]) / b[1]
					best = maxf(best, k)
				if best > 0.0:
					_cells[Vector2i(x, y)] = 2 if best > 0.55 and rng.randf() < 0.15 else (1 if best > 0.18 else 0)
		# flung drops and streaks, thrown outward (more to the right: the shot went that way)
		for i in 90:
			var a := rng.randf() * TAU
			var dir := Vector2(cos(a), sin(a))
			if dir.x < 0.0 and rng.randf() < 0.4:
				dir.x = -dir.x
			var dist := rng.randf_range(20.0, 95.0)
			var r := rng.randf_range(0.6, 2.6) * (1.0 - dist / 140.0)
			var c := dir * dist
			for y in range(int(c.y - r) - 1, int(c.y + r) + 2):
				for x in range(int(c.x - r) - 1, int(c.x + r) + 2):
					if Vector2(x, y).distance_to(c) <= r:
						_cells[Vector2i(x, y)] = 1
		for i in 14:
			var a := rng.randf() * TAU
			var dir := Vector2(cos(a), sin(a))
			var length := rng.randf_range(18.0, 60.0)
			for s in int(length):
				var w := 1.4 * (1.0 - s / length)
				var c := dir * (14.0 + s)
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						if Vector2(dx, dy).length() <= w:
							_cells[Vector2i(c) + Vector2i(dx, dy)] = 0 if s > length * 0.6 else 1
		# drips: from the bottom of the burst, running down
		for i in 11:
			var x := rng.randi_range(-26, 26)
			var top := 0
			for y in range(34, -1, -1):
				if _cells.has(Vector2i(x, y)):
					top = y
					break
			_drips.append([x, top, 0.0, rng.randf_range(16.0, 70.0), rng.randf_range(5.0, 16.0), rng.randi_range(1, 2)])
		scale = Vector2(0.7, 0.7)
		create_tween().tween_property(self, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	## Blood to honey over `seconds`.
	func turn(seconds: float) -> void:
		var t := create_tween()
		t.tween_property(self, "_honey", 1.0, seconds).set_trans(Tween.TRANS_SINE)
		await t.finished

	func _process(delta: float) -> void:
		_t += delta
		for d in _drips:
			d[2] = minf(d[3], d[2] + d[4] * delta * (1.0 - d[2] / d[3] * 0.7))
		queue_redraw()

	func _colour(tone: int) -> Color:
		return (RED[tone] as Color).lerp(GOLD[tone], _honey)

	func _draw() -> void:
		var tones := [_colour(0), _colour(1), _colour(2)]
		for c in _cells:
			draw_rect(Rect2(Vector2(c) * PX, Vector2(PX, PX)), tones[_cells[c]])
		for d in _drips:
			var x: int = d[0]
			var top: int = d[1]
			var length: float = d[2]
			var w: int = d[5]
			draw_rect(Rect2(Vector2(x, top) * PX, Vector2(w, length) * PX), tones[1])
			draw_rect(Rect2(Vector2(x, top + length) * PX, Vector2(w + 1, 2) * PX), tones[0])
