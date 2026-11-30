class_name PropButton
extends Area2D

## Floor button: player steps on it to press. Visual via AnimatedSprite2D states.

signal pressed
signal released

@export var unpressed_anim: StringName = &"unpressed"
@export var pressed_anim: StringName = &"pressed"
## Optional: swap art when WorldMode changes. Leave empty on mode-specific scenes.
@export var pesadilla_frames: SpriteFrames
@export var vigilia_frames: SpriteFrames
## If true, stays down after stepping off until reset() (e.g. void fall) or commit().
@export var stay_pressed: bool = true
@export var one_shot: bool = false

## When true, a single press commits the button permanently for the run (survives
## death) and its state is persisted. Disable for transient buttons (boss weak point).
@export var permanent_press: bool = true

@export_group("Audio")
## Plays on every press, whether or not it opens a door.
@export var press_sfx: AudioStream
## Plays only when this press actually opened a door (delayed after press_sfx).
@export var door_open_sfx: AudioStream
@export_range(0.0, 1.0, 0.01) var door_sfx_delay: float = 0.12
@export var audio_bus: StringName = &"Master"
@export_range(-40.0, 12.0, 1.0) var press_volume_db: float = 0.0
@export_range(-40.0, 12.0, 1.0) var door_volume_db: float = -3.0

@onready var animated_sprite: AnimatedSprite2D = get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D

var _is_pressed: bool = false
var _committed: bool = false
var _bodies_on: int = 0

var _press_voice: AudioStreamPlayer
var _door_voice: AudioStreamPlayer
var _door_sfx_scheduled: bool = false
var _door_sfx_seq: int = 0


func _ready() -> void:
	add_to_group("prop_button")
	process_mode = Node.PROCESS_MODE_ALWAYS
	disable_mode = CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE
	collision_layer = 0
	collision_mask = 1 << 1 # player body
	monitoring = true
	monitorable = false
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not body_exited.is_connected(_on_body_exited):
		body_exited.connect(_on_body_exited)
	_press_voice = AudioStreamPlayer.new()
	_press_voice.name = "PressVoice"
	_press_voice.bus = String(audio_bus)
	add_child(_press_voice)
	_door_voice = AudioStreamPlayer.new()
	_door_voice.name = "DoorVoice"
	_door_voice.bus = String(audio_bus)
	add_child(_door_voice)
	if _has_mode_frames() and WorldMode != null:
		if not WorldMode.mode_changed.is_connected(_on_world_mode_changed):
			WorldMode.mode_changed.connect(_on_world_mode_changed)
		_apply_mode_frames(WorldMode.get_mode())
	_update_visual()


func is_pressed() -> bool:
	return _is_pressed


func is_committed() -> bool:
	return _committed


## Permanent press after leaving the room successfully. Ignores future reset().
func commit() -> void:
	_committed = true
	_is_pressed = true
	_update_visual()


func reset() -> void:
	if _committed:
		return
	_is_pressed = false
	_bodies_on = 0
	_update_visual()


func force_pressed(emit_pressed_signal: bool = false) -> void:
	var was_pressed := _is_pressed
	_is_pressed = true
	if permanent_press:
		_committed = true
	_update_visual()
	if emit_pressed_signal and not was_pressed:
		_begin_press_audio()
		pressed.emit()


func _on_body_entered(body: Node2D) -> void:
	if body == null or not body.is_in_group("player"):
		return
	_bodies_on += 1
	_set_pressed(true)


func _on_body_exited(body: Node2D) -> void:
	if body == null or not body.is_in_group("player"):
		return
	_bodies_on = maxi(_bodies_on - 1, 0)
	if _committed or stay_pressed or _bodies_on > 0:
		return
	_set_pressed(false)


## Called by a Door that just opened because of this button. A single press may
## open several doors; only the first notification schedules the sound.
func notify_door_opened() -> void:
	if _door_sfx_scheduled:
		return
	_door_sfx_scheduled = true
	var seq := _door_sfx_seq
	await get_tree().create_timer(door_sfx_delay).timeout
	if not is_instance_valid(self) or seq != _door_sfx_seq:
		return
	_play_door_sfx()


func _begin_press_audio() -> void:
	# Cancel a door sound queued by an earlier press and play the click now.
	_door_sfx_seq += 1
	_door_sfx_scheduled = false
	_play_press_sfx()


func _play_press_sfx() -> void:
	if press_sfx == null or _press_voice == null:
		return
	_press_voice.bus = String(audio_bus)
	_press_voice.volume_db = press_volume_db
	_press_voice.stream = press_sfx
	_press_voice.play()


func _play_door_sfx() -> void:
	if door_open_sfx == null or _door_voice == null:
		return
	_door_voice.bus = String(audio_bus)
	_door_voice.volume_db = door_volume_db
	_door_voice.stream = door_open_sfx
	_door_voice.play()


func _set_pressed(value: bool) -> void:
	if _committed:
		return
	if value and one_shot and _is_pressed:
		return
	if value == _is_pressed:
		return
	_is_pressed = value
	# Once pressed, a permanent button stays pressed for the rest of the run (survives death).
	if _is_pressed and permanent_press:
		_committed = true
	_update_visual()
	if _is_pressed:
		_begin_press_audio()
		pressed.emit()
	else:
		released.emit()


func _on_world_mode_changed(mode: int) -> void:
	_apply_mode_frames(mode)
	_update_visual()


func _has_mode_frames() -> bool:
	return pesadilla_frames != null and vigilia_frames != null


func _apply_mode_frames(mode: int) -> void:
	if animated_sprite == null:
		animated_sprite = get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
	if animated_sprite == null or not _has_mode_frames():
		return
	animated_sprite.sprite_frames = (
		vigilia_frames if mode == WorldMode.MODE_SUENO else pesadilla_frames
	)


func _update_visual() -> void:
	if animated_sprite == null:
		animated_sprite = get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
	if animated_sprite == null or animated_sprite.sprite_frames == null:
		return
	var anim := pressed_anim if _is_pressed else unpressed_anim
	if not animated_sprite.sprite_frames.has_animation(anim):
		return
	if animated_sprite.animation != anim or not animated_sprite.is_playing():
		animated_sprite.play(anim)
