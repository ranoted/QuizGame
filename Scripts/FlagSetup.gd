class_name FlagSetup
extends Control
## Pantalla de configuracion para Adivina la Bandera.

const PICKER_SCENE := "res://Scenes/Game/GamePicker.tscn"
const GAME_SCENE := "res://Scenes/Flags/FlagGame.tscn"
const CONSOLE_SCENE := "res://Scenes/Flags/FlagConsole.tscn"

const COLOR_ON := Color("#1E88E5")
const COLOR_OFF := Color("#2A3B4A")
const COLOR_INPUT := Color("#101820")
const COLOR_TOPIC_ON := Color("#1E88E5")
const COLOR_TOPIC_OFF := Color("#2A3B4A")

const MIN_TEAMS := 1
const MAX_TEAMS := 4

@onready var topics_grid: GridContainer = %TopicsGrid
@onready var select_all_button: Button = %SelectAllButton
@onready var select_none_button: Button = %SelectNoneButton
@onready var questions_row: HBoxContainer = %QuestionsRow
@onready var time_row: HBoxContainer = %TimeRow
@onready var points_correct_row: HBoxContainer = %PointsCorrectRow
@onready var points_incorrect_row: HBoxContainer = %PointsIncorrectRow
@onready var randomize_row: HBoxContainer = %RandomizeRow
@onready var skip_row: HBoxContainer = %SkipRow
@onready var show_answer_row: HBoxContainer = %ShowAnswerRow
@onready var pass_to_next_team_row: HBoxContainer = %PassToNextTeamRow
@onready var presenter_row: HBoxContainer = %PresenterRow
@onready var team_count_row: HBoxContainer = %TeamCountRow
@onready var names_box: VBoxContainer = %NamesBox
@onready var summary_label: Label = %SummaryLabel
@onready var start_button: Button = %StartButton
@onready var back_button: Button = %BackButton
@onready var title_label: Label = %TitleLabel

var topic_buttons: Dictionary = {}

var questions_per_game: int = 15
var time_per_question: int = 20
var points_correct: int = 100
var points_incorrect: int = -25
var allow_skip: bool = true
var show_answer_after_mistake: bool = true
var show_explanations: bool = true  # Siempre true (default)
var randomize_order: bool = true
var selected_topics: Array = []
var difficulty: String = ""  # Siempre "" = Todas (default)
var team_count: int = 2
var team_mode: bool = false
var players_per_team: int = 1  # Siempre 1 (default)
var pass_to_next_team: bool = true
var presenter: bool = false


func _ready() -> void:
	BackgroundFX.add_to(self)
	Audio.play_music("menu")

	QuestionLoader.invalidate_cache()

	# Cargar config actual
	questions_per_game = FlagConfig.questions_per_game
	time_per_question = FlagConfig.time_per_question
	points_correct = FlagConfig.points_correct
	points_incorrect = FlagConfig.points_incorrect
	allow_skip = FlagConfig.allow_skip
	show_answer_after_mistake = FlagConfig.show_answer_after_mistake
	randomize_order = FlagConfig.randomize_order
	selected_topics = FlagConfig.topics.duplicate()
	difficulty = ""  # Fijo: Todas
	show_explanations = true  # Fijo: Si
	team_count = FlagConfig.team_names.size()
	if team_count < MIN_TEAMS:
		team_count = MIN_TEAMS
	team_mode = (team_count >= 2)  # Auto: si si hay 2+ equipos
	players_per_team = 1  # Fijo: 1
	pass_to_next_team = FlagConfig.pass_to_next_team
	presenter = FlagConfig.presenter_mode

	_build_topic_buttons()
	_build_name_edits()

	_build_choice_row(questions_row, ["5", "10", "15", "20", "25", "30"], [5, 10, 15, 20, 25, 30], 2, _on_questions_changed)
	_build_choice_row(time_row, ["10 s", "15 s", "20 s", "30 s", "45 s", "60 s"], [10, 15, 20, 30, 45, 60], 2, _on_time_changed)
	_build_choice_row(points_correct_row, ["50", "100", "150", "200", "250"], [50, 100, 150, 200, 250], 1, _on_points_correct_changed)
	_build_choice_row(points_incorrect_row, ["0", "-10", "-25", "-50"], [0, -10, -25, -50], 2, _on_points_incorrect_changed)
	_build_choice_row(randomize_row, ["Si", "No"], [true, false], 0, _on_randomize_changed)
	_build_choice_row(skip_row, ["Si", "No"], [true, false], 0, _on_skip_changed)
	_build_choice_row(show_answer_row, ["Si", "No"], [true, false], 0, _on_show_answer_changed)
	_build_choice_row(pass_to_next_team_row, ["Si", "No"], [true, false], 0 if pass_to_next_team else 1, _on_pass_to_next_team_changed)
	_build_choice_row(presenter_row, ["Normal", "Presentador"], [false, true], 0, _on_presenter_changed)
	_build_choice_row(team_count_row, ["1", "2", "3", "4"], [1, 2, 3, 4], 1, _on_team_count_changed, 80)

	select_all_button.pressed.connect(_select_all_topics)
	select_none_button.pressed.connect(_select_no_topics)
	back_button.pressed.connect(_go_to.bind(PICKER_SCENE))
	start_button.pressed.connect(_start_game)

	_refresh_summary()
	start_button.grab_focus()
	UIFX.setup_buttons(self)
	UIFX.paint_button(start_button, Color("#43A047"))
	UIFX.paint_button(back_button, Color("#546E7A"))
	UIFX.fade_in($CenterContainer, 0.4)


func _build_topic_buttons() -> void:
	var all_topics = QuestionLoader.get_topics()
	var flag_topics: Array = []
	for t in all_topics:
		var qs = QuestionLoader.get_questions([t], 1, "")
		var has_flag = false
		for qq in qs:
			if qq.has("image") and qq["image"] != "":
				has_flag = true
				break
		if has_flag:
			flag_topics.append(t)

	for t in flag_topics:
		var b := Button.new()
		b.toggle_mode = true
		b.button_pressed = selected_topics.has(t)
		b.text = t
		b.custom_minimum_size = Vector2(0, 60)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 26)
		_style_topic_button(b, selected_topics.has(t))
		b.toggled.connect(_on_topic_toggled.bind(t))
		topics_grid.add_child(b)
		topic_buttons[t] = b


func _build_name_edits() -> void:
	for i in 4:
		var e := LineEdit.new()
		e.placeholder_text = "Equipo %d" % (i + 1)
		e.max_length = 20
		e.custom_minimum_size = Vector2(0, 48)
		e.add_theme_font_size_override("font_size", 24)
		var sb := _flat(COLOR_INPUT)
		sb.set_border_width_all(3)
		sb.border_color = _get_team_color(i)
		e.add_theme_stylebox_override("normal", sb)
		e.add_theme_stylebox_override("focus", sb)
		e.visible = i < team_count
		names_box.add_child(e)


func _build_choice_row(row: HBoxContainer, labels: Array, values: Array, default_index: int, on_change: Callable, min_width: int = 130) -> void:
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


func _style_topic_button(b: Button, selected: bool) -> void:
	UIFX.paint_button(b, COLOR_TOPIC_ON if selected else COLOR_TOPIC_OFF)


func _flat(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


func _get_team_color(idx: int) -> Color:
	var colors = [Color("#E53935"), Color("#1E88E5"), Color("#43A047"), Color("#FB8C00")]
	return colors[idx % colors.size()]


# ---------- Eventos ----------

func _load_team_names() -> void:
	for i in 4:
		var e = names_box.get_child(i) as LineEdit
		if e:
			e.text = FlagConfig.team_names[i]


func _select_default_topics() -> void:
	if selected_topics.is_empty():
		var all_topics = QuestionLoader.get_topics()
		for t in all_topics:
			var qs = QuestionLoader.get_questions([t], 1, "")
			var has_flag = false
			for qq in qs:
				if qq.has("image") and qq["image"] != "":
					has_flag = true
					break
			if has_flag:
				selected_topics.append(t)
	for t in selected_topics:
		if topic_buttons.has(t):
			topic_buttons[t].button_pressed = true


func _select_all_topics() -> void:
	for t in topic_buttons:
		topic_buttons[t].button_pressed = true
		if not selected_topics.has(t):
			selected_topics.append(t)
		_style_topic_button(topic_buttons[t], true)
	_refresh_summary()


func _select_no_topics() -> void:
	for t in topic_buttons:
		topic_buttons[t].button_pressed = false
		_style_topic_button(topic_buttons[t], false)
	selected_topics.clear()
	_refresh_summary()


func _on_topic_toggled(pressed: bool, topic: String) -> void:
	if pressed:
		if not selected_topics.has(topic):
			selected_topics.append(topic)
	else:
		selected_topics.erase(topic)
	if topic_buttons.has(topic):
		_style_topic_button(topic_buttons[topic], pressed)
	_refresh_summary()


func _on_questions_changed(value) -> void:
	questions_per_game = int(value)
	_refresh_summary()


func _on_time_changed(value) -> void:
	time_per_question = int(value)


func _on_points_correct_changed(value) -> void:
	points_correct = int(value)


func _on_points_incorrect_changed(value) -> void:
	points_incorrect = int(value)


func _on_randomize_changed(value) -> void:
	randomize_order = bool(value)


func _on_skip_changed(value) -> void:
	allow_skip = bool(value)


func _on_show_answer_changed(value) -> void:
	show_answer_after_mistake = bool(value)


func _on_pass_to_next_team_changed(value) -> void:
	pass_to_next_team = bool(value)


func _on_presenter_changed(value) -> void:
	presenter = bool(value)
	_refresh_summary()


func _on_team_count_changed(value) -> void:
	team_count = int(value)
	team_mode = (team_count >= 2)
	for i in 4:
		var e = names_box.get_child(i) as LineEdit
		if e:
			e.visible = i < team_count
	_refresh_summary()


func _refresh_summary() -> void:
	var n = selected_topics.size()

	if n == 0:
		summary_label.text = "Elige al menos 1 tema."
	elif team_count < MIN_TEAMS:
		summary_label.text = "Se necesita al menos %d equipo." % MIN_TEAMS
	else:
		var plural_temas := "s" if n != 1 else ""
		var plural_equipos := "s" if team_count != 1 else ""
		summary_label.text = "%d tema%s - %d preguntas - %ds c/u - %d equipo%s" % [
			n, plural_temas,
			questions_per_game,
			time_per_question,
			team_count, plural_equipos
		]
		if presenter:
			summary_label.text += "\nModo presentador: consola + pantalla publica (Win + P -> Extender)"

	var is_ready = n > 0 and team_count >= MIN_TEAMS
	start_button.disabled = not is_ready
	start_button.modulate.a = 1.0 if is_ready else 0.5


func _start_game() -> void:
	# Limpiar resultados de GameSession para que la pantalla de resultados detecte correctamente el juego de banderas
	GameSession.correct_answers = 0
	GameSession.total_questions = 0
	GameSession.best_streak = 0
	GameSession.points = 0
	GameSession.team_scores = []

	FlagConfig.team_names = []
	for i in team_count:
		var e = names_box.get_child(i) as LineEdit
		var typed = e.text.strip_edges()
		FlagConfig.team_names.append(typed if typed != "" else "Equipo %d" % (i + 1))

	FlagConfig.topics = selected_topics.duplicate()
	FlagConfig.difficulty = ""  # Todas
	FlagConfig.questions_per_game = questions_per_game
	FlagConfig.time_per_question = time_per_question
	FlagConfig.points_correct = points_correct
	FlagConfig.points_incorrect = points_incorrect
	FlagConfig.allow_skip = allow_skip
	FlagConfig.show_answer_after_mistake = show_answer_after_mistake
	FlagConfig.show_explanations = true  # Fijo
	FlagConfig.randomize_order = randomize_order
	FlagConfig.team_mode = (team_count >= 2)  # Auto
	FlagConfig.players_per_team = 1  # Fijo
	FlagConfig.pass_to_next_team = pass_to_next_team
	FlagConfig.presenter_mode = presenter

	# Resetear resultados de FlagConfig
	FlagConfig.correct_answers = 0
	FlagConfig.points = 0
	FlagConfig.total_questions = 0
	FlagConfig.best_streak = 0
	FlagConfig.team_scores = []

	Audio.play_sfx("click")
	var target = CONSOLE_SCENE if presenter else GAME_SCENE
	UIFX.change_scene(get_tree(), target)


func _go_to(path: String) -> void:
	Audio.play_sfx("click")
	UIFX.change_scene(get_tree(), path)