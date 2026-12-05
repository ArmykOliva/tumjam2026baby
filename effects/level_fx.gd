class_name LevelFx
extends Node
## Hotline Miami style juice for a level. The Music autoload adds one to every level.
##   - The void: behind the level, wherever there's no building, bands and rings pump with the
##     music (faster and brighter with every music layer), flash on every kill and send a ring
##     out from where the body fell. In the real world it goes dark and still.
##   - The kill kick: a faint warm flash, the screen edges pulsing dark red and a small zoom punch. Kills close together
##     stack up.

const BACKDROP_SHADER := preload("res://effects/backdrop.gdshader")
const KILL_SHADER := preload("res://effects/kill_fx.gdshader")
const MAX_RIPPLES := 8
## How long kills keep stacking (s).
const COMBO_TIME := 1.6

var _backdrop: ShaderMaterial
var _kick: ShaderMaterial
var _kick_rect: ColorRect
var _clock := 0.0
var _flash := 0.0
var _vignette := 0.0
var _screen_flash := 0.0
var _combo := 0
var _combo_left := 0.0
var _ripples: Array[Vector4] = []
var _two_worlds: TwoWorlds
var _zoom_tween: Tween
var _zoom_base := Vector2.ONE
var _crosshair: Crosshair
var _shot_frame := -1
## The void's drone: a low hum under everything, very quiet, gone in the real world.
const DRONE_DB := -9.0
var _drone: AudioStreamPlayer


func _ready() -> void:
	name = "LevelFx"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_backdrop = _layer("Backdrop", -100, BACKDROP_SHADER)
	_kick = _layer("KillKick", 0, KILL_SHADER)
	_kick_rect = _kick.get_meta("rect")
	_kick_rect.visible = false
	for i in MAX_RIPPLES:
		_ripples.append(Vector4.ZERO)
	Music.kill.connect(_on_kill)
	# the crosshair: drawn on top of everything, the system cursor hidden in the level
	var top := CanvasLayer.new()
	top.name = "CrosshairLayer"
	top.layer = 100
	add_child(top)
	_crosshair = Crosshair.new()
	top.add_child(_crosshair)
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	if ResourceLoader.exists("res://audio/sfx/amb_void_loop.ogg"):
		var drone := load("res://audio/sfx/amb_void_loop.ogg") as AudioStreamOggVorbis
		drone.loop = true
		_drone = AudioStreamPlayer.new()
		_drone.name = "VoidDrone"
		_drone.stream = drone
		_drone.bus = "SFX"
		_drone.volume_db = DRONE_DB
		add_child(_drone)
		_drone.play()
	get_tree().node_added.connect(_on_node_added)
	for node in get_tree().current_scene.find_children("*", "Node", true, false):
		if node is TwoWorlds:
			_two_worlds = node
			break


func _process(delta: float) -> void:
	var intensity := Music.intensity()
	_clock += delta * (0.35 + 1.1 * intensity + 1.2 * Music.pulse * intensity)
	_flash = maxf(0.0, _flash - delta * 2.6)
	_vignette = maxf(0.0, _vignette - delta * 1.6)
	_screen_flash = maxf(0.0, _screen_flash - delta * 0.9)
	_combo_left -= delta
	if _combo_left <= 0.0:
		_combo = 0
	var view := get_viewport().get_visible_rect().size
	_backdrop.set_shader_parameter("size", view)
	_backdrop.set_shader_parameter("clock", _clock)
	_backdrop.set_shader_parameter("intensity", intensity)
	_backdrop.set_shader_parameter("pulse", Music.pulse)
	_backdrop.set_shader_parameter("flash", _flash)
	_backdrop.set_shader_parameter("real_amount", _two_worlds.real_amount if _two_worlds else 0.0)
	var packed := PackedVector4Array()
	for i in MAX_RIPPLES:
		var r := _ripples[i]
		if r.w > 0.0:
			r.z += delta
			if r.z > 1.2:
				r.w = 0.0
			_ripples[i] = r
		packed.append(r)
	_backdrop.set_shader_parameter("ripples", packed)
	if _drone:
		var real := _two_worlds.real_amount if _two_worlds else 0.0
		_drone.volume_db = DRONE_DB + linear_to_db(maxf(0.001, (1.0 - real) * (0.75 + 0.25 * intensity)))
	var kicking := _vignette > 0.01 or _screen_flash > 0.01
	_kick_rect.visible = kicking
	if kicking:
		_kick.set_shader_parameter("vignette", _vignette)
		_kick.set_shader_parameter("flash", _screen_flash)


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE  # menus get their cursor back


## The player's bullets (player_bullets layer, 5): the crosshair kicks; a hit on someone marks it.
func _on_node_added(node: Node) -> void:
	if node is Bullet and (node as Bullet).get_collision_layer_value(5):
		if _shot_frame != Engine.get_process_frames():  # a shotgun's pellets kick once
			_shot_frame = Engine.get_process_frames()
			_crosshair.shot(1.0)
		(node as Bullet).body_entered.connect(func(body: Node2D) -> void:
			if body is Enemy or body is Patient:
				_crosshair.hit())


func _on_kill(world_position: Vector2) -> void:
	_crosshair.kill()
	if _two_worlds and _two_worlds.is_real():
		return
	_combo += 1
	_combo_left = COMBO_TIME
	var power := minf(1.0, 0.6 + 0.15 * _combo)
	_flash = power
	_vignette = minf(0.6, 0.3 + 0.08 * _combo)
	_screen_flash = 0.05 + 0.015 * minf(_combo, 3)
	_add_ripple(get_viewport().get_canvas_transform() * world_position, power)
	_punch(0.04 + 0.01 * minf(_combo, 4))


func _add_ripple(at: Vector2, strength: float) -> void:
	var slot := 0
	var oldest := -1.0
	for i in MAX_RIPPLES:
		if _ripples[i].w <= 0.0:
			slot = i
			break
		if _ripples[i].z > oldest:
			oldest = _ripples[i].z
			slot = i
	_ripples[slot] = Vector4(at.x, at.y, 0.0, strength)


## A quick zoom in and back. Not while the player's death zooms the camera.
func _punch(amount: float) -> void:
	var camera := get_viewport().get_camera_2d()
	if camera == null or GameManager.is_game_over:
		return
	if _zoom_tween and _zoom_tween.is_valid():
		_zoom_tween.kill()
		camera.zoom = _zoom_base
	_zoom_base = camera.zoom
	_zoom_tween = create_tween()
	_zoom_tween.tween_property(camera, "zoom", _zoom_base * (1.0 + amount), 0.04)
	_zoom_tween.tween_property(camera, "zoom", _zoom_base, 0.22).set_trans(Tween.TRANS_SINE) \
			.set_ease(Tween.EASE_OUT)


func _layer(layer_name: String, index: int, shader: Shader) -> ShaderMaterial:
	var layer := CanvasLayer.new()
	layer.name = layer_name
	layer.layer = index
	add_child(layer)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = shader
	rect.material = material
	layer.add_child(rect)
	material.set_meta("rect", rect)
	return material
