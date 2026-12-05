class_name Patient
extends CharacterBody2D
## An innocent patient: a cat, dog or fox in a hospital gown (people in the real world). They never
## fight back.
##
## - Calm: they potter about near where they were placed.
## - Panic: when the shooting starts (GameManager.combat_started), or a shot flies or someone dies
##   within hearing_range, they run from the player along the navigation mesh to the nearest hide spot
##   (a Marker2D in the "hide_spot" group) that is farther from the player than they are. Panic spreads
##   to the patients around them.
## - Hiding: curled up at the spot, paws over the head, shaking. If the player comes within
##   bolt_distance (or hurts them), they bolt to another spot.
## - They bleed (BloodSystem), die in one or two hits and leave a body on the floor (CharacterLook).
##   GameManager.patients_killed counts them. They are never in the "enemies" group, so the HUD, the
##   honeypot and the endings leave them out.
##
## Unlike enemies the scene is not scaled: everything is 1:1 pixels. Put hide spots in the level as
## Marker2D nodes in the "hide_spot" group, and a NavigationRegion2D (see levels/patients_test.tscn).

enum State { CALM, PANIC, HIDING, DEAD }

const GROUP := "patients"
const HIDE_SPOT_GROUP := "hide_spot"

## The looks of each kind, in aseprite/patients/: <look>-Sheet.png (2 frames: calm, looking back in
## panic), <look>-Cower.png (2 trembling frames, paws over the head), <look>Dead.png, and the legs
## <look>-Legs.png / <look>-Legs_45.png (recoloured aseprite/legsSheet). CharacterLook finds the
## normal maps (<sheet>_n.png). The cat and dog are the artist's (cat-Sheet.ase, dog-Sheet.ase,
## catDead.ase, dogDead.ase); the other looks are recolours (the fox is the cat in fox colours).
const LOOKS := {
	"cat": ["cat", "cat_orange"],
	"dog": ["dog", "dog_spotted"],
	"fox": ["fox", "fox_silver"],
}
const ART := "res://aseprite/patients/"
const BODY_FRAMES := 2
const COWER_FRAMES := 2

@export_enum("cat", "dog", "fox") var kind: String = "cat"
## Which look of the kind (cat: tabby / orange, dog: brown / black and white, fox: red / silver).
## -1 = picked from where the patient stands, so a level always looks the same.
@export_range(-1, 1) var look_variant: int = -1
## 1 or 2: a second hit kills.
@export_range(1, 5) var max_health: int = 2

@export_group("Calm")
## How far from where it was placed it wanders, in pixels.
@export var wander_radius: float = 40.0
@export var wander_speed: float = 22.0
## Seconds it stands still between little walks (min, max).
@export var wander_pause := Vector2(1.5, 4.5)

@export_group("Panic")
@export var run_speed: float = 82.0
## Shots (bullets in flight) and deaths this close make it panic, in pixels.
@export var hearing_range: float = 250.0
## A hiding patient bolts to another spot when the player comes this close, in pixels.
@export var bolt_distance: float = 70.0
## Seconds before it reacts to the shooting (min, max), so they don't all move as one.
@export var reaction_time := Vector2(0.05, 0.45)
## Panic spreads: calm patients this close to one that starts panicking panic too, in pixels.
@export var contagion_range: float = 110.0
## Without a fight (panicked by a death before the shooting starts) it calms down after hiding this
## long, in seconds. During the fight it stays hidden.
@export var calm_down_time: float = 20.0

@onready var look: CharacterLook = $Look
@onready var agent: NavigationAgent2D = $NavigationAgent2D
@onready var alert: Sprite2D = $Alert

var state: State = State.CALM
var health: int
## Where it was placed: it wanders around here.
var home: Vector2
## The hide spot it is running to or hiding at (null: none in the level, it just runs away).
var spot: Node2D
var player: Node2D

var _body: Texture2D
var _cower: Texture2D
var _rng := RandomNumberGenerator.new()
var _facing: float = 0.0
var _speed_scale: float = 1.0
var _panic_in: float = -1.0  # countdown to panicking; negative when nothing is pending
var _moving: bool = false  # calm: walking to a wander point
var _wait: float = 0.0  # calm: standing still for this long
var _stuck_time: float = 0.0
var _last_pos := Vector2.ZERO
var _recheck: float = 0.0
var _bolt_cooldown: float = 0.0
var _hidden_for: float = 0.0
var _tremble: float = 0.0
var _alert_tween: Tween


# Before CharacterLook's _ready (children get theirs first), so it builds this look.
func _enter_tree() -> void:
	if _body != null:
		return
	var looks: Array = LOOKS.get(kind, LOOKS["cat"])
	var variant := look_variant
	if variant < 0:
		variant = absi(hash(Vector2i(global_position.round()))) % looks.size()
	var id: String = looks[clampi(variant, 0, looks.size() - 1)]
	_body = load(ART + id + "-Sheet.png")
	_cower = load(ART + id + "-Cower.png")
	var l := get_node("Look") as CharacterLook
	l.body_sheet = _body
	l.body_normal = null  # null: found next to the sheet
	l.legs_sheet = load(ART + id + "-Legs.png")
	l.legs_normal = null
	l.legs_sheet_45 = load(ART + id + "-Legs_45.png")
	l.legs_normal_45 = null
	l.dead_sheet = load(ART + id + "Dead.png")
	l.dead_normal = null


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group(BloodSystem.BLEEDS)  # bullets and punches splatter them
	add_to_group(BloodSystem.FOOTPRINTS)  # and they track the blood around when they run through it
	_rng.randomize()
	health = max_health
	home = global_position
	_last_pos = global_position
	_speed_scale = _rng.randf_range(0.88, 1.12)
	_facing = _rng.randf() * TAU
	_wait = _rng.randf_range(0.3, wander_pause.y)

	look.body_frames = 1  # CharacterLook leaves the body frame alone: _pose picks calm / panic
	_pose(0)
	look.rotation = _facing
	alert.visible = false

	player = get_tree().get_first_node_in_group("player") as Node2D
	GameManager.combat_started.connect(_on_combat_started)
	GameManager.enemy_died.connect(_on_someone_died)
	GameManager.patient_died.connect(_on_someone_died)
	if GameManager.is_combat_active:
		panic(_rng.randf_range(reaction_time.x, reaction_time.y))


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Node2D
	_bolt_cooldown = maxf(0.0, _bolt_cooldown - delta)

	if state == State.CALM:
		_listen()
		if _panic_in >= 0.0:
			_panic_in -= delta
			if _panic_in < 0.0:
				_start_panic()

	match state:
		State.CALM:
			_wander(delta)
		State.PANIC:
			_run(delta)
		State.HIDING:
			_hide(delta)

	var intended := velocity
	move_and_slide()
	_push_doors(intended, delta)
	_turn(delta)


# ------------------------------------------------------------------ public
## Panics after `delay` seconds (a calm patient only; one already panicking keeps going).
func panic(delay: float = 0.0) -> void:
	if state != State.CALM:
		return
	if _panic_in >= 0.0 and _panic_in <= delay:
		return
	_panic_in = maxf(delay, 0.0)


func is_hiding() -> bool:
	return state == State.HIDING


func take_damage(amount: int) -> void:
	if state == State.DEAD:
		return
	health -= amount
	if health <= 0:
		die()
		return
	# hurt: it runs, or bolts from where it was hiding
	if state == State.CALM:
		_start_panic()
	elif state == State.HIDING:
		_bolt()


func die() -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	velocity = Vector2.ZERO
	alert.visible = false
	var blood := BloodSystem.find(self)
	var direction := blood.last_hit_direction(self) if blood else Vector2.ZERO
	if direction == Vector2.ZERO and is_instance_valid(player):
		direction = player.global_position.direction_to(global_position)
	if direction == Vector2.ZERO:
		direction = Vector2.from_angle(_facing + PI)
	if blood:
		blood.death(global_position, direction)
		blood.body_pool(global_position)
	Sfx.play("body_fall", global_position)
	Sfx.play("blood_splat", global_position, -2.0)
	# CharacterLook leaves a body by itself only for enemies and the player: lay this one down now,
	# along the shot (its fallback when it knows no hit is "backward" from the node's rotation).
	global_rotation = (-direction).angle()
	look._leave_body()
	look.dead_sheet = null  # one body, whatever CharacterLook does when this node leaves the tree
	GameManager.patient_killed(self)
	queue_free()


# ------------------------------------------------------------------ calm
func _wander(delta: float) -> void:
	if not _nav_ready():
		velocity = Vector2.ZERO
		return
	if _moving:
		_follow(wander_speed * _speed_scale)
		if velocity == Vector2.ZERO or _stuck(delta, 1.2):
			_moving = false
			_wait = _rng.randf_range(wander_pause.x, wander_pause.y)
		return
	velocity = Vector2.ZERO
	_wait -= delta
	if _wait > 0.0:
		return
	var target := home + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(6.0, wander_radius)
	agent.target_position = NavigationServer2D.map_get_closest_point(agent.get_navigation_map(), target)
	_moving = true
	_stuck_time = 0.0


## Shots flying nearby.
func _listen() -> void:
	var r2 := hearing_range * hearing_range
	for node in get_tree().get_nodes_in_group("bullets"):
		var bullet := node as Node2D
		if bullet and bullet.global_position.distance_squared_to(global_position) <= r2:
			panic(_rng.randf_range(0.0, reaction_time.y * 0.5))
			return


func _on_combat_started() -> void:
	panic(_rng.randf_range(reaction_time.x, reaction_time.y))


func _on_someone_died(who: Node2D) -> void:
	if who == self or state != State.CALM or not is_instance_valid(who):
		return
	if who.global_position.distance_to(global_position) <= hearing_range:
		panic(_rng.randf_range(reaction_time.x, reaction_time.y))


# ------------------------------------------------------------------ panic
func _start_panic() -> void:
	_panic_in = -1.0
	_moving = false
	state = State.PANIC
	_pose(1)
	_show_alert()
	Sfx.play("patient_panic", global_position)  # a muffled yelp
	_choose_spot(null)
	# the ones around catch it
	for node in get_tree().get_nodes_in_group(GROUP):
		var other := node as Patient
		if other and other != self and other.global_position.distance_to(global_position) <= contagion_range:
			other.panic(_rng.randf_range(reaction_time.x, reaction_time.y))


func _run(delta: float) -> void:
	if not _nav_ready():
		velocity = Vector2.ZERO
		return
	_follow(run_speed * _speed_scale)
	var target := agent.target_position
	var near := global_position.distance_to(target)
	if velocity == Vector2.ZERO or near < 5.0:
		_start_hiding()
		return
	if _stuck(delta, 0.5):
		# blocked: close enough to the spot (others huddle there already)? Hide. Else go elsewhere.
		if spot == null or global_position.distance_to(spot.global_position) < 30.0:
			_start_hiding()
		else:
			_choose_spot(spot)
		return
	# the player got between it and the spot: pick another
	_recheck -= delta
	if _recheck <= 0.0 and spot and is_instance_valid(player):
		_recheck = 0.5
		var to_spot := player.global_position.distance_to(spot.global_position)
		if to_spot < near and to_spot < 90.0:
			_choose_spot(spot)


## Picks the hide spot to run to: the nearest (by the way there) of the ones farther from the player
## than this patient is, not past the player, and not crowded. Without one, the one farthest from the
## player; without any hide spots, just away from the player.
func _choose_spot(exclude: Node2D) -> void:
	var me := global_position
	var has_threat := is_instance_valid(player)
	var threat := player.global_position if has_threat else me
	var my_distance := me.distance_to(threat)
	var map := agent.get_navigation_map()
	var best: Node2D = null
	var best_score := INF
	var farthest: Node2D = null
	var farthest_distance := -1.0
	for node in get_tree().get_nodes_in_group(HIDE_SPOT_GROUP):
		var s := node as Node2D
		if s == null or s == exclude:
			continue
		var from_threat := s.global_position.distance_to(threat)
		if from_threat > farthest_distance:
			farthest = s
			farthest_distance = from_threat
		if has_threat and from_threat <= my_distance:
			continue
		var path := NavigationServer2D.map_get_path(map, me, s.global_position, true)
		var score := _path_length(path, me, s.global_position)
		if has_threat:
			var closest := _closest_approach(path, threat)
			if closest < 64.0:
				score += (64.0 - closest) * 6.0  # don't run past him
		score += 45.0 * _others_at(s)
		if score < best_score:
			best = s
			best_score = score
	if best == null:
		best = farthest  # cornered: as far from him as it gets (null without other hide spots)
	spot = best
	var target: Vector2
	if spot:
		target = spot.global_position
		var others := _others_at(spot)
		if others > 0:  # huddle next to the ones already there
			target += Vector2.from_angle(_rng.randf() * TAU) * (9.0 + 3.0 * others)
	else:
		var away := (me - threat).normalized() if has_threat and me != threat else Vector2.from_angle(_facing)
		target = me + away * 160.0
	if _nav_ready():
		target = NavigationServer2D.map_get_closest_point(map, target)
	agent.target_position = target
	_stuck_time = 0.0
	_recheck = 0.5


func _others_at(s: Node2D) -> int:
	var count := 0
	for node in get_tree().get_nodes_in_group(GROUP):
		var other := node as Patient
		if other and other != self and other.spot == s and other.state in [State.PANIC, State.HIDING]:
			count += 1
	return count


func _path_length(path: PackedVector2Array, from: Vector2, to: Vector2) -> float:
	if path.size() < 2:
		return from.distance_to(to)
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	return length


func _closest_approach(path: PackedVector2Array, point: Vector2) -> float:
	if path.size() < 2:
		return INF
	var closest := INF
	for i in range(1, path.size()):
		var p := Geometry2D.get_closest_point_to_segment(point, path[i - 1], path[i])
		closest = minf(closest, p.distance_to(point))
	return closest


# ------------------------------------------------------------------ hiding
func _start_hiding() -> void:
	state = State.HIDING
	velocity = Vector2.ZERO
	_hidden_for = 0.0
	_bolt_cooldown = 0.4
	_pose(2)


func _hide(delta: float) -> void:
	velocity = Vector2.ZERO
	_hidden_for += delta
	# shaking: the two cowering frames, and a pixel of jitter
	_tremble -= delta
	if _tremble <= 0.0:
		_tremble = _rng.randf_range(0.07, 0.2)
		look.body.frame = 1 - look.body.frame
		look.position = Vector2(_rng.randi_range(-1, 1), 0) if _rng.randf() < 0.5 else Vector2.ZERO
	if is_instance_valid(player) and _bolt_cooldown <= 0.0 \
			and player.global_position.distance_to(global_position) < bolt_distance:
		_bolt()
		return
	if not GameManager.is_combat_active and _hidden_for > calm_down_time:
		_calm_down()


## The player is too close (or it got hurt): run to another spot.
func _bolt() -> void:
	_bolt_cooldown = 0.6
	var old := spot
	_choose_spot(old)
	if spot == old and spot != null:
		return  # nowhere else to go: it stays curled up
	state = State.PANIC
	look.position = Vector2.ZERO
	_pose(1)
	_show_alert()


func _calm_down() -> void:
	state = State.CALM
	spot = null
	home = global_position
	look.position = Vector2.ZERO
	_wait = _rng.randf_range(wander_pause.x, wander_pause.y)
	_pose(0)


# ------------------------------------------------------------------ moving and looking
func _nav_ready() -> bool:
	return NavigationServer2D.map_get_iteration_id(agent.get_navigation_map()) != 0


func _follow(speed: float) -> void:
	if agent.is_navigation_finished():
		velocity = Vector2.ZERO
		return
	var next := agent.get_next_path_position()
	var direction := global_position.direction_to(next)
	velocity = direction * speed


## True once it has barely moved for `limit` seconds while trying to.
func _stuck(delta: float, limit: float) -> bool:
	var moved := global_position.distance_to(_last_pos)
	_last_pos = global_position
	if moved > 0.25 * delta * 60.0:
		_stuck_time = 0.0
		return false
	_stuck_time += delta
	if _stuck_time >= limit:
		_stuck_time = 0.0
		return true
	return false


func _turn(delta: float) -> void:
	var target := _facing
	if velocity.length() > 5.0:
		target = velocity.angle()
	elif is_instance_valid(player):
		var to_player := global_position.direction_to(player.global_position)
		var distance := global_position.distance_to(player.global_position)
		if state == State.HIDING:
			target = (-to_player).angle()  # back to him, face to the wall
		elif state == State.CALM and distance < 90.0:
			target = to_player.angle()  # a stranger with a gun: keep an eye on him
	var speed := 14.0 if state == State.PANIC else 6.0
	_facing = rotate_toward(_facing, target, speed * delta)
	look.rotation = _facing


## Calm (0), panic (1: looking back over the shoulder) or cowering (2: curled up, legs tucked in;
## _hide shakes its two frames).
func _pose(which: int) -> void:
	if which == 2:
		look.show_body(_cower, COWER_FRAMES, 0)
	else:
		look.position = Vector2.ZERO
		look.show_body(_body, BODY_FRAMES, which)
	if look.legs:
		look.legs.visible = which != 2


## The little "!" over the head, then a sweat drop.
func _show_alert() -> void:
	if _alert_tween and _alert_tween.is_valid():
		_alert_tween.kill()
	alert.visible = true
	alert.frame = 0
	alert.modulate.a = 1.0
	alert.position = Vector2(0, -17)
	alert.scale = Vector2(0.3, 0.3)
	_alert_tween = create_tween()
	_alert_tween.tween_property(alert, "scale", Vector2(1.3, 1.3), 0.07)
	_alert_tween.tween_property(alert, "scale", Vector2.ONE, 0.08)
	_alert_tween.tween_interval(0.6)
	_alert_tween.tween_callback(_alert_to_sweat)
	_alert_tween.tween_property(alert, "position:y", -9.0, 0.9)
	_alert_tween.parallel().tween_property(alert, "modulate:a", 0.0, 0.9).set_ease(Tween.EASE_IN)
	_alert_tween.tween_callback(alert.hide)


func _alert_to_sweat() -> void:
	alert.frame = 1
	alert.position = Vector2(7, -13)


## Doors swing open when a patient runs into them (like Enemy.handle_door_collisions).
func _push_doors(intended: Vector2, delta: float) -> void:
	if intended.is_zero_approx():
		return
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		var collider := collision.get_collider()
		if collider is AnimatableBody2D and collider.get_parent() is Door \
				and intended.dot(collision.get_normal()) < 0.0:
			(collider.get_parent() as Door).push_open(collision.get_position(), intended, delta)
