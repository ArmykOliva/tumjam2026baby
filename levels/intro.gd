extends Node2D
## The start of the game (narrative.md, Scene 1). Night, the street outside the hospital
## (levels/intro_street.tscn): him under a street lamp, the other a figure in the dark past its
## light.
##   1. Close on the pill in his hand (ui/intro/hand.png, pill.png). The voices: "honeypot..."
##   2. The street, from above. The conversation (dialogue/intro.txt, FiahRose's dialogue
##      system): his close-up in the light, the other's barely there in the dark.
##   3. The pill again: he swallows it. The screen warps, the colour drains into the delusion
##      look, the other is gone, it all goes white, and the hospital (levels/hospital.tscn) fades
##      in from white.
## Esc skips straight to the hospital.

## What is happening now (tests wait on it): "pill", "street", "dialogue", "swallow", "warp", "done".
signal step_changed(step: String)

const HOSPITAL := "res://levels/hospital.tscn"
const DIALOGUE := preload("res://dialogue/dialogue.tscn")
const DIALOGUE_FILE := "res://dialogue/intro.txt"
const ALTER_EGO := preload("res://ui/ending/alter_ego.gdshader")
const PLAYER_LOOK := preload("res://ui/ending/player_closeup.gdshader")
const BUZZ := preload("res://audio/sfx/light_hum_loop.ogg")
## The other's close-up: only just there in the dark.
const OTHER_LIGHT := 0.2
## The other on the street, in the dark (brighter only a touch when he speaks).
const OTHER_DARK := Color(0.32, 0.32, 0.38)

@onready var stage: Node2D = $Stage
@onready var him: Sprite2D = $Stage/Him
@onready var other: Sprite2D = $Stage/Other
@onready var lamp: PointLight2D = $Stage/LampLight
@onready var camera: Camera2D = $Stage/Camera
@onready var close_up: CanvasLayer = $CloseUp
@onready var hand: TextureRect = $CloseUp/Hand
@onready var pill: TextureRect = $CloseUp/Pill
@onready var warp_rect: ColorRect = $Warp/Rect
@onready var fade_rect: ColorRect = $Fade/Black
@onready var skip_label: Control = $Fade/Skip

var step: String = ""
var skipping: bool = false
var _dialogue: Node
var _hand_home: Vector2
var _pill_home: Vector2
var _lamp_energy: float = 1.0
var _buzz: AudioStreamPlayer


func _ready() -> void:
	var story := get_node_or_null("/root/Story")
	if story:
		story.new_game()
	fade_rect.color.a = 1.0
	close_up.visible = true
	warp_rect.visible = false
	_hand_home = hand.position
	_pill_home = pill.position
	_lamp_energy = lamp.energy
	other.modulate = OTHER_DARK
	_add_dust()
	_run()


func _set_step(s: String) -> void:
	step = s
	step_changed.emit(s)


func _run() -> void:
	# 1. the pill in his hand
	_set_step("pill")
	await _wait(0.5)
	await _fade_to(0.0, 1.6)
	_whisper("honeypot...", "center", true)
	await _wait(2.4)
	_whisper("sweet honeypot", "player")
	await _wait(1.6)
	_whisper("get the honeypot", "edge")
	await _wait(1.2)
	if skipping: return

	# 2. the street
	await _fade_to(1.0, 0.5)
	close_up.visible = false
	_set_step("street")
	_buzz = AudioStreamPlayer.new()
	_buzz.stream = BUZZ
	_buzz.bus = "SFX"
	_buzz.volume_db = -20.0
	add_child(_buzz)
	_buzz.play()
	_buzz.finished.connect(_buzz.play)  # round and round
	await _wait(0.4)
	await _fade_to(0.0, 1.4)
	await _wait(0.6)
	if skipping: return

	# the conversation: the view closes in on them slowly while they talk
	_set_step("dialogue")
	create_tween().tween_property(camera, "zoom", camera.zoom * 1.15, 14.0) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_dialogue = DIALOGUE.instantiate()
	_dialogue.dialogue_file = DIALOGUE_FILE
	_dialogue.next_scene = ""
	_dialogue.layer = 2
	_dialogue.set("person_x_ratio", -0.11)
	_dialogue.event.connect(_on_dialogue_event)
	_dialogue.focus_changed.connect(_on_focus)
	add_child(_dialogue)
	# his face in the light, the other's only just there in the dark
	(_dialogue.get("left_person") as CanvasItem).material = _look(PLAYER_LOOK)
	(_dialogue.get("right_person") as CanvasItem).material = _look(ALTER_EGO)
	_dialogue.call("set_person_look", "R", 1.0, OTHER_LIGHT, 0.0)
	await _dialogue.dialogue_finished
	if skipping: return
	var root := _dialogue.get_node("Root") as Control
	var out := create_tween()
	out.tween_property(root, "modulate:a", 0.0, 0.4)
	out.tween_callback(_dialogue.queue_free)
	_on_focus("L")
	await _wait(0.9)
	if skipping: return

	# 3. the pill: he takes it
	_set_step("swallow")
	await _fade_to(1.0, 0.45)
	close_up.visible = true
	hand.position = _hand_home
	pill.position = _pill_home
	pill.scale = Vector2(2, 2)
	pill.visible = true
	await _fade_to(0.0, 0.7)
	_whisper("take it", "center", true)
	await _wait(1.6)
	if skipping: return
	# up to his mouth
	Sfx.play("intro_pill")
	var lift := create_tween().set_parallel()
	lift.tween_property(pill, "position", _pill_home + Vector2(-4, -150), 0.55) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	lift.tween_property(pill, "scale", Vector2(3, 3), 0.55)
	lift.tween_property(hand, "position", _hand_home + Vector2(0, -26), 0.35) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await _wait(0.6)
	pill.visible = false
	var down := create_tween()
	down.tween_property(hand, "position", _hand_home + Vector2(0, 60), 0.6) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await _gulp()
	_whisper("good.", "player")
	await _wait(0.9)
	if skipping: return

	# the warp: back in the room, everything bends, the colour drains, the other is gone
	_set_step("warp")
	Sfx.play("intro_warp")
	close_up.visible = false
	warp_rect.visible = true
	var mat := warp_rect.material as ShaderMaterial
	var tw := create_tween().set_parallel()
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("warp", v), 0.0, 1.0, 3.6) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("drain", v), 0.0, 1.0, 2.6) \
		.set_delay(0.5)
	tw.tween_property(other, "modulate:a", 0.0, 2.2).set_delay(0.8)
	if _buzz:
		tw.tween_property(_buzz, "volume_db", -60.0, 3.0)
	_flicker(8)
	for i in 7:
		_whisper(["honeypot", "honeypot...", "sweet honeypot", "get the honeypot", "honeypot honeypot"][i % 5],
			["edge", "player", "edge", "top", "player"][i % 5], i == 3)
		await _wait(0.45)
		if skipping: return
	await _wait(0.4)
	tw = create_tween()
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("fade", v), 0.0, 1.0, 1.1)
	await _wait(1.3)
	if skipping: return
	_finish(Color.WHITE)


func _finish(color: Color) -> void:
	_set_step("done")
	var story := get_node_or_null("/root/Story")
	if story:
		story.fade_in_next_scene(color)
	get_tree().change_scene_to_file(HOSPITAL)


## Esc: straight to the hospital.
func skip() -> void:
	if skipping or step == "done":
		return
	skipping = true
	var tween := create_tween()
	tween.tween_property(fade_rect, "color:a", 1.0, 0.35)
	tween.tween_callback(_finish.bind(Color.BLACK))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		skip()


func _process(_delta: float) -> void:
	skip_label.modulate.a = 0.35 if step != "done" and not skipping else 0.0


# --- helpers ---------------------------------------------------------------------------------

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _fade_to(alpha: float, seconds: float) -> void:
	var tween := create_tween()
	tween.tween_property(fade_rect, "color:a", alpha, seconds)
	await tween.finished


func _whisper(line: String, where: String, big: bool = false) -> void:
	var story := get_node_or_null("/root/Story")
	if story == null:
		return
	var v: Voices = story.voices()
	if v:
		v.avoid_bottom = 84.0 if step == "dialogue" else 24.0
	story.whisper(line, where, big)


## He swallows: the close-up jolts.
func _gulp() -> void:
	Sfx.play("intro_gulp")
	var tween := create_tween()
	for offset in [Vector2(0, 3), Vector2(0, -2), Vector2(1, 1), Vector2.ZERO]:
		tween.tween_property(close_up, "offset", offset, 0.06)
	await tween.finished


## The street lamp flickers.
func _flicker(times: int) -> void:
	for i in times:
		lamp.energy = _lamp_energy * (0.2 if i % 2 == 0 else 1.0)
		await _wait(randf_range(0.04, 0.12) if i % 2 == 0 else randf_range(0.08, 0.5))
		if not is_inside_tree():
			return
	lamp.energy = _lamp_energy


## A close-up's shader (ui/ending): his eyes' glints, the other's smoke and haze.
func _look(shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat


func _on_dialogue_event(event_name: String) -> void:
	match event_name:
		"honey":
			_whisper("honeypot...", "top")
		"sweet":
			_whisper("sweet honeypot", "top")
			_whisper("honeypot", "edge")
		"flicker":
			_flicker(4)


## Whoever speaks is a little brighter (the other only a touch: he stays in the dark).
func _on_focus(side: String) -> void:
	var tween := create_tween().set_parallel()
	tween.tween_property(him, "modulate", Color.WHITE if side == "L" else Color(0.78, 0.76, 0.76), 0.3)
	tween.tween_property(other, "modulate", OTHER_DARK.lightened(0.12) if side == "R" else OTHER_DARK, 0.3)


## Dust (and the odd moth) drifting in the street lamp's light.
func _add_dust() -> void:
	var dust := CPUParticles2D.new()
	dust.name = "Dust"
	dust.position = lamp.position
	dust.z_index = 5
	dust.amount = 30
	dust.lifetime = 7.0
	dust.preprocess = 7.0
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	dust.emission_rect_extents = Vector2(44, 34)
	dust.direction = Vector2(0.3, 1)
	dust.spread = 180.0
	dust.gravity = Vector2(0, 0.6)
	dust.initial_velocity_min = 1.0
	dust.initial_velocity_max = 3.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.86, 0.6, 0.0))
	ramp.add_point(0.3, Color(1.0, 0.86, 0.6, 0.35))
	ramp.set_color(ramp.get_point_count() - 1, Color(1.0, 0.86, 0.6, 0.0))
	dust.color_ramp = ramp
	stage.add_child(dust)
	stage.move_child(dust, 1)
