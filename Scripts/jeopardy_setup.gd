extends Control
## Configuración de una partida de Jeopardy. Toda la interfaz se arma en código.

const PICKER_SCENE := "res://Scenes/Game/GamePicker.tscn"
const GAME_SCENE := "res://Scenes/Jeopardy/JeopardyGame.tscn"
const CONSOLE_SCENE := "res://Scenes/Jeopardy/JeopardyConsole.tscn"

const COLOR_ON := Color("#1E88E5")
const COLOR_OFF := Color("#2A3B4A")
const COLOR_INPUT := Color("#101820")

const MIN_CATEGORIES := 3
const MAX_CATEGORIES := 6
const MIN_QUESTIONS := 3  # preguntas de opción múltiple que necesita un tema para poder ser categoría

var topic_buttons: Dictionary = {}  # tema -> Button
var topic_counts: Dictionary = {}   # tema -> preguntas de opción múltiple
var name_edits: Array = []

var rows: int = 5
var seconds: int = 30
var penalty: bool = true
var daily_double: bool = true
var show_options: bool = false
var presenter: bool = false
var team_rebound: bool = true
var team_count: int = 2

var counter_label: Label
var summary_label: Label
var start_button: Button
var back_button: Button


func _ready() -> void:
	BackgroundFX.add_to(self)
	_count_topics()
	_build_ui()
	_select_default_topics()
	_refresh_summary()

	UIFX.setup_buttons(self)
	UIFX.paint_button(start_button, Color("#43A047"))
	UIFX.paint_button(back_button, Color("#546E7A"))
	UIFX.fade_in($Margin, 0.4)


## En Jeopardy las pistas se leen sin opciones, así que solo cuentan las de opción múltiple.
func _count_topics() -> void:
	for q in QuestionLoader.load_all():
		if str(q.get("type", "")) != "multiple_choice":
			continue
		var t := str(q.get("topic", ""))
		topic_counts[t] = int(topic_counts.get(t, 0)) + 1


# ---------- Interfaz ----------

func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.name = "Margin"
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	margin.add_child(center)

	var content := VBoxContainer.new()
	content.custom_minimum_size = Vector2(1500, 0)
	content.add_theme_constant_override("separation", 14)
	center.add_child(content)

	var title := Label.new()
	title.text = "Jeopardy"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 56)
	title.add_theme_color_override("font_color", Color("#FFD54F"))
	title.add_theme_color_override("font_outline_color", Color("#0A1F44"))
	title.add_theme_constant_override("outline_size", 10)
	content.add_child(title)

	var main_row := HBoxContainer.new()
	main_row.add_theme_constant_override("separation", 24)
	content.add_child(main_row)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(980, 0)
	left.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	left.add_theme_constant_override("separation", 16)
	main_row.add_child(left)

	left.add_child(_build_topics_panel())
	left.add_child(_build_rules_panel())
	main_row.add_child(_build_teams_panel())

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
	start_button.text = "Comenzar Jeopardy"
	start_button.custom_minimum_size = Vector2(0, 70)
	start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_button.pressed.connect(_on_start_pressed)
	buttons.add_child(start_button)


func _build_topics_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	var header := HBoxContainer.new()
	var title := Label.new()
	title.text = "Categorías (elige de %d a %d)" % [MIN_CATEGORIES, MAX_CATEGORIES]
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 30)
	counter_label = Label.new()
	counter_label.add_theme_font_size_override("font_size", 28)
	header.add_child(title)
	header.add_child(counter_label)
	box.add_child(header)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 192)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)

	for topic in QuestionLoader.get_topics():
		var count := int(topic_counts.get(topic, 0))
		var enough := count >= MIN_QUESTIONS

		var b := Button.new()
		b.toggle_mode = true
		b.text = "%s  (%d)" % [topic, count]
		b.custom_minimum_size = Vector2(0, 56)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 22)
		b.clip_text = true
		b.disabled = not enough
		b.tooltip_text = "" if enough else "Necesita al menos %d preguntas de opción múltiple" % MIN_QUESTIONS
		_style_choice(b, false)
		if not enough:
			b.modulate.a = 0.4
		b.toggled.connect(_on_topic_toggled.bind(topic, b))
		grid.add_child(b)
		topic_buttons[topic] = b

	return panel


func _build_rules_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 8)
	panel.add_child(grid)

	_choice_row(grid, "Filas", ["3", "4", "5"], [3, 4, 5], 2, _on_rows_changed)
	_choice_row(grid, "Tiempo por pista", ["Sin límite", "20 s", "30 s", "60 s"], [0, 20, 30, 60], 2, _on_seconds_changed)
	_choice_row(grid, "Al fallar", ["Resta puntos", "No resta"], [true, false], 0, _on_penalty_changed)
	_choice_row(grid, "Casilla doble", ["Sí", "No"], [true, false], 0, _on_double_changed)
	_choice_row(grid, "Opciones A–D", ["Ocultas", "Visibles"], [false, true], 0, _on_options_changed)
	_choice_row(grid, "Presentación", ["Normal", "Presentador"], [false, true], 0, _on_presenter_changed)
	_choice_row(grid, "Rebote a otro equipo", ["Sí", "No"], [true, false], 0, _on_team_rebound_changed)
	return panel


func _build_teams_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(500, 0)
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	var title := Label.new()
	title.text = "Equipos"
	title.add_theme_font_size_override("font_size", 32)
	box.add_child(title)

	var count_label := Label.new()
	count_label.text = "Cantidad de equipos"
	count_label.modulate.a = 0.85
	count_label.add_theme_font_size_override("font_size", 24)
	box.add_child(count_label)

	var count_row := HBoxContainer.new()
	count_row.add_theme_constant_override("separation", 8)
	box.add_child(count_row)
	_build_row(count_row, ["2", "3", "4"], [2, 3, 4], 0, 80, _on_team_count_changed)

	var names_label := Label.new()
	names_label.text = "Nombres (opcional)"
	names_label.modulate.a = 0.85
	names_label.add_theme_font_size_override("font_size", 24)
	box.add_child(names_label)

	var names_box := VBoxContainer.new()
	names_box.add_theme_constant_override("separation", 8)
	box.add_child(names_box)
	for i in GameSession.DEFAULT_TEAM_NAMES.size():
		var e := LineEdit.new()
		e.placeholder_text = str(GameSession.DEFAULT_TEAM_NAMES[i])
		e.max_length = 20
		e.custom_minimum_size = Vector2(0, 48)
		e.add_theme_font_size_override("font_size", 24)
		var sb := _flat(COLOR_INPUT)
		sb.set_border_width_all(3)
		sb.border_color = GameSession.TEAM_COLORS[i]
		e.add_theme_stylebox_override("normal", sb)
		e.add_theme_stylebox_override("focus", sb)
		e.visible = i < team_count
		names_box.add_child(e)
		name_edits.append(e)

	return panel


## Una fila "etiqueta + botones de elección" dentro de una cuadrícula de 2 columnas.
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
		b.pressed.connect(func():
			_select_choice(row, i)
			on_change.call(values[i])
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


# ---------- Eventos ----------

## Marca por defecto las primeras categorías que tienen preguntas de sobra.
func _select_default_topics() -> void:
	var picked := 0
	for topic in QuestionLoader.get_topics():
		if picked >= 5:
			break
		if int(topic_counts.get(topic, 0)) >= 5:
			(topic_buttons[topic] as Button).button_pressed = true
			picked += 1


func _on_topic_toggled(pressed: bool, topic: String, b: Button) -> void:
	if pressed and _selected_topics().size() > MAX_CATEGORIES:
		b.set_pressed_no_signal(false)  # no se pueden elegir más de 6
		pressed = false
		Audio.play_sfx("wrong")
	_style_choice(b, pressed)
	_refresh_summary()


func _on_rows_changed(value) -> void:
	rows = int(value)
	_refresh_summary()


func _on_seconds_changed(value) -> void:
	seconds = int(value)


func _on_penalty_changed(value) -> void:
	penalty = bool(value)


func _on_double_changed(value) -> void:
	daily_double = bool(value)


func _on_options_changed(value) -> void:
	show_options = bool(value)


func _on_presenter_changed(value) -> void:
	presenter = bool(value)
	_refresh_summary()


func _on_team_rebound_changed(value) -> void:
	team_rebound = bool(value)


func _on_team_count_changed(value) -> void:
	team_count = int(value)
	for i in name_edits.size():
		(name_edits[i] as LineEdit).visible = i < team_count


func _selected_topics() -> Array:
	var result: Array = []
	for topic in topic_buttons:
		if (topic_buttons[topic] as Button).button_pressed:
			result.append(topic)
	return result


func _refresh_summary() -> void:
	if summary_label == null or start_button == null:
		return

	var selected := _selected_topics()
	var n := selected.size()
	counter_label.text = "%d / %d" % [n, MAX_CATEGORIES]
	counter_label.add_theme_color_override("font_color", Color("#66BB6A") if n >= MIN_CATEGORIES else Color("#EF5350"))

	var ready_to_play := n >= MIN_CATEGORIES and n <= MAX_CATEGORIES
	if n < MIN_CATEGORIES:
		summary_label.text = "Elige al menos %d categorías." % MIN_CATEGORIES
	else:
		summary_label.text = "%d categorías × %d filas = %d casillas" % [n, rows, n * rows]
		for topic in selected:
			if int(topic_counts.get(topic, 0)) < rows:
				summary_label.text += "\nAlgunas categorías tienen menos preguntas que filas: tendrán casillas vacías."
				break

	if presenter:
		summary_label.text += "\nModo presentador: se abrirán la consola y la pantalla pública (en Windows: Win + P → Extender)"

	start_button.disabled = not ready_to_play
	start_button.modulate.a = 1.0 if ready_to_play else 0.5


func _on_start_pressed() -> void:
	var names: Array = []
	for i in team_count:
		var typed := (name_edits[i] as LineEdit).text.strip_edges()
		names.append(typed if typed != "" else str(GameSession.DEFAULT_TEAM_NAMES[i]))

	JeopardyConfig.topics = _selected_topics()
	JeopardyConfig.rows = rows
	JeopardyConfig.team_names = names
	JeopardyConfig.seconds = seconds
	JeopardyConfig.penalty = penalty
	JeopardyConfig.daily_double = daily_double
	JeopardyConfig.show_options = show_options
	JeopardyConfig.presenter = presenter
	JeopardyConfig.team_rebound = team_rebound
	_go_to(CONSOLE_SCENE if presenter else GAME_SCENE)


func _go_to(path: String) -> void:
	UIFX.change_scene(get_tree(), path)
