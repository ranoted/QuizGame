extends Control
## Configuración de una partida de Pasapalabra.

const PICKER_SCENE := "res://Scenes/Game/GamePicker.tscn"
const GAME_SCENE := "res://Scenes/Pasapalabra/PasapalabraGame.tscn"
const CONSOLE_SCENE := "res://Scenes/Pasapalabra/PasapalabraConsole.tscn"

const COLOR_ON := Color("#1E88E5")
const COLOR_OFF := Color("#2A3B4A")
const COLOR_INPUT := Color("#101820")

const MIN_PLAYERS := 1
const MAX_PLAYERS := 4

var name_edits: Array = []

var time_per_rosco: int = 120
var penalty: bool = false
var show_letter_hint: bool = true
var allow_pass: bool = true
var presenter: bool = false
var player_count: int = 2

var summary_label: Label
var start_button: Button
var back_button: Button

func _ready() -> void:
	BackgroundFX.add_to(self)
	_build_ui()
	_select_default_topics()
	_refresh_summary()

	UIFX.setup_buttons(self)
	UIFX.paint_button(start_button, Color("#8E24AA"))
	UIFX.paint_button(back_button, Color("#546E7A"))
	UIFX.fade_in($Margin, 0.4)

func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.name = "Margin"
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	margin.add_child(center)

	var content := VBoxContainer.new()
	content.custom_minimum_size = Vector2(1200, 0)
	content.add_theme_constant_override("separation", 14)
	center.add_child(content)

	var title := Label.new()
	title.text = "Pasapalabra"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 56)
	title.add_theme_color_override("font_color", Color("#E1BEE7"))
	title.add_theme_color_override("font_outline_color", Color("#4A148C"))
	title.add_theme_constant_override("outline_size", 10)
	content.add_child(title)

	var main_row := HBoxContainer.new()
	main_row.add_theme_constant_override("separation", 24)
	content.add_child(main_row)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(700, 0)
	left.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	left.add_theme_constant_override("separation", 16)
	main_row.add_child(left)

	left.add_child(_build_rules_panel())
	main_row.add_child(_build_players_panel())

	summary_label = Label.new()
	summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary_label.add_theme_font_size_override("font_size", 26)
	summary_label.custom_minimum_size = Vector2(0, 68)
	content.add_child(summary_label)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 16)
	content.add_child(buttons)

	back_button = Button.new()
	back_button.text = "← Atrás"
	back_button.custom_minimum_size = Vector2(220, 70)
	back_button.pressed.connect(_go_to.bind(PICKER_SCENE))
	buttons.add_child(back_button)

	start_button = Button.new()
	start_button.text = "Comenzar Pasapalabra"
	start_button.custom_minimum_size = Vector2(0, 70)
	start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_button.pressed.connect(_on_start_pressed)
	buttons.add_child(start_button)

func _build_rules_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 8)
	panel.add_child(grid)

	_choice_row(grid, "Tiempo por rosco", ["Sin límite", "60 s", "90 s", "120 s", "180 s"], [0, 60, 90, 120, 180], 3, _on_time_changed)
	_choice_row(grid, "Al fallar", ["No resta", "Resta 1 punto"], [false, true], 0, _on_penalty_changed)
	_choice_row(grid, "Mostrar letra", ["Sí", "No"], [true, false], 0, _on_letter_hint_changed)
	_choice_row(grid, "Permitir 'Pasapalabra'", ["Sí", "No"], [true, false], 0, _on_pass_changed)
	_choice_row(grid, "Presentación", ["Normal", "Presentador"], [false, true], 0, _on_presenter_changed)
	return panel

func _build_players_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(450, 0)
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	var title := Label.new()
	title.text = "Jugadores"
	title.add_theme_font_size_override("font_size", 32)
	box.add_child(title)

	var count_label := Label.new()
	count_label.text = "Cantidad de jugadores"
	count_label.modulate.a = 0.85
	count_label.add_theme_font_size_override("font_size", 24)
	box.add_child(count_label)

	var count_row := HBoxContainer.new()
	count_row.add_theme_constant_override("separation", 8)
	box.add_child(count_row)
	_build_row(count_row, ["1", "2", "3", "4"], [1, 2, 3, 4], 1, 80, _on_player_count_changed)

	var names_label := Label.new()
	names_label.text = "Nombres (opcional)"
	names_label.modulate.a = 0.85
	names_label.add_theme_font_size_override("font_size", 24)
	box.add_child(names_label)

	var names_box := VBoxContainer.new()
	names_box.add_theme_constant_override("separation", 8)
	box.add_child(names_box)
	for i in 4:
		var e := LineEdit.new()
		e.placeholder_text = "Jugador %d" % (i + 1)
		e.max_length = 20
		e.custom_minimum_size = Vector2(0, 48)
		e.add_theme_font_size_override("font_size", 24)
		var sb := _flat(COLOR_INPUT)
		sb.set_border_width_all(3)
		sb.border_color = GameSession.TEAM_COLORS[i]
		e.add_theme_stylebox_override("normal", sb)
		e.add_theme_stylebox_override("focus", sb)
		e.visible = i < player_count
		names_box.add_child(e)
		name_edits.append(e)

	return panel

func _choice_row(grid: GridContainer, label_text: String, labels: Array, values: Array, default_index: int, on_change: Callable) -> void:
	var label := Label.new()
	label.text = label_text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 28)
	grid.add_child(label)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	grid.add_child(row)
	_build_row(row, labels, values, default_index, 130, on_change)

func _build_row(row: HBoxContainer, labels: Array, values: Array, default_index: int, min_width: int, on_change: Callable) -> void:
	for i in labels.size():
		var b := Button.new()
		b.text = str(labels[i])
		b.custom_minimum_size = Vector2(min_width, 48)
		b.add_theme_font_size_override("font_size", 22)
		b.pressed.connect(func(idx := i):
			_select_choice(row, idx)
			on_change.call(values[idx])
		)
		row.add_child(b)
	_select_choice(row, default_index)
	on_change.call(values[default_index])

func _select_choice(row: HBoxContainer, index: int) -> void:
	for i in row.get_child_count():
		_style_choice(row.get_child(i) as Button, i == index)

func _style_choice(b: Button, selected: bool) -> void:
	UIFX.paint_button(b, COLOR_ON if selected else COLOR_OFF)

func _flat(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

func _select_default_topics() -> void:
	pass

func _on_time_changed(value) -> void:
	time_per_rosco = int(value)
	_refresh_summary()

func _on_penalty_changed(value) -> void:
	penalty = bool(value)

func _on_letter_hint_changed(value) -> void:
	show_letter_hint = bool(value)

func _on_pass_changed(value) -> void:
	allow_pass = bool(value)

func _on_presenter_changed(value) -> void:
	presenter = bool(value)
	_refresh_summary()

func _on_player_count_changed(value) -> void:
	player_count = int(value)
	for i in name_edits.size():
		(name_edits[i] as LineEdit).visible = i < player_count
	_refresh_summary()

func _refresh_summary() -> void:
	if summary_label == null or start_button == null:
		return

	var n := player_count
	var ready := n >= MIN_PLAYERS

	if not ready:
		summary_label.text = "Se necesita al menos %d jugador." % MIN_PLAYERS
	else:
		summary_label.text = "%d jugador%s · Rosco de 26 letras (A-Z)" % [n, "es" if n > 1 else ""]
		if time_per_rosco > 0:
			summary_label.text += " · %d:%02d total" % [time_per_rosco / 60, time_per_rosco % 60]

	if presenter:
		summary_label.text += "\nModo presentador: consola + pantalla pública (Win + P → Extender)"

	start_button.disabled = not ready
	start_button.modulate.a = 1.0 if ready else 0.5

func _on_start_pressed() -> void:
	var names: Array = []
	for i in player_count:
		var typed := (name_edits[i] as LineEdit).text.strip_edges()
		names.append(typed if typed != "" else "Jugador %d" % (i + 1))

	PasapalabraConfig.topics = ["Pasapalabra"]
	PasapalabraConfig.time_per_rosco = time_per_rosco
	PasapalabraConfig.team_names = names
	PasapalabraConfig.penalty = penalty
	PasapalabraConfig.show_letter_hint = show_letter_hint
	PasapalabraConfig.allow_pass = allow_pass
	PasapalabraConfig.presenter = presenter
	_go_to(CONSOLE_SCENE if presenter else GAME_SCENE)

func _go_to(path: String) -> void:
	UIFX.change_scene(get_tree(), path)