extends Node2D

## Simple y-sort for a single lamp: when the player is above its base the lamp
## must draw over the player; when the player is below, the player draws over it.
## Lives on a child node so the lamp's authored nodes stay untouched.

const PLAYER_GROUP := "player"
const BEHIND_Z := 1
const FRONT_Z := 3
const HYSTERESIS := 2.0

var _lamp: Node2D
var _in_front: bool = false


func _ready() -> void:
	_lamp = get_parent() as Node2D
	if _lamp != null:
		_lamp.z_index = BEHIND_Z


func _process(_delta: float) -> void:
	if _lamp == null:
		return
	var player_node := get_tree().get_first_node_in_group(PLAYER_GROUP)
	var player := player_node as Node2D
	if player == null:
		return

	var local_y := to_local(player.global_position).y
	# Player above the lamp base => player is behind => lamp draws in front.
	if not _in_front and local_y <= -HYSTERESIS:
		_in_front = true
		_lamp.z_index = FRONT_Z
	elif _in_front and local_y >= HYSTERESIS:
		_in_front = false
		_lamp.z_index = BEHIND_Z


func _exit_tree() -> void:
	if _lamp != null and is_instance_valid(_lamp):
		_lamp.z_index = BEHIND_Z
