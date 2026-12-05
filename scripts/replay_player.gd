class_name ReplayPlayer
extends Node2D
## Plays the best moments of the run as they happened in the real world (design doc, Endings).
## Pauses the game, hides the live player, Chasers, pot and bullets, and draws stand-ins that
## follow the recording instead.
##
## Placeholder real-world look until there is art for it: the level switches to its real
## textures (TwoWorlds, if the level has one), the pot is shown as what it really is, and the
## Chasers are tinted as guards.

signal finished

## Playback speed. A bit slower than the game, so the player can follow.
const SPEED := 0.8
const GUARD_TINT := Color(0.55, 0.7, 1.0)
const KILL_COLOR := Color(1.0, 0.25, 0.25)
const SPLASH_COLOR := Color(1.0, 0.95, 0.85)

var recorder: RunRecorder
var moments: Array[Vector2] = []

var _moment: int = -1
var _t: float = 0.0
var _player: Sprite2D
var _baby: Sprite2D
var _chasers: Array[Sprite2D] = []
var _camera: Camera2D
var _title: Label
var _counter: Label
var _hint: Label
var _fade: ColorRect
var _bullets: Array = []
var _rings: Array[Dictionary] = []  # {pos, age, color, radius}
var _done: bool = false


func start(run_recorder: RunRecorder) -> void:
	recorder = run_recorder
	moments = recorder.best_moments()
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 5
	get_tree().paused = true

	_hide_live_world()
	_switch_to_real_world()
	_build_stand_ins()
	_build_overlay()
	_next_moment()


## Shows a line of text over the replay once it has finished (the ending text, for example).
func show_text(text: String) -> void:
	_title.text = text
	_counter.text = ""
	_hint.text = ""


func _hide_live_world() -> void:
	var tree := get_tree()
	for group in ["player", "honeypot", "bullets"]:
		for node in tree.get_nodes_in_group(group):
			(node as CanvasItem).visible = false
	for chaser in recorder.chasers:
		if is_instance_valid(chaser):
			chaser.visible = false
	for node in tree.current_scene.find_children("*", "SwingEffect", true, false):
		node.queue_free()
	for node in tree.current_scene.find_children("*", "CanvasLayer", true, false):
		(node as CanvasLayer).visible = false


func _switch_to_real_world() -> void:
	for node in get_tree().current_scene.find_children("*", "TwoWorlds", true, false):
		(node as TwoWorlds).set_state(1.0)


func _build_stand_ins() -> void:
	_player = _stand_in(recorder.player_look, Color.WHITE)
	_player.z_index = 1
	for look in recorder.chaser_looks:
		_chasers.append(_stand_in(look, GUARD_TINT))

	var pot := Honeypot.find(get_tree())
	_baby = Sprite2D.new()
	_baby.texture = pot.real_texture if pot and pot.real_texture else null
	_baby.z_index = 2
	add_child(_baby)

	_camera = Camera2D.new()
	_camera.process_callback = Camera2D.CAMERA2D_PROCESS_IDLE
	add_child(_camera)
	_camera.make_current()


func _stand_in(look: Dictionary, tint: Color) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = look.get("texture")
	sprite.scale = look.get("scale", Vector2.ONE)
	sprite.modulate = tint
	sprite.visible = false
	add_child(sprite)
	return sprite


func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)

	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)

	_title = _label(layer, 16, Control.PRESET_CENTER_TOP, 14)
	_title.text = "What really happened"
	_counter = _label(layer, 12, Control.PRESET_CENTER_TOP, 36)
	_hint = _label(layer, 10, Control.PRESET_CENTER_BOTTOM, -22)
	_hint.text = "Click or Space to skip"


func _label(layer: CanvasLayer, size: int, preset: Control.LayoutPreset, y: float) -> Label:
	var label := Label.new()
	label.set_anchors_preset(preset)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.position.y = y
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	layer.add_child(label)
	return label


func _next_moment() -> void:
	_moment += 1
	_rings.clear()
	if _moment >= moments.size():
		_done = true
		_bullets = []
		queue_redraw()
		_title.text = ""
		_counter.text = ""
		_hint.text = ""
		finished.emit()
		return
	_t = moments[_moment].x
	_counter.text = "%d / %d" % [_moment + 1, moments.size()]
	_fade.modulate.a = 1.0
	create_tween().tween_property(_fade, "modulate:a", 0.0, 0.3)
	_show(_t)


func _process(delta: float) -> void:
	if _done or _moment < 0:
		return
	var before := _t
	_t += delta * SPEED
	if _t >= moments[_moment].y:
		_next_moment()
		return
	_spawn_rings(before, _t)
	for ring in _rings:
		ring.age += delta * SPEED
	_rings = _rings.filter(func(ring: Dictionary) -> bool: return ring.age < 0.6)
	_show(_t)


## Moves every stand-in to where the recording says it was at time t.
func _show(t: float) -> void:
	var frames := recorder.frames
	if frames.is_empty():
		return
	var i := recorder.frame_index_at(t)
	var a: Dictionary = frames[i]
	var b: Dictionary = frames[mini(i + 1, frames.size() - 1)]
	var w := 0.0 if b.t <= a.t else clampf((t - a.t) / (b.t - a.t), 0.0, 1.0)

	if a.has("player"):
		var to: Array = b.get("player", a.player)
		_player.visible = a.player[3] if a.player.size() > 3 else true
		_player.global_position = a.player[0].lerp(to[0], w)
		_player.global_rotation = lerp_angle(a.player[1], to[1], w)
		_player.modulate = Color.WHITE if a.player[2] else Color(0.35, 0.35, 0.35)
		_camera.global_position = _player.global_position

	var pot_a: Array = a.get("pot", [])
	_baby.visible = not pot_a.is_empty() and (pot_a[4] if pot_a.size() > 4 else true)
	if not pot_a.is_empty():
		var pot_b: Array = b.get("pot", pot_a)
		_baby.global_position = pot_a[0].lerp(pot_b[0], w)
		_baby.global_rotation = lerp_angle(pot_a[1], pot_b[1], w)
		_baby.scale = Vector2.ONE * lerpf(pot_a[2], pot_b[2], w)

	for k in _chasers.size():
		var sprite := _chasers[k]
		var from: Variant = a.chasers[k] if k < a.chasers.size() else null
		if from == null:
			sprite.visible = false
			continue
		var to: Variant = b.chasers[k] if k < b.chasers.size() and b.chasers[k] != null else from
		sprite.visible = true
		sprite.global_position = from[0].lerp(to[0], w)
		sprite.global_rotation = lerp_angle(from[1], to[1], w)
		sprite.z_index = -1 if from[2] else 0
		sprite.modulate = GUARD_TINT.darkened(0.7) if from[2] else GUARD_TINT

	_bullets = a.bullets
	queue_redraw()


func _spawn_rings(from: float, to: float) -> void:
	for kill in recorder.kills:
		if kill.t > from and kill.t <= to:
			_rings.append({"pos": kill.pos, "age": 0.0, "color": KILL_COLOR, "radius": 14.0})
	for splash in recorder.splashes:
		if splash.t > from and splash.t <= to:
			_rings.append({"pos": splash.pos, "age": 0.0, "color": SPLASH_COLOR, "radius": 48.0})


func _draw() -> void:
	for bullet in _bullets:
		var pos := to_local(bullet[0])
		draw_line(pos - bullet[1] * 6.0, pos, Color(1.0, 0.9, 0.5), 1.5)
	for ring in _rings:
		var t: float = ring.age / 0.6
		draw_arc(to_local(ring.pos), ring.radius * (0.4 + 0.6 * t), 0.0, TAU, 32,
			Color(ring.color, 1.0 - t), 2.0)


func _unhandled_input(event: InputEvent) -> void:
	if _done:
		return
	var skip := event.is_action_pressed("Shoot") or event.is_action_pressed("Dash")
	if skip:
		get_viewport().set_input_as_handled()
		_next_moment()
