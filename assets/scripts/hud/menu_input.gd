extends RefCounted

## Shared menu confirm / back detection for gamepads.
##
## Godot's built-in `ui_select` is bound to JoyButton Y, so Y confirms every menu
## even when the pad's A/B are not reported as button 0/1. Some controllers also
## report their face buttons at other indices (Nintendo layout, generic
## DirectInput pads), which made A/B appear dead. Treating any face button as
## confirm keeps every menu usable regardless of how the pad numbers its buttons.

const _FACE_BUTTONS: Array[JoyButton] = [
	JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y,
]


## True for any event that should activate the selected menu entry.
static func is_confirm(event: InputEvent) -> bool:
	if event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"ui_select"):
		return true
	return _is_face_press(event)


## True for the classic "back / cancel" face button (right side: B / Circle).
## Call this before [method is_confirm] so B backs out instead of confirming.
static func is_cancel(event: InputEvent) -> bool:
	if not (event is InputEventJoypadButton):
		return false
	var joy := event as InputEventJoypadButton
	return joy.pressed and joy.button_index == JOY_BUTTON_B


static func _is_face_press(event: InputEvent) -> bool:
	if not (event is InputEventJoypadButton):
		return false
	var joy := event as InputEventJoypadButton
	return joy.pressed and _FACE_BUTTONS.has(joy.button_index)
