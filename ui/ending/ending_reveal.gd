class_name EndingReveal
extends Node
## The ending reveal (design doc, Endings). He reaches the door with the pot, and the illusion
## breaks (seconds from the moment he reaches the door):
##   0.0       Everything freezes. The music cuts out, the voices stop mid-word (Music, Story),
##             a high ringing starts under a slow heartbeat.
##   0.0-1.4   The camera pushes in on him and the pot; the screen closes in. Twice (0.8, 1.15)
##             the real world flickers through for a split second: people, red blood, cold light.
##   1.5       One frame of white, then the real world, all of it at once, under its cold clinical
##             light (RealGrade): only the blood has colour. In his hands a baby, as hurt as the
##             pot was used (GameManager.harm). "...honey?"
##   2.4       The trail: the camera pulls back and follows what he left behind, body by body (up
##             to TRAIL_STOPS, the last he killed, at least one mother if he killed one): each one
##             flickers back for an instant to what he saw (the animal, the honey) and then lies
##             there as who they were, in real blood, with a tag (POLICE OFFICER, MOTHER, DOCTOR).
##             Then back to him and her.
##   +0.2      The screen goes dark and the close-up fades in: his hands, holding her. For harm 4
##             the heartbeat stops here.
##   +3.1      The ending text fades in under it.
##   +6.9      Fade to black, then Run plays the real-world replay (done).
## Without bodies (nobody died) there is no trail: the close-up comes at 2.5. The trail is off for
## now (SHOW_TRAIL): the replay after the reveal shows the dead.
## The secret ending (nobody hurt) is the quiet version: no ringing, no flicker, a soft cut, a
## single soft heartbeat, and she's asleep.
## LevelExit makes one and calls play(); it pauses the game and runs on while paused.

signal done

const BABY: Array[Texture2D] = [
	preload("res://aseprite/baby/baby_0.png"),
	preload("res://aseprite/baby/baby_1.png"),
	preload("res://aseprite/baby/baby_2.png"),
	preload("res://aseprite/baby/baby_3.png"),
	preload("res://aseprite/baby/baby_4.png"),
]
## The close-up by harm (aseprite/baby/baby-Sheet.ase): unhurt or lightly, then hurt.
const CLOSEUP_CLEAN := preload("res://aseprite/baby/closeup_clean.png")
const CLOSEUP_HURT := preload("res://aseprite/baby/closeup_hurt.png")
const CLOSEUP: Array[Texture2D] = [CLOSEUP_CLEAN, CLOSEUP_CLEAN, CLOSEUP_HURT, CLOSEUP_HURT, CLOSEUP_HURT]
const RING := preload("res://audio/sfx/tinnitus.wav")
const HEARTBEAT := preload("res://audio/sfx/heartbeat.wav")
## The player with empty hands (no pot drawn on his shoulder): she is drawn there instead.
const PLAIN_BODY := preload("res://Sprites/player/player.png")
const GROUP := "ending_reveal"

## The beats (s from the moment he reaches the door).
const PUSH_TIME := 1.4
## The real world flickers through during the push: [when, how long].
const FLICKERS: Array[Vector2] = [Vector2(0.8, 0.05), Vector2(1.15, 0.09)]
const CUT_AT := 1.5
const WHITE_TIME := 0.05
const WHISPER_AT := 1.6
const CLOSEUP_AT := 2.5
## The trail (after the cut): when it starts, the pull back, then per body the pan and the hold,
## and the way back to him.
const TRAIL_AT := 2.4
const TRAIL_STOPS := 4
## The trail is off: the replay after the reveal shows the dead (and the other says who they were).
const SHOW_TRAIL := false
const PULL_BACK := 0.6
const PAN := 0.45
const HOLD := 0.75
const RETURN := 0.6
const TRAIL_ZOOM := 1.7
## During the hold on a body: when its delusion flickers back, and for how long.
const GHOST_AT := 0.12
const GHOST_TIME := 0.08
const TEXT_AFTER_CLOSEUP := 3.1
const END_AFTER_TEXT := 3.8
const FADE_OUT_TIME := 0.6
## How far the camera pushes in (times the zoom it had).
const PUSH_ZOOM := 2.4
const PUSH_ZOOM_SECRET := 1.35
## The baby's size in his hands.
const BABY_SCALE := 1.0
## The close-up is drawn at twice its pixel size.
const CLOSEUP_SCALE := 5
const CLOSEUP_TOP := 10.0
const TEXT_COLOR := Color(0.92, 0.9, 0.88)
## Heartbeat: seconds between beats before the cut, then per harm level (0 = it stops), and
## how loud (dB) per level after the cut.
const BEAT_BEFORE := 0.95
const BEAT_AFTER: Array[float] = [0.9, 0.8, 1.15, 1.9, 0.0]
const BEAT_DB: Array[float] = [-6.0, -3.0, -4.0, -9.0, -80.0]
## Her breathing in the close-up: seconds per breath per harm level (0 = still).
const BREATH: Array[float] = [2.4, 1.3, 2.2, 4.2, 0.0]

var player: PlayerController
var pot: Honeypot
var harm: int = 0
var ending: String = ""
var is_playing: bool = false

var _secret: bool = false
var _layer: CanvasLayer
var _vignette: TextureRect
var _white: ColorRect
var _dark: ColorRect
var _black: ColorRect
var _closeup: TextureRect
var _text: Array[PixelLabel] = []
var _camera: Camera2D
var _baby: Sprite2D
var _ring: AudioStreamPlayer
var _heart: AudioStreamPlayer
var _t: float = 0.0
var _beat_left: float = 0.3
var _cut: bool = false
var _heart_stopped: bool = false
var _closeup_shown: bool = false
var _jitter_left: float = 0.0
var _jitter := Vector2.ZERO
var _grade: RealGrade
## The bodies the trail visits: [{pos, tag}].
var _trail: Array = []
var _tags: Array = []  # [PixelLabel, world position]


## The in-world baby for a harm level (0..4).
static func baby_texture(level: int) -> Texture2D:
	return BABY[clampi(level, 0, BABY.size() - 1)]


static func closeup_texture(level: int) -> Texture2D:
	return CLOSEUP[clampi(level, 0, CLOSEUP.size() - 1)]


## The reveal playing in the current scene, or null.
static func find(tree: SceneTree) -> EndingReveal:
	return tree.get_first_node_in_group(GROUP) as EndingReveal


func setup(the_player: PlayerController, the_pot: Honeypot, the_harm: int, the_ending: String) -> void:
	player = the_player
	pot = the_pot
	harm = clampi(the_harm, 0, 4)
	ending = the_ending
	_secret = ending == "secret"
	if _secret:
		harm = 0


func _init() -> void:
	name = "EndingReveal"
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(GROUP)


func play() -> void:
	if is_playing:
		return
	is_playing = true
	get_tree().paused = true  # the freeze: everything stops where it is
	if pot:
		pot.real_texture = baby_texture(harm)  # the replay draws the pot as this
	_hide_hud()
	_build_overlay()
	_build_sounds()
	_push_in()
	if not _secret:
		_ring.play()
	else:
		_heart_stopped = true  # one soft beat at the cut, nothing before

	_trail = _find_trail() if SHOW_TRAIL and not _secret else []
	var seq := create_tween()
	var at := 0.0
	if not _secret:
		for flicker in FLICKERS:
			seq.tween_interval(flicker.x - at)
			seq.tween_callback(_flicker.bind(flicker.y))
			at = flicker.x
	seq.tween_interval(CUT_AT - at)
	seq.tween_callback(_white_frame)
	seq.tween_interval(WHITE_TIME)
	seq.tween_callback(_cut_to_real)
	seq.tween_interval(WHISPER_AT - CUT_AT - WHITE_TIME)
	if not _secret:
		seq.tween_callback(_whisper)  # the good ending: he has just said it himself
	var closeup_at := CLOSEUP_AT
	if not _trail.is_empty():
		seq.tween_interval(TRAIL_AT - WHISPER_AT)
		seq.tween_callback(_follow_trail)
		closeup_at = TRAIL_AT + PULL_BACK + _trail.size() * (PAN + HOLD) + RETURN + 0.2
		seq.tween_interval(closeup_at - TRAIL_AT)
	else:
		seq.tween_interval(CLOSEUP_AT - WHISPER_AT)
	seq.tween_callback(_show_closeup)
	seq.tween_interval(TEXT_AFTER_CLOSEUP)
	seq.tween_callback(_show_text)
	seq.tween_interval(END_AFTER_TEXT - FADE_OUT_TIME)
	seq.tween_callback(_fade_out)
	seq.tween_interval(FADE_OUT_TIME)
	seq.tween_callback(_finish)
	print("Ending reveal: harm %d%s, trail of %d bodies, close-up at %.1f s" % [harm,
		" (secret)" if _secret else "", _trail.size(), closeup_at])


func _process(delta: float) -> void:
	if not is_playing:
		return
	_t += delta
	_beats(delta)
	_animate_closeup(delta)
	_update_tags()


# --- the beats ---------------------------------------------------------------------------------

func _push_in() -> void:
	var current := get_viewport().get_camera_2d()
	_camera = Camera2D.new()
	_camera.name = "RevealCamera"
	add_child(_camera)
	var start := current.get_screen_center_position() if current else player.global_position
	_camera.global_position = start
	_camera.zoom = current.zoom if current else Vector2.ONE
	_camera.make_current()
	var focus := player.global_position
	if pot:
		focus = focus.lerp(pot.global_position, 0.35)
	# as close as this, from where the view is (the walk out to the other has closed in already)
	var zoom := Vector2.ONE * maxf(_camera.zoom.x * 1.15, PUSH_ZOOM_SECRET if _secret else PUSH_ZOOM)
	var push := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	push.tween_property(_camera, "global_position", focus, PUSH_TIME)
	push.tween_property(_camera, "zoom", zoom, PUSH_TIME)
	push.tween_property(_vignette, "modulate:a", 0.55 if _secret else 1.0, PUSH_TIME) \
		.set_ease(Tween.EASE_IN)


func _white_frame() -> void:
	_white.visible = true
	if _secret:
		# The quiet version: a soft wash, not a flash.
		_white.color = Color(1, 1, 1, 0.5)


func _cut_to_real() -> void:
	_cut = true
	# the hard cut lands like a blow (the quiet ending: a dull, far-off one)
	Sfx.play("ending_impact", null, -12.0 if _secret else 0.0)
	if _secret:
		var wash := create_tween()
		wash.tween_property(_white, "color:a", 0.0, 0.7)
		wash.tween_callback(func() -> void: _white.visible = false)
	else:
		_white.visible = false
	_vignette.modulate.a = 0.35 if _secret else 0.7
	_set_world(true)
	if _secret:
		_grade.set_amount(0.0)
		create_tween().tween_method(_grade.set_amount, 0.0, 1.0, 0.7)

	# The pot is gone: what he holds out in his hands is her.
	if pot:
		pot.visible = false
	var at := pot.global_position if pot else Vector2.ZERO
	var facing := 0.0
	if player:
		facing = player.global_rotation
		at = player.global_position + Honeypot.HELD_UP.rotated(facing)
		# His arms out in front, as if he held the pot up (the pot it draws is under her).
		if player.look and player.body_pot:
			player.look.show_body(player.body_pot, 2, 1)
		elif player.look:
			player.look.show_body(PLAIN_BODY)
		elif player.sprite:
			player.sprite.texture = PLAIN_BODY
		if player.gun:
			player.gun.visible = false
	_baby = Sprite2D.new()
	_baby.name = "Baby"
	_baby.texture = baby_texture(harm)
	_baby.z_index = 5
	_baby.scale = Vector2.ONE * BABY_SCALE
	add_child(_baby)
	_baby.global_position = at
	_baby.global_rotation = facing + PI / 2.0  # lying across his forearms

	if _secret:
		_heart.volume_db = -10.0
		_heart.play()
	else:
		_beat_left = minf(_beat_left, 0.25)


## The real world (true) or the delusion (false), with its light.
func _set_world(real: bool) -> void:
	if _grade == null:
		_grade = RealGrade.make(self)
	_grade.set_amount(1.0 if real else 0.0)
	var level := get_tree().current_scene
	for node in level.find_children("*", "TwoWorlds", true, false):
		(node as TwoWorlds).set_state(1.0 if real else 0.0)


## During the push: the real world shows through for a split second, then it's gone again.
func _flicker(duration: float) -> void:
	if _cut:
		return
	_set_world(true)
	_ring.volume_db = 2.0
	var back := create_tween()
	back.tween_interval(duration)
	back.tween_callback(func() -> void:
		if not _cut:
			_set_world(false)
			_ring.volume_db = -3.0)


## The bodies he left (RunRecorder: the last he killed first, at least one mother if he killed
## one), in an order the camera can follow from him: [{pos, tag}].
func _find_trail() -> Array:
	var dead: Array = []
	for l in RunRecorder.lives:
		var life := l as RunRecorder.Life
		for index in life.deaths:
			var death: Dictionary = life.deaths[index]
			if life.is_canon(death.t):
				var actor: Dictionary = life.actors[index]
				dead.append({"pos": death.pos, "order": life.index * 100000.0 + death.t,
					"tag": RunRecorder.tag_of(actor.type, actor.kind), "mother": actor.kind == "patient"})
	dead.sort_custom(func(a, b) -> bool: return a.order > b.order)
	var chosen: Array = dead.slice(0, TRAIL_STOPS)
	var has_mother := chosen.any(func(d) -> bool: return d.mother)
	if not has_mother:
		for d in dead:
			if d.mother:
				if chosen.size() >= TRAIL_STOPS:
					chosen.pop_back()
				chosen.append(d)
				break
	# from him, always on to the nearest one left
	var from := player.global_position if player else Vector2.ZERO
	var ordered: Array = []
	while not chosen.is_empty():
		var best := 0
		for i in chosen.size():
			if (chosen[i].pos as Vector2).distance_to(from) < (chosen[best].pos as Vector2).distance_to(from):
				best = i
		from = chosen[best].pos
		ordered.append(chosen.pop_at(best))
	return ordered


## The camera pulls back from him and goes from body to body, then back to him and her.
func _follow_trail() -> void:
	var home := _camera.global_position
	var home_zoom := _camera.zoom
	var zoom := Vector2.ONE * TRAIL_ZOOM
	var move := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	move.tween_property(_camera, "zoom", zoom, PULL_BACK)
	move.parallel().tween_property(_vignette, "modulate:a", 0.45, PULL_BACK)
	for stop in _trail:
		move.tween_property(_camera, "global_position", stop.pos, PAN)
		move.tween_callback(_at_body.bind(stop))
		move.tween_interval(HOLD)
	move.tween_callback(_clear_tags)
	move.tween_property(_camera, "global_position", home, RETURN)
	move.parallel().tween_property(_camera, "zoom", home_zoom, RETURN)
	move.parallel().tween_property(_vignette, "modulate:a", 0.7, RETURN)


## On a body: for an instant it is what he saw again (the animal in honey), then it is who they
## were, and the tag says so.
func _at_body(stop: Dictionary) -> void:
	var ghost := create_tween()
	ghost.tween_interval(GHOST_AT)
	ghost.tween_callback(_set_world.bind(false))
	ghost.tween_interval(GHOST_TIME)
	ghost.tween_callback(_set_world.bind(true))
	ghost.tween_callback(_tag.bind(stop.tag, stop.pos))
	if _heart and not _heart_stopped:
		_beat_left = minf(_beat_left, GHOST_AT)


func _tag(text: String, at: Vector2) -> void:
	var label := PixelLabel.new()
	label.pixel_scale = 1
	label.color = TEXT_COLOR
	label.text = text.to_upper()
	_layer.add_child(label)
	_tags.append([label, at])
	_update_tags()


func _update_tags() -> void:
	if _tags.is_empty():
		return
	var to_screen := get_viewport().get_canvas_transform()
	for tag in _tags:
		var label := tag[0] as PixelLabel
		var at: Vector2 = to_screen * (tag[1] as Vector2)
		label.position = (at + Vector2(-label.size.x * 0.5, 16.0 * _camera.zoom.y)).round()


func _clear_tags() -> void:
	for tag in _tags:
		var label := tag[0] as PixelLabel
		label.create_tween().tween_property(label, "modulate:a", 0.0, 0.2)
	_tags.clear()


func _whisper() -> void:
	# The delusion, one last time, small.
	var voices: Voices = Story.voices()
	if voices:
		var w := voices.say("...honey?", "center", false)
		w.char_time = 0.045
		w.max_alpha = 0.9
		w.hold_time = 1.2


func _show_closeup() -> void:
	_closeup_shown = true
	if harm >= 4 and not _secret:
		_heart_stopped = true
	var tween := create_tween().set_parallel()
	tween.tween_property(_dark, "color:a", 0.9, 0.6)
	tween.tween_property(_closeup, "modulate:a", 1.0, 0.9).set_delay(0.2)
	tween.tween_property(_vignette, "modulate:a", 1.0, 0.6)


func _show_text() -> void:
	var text: String = GameManager.ending_text(ending, harm)
	var lines := text.split("\n")
	var y := CLOSEUP_TOP + _closeup.size.y * CLOSEUP_SCALE + 10.0
	var view := _view_size()
	for i in lines.size():
		var label := PixelLabel.new()
		label.pixel_scale = 1 if _secret and i == 0 else 2
		label.color = TEXT_COLOR
		label.text = lines[i]
		label.modulate.a = 0.0
		_layer.add_child(label)
		label.position = Vector2(roundf((view.x - label.size.x) * 0.5), y)
		y += label.size.y + 6.0
		_text.append(label)
		var tween := create_tween()
		tween.tween_interval(0.5 * i)
		tween.tween_property(label, "modulate:a", 1.0, 1.2)


func _fade_out() -> void:
	var tween := create_tween().set_parallel()
	tween.tween_property(_black, "color:a", 1.0, FADE_OUT_TIME)
	tween.tween_property(_ring, "volume_db", -60.0, FADE_OUT_TIME)


func _finish() -> void:
	is_playing = false
	_heart.stop()
	_ring.stop()
	done.emit()
	queue_free()


# --- sound -------------------------------------------------------------------------------------

func _build_sounds() -> void:
	_ring = AudioStreamPlayer.new()
	_ring.name = "Ring"
	_ring.stream = RING
	_ring.bus = "Master"
	_ring.volume_db = -3.0
	add_child(_ring)
	_heart = AudioStreamPlayer.new()
	_heart.name = "Heartbeat"
	_heart.stream = HEARTBEAT
	_heart.bus = "Master"
	add_child(_heart)


func _beats(delta: float) -> void:
	if _heart_stopped:
		return
	_beat_left -= delta
	if _beat_left > 0.0:
		return
	var gap := BEAT_AFTER[harm] if _cut else BEAT_BEFORE
	if gap <= 0.0:
		_heart_stopped = true
		return
	_beat_left = gap
	_heart.volume_db = BEAT_DB[harm] if _cut else -2.0
	_heart.play()


# --- the picture -------------------------------------------------------------------------------

func _view_size() -> Vector2:
	return get_viewport().get_visible_rect().size


func _build_overlay() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "RevealLayer"
	_layer.layer = 15
	add_child(_layer)
	var view := _view_size()

	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.45, 0.8, 1.0])
	gradient.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.15),
		Color(0, 0, 0, 0.8), Color(0, 0, 0, 1)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 128
	texture.height = 128
	_vignette = TextureRect.new()
	_vignette.texture = texture
	_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_vignette.size = view
	_vignette.modulate.a = 0.0
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_vignette)

	_dark = _rect(Color(0, 0, 0, 0.0))
	_closeup = TextureRect.new()
	_closeup.texture = closeup_texture(harm)
	_closeup.size = _closeup.texture.get_size()
	_closeup.scale = Vector2.ONE * CLOSEUP_SCALE
	_closeup.position = Vector2(roundf((view.x - _closeup.size.x * CLOSEUP_SCALE) * 0.5), CLOSEUP_TOP)
	_closeup.modulate.a = 0.0
	_closeup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_closeup)
	_white = _rect(Color.WHITE)
	_white.visible = false
	_black = _rect(Color(0, 0, 0, 0.0))


func _rect(color: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = color
	rect.size = _view_size()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(rect)
	return rect


## Her breathing in the close-up (whole pixels): calm when she's fine, sobbing when she cries,
## shallow when she's badly hurt, nothing at all when she's dead.
func _animate_closeup(delta: float) -> void:
	if not _closeup_shown:
		return
	var period := BREATH[harm]
	var offset := Vector2.ZERO
	if period > 0.0:
		offset.y = -roundf((sin(_t * TAU / period) * 0.5 + 0.5) * (1.0 if harm < 3 else 0.6))
	if harm == 1:
		_jitter_left -= delta
		if _jitter_left <= 0.0:
			_jitter_left = randf_range(0.08, 0.16)
			_jitter = Vector2(randi_range(-1, 1), 0.0) if randf() < 0.6 else Vector2.ZERO
		offset += _jitter
	var base := Vector2(roundf((_view_size().x - _closeup.size.x * CLOSEUP_SCALE) * 0.5), CLOSEUP_TOP)
	_closeup.position = base + offset * CLOSEUP_SCALE


## The HUD, the tutorial and the like go: only the frozen picture and the voices stay.
func _hide_hud() -> void:
	var level := get_tree().current_scene
	if level == null:
		return
	for node in level.find_children("*", "CanvasLayer", true, false):
		var layer := node as CanvasLayer
		if layer.layer > 0 and not layer is Voices and not is_ancestor_of(layer):
			layer.visible = false
