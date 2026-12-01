extends Control

## Ending credits. The EndingMusic autoload keeps Track 3 playing through this
## scene; on exit we fade to the main menu, which stops the track.

const MAIN_MENU_SCENE := "res://assets/scenes/HUD/main_menu.tscn"

const TITLE_FONT := preload("res://assets/fonts/MagicalNeverlandRegular-JpRZ7.ttf")
const BOLD_FONT := preload("res://assets/fonts/Poppins-SemiBold.ttf")
const BODY_FONT := preload("res://assets/fonts/Poppins-Regular.ttf")

const TEXT_COLOR := Color(0.96, 0.92, 0.86)
const ACCENT_COLOR := Color(0.88, 0.78, 0.58)
const MUTED_COLOR := Color(0.70, 0.73, 0.82)
const VEIL_COLOR := Color(0.02, 0.02, 0.05)

const fade_seconds := 0.7
const intro_hold_seconds := 1.6
const scroll_seconds := 42.0
const outro_hold_seconds := 3.2

const title := "DREAMSHIFTER"
const studio := "A game by Blooming Cobra Studio"
const event_line := "Made for Game Off 2026"
const final_line := "Thank you for playing."

@export var logo_texture: Texture2D = preload("res://assets/sprittesheets/HUD/definitivo/blooming_cobra_logo_grande.png")
const logo_width := 340.0

const art: PackedStringArray = ["Lead artist: Hugo Marín 'Hirileo' \nArtist: Yon Rincón 'Perenene'\nSecondary Artist: Clares Parro 'Palizarobot'"]
const programming: PackedStringArray = ["Lead Programmer: 'Carame05'\nProgrammer: Clares Parro 'Palizarobot'"]
const production: PackedStringArray = ["Production lead: Clares Parro 'Palizarobot'"]
const game_design: PackedStringArray = ["Lead Designer: Yon Rincón 'Perenne' \nDesigner: Clares Parro 'Palizarobot'"]
const audio: PackedStringArray = ["Audio: Clares Parro 'Palizarobot'"]
const marketing: PackedStringArray = ["Marketing: Hugo Marín 'Hirileo'"]
const special_thanks: PackedStringArray = [
	"Nihilex (Audio packs)",
	"Aervi (Music loops)",
	"Dohsk (Audio packs)",
	"Alkakrab (Music loops)"	
]

@onready var _motes: Control = $Motes
@onready var _content: VBoxContainer = $ScrollArea/Content
@onready var _veil: ColorRect = $Veil

var _scroll_tween: Tween
var _scroll_start_y: float = 0.0
var _scroll_started: bool = false
var _logo: TextureRect
var _can_skip: bool = false
var _exit_started: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply_width(_credit_width())
	_build_motes()
	_build_content()
	_apply_width(_credit_width())
	_place_content_below_screen()
	resized.connect(_on_resized)

	_veil.color = Color(VEIL_COLOR.r, VEIL_COLOR.g, VEIL_COLOR.b, 1.0)

	await _fade_veil(0.0, fade_seconds)
	if not is_inside_tree() or _exit_started:
		return

	if intro_hold_seconds > 0.0:
		await get_tree().create_timer(intro_hold_seconds).timeout
	if not is_inside_tree() or _exit_started:
		return

	_can_skip = true
	await _scroll_credits()
	if not is_inside_tree() or _exit_started:
		return

	if outro_hold_seconds > 0.0:
		await get_tree().create_timer(outro_hold_seconds).timeout
	if not is_inside_tree() or _exit_started:
		return

	await _begin_exit()


func _credit_width() -> float:
	return minf(get_viewport_rect().size.x * 0.78, 960.0)


func _place_content_below_screen() -> void:
	_scroll_start_y = get_viewport_rect().size.y + 40.0
	_content.position.y = _scroll_start_y


func _on_resized() -> void:
	_apply_width(_credit_width())
	if not _scroll_started:
		_place_content_below_screen()

func _build_motes() -> void:
	var view := get_viewport_rect().size
	var rng := RandomNumberGenerator.new()
	rng.randomize()

	for i in range(28):
		var mote := ColorRect.new()
		var mote_size := rng.randf_range(2.0, 4.0)
		mote.size = Vector2(mote_size, mote_size)
		mote.position = Vector2(rng.randf_range(0.0, view.x), rng.randf_range(0.0, view.y))
		mote.color = Color(1.0, 0.93, 0.78, rng.randf_range(0.12, 0.42))
		mote.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_motes.add_child(mote)

		var tween := create_tween()
		tween.set_loops()
		tween.set_trans(Tween.TRANS_LINEAR)
		tween.tween_property(mote, "position:y", -10.0, rng.randf_range(9.0, 19.0))


func _build_content() -> void:
	_add_label(title.to_upper(), TITLE_FONT, 72, TEXT_COLOR, 8)
	_add_label(studio, BOLD_FONT, 20, ACCENT_COLOR)
	_add_label(event_line, BODY_FONT, 16, MUTED_COLOR)
	_add_spacer(22.0)

	_add_section("Art", art)
	_add_section("Programming", programming)
	_add_section("Production", production)
	_add_section("Game Design", game_design)
	_add_section("Audio", audio)
	_add_section("Marketing", marketing)

	_add_spacer(18.0)
	_add_section("Special Thanks", special_thanks)

	_add_spacer(44.0)
	_add_label(final_line, TITLE_FONT, 34, TEXT_COLOR, 4)
	_add_spacer(26.0)
	_add_logo()


func _add_section(heading: String, entries: PackedStringArray) -> void:
	_add_spacer(12.0)
	_add_label(heading.to_upper(), BOLD_FONT, 26, ACCENT_COLOR, 4)
	_add_spacer(4.0)
	for entry in entries:
		var entry_name := entry.strip_edges()
		if entry_name.is_empty():
			continue
		_add_label(entry_name, BODY_FONT, 21, TEXT_COLOR)


func _add_label(text: String, font: Font, font_size: int, color: Color, outline: int = 0) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if outline > 0:
		label.add_theme_constant_override("outline_size", outline)
		label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.55))
	_content.add_child(label)
	return label


func _add_spacer(height: float) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, height)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(spacer)


func _add_logo() -> void:
	if logo_texture == null:
		return
	var source_size := logo_texture.get_size()
	if source_size.x <= 0.0 or source_size.y <= 0.0:
		return
	var width := minf(logo_width, _credit_width() * 0.7)
	var height := width * source_size.y / source_size.x

	_logo = TextureRect.new()
	_logo.texture = logo_texture
	_logo.custom_minimum_size = Vector2(width, height)
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo.modulate = Color(1.0, 1.0, 1.0, 0.96)
	_content.add_child(_logo)


func _apply_width(width: float) -> void:
	_content.custom_minimum_size.x = width
	_content.position.x = (get_viewport_rect().size.x - width) * 0.5
	for child in _content.get_children():
		if child is Label:
			(child as Label).custom_minimum_size.x = width
		elif child is ColorRect:
			(child as ColorRect).custom_minimum_size.x = width * 0.45
		elif child is TextureRect and child == _logo and logo_texture != null:
			var source_size := logo_texture.get_size()
			if source_size.x > 0.0 and source_size.y > 0.0:
				var logo_w := minf(logo_width, width * 0.7)
				(child as TextureRect).custom_minimum_size = Vector2(logo_w, logo_w * source_size.y / source_size.x)


func _scroll_credits() -> void:
	_scroll_started = true
	var view := get_viewport_rect().size
	var content_height := _content.get_combined_minimum_size().y
	_place_content_below_screen()
	var start_y := _scroll_start_y
	var anchor_y := content_height
	if _logo != null and is_instance_valid(_logo):
		anchor_y = _logo.position.y + _logo.size.y * 0.5
	var end_y := view.y * 0.5 - anchor_y
	if end_y >= start_y:
		end_y = start_y - maxf(content_height, view.y) * 0.5

	_content.position.y = start_y
	_scroll_tween = create_tween()
	_scroll_tween.set_trans(Tween.TRANS_LINEAR)
	_scroll_tween.tween_property(_content, "position:y", end_y, maxf(scroll_seconds, 0.1))
	await _scroll_tween.finished


func _fade_veil(target_alpha: float, duration: float) -> void:
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_veil, "color:a", target_alpha, maxf(duration, 0.01))
	await tween.finished


func _unhandled_input(event: InputEvent) -> void:
	if not _can_skip or _exit_started:
		return
	if _is_press(event):
		_can_skip = false
		_begin_exit()


func _is_press(event: InputEvent) -> bool:
	if event is InputEventKey:
		var key := event as InputEventKey
		return key.pressed and not key.echo
	if event is InputEventJoypadButton:
		return (event as InputEventJoypadButton).pressed
	if event is InputEventMouseButton:
		return (event as InputEventMouseButton).pressed
	if event is InputEventJoypadMotion:
		return absf((event as InputEventJoypadMotion).axis_value) >= 0.7
	return false


func _begin_exit() -> void:
	if _exit_started:
		return
	_exit_started = true
	_can_skip = false
	if _scroll_tween != null and _scroll_tween.is_valid():
		_scroll_tween.kill()
	if EndingMusic != null and EndingMusic.has_method("stop_ending"):
		EndingMusic.call("stop_ending")

	await _fade_veil(1.0, fade_seconds)
	if not is_inside_tree():
		return

	if SceneTransition != null and SceneTransition.has_method("change_to"):
		SceneTransition.change_to(MAIN_MENU_SCENE, false)
	else:
		get_tree().change_scene_to_file(MAIN_MENU_SCENE)
