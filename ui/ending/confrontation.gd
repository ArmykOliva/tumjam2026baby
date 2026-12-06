class_name Confrontation
extends CanvasLayer
## The end (narrative.md, Ending). He walks out of the exit with the pot, and the other (his alter
## ego) is standing out there in the void under one cold light. Two endings with him:
##   bad (she is dead): "I'm sorry. The honeypot, it's..." "YOU IDIOT!" ... "HAHAHA! You have NO
##     idea what you've done!" The reveal, then the replay. After it: "..." "You couldn't bear the
##     weight of your own suffering, so you spilled it onto everyone around you. And all of that
##     for nothing." "I'm sorry..." He raises a gun on him: "You won't fail us again." The scene
##     flickers and the other is gone: he is alone with the gun at his own head. The bulb pops.
##     The shot, the blood turning to honey, the title.
##   neutral (she lives, others don't): police cars and officers behind the other (the pigs he
##     fought, until the real world shows them). "I did it! I got the honeypot!" "Good... I'm proud
##     of you." ... "No. Not after what you've done." The reveal, the replay. After it: "In your
##     desperate pursuit of happiness, you painted the walls with the blood of innocents." "It
##     didn't have to end this way." "Don't leave me... Not now!" The other flickers out: he stands alone
##     with the baby in his arms, the police closing in round him. The title.
## And on top, by what he did (judge()): every mother dead, the other starts after the replay with
## "What the fuck is wrong with you?"; everyone dead and the place smashed, the replay jumps at him
## at each mother, and he isn't sent off with the gun at first: "You are hungry.", and he eats her.
##   meet() (LevelExit) is the walk out and the first talk; watch() (Run) is the replay (no talk
##   over it, no skipping); resume() (Run) is after it.
## The good ending (LevelExit's "secret": nobody hurt, no fight): nobody is out there. "I did it! I
## got the honeypot!" ... nothing answers. She cries. "Honey?" as the real world flickers through,
## "What have I done..." "I'm sorry, Honey... Let's get you back." Then the reveal (the quiet
## one), the replay and the title (Run, outro()).
## The other is the plain art through ui/ending/alter_ego.gdshader (his dark and dither move, a
## haze drifts through him, smoke rises off him); the player's close-up through
## ui/ending/player_closeup.gdshader (the glints in his eyes won't sit still). His close-up grows
## with every line he says after the replay, the player's shrinks into the dark.
## Runs while the game is paused (the reveal and the replay pause it).

const GROUP := "confrontation"
const DIALOGUE := preload("res://dialogue/dialogue.tscn")
const PLAYER_FACE := "res://ui/ending/closeup_player.png"
const OTHER_FACE := "res://ui/ending/closeup_other_%d.png"
## The grin with a gun up in his hand (the bad ending's last line, as he aims).
const OTHER_FACE_GUN := "res://ui/ending/closeup_other_gun.png"
const HIM_CARRYING := preload("res://aseprite/humans/player_pot_real.png")  # frame 0: her on his shoulder
const HIM_LOWERED := preload("res://aseprite/playerGunLowered_nopot.png")
const HIM_GUN_RAISE := preload("res://ui/ending/player_gun_raise.png")  # on the way up
const HIM_GUN_HEAD := preload("res://ui/ending/player_gun_head.png")
const OTHER_BODY := preload("res://ui/ending/other_topdown.png")
const OTHER_AIMING := preload("res://aseprite/playerHoldingGun_nopot.png")  # through his shader too
## The neutral ending's police: the pigs he fought until the real world shows who they are.
const POLICE_PIG := preload("res://aseprite/animals/pig_police.png")
const POLICE_REAL := preload("res://aseprite/humans/police.png")
const POLICE_CAR := preload("res://ui/ending/police_car.png")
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
## dead: "What the fuck is wrong with you?"), "massacre" (everyone is dead and three quarters of
## the place smashed: the replay jumps at him at each mother, "You are hungry.", and he eats her).
var verdict: String = ""
## Debug (V, Run): the next ending plays as this verdict.
static var force_verdict: String = ""
## He met the other at the door (meet()): the rest is watch() and resume().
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
var _moments: Array = []
var _replay: ReplayPlayer
var _worlds: TwoWorlds
var _police: Array[Sprite2D] = []
var _police_real: bool = false
var _sirens: Array[Sprite2D] = []
var _siren_t: float = 0.0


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
	_siren_t += delta
	var red_now := int(_siren_t * 5.0) % 2 == 0
	for i in _sirens.size():
		_sirens[i].visible = (i % 2 == 0) == red_now
	if _worlds and not _police.is_empty() and _worlds.is_real() != _police_real:
		_set_police_real(_worlds.is_real())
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

	# the other: there already, facing the door (the good ending: nobody is out there)
	var alone := ending == "secret"
	if not alone:
		_other = Sprite2D.new()
		_other.texture = OTHER_BODY
		_other.material = _alter_ego({"shade_base": 0.9, "shade_slope": Vector2(0.0, 0.8),
				"shade_centre": Vector2(0.5, 0.5), "haze_size": 8.0, "smoke_reach": 3.0, "smoke": 0.5})
		_other.modulate = Color(0.85, 0.85, 0.9)
		_other.global_position = other_at
		_other.rotation = (-out).angle()
		_other.scale = body_scale
		level.add_child(_other)
	for w in level.find_children("*", "TwoWorlds", true, false):
		_worlds = w as TwoWorlds
	if ending == "good":
		_spawn_police(level, door, out, body_scale)
	# one cold light over the two of them (over him alone)
	var centre := stop + out * 8.0 if alone else (stop + other_at) / 2.0
	_light = PointLight2D.new()
	_light.texture = _pool_texture(Color.WHITE, 128)
	_light.texture_scale = 1.6
	_light.color = Color(0.82, 0.87, 1.0)
	_light.energy = 0.0
	_light.global_position = centre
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
	push.tween_property(_cam, "global_position", centre, ZOOM_TIME)
	push.tween_property(_cam, "zoom", Vector2.ONE * ZOOM * (1.25 if alone else 1.0), ZOOM_TIME)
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

## The replay as it always was (the rewind, then the moments, the cold captions and the tags
## whispered in the world), with no one talking over it and nothing to skip. Everyone dead: at
## every mother he jumps at him.
func watch(replay: ReplayPlayer) -> void:
	_replay = replay
	replay.captions = true
	replay.skippable = false
	if verdict == "massacre":
		_moments = RunRecorder.best_moments()
		replay.caption_due.connect(_on_caption_due)


## A mother dies in the replay (her caption shows): in the massacre, he jumps at him.
func _on_caption_due(index: int) -> void:
	if verdict != "massacre" or index >= _moments.size():
		return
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
	face.material = _alter_ego({"keep_white": TEETH, "fray": 0.0, "mist": 0.0, "smoke": 0.0,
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


# --- 3. after the replay --------------------------------------------------------------------------

## Outside again, in the real world. Bad: the gun on him, the flicker, alone with it, the shot.
## Neutral: he leaves him, the police close in. Everyone dead: he eats her first, then the gun.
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
	if verdict == "massacre":
		await _talk(_massacre_talk())
		await _eat_her()
		await _alone_with_the_gun()
		await _the_shot()
	elif ending == "bad":
		await _talk(_gun_talk())
		await _alone_with_the_gun()
		await _the_shot()
	else:
		await _talk(_parting_talk())
		await _left_alone()
		await outro()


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
		left.material = _player_face
		if _lean > 0:
			_apply_lean(d, float(_lean), 0.0), CONNECT_ONE_SHOT)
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
		"lean", "lean2", "lean3":
			_lean_in(maxi(1, int(event_name.substr(4))))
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
		"cry":
			Sfx.play("baby_cry")
		"glimpse":
			_glimpse()


## "Honey?" (the good ending): the real world flickers through a few times, and what he holds
## in it is her. Then the delusion again, until the reveal.
func _glimpse() -> void:
	var level := get_tree().current_scene
	var body := _player.get("sprite") as Sprite2D if _player else null
	var him := Sprite2D.new()
	him.texture = HIM_CARRYING
	him.hframes = 2
	him.frame = 0
	him.light_mask = 0
	if body:
		him.global_transform = body.global_transform
	elif _player:
		him.global_position = _player.global_position
		him.rotation = _player.rotation
	him.visible = false
	level.add_child(him)
	var grade := RealGrade.make(self)
	grade.set_amount(0.0)
	# [real or not, hold (s)]
	for step: Array in [[true, 0.05], [false, 0.35], [true, 0.08], [false, 0.3], [true, 0.14], [false, 0.25],
			[true, 0.22], [false, 0.0]]:
		var real: bool = step[0]
		if _worlds:
			_worlds.set_state(1.0 if real else 0.0)
		grade.set_amount(1.0 if real else 0.0)
		him.visible = real
		if _player:
			_player.visible = not real
		_light.energy = 0.5 if real else 1.1
		if step[1] > 0.0:
			await _wait(step[1])
	him.queue_free()
	grade.queue_free()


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


## Neutral: police behind the other, guns on him; two cars parked behind them, their lights going.
func _spawn_police(level: Node, door: Vector2, out: Vector2, body_scale: Vector2) -> void:
	var side := out.orthogonal()
	for j in 2:
		var car := Sprite2D.new()
		car.texture = POLICE_CAR
		car.light_mask = 0
		car.global_position = door + out * 162.0 + side * (50.0 if j == 0 else -46.0)
		car.rotation = side.angle() * (1.0 if j == 0 else -1.0) + (0.5 if j == 0 else -0.4)
		level.add_child(car)
		for k in 2:
			# the light bar's glow: red one side, blue the other, taking turns
			var glow := Sprite2D.new()
			glow.texture = _pool_texture(Color.WHITE, 48)
			var add := CanvasItemMaterial.new()
			add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			glow.material = add
			glow.modulate = Color(1.0, 0.15, 0.15, 0.85) if k == 0 else Color(0.2, 0.35, 1.0, 0.85)
			glow.position = Vector2(-3.0, -4.0 if k == 0 else 4.0)
			glow.scale = Vector2(1.1, 1.1)
			car.add_child(glow)
			_sirens.append(glow)
	for i in 4:
		var cop := Sprite2D.new()
		cop.texture = POLICE_PIG
		cop.hframes = 2
		cop.frame = 0
		cop.light_mask = 0
		cop.scale = body_scale
		cop.global_position = door + out * (114.0 + (i % 2) * 6.0) + side * (-36.0 + 24.0 * i)
		cop.rotation = (door - cop.global_position).angle()
		level.add_child(cop)
		_police.append(cop)


## The police as the pigs he saw, or as who they are.
func _set_police_real(real: bool) -> void:
	_police_real = real
	for cop in _police:
		cop.texture = POLICE_REAL if real else POLICE_PIG
		cop.hframes = 2
		cop.frame = 0


## Neutral, the end: the other flickers out, and he stands there alone with her in his arms. The
## police close in round him, guns on him.
func _left_alone() -> void:
	var push := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	push.tween_property(_cam, "global_position", _him.global_position, 1.2)
	push.tween_property(_cam, "zoom", Vector2.ONE * 3.0, 1.2)
	await push.finished
	await _wait(0.4)
	for step: Array in [[false, 0.07], [true, 0.14], [false, 0.06], [true, 0.05], [false, 0.1], [true, 0.04],
			[false, 0.0]]:
		_other.visible = step[0]
		_light.energy = 1.1 if step[0] else 0.3
		if step[1] > 0.0:
			await _wait(step[1])
	_light.energy = 1.1
	await _wait(0.8)
	var him := _him.global_position
	var facing := Vector2.from_angle(_him.rotation)
	# the spots round him, and each one walks to the spot on his own side (nobody crosses), the
	# gun on him all the way
	var across := facing.orthogonal()
	var spots: Array[Vector2] = []
	for i in _police.size():
		spots.append(him + facing.rotated(-1.1 + 2.2 * i / maxf(1.0, _police.size() - 1.0)) * 44.0)
	spots.sort_custom(func(a: Vector2, b: Vector2) -> bool: return (a - him).dot(across) < (b - him).dot(across))
	var cops := _police.duplicate()
	cops.sort_custom(func(a: Sprite2D, b: Sprite2D) -> bool:
		return (a.global_position - him).dot(across) < (b.global_position - him).dot(across))
	var ring := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	for i in cops.size():
		var cop: Sprite2D = cops[i]
		var from := cop.global_position
		var to := spots[i]
		var turned_from := cop.rotation
		ring.tween_method(func(k: float) -> void:
			cop.global_position = from.lerp(to, k)
			var aim := (him - cop.global_position).angle()
			cop.rotation = lerp_angle(turned_from, aim, minf(1.0, k * 4.0)), 0.0, 1.0, 1.8)
	await ring.finished
	_beat_every = 0.6
	await _wait(2.8)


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
	# the bulb pops (no sound: it read as a second shot): a flare, then nearly nothing
	_beat_every = 0.35
	var pop := create_tween()
	pop.tween_property(_light, "energy", 2.4, 0.03)
	pop.tween_property(_light, "energy", 0.0, 0.06)
	pop.parallel().tween_property(_black, "color:a", 0.85, 0.09)
	await _wait(1.0)


## One step closer to him: his close-up grows and comes into focus, solid now (the holes, the
## smoke, the mist and the waver go); the player's shrinks and goes dark and soft. The picture is
## only made bigger, never zoomed inside its frame (that cut his head and doubled his eyes). It carries over into the next dialogue (_dialogue puts it back at once).
func _lean_in(steps: int = 1) -> void:
	if _talk_box == null or not is_instance_valid(_talk_box):
		return
	_lean += steps
	_apply_lean(_talk_box, float(_lean), 1.4, float(_lean - steps))


## The lean at step k on this dialogue, eased over `time` s (from step `from`; -1: k - 1).
func _apply_lean(box: Node, k: float, time: float, from: float = -1.0) -> void:
	box.call("set_person_look", "R", minf(1.35, 1.0 + 0.07 * k), 1.0, time)
	box.call("set_person_look", "L", maxf(0.7, 1.0 - 0.06 * k), maxf(0.35, 1.0 - 0.14 * k), time)
	if time <= 0.05:
		from = k
	elif from < 0.0:
		from = k - 1.0
	var t := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# from the shader's own values to solid in three steps
	for u: Array in [["fray", 0.4, 0.0], ["smoke", 0.8, 0.0], ["mist", 0.9, 0.0], ["haze", 1.1, 0.35],
			["waver", 1.0, 0.0]]:
		_ease_uniform(t, _other_face, u[0], lerpf(u[1], u[2], minf(1.0, from / 3.0)),
				lerpf(u[1], u[2], minf(1.0, k / 3.0)), time)
	_ease_uniform(t, _player_face, "blur", minf(1.0, 0.22 * from), minf(1.0, 0.22 * k), time)


func _ease_uniform(t: Tween, mat: ShaderMaterial, uniform: String, from: float, to: float, time: float) -> void:
	if mat == null:
		return
	t.tween_method(func(v: float) -> void: mat.set_shader_parameter(uniform, v), from, to, maxf(time, 0.01))


# --- what they say --------------------------------------------------------------------------------

func _face(n: int) -> String:
	return "<face_R " + OTHER_FACE % clampi(n, 0, 4) + ">"


func _cast(other_face: int) -> String:
	return "<define_L " + PLAYER_FACE + "><define_R " + OTHER_FACE % other_face + ">"


## Outside the door. He still thinks it's honey.
func _first_talk() -> String:
	if ending == "secret":
		return _good_talk()
	var t := _cast(0)
	if ending == "bad":
		t += "<person L><name YOU>I... I'm sorry.\nThe honeypot, it's...<next>"
		t += "<person R><name THE OTHER>" + _face(1) + "<event flicker>YOU IDIOT!\nTHIS WAS OUR ONLY CHANCE!<next>"
		t += "<person L><name YOU>Let me try again!\nThis time I'll-<next>"
		t += "<person R><name THE OTHER>" + _face(3) + "<event flicker>HAHAHA!\nYou have NO idea what you've done!<end>"
	else:
		t += "<person L><name YOU>I did it! I got the honeypot!<next>"
		t += "<person R><name THE OTHER>" + _face(1) + "Good...\nI'm proud of you.<next>"
		t += "<person L><name YOU>What now? I really like this honeypot...\nI think we should take her home, and...<next>"
		t += "<person L>...and it won't be like last time!<next>"
		t += "<person L>I can take care of it and... and-<next>"
		t += "<person R><name THE OTHER>" + _face(0) + "<event flicker>No.\nNot after what you've done.<end>"
	return t


## The good ending (nobody hurt): nobody is out there. She cries, and he sees her.
func _good_talk() -> String:
	var t := "<define_L " + PLAYER_FACE + ">"
	t += "<person L><name YOU>I did it! I got the honeypot!<next>"
	t += "<person R><name >...<next>"
	t += "<person L><name YOU>I got it! I... got it...<next>"
	t += "<person R><name HONEY><event cry>*cries*<next>"
	t += "<person L><name YOU>What..? Why are you..?<next>"
	t += "<person L><event glimpse><speed 0.08>Honey?<next>"
	t += "<person L>What have I done...<next>"
	t += "<person L>I'm sorry, Honey...\nSomething must've gotten into my head.<next>"
	t += "<person L>Let's get you back.<end>"
	return t


## Bad, after the replay: what it was all for, then he raises a gun on him. Every mother dead: he
## asks him first. He grows into the grin over it.
func _gun_talk() -> String:
	var t := _cast(4)
	if verdict == "innocents":
		t += "<person R><name THE OTHER><event lean2>What the fuck is wrong with you?<next>"
	t += "<person L><name YOU>...<next>"
	t += "<person R><name THE OTHER><event lean2>You couldn't bear the weight\nof your own suffering,<next>"
	t += "<person R>so you spilled it onto\neveryone around you.<next>"
	t += "<person R><event lean2>And all of that for nothing.<next>"
	t += "<person L><name YOU>I'm sorry...<next>"
	t += "<person R><name THE OTHER><face_R " + OTHER_FACE_GUN + "><event lean2><event other_aims><event baby_down>You won't fail us again.<end>"
	return t


## Neutral, after the replay: what he did, and he leaves him. Every mother dead: he asks him first.
## He grows into the grin over it.
func _parting_talk() -> String:
	var t := _cast(3)
	if verdict == "innocents":
		t += "<person R><name THE OTHER><event lean2>What the fuck is wrong with you?<next>"
	t += "<person R><name THE OTHER><event lean2>In your desperate pursuit\nof happiness,<next>"
	t += "<person R>you painted the walls\nwith the blood of innocents.<next>"
	t += "<person R><event lean2>" + _face(4) + "It didn't have to end this way.<next>"
	t += "<person L><name YOU>Don't leave me...\nNot now!<end>"
	return t


## Everyone dead, everything smashed, after the replay.
func _massacre_talk() -> String:
	var t := _cast(2)
	t += "<person R><name THE OTHER><event lean>You're absolutely insane.<next>"
	t += "<person R><event lean>You killed everyone.\nEvery single one of them.<next>"
	t += "<person R><event lean>" + _face(3) + "And you destroyed everything.<next>"
	t += "<person L><name YOU>...<next>"
	t += "<person R><name THE OTHER><event lean>Look at her.<event baby_down><next>"
	t += "<person R><event lean>" + _face(4) + "You are hungry.<end>"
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


## The ending's card, then the title and the menu (the secret ending comes straight here).
func outro(blood: Splatter = null) -> void:
	visible = true
	if _black.color.a < 1.0:
		var dark := create_tween()
		dark.tween_property(_black, "color", Color.BLACK, 0.6)
		await dark.finished
	# the ending's card on the black (BAD ENDING, NEUTRAL ENDING, GOOD ENDING?): the blood first goes
	if blood:
		var fade := create_tween()
		fade.tween_property(blood, "modulate:a", 0.0, 1.6)
		await fade.finished
		blood.visible = false
		blood = null
	await _show_ending_card()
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


# --- the ending card (FiahRose's) ----------------------------------------------------------------

## Which card for which ending: "good" is the one where the police close in.
const ENDING_CARDS := {
	"bad": preload("res://ui/ending_bad.png"),
	"good": preload("res://ui/ending_neutral.png"),
	"secret": preload("res://ui/ending_good.png"),
}
const CARD_FADE := 1.5
const CARD_HOLD := 3.0
## The cards are drawn at 1024 x 128: half that on the 640 x 360 screen.
const CARD_SCALE := 0.5

## The ending's card fades in on the black, stays, and fades out.
func _show_ending_card() -> void:
	# the game knows the ending (escape()); a confrontation that met him knows it too
	var game := get_node_or_null("/root/GameManager")
	var key: String = String(game.get("ending")) if game else ""
	if key == "" and met:
		key = ending
	if not ENDING_CARDS.has(key):
		return
	var texture: Texture2D = ENDING_CARDS[key]
	var card := TextureRect.new()
	card.texture = texture
	card.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.size = texture.get_size()
	card.scale = Vector2.ONE * CARD_SCALE
	var view := get_viewport().get_visible_rect().size
	card.position = ((view - texture.get_size() * CARD_SCALE) / 2.0).round()
	card.modulate.a = 0.0
	add_child(card)
	var t := create_tween()
	t.tween_property(card, "modulate:a", 1.0, CARD_FADE)
	t.tween_interval(CARD_HOLD)
	t.tween_property(card, "modulate:a", 0.0, CARD_FADE)
	await t.finished
	card.queue_free()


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
