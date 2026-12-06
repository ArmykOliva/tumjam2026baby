class_name LightDirector
extends Node2D
## The level's lighting as part of the story. Put one in a level (the hospital has one); it drives
## the level's ceiling lights (lights_path) and its CanvasModulate (ambient_path).
##   - Dark start: until the player first picks up the honeypot, the level is near black. Only the
##     ceiling lights along the way from the player's start to the pot are on (the trail; they
##     click on one after another as the level starts), and a warm spotlight shines on the pot.
##   - The pickup: the ceiling lights clack on in a wave out from the pot, the nearest first (each
##     blinks a few times, like a fluorescent tube), while the ambient light rises back to normal.
##     Once per run; a restart (scene reload) starts dark again. If the shooting starts before the
##     pickup, the wave goes off then, from the player.
##   - The music: once the theme plays, the ceiling lights throb faintly on its strong hits, more
##     at the higher layers (Music.pulse, Music.intensity()).
##   - The alarm (GameManager.start_combat turns on the "alarm" group): the ambient tints toward
##     red in slow pulses and the ceiling lights take a slight red tint on each pulse.
##   - The real world (the replay, TwoWorlds): every light simply on, no darkness, no tints.
## Light is mood only: the enemies see the same in the dark.

@export var dark_start := true
@export var lights_path := NodePath("../Lights")
@export var ambient_path := NodePath("../Ambient")
@export var pot_path := NodePath("../Honeypot")
## Ceiling lights that are on in the dark start. Empty: the lights near the walkable way from
## the player's start to the pot (within trail_reach, not behind a wall).
@export var trail_lights: Array[NodePath] = []
@export var trail_reach := 120.0
## Lights this close to the pot stay off in the dark: the crib spotlight is the end of the trail.
@export var spot_clear := 64.0
## The ambient colour (CanvasModulate) in the dark.
@export var dark_ambient := Color(0.1, 0.1, 0.14)
## The trail lights are this much brighter while the rest is dark.
@export var trail_boost := 1.6
## The trail clicks on light by light as the level starts.
@export var trail_intro := true

@export_group("Crib spot")
@export var spot_color := Color(1.0, 0.74, 0.4)
@export var spot_energy := 0.95
@export var spot_radius := 44.0

@export_group("Wave")
## The furthest light comes on this long after the pickup (s), plus its own few blinks.
@export var wave_time := 1.9
## How long the ambient takes to rise from dark to normal (s).
@export var ambient_time := 2.2

@export_group("Music")
## How much the ceiling lights throb on a strong hit at the top layer (0.25 = 25% brighter).
@export var beat_throb := 0.25

@export_group("Alarm")
## One slow red pulse every this many seconds while the alarm is on.
@export var alarm_period := 1.7
## The ambient is multiplied by this at the peak of a pulse.
@export var alarm_ambient := Color(1.0, 0.6, 0.57)
@export var alarm_light_color := Color(1.0, 0.3, 0.25)
## How far the ceiling lights turn toward alarm_light_color at the peak of a pulse.
@export var alarm_light_tint := 0.3

enum Phase { DARK, WAVE, LIT }

const TRAIL_INTRO_START := 0.35
const TRAIL_INTRO_STEP := 0.16

var phase: Phase = Phase.LIT
## Seconds since the wave started.
var wave_clock := 0.0
## The point the wave spreads out from.
var wave_origin := Vector2.ZERO

var _lights: Array[PointLight2D] = []
var _base_energy: PackedFloat32Array = []
var _base_color: Array[Color] = []
## Per light: when it starts coming on (on the wave clock, or the level clock for the trail
## intro); INF = stays off for now.
var _on_at: PackedFloat32Array = []
## Per light: its blinks before it stays on: Vector2(until, level), relative to _on_at.
var _blinks: Array[PackedVector2Array] = []
var _is_trail: Array[bool] = []
var _ambient: CanvasModulate
var _base_ambient := Color.WHITE
var _pot: Node2D
var _spot: PointLight2D
var _spot_on_at := INF
var _trail_ready := false
var _clock := 0.0
var _alarm_clock := 0.0
var _alarms: Array[Node] = []
## Sounds: each tube clacks once as it comes on (only those near the player, quietly), and the lit
## rooms hum faintly.
const CLACK_REACH := 320.0
const HUM_DB := -4.0
var _clacked: Array[bool] = []
var _hum: AudioStreamPlayer
# Untyped: read dynamically, so the level works without these.
var _two_worlds = null
var _music = null
var _game = null


func _ready() -> void:
	# The replay pauses the game; the lights still switch to the real world then.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music = get_node_or_null("/root/Music")
	_game = get_node_or_null("/root/GameManager")
	_ambient = get_node_or_null(ambient_path) as CanvasModulate
	if _ambient:
		_base_ambient = _ambient.color
	var group := get_node_or_null(lights_path)
	if group:
		for child in group.get_children():
			if child is PointLight2D:
				var light := child as PointLight2D
				_lights.append(light)
				_base_energy.append(light.energy)
				_base_color.append(light.color)
				_on_at.append(INF)
				_clacked.append(false)
				_blinks.append(PackedVector2Array())
				_is_trail.append(false)
	_pot = get_node_or_null(pot_path) as Node2D
	var level := get_parent()
	for node in get_tree().get_nodes_in_group("alarm"):
		if level == null or level.is_ancestor_of(node):
			_alarms.append(node)
	if level:
		for node in level.find_children("*", "TwoWorlds", true, false):
			_two_worlds = node
			break

	if ResourceLoader.exists("res://audio/sfx/light_hum_loop.ogg"):
		var hum := load("res://audio/sfx/light_hum_loop.ogg") as AudioStreamOggVorbis
		hum.loop = true
		_hum = AudioStreamPlayer.new()
		_hum.name = "Hum"
		_hum.stream = hum
		_hum.bus = "SFX"
		_hum.volume_db = -80.0
		add_child(_hum)
		_hum.play()

	if dark_start and _pot != null and not _pot_taken():
		phase = Phase.DARK
		_spot = _make_spot(_pot.global_position)
		_apply()
	else:
		phase = Phase.LIT
		_trail_ready = true


func _process(delta: float) -> void:
	_clock += delta
	if phase == Phase.DARK:
		if not _trail_ready:
			_find_trail()
		if _pot_taken():
			start_wave(_pot.global_position)
		elif _game and _game.is_combat_active:
			var player := get_tree().get_first_node_in_group("player") as Node2D
			start_wave(player.global_position if player else _pot.global_position)
	elif phase == Phase.WAVE:
		wave_clock += delta
		if wave_clock > wave_time + 1.0 and wave_clock > ambient_time:
			phase = Phase.LIT
	if _alarm_on():
		_alarm_clock += delta
	else:
		_alarm_clock = 0.0
	_apply()


## Turns every light on in a wave out from the point (what the first pickup does).
func start_wave(origin: Vector2) -> void:
	if phase != Phase.DARK:
		return
	phase = Phase.WAVE
	wave_clock = 0.0
	wave_origin = origin
	var furthest := 1.0
	for light in _lights:
		furthest = maxf(furthest, light.global_position.distance_to(origin))
	for i in _lights.size():
		if _is_trail[i] and _on_at[i] <= _clock:
			_on_at[i] = -INF  # already on: stays on
			continue
		_on_at[i] = wave_time * _lights[i].global_position.distance_to(origin) / furthest \
				+ randf_range(0.0, 0.08)
		_blinks[i] = _tube_blinks()


## How far the level's lights are on (lit_amount), for things that glow on their own (medkits,
## guns on the floor): 1 in a level without a director.
static func shine(tree: SceneTree) -> float:
	var scene := tree.current_scene if tree else null
	if scene == null:
		return 1.0
	if not scene.has_meta("_light_director"):
		var found := scene.find_children("*", "LightDirector", true, false)
		scene.set_meta("_light_director", found[0] if not found.is_empty() else null)
	var director = scene.get_meta("_light_director")
	if director == null or not is_instance_valid(director):
		return 1.0
	return (director as LightDirector).lit_amount()


## 0..1: how far the lights are on (0 dark start, 1 all on).
func lit_amount() -> float:
	match phase:
		Phase.DARK:
			return 0.0
		Phase.WAVE:
			return clampf(wave_clock / ambient_time, 0.0, 1.0)
	return 1.0


# --- Dark start --------------------------------------------------------------------------------

func _pot_taken() -> bool:
	if _pot == null or not is_instance_valid(_pot):
		return false
	return _pot.get("carrier") != null or _pot.get("pot_state") != 0  # 0 = Honeypot.PotState.GROUND


## Picks the trail lights once the navigation map is ready (a frame or two after the start).
func _find_trail() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var picked: Array[int] = []
	if not trail_lights.is_empty():
		for path in trail_lights:
			var index := _lights.find(get_node_or_null(path) as PointLight2D)
			if index >= 0:
				picked.append(index)
	else:
		var map := get_world_2d().navigation_map
		if NavigationServer2D.map_get_iteration_id(map) == 0:
			return  # not synced yet
		var from := player.global_position if player else _pot.global_position
		var way := NavigationServer2D.map_get_path(map, from, _pot.global_position, true)
		if way.size() < 2:
			way = PackedVector2Array([from, _pot.global_position])
		var space := get_world_2d().direct_space_state
		for i in _lights.size():
			var at := _lights[i].global_position
			if at.distance_to(_pot.global_position) < spot_clear:
				continue
			var near := _closest_on_path(way, at)
			if near.distance_to(at) > trail_reach:
				continue
			var ray := PhysicsRayQueryParameters2D.create(at, near, 1)
			if not space.intersect_ray(ray).is_empty():
				continue  # behind a wall
			picked.append(i)
		# The room he starts in is lit too: the nearest light to the start he can see.
		var nearest := -1
		for i in _lights.size():
			var at := _lights[i].global_position
			var seen := space.intersect_ray(PhysicsRayQueryParameters2D.create(at, from, 1)).is_empty()
			if seen and (nearest < 0 or at.distance_to(from) < _lights[nearest].global_position.distance_to(from)):
				nearest = i
		if nearest >= 0 and not picked.has(nearest):
			picked.append(nearest)
		# In order along the way, for the intro.
		var along := func(i: int) -> float: return _distance_along(way, _lights[i].global_position)
		picked.sort_custom(func(a: int, b: int) -> bool: return along.call(a) < along.call(b))
	_trail_ready = true
	var step := 0
	for i in picked:
		_is_trail[i] = true
		if trail_intro:
			_on_at[i] = TRAIL_INTRO_START + TRAIL_INTRO_STEP * step
			_blinks[i] = _tube_blinks(2)
		else:
			_on_at[i] = -INF
		step += 1
	_spot_on_at = TRAIL_INTRO_START + TRAIL_INTRO_STEP * step + 0.1 if trail_intro else 0.0


static func _closest_on_path(way: PackedVector2Array, point: Vector2) -> Vector2:
	var best := way[0]
	for i in way.size() - 1:
		var p := Geometry2D.get_closest_point_to_segment(point, way[i], way[i + 1])
		if p.distance_squared_to(point) < best.distance_squared_to(point):
			best = p
	return best


static func _distance_along(way: PackedVector2Array, point: Vector2) -> float:
	var best := INF
	var best_along := 0.0
	var walked := 0.0
	for i in way.size() - 1:
		var p := Geometry2D.get_closest_point_to_segment(point, way[i], way[i + 1])
		var d := p.distance_to(point)
		if d < best:
			best = d
			best_along = walked + way[i].distance_to(p)
		walked += way[i].distance_to(way[i + 1])
	return best_along


func _make_spot(at: Vector2) -> PointLight2D:
	var spot := PointLight2D.new()
	spot.name = "CribSpot"
	spot.texture = _round_texture(64, 0.72)
	spot.texture_scale = spot_radius * 2.0 / 64.0
	spot.color = spot_color
	spot.energy = 0.0
	spot.enabled = false
	spot.shadow_enabled = true
	spot.shadow_filter = Light2D.SHADOW_FILTER_PCF5
	spot.height = 40.0
	add_child(spot)
	spot.global_position = at
	return spot


## A round pool of light: nearly full up to `core` of its radius, then fading out.
static func _round_texture(size: int, core: float) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, core, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = size
	texture.height = size
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture


## A fluorescent tube starting: 2-3 quick blinks, then on.
static func _tube_blinks(count := -1) -> PackedVector2Array:
	if count < 0:
		count = randi_range(2, 3)
	var out := PackedVector2Array()
	var t := 0.0
	for i in count:
		t += randf_range(0.03, 0.06)
		out.append(Vector2(t, randf_range(0.45, 1.0)))  # on
		t += randf_range(0.04, 0.1)
		out.append(Vector2(t, 0.0))  # off
	return out


## 0..1: how much a light is on, `t` seconds after it started coming on.
static func _tube_level(t: float, blinks: PackedVector2Array) -> float:
	if t < 0.0:
		return 0.0
	for blink in blinks:
		if t < blink.x:
			return blink.y
	return 1.0


## A tube clacking on, if it's near enough to the player to hear.
func _clack(at: Vector2) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player and player.global_position.distance_to(at) > CLACK_REACH:
		return
	var sfx := get_node_or_null("/root/Sfx")
	if sfx:
		sfx.play("light_clack", at, randf_range(-4.0, 0.0))


# --- Every frame -------------------------------------------------------------------------------

func _alarm_on() -> bool:
	for alarm in _alarms:
		if is_instance_valid(alarm) and alarm.get("on"):
			return true
	return false


func _is_real() -> bool:
	return _two_worlds != null and _two_worlds.real_amount >= 0.5


func _apply() -> void:
	var real := _is_real()
	var lit := 1.0 if real else lit_amount()
	# The alarm: 0..1, in slow pulses.
	var alarm := 0.0
	if not real and _alarm_clock > 0.0:
		alarm = 0.5 - 0.5 * cos(TAU * _alarm_clock / alarm_period)
	var throb := 1.0
	if not real and _music:
		throb += beat_throb * float(_music.pulse) * float(_music.intensity())

	if _ambient:
		var ambient := dark_ambient.lerp(_base_ambient, lit * lit)
		_ambient.color = ambient * Color.WHITE.lerp(alarm_ambient, alarm)

	var boost := lerpf(trail_boost, 1.0, lit)
	for i in _lights.size():
		var level := 1.0
		if not real and phase != Phase.LIT:
			var clock := _clock if phase == Phase.DARK else wave_clock
			if _on_at[i] == INF:
				level = 0.0
			elif _on_at[i] == -INF:
				level = 1.0
			else:
				# The trail intro runs on the level clock, the wave on the wave clock.
				level = _tube_level(clock - _on_at[i], _blinks[i])
		var light := _lights[i]
		if level > 0.0 and not _clacked[i]:
			_clacked[i] = true
			if not real and phase != Phase.LIT:
				_clack(light.global_position)
		var energy := _base_energy[i] * level * (1.0 if real else boost * throb)
		light.enabled = energy > 0.001
		light.energy = energy
		light.color = _base_color[i] if real else _base_color[i].lerp(alarm_light_color, alarm_light_tint * alarm)

	if _hum:
		_hum.volume_db = HUM_DB + linear_to_db(maxf(0.0005, lit))

	if _spot:
		var spot := 0.0
		if not real:
			if phase == Phase.DARK:
				spot = _tube_level(_clock - _spot_on_at, PackedVector2Array()) if _trail_ready else 0.0
			else:
				spot = 1.0 - lit  # fades as the room's own lights come on
		_spot.energy = spot_energy * spot
		_spot.enabled = _spot.energy > 0.001
