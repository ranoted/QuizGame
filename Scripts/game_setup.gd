extends Control

const MENU_SCENE := "res://Scenes/Menu/MainMenu.tscn"
const PICKER_SCENE := "res://Scenes/Game/GamePicker.tscn"
const GAME_SCENE := "res://Scenes/Game/Game.tscn"
const PRESENTER_SCENE := "res://Scenes/Presenter/PresenterConsole.tscn"

const COLOR_ON := Color("#1E88E5")
const COLOR_OFF := Color("#2A3B4A")
const COLOR_OFF_HOVER := Color("#364B5D")

const MODE_LABELS := ["Individual", "Por equipos"]
const MODE_VALUES := [false, true]
const COUNT_LABELS := ["5", "10", "15", "20", "Todas"]
const COUNT_VALUES := [5, 10, 15, 20, 0]
const DIFFICULTY_LABELS := ["Todas", "Fácil", "Media", "Difícil", "Experto"]
const DIFFICULTY_VALUES := ["", "facil", "media", "dificil", "experto"]
const TIME_LABELS := ["Sin límite", "10 s", "20 s", "30 s", "60 s"]
const TIME_VALUES := [0, 10, 20, 30, 60]
const TEAMS_LABELS := ["2", "3", "4"]
const TEAMS_VALUES := [2, 3, 4]
const PLAYERS_LABELS := ["2", "3", "4", "5", "6", "8"]
const PLAYERS_VALUES := [2, 3, 4, 5, 6, 8]
const PASS_LABELS := ["Pasa al siguiente", "No pasa"]
const PASS_VALUES := [true, false]

@onready var topics_grid: GridContainer = %TopicsGrid
@onready var select_all_button: Button = %SelectAllButton
@onready var mode_row: HBoxContainer = %ModeRow
@onready var count_row: HBoxContainer = %CountRow
@onready var difficulty_row: HBoxContainer = %DifficultyRow
@onready var time_row: HBoxContainer = %TimeRow
@onready var presenter_row: HBoxContainer = %PresenterRow
@onready var lifelines_row: HBoxContainer = %LifelinesRow
@onready var call_label: Label = %CallLabel
@onready var call_row: HBoxContainer = %CallRow
@onready var team_panel: PanelContainer = %TeamPanel
@onready var team_count_row: HBoxContainer = %TeamCountRow
@onready var players_row: HBoxContainer = %PlayersRow
@onready var pass_row: HBoxContainer = %PassRow
@onready var names_box: VBoxContainer = %NamesBox
@onready var summary_label: Label = %SummaryLabel
@onready var start_button: Button = %StartButton
@onready var back_button: Button = %BackButton
@onready var title_label: Label = $CenterContainer/Content/TitleLabel
@onready var options_grid: GridContainer = $CenterContainer/Content/MainRow/LeftColumn/OptionsPanel/OptionsGrid
@onready var team_box: VBoxContainer = $CenterContainer/Content/MainRow/TeamPanel/TeamBox

var topic_buttons: Dictionary = {}  # nombre del tema -> Button
var name_edits: Array = []          # LineEdit de cada equipo
var selected_count: int = 10
var selected_difficulty: String = ""
var selected_time: int = 0
var selected_team_mode: bool = false
var selected_team_count: int = 2
var selected_players: int = 5
var selected_pass: bool = true
var selected_lifelines: int = 0
var selected_call: String = "virtual"


func _ready() -> void:
	GameSettings.ensure_loaded()
	BackgroundFX.add_to(self)
	back_button.pressed.connect(_go_to_menu)
	start_button.pressed.connect(_on_start_pressed)
	select_all_button.pressed.connect(_on_select_all_pressed)

	_build_topic_buttons()
	_build_name_edits()

	_build_choice_row(mode_row, MODE_LABELS, MODE_VALUES, 0, _on_mode_changed, 150)
	_build_choice_row(count_row, COUNT_LABELS, COUNT_VALUES, 1, _on_count_changed)
	_build_choice_row(difficulty_row, DIFFICULTY_LABELS, DIFFICULTY_VALUES, 0, _on_difficulty_changed)
	_build_choice_row(time_row, TIME_LABELS, TIME_VALUES, 0, _on_time_changed)
	# Presentación: 0 = normal, 1 = pantalla grande (una sola pantalla), 2 = modo presentador (consola + pantalla pública)
	var presentation := 0
	if GameSession.host_mode:
		presentation = 2
	elif GameSettings.presenter_mode:
		presentation = 1
	_build_choice_row(presenter_row, ["Normal", "Pantalla grande", "Presentador"], [0, 1, 2],
			presentation, _on_presenter_changed, 150)
	_build_choice_row(lifelines_row, ["Ninguno", "Básicos", "Todos"], [0, 1, 2], 0, _on_lifelines_changed, 150)
	_build_choice_row(call_row, ["Virtual", "Con pausa"], ["virtual", "pause"], 0, _on_call_changed, 150)
	_build_choice_row(team_count_row, TEAMS_LABELS, TEAMS_VALUES, 0, _on_team_count_changed, 70)
	_build_choice_row(players_row, PLAYERS_LABELS, PLAYERS_VALUES, 3, _on_players_changed, 70)
	_build_choice_row(pass_row, PASS_LABELS, PASS_VALUES, 0, _on_pass_changed, 130)

	_refresh_summary()
	start_button.grab_focus()
	UIFX.setup_buttons(self)
	UIFX.paint_button(start_button, Color("#43A047"))
	UIFX.paint_button(back_button, Color("#546E7A"))
	UIFX.fade_in($CenterContainer, 0.4)


# ---------- Modo presentador ----------

## En Modo Presentador siempre hay equipos y el presentador lleva el ritmo a mano:
## se ocultan las opciones que no aplican (modo, tiempo, comodines, jugadores, rebote).
func _apply_host_layout() -> void:
	title_label.text = "Modo presentador"
	selected_team_mode = true
	team_panel.visible = true

	for node_name in ["ModeLabel", "ModeRow", "TimeLabel", "TimeRow", "PresenterLabel", "PresenterRow"]:
		options_grid.get_node(node_name).visible = false
	# Los comodines solo deciden con cuáles empieza la partida; el presentador los
	# habilita o deshabilita después desde la consola
	(options_grid.get_node("LifelinesLabel") as Label).text = "Comodines al empezar"
	for node_name in ["PlayersLabel", "PlayersRow", "PassLabel", "PassRow"]:
		team_box.get_node(node_name).visible = false


# ---------- Construcción de la interfaz ----------

func _build_topic_buttons() -> void:
	var counts: Dictionary = {}
	for q in QuestionLoader.load_all():
		var t: String = q.get("topic", "")
		counts[t] = int(counts.get(t, 0)) + 1

	for topic in QuestionLoader.get_topics():
		var b := Button.new()
		b.toggle_mode = true
		b.button_pressed = true
		b.text = "%s  (%d)" % [topic, int(counts.get(topic, 0))]
		b.custom_minimum_size = Vector2(0, 60)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 26)
		_style_choice(b, true)
		b.toggled.connect(_on_topic_toggled.bind(b))
		topics_grid.add_child(b)
		topic_buttons[topic] = b


func _build_name_edits() -> void:
	for i in GameSession.DEFAULT_TEAM_NAMES.size():
		var e := LineEdit.new()
		e.placeholder_text = str(GameSession.DEFAULT_TEAM_NAMES[i])
		e.max_length = 20
		e.custom_minimum_size = Vector2(0, 48)
		e.add_theme_font_size_override("font_size", 24)

		var sb := _flat(Color("#101820"))
		sb.set_border_width_all(3)
		sb.border_color = GameSession.TEAM_COLORS[i]
		e.add_theme_stylebox_override("normal", sb)
		e.add_theme_stylebox_override("focus", sb)

		names_box.add_child(e)
		name_edits.append(e)

	_update_name_edits_visibility()


func _build_choice_row(row: HBoxContainer, labels: Array, values: Array, default_index: int, on_change: Callable, min_width: int = 130) -> void:
	for i in labels.size():
		var b := Button.new()
		b.text = str(labels[i])
		b.custom_minimum_size = Vector2(min_width, 48)
		b.add_theme_font_size_override("font_size", 24)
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


func _update_name_edits_visibility() -> void:
	for i in name_edits.size():
		(name_edits[i] as LineEdit).visible = i < selected_team_count


# ---------- Eventos ----------

func _on_topic_toggled(pressed: bool, b: Button) -> void:
	_style_choice(b, pressed)
	_refresh_summary()


func _on_select_all_pressed() -> void:
	var select: bool = _selected_topics().size() < topic_buttons.size()
	for b in topic_buttons.values():
		b.button_pressed = select
	_refresh_summary()


func _on_mode_changed(value) -> void:
	selected_team_mode = bool(value)
	team_panel.visible = selected_team_mode


func _on_count_changed(value) -> void:
	selected_count = int(value)
	_refresh_summary()


func _on_difficulty_changed(value) -> void:
	selected_difficulty = str(value)
	_refresh_summary()


func _on_time_changed(value) -> void:
	selected_time = int(value)
	_refresh_summary()


func _on_lifelines_changed(value) -> void:
	selected_lifelines = int(value)
	# La llamada solo existe con "Todos" los comodines
	call_label.visible = selected_lifelines == 2
	call_row.visible = selected_lifelines == 2


func _on_call_changed(value) -> void:
	selected_call = str(value)


func _on_presenter_changed(value) -> void:
	var mode := int(value)
	GameSession.host_mode = mode == 2
	GameSettings.presenter_mode = mode == 1
	GameSettings.save()
	_refresh_summary()


func _on_team_count_changed(value) -> void:
	selected_team_count = int(value)
	_update_name_edits_visibility()


func _on_players_changed(value) -> void:
	selected_players = int(value)


func _on_pass_changed(value) -> void:
	selected_pass = bool(value)


func _on_start_pressed() -> void:
	GameSession.topics = _selected_topics()
	GameSession.question_count = selected_count
	GameSession.difficulty = selected_difficulty
	GameSession.time_per_question = selected_time
	GameSession.lifelines_mode = selected_lifelines
	GameSession.call_mode = selected_call

	GameSession.team_mode = selected_team_mode
	GameSession.players_per_team = selected_players
	GameSession.pass_to_next_team = selected_pass

	var names: Array = []
	if selected_team_mode:
		for i in selected_team_count:
			var typed: String = (name_edits[i] as LineEdit).text.strip_edges()
			names.append(typed if typed != "" else str(GameSession.DEFAULT_TEAM_NAMES[i]))
	GameSession.team_names = names

	if GameSession.host_mode:
		UIFX.change_scene(get_tree(), PRESENTER_SCENE)
	else:
		UIFX.change_scene(get_tree(), GAME_SCENE)


func _go_to_menu() -> void:
	UIFX.change_scene(get_tree(), PICKER_SCENE)


# ---------- Utilidades ----------

func _selected_topics() -> Array:
	var result: Array = []
	for topic in topic_buttons:
		if topic_buttons[topic].button_pressed:
			result.append(topic)
	return result


func _refresh_summary() -> void:
	# Mientras se construye la interfaz todavía pueden faltar controles
	if summary_label == null or start_button == null:
		return

	var topics := _selected_topics()
	var available := 0
	if not topics.is_empty():
		available = QuestionLoader.get_questions(topics, 0, selected_difficulty).size()

	var to_play := available
	if selected_count > 0:
		to_play = mini(selected_count, available)

	if available == 0:
		summary_label.text = "No hay preguntas con esta selección."
	else:
		summary_label.text = "Se jugarán %d preguntas (disponibles: %d)" % [to_play, available]

	if GameSession.host_mode:
		summary_label.text += "\nModo presentador: se abrirán la consola y la pantalla pública (en Windows: Win + P → Extender)"
	elif GameSettings.presenter_mode:
		summary_label.text += "\nPantalla grande: F11 = pantalla completa · Esc = salir de la partida"

	start_button.disabled = to_play == 0
	start_button.modulate.a = 0.5 if to_play == 0 else 1.0

	select_all_button.text = "Quitar todos" if topics.size() == topic_buttons.size() else "Seleccionar todos"
