class_name Settings
extends RefCounted
## The options (main menu and pause menu): music volume, sound volume, screen shake. They are kept
## in user://settings.cfg, so they stay from one game to the next; GameManager loads them at start.
##
## The sliders go 0..1 and the loudness follows the square of that (half way is a quarter, -12 dB),
## which is how it sounds to the ear: a plain line barely changes until the very end. 0 mutes.

const FILE := "user://settings.cfg"
## Slider -> audio bus. BGM: the music (Music -> BGM -> Master, Scripts/Music.gd). SFX: every other
## sound (Scripts/Sfx.gd and the players that set bus = "SFX").
const BUSES := {"bgm": "BGM", "sfx": "SFX"}
## Played when the SFX slider is let go, to hear how loud the sounds are now.
const SFX_SAMPLE := "pistol_shot"

static var _volume := {"bgm": 1.0, "sfx": 1.0}


static func load_all() -> void:
	var cfg := ConfigFile.new()
	cfg.load(FILE)  # nothing saved yet: the defaults
	for key: String in BUSES:
		set_volume(key, float(cfg.get_value("audio", key, 1.0)))
	GameManager.screen_shake = bool(cfg.get_value("game", "screen_shake", true))


static func save() -> void:
	var cfg := ConfigFile.new()
	for key: String in BUSES:
		cfg.set_value("audio", key, _volume[key])
	cfg.set_value("game", "screen_shake", GameManager.screen_shake)
	cfg.save(FILE)


static func volume(key: String) -> float:
	return float(_volume.get(key, 1.0))


static func set_volume(key: String, value: float) -> void:
	value = clampf(value, 0.0, 1.0)
	_volume[key] = value
	var bus := _bus(BUSES[key])
	AudioServer.set_bus_mute(bus, value <= 0.0)
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(value * value, 0.0001)))


static func set_screen_shake(on: bool) -> void:
	GameManager.screen_shake = on
	save()


## The bus by name, made (sending to Master) if it isn't there yet: the settings load before
## Music and Sfx make theirs.
static func _bus(bus_name: String) -> int:
	var i := AudioServer.get_bus_index(bus_name)
	if i == -1:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus_name)
		AudioServer.set_bus_send(i, "Master")
	return i
