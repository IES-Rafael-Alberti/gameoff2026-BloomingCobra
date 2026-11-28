extends Control

## Final cutscene after the boss: the child sleeps while the bedroom door opens.
## Frame 1 and the last frame hold longer; the frames between play the opening.

const FRAMES_DIR := "res://assets/scenary/frames last scene"
const MUSIC_FADE_TARGET_DB := -60.0

@export_group("Frames")
## The ten shots in order. Left empty, they are loaded from FRAMES_DIR.
@export var frames: Array[Texture2D] = []

@export_group("Timing")
@export var first_hold_seconds: float = 3.0
@export var opening_frame_seconds: float = 0.4
@export var last_hold_seconds: float = 4.0

@export_group("Audio")
## Background music. Left empty on purpose: assign it in the inspector.
@export var ending_music: AudioStream
@export var music_volume_db: float = 0.0
@export var music_fade_seconds: float = 3.0
## Door opening sound. Left empty on purpose: assign it in the inspector.
@export var door_sfx: AudioStream
@export var door_sfx_volume_db: float = 0.0

@export_group("Scene")
@export var main_menu_scene: String = "res://assets/scenes/HUD/main_menu.tscn"

@onready var _frame: TextureRect = $Frame
@onready var _music: AudioStreamPlayer = $MusicPlayer
@onready var _door: AudioStreamPlayer = $DoorPlayer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	if frames.is_empty():
		frames = _load_frames_from_dir()
	if frames.is_empty():
		push_warning("FinalScene: no frames found, skipping to main menu")
		_go_to_menu()
		return

	_show_frame(0)
	_start_music()
	await _wait_for_scene_transition()
	if not is_inside_tree():
		return

	if first_hold_seconds > 0.0:
		await get_tree().create_timer(first_hold_seconds).timeout
	if not is_inside_tree():
		return

	_play_door_sfx()
	for i in range(1, frames.size() - 1):
		_show_frame(i)
		if opening_frame_seconds > 0.0:
			await get_tree().create_timer(opening_frame_seconds).timeout
		if not is_inside_tree():
			return

	_show_frame(frames.size() - 1)

	var music_fade: Tween = null
	if _music.playing and music_fade_seconds > 0.0:
		music_fade = _fade_music(music_fade_seconds)

	if last_hold_seconds > 0.0:
		await get_tree().create_timer(last_hold_seconds).timeout
	if not is_inside_tree():
		return

	if music_fade != null and music_fade.is_valid():
		await music_fade.finished
	if not is_inside_tree():
		return

	_music.stop()
	_go_to_menu()


func _wait_for_scene_transition() -> void:
	if SceneTransition == null or not SceneTransition.has_method("is_busy"):
		return
	while SceneTransition.is_busy():
		await get_tree().process_frame
		if not is_inside_tree():
			return


func _show_frame(index: int) -> void:
	if _frame == null or index < 0 or index >= frames.size():
		return
	_frame.texture = frames[index]


func _start_music() -> void:
	if _music == null or ending_music == null:
		return
	_music.stream = ending_music
	_music.volume_db = music_volume_db
	_music.play()


func _play_door_sfx() -> void:
	if _door == null or door_sfx == null:
		return
	_door.stream = door_sfx
	_door.volume_db = door_sfx_volume_db
	_door.play()


func _fade_music(duration: float) -> Tween:
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_music, "volume_db", MUSIC_FADE_TARGET_DB, duration)
	return tween


func _go_to_menu() -> void:
	if not is_inside_tree():
		return
	if SceneTransition != null and SceneTransition.has_method("change_to"):
		SceneTransition.change_to(main_menu_scene, false)
	else:
		get_tree().change_scene_to_file(main_menu_scene)


func _load_frames_from_dir() -> Array[Texture2D]:
	var result: Array[Texture2D] = []
	var dir := DirAccess.open(FRAMES_DIR)
	if dir == null:
		return result

	var entries: Array[Dictionary] = []
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and file_name.to_lower().ends_with(".png"):
			entries.append({
				"path": FRAMES_DIR.path_join(file_name),
				"order": _frame_number(file_name),
			})
		file_name = dir.get_next()
	dir.list_dir_end()

	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["order"]) < int(b["order"])
	)
	for entry in entries:
		var texture := load(String(entry["path"])) as Texture2D
		if texture != null:
			result.append(texture)
	return result


func _frame_number(file_name: String) -> int:
	var digits := ""
	for i in range(file_name.length() - 1, -1, -1):
		var ch := file_name[i]
		if ch >= "0" and ch <= "9":
			digits = ch + digits
		elif not digits.is_empty():
			break
	if digits.is_empty():
		return 0
	return int(digits)
