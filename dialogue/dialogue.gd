extends CanvasLayer

## Dialogue UI scene.
## A black bar covers the bottom 20% of the screen, decorated at its top by
## Dialogue_decor.png (center) and Dialogue_tile.png (sides, tiled to the
## edges). It shows a speaker name (immediately) and conversation text that
## writes itself (typewriter). Comma = 250ms pause, dot = 500ms pause.
## <name X> sets the speaker, <next> ends the current text and waits for a
## click (showing dialogue_continue.png, bouncing), <end> ends the whole
## conversation and waits for a click (showing dialogue_start.png, a
## right-facing arrow that pokes right). After <end> we return to the menu.
##
## Dialogue source: res://dialogue/Sample.txt

signal dialogue_finished

const BAR_HEIGHT_RATIO := 0.2
const CHAR_TIME := 0.04
const COMMA_WAIT := 0.25
const DOT_WAIT := 0.5
const BOUNCE_SPEED := 4.0
const BOUNCE_AMOUNT := 4.0
const POKE_AMOUNT := 6.0
const MARGIN := 16.0
const DECOR_LIFT := 32.0  # how far the top decoration floats above the bar
const DIALOGUE_FILE := "res://dialogue/Sample.txt"

@onready var root: Control = $Root
@onready var bar: ColorRect = $Root/Bar
@onready var decor: TextureRect = $Root/Bar/Decor
@onready var tile_left: TextureRect = $Root/Bar/TileLeft
@onready var tile_right: TextureRect = $Root/Bar/TileRight
@onready var name_label: PixelLabel = $Root/Bar/Name
@onready var text_label: PixelLabel = $Root/Bar/Text
@onready var continue_icon: TextureRect = $Root/Bar/ContinueIcon
@onready var start_icon: TextureRect = $Root/Bar/StartIcon

signal clicked

var _segments: Array[Dictionary] = []  # {name, text, ends_conversation}
var _bounce_t := 0.0
var _continue_home := Vector2.ZERO
var _start_home := Vector2.ZERO

func _ready() -> void:
	_load_textures()
	_parse_dialogue(_read_dialogue_file())
	root.resized.connect(_layout)
	_layout()
	continue_icon.visible = false
	start_icon.visible = false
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
	if not FileAccess.file_exists(DIALOGUE_FILE):
		push_warning("Dialogue file missing: " + DIALOGUE_FILE)
		return ""
	return FileAccess.open(DIALOGUE_FILE, FileAccess.READ).get_as_text()

func _parse_dialogue(content: String) -> void:
	content = content.replace("\r\n", "\n").replace("\r", "\n")
	var split_re := RegEx.new()
	split_re.compile("<(next|end)>")
	var name_re := RegEx.new()
	name_re.compile("<name\\s+([^>]*)>")

	var matches := split_re.search_all(content)
	var start := 0
	for m in matches:
		var seg_text := content.substr(start, m.get_start() - start)
		start = m.get_end()
		_segments.append(_make_segment(seg_text, m.get_string(1) == "end"))
	if start < content.length():
		_segments.append(_make_segment(content.substr(start), false))

func _make_segment(raw: String, ends_conversation: bool) -> Dictionary:
	var name := ""
	var text := raw
	var name_re := RegEx.new()
	name_re.compile("<name\\s+([^>]*)>")
	var m := name_re.search(raw)
	if m != null:
		name = m.get_string(1).strip_edges()
		text = raw.substr(m.get_end())
	text = text.strip_edges()
	return {"name": name, "text": text, "ends_conversation": ends_conversation}

func _run_conversation() -> void:
	for seg in _segments:
		if seg["name"] != "":
			name_label.text = seg["name"]  # name appears immediately
		text_label.text = ""
		continue_icon.visible = false
		start_icon.visible = false
		for i in range(seg["text"].length()):
			var ch: String = seg["text"].substr(i, 1)
			text_label.text += ch
			if ch == ",":
				await get_tree().create_timer(COMMA_WAIT).timeout
			elif ch == ".":
				await get_tree().create_timer(DOT_WAIT).timeout
			else:
				await get_tree().create_timer(CHAR_TIME).timeout
		if seg["ends_conversation"]:
			# Whole conversation written: show the start arrow, wait for click.
			start_icon.visible = true
			await clicked
			dialogue_finished.emit()
			get_tree().change_scene_to_file("res://scene1.tscn")
			return
		else:
			# Current text finished: show the continue indicator, wait.
			continue_icon.visible = true
			await clicked

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton \
			and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		clicked.emit()

func _process(delta: float) -> void:
	_bounce_t += delta
	if continue_icon.visible:
		# Slowly bounding up and down.
		continue_icon.position = _continue_home + Vector2(0, sin(_bounce_t * BOUNCE_SPEED) * BOUNCE_AMOUNT)
	if start_icon.visible:
		# Right-facing arrow poking to its right.
		start_icon.position = _start_home + Vector2(abs(sin(_bounce_t * BOUNCE_SPEED)) * POKE_AMOUNT, 0)

func _layout() -> void:
	var s := root.size
	if s == Vector2.ZERO:
		s = get_viewport().get_visible_rect().size
	var bar_h := s.y * BAR_HEIGHT_RATIO
	bar.position = Vector2(0, s.y - bar_h)
	bar.size = Vector2(s.x, bar_h)

	# Decoration along the top edge of the bar: decor centered, tiles on sides.
	var decor_size := _tex_size(decor, decor.custom_minimum_size)
	decor.size = decor_size
	decor.position = Vector2((s.x - decor_size.x) / 2.0, -decor_size.y / 2.0 - DECOR_LIFT)
	var tile_size := _tex_size(tile_left, tile_left.custom_minimum_size)
	tile_left.size = Vector2(decor.position.x, tile_size.y)
	tile_left.position = Vector2(0, -tile_size.y / 2.0 - DECOR_LIFT)
	tile_right.size = Vector2(s.x - decor.position.x - decor_size.x, tile_size.y)
	tile_right.position = Vector2(decor.position.x + decor_size.x, -tile_size.y / 2.0 - DECOR_LIFT)

	# Name and text inside the bar.
	name_label.position = Vector2(MARGIN, MARGIN * 0.5)
	text_label.position = Vector2(MARGIN, MARGIN * 0.5 + name_label.size.y + 8.0)

	# Indicators at the bottom right of the bar.
	var ci := _tex_size(continue_icon, continue_icon.custom_minimum_size)
	continue_icon.size = ci
	_continue_home = Vector2(s.x - ci.x - MARGIN, bar_h - ci.y - MARGIN * 0.5)
	continue_icon.position = _continue_home
	var si := _tex_size(start_icon, start_icon.custom_minimum_size)
	start_icon.size = si
	_start_home = Vector2(s.x - si.x - MARGIN, bar_h - si.y - MARGIN * 0.5)
	start_icon.position = _start_home

func _tex_size(tex_rect: TextureRect, fallback: Vector2) -> Vector2:
	if tex_rect.texture != null:
		return tex_rect.texture.get_size()
	return fallback
