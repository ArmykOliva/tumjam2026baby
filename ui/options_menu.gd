class_name OptionsMenu
extends Control

## Options panel shown when "Options" is clicked in the main menu.
## Stacked rows: BGM slider, SFX slider, Screen shake toggle, Credits label,
## then the names from res://ui/Credits.txt.

const CREDITS_FILE := "res://ui/Credits.txt"
const HEX_PATH := "res://ui/option_hex.png"
const CHECKED_PATH := "res://ui/option_checked.png"
const ROW_HEIGHT := 48.0
const LABEL_WIDTH := 60.0
const LABEL_GAP := 2.0  # tiny space between a label and its control
const PANEL_WIDTH := 360.0

signal back_requested

## The credits under the options (the main menu's); the pause menu leaves them out. Set before it
## enters the tree.
var with_credits := true

var shake_enabled := true:
	set(v):
		shake_enabled = v
		if _checked:
			_checked.visible = v

var bgm_slider: VolSlider
var sfx_slider: VolSlider
var _checked: TextureRect
var _toggle: Control

func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_rows()

func _build_rows() -> void:
	var rows := ["BGM", "SFX", "SCREEN SHAKE"]
	var credits := _read_credits() if with_credits else ""
	var total_h := rows.size() * ROW_HEIGHT
	if with_credits:
		rows.append("CREDITS")
		total_h += ROW_HEIGHT + credits.split("\n").size() * 18.0 + 16.0
	custom_minimum_size = Vector2(PANEL_WIDTH, total_h)
	size = custom_minimum_size

	var y := 0.0
	for row_name in rows:
		var label := PixelLabel.new()
		label.text = row_name
		label.pixel_scale = 2
		add_child(label)

		var control: Control = null
		match row_name:
			"BGM":
				bgm_slider = _make_slider("bgm")
				control = bgm_slider
			"SFX":
				sfx_slider = _make_slider("sfx")
				control = sfx_slider
			"SCREEN SHAKE":
				_toggle = _make_toggle()
				control = _toggle
		if control != null:
			add_child(control)

		# Center the row (label + gap + control) horizontally in the panel.
		# SCREEN SHAKE gets a wider label column so the text doesn't overlap.
		var label_w := 200.0 if row_name == "SCREEN SHAKE" else LABEL_WIDTH
		var control_w := control.size.x if control != null else 0.0
		var row_w := label_w + LABEL_GAP + control_w if control != null else label.size.x
		var x_off := (PANEL_WIDTH - row_w) / 2.0
		label.position = Vector2(x_off, y + (ROW_HEIGHT - label.size.y) / 2.0)
		if control != null:
			control.position = Vector2(
				x_off + label_w + LABEL_GAP,
				y + (ROW_HEIGHT - control.size.y) / 2.0
			)
		y += ROW_HEIGHT

	if not with_credits:
		return
	# Credits names underneath the Credits label.
	var credits_label := PixelLabel.new()
	credits_label.text = credits
	credits_label.pixel_scale = 2
	add_child(credits_label)  # add first so its size is computed
	credits_label.position = Vector2((PANEL_WIDTH - credits_label.size.x) / 2.0, y + 8.0)

## A volume slider for "bgm" or "sfx" (Scripts/Settings.gd): it starts where it was saved, changes
## the sound as it moves and saves when let go (the SFX one plays a shot then, to hear it).
func _make_slider(key: String) -> VolSlider:
	var slider := VolSlider.new()
	slider.value = Settings.volume(key)
	slider.value_changed.connect(func(v: float) -> void: Settings.set_volume(key, v))
	slider.released.connect(func() -> void:
		Settings.save()
		if key == "sfx":
			Sfx.play(Settings.SFX_SAMPLE))
	return slider

func _make_toggle() -> Control:
	var toggle := Control.new()
	toggle.custom_minimum_size = Vector2(32, 32)
	toggle.size = Vector2(32, 32)
	toggle.mouse_filter = Control.MOUSE_FILTER_STOP
	var hex := TextureRect.new()
	hex.texture = _load_tex(HEX_PATH)
	hex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hex.size = Vector2(32, 32)
	toggle.add_child(hex)
	_checked = TextureRect.new()
	_checked.texture = _load_tex(CHECKED_PATH)
	_checked.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_checked.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_checked.size = Vector2(32, 32)
	shake_enabled = GameManager.screen_shake  # shows the game's setting (and sets _checked)
	toggle.add_child(_checked)
	toggle.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			shake_enabled = not shake_enabled
			Settings.set_screen_shake(shake_enabled)  # the camera shake (BloodSystem.shake), saved
	)
	return toggle

func _read_credits() -> String:
	if not FileAccess.file_exists(CREDITS_FILE):
		return ""
	return FileAccess.open(CREDITS_FILE, FileAccess.READ).get_as_text().replace("\r\n", "\n").strip_edges()

func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path)
	return null
