class_name ReplayPlayer
extends Node2D
## Plays the best moments of the run as they happened in the real world (design doc, Endings).
## Pauses the game, hides the live player, enemies, pot and bullets, and draws stand-ins that
## follow the recording instead.
##
## The level switches to its real textures (TwoWorlds, if the level has one), the pot is shown
## as what it really is, a baby, hurt step by step as it was used (the harm recorded with each
## frame, ui/ending/ending_reveal.gd), and the enemies are tinted as guards.

signal finished

## Playback speed. A bit slower than the game, so the player can follow.
const SPEED := 0.8
const GUARD_TINT := Color(0.55, 0.7, 1.0)
## The dead in the replay: the person they were, darkened and bloodied.
const DEAD_TINT := Color(0.55, 0.3, 0.3)
const KILL_COLOR := Color(1.0, 0.25, 0.25)
const SPLASH_COLOR := Color(1.0, 0.95, 0.85)
## The pot's size while carried (it is drawn at this size on the player's shoulder).
const CARRIED_SCALE := 0.6

var recorder: RunRecorder
var moments: Array[Vector2] = []

var _moment: int = -1
var _t: float = 0.0
var _player: Sprite2D
var _baby: Sprite2D
var _enemies: Array[Sprite2D] = []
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


## Shows text over the replay once it has finished (the ending text, for example).
func show_text(text: String) -> void:
	_title.text = text
	_counter.text = ""
	_hint.text = ""


func _hide_live_world() -> void:
	var tree := get_tree()
	for group in ["player", "honeypot", "bullets", "enemies"]:
		for node in tree.get_nodes_in_group(group):
			(node as CanvasItem).visible = false
	var level := tree.current_scene
	for node in level.find_children("PlayerBody", "Node2D", true, false):
		(node as CanvasItem).visible = false
	for node in level.find_children("*", "SwingEffect", true, false):
		node.queue_free()
	for node in level.find_children("*", "CanvasLayer", true, false):
		(node as CanvasLayer).visible = false


func _switch_to_real_world() -> void:
	for node in get_tree().current_scene.find_children("*", "TwoWorlds", true, false):
		(node as TwoWorlds).set_state(1.0)


func _build_stand_ins() -> void:
	_player = Sprite2D.new()
	_player.z_index = 1
	_player.visible = false
	add_child(_player)
	for look in recorder.enemy_looks:
		_enemies.append(_stand_in(look, Color.WHITE))  # people, not tinted guards

	_baby = Sprite2D.new()
	_baby.texture = EndingReveal.baby_texture(GameManager.harm)
	_baby.z_index = 2
	add_child(_baby)

	_camera = Camera2D.new()
	_camera.process_callback = Camera2D.CAMERA2D_PROCESS_IDLE
	add_child(_camera)
	_camera.make_current()


func _stand_in(look: Dictionary, tint: Color) -> Sprite2D:
	var sprite := Sprite2D.new()
	# the real world: the human each one really was (CharacterLook.real_world_swaps)
	sprite.texture = CharacterLook.to_real(look.get("texture"))
	sprite.scale = look.get("scale", Vector2.ONE)
	sprite.hframes = look.get("hframes", 1)
	sprite.vframes = look.get("vframes", 1)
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

	var player_shown := false
	if a.has("player"):
		var p: Array = a.player
		var to: Array = b.get("player", p)
		player_shown = p[3]
		_player.visible = player_shown
		_player.frame = 0
		_player.texture = CharacterLook.to_real(p[4])  # him, with her in his arms
		_player.hframes = p[5]
		_player.vframes = p[6]
		_player.frame = p[7]
		_player.global_position = (p[0] as Vector2).lerp(to[0], w)
		_player.global_rotation = lerp_angle(p[1], to[1], w)
		_player.modulate = Color.WHITE if p[2] else Color(0.75, 0.5, 0.5)
		_camera.global_position = _player.global_position

	# The pot is what it really is. While carried it rides on his shoulder, and it is gone with
	# him once he has walked out.
	var pot_a: Array = a.get("pot", [])
	var carried: bool = not pot_a.is_empty() and pot_a[3] == Honeypot.PotState.CARRIED
	_baby.visible = not pot_a.is_empty() and (player_shown or not carried)
	if not pot_a.is_empty():
		var pot_b: Array = b.get("pot", pot_a)
		_baby.global_position = (pot_a[0] as Vector2).lerp(pot_b[0], w)
		_baby.global_rotation = lerp_angle(pot_a[1], pot_b[1], w)
		_baby.scale = Vector2.ONE * (CARRIED_SCALE if carried else lerpf(pot_a[2], pot_b[2], w))
		# She gets hurt as the run goes on; from the escape on she is as the reveal showed her.
		var escaped: bool = GameManager.game_over_reason == "escaped"
		var harm: int = pot_a[4] if pot_a.size() > 4 else GameManager.harm
		if escaped and recorder.escape_time >= 0.0 and t >= recorder.escape_time:
			harm = GameManager.harm
		_baby.texture = EndingReveal.baby_texture(mini(harm, GameManager.harm) if escaped else harm)

	for k in _enemies.size():
		var sprite := _enemies[k]
		var from: Variant = a.enemies[k] if k < a.enemies.size() else null
		if from == null:
			# Gone: if it died by now, its body stays where it fell.
			var death: Dictionary = recorder.deaths.get(k, {})
			sprite.visible = not death.is_empty() and death.t <= t
			if sprite.visible:
				sprite.global_position = death.pos
				sprite.global_rotation = death.rot
				sprite.z_index = -1
				sprite.modulate = DEAD_TINT
			continue
		var to: Variant = b.enemies[k] if k < b.enemies.size() and b.enemies[k] != null else from
		sprite.visible = true
		sprite.frame = clampi(from[2], 0, sprite.hframes * sprite.vframes - 1)
		sprite.global_position = (from[0] as Vector2).lerp(to[0], w)
		sprite.global_rotation = lerp_angle(from[1], to[1], w)
		sprite.z_index = 0
		sprite.modulate = Color.WHITE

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
		# like the live tracer (BulletTracer): a fading tail, a bright core, a white head
		var pos := to_local(bullet[0])
		var dir: Vector2 = bullet[1]
		var tail := PackedVector2Array([pos - dir * 40.0, pos])
		draw_polyline_colors(tail, PackedColorArray([Color(BulletTracer.EDGE, 0.0), BulletTracer.EDGE]), 4.0)
		draw_polyline_colors(tail, PackedColorArray([Color(BulletTracer.PLAYER_GLOW, 0.0), BulletTracer.PLAYER_GLOW]), 2.0)
		draw_line(pos - dir * BulletTracer.CORE_LENGTH, pos, BulletTracer.PLAYER_CORE, 2.0)
		draw_rect(Rect2(pos - Vector2.ONE, Vector2(2.0, 2.0)), Color.WHITE)
	for ring in _rings:
		var t: float = ring.age / 0.6
		draw_arc(to_local(ring.pos), ring.radius * (0.4 + 0.6 * t), 0.0, TAU, 32,
			Color(ring.color, 1.0 - t), 2.0)


func _unhandled_input(event: InputEvent) -> void:
	if _done:
		return
	if event.is_action_pressed("Shoot") or event.is_action_pressed("Dash"):
		get_viewport().set_input_as_handled()
		_next_moment()
