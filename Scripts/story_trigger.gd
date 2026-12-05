class_name StoryTrigger
extends Area2D
## A spot in the level where the story reacts: voices in his head, tutorial hints, dialogue.
## When the player walks in, it fires once (or every time if `once` is off) and tells the Story
## autoload: Story.trigger(id). The Story script decides what each id does.
##
## Ids used in the hospital (keep them in sync with Scripts/Story.gd):
##   enter_hospital, pickup_room, penguins_door, after_penguins, pigs_arrive, smg_room,
##   patients_room, exit_near

signal triggered(id: String)

@export var id: String = ""
@export var once: bool = true


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2  # the player
	monitorable = false
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node) -> void:
	if not body is PlayerController:
		return
	triggered.emit(id)
	var story := get_node_or_null("/root/Story")
	if story and story.has_method("trigger"):
		story.trigger(id)
	if once:
		set_deferred("monitoring", false)
