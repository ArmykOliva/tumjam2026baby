class_name OptionsMenu
extends Control

## Options panel shown when "Options" is clicked in the main menu.
## Stacked rows: BGM slider, SFX slider, Screen shake toggle, Less Brutal toggle,
## Credits label, then the names from res://ui/Credits.txt.

const CREDITS_FILE := "res://ui/Credits.txt"
const HEX_PATH := "res://ui/option_hex.png"
const CHECKED_PATH := "res://ui/option_checked.png"
const TOGGLE_SOUND := "res://menu_sound/btn_start.wav"
const ROW_HEIGHT := 48.0
const LABEL_WIDTH := 60.0
const LABEL_GAP := 2.0  # tiny space between a label and its control
const PANEL_WIDTH := 360.0

signal back_requested

var shake_enabled := true:
	set(v):
		shake_enabled = v
		GameManager.screen_shake = v  # the game's camera shake (BloodSystem.shake)
		if _checked:
			_checked.visible = v

## "Less Brutal" toggle: blood is magenta (#ff00e6) instead of red.
var less_brutal := false:
	set(v):
		less_brutal = v
		GameManager.less_brutal = v
		if _brutal_checked:
			_brutal_checked.visible = v

var bgm_slider: VolSlider
var sfx_slider: VolSlider
var _checked: TextureRect
var _toggle: Control
var _brutal_checked: TextureRect

func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_rows()

func _build_rows() -> void:
	var rows := ["BGM", "SFX", "SCREEN SHAKE", "LESS BRUTAL", "CREDITS"]
	var credits := _read_credits()
	var credit_lines := credits.split("\n")
	var total_h := rows.size() * ROW_HEIGHT + credit_lines.size() * 18.0 + 16.0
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
				bgm_slider = _make_slider("BGM")
				control = bgm_slider
			"SFX":
				sfx_slider = _make_slider("SFX")
				control = sfx_slider
			"SCREEN SHAKE":
				_toggle = _make_toggle(GameManager.screen_shake,
					func(v: bool) -> void: shake_enabled = v,
					func(c: TextureRect) -> void: _checked = c)
				control = _toggle
			"LESS BRUTAL":
				control = _make_toggle(GameManager.less_brutal,
					func(v: bool) -> void: less_brutal = v,
					func(c: TextureRect) -> void: _brutal_checked = c)
		if control != null:
			add_child(control)

		# Center the row (label + gap + control) horizontally in the panel.
		# The long labels get a wider label column so the text doesn't overlap.
		var label_w := 200.0 if row_name in ["SCREEN SHAKE", "LESS BRUTAL"] else LABEL_WIDTH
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

	# Credits names underneath the Credits label.
	var credits_label := PixelLabel.new()
	credits_label.text = credits
	credits_label.pixel_scale = 2
	add_child(credits_label)  # add first so its size is computed
	credits_label.position = Vector2((PANEL_WIDTH - credits_label.size.x) / 2.0, y + 8.0)

func _make_slider(bus_name: String) -> VolSlider:
	var slider := VolSlider.new()
	slider.value_changed.connect(func(v: float) -> void: _apply_volume(bus_name, v))
	_apply_volume(bus_name, slider.value)
	return slider

func _apply_volume(bus_name: String, v: float) -> void:
	var bus := AudioServer.get_bus_index(bus_name)
	if bus == -1:
		bus = AudioServer.get_bus_index("Master")
	if bus == -1:
		return
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(v, 0.001)))

func _make_toggle(initial: bool, on_toggle: Callable, register_checked: Callable) -> Control:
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
	var checked := TextureRect.new()
	checked.texture = _load_tex(CHECKED_PATH)
	checked.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	checked.mouse_filter = Control.MOUSE_FILTER_IGNORE
	checked.size = Vector2(32, 32)
	checked.visible = initial
	register_checked.call(checked)
	toggle.add_child(checked)
	var sound := AudioStreamPlayer.new()
	sound.bus = "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master"
	toggle.add_child(sound)
	toggle.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			checked.visible = not checked.visible  # the checkmark itself is the state
			on_toggle.call(checked.visible)
			if ResourceLoader.exists(TOGGLE_SOUND):
				sound.stream = load(TOGGLE_SOUND)
				sound.play()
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
