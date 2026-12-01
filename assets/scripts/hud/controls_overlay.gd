extends Control

## Rebind gameplay inputs. Auto-switches keyboard / gamepad labels from last device used.

signal closed

const FONT_PATH := "res://assets/fonts/Poppins-SemiBold.ttf"
## Same ornamental font as Options/Main Menu — used only by the "Controls" heading.
const TITLE_FONT_PATH := "res://assets/fonts/MagicalNeverlandRegular-JpRZ7.ttf"
const SELECTOR_PATH := "res://assets/sprittesheets/HUD/definitivo/Seleccionador.png"
const MenuNavGate := preload("res://assets/scripts/hud/menu_nav_gate.gd")
const MenuInput := preload("res://assets/scripts/hud/menu_input.gd")
## Special row: restores the bindings declared in project.godot.
const RESET_ACTION := &"__reset_defaults__"

@export var font_size: int = 22
@export var text_color: Color = Color(0.96, 0.92, 0.86, 1.0)
## Same paper-note palette as options_overlay.gd / confirm_overlay.gd.
@export var dim_color: Color = Color(0.04, 0.03, 0.05, 0.55)
@export var panel_color: Color = Color(0.12, 0.10, 0.14, 1.0)
@export var border_color: Color = Color(0.55, 0.48, 0.40, 0.85)
@export var shadow_color: Color = Color(0.02, 0.01, 0.03, 0.55)

var _open: bool = false
var _index: int = 0
var _listening: bool = false
var _gamepad_scheme: bool = false
var _menu_font: Font
var _title_font: Font
var _dim: ColorRect
var _shadow: ColorRect
var _panel: Panel
var _margin: MarginContainer
var _root: VBoxContainer
var _scroll: ScrollContainer
var _list: VBoxContainer
var _title: Label
var _scheme_label: Label
var _hint_label: Label
var _row_labels: Array[Label] = []
var _value_labels: Array[Label] = []
var _row_selectors_left: Array[TextureRect] = []
var _row_selectors_right: Array[TextureRect] = []
var _row_controls: Array[Control] = []
var _built: bool = false
var _nav := MenuNavGate.new()
var _rows: Array[Dictionary] = []
var _base_font_size: int = 22
const _MARGIN_L := 40
const _MARGIN_R := 40
const _MARGIN_T := 32
const _MARGIN_B := 32
const _ROOT_SEP := 6


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_base_font_size = font_size
	_menu_font = load(FONT_PATH) as Font
	_title_font = load(TITLE_FONT_PATH) as Font
	_build_rows()
	_build_ui()
	resized.connect(_fit_panel)
	_fit_panel()


func is_open() -> bool:
	return _open


func open() -> void:
	if not _built:
		_build_ui()
	_open = true
	_listening = false
	_index = 0
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	modulate.a = 0.0
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "modulate:a", 1.0, 0.45)
	_nav.reset()
	_detect_initial_scheme()
	_refresh_values()
	_update_visuals()
	call_deferred("_fit_panel")


func close() -> void:
	if not _open:
		return
	_open = false
	_listening = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 1.0
	_nav.reset()
	closed.emit()


func _build_rows() -> void:
	_rows.clear()
	if GameSettings != null:
		for entry in GameSettings.REMAPPABLE_ACTIONS:
			_rows.append(entry)
	_rows.append({&"action": RESET_ACTION, &"label": "Reset to defaults"})
	_rows.append({&"action": &"", &"label": "Back"})


func _process(delta: float) -> void:
	if not _open or _listening:
		return
	_nav.update(delta)
	var step := _nav.poll_step()
	if step.y != 0:
		_move_selection(step.y)


func _input(event: InputEvent) -> void:
	if not _open:
		return
	_update_scheme_from_event(event)

	if _listening:
		if _try_capture(event):
			get_viewport().set_input_as_handled()
		return

	if MenuInput.is_cancel(event):
		close()
		get_viewport().set_input_as_handled()
		return
	if MenuInput.is_confirm(event):
		_activate_selection()
		get_viewport().set_input_as_handled()


func handle_input(_event: InputEvent) -> bool:
	# Logic runs in _input; this only tells Options to treat the event as consumed.
	return _open


func _detect_initial_scheme() -> void:
	if GameSettings != null and GameSettings.has_method("is_gamepad_scheme"):
		_gamepad_scheme = bool(GameSettings.call("is_gamepad_scheme"))
		return
	_gamepad_scheme = not Input.get_connected_joypads().is_empty()
	for pad in Input.get_connected_joypads():
		if Input.is_joy_known(pad):
			_gamepad_scheme = true
			break


func _update_scheme_from_event(event: InputEvent) -> void:
	if GameSettings == null:
		return
	var changed := false
	if GameSettings.is_gamepad_event(event):
		if event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) < 0.55:
			return
		if not _gamepad_scheme:
			_gamepad_scheme = true
			changed = true
	elif GameSettings.is_keyboard_event(event) and event.is_pressed():
		if _gamepad_scheme:
			_gamepad_scheme = false
			changed = true
	if changed and not _listening:
		_refresh_values()
		_update_scheme_label()


## Store bindings the way project.godot does: physical key only, not pressed.
## A raw captured event keeps keycode + pressed=true, which then gets saved and
## makes the binding's label and matching depend on the capture session.
func _clean_key_event(event: InputEventKey) -> InputEventKey:
	var clean := InputEventKey.new()
	var code := event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	clean.physical_keycode = code
	return clean


func _try_capture(event: InputEvent) -> bool:
	if GameSettings == null:
		_listening = false
		_refresh_values()
		return true

	if MenuInput.is_cancel(event):
		_listening = false
		_refresh_values()
		_update_visuals()
		return true

	var usable: InputEvent = null
	if event is InputEventKey and event.pressed and not event.echo:
		usable = _clean_key_event(event as InputEventKey)
	elif event is InputEventMouseButton and event.pressed:
		usable = event
	elif event is InputEventJoypadButton and event.pressed:
		usable = event
	elif event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		if absf(motion.axis_value) >= 0.6:
			var captured := InputEventJoypadMotion.new()
			captured.axis = motion.axis
			captured.axis_value = 1.0 if motion.axis_value > 0.0 else -1.0
			usable = captured

	if usable == null:
		return false
	if _gamepad_scheme and not GameSettings.is_gamepad_event(usable):
		return true
	if not _gamepad_scheme and not GameSettings.is_keyboard_event(usable):
		return true

	var action: StringName = _rows[_index][&"action"]
	if action == &"" or action == RESET_ACTION:
		_listening = false
		return true
	GameSettings.rebind_action(action, usable, _gamepad_scheme)
	_listening = false
	_refresh_values()
	_update_visuals()
	return true


func _build_ui() -> void:
	if _built:
		return
	_built = true

	_dim = ColorRect.new()
	_dim.color = dim_color
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.gui_input.connect(_on_dim_gui_input)
	add_child(_dim)

	_shadow = ColorRect.new()
	_shadow.name = "Shadow"
	_shadow.color = shadow_color
	_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shadow)

	# Panel (not PanelContainer): keeps the size we assign instead of growing with content.
	_panel = Panel.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.clip_contents = true
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = panel_color
	panel_style.border_color = border_color
	panel_style.set_border_width_all(3)
	panel_style.set_corner_radius_all(2)
	panel_style.content_margin_left = 0.0
	panel_style.content_margin_right = 0.0
	panel_style.content_margin_top = 0.0
	panel_style.content_margin_bottom = 0.0
	_panel.add_theme_stylebox_override("panel", panel_style)
	add_child(_panel)

	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_margin.add_theme_constant_override("margin_left", _MARGIN_L)
	_margin.add_theme_constant_override("margin_right", _MARGIN_R)
	_margin.add_theme_constant_override("margin_top", _MARGIN_T)
	_margin.add_theme_constant_override("margin_bottom", _MARGIN_B)
	_panel.add_child(_margin)

	_root = VBoxContainer.new()
	_root.add_theme_constant_override("separation", _ROOT_SEP)
	_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_margin.add_child(_root)

	_title = Label.new()
	_title.text = "Controls"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_title_font(_title, font_size + 4)
	_root.add_child(_title)

	_scheme_label = Label.new()
	_scheme_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_font(_scheme_label, maxi(font_size - 4, 14))
	_root.add_child(_scheme_label)

	# Height is set explicitly in _fit_panel so we don't leave a blank hole.
	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_root.add_child(_scroll)

	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 2)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)

	_row_labels.clear()
	_value_labels.clear()
	_row_selectors_left.clear()
	_row_selectors_right.clear()
	_row_controls.clear()
	var selector_tex := load(SELECTOR_PATH) as Texture2D
	for i in _rows.size():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		var row_index := i
		row.gui_input.connect(func(event: InputEvent) -> void:
			_on_row_gui_input(row_index, event)
		)
		row.mouse_entered.connect(func() -> void:
			if _open and not _listening:
				_index = row_index
				_update_visuals()
		)
		_list.add_child(row)
		_row_controls.append(row)

		var selector_left := _make_selector(selector_tex, false)
		row.add_child(selector_left)
		_row_selectors_left.append(selector_left)

		var name_label := Label.new()
		name_label.text = str(_rows[i][&"label"])
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_apply_font(name_label, font_size)
		row.add_child(name_label)
		_row_labels.append(name_label)

		var value_label := Label.new()
		value_label.custom_minimum_size = Vector2(150.0, 0.0)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_apply_font(value_label, font_size)
		row.add_child(value_label)
		_value_labels.append(value_label)

		var selector_right := _make_selector(selector_tex, true)
		row.add_child(selector_right)
		_row_selectors_right.append(selector_right)

	_hint_label = Label.new()
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_font(_hint_label, maxi(font_size - 6, 13))
	_root.add_child(_hint_label)


func _make_selector(tex: Texture2D, flip: bool) -> TextureRect:
	var selector := TextureRect.new()
	selector.texture = tex
	selector.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	selector.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	selector.custom_minimum_size = Vector2(28.0, 28.0)
	selector.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	selector.mouse_filter = Control.MOUSE_FILTER_IGNORE
	selector.flip_h = flip
	selector.visible = false
	selector.modulate = Color(1, 1, 1, 0) # Keeps row width stable while hidden.
	return selector


func _apply_font(label: Label, point_size: int) -> void:
	if _menu_font != null:
		label.add_theme_font_override("font", _menu_font)
	label.add_theme_font_size_override("font_size", point_size)
	label.add_theme_color_override("font_color", text_color)


func _apply_title_font(label: Label, point_size: int) -> void:
	if _title_font != null:
		label.add_theme_font_override("font", _title_font)
	label.add_theme_font_size_override("font_size", point_size)
	label.add_theme_color_override("font_color", text_color)


func _fit_panel() -> void:
	if _panel == null or _list == null:
		return
	var view := get_viewport_rect().size
	if size.x > 1.0 and size.y > 1.0:
		view = size

	var screen_margin := 16.0
	var available_w := maxf(view.x - screen_margin * 2.0, 200.0)
	var available_h := maxf(view.y - screen_margin * 2.0, 160.0)
	var panel_w := minf(available_w, 520.0)

	var scale := clampf(available_h / 640.0, 0.7, 1.0)
	font_size = maxi(roundi(float(_base_font_size) * scale), 14)
	_apply_responsive_fonts()

	# Measure real row-list height, then shrink the panel around it.
	_list.reset_size()
	var list_h := _list.get_combined_minimum_size().y
	var title_h := _title.get_combined_minimum_size().y if _title != null else 0.0
	var scheme_h := _scheme_label.get_combined_minimum_size().y if _scheme_label != null else 0.0
	var hint_h := _hint_label.get_combined_minimum_size().y if _hint_label != null else 0.0
	var pad := float(_MARGIN_T + _MARGIN_B)
	var seps := float(_ROOT_SEP * 3) # title, scheme, scroll, hint → 3 gaps
	var chrome := title_h + scheme_h + hint_h + pad + seps
	var max_list_h := maxf(available_h - chrome, 80.0)
	var used_list_h := minf(list_h, max_list_h)
	_scroll.custom_minimum_size = Vector2(0.0, used_list_h)
	_scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	var panel_h := minf(chrome + used_list_h, available_h)
	_panel.size = Vector2(panel_w, panel_h)
	_panel.position = Vector2((view.x - panel_w) * 0.5, (view.y - panel_h) * 0.5)
	if _shadow != null:
		_shadow.size = _panel.size
		_shadow.position = _panel.position + Vector2(8.0, 10.0)
	_ensure_selection_visible()


func _apply_responsive_fonts() -> void:
	if _title != null:
		_apply_title_font(_title, font_size + 4)
	if _scheme_label != null:
		_apply_font(_scheme_label, maxi(font_size - 4, 14))
	for label in _row_labels:
		if label != null:
			_apply_font(label, font_size)
	for label in _value_labels:
		if label != null:
			_apply_font(label, font_size)
	if _hint_label != null:
		_apply_font(_hint_label, maxi(font_size - 6, 13))
	_update_visuals()


func _on_dim_gui_input(event: InputEvent) -> void:
	# Dim clicks do not close — Back only (web-safe, no Esc shortcut).
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed:
			accept_event()


func _on_row_gui_input(index: int, event: InputEvent) -> void:
	if not _open or _listening:
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
			_index = index
			_update_visuals()
			_activate_selection()
			accept_event()


func _move_selection(delta: int) -> void:
	if _rows.is_empty():
		return
	_index = wrapi(_index + delta, 0, _rows.size())
	_update_visuals()
	_ensure_selection_visible()


func _ensure_selection_visible() -> void:
	call_deferred("_ensure_selection_visible_deferred")


func _ensure_selection_visible_deferred() -> void:
	if _scroll == null or _index < 0 or _index >= _row_controls.size():
		return
	var row := _row_controls[_index]
	if row == null or not is_instance_valid(row):
		return
	_scroll.ensure_control_visible(row)


func _activate_selection() -> void:
	if _rows.is_empty():
		return
	var action: StringName = _rows[_index][&"action"]
	if action == &"":
		close()
		return
	if action == RESET_ACTION:
		if GameSettings != null and GameSettings.has_method("reset_bindings_to_defaults"):
			GameSettings.call("reset_bindings_to_defaults")
		_refresh_values()
		_update_visuals()
		return
	_listening = true
	_refresh_values()
	_update_visuals()


func _refresh_values() -> void:
	_update_scheme_label()
	if _hint_label != null:
		if _listening:
			_hint_label.text = "Press a new %s binding… (B to cancel)" % ("gamepad" if _gamepad_scheme else "keyboard/mouse")
		elif _index >= 0 and _index < _rows.size() and _rows[_index][&"action"] == RESET_ACTION:
			_hint_label.text = "Confirm to restore the default bindings."
		else:
			_hint_label.text = "Confirm to rebind. Device view switches automatically."
	for i in _rows.size():
		if i >= _value_labels.size() or _value_labels[i] == null:
			continue
		var action: StringName = _rows[i][&"action"]
		if action == &"":
			_value_labels[i].text = ""
		elif action == RESET_ACTION:
			_value_labels[i].text = "Press Confirm"
		elif _listening and i == _index:
			_value_labels[i].text = "…"
		elif GameSettings != null:
			_value_labels[i].text = GameSettings.binding_label(action, _gamepad_scheme)
		else:
			_value_labels[i].text = "—"


func _update_scheme_label() -> void:
	if _scheme_label == null:
		return
	_scheme_label.text = "Showing: Gamepad" if _gamepad_scheme else "Showing: Keyboard / Mouse"


func _update_visuals() -> void:
	for i in _row_labels.size():
		var selected := i == _index
		var color := text_color if selected else Color(text_color, 0.55)
		if _listening and selected:
			color = Color(1.0, 0.85, 0.45, 1.0)
		_row_labels[i].add_theme_color_override("font_color", color)
		if i < _value_labels.size() and _value_labels[i] != null:
			_value_labels[i].add_theme_color_override("font_color", color)
		var sel_mod := Color.WHITE if selected else Color(1, 1, 1, 0)
		if i < _row_selectors_left.size():
			_row_selectors_left[i].modulate = sel_mod
			_row_selectors_left[i].visible = true
		if i < _row_selectors_right.size():
			_row_selectors_right[i].modulate = sel_mod
			_row_selectors_right[i].visible = true
