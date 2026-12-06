class_name DeathScreen
extends Control
## What shows when he dies (the HUD plays it): the world sinks into a dark red with a vignette, a
## black band slides in under him, the big word slams down letter by letter (YOU DIED, or
## CAPTURED when they caught him holding the pot up) and keeps bobbing, and under it the voice's
## "AGAIN." with a blinking ENTER key. All in the built-in pixel font (PixelLabel).

const HONEY := Color(1.0, 0.72, 0.2)
const CREAM := Color(1.0, 0.94, 0.82)
const BLOOD := Color(0.86, 0.08, 0.16)
const BAND := Color(0.03, 0.01, 0.02, 0.9)
const TITLE_SCALE := 6
## The band's middle, as a share of the screen height: below him, so his body stays in view.
const BAND_AT := 0.73
const BAND_HEIGHT := 96.0
const LETTER_GAP := 0.055

var _letters: Array[Control] = []
var _letter_xs: Array[float] = []
var _shadows: Array[PixelLabel] = []
var _title: Control
var _key: Control
var _again: Control
var _time: float = 0.0
var _landed: bool = false
var _shake: float = 0.0
var _played: bool = false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## Shows it. `reason`: "shot" or "captured" (GameManager.game_over_reason).
func play(reason: String) -> void:
	if _played:
		return
	_played = true
	visible = true
	var view := get_viewport().get_visible_rect().size
	size = view

	# the world sinks: a dark red over everything and the corners going black
	var tint := ColorRect.new()
	tint.color = Color(0.1, 0.0, 0.02, 0.0)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tint.size = view
	add_child(tint)
	create_tween().tween_property(tint, "color:a", 0.42, 0.6).set_trans(Tween.TRANS_SINE)
	var vignette := ColorRect.new()
	vignette.material = _vignette_material()
	vignette.size = view
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.modulate.a = 0.0
	add_child(vignette)
	create_tween().tween_property(vignette, "modulate:a", 1.0, 0.8)

	# the band, and its honey edges sliding in from either side
	var mid := roundf(view.y * BAND_AT)
	var top := mid - BAND_HEIGHT / 2.0
	var band := _rect(BAND, Rect2(0, top, view.x, BAND_HEIGHT))
	band.pivot_offset = Vector2.ZERO
	band.scale.x = 0.0
	var line_top := _rect(HONEY, Rect2(0, top - 2.0, view.x, 2.0))
	var line_bottom := _rect(HONEY, Rect2(0, top + BAND_HEIGHT, view.x, 2.0))
	line_top.scale.x = 0.0
	line_bottom.pivot_offset = Vector2(view.x, 0.0)
	line_bottom.scale.x = 0.0
	var slide := create_tween().set_parallel(true)
	slide.tween_property(band, "scale:x", 1.0, 0.22).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	slide.tween_property(line_top, "scale:x", 1.0, 0.28).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT).set_delay(0.05)
	slide.tween_property(line_bottom, "scale:x", 1.0, 0.28).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT).set_delay(0.08)

	# the word, a letter at a time
	var word := "CAPTURED" if reason == "captured" else "YOU DIED"
	_title = Control.new()
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_title)
	var advance := PixelLabel.GLYPH_ADVANCE * TITLE_SCALE
	var width := word.length() * advance - TITLE_SCALE
	var height := PixelLabel.GLYPH_H * TITLE_SCALE
	_title.position = Vector2(roundf((view.x - width) / 2.0), roundf(top + 13.0))
	for i in word.length():
		var ch := word.substr(i, 1)
		if ch == " ":
			continue
		var letter := Control.new()
		letter.mouse_filter = Control.MOUSE_FILTER_IGNORE
		letter.position = Vector2(i * advance, 0)
		letter.size = Vector2(advance, height)
		letter.pivot_offset = Vector2(advance / 2.0, height / 2.0)
		_title.add_child(letter)
		var shadow := _label(ch, TITLE_SCALE, BLOOD)
		shadow.position = Vector2(3, 3)
		letter.add_child(shadow)
		letter.add_child(_label(ch, TITLE_SCALE, CREAM))
		_letters.append(letter)
		_letter_xs.append(letter.position.x)
		_shadows.append(shadow)
		letter.modulate.a = 0.0
		letter.scale = Vector2(2.4, 2.4)
		var drop := letter.create_tween()
		drop.tween_interval(0.18 + _letters.size() * LETTER_GAP)
		drop.tween_property(letter, "modulate:a", 1.0, 0.06)
		drop.parallel().tween_property(letter, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		drop.tween_callback(_on_letter_landed)
	var all_landed := 0.18 + (_letters.size() + 1) * LETTER_GAP + 0.16
	get_tree().create_timer(all_landed, true, false, true).timeout.connect(func() -> void: _landed = true)

	# under it: the voice's word, and the key that does it
	_again = Control.new()
	_again.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_again)
	var again := _label("AGAIN.", 2, CREAM)
	_again.add_child(again)
	_key = Control.new()
	_key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_again.add_child(_key)
	var key_text := _label("ENTER / CLICK", 2, Color(0.08, 0.03, 0.03))
	var pad := Vector2(5, 4)
	var cap := _rect(HONEY, Rect2(Vector2.ZERO, key_text.size + pad * 2.0), _key)
	_rect(Color(0.55, 0.34, 0.05), Rect2(Vector2(0, cap.size.y), Vector2(cap.size.x, 2)), _key)  # the key's side
	key_text.position = pad
	_key.add_child(key_text)
	var gap := 12.0
	var row_w := again.size.x + gap + cap.size.x
	again.position = Vector2(0, roundf((cap.size.y - again.size.y) / 2.0))
	_key.position = Vector2(again.size.x + gap, 0)
	_again.position = Vector2(roundf((view.x - row_w) / 2.0), roundf(top + BAND_HEIGHT - cap.size.y - 11.0))
	_again.modulate.a = 0.0
	var show_again := _again.create_tween()
	show_again.tween_interval(all_landed + 0.25)
	show_again.tween_property(_again, "modulate:a", 1.0, 0.3)


func _process(delta: float) -> void:
	if not _played:
		return
	_time += delta
	# a jolt as each letter lands, dying away fast
	if _title:
		_shake = maxf(0.0, _shake - delta * 18.0)
		var jolt := (Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake).round()
		for i in _letters.size():
			var bob := roundf(sin(_time * 3.2 + i * 0.7) * 1.5) if _landed else 0.0
			_letters[i].position = Vector2(_letter_xs[i] + jolt.x, bob + jolt.y)
		# the red under the letters breathes
		var pulse := 0.5 + 0.5 * sin(_time * 2.4)
		for s in _shadows:
			s.color = BLOOD.lerp(Color(1.0, 0.25, 0.2), pulse * 0.35)
	if _key and _again and _again.modulate.a >= 1.0:
		_key.modulate.a = 1.0 if fmod(_time, 1.0) < 0.62 else 0.35


func _on_letter_landed() -> void:
	_shake = 3.0


func _label(text: String, pixel_scale: int, color: Color) -> PixelLabel:
	var label := PixelLabel.new()
	label.pixel_scale = pixel_scale
	label.color = color
	label.text = text
	label.size = label.custom_minimum_size
	return label


func _rect(color: Color, rect: Rect2, parent: Node = self) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.position = rect.position
	r.size = rect.size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


## Clear in the middle, the edges going dark and the corners near black.
func _vignette_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """shader_type canvas_item;
void fragment() {
	vec2 d = (UV - 0.5) * vec2(1.0, 0.75);
	float v = smoothstep(0.18, 0.62, length(d));
	COLOR = vec4(0.0, 0.0, 0.0, v * 0.9);
}"""
	var material := ShaderMaterial.new()
	material.shader = shader
	return material
