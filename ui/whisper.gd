class_name Whisper
extends Control
## One line from the voices in his head (ui/voices.gd puts them on screen).
## It types itself out letter by letter, every letter wobbling on its own, with a faint honey
## coloured echo trailing it; it hangs there for a moment, then fades out while it drifts.
## Drawn with PixelLabel's 5x7 font, whole pixels only.

signal finished

const ECHO_COLOR := Color(1.0, 0.72, 0.2)
const SHADOW_COLOR := Color(0.03, 0.02, 0.04)

var text: String = ""
var pixel_scale: int = 1
var color: Color = Color(0.95, 0.92, 0.86)
## Alpha it reaches once typed (they stay see-through).
var max_alpha: float = 0.7
## Seconds per letter.
var char_time: float = 0.065
## Seconds it stays after the last letter, then the fade.
var hold_time: float = 1.8
var fade_time: float = 1.3
## px/s, it slides slowly while it is on screen.
var drift: Vector2 = Vector2.ZERO
## How far the letters wobble, in font pixels.
var wobble: float = 1.0

var _t: float = 0.0
var _typed: float = 0.0
var _alpha: float = 0.0
var _seed: float = 0.0
var _anchor: Vector2
var _twitch_index: int = -1
var _twitch_left: float = 0.0
var _twitch: Vector2i = Vector2i.ZERO
var _fading: bool = false
var _fade_left: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	text = text.to_upper()
	_seed = randf() * TAU
	_anchor = position
	size = text_size()


## The size of the whole line on screen.
func text_size() -> Vector2:
	var s := pixel_scale
	return Vector2(maxi(0, text.length() * PixelLabel.GLYPH_ADVANCE - 1) * s,
		(PixelLabel.GLYPH_H + 2) * s)


## Puts it here (screen px), for a whisper that stays on something that moves (the replay's tags).
func place(at: Vector2) -> void:
	_anchor = at
	position = _anchor.round()


## Starts the fade now (the voices go quiet).
func fade_out(time: float = 0.5) -> void:
	if _fading:
		return
	_fading = true
	_fade_left = time
	fade_time = time


func is_typing() -> bool:
	return _typed < text.length()


func _process(delta: float) -> void:
	_t += delta
	# Typed unevenly: some letters come quicker than others, like breath.
	if _typed < text.length():
		var ch := text.substr(int(_typed), 1)
		var slow := 2.6 if ch in [".", ","] else 1.0
		_typed = minf(text.length(), _typed + delta / (char_time * slow * randf_range(0.6, 1.5)))
		_alpha = minf(max_alpha, _alpha + delta * max_alpha * 3.0)
	elif not _fading:
		hold_time -= delta
		_alpha = minf(max_alpha, _alpha + delta * max_alpha * 3.0)
		if hold_time <= 0.0:
			_fading = true
			_fade_left = fade_time
	if _fading:
		_fade_left -= delta
		_alpha = max_alpha * clampf(_fade_left / maxf(fade_time, 0.01), 0.0, 1.0)
		if _fade_left <= 0.0:
			finished.emit()
			queue_free()
			return

	# Now and then one letter twitches out of place for a moment.
	_twitch_left -= delta
	if _twitch_left <= 0.0:
		_twitch_index = -1
		if randf() < delta * 2.5 and text.length() > 0:
			_twitch_index = randi() % text.length()
			_twitch = Vector2i(randi_range(-1, 1), randi_range(-1, 1))
			_twitch_left = 0.08

	_anchor += drift * delta
	position = _anchor.round()
	queue_redraw()


func _draw() -> void:
	var shown := int(_typed)
	var s := pixel_scale
	# The newest letter comes in fainter.
	var fresh := _typed - shown
	for pass_i in 3:
		for i in mini(shown + 1, text.length()):
			var a := _alpha
			if i == shown:
				a *= fresh * 0.6
			if a <= 0.01:
				continue
			var offset := _letter_offset(i)
			var col: Color
			var shift := Vector2i.ZERO
			match pass_i:
				0:  # a dark shadow under it, so it reads on the light floors
					col = Color(SHADOW_COLOR, a * 0.55)
					shift = Vector2i(1, 1) * s
				1:  # the echo: a second voice a little behind, honey coloured
					col = Color(ECHO_COLOR, a * 0.32)
					shift = Vector2i(roundi(sin(_t * 1.7 + _seed) * 1.5) * s, -s)
				_:
					col = Color(color, a)
			_draw_glyph(text.substr(i, 1), Vector2i(i * PixelLabel.GLYPH_ADVANCE * s, s) + offset + shift, s, col)


func _letter_offset(i: int) -> Vector2i:
	var y := roundi(sin(_t * 3.1 + i * 0.55 + _seed) * wobble) * pixel_scale
	var x := roundi(sin(_t * 1.3 + i * 1.9 + _seed) * wobble * 0.4) * pixel_scale
	var o := Vector2i(x, y)
	if i == _twitch_index:
		o += _twitch * pixel_scale
	return o


func _draw_glyph(ch: String, at: Vector2i, s: int, col: Color) -> void:
	if ch == " ":
		return
	draw_texture_rect(glyph_texture(ch), Rect2(at, Vector2(PixelLabel.GLYPH_W, PixelLabel.GLYPH_H) * s), false, col)


## Each letter of PixelLabel's font as a small white texture, made once.
static var _glyphs: Dictionary = {}


static func glyph_texture(ch: String) -> Texture2D:
	if _glyphs.has(ch):
		return _glyphs[ch]
	var glyph: Array = PixelLabel.GLYPHS.get(ch, PixelLabel.GLYPHS[" "])
	var img := Image.create(PixelLabel.GLYPH_W, PixelLabel.GLYPH_H, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	for row in PixelLabel.GLYPH_H:
		var bits: String = glyph[row]
		for c in PixelLabel.GLYPH_W:
			if bits.unicode_at(c) == 49:  # "1"
				img.set_pixel(c, row, Color.WHITE)
	var tex := ImageTexture.create_from_image(img)
	_glyphs[ch] = tex
	return tex
