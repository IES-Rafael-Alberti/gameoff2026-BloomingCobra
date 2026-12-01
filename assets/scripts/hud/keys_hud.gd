extends CanvasLayer

## Bottom-right key indicator: each collected memory key appears as an icon.
## Sheet: three 131x129 frames side by side (llaves_HUD.png).

const CELL := Vector2i(131, 129)

@export var sheet: Texture2D
## Memory ids shown by the HUD, in sheet frame order (0, 1, 2).
@export var memory_ids: PackedStringArray = PackedStringArray(["2", "6", "25"])
@export var key_scale: float = 0.45
## Gap from the bottom/right screen edges, in pixels.
@export var screen_margin: Vector2 = Vector2(24.0, 20.0)
## Horizontal gap between collected keys, in pixels.
@export var key_spacing: int = 4
@export var pop_duration: float = 0.3

var _row: HBoxContainer
var _icons: Array[TextureRect] = []
var _icon_size: Vector2 = Vector2.ZERO


func _ready() -> void:
	layer = 60
	_build_icons()
	_refresh(true)
	_layout_icons()


func _process(_delta: float) -> void:
	_refresh(false)


func _build_icons() -> void:
	_icon_size = Vector2(CELL) * key_scale
	_row = HBoxContainer.new()
	_row.name = "Keys"
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.alignment = BoxContainer.ALIGNMENT_END
	_row.add_theme_constant_override("separation", key_spacing)
	add_child(_row)
	# Bottom-right anchor: the row shrinks to its content and grows up/left.
	_row.anchor_left = 1.0
	_row.anchor_top = 1.0
	_row.anchor_right = 1.0
	_row.anchor_bottom = 1.0
	_row.offset_left = -screen_margin.x
	_row.offset_top = -screen_margin.y
	_row.offset_right = -screen_margin.x
	_row.offset_bottom = -screen_margin.y
	_row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_row.grow_vertical = Control.GROW_DIRECTION_BEGIN

	for i in memory_ids.size():
		var icon := TextureRect.new()
		icon.name = "Key%d" % (i + 1)
		icon.texture = _make_frame(i)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.custom_minimum_size = _icon_size
		icon.size = _icon_size
		icon.pivot_offset = _icon_size * 0.5
		icon.visible = false
		_row.add_child(icon)
		_icons.append(icon)


func _make_frame(index: int) -> AtlasTexture:
	if sheet == null:
		return null
	var frame := AtlasTexture.new()
	frame.atlas = sheet
	frame.region = Rect2(index * CELL.x, 0, CELL.x, CELL.y)
	return frame


func _refresh(instant: bool) -> void:
	var changed := false
	for i in _icons.size():
		var icon := _icons[i]
		var collected := false
		if RunState != null and i < memory_ids.size():
			collected = RunState.has_collected_memory(StringName(memory_ids[i]))
		if icon.visible == collected:
			continue
		icon.visible = collected
		changed = true
		if not collected:
			continue
		if instant:
			_reset_icon_visual(icon)
		else:
			_pop_icon(icon)
	if changed:
		_layout_icons()


func _layout_icons() -> void:
	if _row == null:
		return
	# Re-apply the fixed size; the HBox must not stretch the icons.
	for icon in _icons:
		icon.custom_minimum_size = _icon_size
		icon.size = _icon_size
		icon.pivot_offset = _icon_size * 0.5


func _reset_icon_visual(icon: TextureRect) -> void:
	icon.modulate.a = 1.0
	icon.scale = Vector2.ONE


func _pop_icon(icon: TextureRect) -> void:
	_reset_icon_visual(icon)
	icon.modulate.a = 0.0
	icon.scale = Vector2(0.55, 0.55)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(icon, "scale", Vector2.ONE, pop_duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(icon, "modulate:a", 1.0, pop_duration * 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
