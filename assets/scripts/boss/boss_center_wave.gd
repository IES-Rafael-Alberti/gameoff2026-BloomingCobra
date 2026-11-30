class_name BossCenterWave
extends Area2D

## Telegraphed shockwave launched from the centre of the playable arena.
## It only exists in Pesadilla: shifting to Vigilia cancels art and damage at once.

signal finished

@export var warn_time: float = 1.15
@export var grow_time: float = 4.6
@export var start_radius: float = 34.0
## Extra reach so the ring clears the far corners of the playable arena.
@export var cover_margin: float = 34.0
## Only used if the boss receives no arena bounds.
@export var fallback_radius: float = 420.0
## 20% of a 100 vitality bar at 10 vitality per damage point = 2 damage points.
@export_range(0.0, 1.0, 0.05) var health_damage_ratio: float = 0.2
@export var knockback_force: float = 150.0
## Solid ring edge as a fraction of the sprite half-frame, per pulse frame.
## Measured from efectosboss.png so the bright edge lines up with the hit radius.
@export var pulse_solid_radius_factors: PackedFloat32Array = PackedFloat32Array([0.37, 0.44, 0.51, 0.65])
@export var pulse_exponent: float = 1.7
@export var warn_pulse_speed: float = 16.0
@export var warn_pulse_amount: float = 5.0
@export var ripple_period: float = 0.7
@export var ripple_expand: float = 1.3
@export var ripple_peak_alpha: float = 0.35

@onready var _shape: CollisionShape2D = get_node_or_null("CollisionShape2D") as CollisionShape2D
@onready var _visual: AnimatedSprite2D = get_node_or_null("Visual") as AnimatedSprite2D

var _running: bool = false
var _hit_done: bool = false
var _pulse_frames: int = 1
var _echo: AnimatedSprite2D = null
var _base_modulate: Color = Color.WHITE


func _ready() -> void:
	if _shape != null and _shape.shape != null:
		_shape.shape = _shape.shape.duplicate()
	if _visual != null:
		_base_modulate = _visual.modulate
		_setup_visual()
	visible = false
	monitoring = false
	_set_radius(start_radius)


func is_running() -> bool:
	return _running


## Starts the tell. The collider stays off: the hit is checked against the
## expanding radius instead, so there is exactly one damage window per wave.
func play(arena: Rect2 = Rect2()) -> bool:
	if _running or not is_inside_tree():
		return false
	if WorldMode.get_mode() != WorldMode.MODE_PESADILLA:
		return false

	var max_radius := fallback_radius
	if arena.size != Vector2.ZERO:
		global_position = arena.get_center()
		max_radius = arena.get_center().distance_to(arena.position) + cover_margin

	_running = true
	_hit_done = false
	visible = true
	monitoring = false
	_setup_visual()
	_set_radius(start_radius)
	call_deferred("_run_wave", maxf(max_radius, start_radius + 1.0))
	return true


func cancel() -> void:
	_finish()


func _run_wave(max_radius: float) -> void:
	# Telegraph: a small pulsing marker at the centre, no damage yet.
	var warn_elapsed := 0.0
	while warn_elapsed < warn_time:
		if not _wave_is_valid():
			_finish()
			return
		await get_tree().physics_frame
		if not _wave_is_valid():
			_finish()
			return
		warn_elapsed += get_physics_process_delta_time()
		var pulse := start_radius + warn_pulse_amount * absf(sin(warn_elapsed * warn_pulse_speed))
		_update_visual(0.0, warn_elapsed, pulse)

	# Slow expansion: the wave front hurts only when it actually reaches you.
	var elapsed := 0.0
	while elapsed < grow_time:
		if not _wave_is_valid():
			_finish()
			return
		await get_tree().physics_frame
		if not _wave_is_valid():
			_finish()
			return
		elapsed += get_physics_process_delta_time()
		var t := clampf(elapsed / maxf(grow_time, 0.01), 0.0, 1.0)
		var radius := lerpf(start_radius, max_radius, t)
		_update_visual(t, elapsed, radius)
		_try_hit(radius)

	_update_visual(1.0, grow_time, max_radius)
	_try_hit(max_radius)
	if _wave_is_valid():
		await get_tree().create_timer(0.18).timeout
	_finish()


func _wave_is_valid() -> bool:
	return (
		_running
		and is_instance_valid(self)
		and is_inside_tree()
		and WorldMode.get_mode() == WorldMode.MODE_PESADILLA
	)


func _try_hit(radius: float) -> void:
	if _hit_done or not _wave_is_valid():
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null or player.global_position.distance_to(global_position) > radius:
		return
	var dmg := player.get_node_or_null("Damageable")
	if dmg == null or not dmg.has_method("take_damage"):
		return

	_hit_done = true
	dmg.take_damage(_damage_points(player))
	if player.has_method("apply_knockback") and knockback_force > 0.0:
		var away := player.global_position - global_position
		if away == Vector2.ZERO:
			away = Vector2.DOWN
		player.apply_knockback(away.normalized(), knockback_force)


func _damage_points(player: Node2D) -> int:
	var vitality := player.get_node_or_null("Vitality")
	var max_v := 0.0
	var per_point := 0.0
	if vitality != null:
		max_v = float(vitality.get("max_vitality"))
		per_point = float(vitality.get("vitality_per_damage_point"))
	if max_v <= 0.0 or per_point <= 0.0:
		return 2
	return maxi(1, roundi(max_v * health_damage_ratio / per_point))


func _setup_visual() -> void:
	if _visual == null or _visual.sprite_frames == null:
		return
	if _visual.sprite_frames.has_animation(&"pulse"):
		_pulse_frames = maxi(_visual.sprite_frames.get_frame_count(&"pulse"), 1)
		_visual.animation = &"pulse"
		_visual.sprite_frames.set_animation_loop(&"pulse", false)
		_visual.stop()
		_visual.frame = 0
	_ensure_echo()


func _ensure_echo() -> void:
	if _visual == null or _visual.sprite_frames == null:
		return
	if _echo != null and is_instance_valid(_echo):
		return
	_echo = _visual.duplicate() as AnimatedSprite2D
	if _echo == null:
		return
	_echo.name = "PulseEcho"
	_echo.z_as_relative = true
	_echo.z_index = _visual.z_index - 1
	_echo.visible = false
	_echo.modulate = Color(1.0, 1.0, 1.0, 0.0)
	add_child(_echo)
	# Keep the solid pulse drawn above the fading ring.
	if _visual.get_parent() == self:
		move_child(_visual, get_child_count() - 1)


func _pulse_stage(t: float) -> int:
	var frames := maxi(_pulse_frames, 1)
	if frames <= 1:
		return 0
	var curved := pow(clampf(t, 0.0, 1.0), maxf(pulse_exponent, 0.01))
	return mini(int(curved * float(frames)), frames - 1)


func _update_visual(t: float, elapsed: float, radius: float) -> void:
	var stage := _pulse_stage(t)
	if _visual != null and _visual.frame != stage:
		_visual.frame = stage
	_set_radius(radius, stage)
	if _visual == null:
		return
	_visual.pause()
	var base := _visual.scale
	var beat := 4.0 + float(stage) * 2.0
	var throb := 1.0 + 0.01 * sin(elapsed * beat)
	_visual.scale = base * throb
	_visual.modulate = Color(1.0, 1.0, 1.0, lerpf(0.7, 1.0, t))
	_update_echo(stage, elapsed, base)


func _update_echo(stage: int, elapsed: float, base_scale: Vector2) -> void:
	if _echo == null:
		return
	var period := maxf(ripple_period * (1.0 - 0.1 * float(stage)), 0.28)
	var phase := fposmod(elapsed, period) / period
	_echo.visible = true
	if _echo.sprite_frames != null and _echo.sprite_frames.has_animation(&"pulse"):
		_echo.animation = &"pulse"
		_echo.frame = stage
		_echo.pause()
	_echo.scale = base_scale * lerpf(1.0, ripple_expand, phase)
	_echo.modulate = Color(1.0, 1.0, 1.0, (1.0 - phase) * ripple_peak_alpha)


func _set_radius(radius: float, stage: int = 0) -> void:
	var local_r := maxf(radius, 0.0) / _world_scale()
	if _shape != null and _shape.shape is CircleShape2D:
		(_shape.shape as CircleShape2D).radius = local_r
	if _visual != null:
		# Each frame has its own internal padding. Scale so the solid ring edge,
		# not the faint glow, sits exactly on the damaging radius.
		var factor := _solid_radius_factor(stage)
		var s := local_r / maxf(factor * _frame_size() * 0.5, 1.0)
		_visual.scale = Vector2(s, s)


func _solid_radius_factor(stage: int) -> float:
	if pulse_solid_radius_factors.size() == 0:
		return 0.5
	var idx := clampi(stage, 0, pulse_solid_radius_factors.size() - 1)
	return maxf(pulse_solid_radius_factors[idx], 0.01)


func _world_scale() -> float:
	return maxf(maxf(absf(global_scale.x), absf(global_scale.y)), 0.001)


func _frame_size() -> float:
	if _visual != null and _visual.sprite_frames != null and _visual.sprite_frames.has_animation(&"pulse"):
		var tex := _visual.sprite_frames.get_frame_texture(&"pulse", _visual.frame)
		if tex != null:
			return float(maxi(tex.get_width(), tex.get_height()))
	return 826.0


func _finish() -> void:
	if not _running:
		return
	_running = false
	visible = false
	monitoring = false
	if _visual != null:
		_visual.modulate = _base_modulate
	if _echo != null and is_instance_valid(_echo):
		_echo.visible = false
		_echo.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_set_radius(start_radius)
	finished.emit()
