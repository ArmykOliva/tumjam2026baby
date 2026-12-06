class_name ReplayPlayer
extends Node2D
## Plays the worst of the run as it really happened (design doc, Endings): the moments
## RunRecorder.best_moments() picks (patients killed, the dead beaten, the baby thrown or held up as
## a shield, multi-kills...), in the order they happened, always ending with the escape.
##
## Everything as it really was: the level in the real world (TwoWorlds) under the cold real-world
## light (RealGrade); the police, SWAT, the marksman, the doctors and the mothers as the people they
## were, walking and running with their own legs; the baby as hurt as she was by then. When someone
## dies, blood sprays out along the shot, a pool grows under them, and they drop as their human dead
## drawing where they fell, with a small tag saying who they were. Punched bodies burst (Gore). The
## replay has its own blood (a second BloodSystem) and its own bodies, set to how things were when
## each moment starts. The worst moment plays in slow motion. A short cold caption says what it was.
## Music plays the ending theme while it runs (it starts when a ReplayPlayer enters the tree).
## It starts with a rewind: the whole run backwards in 1.5 s under a VHS look, then a snap into
## the first moment (see "the rewind" below).

signal finished
## A moment's caption shows (its worst event is on screen). index: its place in `moments`. The
## ending's other jumps at him on the mothers (ui/ending/confrontation.gd).
signal caption_due(index: int)
## A moment starts playing (the first one: right after the rewind). index: its place in `moments`.
signal moment_started(index: int)

## The cold captions on the footage ("A mother. She was hiding."), whispered in the world over
## where it happened, like the voices.
var captions: bool = true
## Plays this much faster (or slower): the ending stretches a short replay so its talk fits.
var speed_scale: float = 1.0
## The last frame stays up after the last moment until release() (the ending's talk isn't over).
var hold_at_end: bool = false
var _held: bool = false
## A click (or Space) skips to the next moment. Off in the ending: it plays as it is.
var skippable: bool = true

## Playback speed: a bit slower than the game.
const SPEED := 0.85
## The worst moment slows down to this around what he did.
const SLOW := 0.3
const SLOW_BEFORE := 0.5
const SLOW_AFTER := 1.2
## The baby's size while he carries her.
const CARRIED_SCALE := 0.6
const ZOOM := Vector2(1.3, 1.3)
const ZOOM_WORST := Vector2(1.9, 1.9)
const TEXT_COLOR := Color(0.93, 0.94, 0.96)
const TAG_COLOR := Color(0.8, 0.82, 0.86)
const BAR := 26.0
const BLOOD_SCENE := preload("res://effects/blood_system.tscn")
## Legs sheets are grids of 64 px frames.
const LEG_FRAME := 64
## The rewind before the first moment: the whole run backwards in this long (s).
const REWIND_TIME := 2.4
## A short run (a few seconds of tape) rewinds faster, never slower than 10x.
const REWIND_MIN := 1.0
const REWIND_SHADER := preload("res://ui/ending/vhs_rewind.gdshader")

var moments: Array = []

var _moment: int = -1
var _m: Dictionary = {}
var _life: RunRecorder.Life
var _t: float = 0.0
var _player: Node2D
var _player_body: Sprite2D
var _player_legs: Sprite2D
var _baby: Sprite2D
var _actors: Dictionary = {}  # actor index -> [root, legs, body]
var _flash: Dictionary = {}  # actor index -> seconds of white left (-1: the baby)
var _corpses: Dictionary = {}  # "life:actor" -> Sprite2D
var _floor: Node2D
var _blood: BloodSystem
var _live_blood: BloodSystem
var _camera: Camera2D
var _layer: CanvasLayer
var _fade: ColorRect
var _title: PixelLabel
var _caption: PixelLabel
var _clock: PixelLabel
var _hint: PixelLabel
var _tags: Array = []  # [PixelLabel, world position]
var _bullets: Array = []
var _next_event: int = 0
var _caption_shown: bool = false
var _done: bool = false
var _rewinding: bool = false
var _rewind_clock: float = 0.0
var _rewind_segments: Array = []  # [life, from t, back to t], the last life first
var _rewind_length: float = 0.0
var _rewind_time: float = REWIND_TIME
var _rewind_bodies: Array = []  # [Sprite2D, life index, death t, canon]
var _vhs: CanvasLayer
var _vhs_rect: ColorRect
var _rew: Control


func start(_recorder: RunRecorder = null) -> void:
	moments = RunRecorder.best_moments()
	print("Replay: %d moments" % moments.size())
	for m in moments:
		print("  life %d  %.1f-%.1f s  score %.1f%s%s  \"%s\"" % [(m.life as RunRecorder.Life).index,
			m.start, m.end, m.score, "  WORST (slow)" if m.worst else "", "  ESCAPE" if m.escape else "",
			String(m.caption).replace("\n", " ")])
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 5
	get_tree().paused = true

	_hide_live_world()
	_switch_to_real_world()
	_build_world()
	_build_overlay()
	if not _start_rewind():
		_next_moment()


## Shows text over the replay once it has finished (the ending text, for example).
func show_text(text: String) -> void:
	_caption.text = text
	_caption.modulate.a = 1.0
	_place_caption()
	_title.text = ""
	_hint.text = ""


func _hide_live_world() -> void:
	var tree := get_tree()
	for group in ["player", "honeypot", "bullets", "enemies", Patient.GROUP, "bodies", "gibs"]:
		for node in tree.get_nodes_in_group(group):
			if node is CanvasItem:
				(node as CanvasItem).visible = false
	var level := tree.current_scene
	for node in level.find_children("PlayerBody", "Node2D", true, false):
		(node as CanvasItem).visible = false
	for node in level.find_children("*", "SwingEffect", true, false):
		node.queue_free()
	for node in level.find_children("*", "CanvasLayer", true, false):
		(node as CanvasLayer).visible = false
	# The level's blood is the end of the run; the replay paints its own as it goes.
	_live_blood = BloodSystem.find(self)
	if _live_blood:
		_live_blood.visible = false
		_live_blood.remove_from_group(BloodSystem.GROUP)


func _switch_to_real_world() -> void:
	for node in get_tree().current_scene.find_children("*", "TwoWorlds", true, false):
		(node as TwoWorlds).set_state(1.0)


func _build_world() -> void:
	var parent: Node = _live_blood.get_parent() if _live_blood else get_tree().current_scene
	_blood = BLOOD_SCENE.instantiate() as BloodSystem
	_blood.name = "ReplayBlood"
	_blood.debug_keys = false
	_blood.process_mode = Node.PROCESS_MODE_ALWAYS
	parent.add_child(_blood)
	if _live_blood:
		parent.move_child(_blood, _live_blood.get_index() + 1)
	# the bodies lie on the floor: above the blood, under the walls
	_floor = Node2D.new()
	_floor.name = "ReplayBodies"
	_floor.process_mode = Node.PROCESS_MODE_ALWAYS
	parent.add_child(_floor)
	parent.move_child(_floor, _blood.get_index() + 1)

	_player = Node2D.new()
	_player.z_index = 1
	add_child(_player)
	_player_legs = _sprite(_player)
	_player_body = _sprite(_player)

	_baby = Sprite2D.new()
	_baby.z_index = 2
	add_child(_baby)

	_camera = Camera2D.new()
	_camera.process_callback = Camera2D.CAMERA2D_PROCESS_IDLE
	_camera.zoom = ZOOM
	add_child(_camera)
	_camera.make_current()


func _sprite(parent: Node) -> Sprite2D:
	var sprite := Sprite2D.new()
	parent.add_child(sprite)
	return sprite


func _build_overlay() -> void:
	RealGrade.make(self)
	_layer = CanvasLayer.new()
	_layer.layer = 10
	add_child(_layer)
	var view := get_viewport().get_visible_rect().size

	# letterbox: it's footage
	for y in [0.0, view.y - BAR]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.position = Vector2(0.0, y)
		bar.size = Vector2(view.x, BAR)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_layer.add_child(bar)
	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.size = view
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_fade)

	_title = _label(1, TAG_COLOR)
	_title.text = "WHAT REALLY HAPPENED"
	_title.position = Vector2(8.0, 9.0)
	_clock = _label(1, TAG_COLOR)
	_hint = _label(1, Color(0.6, 0.6, 0.62))
	_hint.text = "CLICK OR SPACE TO SKIP" if skippable else ""
	_hint.position = Vector2(view.x - _hint.size.x - 8.0, view.y - BAR + 9.0)
	_caption = _label(2, TEXT_COLOR)


func _label(scale: int, color: Color) -> PixelLabel:
	var label := PixelLabel.new()
	label.pixel_scale = scale
	label.color = color
	_layer.add_child(label)
	return label


func _place_caption() -> void:
	var view := get_viewport().get_visible_rect().size
	var y := view.y - BAR - _caption.size.y - 10.0
	_caption.position = Vector2(roundf((view.x - _caption.size.x) * 0.5), y)


## Lets it end (hold_at_end): at once if it is already waiting on its last frame.
func release() -> void:
	hold_at_end = false
	if _held:
		_held = false
		_next_moment()


## How long these moments take to play (s, at speed_scale 1): the tape at SPEED, the worst moment's
## slow part at SLOW.
static func estimate(the_moments: Array) -> float:
	var seconds := 0.0
	for m in the_moments:
		var length: float = maxf(0.0, float(m.end) - float(m.start))
		seconds += length / SPEED
		var key: Dictionary = m.get("key", {})
		if m.get("worst", false) and not key.is_empty():
			var slow_from := maxf(float(m.start), float(key.t) - SLOW_BEFORE)
			var slow_to := minf(float(m.end), float(key.t) + SLOW_AFTER)
			seconds += maxf(0.0, slow_to - slow_from) * (1.0 / SLOW - 1.0 / SPEED)
	return seconds


# --- the moments ------------------------------------------------------------------------------

func _next_moment() -> void:
	if hold_at_end and _moment >= 0 and _moment + 1 >= moments.size():
		_held = true  # the last frame stays up until release()
		return
	_moment += 1
	if _moment >= moments.size():
		_done = true
		_bullets = []
		queue_redraw()
		_caption.text = ""
		_clock.text = ""
		_hint.text = ""
		finished.emit()
		return
	var skipped := _t < float(_m.get("end", 0.0)) - 0.05  # skipped by a click: not a straight cut on
	_m = moments[_moment]
	moment_started.emit(_moment)
	if _m.get("follows", false) and _m.life == _life and not skipped:
		# straight on from the moment before: the same scene, a new caption
		_t = _m.start
		_caption.text = _m.caption
		_caption.modulate.a = 0.0
		_place_caption()
		_caption_shown = false
		return
	_clear_tags()
	if _m.life != _life:
		_life = _m.life
		for index in _actors:
			(_actors[index][0] as Node).queue_free()
		_actors.clear()
	_t = _m.start
	_set_the_scene()
	_next_event = 0
	while _next_event < _life.events.size() and _life.events[_next_event].t <= _t:
		_next_event += 1
	_caption.text = _m.caption
	_caption.modulate.a = 0.0
	_place_caption()
	_caption_shown = false
	_camera.zoom = ZOOM
	_fade.modulate.a = 1.0
	create_tween().tween_property(_fade, "modulate:a", 0.0, 0.35)
	_show(_t)
	_camera.global_position = _player.global_position
	_camera.reset_smoothing()


## The bodies and the blood as they were when the moment starts: everyone he had killed by then
## (the dead of the lives before, as far as their checkpoints kept them) and what he did to them.
func _set_the_scene() -> void:
	for child in _floor.get_children():
		child.free()
	_corpses.clear()
	_blood._drops.clear()
	_blood._pools.clear()
	_blood._drips.clear()
	_blood._img.fill(Color(0, 0, 0, 0))
	for l in RunRecorder.lives:
		var life := l as RunRecorder.Life
		if life.index > _life.index:
			break
		for index in life.deaths:
			var death: Dictionary = life.deaths[index]
			if life.is_canon(death.t) and (life != _life or death.t <= _t):
				_lay_body(life, index, false)
		for event in life.events:
			if event.type == "punch" and life.is_canon(event.t) and (life != _life or event.t <= _t):
				_punch(life, event)
	# let the spray land, and the pools spread all the way, at once
	for _i in 24:
		_blood._update_drops(1.0 / 30.0)
	for pool in _blood._pools:
		_blood._stamp_ring(pool.pos, 0.0, pool.max, pool.phase)
	_blood._pools.clear()
	_blood._drips.clear()
	_blood._tex.update(_blood._img)
	_blood._shake = 0.0
	Engine.time_scale = 1.0


## Someone's body on the floor: the human dead drawing, along the shot. `fresh`: they die now
## (the spray, the pool, a tag saying who they were).
func _lay_body(life: RunRecorder.Life, index: int, fresh: bool) -> void:
	var key := "%d:%d" % [life.index, index]
	var death: Dictionary = life.deaths.get(index, {})
	if death.is_empty() or _corpses.has(key):
		return
	var actor: Dictionary = life.actors[index]
	var dir: Vector2 = death.dir
	if fresh:
		var patient: bool = actor.kind == "patient"
		_blood.death(death.pos, dir, 1.4 if patient else 1.2)
	else:
		_blood.death(death.pos, dir)
	_blood.body_pool(death.pos)
	var sheet: Texture2D = actor.get("dead")
	if sheet == null:
		return
	var corpse := Sprite2D.new()
	corpse.name = "Body"
	corpse.texture = CharacterLook._lit_texture(CharacterLook.to_real(sheet), null)
	corpse.set_meta(CharacterLook.SHEET_META, sheet)
	_floor.add_child(corpse)
	corpse.global_position = death.pos
	corpse.global_rotation = dir.angle() if dir != Vector2.ZERO else 0.0
	_corpses[key] = corpse
	if fresh:
		corpse.modulate = Color(3, 3, 3)
		corpse.create_tween().tween_property(corpse, "modulate", Color.WHITE, 0.25)
		# who they were, under them; not when the caption whispered over them already says it
		var tag := RunRecorder.tag_of(actor.type, actor.kind)
		var named: bool = life == _m.get("life") and int(_m.get("key", {}).get("actor", -1)) == index 				and String(_m.get("caption", "")).to_lower().begins_with(tag.to_lower())
		if not named:
			_tag(tag, death.pos)


func _punch(life: RunRecorder.Life, event: Dictionary) -> void:
	var corpse: Sprite2D = _corpses.get("%d:%d" % [life.index, event.actor])
	if corpse == null:
		var best := 32.0
		for key in _corpses:
			var d := (_corpses[key] as Sprite2D).global_position.distance_to(event.pos)
			if d < best:
				best = d
				corpse = _corpses[key]
	if corpse:
		Gore.punch_body(corpse, event.dir)
	else:
		_blood.splatter(event.pos, event.dir, 1.4)


func _process(delta: float) -> void:
	_update_tags(delta)
	if _rewinding:
		_rewind_step(delta)
		return
	if _done or _moment < 0 or _held:
		return
	var key: Dictionary = _m.key
	var slow: bool = _m.worst and not key.is_empty() \
		and _t > key.t - SLOW_BEFORE and _t < key.t + SLOW_AFTER
	var before := _t
	_t += delta * (SLOW if slow else SPEED) * speed_scale
	var zoom := ZOOM_WORST if slow else ZOOM
	_camera.zoom = _camera.zoom.lerp(zoom, 1.0 - exp(-(3.0 if slow else 1.5) * delta))
	if _t >= _m.end:
		_next_moment()
		return
	_fire_events(before, _t)
	if not _caption_shown and ((key.is_empty() and _t > _m.start + 0.6) or (not key.is_empty() and _t >= key.t)):
		_caption_shown = true
		if captions:
			_whisper_caption()
		caption_due.emit(_moment)
	_show(_t)
	_camera.global_position = _camera.global_position.lerp(_player.global_position, 1.0 - exp(-6.0 * delta))
	for index in _flash.keys():
		_flash[index] -= delta
		if _flash[index] <= 0.0:
			_flash.erase(index)
	var seconds := _t
	_clock.text = "%d  %02d:%05.2f" % [_moment + 1, int(seconds / 60.0), fmod(seconds, 60.0)]
	_clock.position = Vector2(get_viewport().get_visible_rect().size.x - _clock.size.x - 8.0, 9.0)


func _fire_events(from: float, to: float) -> void:
	var events := _life.events
	while _next_event < events.size() and events[_next_event].t <= to:
		var event: Dictionary = events[_next_event]
		_next_event += 1
		if event.t <= from - 0.001 or not _life.is_canon(event.t):
			continue
		match event.type:
			"hit":
				_blood.splatter(event.pos, event.dir, 1.4)
				_blood.shake(3.0)
				_flash[event.actor] = 0.1
			"kill":
				_lay_body(_life, event.actor, true)
				if _actors.has(event.actor):
					(_actors[event.actor][0] as Node2D).visible = false
			"punch":
				_punch(_life, event)
			"block":
				_blood.splatter(event.pos, Vector2.from_angle(randf() * TAU), 0.7)
				_blood.shake(2.5)
				_flash[-1] = 0.12
			"wall":
				_blood.splatter(event.pos, Vector2.ZERO, 0.8)
				_blood.shake(3.0)
				_flash[-1] = 0.1
			"splash":
				_blood.death(event.pos, Vector2.ZERO, 2.0)
				_blood.pool(event.pos, 18.0, 1.5)


## Moves everyone to where the recording says they were at time t.
func _show(t: float) -> void:
	var frames := _life.frames
	if frames.is_empty():
		return
	var i := RunRecorder.frame_index_at(_life, t)
	var a: Dictionary = frames[i]
	var b: Dictionary = frames[mini(i + 1, frames.size() - 1)]
	var w := 0.0 if b.t <= a.t else clampf((t - a.t) / (b.t - a.t), 0.0, 1.0)

	var player_shown := false
	if a.has("player"):
		var p: Array = a.player
		player_shown = p[9] and p[10]
		_player.visible = player_shown
		_pose(_player, _player_body, _player_legs, p, b.get("player", p), w, true)

	var seen := {}
	var actors: Dictionary = a.get("actors", {})
	var next: Dictionary = b.get("actors", {})
	for index in actors:
		var parts: Array = _actor(index)
		var root := parts[0] as Node2D
		root.visible = not _corpses.has("%d:%d" % [_life.index, index])
		_pose(root, parts[2], parts[1], actors[index], next.get(index, actors[index]), w)
		root.modulate = Color(4, 4, 4) if _flash.has(index) else Color.WHITE
		seen[index] = true
	for index in _actors:
		if not seen.has(index):
			(_actors[index][0] as Node2D).visible = false

	# The pot is what it really is. While carried it rides in his arms; it is gone with him once he
	# has walked out.
	var pot_a: Array = a.get("pot", [])
	var carried: bool = not pot_a.is_empty() and pot_a[3] == Honeypot.PotState.CARRIED
	_baby.visible = not pot_a.is_empty() and (player_shown or not carried)
	if not pot_a.is_empty():
		var pot_b: Array = b.get("pot", pot_a)
		_baby.global_position = (pot_a[0] as Vector2).lerp(pot_b[0], w)
		_baby.global_rotation = lerp_angle(pot_a[1], pot_b[1], w)
		_baby.scale = Vector2.ONE * (CARRIED_SCALE if carried and not pot_a[5] else lerpf(pot_a[2], pot_b[2], w))
		var escaped: bool = GameManager.game_over_reason == "escaped"
		var harm: int = pot_a[4]
		if escaped and _m.get("escape", false) and _life.escape_time >= 0.0 and t >= _life.escape_time:
			harm = GameManager.harm
		_baby.texture = EndingReveal.baby_texture(mini(harm, GameManager.harm) if escaped else harm)
		_baby.modulate = Color(4, 4, 4) if _flash.has(-1) else Color.WHITE

	_bullets = a.get("bullets", [])
	queue_redraw()


func _actor(index: int) -> Array:
	if not _actors.has(index):
		var root := Node2D.new()
		add_child(root)
		_actors[index] = [root, _sprite(root), _sprite(root)]
	return _actors[index]


## One character as recorded: [pos, rot, body texture, hframes, vframes, frame, legs texture,
## legs frame, legs rot, visible, ...], drawn as the person they really were.
## `bare`: the player, drawn with his shoulder bare (_bare_shoulder).
func _pose(root: Node2D, body: Sprite2D, legs: Sprite2D, p: Array, q: Array, w: float, bare := false) -> void:
	root.global_position = (p[0] as Vector2).lerp(q[0], w)
	var texture := _bare_shoulder(p[2]) if bare else CharacterLook.to_real(p[2])
	if body.texture != texture or body.hframes != p[3] or body.vframes != p[4]:
		body.frame = 0
		body.texture = texture
		body.hframes = maxi(1, p[3])
		body.vframes = maxi(1, p[4])
	body.frame = clampi(p[5], 0, body.hframes * body.vframes - 1)
	body.global_rotation = lerp_angle(p[1], q[1], w)
	var legs_texture: Texture2D = CharacterLook.to_real(p[6]) if p[6] else null
	legs.visible = legs_texture != null
	if legs_texture:
		if legs.texture != legs_texture:
			legs.frame = 0
			legs.texture = legs_texture
			legs.hframes = maxi(1, legs_texture.get_width() / LEG_FRAME)
			legs.vframes = maxi(1, legs_texture.get_height() / LEG_FRAME)
		legs.frame = clampi(p[7], 0, legs.hframes * legs.vframes - 1)
		legs.global_rotation = p[8]


## His drawings carry the pot on his shoulder (the real-world ones: the baby; the strikes have no
## real-world drawing at all, so they'd show the honey pot). The replay draws her itself, where
## she really was, so he is shown with the shoulder bare (<sheet>_nopot.png).
static func _bare_shoulder(texture: Texture2D) -> Texture2D:
	var sheet := texture
	if texture is CanvasTexture:
		sheet = (texture as CanvasTexture).diffuse_texture
	if sheet == null:
		return texture
	var bare := PlayerController._without_pot(sheet)
	if bare == sheet:
		return CharacterLook.to_real(texture)
	return CharacterLook._lit_texture(bare, null) if texture is CanvasTexture else bare


# --- tags: who they really were ---------------------------------------------------------------

## Who a body was, whispered under it (it stays while the moment plays).
func _tag(text: String, at: Vector2) -> void:
	var w := _whisper(text, 1, TAG_COLOR, 0.85, 1000000.0)
	_tags.append([w, at, Vector2(0.0, 14.0)])
	_update_tags(0.0)


## The moment's caption, whispered over where it happened (the worst thing in it, or him).
func _whisper_caption() -> void:
	var key: Dictionary = _m.key
	var at: Vector2 = key.get("pos", _player.global_position) if not key.is_empty() else _player.global_position
	var lines := String(_m.caption).split("\n")
	for i in lines.size():
		var w := _whisper(lines[i], 1, TEXT_COLOR, 0.95, 2.4 + 0.4 * i, 0.25 * i)
		_tags.append([w, at, Vector2(0.0, -34.0 + 11.0 * i)])
	_update_tags(0.0)


func _whisper(text: String, scale: int, colour: Color, alpha: float, hold: float, delay: float = 0.0) -> Whisper:
	var w := Whisper.new()
	w.text = text
	w.pixel_scale = scale
	w.color = colour
	w.max_alpha = alpha
	w.hold_time = hold
	w.char_time = 0.05
	w.fade_time = 0.8
	w.drift = Vector2(0.0, -3.0)
	if delay > 0.0:
		w.visible = false
		get_tree().create_timer(delay, true, false, true).timeout.connect(func() -> void:
			if is_instance_valid(w):
				w.visible = true)
	_layer.add_child(w)
	return w


## The whispers stay on what they are about as the camera moves (they drift a little off it).
func _update_tags(_delta: float) -> void:
	var to_screen := get_viewport().get_canvas_transform()
	for tag in _tags:
		if not is_instance_valid(tag[0]):
			continue
		var w: Whisper = tag[0]
		var at: Vector2 = to_screen * (tag[1] as Vector2)
		var off: Vector2 = tag[2]
		w.place(at + Vector2(-w.text_size().x * 0.5, off.y * _camera.zoom.y))
	_tags = _tags.filter(func(tag: Array) -> bool: return is_instance_valid(tag[0]))


func _clear_tags() -> void:
	for tag in _tags:
		if is_instance_valid(tag[0]):
			tag[0].fade_out(0.3)
	_tags.clear()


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


func _unhandled_input(event: InputEvent) -> void:
	if _done or not skippable:
		return
	if event.is_action_pressed("Shoot") or event.is_action_pressed("Dash"):
		get_viewport().set_input_as_handled()
		if _rewinding:
			_end_rewind()
		else:
			_next_moment()


# --- the rewind -------------------------------------------------------------------------------
# Before the first moment the tape runs back: the whole run (every life, the last first) plays
# backwards in REWIND_TIME, speeding up and braking into the first moment, under a VHS rewind look
# (ui/ending/vhs_rewind.gdshader) with a blinking REW. The dead get up again, the level's blood
# dries back up, he walks backwards through all of it with her. Then a white snap, and the first
# moment plays forward. Sfx "rewind" at the start, "rewind_stop" at the snap.

## Starts the rewind. False if there's nothing to rewind (then the replay starts right away).
func _start_rewind() -> bool:
	if moments.is_empty() or RunRecorder.lives.is_empty():
		return false
	var first: RunRecorder.Life = moments[0].life
	_rewind_segments.clear()
	_rewind_length = 0.0
	for i in range(RunRecorder.lives.size() - 1, -1, -1):
		var life: RunRecorder.Life = RunRecorder.lives[i]
		if life.index < first.index:
			break
		var lo: float = moments[0].start if life == first else 0.0
		if life.time > lo and not life.frames.is_empty():
			_rewind_segments.append([life, life.time, lo])
			_rewind_length += life.time - lo
	if _rewind_length < 0.5:
		return false
	_rewind_time = clampf(_rewind_length / 6.0, REWIND_MIN, REWIND_TIME)
	_rewinding = true
	_rewind_clock = 0.0
	# every body there will ever be; each one gets up when the tape passes its death
	for l in RunRecorder.lives:
		var life := l as RunRecorder.Life
		for index in life.deaths:
			var death: Dictionary = life.deaths[index]
			var sheet: Texture2D = life.actors[index].get("dead")
			if sheet == null:
				continue
			var corpse := Sprite2D.new()
			corpse.texture = CharacterLook._lit_texture(CharacterLook.to_real(sheet), null)
			_floor.add_child(corpse)
			corpse.global_position = death.pos
			var dir: Vector2 = death.dir
			corpse.global_rotation = dir.angle() if dir != Vector2.ZERO else 0.0
			_rewind_bodies.append([corpse, life.index, death.t, life.is_canon(death.t)])
	# the blood as he left it, drying back up as the tape runs back
	if _live_blood:
		_live_blood.visible = true
		_live_blood.modulate.a = 1.0
	_build_vhs()
	_title.text = ""
	_fade.modulate.a = 0.0
	_camera.zoom = Vector2.ONE
	_sfx("rewind")
	_rewind_to(0.0)
	_camera.global_position = _player.global_position
	_camera.reset_smoothing()
	print("Replay: rewinding %.1f s of tape in %.1f s" % [_rewind_length, _rewind_time])
	return true


func _build_vhs() -> void:
	var view := get_viewport().get_visible_rect().size
	_vhs = CanvasLayer.new()
	_vhs.name = "Rewind"
	_vhs.layer = 9  # over the level and its light, under the letterbox and the labels
	add_child(_vhs)
	_vhs_rect = ColorRect.new()
	_vhs_rect.size = view
	_vhs_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = REWIND_SHADER
	_vhs_rect.material = material
	_vhs.add_child(_vhs_rect)
	# the VCR's own REW and two arrows, crisp over the picture
	_rew = Control.new()
	_rew.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rew.position = Vector2(14.0, BAR + 10.0)
	_layer.add_child(_rew)
	var label := PixelLabel.new()
	label.pixel_scale = 2
	label.color = Color.WHITE
	label.text = "REW"
	_rew.add_child(label)
	var arrows := Control.new()
	arrows.position = Vector2(label.size.x + 8.0, 0.0)
	arrows.draw.connect(func() -> void:
		for k in 2:
			var x := 12.0 * k
			arrows.draw_colored_polygon(PackedVector2Array([Vector2(x, 7), Vector2(x + 11, 0),
				Vector2(x + 11, 14)]), Color.WHITE))
	_rew.add_child(arrows)


func _rewind_step(delta: float) -> void:
	_rewind_clock += delta
	var x := clampf(_rewind_clock / _rewind_time, 0.0, 1.0)
	var eased := x * x * (3.0 - 2.0 * x)  # speeds up, then brakes into the first moment
	_rewind_to(eased * _rewind_length)
	(_vhs_rect.material as ShaderMaterial).set_shader_parameter("speed", 4.0 * x * (1.0 - x))
	_camera.global_position = _camera.global_position.lerp(_player.global_position, 1.0 - exp(-30.0 * delta))
	if _live_blood:
		_live_blood.modulate.a = 1.0 - eased
	_rew.visible = fmod(_rewind_clock, 0.36) < 0.24
	_clock.text = "%02d:%05.2f" % [int(_t / 60.0), fmod(_t, 60.0)]
	_clock.position = Vector2(get_viewport().get_visible_rect().size.x - _clock.size.x - 8.0, 9.0)
	if x >= 1.0:
		_end_rewind()


## Shows the run `u` seconds of tape back from its end.
func _rewind_to(u: float) -> void:
	var left := u
	for i in _rewind_segments.size():
		var segment: Array = _rewind_segments[i]
		var span: float = segment[1] - segment[2]
		if left > span and i < _rewind_segments.size() - 1:
			left -= span
			continue
		var life: RunRecorder.Life = segment[0]
		if life != _life:
			_life = life
			for index in _actors:
				(_actors[index][0] as Node).queue_free()
			_actors.clear()
		_t = maxf(segment[2], segment[1] - left)
		_show(_t)
		for body in _rewind_bodies:
			(body[0] as Sprite2D).visible = (body[1] < _life.index and body[3]) \
				or (body[1] == _life.index and body[2] <= _t)
		return


## The snap: the tape stops, a white flash, and the first moment plays forward.
func _end_rewind() -> void:
	if not _rewinding:
		return
	_rewinding = false
	_sfx("rewind_stop")
	_rewind_bodies.clear()  # they are on the floor node: the first moment clears it
	if _live_blood:
		_live_blood.visible = false
		_live_blood.modulate.a = 1.0
	_vhs.queue_free()
	_rew.queue_free()
	_title.text = "WHAT REALLY HAPPENED"
	_next_moment()
	_fade.color = Color.WHITE
	var back := create_tween()
	back.tween_interval(0.4)
	back.tween_callback(func() -> void: _fade.color = Color.BLACK)
	_camera.zoom = ZOOM * 1.18  # a jolt, settling back (_process)


func _sfx(sound: String) -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx:
		sfx.call("play", sound)
