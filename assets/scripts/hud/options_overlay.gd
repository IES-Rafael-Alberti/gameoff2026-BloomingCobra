extends Control

## Shared Volume / Display / Camera / Controls. Close only via Back (no Esc — web-safe).

signal closed

## Ornamental font is kept for the heading and the category labels (left column).
const FONT_PATH := "res://assets/fonts/MagicalNeverlandRegular-JpRZ7.ttf"
## Values and tooltip use the same font as the Controls menu.
const BODY_FONT_PATH := "res://assets/fonts/Poppins-SemiBold.ttf"
const SELECTOR_PATH := "res://assets/sprittesheets/HUD/definitivo/Seleccionador.png"
const MenuNavGate := preload("res://assets/scripts/hud/menu_nav_gate.gd")
const ControlsOverlay := preload("res://assets/scripts/hud/controls_overlay.gd")
const OPTIONS_ROWS: PackedStringArray = ["Volume", "Display", "Camera", "Controls", "Back"]
const VOLUME_STEP := 0.05

@export var font_size: int = 28
@export var text_color: Color = Color(0.96, 0.92, 0.86, 1.0)
## Same paper-note palette as confirm_overlay.gd.
@export var dim_color: Color = Color(0.04, 0.03, 0.05, 0.55)
@export var panel_color: Color = Color(0.12, 0.10, 0.14, 1.0)
@export var border_color: Color = Color(0.55, 0.48, 0.40, 0.85)
@export var shadow_color: Color = Color(0.02, 0.01, 0.03, 0.55)

var _open: bool = false
var _index: int = 0
var _menu_font: Font
var _body_font: Font
var _dim: ColorRect
var _shadow: ColorRect
var _panel: PanelContainer
var _root: VBoxContainer
var _title: Label
var _row_labels: Array[Label] = []
var _value_labels: Array[Label] = []
var _row_selectors_left: Array[TextureRect] = []
var _row_selectors_right: Array[TextureRect] = []
var _volume_slider: HSlider
var _desc_label: Label
var _built: bool = false
var _nav := MenuNavGate.new()
var _controls: Control
var _base_font_size: int = 28


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_base_font_size = font_size
	_menu_font = load(FONT_PATH) as Font
	_body_font = load(BODY_FONT_PATH) as Font
	_build_ui()
	resized.connect(_fit_panel)
	_fit_panel()


func is_open() -> bool:
	return _open


func open() -> void:
	if not _built:
		_build_ui()
	_open = true
	_index = 0
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	modulate.a = 0.0
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "modulate:a", 1.0, 0.45)
	_nav.reset()
	_refresh_values()
	_update_visuals()
	call_deferred("_fit_panel")


func close() -> void:
	if not _open:
		return
	if _controls != null and _controls.has_method("is_open") and bool(_controls.call("is_open")):
		_controls.call("close")
	_open = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 1.0
	_nav.reset()
	closed.emit()


func _process(delta: float) -> void:
	if not _open:
		return
	if _is_controls_open():
		return
	_nav.update(delta)
	var step := _nav.poll_step()
	if step.y != 0:
		_move_selection(step.y)
	elif step.x != 0:
		_adjust_value(step.x)


func handle_input(event: InputEvent) -> bool:
	if not _open:
		return false

	if _is_controls_open():
		if _controls.has_method("handle_input"):
			return bool(_controls.call("handle_input", event))
		return true

	# Esc stays unbound for web; gamepad B (ui_cancel) acts as Back.
	if event.is_action_pressed("ui_cancel") and event is InputEventJoypadButton:
		close()
		return true
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_select"):
		_activate_selection()
		return true
	# Directional nav is polled in _process (stick repeat gate).
	if (
		event.is_action_pressed("ui_up")
		or event.is_action_pressed("ui_down")
		or event.is_action_pressed("ui_left")
		or event.is_action_pressed("ui_right")
		or event.is_action_pressed("move_up")
		or event.is_action_pressed("move_down")
		or event.is_action_pressed("move_left")
		or event.is_action_pressed("move_right")
	):
		return true
	return false


func _is_controls_open() -> bool:
	return _controls != null and _controls.has_method("is_open") and bool(_controls.call("is_open"))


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

	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = panel_color
	panel_style.border_color = border_color
	panel_style.set_border_width_all(3)
	panel_style.set_corner_radius_all(2)
	panel_style.content_margin_left = 40.0
	panel_style.content_margin_right = 40.0
	panel_style.content_margin_top = 32.0
	panel_style.content_margin_bottom = 32.0
	_panel.add_theme_stylebox_override("panel", panel_style)
	add_child(_panel)

	_root = VBoxContainer.new()
	_root.name = "Root"
	_root.add_theme_constant_override("separation", 12)
	_panel.add_child(_root)

	_title = Label.new()
	_title.text = "Options"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_font(_title, font_size + 6)
	_root.add_child(_title)

	_row_labels.clear()
	_value_labels.clear()
	_row_selectors_left.clear()
	_row_selectors_right.clear()
	var selector_tex := load(SELECTOR_PATH) as Texture2D

	for i in OPTIONS_ROWS.size():
		var row_name := OPTIONS_ROWS[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		var row_index := i
		row.gui_input.connect(func(event: InputEvent) -> void:
			_on_row_gui_input(row_index, event)
		)
		row.mouse_entered.connect(func() -> void:
			if _open and not _is_controls_open():
				_index = row_index
				_update_visuals()
		)
		_root.add_child(row)

		var selector_left := _make_selector(selector_tex, false)
		row.add_child(selector_left)
		_row_selectors_left.append(selector_left)

		var name_label := Label.new()
		name_label.text = row_name
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_apply_font(name_label, font_size)
		row.add_child(name_label)
		_row_labels.append(name_label)

		if row_name == "Volume":
			_volume_slider = HSlider.new()
			_volume_slider.min_value = 0.0
			_volume_slider.max_value = 1.0
			_volume_slider.step = VOLUME_STEP
			_volume_slider.custom_minimum_size = Vector2(160.0, 24.0)
			_volume_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_volume_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_volume_slider.focus_mode = Control.FOCUS_NONE
			_volume_slider.value_changed.connect(_on_volume_slider_changed)
			row.add_child(_volume_slider)

			var value_label := Label.new()
			value_label.custom_minimum_size = Vector2(56.0, 0.0)
			value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_apply_body_font(value_label, font_size)
			row.add_child(value_label)
			_value_labels.append(value_label)
		elif row_name == "Display" or row_name == "Camera":
			var value_label := Label.new()
			value_label.custom_minimum_size = Vector2(160.0, 0.0)
			value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_apply_body_font(value_label, font_size)
			row.add_child(value_label)
			_value_labels.append(value_label)
		else:
			var spacer := Control.new()
			spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(spacer)
			_value_labels.append(null)

		var selector_right := _make_selector(selector_tex, true)
		row.add_child(selector_right)
		_row_selectors_right.append(selector_right)

	_desc_label = Label.new()
	_desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_body_font(_desc_label, maxi(font_size - 8, 14))
	_root.add_child(_desc_label)

	_controls = Control.new()
	_controls.set_script(ControlsOverlay)
	_controls.name = "ControlsOverlay"
	add_child(_controls)
	if _controls.has_signal("closed"):
		_controls.closed.connect(_on_controls_closed)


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
	_apply_font_size_and_color(label, point_size)


func _apply_body_font(label: Label, point_size: int) -> void:
	if _body_font != null:
		label.add_theme_font_override("font", _body_font)
	_apply_font_size_and_color(label, point_size)


func _apply_font_size_and_color(label: Label, point_size: int) -> void:
	label.add_theme_font_size_override("font_size", point_size)
	label.add_theme_color_override("font_color", text_color)


func _fit_panel() -> void:
	if _panel == null or _root == null:
		return
	var view := size
	if view.x <= 1.0 or view.y <= 1.0:
		view = get_viewport_rect().size

	var margin := 20.0
	var available_w := maxf(view.x - margin * 2.0, 200.0)
	var available_h := maxf(view.y - margin * 2.0, 160.0)
	var panel_w := minf(available_w, 520.0)

	# Shrink type on short screens so all rows fit without scrolling.
	var scale := clampf(available_h / 520.0, 0.65, 1.0)
	font_size = maxi(roundi(float(_base_font_size) * scale), 16)
	_apply_responsive_fonts()

	# Width first so wrapped description measures correctly.
	_panel.size = Vector2(panel_w, 1.0)
	_root.reset_size()
	var natural := _panel.get_combined_minimum_size()
	# If still too tall, keep reducing font until it fits (or hit the floor).
	while natural.y > available_h and font_size > 14:
		font_size -= 1
		_apply_responsive_fonts()
		_panel.size = Vector2(panel_w, 1.0)
		_root.reset_size()
		natural = _panel.get_combined_minimum_size()

	var panel_h := minf(natural.y, available_h)
	_panel.size = Vector2(panel_w, panel_h)
	_panel.position = Vector2((view.x - panel_w) * 0.5, (view.y - panel_h) * 0.5)
	if _shadow != null:
		_shadow.size = _panel.size
		_shadow.position = _panel.position + Vector2(8.0, 10.0)


func _on_dim_gui_input(event: InputEvent) -> void:
	# Dim clicks do not close — Back only (web-safe, no Esc shortcut).
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed:
			accept_event()


func _on_row_gui_input(index: int, event: InputEvent) -> void:
	if not _open or _is_controls_open():
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
			_index = index
			_update_visuals()
			_activate_selection()
			accept_event()


func _move_selection(delta: int) -> void:
	_index = wrapi(_index + delta, 0, OPTIONS_ROWS.size())
	_update_visuals()


func _activate_selection() -> void:
	match OPTIONS_ROWS[_index]:
		"Display", "Camera":
			_adjust_value(1)
		"Controls":
			_open_controls()
		"Back":
			close()
		_:
			pass


func _open_controls() -> void:
	if _controls != null and _controls.has_method("open"):
		_controls.call("open")
	_update_visuals()


func _on_controls_closed() -> void:
	_nav.reset()
	_update_visuals()


func _adjust_value(direction: int) -> void:
	match OPTIONS_ROWS[_index]:
		"Volume":
			if GameSettings != null:
				GameSettings.adjust_master_volume(float(direction) * VOLUME_STEP)
			_refresh_values()
		"Display":
			if GameSettings != null:
				GameSettings.cycle_display_mode(direction)
			_refresh_values()
		"Camera":
			if GameSettings != null:
				GameSettings.cycle_camera_mode(direction)
			_refresh_values()
		_:
			pass


func _on_volume_slider_changed(value: float) -> void:
	if not _open:
		return
	if GameSettings != null:
		GameSettings.set_master_volume(value)
	_refresh_values(false)


func _refresh_values(sync_slider: bool = true) -> void:
	if GameSettings == null:
		return
	if _volume_slider != null and sync_slider:
		_volume_slider.set_value_no_signal(GameSettings.master_volume)
	if _value_labels.size() > 0 and _value_labels[0] != null:
		_value_labels[0].text = "%d%%" % roundi(GameSettings.master_volume * 100.0)
	if _value_labels.size() > 1 and _value_labels[1] != null:
		_value_labels[1].text = GameSettings.display_mode_label()
	if _value_labels.size() > 2 and _value_labels[2] != null:
		_value_labels[2].text = GameSettings.camera_mode_label()
	_update_description()


func _update_description() -> void:
	if _desc_label == null or GameSettings == null:
		return
	match OPTIONS_ROWS[_index]:
		"Camera":
			_desc_label.text = GameSettings.camera_mode_description()
		"Controls":
			_desc_label.text = "Remap keyboard or gamepad bindings."
		"Display":
			_desc_label.text = "Windowed, borderless, or exclusive fullscreen."
		"Volume":
			_desc_label.text = "Master volume."
		_:
			_desc_label.text = ""


func _apply_responsive_fonts() -> void:
	if _title != null:
		_apply_font(_title, font_size + 6)
	for label in _row_labels:
		if label != null:
			_apply_font(label, font_size)
	for label in _value_labels:
		if label != null:
			_apply_body_font(label, font_size)
	if _desc_label != null:
		_apply_body_font(_desc_label, maxi(font_size - 8, 14))
	_update_visuals()


func _update_visuals() -> void:
	var controls_open := _is_controls_open()
	if _panel != null:
		_panel.visible = not controls_open
	if _shadow != null:
		_shadow.visible = not controls_open
	if _dim != null:
		_dim.visible = not controls_open
	for i in _row_labels.size():
		var selected := (not controls_open) and i == _index
		var color := text_color if selected else Color(text_color, 0.55)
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
	_update_description()
