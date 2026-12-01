extends Node2D

## Shows this tutorial prompt only when the active input scheme matches.
## Add to a Node2D whose name contains "teclado"/"keyboard" or "mando"/"gamepad".
## Designed to live under Switchable mode roots: Switchable toggles the mode root
## visibility, while this script toggles the device container visibility.

enum Device { KEYBOARD, GAMEPAD }

@export var device: Device = Device.KEYBOARD


func _ready() -> void:
	add_to_group("tutorial_device_prompt")
	device = _detect_device()
	_apply_scheme(_get_scheme())
	if GameSettings != null and GameSettings.has_signal("input_scheme_changed"):
		if not GameSettings.input_scheme_changed.is_connected(_on_input_scheme_changed):
			GameSettings.input_scheme_changed.connect(_on_input_scheme_changed)


func _exit_tree() -> void:
	if GameSettings != null and GameSettings.has_signal("input_scheme_changed"):
		if GameSettings.input_scheme_changed.is_connected(_on_input_scheme_changed):
			GameSettings.input_scheme_changed.disconnect(_on_input_scheme_changed)


func _detect_device() -> Device:
	var n := String(name).to_lower()
	if n.contains("mando") or n.contains("gamepad") or n.contains("controller"):
		return Device.GAMEPAD
	if n.contains("teclado") or n.contains("keyboard"):
		return Device.KEYBOARD
	return device


func _get_scheme() -> StringName:
	if GameSettings != null and GameSettings.has_method("get_input_scheme"):
		return StringName(GameSettings.call("get_input_scheme"))
	return &"keyboard"


func _on_input_scheme_changed(scheme: StringName) -> void:
	_apply_scheme(scheme)


func _apply_scheme(scheme: StringName) -> void:
	var want_gamepad := scheme == &"gamepad"
	var should_show := want_gamepad if device == Device.GAMEPAD else not want_gamepad
	visible = should_show
	_set_subtree_collisions(self, should_show and _mode_is_active())


func _mode_is_active() -> bool:
	var node: Node = self
	while node != null:
		if node.has_method("get_mode_root") and node.has_method("get_mode"):
			var active_root: Node = node.call("get_mode_root")
			return active_root != null and (self == active_root or active_root.is_ancestor_of(self))
		node = node.get_parent()
	return true


func _set_subtree_collisions(node: Node, enabled: bool) -> void:
	if node is CollisionShape2D:
		(node as CollisionShape2D).set_deferred("disabled", not enabled)
	elif node is CollisionPolygon2D:
		(node as CollisionPolygon2D).set_deferred("disabled", not enabled)
	for child in node.get_children():
		_set_subtree_collisions(child, enabled)
