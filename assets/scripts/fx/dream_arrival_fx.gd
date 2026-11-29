class_name DreamArrivalFX
extends Node2D

## First-arrival visual: a small mote of light descends from above onto the
## player's spawn point, blooms gently, and resolves into the player sprite.
## Added as a child of the player, so local (0, 0) is the normal spawn position.

signal finished

const DESCENT_SCREEN_RATIO := 0.32
const DESCENT_MIN_PX := 90.0
const DESCENT_MAX_PX := 190.0
const DESCENT_DURATION := 0.8
const LAND_HOLD_DURATION := 0.1
const EXPAND_DURATION := 0.35
const FORM_DURATION := 0.45

const START_SCALE := 0.24
const LANDED_SCALE := 0.72
const EXPANDED_SCALE := 1.15
const FORM_END_SCALE := 1.3
const REVEAL_SCALE := 0.9
const REVEAL_TINT := Color(1.35, 1.25, 1.0, 1.0)

@onready var _glow: PointLight2D = $Glow
@onready var _sparkles: GPUParticles2D = $Sparkles

var _player: Node2D
var _sprite: Node2D
var _original_visible: bool = true
var _original_modulate: Color = Color.WHITE
var _original_scale: Vector2 = Vector2.ONE
var _locked_player: bool = false
var _finished: bool = false


func play(player: Node2D) -> void:
	if player == null or not is_instance_valid(player) or _finished:
		return
	_player = player
	_sprite = player.get_node_or_null("AnimatedSprite2D") as Node2D
	if _sprite != null:
		_original_visible = _sprite.visible
		_original_modulate = _sprite.modulate
		_original_scale = _sprite.scale

	if player.has_method("set_cutscene_locked"):
		player.call("set_cutscene_locked", true)
		_locked_player = true
	if _sprite != null:
		_sprite.visible = false

	var descent := clampf(
		get_viewport_rect().size.y * DESCENT_SCREEN_RATIO,
		DESCENT_MIN_PX,
		DESCENT_MAX_PX
	)
	position = Vector2(0.0, -descent)
	scale = Vector2.ONE * START_SCALE
	modulate = Color(1.0, 1.0, 1.0, 0.0)
	if _glow != null:
		_glow.energy = 0.0
	if _sparkles != null:
		_sparkles.emitting = true

	# Descend from above and settle exactly on the spawn point.
	var descend := create_tween()
	descend.set_parallel(true)
	descend.tween_property(self, "modulate:a", 1.0, 0.22)
	descend.tween_property(self, "position:y", 0.0, DESCENT_DURATION) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	descend.tween_property(self, "scale", Vector2.ONE * LANDED_SCALE, DESCENT_DURATION) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if _glow != null:
		descend.tween_property(_glow, "energy", 1.2, DESCENT_DURATION)
	await descend.finished
	if not is_inside_tree() or _finished:
		return

	if LAND_HOLD_DURATION > 0.0:
		await get_tree().create_timer(LAND_HOLD_DURATION).timeout
	if not is_inside_tree() or _finished:
		return

	# Small bloom before the light turns into the character.
	var expand := create_tween()
	expand.set_parallel(true)
	expand.tween_property(self, "scale", Vector2.ONE * EXPANDED_SCALE, EXPAND_DURATION) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _glow != null:
		expand.tween_property(_glow, "energy", 2.2, EXPAND_DURATION)
	await expand.finished
	if not is_inside_tree() or _finished:
		return

	if _sprite != null:
		_sprite.visible = true
		_sprite.modulate = Color(REVEAL_TINT.r, REVEAL_TINT.g, REVEAL_TINT.b, 0.0)
		_sprite.scale = _original_scale * REVEAL_SCALE

	var form := create_tween()
	form.set_parallel(true)
	form.tween_property(self, "scale", Vector2.ONE * FORM_END_SCALE, FORM_DURATION) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	form.tween_property(self, "modulate:a", 0.0, FORM_DURATION) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	if _glow != null:
		form.tween_property(_glow, "energy", 0.0, FORM_DURATION)
	if _sprite != null:
		form.tween_property(_sprite, "modulate", _original_modulate, FORM_DURATION) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		form.tween_property(_sprite, "scale", _original_scale, FORM_DURATION) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await form.finished

	_finish()


func _finish() -> void:
	if _finished:
		return
	_finished = true
	_restore_player()
	if _sparkles != null and is_instance_valid(_sparkles):
		_sparkles.emitting = false
	finished.emit()
	queue_free()


func _restore_player() -> void:
	if _sprite != null and is_instance_valid(_sprite):
		_sprite.visible = _original_visible
		_sprite.modulate = _original_modulate
		_sprite.scale = _original_scale
	if _locked_player and _player != null and is_instance_valid(_player):
		if _player.has_method("set_cutscene_locked"):
			_player.call("set_cutscene_locked", false)
		_locked_player = false


func _exit_tree() -> void:
	# If the room is swapped mid-effect, never leave the player locked/hidden.
	_restore_player()
