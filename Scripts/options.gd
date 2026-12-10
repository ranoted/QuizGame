extends Control

const MENU_SCENE := "res://Scenes/Menu/MainMenu.tscn"

const COLOR_ON := Color("#1E88E5")
const COLOR_OFF := Color("#2A3B4A")
const COLOR_OFF_HOVER := Color("#364B5D")

@onready var music_slider: HSlider = %MusicSlider
@onready var music_value: Label = %MusicValue
@onready var sfx_slider: HSlider = %SfxSlider
@onready var sfx_value: Label = %SfxValue
@onready var screen_row: HBoxContainer = %ScreenRow
@onready var explain_row: HBoxContainer = %ExplainRow
@onready var back_button: Button = %BackButton
@onready var reset_button: Button = %ResetButton

const SCREEN_VALUES := [false, true]
const EXPLAIN_VALUES := [true, false]


func _ready() -> void:
	GameSettings.ensure_loaded()

	# Fondo animado encima del fondo plano
	add_child(BackgroundFX.new())
	move_child(get_child(get_child_count() - 1), 1)

	_style_slider(music_slider)
	_style_slider(sfx_slider)

	_build_choice_row(screen_row, ["Ventana", "Pantalla completa"], SCREEN_VALUES, _on_screen_changed)
	_build_choice_row(explain_row, ["Mostrar", "Ocultar"], EXPLAIN_VALUES, _on_explain_changed)
	_refresh_from_settings()

	music_slider.value_changed.connect(_on_music_changed)
	music_slider.drag_ended.connect(_on_drag_ended)
	sfx_slider.value_changed.connect(_on_sfx_changed)
	sfx_slider.drag_ended.connect(_on_sfx_drag_ended)
	back_button.pressed.connect(_go_to_menu)
	reset_button.pressed.connect(_on_reset_pressed)

	UIFX.setup_buttons(self)
	UIFX.fade_in($CenterContainer, 0.4)


## Muestra en pantalla los valores guardados en GameSettings.
func _refresh_from_settings() -> void:
	music_slider.set_value_no_signal(GameSettings.music_volume * 100.0)
	sfx_slider.set_value_no_signal(GameSettings.sfx_volume * 100.0)
	music_value.text = "%d %%" % roundi(GameSettings.music_volume * 100.0)
	sfx_value.text = "%d %%" % roundi(GameSettings.sfx_volume * 100.0)
	_select_choice(screen_row, SCREEN_VALUES.find(GameSettings.fullscreen))
	_select_choice(explain_row, EXPLAIN_VALUES.find(GameSettings.show_explanations))


# ---------- Eventos ----------

func _on_music_changed(value: float) -> void:
	GameSettings.music_volume = value / 100.0
	music_value.text = "%d %%" % roundi(value)
	Audio.apply_volumes()


func _on_sfx_changed(value: float) -> void:
	GameSettings.sfx_volume = value / 100.0
	sfx_value.text = "%d %%" % roundi(value)
	Audio.apply_volumes()


func _on_drag_ended(_value_changed: bool) -> void:
	GameSettings.save()


func _on_sfx_drag_ended(_value_changed: bool) -> void:
	GameSettings.save()
	Audio.play_sfx("correct")  # para oír el volumen de los efectos


func _on_screen_changed(value) -> void:
	GameSettings.set_fullscreen(bool(value))
	GameSettings.save()


func _on_explain_changed(value) -> void:
	GameSettings.show_explanations = bool(value)
	GameSettings.save()


func _on_reset_pressed() -> void:
	GameSettings.reset_defaults()
	Audio.apply_volumes()
	_refresh_from_settings()


func _go_to_menu() -> void:
	GameSettings.save()
	Audio.play_sfx("click")
	UIFX.change_scene(get_tree(), MENU_SCENE)


# ---------- Construcción de la interfaz ----------

func _build_choice_row(row: HBoxContainer, labels: Array, values: Array, on_change: Callable) -> void:
	for i in labels.size():
		var b := Button.new()
		b.text = str(labels[i])
		b.custom_minimum_size = Vector2(0, 56)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 24)
		b.pressed.connect(func():
			_select_choice(row, i)
			on_change.call(values[i])
		)
		row.add_child(b)


func _select_choice(row: HBoxContainer, index: int) -> void:
	for i in row.get_child_count():
		_style_choice(row.get_child(i) as Button, i == index)


func _style_choice(b: Button, selected: bool) -> void:
	UIFX.paint_button(b, COLOR_ON if selected else COLOR_OFF)


func _flat(color: Color, margin_v: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = margin_v
	sb.content_margin_bottom = margin_v
	return sb


func _style_slider(s: HSlider) -> void:
	var track := _flat(COLOR_OFF, 6)
	var fill := _flat(COLOR_ON, 6)
	var fill_hover := _flat(COLOR_ON.lightened(0.15), 6)
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill_hover)

	var knob := _circle_texture(30, Color.WHITE)
	s.add_theme_icon_override("grabber", knob)
	s.add_theme_icon_override("grabber_highlight", knob)
	s.add_theme_icon_override("grabber_disabled", knob)


func _circle_texture(size: int, color: Color) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(size, size) / 2.0 - Vector2(0.5, 0.5)
	var radius := size / 2.0 - 1.0
	for y in size:
		for x in size:
			var d := Vector2(x, y).distance_to(center)
			var a := clampf(radius - d + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, Color(color.r, color.g, color.b, a))
	return ImageTexture.create_from_image(img)
