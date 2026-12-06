extends CanvasLayer

## Dialogue UI scene.
## A black bar covers the bottom 20% of the screen, decorated at its top by
## Dialogue_decor.png (center) and Dialogue_tile.png (sides, tiled to the
## edges). It shows a speaker name (immediately) and conversation text that
## writes itself (typewriter). Comma = 250ms pause, dot = 500ms pause.
## <name X> sets the speaker, <next> ends the current text and waits for a
## click (showing dialogue_continue.png, bouncing), <end> ends the whole
## conversation and waits for a click (showing dialogue_start.png plus
## dialogue_go.png above it, both poking right). After <end> we return to
## the menu.
##
## Two character sprites can stand behind the bar (left/right):
## <define_L IMG> / <define_R IMG> fade the sprite in, <person L> / <person R>
## focus that side (slightly larger, nudged toward center) and unfocus the
## other.
##
## <face_L IMG> / <face_R IMG> swap that side's sprite at once (a new expression), keeping its
## place, size and focus. person_x_ratio places them (negative: partly past the screen edge).
##
## <event NAME> emits the event signal when the text reaches it, so the scene
## running the dialogue can react (a whisper, a flicker of the light).
##
## <name > with nothing after it: no name (nobody there). <speed X> types the rest of that
## line X times as fast (0.1: ten times slower).
##
## Dialogue source: res://dialogue/Sample.txt, or set dialogue_file /
## dialogue_text before adding the scene to the tree (the intro and the
## in-game dialogues do, see Scripts/Story.gd). After <end> it loads
## next_scene; with next_scene empty it only emits dialogue_finished and the
## owner takes it away.

signal dialogue_finished
## The text reached an <event NAME> tag.
signal event(name: String)
## <person L> / <person R> moved the focus to that side.
signal focus_changed(side: String)

const BAR_HEIGHT_RATIO := 0.2
const CHAR_TIME := 0.02
const COMMA_WAIT := 0.125
const DOT_WAIT := 0.25
const BOUNCE_SPEED := 4.0
const BOUNCE_AMOUNT := 4.0
const POKE_AMOUNT := 6.0
const MARGIN := 16.0
const DECOR_LIFT := 16.0  # how far the top decoration floats above the bar
const BAR_X_RATIO := 0.0  # the dialogue bar is shifted this far right (and narrowed)
const PERSON_X_RATIO := 0.10  # persons stand this far in from their screen edge
const ICON_SCALE := 2.0  # indicator icons (continue/start/go) drawn at this scale
const FOCUS_SCALE := 1.15
const FOCUS_SHIFT := 8.0  # px the focused sprite nudges toward the center
const UNFOCUSED_DARKEN := 0.55  # unfocused sprites are darkened to this
const FADE_TIME := 0.5
const DIALOGUE_FILE := "res://dialogue/Sample.txt"

## Where the conversation is read from.
@export_file("*.txt") var dialogue_file := DIALOGUE_FILE
## The conversation itself, in the same format; wins over dialogue_file when set.
@export_multiline var dialogue_text := ""
## Loaded after <end>. Empty: stay here, only emit dialogue_finished.
@export_file("*.tscn") var next_scene := "res://scene1.tscn"
## How far in from their screen edge the persons stand (share of the width; negative: partly off).
@export var person_x_ratio := PERSON_X_RATIO

@onready var root: Control = $Root
@onready var left_person: TextureRect = $Root/LeftPerson
@onready var right_person: TextureRect = $Root/RightPerson
@onready var bar: ColorRect = $Root/Bar
@onready var decor: TextureRect = $Root/Bar/Decor
@onready var tile_left: TextureRect = $Root/Bar/TileLeft
@onready var tile_right: TextureRect = $Root/Bar/TileRight
@onready var name_label: PixelLabel = $Root/Bar/Name
@onready var text_label: PixelLabel = $Root/Bar/Text
@onready var continue_icon: TextureRect = $Root/Bar/ContinueIcon
@onready var start_icon: TextureRect = $Root/Bar/StartIcon
@onready var go_icon: TextureRect = $Root/Bar/GoIcon

signal clicked

var _segments: Array[Dictionary] = []  # {name, parts, ends_conversation}
var _bounce_t := 0.0
var _continue_home := Vector2.ZERO
var _start_home := Vector2.ZERO
var _go_home := Vector2.ZERO
var _left_home := Vector2.ZERO
var _right_home := Vector2.ZERO
var _focus := ""  # "L", "R" or ""
var _typing := false
var _skip_typing := false
var _speed := 1.0  # <speed X>, for the rest of the line
var _person_size := {"L": 1.0, "R": 1.0}
var _person_dim := {"L": 1.0, "R": 1.0}
## Clicks move it on. Off: only advance() does (the ending's talk over the replay), and the arrows
## that ask for a click don't show.
var takes_clicks := true

func _ready() -> void:
	_load_textures()
	_parse_dialogue(_read_dialogue_file())
	root.resized.connect(_layout)
	_layout()
	continue_icon.visible = false
	start_icon.visible = false
	go_icon.visible = false
	_run_conversation()

func _load_textures() -> void:
	# Real art wins; otherwise a generated placeholder keeps the UI visible.
	decor.texture = _load_tex("res://ui/Dialogue_decor.png", _placeholder_tex(Vector2i(64, 16), "bar"))
	tile_left.texture = _load_tex("res://ui/Dialogue_tile.png", _placeholder_tex(Vector2i(16, 16), "tile"))
	tile_right.texture = _load_tex("res://ui/Dialogue_tile.png", _placeholder_tex(Vector2i(16, 16), "tile"))
	tile_left.stretch_mode = TextureRect.STRETCH_TILE
	tile_right.stretch_mode = TextureRect.STRETCH_TILE
	continue_icon.texture = _load_tex("res://ui/dialogue_continue.png", _placeholder_tex(Vector2i(16, 16), "down"))
	start_icon.texture = _load_tex("res://ui/dialogue_start.png", _placeholder_tex(Vector2i(16, 16), "right"))
	go_icon.texture = _load_tex("res://ui/dialogue_go.png", _placeholder_tex(Vector2i(16, 16), "right"))

func _load_tex(path: String, placeholder: Texture2D) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path)
	return placeholder

## Generates a simple placeholder texture so the UI is visible before the
## real PNGs are added. shape: "bar", "tile", "down" (continue), "right" (start).
func _placeholder_tex(size: Vector2i, shape: String) -> Texture2D:
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	match shape:
		"bar":
			img.fill(Color(0.9, 0.7, 0.2))
		"tile":
			img.fill(Color(0.9, 0.7, 0.2, 0.6))
		"down":  # down-pointing triangle (continue)
			for y in range(size.y):
				for x in range(size.x):
					if y <= size.y * (1.0 - abs(2.0 * x / float(size.x) - 1.0)):
						img.set_pixel(x, y, Color.WHITE)
		"right":  # right-pointing arrow (start)
			for y in range(size.y):
				for x in range(size.x):
					if x <= size.x * (1.0 - abs(2.0 * y / float(size.y) - 1.0)):
						img.set_pixel(x, y, Color.WHITE)
	return ImageTexture.create_from_image(img)

func _read_dialogue_file() -> String:
	if dialogue_text != "":
		return dialogue_text
	if not FileAccess.file_exists(dialogue_file):
		push_warning("Dialogue file missing: " + dialogue_file)
		return ""
	return FileAccess.open(dialogue_file, FileAccess.READ).get_as_text()

func _parse_dialogue(content: String) -> void:
	content = content.replace("\r\n", "\n").replace("\r", "\n")
	var split_re := RegEx.new()
	split_re.compile("<(next|end)>")
	var matches := split_re.search_all(content)
	var start := 0
	for m in matches:
		var seg_text := content.substr(start, m.get_start() - start)
		start = m.get_end()
		_segments.append(_make_segment(seg_text, m.get_string(1) == "end"))
	if start < content.length():
		_segments.append(_make_segment(content.substr(start), false))

func _make_segment(raw: String, ends_conversation: bool) -> Dictionary:
	# A line break right after <next> only keeps the file readable; it's not part of the text.
	raw = raw.strip_edges()
	var name := ""
	var text := raw
	var name_re := RegEx.new()
	name_re.compile("<name\\s+([^>]*)>")
	var m := name_re.search(raw)
	if m != null:
		name = m.get_string(1).strip_edges()
		# Remove only the name tag itself; other tags (<define_L>, <person>...)
		# may appear before or after it and must survive.
		text = raw.substr(0, m.get_start()) + raw.substr(m.get_end())
	return {
		"name": name,
		"has_name": m != null,
		"parts": _tokenize(text),
		"ends_conversation": ends_conversation,
	}

## Splits segment text into text runs and control tags
## (<define_L IMG>, <define_R IMG>, <person L>, <person R>, <event NAME>).
func _tokenize(text: String) -> Array[Dictionary]:
	var tag_re := RegEx.new()
	tag_re.compile("<(define_L|define_R|face_L|face_R|person|event|speed)\\s+([^>]*)>")
	var parts: Array[Dictionary] = []
	var start := 0
	for m in tag_re.search_all(text):
		if m.get_start() > start:
			parts.append({"kind": "text", "value": text.substr(start, m.get_start() - start)})
		parts.append({"kind": m.get_string(1), "value": m.get_string(2).strip_edges()})
		start = m.get_end()
	if start < text.length():
		parts.append({"kind": "text", "value": text.substr(start)})
	return parts

func _run_conversation() -> void:
	for seg in _segments:
		if seg["has_name"]:
			name_label.text = seg["name"]  # name appears immediately (empty: nobody)
		_speed = 1.0
		text_label.text = ""
		continue_icon.visible = false
		start_icon.visible = false
		go_icon.visible = false
		for part in seg["parts"]:
			match part["kind"]:
				"text":
					_typing = true
					_skip_typing = false
					await _type_text(part["value"])
					_typing = false
				"define_L":
					_define_person("L", part["value"])
				"define_R":
					_define_person("R", part["value"])
				"face_L":
					_set_face("L", part["value"])
				"face_R":
					_set_face("R", part["value"])
				"person":
					_set_focus(part["value"])
				"event":
					event.emit(part["value"])
				"speed":
					_speed = maxf(0.01, float(part["value"]))
		if seg["ends_conversation"]:
			# Whole conversation written: show the start arrow (+ go icon
			# above it), wait for click.
			start_icon.visible = takes_clicks  # no click to ask for: no arrow
			go_icon.visible = takes_clicks
			await clicked
			dialogue_finished.emit()
			if next_scene != "":
				get_tree().change_scene_to_file(next_scene)
			return
		else:
			# Current text finished: show the continue indicator, wait.
			continue_icon.visible = takes_clicks
			await clicked

func _type_text(value: String) -> void:
	for i in range(value.length()):
		if _skip_typing:
			# Left click while typing: write the rest instantly.
			text_label.text = value
			return
		var ch: String = value.substr(i, 1)
		text_label.text += ch
		if i % 2 == 0 and ch.strip_edges() != "" and not ch in ",.!?-'\"":
			_blip()
		if ch == ",":
			await get_tree().create_timer(COMMA_WAIT / _speed).timeout
		elif ch == ".":
			await get_tree().create_timer(DOT_WAIT / _speed).timeout
		else:
			await get_tree().create_timer(CHAR_TIME / _speed).timeout

## A voice blip for the letter just typed, by who is talking: the player higher, the other (his
## alter ego) lower, both with the same voice; the penguin its own. A small random pitch each time.
const VOICE_PITCH := {"YOU": 1.18, "THE OTHER": 0.78}
## No voice: nobody there (no name), and her (the good ending: she cries).
const QUIET := ["", "HONEY"]

func _blip() -> void:
	var speaker := name_label.text.strip_edges().to_upper()
	if speaker in QUIET:
		return
	var sound := "dialog_penguin" if speaker.contains("PENGUIN") else "dialog_player"
	var pitch: float = VOICE_PITCH.get(speaker, 1.0) * randf_range(0.94, 1.06)
	var sfx := get_node_or_null("/root/Sfx")
	if sfx:
		sfx.play(sound, null, -4.0, pitch)


func _define_person(side: String, img_path: String) -> void:
	var spr := left_person if side == "L" else right_person
	var tex: Texture2D = null
	# Accept full res:// paths as well as bare names (person_1 -> ui/dialogue png).
	for candidate in [img_path, "res://ui/" + img_path + ".png", "res://dialogue/" + img_path + ".png"]:
		if ResourceLoader.exists(candidate):
			tex = load(candidate)
			break
	if tex == null:
		push_warning("Person sprite missing: " + img_path)
		tex = _placeholder_tex(Vector2i(48, 64), "bar")
	spr.texture = tex
	spr.size = tex.get_size()
	spr.pivot_offset = Vector2(spr.size.x / 2.0, spr.size.y)  # scale from bottom center
	# Start unfocused (darkened); the fade-in keeps that color.
	spr.modulate = Color(UNFOCUSED_DARKEN, UNFOCUSED_DARKEN, UNFOCUSED_DARKEN, 0.0)
	_layout_person(side)
	var tw := create_tween()
	tw.tween_property(spr, "modulate:a", 1.0, FADE_TIME)  # fade in

## A new expression for that side: the texture changes at once, nothing else does.
func _set_face(side: String, img_path: String) -> void:
	var spr := left_person if side == "L" else right_person
	for candidate in [img_path, "res://ui/" + img_path + ".png", "res://dialogue/" + img_path + ".png"]:
		if ResourceLoader.exists(candidate):
			spr.texture = load(candidate)
			return
	push_warning("Face sprite missing: " + img_path)

func _set_focus(side: String) -> void:
	_focus = side
	_apply_focus()
	focus_changed.emit(side)

func _apply_focus(time: float = 0.25) -> void:
	# Focused side: slightly larger, nudged toward the center, full color.
	# Unfocused sides (including the initial state, _focus == ""): normal
	# size/position, darkened. Pivot is bottom-center, feet stay planted.
	# On top of that each side's own size and light (set_person_look).
	for side in ["L", "R"]:
		var spr := left_person if side == "L" else right_person
		var home := _left_home if side == "L" else _right_home
		var focused: bool = _focus == side
		var shade: float = (1.0 if focused else UNFOCUSED_DARKEN) * float(_person_dim[side])
		var t := create_tween().set_parallel()
		t.tween_property(spr, "scale", Vector2.ONE * (FOCUS_SCALE if focused else 1.0) * float(_person_size[side]), time)
		t.tween_property(spr, "position:x", home.x + (FOCUS_SHIFT if focused else 0.0) * (1.0 if side == "L" else -1.0), time)
		t.tween_property(spr, "modulate", Color(shade, shade, shade), time)

## One side's own size (times the focus size, from the bottom middle) and light (times the focus
## light), eased in over `time` s. The ending: the other grows over the player, who shrinks and dims.
func set_person_look(side: String, size_mult: float, light: float = 1.0, time: float = 0.25) -> void:
	_person_size[side] = size_mult
	_person_dim[side] = light
	_apply_focus(time)

## Moves the conversation on as a click would: the rest of the line at once, or the next line.
func advance() -> void:
	if _typing:
		_skip_typing = true
	else:
		clicked.emit()

func _input(event: InputEvent) -> void:
	if not takes_clicks:
		return
	if event is InputEventMouseButton \
			and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		advance()  # the rest of the line, or past <next> / <end>

func _process(delta: float) -> void:
	_bounce_t += delta
	if continue_icon.visible:
		# Slowly bounding up and down.
		continue_icon.position = _continue_home + Vector2(0, sin(_bounce_t * BOUNCE_SPEED) * BOUNCE_AMOUNT)
	if start_icon.visible:
		# Right-facing arrow poking to its right; the go icon above moves too.
		var poke := Vector2(abs(sin(_bounce_t * BOUNCE_SPEED)) * POKE_AMOUNT, 0)
		start_icon.position = _start_home + poke
		go_icon.position = _go_home + poke

func _layout() -> void:
	var s := root.size
	if s == Vector2.ZERO:
		s = get_viewport().get_visible_rect().size
	var bar_h := s.y * BAR_HEIGHT_RATIO
	bar.position = Vector2(s.x * BAR_X_RATIO, s.y - bar_h)
	bar.size = Vector2(s.x * (1.0 - BAR_X_RATIO), bar_h)
	var bw := bar.size.x  # bar-local width for children laid out below

	# Character sprites stand behind the bar, feet on its top edge, 10% in
	# from their respective screen edges.
	_layout_person("L")
	_layout_person("R")

	# Decoration along the top edge of the bar: decor centered, tiles on sides.
	var decor_size := _tex_size(decor, decor.custom_minimum_size)
	decor.size = decor_size
	decor.position = Vector2((bw - decor_size.x) / 2.0, -decor_size.y / 2.0 - DECOR_LIFT)
	var tile_size := _tex_size(tile_left, tile_left.custom_minimum_size)
	tile_left.size = Vector2(decor.position.x, tile_size.y)
	tile_left.position = Vector2(0, -tile_size.y / 2.0 - DECOR_LIFT)
	tile_right.size = Vector2(bw - decor.position.x - decor_size.x, tile_size.y)
	tile_right.position = Vector2(decor.position.x + decor_size.x, -tile_size.y / 2.0 - DECOR_LIFT)

	# Name and text inside the bar.
	name_label.position = Vector2(MARGIN, MARGIN * 0.5)
	text_label.position = Vector2(MARGIN, MARGIN * 0.5 + name_label.size.y + 8.0)

	# Indicators at the bottom right of the bar, drawn at ICON_SCALE;
	# go icon floats above start.
	var ci := _tex_size(continue_icon, continue_icon.custom_minimum_size) * ICON_SCALE
	continue_icon.size = ci
	_continue_home = Vector2(bw - ci.x - MARGIN, bar_h - ci.y - MARGIN * 0.5)
	continue_icon.position = _continue_home
	var si := _tex_size(start_icon, start_icon.custom_minimum_size) * ICON_SCALE
	start_icon.size = si
	_start_home = Vector2(bw - si.x - MARGIN, bar_h - si.y - MARGIN * 0.5)
	start_icon.position = _start_home
	var gi := _tex_size(go_icon, go_icon.custom_minimum_size) * ICON_SCALE
	go_icon.size = gi
	_go_home = Vector2(_start_home.x, _start_home.y - gi.y - 4.0)
	go_icon.position = _go_home

func _layout_person(side: String) -> void:
	var spr := left_person if side == "L" else right_person
	var s := root.size
	if s == Vector2.ZERO:
		s = get_viewport().get_visible_rect().size
	var bar_top := s.y - s.y * BAR_HEIGHT_RATIO
	var home := Vector2(s.x * person_x_ratio, bar_top - spr.size.y) \
		if side == "L" \
		else Vector2(s.x * (1.0 - person_x_ratio) - spr.size.x, bar_top - spr.size.y)
	if side == "L":
		_left_home = home
	else:
		_right_home = home
	# Keep the current focus offset when re-laying out.
	var shift := FOCUS_SHIFT if _focus == side else 0.0
	spr.position = home + Vector2(shift if side == "L" else -shift, 0)

func _tex_size(tex_rect: TextureRect, fallback: Vector2) -> Vector2:
	if tex_rect.texture != null:
		return tex_rect.texture.get_size()
	return fallback
