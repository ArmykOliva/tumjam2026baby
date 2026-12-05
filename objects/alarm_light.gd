@tool
class_name AlarmLight
extends Sprite2D
## Blinks while the alarm is on, and a red beacon turns over it: two beams sweeping the room
## (a rotating light with shadows). Turn every alarm on at once with:
##     get_tree().call_group("alarm", "set_on", true)

const T := 16
const COL_OFF := 5  # columns in objects.png, row 0
const COL_ON := 6
## Half the width of each beam (radians).
const BEAM_HALF := 0.38
## The alarm hangs on a wall: the beacon sits this far out from it, on the room's side.
const OFF_WALL := 7.0

@export var on := false:
	set(value):
		on = value
		_lit = value
		_update()
@export var blink_time := 0.25

@export_group("Beacon")
@export var beacon_color := Color(1.0, 0.12, 0.08)
@export var beacon_energy := 1.25
## How far the beams reach (px).
@export var beacon_reach := 120.0
## Turning speed (radians per second).
@export var beacon_turn := 3.4

static var _beam_texture: ImageTexture

var _lit := false
var _t := 0.0
var _beacon: PointLight2D
var _beacon_placed := false


func _ready() -> void:
	_update()
	if Engine.is_editor_hint():
		return
	# Keeps turning while the game is paused (dialogue, the replay).
	process_mode = Node.PROCESS_MODE_ALWAYS
	_beacon = PointLight2D.new()
	_beacon.name = "Beacon"
	_beacon.texture = _beam()
	_beacon.texture_scale = beacon_reach * 2.0 / _beam().get_width()
	_beacon.color = beacon_color
	_beacon.energy = beacon_energy
	_beacon.shadow_enabled = true
	_beacon.shadow_filter = Light2D.SHADOW_FILTER_PCF5
	_beacon.height = 30.0
	_beacon.rotation = randf() * TAU
	_beacon.enabled = false
	add_child(_beacon)


func set_on(value: bool) -> void:
	on = value


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if _beacon:
		if on and not _beacon_placed:
			_place_beacon()
		_beacon.enabled = on
		if on:
			_beacon.rotation = wrapf(_beacon.rotation + beacon_turn * delta, -PI, PI)
	if not on:
		return
	_t += delta
	if _t >= blink_time:
		_t = 0.0
		_lit = not _lit
		_update()


func _update() -> void:
	region_rect = Rect2((COL_ON if _lit else COL_OFF) * T, 0, T, T)


## Moves the beacon off the wall into the room (toward the nearest walkable floor), so the wall
## doesn't shadow the whole light.
func _place_beacon() -> void:
	_beacon_placed = true
	var map := get_world_2d().navigation_map
	if NavigationServer2D.map_get_iteration_id(map) == 0:
		_beacon_placed = false  # try again next frame
		return
	var floor_point := NavigationServer2D.map_get_closest_point(map, global_position)
	var out := floor_point - global_position
	if out.length() > 0.5:
		_beacon.global_position = global_position + out.normalized() * minf(OFF_WALL, out.length())


## Two opposite beams and a small round glow in the middle, white (the light colours it).
static func _beam() -> ImageTexture:
	if _beam_texture:
		return _beam_texture
	var size := 128
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := (size - 1) / 2.0
	for y in size:
		for x in size:
			var d := Vector2(x - c, y - c)
			var r := d.length() / c
			if r >= 1.0:
				image.set_pixel(x, y, Color(1, 1, 1, 0))
				continue
			var off_axis := absf(angle_difference(d.angle(), 0.0))
			off_axis = minf(off_axis, PI - off_axis)  # both beams
			var beam := clampf(1.0 - off_axis / BEAM_HALF, 0.0, 1.0)
			beam = beam * beam * (3.0 - 2.0 * beam)
			var fade := pow(1.0 - r, 0.9)
			var core := clampf(1.0 - r * 6.0, 0.0, 1.0) * 0.7
			image.set_pixel(x, y, Color(1, 1, 1, maxf(beam * fade, core)))
	_beam_texture = ImageTexture.create_from_image(image)
	return _beam_texture
