class_name HoneyHum
extends AudioStreamPlayer
## A heavenly hum from the pot while it waits for him (audio/sfx/honey_hum_loop.ogg): silent far
## away, swelling the closer he gets. Once he has picked it up it fades out and is gone for good.
## Honeypot adds one to the pot that starts in its crib.

const STREAM := "res://audio/sfx/honey_hum_loop.ogg"
## Silent from this far (px) out; it starts swelling here.
const FAR := 560.0
## Full from this close (px) in.
const NEAR := 40.0
## Its volume right at the pot (dB).
const FULL_DB := -5.0
## How fast it follows the distance (gain per second), so a respawn or a dash doesn't jump.
const FOLLOW := 1.5
## Seconds it takes to fade once he has the pot.
const FADE_OUT := 1.6

var pot: Node2D
var _gain: float = 0.0
var _done: bool = false


func _ready() -> void:
	var hum := load(STREAM) as AudioStreamOggVorbis
	if hum == null:
		queue_free()
		return
	hum.loop = true
	stream = hum
	bus = "SFX"
	volume_db = -80.0
	play()


func _process(delta: float) -> void:
	if _done:
		return
	var player := get_tree().get_first_node_in_group("player") as PlayerController
	if player and (player.has_had_pot or player.carried_pot != null):
		_fade_out()
		return
	var target := 0.0
	if player and pot and is_instance_valid(pot) and not GameManager.is_game_over:
		var near := clampf(inverse_lerp(FAR, NEAR, player.global_position.distance_to(pot.global_position)), 0.0, 1.0)
		target = pow(near, 1.6)  # most of the swell in the last steps
	_gain = move_toward(_gain, target, FOLLOW * delta)
	volume_db = linear_to_db(maxf(_gain, 0.0001)) + FULL_DB


## He has it: the hum fades under the pickup moment and is gone.
func _fade_out() -> void:
	_done = true
	var fade := create_tween()
	fade.tween_property(self, "volume_db", -60.0, FADE_OUT).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	fade.tween_callback(queue_free)
