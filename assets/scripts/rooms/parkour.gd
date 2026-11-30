class_name ParkourRoom
extends Room

## Closed exit until the challenge is done. Falling into the void resets to start.
## Forces dream mode and locks switching to nightmare while inside.
## Assign PropButtons to the exit door (Door > Button Unlock) so its buttons open it.
## Falling resets uncommitted buttons; leaving the room with them pressed commits them.
## Void uses coyote time, then a shrink fall beat, then respawn.

@export var exit_door: Door
@export var respawn_point: Marker2D
@export var void_area: Area2D
@export var keep_exit_closed: bool = true
## Grace time over a hole before the fall commits (lets the player step back).
@export var void_coyote_time: float = 0.2
## Rate at which pending coyote time drains while outside the void (0.25 = 4x slower than it builds).
@export var void_coyote_recovery: float = 0.25
## Shrink / fall beat before teleporting back to the respawn marker.
@export var void_fall_duration: float = 0.7

var _void_connected: bool = false
var _void_overlap_time: float = 0.0
var _void_falling: bool = false


func _ready() -> void:
	super._ready()
	_apply_exit_state()
	_setup_void_area()


func on_player_entered(player: Node2D) -> void:
	_force_dream_and_lock()
	_apply_exit_state()
	_setup_void_area()
	# A fall can leak across rooms if this room was unloaded mid-beat.
	_release_stale_void_fall(player)
	# If the player already overlaps the void (or re-entered mid-fall), resume coyote.
	_void_overlap_time = 0.0


func _apply_exit_state() -> void:
	if exit_door == null:
		return
	if not keep_exit_closed:
		return
	# Keep the exit closed until its own buttons are satisfied or committed.
	exit_door.set_open(exit_door.is_button_unlock_done() or exit_door.is_button_unlock_committed())


func on_player_exited(player: Node2D) -> void:
	_unlock_switchables()
	# Falling into the void also deactivates the room — don't treat that as success.
	if _is_void_exit(player):
		# A door transition can tear this room down before the fall beat ends.
		# Release the player so the frozen shrink state does not leak out.
		_release_stale_void_fall(player)
		return
	# Left through the exit with the button pressed → keep it down next visit.
	commit_unlock_buttons()


## Clears a void-fall state that would otherwise survive the room it belongs to.
func _release_stale_void_fall(player: Node2D) -> void:
	if player != null and player.has_method("is_void_falling"):
		if bool(player.call("is_void_falling")) and player.has_method("finish_void_fall"):
			player.call("finish_void_fall")
	_void_falling = false
	_void_overlap_time = 0.0


## True while RoomManager is fading/loading another room.
func _is_room_transitioning() -> bool:
	var manager := get_tree().get_first_node_in_group("room_manager")
	if manager == null or not manager.has_method("is_transitioning"):
		return false
	return bool(manager.call("is_transitioning"))


func _is_void_exit(player: Node2D) -> bool:
	if player == null:
		return false
	if _void_falling:
		return true
	if player.has_method("is_void_falling") and bool(player.call("is_void_falling")):
		return true
	return _player_center_in_void(player)


func on_button_unlock() -> void:
	# Doors already opened themselves from their own buttons; keep the exit open
	# even if the room later re-applies its closed state.
	if exit_door != null:
		exit_door.set_open(true)


func _physics_process(delta: float) -> void:
	if not is_active():
		return
	if _void_falling:
		# If the player was released externally (failsafe / room change), resume
		# detection instead of staying armed forever.
		if not _is_player_void_falling():
			_void_falling = false
		else:
			return
	_process_void_coyote(delta)


func _is_player_void_falling() -> bool:
	for player in get_tree().get_nodes_in_group("player"):
		if player.has_method("is_void_falling") and bool(player.call("is_void_falling")):
			return true
	return false


func _setup_void_area() -> void:
	if void_area == null:
		void_area = get_node_or_null("Void") as Area2D
	if void_area == null:
		return

	# Keep detecting even if the room briefly deactivates while falling out of bounds.
	void_area.process_mode = Node.PROCESS_MODE_ALWAYS
	void_area.disable_mode = CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE
	# Detect player physics layer only (layer 2 → bit 1).
	void_area.collision_layer = 0
	void_area.collision_mask = 1 << 1
	void_area.monitoring = true
	void_area.monitorable = false


func _process_void_coyote(delta: float) -> void:
	# A door transition already committed this exit — never start a fall mid-fade,
	# or the parkour room is freed with the respawn coroutine still pending.
	if _is_room_transitioning():
		_void_overlap_time = 0.0
		return
	var player := _get_player_in_void()
	if player == null:
		# No instant reset: on tightly packed holes that would let the player
		# launder coyote time by stepping from one strip to the next.
		_void_overlap_time = maxf(_void_overlap_time - void_coyote_recovery * delta, 0.0)
		return
	if player.has_method("is_void_falling") and bool(player.call("is_void_falling")):
		return

	_void_overlap_time += delta
	if _void_overlap_time >= maxf(void_coyote_time, 0.0):
		_void_overlap_time = 0.0
		_begin_void_fall(player)


func _get_player_in_void() -> Node2D:
	for player in get_tree().get_nodes_in_group("player"):
		if player is Node2D and _player_center_in_void(player as Node2D):
			return player as Node2D
	return null


## Void is checked at the player's collision center, not by body overlap. The
## old overlap test triggered as soon as a corner of the hitbox touched a void
## polygon, which made the narrow parkour lanes feel unfair. Center testing
## effectively widens every lane by half the player's body.
func _player_center_in_void(player: Node2D) -> bool:
	if player == null:
		return false
	if void_area == null:
		void_area = get_node_or_null("Void") as Area2D
	if void_area == null:
		return false
	var shape := player.get_node_or_null("CollisionShape2D") as CollisionShape2D
	var point := shape.global_position if shape != null else player.global_position
	for child in void_area.get_children():
		if child is CollisionPolygon2D:
			var poly_col := child as CollisionPolygon2D
			if poly_col.disabled:
				continue
			var poly := poly_col.polygon
			if poly.size() >= 3 and Geometry2D.is_point_in_polygon(poly_col.to_local(point), poly):
				return true
		elif child is CollisionShape2D:
			var col := child as CollisionShape2D
			if col.disabled:
				continue
			if _shape_contains_point(col, point):
				return true
	return false


func _shape_contains_point(col: CollisionShape2D, point: Vector2) -> bool:
	var shape := col.shape
	if shape == null:
		return false
	var local := col.to_local(point)
	if shape is RectangleShape2D:
		return (shape as RectangleShape2D).get_rect().has_point(local)
	if shape is CircleShape2D:
		return local.length() <= (shape as CircleShape2D).radius
	return false


func _begin_void_fall(player: Node2D) -> void:
	if _void_falling or player == null or _is_room_transitioning():
		_void_overlap_time = 0.0
		return
	_void_falling = true
	_void_overlap_time = 0.0

	if player.has_method("play_void_fall"):
		await player.call("play_void_fall", void_fall_duration)
	else:
		await get_tree().create_timer(maxf(void_fall_duration, 0.01)).timeout

	if not is_instance_valid(player):
		_void_falling = false
		return

	# The room may have been unloaded/deactivated while the beat played (door
	# transition). Respawn there would yank the player out of the new room.
	if not is_inside_tree() or not is_active():
		_void_falling = false
		if player.has_method("finish_void_fall"):
			player.call("finish_void_fall")
		return

	_respawn_player(player)
	_void_falling = false


func _respawn_player(player: Node2D) -> void:
	if respawn_point == null:
		respawn_point = get_node_or_null("Respawn") as Marker2D
	if respawn_point == null or player == null:
		return

	player.global_position = respawn_point.global_position
	if player is CharacterBody2D:
		var body := player as CharacterBody2D
		body.velocity = Vector2.ZERO
		if "_knockback" in body:
			body.set("_knockback", Vector2.ZERO)
	if player.has_method("finish_void_fall"):
		player.call("finish_void_fall")

	# Falling can deactivate this room; snap + re-enter so dream lock stays on.
	var manager := get_tree().get_first_node_in_group("room_manager")
	if manager != null and manager.has_method("enter_room"):
		manager.call("enter_room", self, player)
	elif not is_active():
		set_active(true, player)

	# Void fall undoes button progress unless it was committed by leaving the room.
	reset_unlock_buttons()
	_apply_exit_state()


func _force_dream_and_lock() -> void:
	WorldMode.set_mode(WorldMode.MODE_SUENO)
	WorldMode.set_locked(true)


func _unlock_switchables() -> void:
	WorldMode.set_locked(false)
