extends Control

const MENU_SCENE := "res://Scenes/Menu/MainMenu.tscn"
const RESULTS_SCENE := "res://Scenes/Game/Results.tscn"

const COLOR_CORRECT := Color("#43A047")
const COLOR_WRONG := Color("#E53935")
const COLOR_NEUTRAL := Color("#2A3B4A")
const COLOR_TEXT_CORRECT := Color("#66BB6A")
const COLOR_TEXT_WRONG := Color("#EF5350")
const COLOR_TIMER := Color("#1E88E5")
const COLOR_TIMER_LOW := Color("#E53935")
const COLOR_PANEL := Color("#1B2A38")
const LETTERS := "ABCDEF"
const ANSWER_HEIGHT := 64

# Comodines
const LIFELINE_NAMES := {"fifty": "50/50", "time": "Más tiempo", "call": "Llamada", "public": "Público"}
const LIFELINE_KEYS := {"fifty": "Q", "time": "W", "call": "E", "public": "R"}
const LIFELINE_EXTRA_TIME := 15.0   # segundos que suma "Más tiempo"
const CALL_PAUSE_SECONDS := 30.0    # duración de la llamada con pausa
const COLOR_LIFELINE := Color("#F9A825")

@onready var content: VBoxContainer = %Content
@onready var progress_label: Label = %ProgressLabel
@onready var score_label: Label = %ScoreLabel
@onready var score_bar: HBoxContainer = %ScoreBar
@onready var turn_label: Label = %TurnLabel
@onready var topic_label: Label = %TopicLabel
@onready var level_badge: Label = %LevelBadge
@onready var question_label: Label = %QuestionLabel
@onready var answers_box: VBoxContainer = %AnswersBox
@onready var feedback_label: Label = %FeedbackLabel
@onready var next_button: Button = %NextButton
@onready var back_button: Button = %BackButton
@onready var timer_bar: ProgressBar = %TimerBar
@onready var top_bar: HBoxContainer = %TopBar
@onready var lifeline_row: HBoxContainer = %LifelineRow
@onready var question_panel: PanelContainer = %QuestionPanel

var questions: Array = []
var current_index: int = 0
var current_question: Dictionary = {}
var display_order: Array = []  # índice original de la opción en cada posición mostrada
var answered: bool = false

# Modo individual
var correct_count: int = 0
var points_total: int = 0          # puntos acumulados (modo individual)
var _badge_index: int = -1         # pregunta para la que ya se animó la insignia de nivel
var streak: int = 0
var best_streak: int = 0

# Estadísticas (solo modo individual)
var topic_results: Dictionary = {}  # tema -> {"answered": n, "correct": n}
var answer_time_total: float = 0.0  # segundos acumulados de respuestas dadas a tiempo
var timed_answers: int = 0
var question_start_msec: int = 0
var last_tick_sec: int = -1  # para el sonido de cuenta regresiva

# Comodines
var lifelines_available: Array = []    # ids disponibles en esta partida
var lifelines_used: Array = []         # un Dictionary por jugador/equipo: id -> true
var lifelines_total_used: int = 0
var lifeline_buttons: Dictionary = {}  # id -> Button
var hidden_options: Array = []         # posiciones eliminadas con 50/50 en la pregunta actual
var consulting: bool = false           # llamada con pausa en curso
var consult_left: float = 0.0

# Modo presentador (pantalla grande)
var presenter: bool = false
var answer_height: int = ANSWER_HEIGHT
var flash: ColorRect = null
var last_leader: int = -1

# Modo por equipos
var team_mode: bool = false
var team_count: int = 0
var team_scores: Array = []            # puntos de cada equipo
var team_questions_started: Array = [] # preguntas que ha iniciado cada equipo (rota los jugadores)
var current_team: int = 0
var current_player: int = 1
var tried_teams: Array = []            # equipos que ya fallaron la pregunta actual
var score_panels: Array = []
var score_labels: Array = []

# Cronómetro
var time_total: float = 0.0
var time_left: float = 0.0
var timer_running: bool = false


func _ready() -> void:
	Audio.play_music("game")
	UIFX.setup_buttons(self)
	UIFX.paint_button(next_button, Color("#43A047"))
	UIFX.paint_button(back_button, Color("#546E7A"))
	BackgroundFX.add_to(self, true)  # fondo animado suave, para no distraer
	back_button.pressed.connect(_go_to_menu)
	next_button.pressed.connect(_on_next_pressed)

	team_mode = GameSession.team_mode and GameSession.team_names.size() >= 2
	team_count = GameSession.team_names.size() if team_mode else 0
	presenter = GameSettings.presenter_mode

	questions = QuestionLoader.get_questions(
		GameSession.topics, GameSession.question_count, GameSession.difficulty
	)

	if questions.is_empty():
		score_bar.visible = false
		turn_label.visible = false
		lifeline_row.visible = false
		topic_label.text = ""
		level_badge.visible = false
		progress_label.text = ""
		score_label.text = ""
		question_label.text = "No se encontraron preguntas.\nRevisa la carpeta Data/Questions/."
		next_button.text = "Volver al menú"
		next_button.visible = true
		return

	content.custom_minimum_size = Vector2(1200, 980 if team_mode else 880)
	if presenter:
		_apply_presenter_layout()
	score_bar.visible = team_mode
	turn_label.visible = team_mode
	score_label.visible = not team_mode

	if team_mode:
		team_scores.resize(team_count)
		team_scores.fill(0)
		team_questions_started.resize(team_count)
		team_questions_started.fill(0)
		_build_scoreboard()

	_setup_lifelines()
	_show_question()


func _process(delta: float) -> void:
	# Llamada con pausa: el tiempo de la pregunta queda congelado
	if consulting:
		consult_left -= delta
		feedback_label.text = "Llamada en curso: %d s\nPulsa «Terminar llamada» o Espacio para continuar." % ceili(maxf(consult_left, 0.0))
		feedback_label.add_theme_color_override("font_color", COLOR_LIFELINE)
		if consult_left <= 0.0:
			_end_consult()
		return

	if not timer_running:
		return

	time_left = maxf(time_left - delta, 0.0)
	timer_bar.value = time_left

	# Tic de cuenta regresiva en los últimos 5 segundos
	var sec := ceili(time_left)
	if sec != last_tick_sec:
		last_tick_sec = sec
		if sec >= 1 and sec <= 5:
			Audio.play_sfx("tick")

	var fill := timer_bar.get_theme_stylebox("fill") as StyleBoxFlat
	if fill:
		fill.bg_color = COLOR_TIMER_LOW if time_left <= time_total * 0.25 else COLOR_TIMER

	if time_left <= 0.0:
		_on_answer_pressed(-1)  # se acabó el tiempo


# ---------- Mostrar una pregunta ----------

func _show_question() -> void:
	answered = false
	current_question = questions[current_index]
	tried_teams.clear()
	hidden_options.clear()
	consulting = false
	question_start_msec = Time.get_ticks_msec()

	progress_label.text = "Pregunta %d / %d" % [current_index + 1, questions.size()]
	score_label.text = _individual_score_text()
	topic_label.text = _topic_text()
	_update_level_badge()
	question_label.text = str(current_question.get("question", ""))
	feedback_label.text = ""
	next_button.visible = false

	# Limpiar respuestas anteriores
	for child in answers_box.get_children():
		answers_box.remove_child(child)
		child.queue_free()

	var options: Array = current_question.get("options", [])
	var is_true_false: bool = current_question.get("type", "") == "true_false"

	display_order = range(options.size())
	if not is_true_false:
		display_order.shuffle()  # en A/B/C/D se mezclan las opciones

	for i in display_order.size():
		var option_text: String = str(options[display_order[i]])
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, answer_height)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if presenter:
			b.add_theme_font_size_override("font_size", 40)
		if is_true_false:
			b.text = option_text
		else:
			b.text = "%s)  %s" % [LETTERS[i], option_text]
		b.pressed.connect(_on_answer_pressed.bind(i))
		answers_box.add_child(b)

	if team_mode:
		# Los equipos se turnan para iniciar cada pregunta
		current_team = current_index % team_count
		current_player = int(team_questions_started[current_team]) % GameSession.players_per_team + 1
		team_questions_started[current_team] += 1
		_update_turn_label(false)
		_update_scoreboard()

	_refresh_lifelines()
	_start_timer()

	# Entrada animada: la pregunta aparece y las respuestas llegan una tras otra
	UIFX.pop_in(question_label, 0.0, 0.3)
	UIFX.stagger_in(answers_box.get_children(), 0.07, 0.1)


func _start_timer() -> void:
	if GameSession.time_per_question > 0:
		time_total = float(GameSession.time_per_question)
		time_left = time_total
		timer_bar.max_value = time_total
		timer_bar.value = time_total
		timer_bar.visible = true
		timer_running = true
		last_tick_sec = -1
	else:
		timer_bar.visible = false
		timer_running = false


# ---------- Responder ----------

## shown_index = posición del botón pulsado; -1 significa "se acabó el tiempo".
func _on_answer_pressed(shown_index: int) -> void:
	if answered or consulting:
		return
	if shown_index >= 0 and shown_index < answers_box.get_child_count():
		if (answers_box.get_child(shown_index) as Button).disabled:
			return  # opción ya descartada por un equipo anterior

	timer_running = false

	var options: Array = current_question.get("options", [])
	var correct_original: int = int(current_question.get("correct", 0))
	var timed_out: bool = shown_index < 0
	var chosen_original: int = -1
	if not timed_out:
		chosen_original = int(display_order[shown_index])
	var is_correct: bool = chosen_original == correct_original

	# Modo equipos: si falla y la regla lo permite, la pregunta pasa al siguiente equipo
	if not is_correct and team_mode:
		tried_teams.append(current_team)
		if GameSession.pass_to_next_team:
			var next_team := _next_untried_team()
			if next_team != -1:
				_pass_to_team(next_team, shown_index, timed_out)
				return

	answered = true
	if not team_mode:
		_record_answer(is_correct, timed_out)

	if is_correct:
		Audio.play_sfx("correct")
	elif timed_out:
		Audio.play_sfx("timeup")
	else:
		Audio.play_sfx("wrong")

	# Pintar los botones: correcta en verde, incorrectas elegidas en rojo
	for i in answers_box.get_child_count():
		var b := answers_box.get_child(i) as Button
		var color := COLOR_NEUTRAL
		if int(display_order[i]) == correct_original:
			color = COLOR_CORRECT
		elif i == shown_index or (b.disabled and not hidden_options.has(i)):
			color = COLOR_WRONG
		_paint_button(b, color)
		if color == COLOR_CORRECT:
			UIFX.pulse(b, 1.05)
		elif color == COLOR_WRONG:
			UIFX.shake(b)

	# Mensaje de retroalimentación
	var message: String
	var earned := GameSession.points_for(str(current_question.get("difficulty", "")))
	if is_correct:
		if team_mode:
			team_scores[current_team] += earned
			message = "¡Correcto! +%d puntos para %s" % [earned, _team_name(current_team)]
			message += _leader_message()
			UIFX.pulse(score_panels[current_team] as Control, 1.06)
		else:
			correct_count += 1
			points_total += earned
			streak += 1
			best_streak = maxi(best_streak, streak)
			message = "¡Correcto!  +%d puntos" % earned
			UIFX.pulse(score_label, 1.2)
		feedback_label.add_theme_color_override("font_color", COLOR_TEXT_CORRECT)
	else:
		if not team_mode:
			streak = 0
		message = "¡Tiempo agotado!" if timed_out else "Incorrecto."
		if team_mode and tried_teams.size() > 1:
			message += " Nadie acertó."
		message += " La respuesta correcta era: %s" % str(options[correct_original])
		feedback_label.add_theme_color_override("font_color", COLOR_TEXT_WRONG)

	var explanation: String = str(current_question.get("explanation", ""))
	if explanation != "" and GameSettings.show_explanations:
		message += "\n" + explanation
	feedback_label.text = message
	UIFX.pop_in(feedback_label, 0.0, 0.3)

	score_label.text = _individual_score_text()
	topic_label.text = _topic_text()
	_update_level_badge()
	if team_mode:
		_update_scoreboard()
	_flash(COLOR_CORRECT if is_correct else COLOR_WRONG)

	var is_last := current_index >= questions.size() - 1
	next_button.text = "Ver resultados" if is_last else "Siguiente"
	lifeline_row.visible = false
	next_button.visible = true
	next_button.grab_focus()
	UIFX.pop_in(next_button, 0.1, 0.3)


## La pregunta sigue abierta y pasa a otro equipo (la opción fallida queda descartada).
func _pass_to_team(next_team: int, shown_index: int, timed_out: bool) -> void:
	Audio.play_sfx("timeup" if timed_out else "wrong")
	_flash(COLOR_WRONG)
	if not timed_out:
		var b := answers_box.get_child(shown_index) as Button
		_paint_button(b, COLOR_WRONG)
		UIFX.shake(b)
		b.disabled = true

	var failed_name := _team_name(current_team)
	var message := "¡Se acabó el tiempo para %s!" % failed_name if timed_out else "%s falló." % failed_name
	message += " La pregunta pasa a %s." % _team_name(next_team)
	feedback_label.text = message
	feedback_label.add_theme_color_override("font_color", COLOR_TEXT_WRONG)

	current_team = next_team
	_refresh_lifelines()
	_update_turn_label(true)
	_update_scoreboard()
	_start_timer()


## Siguiente equipo, en orden, que todavía no ha intentado esta pregunta (-1 si no queda ninguno).
func _next_untried_team() -> int:
	for k in range(1, team_count):
		var t: int = (current_team + k) % team_count
		if not tried_teams.has(t):
			return t
	return -1


func _on_next_pressed() -> void:
	Audio.play_sfx("click")
	if consulting:
		_end_consult()
		return
	if questions.is_empty():
		_go_to_menu()
		return

	current_index += 1
	if current_index >= questions.size():
		GameSession.correct_answers = correct_count
		GameSession.points = points_total
		GameSession.total_questions = questions.size()
		GameSession.best_streak = best_streak
		GameSession.team_scores = team_scores.duplicate()
		_save_stats()
		UIFX.change_scene(get_tree(), RESULTS_SCENE)
	else:
		_show_question()


# ---------- Nivel y puntos ----------

func _individual_score_text() -> String:
	return "Aciertos: %d  ·  Puntos: %d" % [correct_count, points_total]


## Insignia de color con el nivel de la pregunta y lo que vale.
func _update_level_badge() -> void:
	var difficulty := str(current_question.get("difficulty", ""))
	if difficulty == "":
		level_badge.visible = false
		return
	level_badge.visible = true

	var color := GameSession.difficulty_color(difficulty)
	level_badge.text = "Nivel: %s  ·  %d pts" % [GameSession.difficulty_name(difficulty), GameSession.points_for(difficulty)]

	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.border_color = color.darkened(0.45)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	level_badge.add_theme_stylebox_override("normal", sb)
	level_badge.add_theme_color_override("font_color", Color("#101820") if color.get_luminance() > 0.55 else Color.WHITE)

	# La insignia aparece con rebote solo cuando cambia la pregunta
	if _badge_index != current_index:
		_badge_index = current_index
		UIFX.pop_in(level_badge, 0.1, 0.3)


# ---------- Estadísticas ----------

func _record_answer(is_correct: bool, timed_out: bool) -> void:
	var topic := str(current_question.get("topic", "Sin tema"))
	var entry: Dictionary = topic_results.get(topic, {"answered": 0, "correct": 0})
	entry["answered"] = int(entry["answered"]) + 1
	if is_correct:
		entry["correct"] = int(entry["correct"]) + 1
	topic_results[topic] = entry

	if not timed_out:
		answer_time_total += float(Time.get_ticks_msec() - question_start_msec) / 1000.0
		timed_answers += 1


func _save_stats() -> void:
	var topics: Array = []
	for q in questions:
		var t := str(q.get("topic", ""))
		if t != "" and not topics.has(t):
			topics.append(t)

	var game: Dictionary = {
		"mode": "teams" if team_mode else "single",
		"total": questions.size(),
		"topics": topics,
		"lifelines": lifelines_total_used,
	}

	if team_mode:
		var teams: Array = []
		for t in team_count:
			teams.append({"name": _team_name(t), "score": int(team_scores[t])})
		game["teams"] = teams
	else:
		game["correct"] = correct_count
		game["best_streak"] = best_streak
		game["topic_results"] = topic_results
		game["answer_time_total"] = answer_time_total
		game["timed_answers"] = timed_answers

	StatsManager.record_game(game)


# ---------- Marcador y turnos ----------

func _team_name(t: int) -> String:
	if t >= 0 and t < GameSession.team_names.size():
		return str(GameSession.team_names[t])
	return "Equipo %d" % (t + 1)


func _team_color(t: int) -> Color:
	return GameSession.TEAM_COLORS[t % GameSession.TEAM_COLORS.size()]


func _build_scoreboard() -> void:
	for t in team_count:
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var label := Label.new()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var base_size := 28 if team_count <= 3 else 24
		if presenter:
			base_size = 38 if team_count <= 3 else 30
		label.add_theme_font_size_override("font_size", base_size)

		panel.add_child(label)
		score_bar.add_child(panel)
		score_panels.append(panel)
		score_labels.append(label)


func _update_scoreboard() -> void:
	for t in team_count:
		var active: bool = t == current_team
		var color := _team_color(t)

		var sb := StyleBoxFlat.new()
		sb.bg_color = color.darkened(0.2) if active else COLOR_PANEL
		sb.border_color = color
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(12)
		sb.content_margin_left = 14
		sb.content_margin_right = 14
		sb.content_margin_top = 8
		sb.content_margin_bottom = 8

		var panel := score_panels[t] as PanelContainer
		panel.add_theme_stylebox_override("panel", sb)
		panel.modulate.a = 1.0 if active else 0.65

		var label := score_labels[t] as Label
		label.text = "%s · %d" % [_team_name(t), int(team_scores[t])]


func _update_turn_label(is_rebound: bool) -> void:
	var team_name := _team_name(current_team)
	if is_rebound:
		turn_label.text = "Rebote para %s" % team_name
	else:
		turn_label.text = "Turno de %s · Jugador %d" % [team_name, current_player]
	turn_label.add_theme_color_override("font_color", _team_color(current_team).lightened(0.25))


# ---------- Comodines ----------

func _setup_lifelines() -> void:
	lifelines_available.clear()
	match GameSession.lifelines_mode:
		1:
			lifelines_available = ["fifty", "time"]
		2:
			lifelines_available = ["fifty", "time", "call", "public"]
	if GameSession.time_per_question <= 0:
		lifelines_available.erase("time")  # "Más tiempo" necesita cronómetro

	lifelines_used.clear()
	for i in maxi(team_count, 1):
		lifelines_used.append({})

	for child in lifeline_row.get_children():
		lifeline_row.remove_child(child)
		child.queue_free()
	lifeline_buttons.clear()

	lifeline_row.custom_minimum_size = Vector2(0, 76 if presenter else 70)
	for id in lifelines_available:
		var b := Button.new()
		b.text = "%s  [%s]" % [LIFELINE_NAMES[id], LIFELINE_KEYS[id]]
		b.custom_minimum_size = Vector2(260 if presenter else 190, 76 if presenter else 64)
		b.add_theme_font_size_override("font_size", 30 if presenter else 22)
		b.pressed.connect(_use_lifeline.bind(id))
		UIFX.setup_button(b)
		lifeline_row.add_child(b)
		lifeline_buttons[id] = b


## Dueño de los comodines: el equipo en turno (o el jugador único).
func _owner() -> int:
	return current_team if team_mode else 0


func _refresh_lifelines() -> void:
	if lifelines_available.is_empty():
		return
	lifeline_row.visible = not answered and not consulting
	var used: Dictionary = lifelines_used[_owner()]
	for id in lifeline_buttons:
		var b := lifeline_buttons[id] as Button
		var usable: bool = not used.has(id) and _lifeline_possible(id)
		b.disabled = not usable
		_paint_lifeline(b, usable)


func _lifeline_possible(id: String) -> bool:
	match id:
		"fifty":
			return current_question.get("type", "") == "multiple_choice" and _wrong_candidates().size() >= 2
		"time":
			return GameSession.time_per_question > 0
	return true


## Posiciones de opciones incorrectas que siguen activas.
func _wrong_candidates() -> Array:
	var result: Array = []
	var correct_original: int = int(current_question.get("correct", 0))
	for i in answers_box.get_child_count():
		var b := answers_box.get_child(i) as Button
		if int(display_order[i]) != correct_original and not b.disabled:
			result.append(i)
	return result


func _use_lifeline(id: String) -> void:
	if answered or consulting or not lifeline_buttons.has(id):
		return
	var used: Dictionary = lifelines_used[_owner()]
	if used.has(id) or not _lifeline_possible(id):
		return

	used[id] = true
	lifelines_total_used += 1
	Audio.play_sfx("click")

	match id:
		"fifty":
			_lifeline_fifty()
		"time":
			_lifeline_time()
		"call":
			_lifeline_call()
		"public":
			_lifeline_public()

	_refresh_lifelines()


func _lifeline_fifty() -> void:
	var candidates := _wrong_candidates()
	candidates.shuffle()
	for k in 2:
		var i: int = candidates[k]
		var b := answers_box.get_child(i) as Button
		hidden_options.append(i)
		b.disabled = true
		_paint_button(b, COLOR_NEUTRAL)
		b.modulate.a = 0.35
	_lifeline_message("50/50: se eliminaron dos respuestas incorrectas.")


func _lifeline_time() -> void:
	time_total += LIFELINE_EXTRA_TIME
	time_left += LIFELINE_EXTRA_TIME
	timer_bar.max_value = time_total
	timer_bar.value = time_left
	last_tick_sec = ceili(time_left)
	_lifeline_message("+%d segundos." % int(LIFELINE_EXTRA_TIME))


func _lifeline_call() -> void:
	if GameSession.call_mode == "pause":
		# Se congela el tiempo y alguien real puede consultar durante 30 s
		consulting = true
		consult_left = CALL_PAUSE_SECONDS
		next_button.text = "Terminar llamada"
		next_button.visible = true
		next_button.grab_focus()
	else:
		_virtual_friend()


func _end_consult() -> void:
	consulting = false
	feedback_label.text = ""
	next_button.visible = false
	next_button.text = "Siguiente"
	Audio.play_sfx("click")
	_refresh_lifelines()


## Amigo virtual: acierta con más probabilidad en preguntas fáciles que en difíciles.
func _virtual_friend() -> void:
	var chances := {"facil": 0.90, "media": 0.75, "dificil": 0.55, "experto": 0.40}
	var p_correct: float = float(chances.get(str(current_question.get("difficulty", "media")), 0.7))
	var correct_original: int = int(current_question.get("correct", 0))
	var options: Array = current_question.get("options", [])

	var correct_shown := -1
	var wrong_shown: Array = []
	for i in answers_box.get_child_count():
		if (answers_box.get_child(i) as Button).disabled:
			continue
		if int(display_order[i]) == correct_original:
			correct_shown = i
		else:
			wrong_shown.append(i)

	var friend: int = correct_shown
	if randf() > p_correct and not wrong_shown.is_empty():
		friend = int(wrong_shown[randi() % wrong_shown.size()])

	var phrases := ["Estoy casi seguro de que es", "Me suena que es", "Yo diría que es", "Creo que es"]
	var option_text := str(options[int(display_order[friend])])
	var answer_text := option_text
	if current_question.get("type", "") != "true_false":
		answer_text = "la %s (%s)" % [LETTERS[friend], option_text]
	_lifeline_message("Tu amigo dice: «%s %s»" % [phrases[randi() % phrases.size()], answer_text])


## Pregunta al público: porcentajes simulados, más fiables en preguntas fáciles.
func _lifeline_public() -> void:
	var bases := {"facil": 0.72, "media": 0.58, "dificil": 0.42, "experto": 0.32}
	var base: float = float(bases.get(str(current_question.get("difficulty", "media")), 0.55))
	var p_correct := clampf(base + randf_range(-0.10, 0.10), 0.15, 0.92)
	var correct_original: int = int(current_question.get("correct", 0))

	var visible_idx: Array = []
	var correct_pos := -1
	for i in answers_box.get_child_count():
		if (answers_box.get_child(i) as Button).disabled:
			continue
		visible_idx.append(i)
		if int(display_order[i]) == correct_original:
			correct_pos = visible_idx.size() - 1

	var weights: Array = []
	var weights_total := 0.0
	for k in visible_idx.size():
		var w := 0.0
		if k != correct_pos:
			w = randf_range(0.2, 1.0)
		weights.append(w)
		weights_total += w

	var percents: Array = []
	var sum := 0
	for k in visible_idx.size():
		var pct := roundi(p_correct * 100.0)
		if k != correct_pos:
			pct = roundi((1.0 - p_correct) * 100.0 * float(weights[k]) / maxf(weights_total, 0.001))
		percents.append(pct)
		sum += pct
	if correct_pos >= 0:
		percents[correct_pos] = maxi(int(percents[correct_pos]) + (100 - sum), 0)  # que sume 100

	for k in visible_idx.size():
		var b := answers_box.get_child(int(visible_idx[k])) as Button
		var pct: int = int(percents[k])
		b.text += "    —  %d %%" % pct
		_add_percent_bar(b, pct)
	_lifeline_message("Resultado de la pregunta al público.")


func _add_percent_bar(b: Button, pct: int) -> void:
	var bar := ColorRect.new()
	bar.color = Color(COLOR_LIFELINE.r, COLOR_LIFELINE.g, COLOR_LIFELINE.b, 0.9)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.anchor_left = 0.0
	bar.anchor_top = 1.0
	bar.anchor_right = float(pct) / 100.0
	bar.anchor_bottom = 1.0
	bar.offset_left = 0.0
	bar.offset_right = 0.0
	bar.offset_top = -9.0
	bar.offset_bottom = -3.0
	b.add_child(bar)


func _lifeline_message(text: String) -> void:
	feedback_label.text = text
	feedback_label.add_theme_color_override("font_color", COLOR_LIFELINE)


func _paint_lifeline(b: Button, usable: bool) -> void:
	_paint_button(b, COLOR_LIFELINE if usable else COLOR_NEUTRAL)
	var text_color := Color("#101820") if usable else Color(1, 1, 1, 0.45)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(c, text_color)


# ---------- Modo presentador ----------

## Letra grande, sin barra superior, fondo animado y destello de acierto/error.
func _apply_presenter_layout() -> void:
	content.custom_minimum_size = Vector2(1700, 1000 if team_mode else 940)
	content.add_theme_constant_override("separation", 10)
	answers_box.add_theme_constant_override("separation", 10)
	top_bar.visible = false  # Esc vuelve al menú

	answer_height = 76
	question_panel.custom_minimum_size = Vector2(0, 250)
	topic_label.add_theme_font_size_override("font_size", 30)
	level_badge.add_theme_font_size_override("font_size", 26)
	question_label.add_theme_font_size_override("font_size", 56)
	feedback_label.add_theme_font_size_override("font_size", 32)
	feedback_label.custom_minimum_size = Vector2(0, 120)
	turn_label.add_theme_font_size_override("font_size", 44)
	timer_bar.custom_minimum_size = Vector2(0, 20)
	next_button.custom_minimum_size = Vector2(440, 76)
	next_button.add_theme_font_size_override("font_size", 34)

	# Destello a pantalla completa al responder
	flash = ColorRect.new()
	flash.color = Color(1, 1, 1, 0)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _flash(color: Color) -> void:
	if flash == null:
		return
	flash.color = Color(color.r, color.g, color.b, 0.28)
	create_tween().tween_property(flash, "color:a", 0.0, 0.7)


## Texto sobre la pregunta. En modo presentador incluye el avance (y los aciertos en individual).
func _topic_text() -> String:
	var topic := str(current_question.get("topic", ""))
	if not presenter:
		return topic
	var difficulty := str(current_question.get("difficulty", ""))
	var text := "%s  ·  Pregunta %d/%d" % [topic, current_index + 1, questions.size()]
	if difficulty != "":
		text += "  ·  %s (%d pts)" % [GameSession.difficulty_name(difficulty), GameSession.points_for(difficulty)]
	if not team_mode:
		text += "  ·  Aciertos: %d" % correct_count
	return text


## "¡Equipo X toma la delantera!" cuando un equipo pasa a liderar en solitario.
func _leader_message() -> String:
	var best := -1
	var leaders: Array = []
	for t in team_count:
		var s := int(team_scores[t])
		if s > best:
			best = s
			leaders = [t]
		elif s == best:
			leaders.append(t)

	var new_leader := -1
	if best > 0 and leaders.size() == 1:
		new_leader = int(leaders[0])

	var text := ""
	if new_leader != -1 and new_leader != last_leader:
		text = "  ·  ¡%s toma la delantera!" % _team_name(new_leader)
	last_leader = new_leader
	return text


# ---------- Utilidades ----------

func _paint_button(b: Button, color: Color) -> void:
	UIFX.paint_button(b, color)


func _go_to_menu() -> void:
	UIFX.change_scene(get_tree(), MENU_SCENE)


# Atajos de teclado: A-D o 1-4 para responder, Esc para volver al menú
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return

	if key.keycode == KEY_ESCAPE:
		_go_to_menu()
		return

	if answered or questions.is_empty():
		return

	var index := -1
	match key.keycode:
		KEY_A, KEY_1, KEY_KP_1:
			index = 0
		KEY_B, KEY_2, KEY_KP_2:
			index = 1
		KEY_C, KEY_3, KEY_KP_3:
			index = 2
		KEY_D, KEY_4, KEY_KP_4:
			index = 3
		KEY_Q:
			_use_lifeline("fifty")
		KEY_W:
			_use_lifeline("time")
		KEY_E:
			_use_lifeline("call")
		KEY_R:
			_use_lifeline("public")

	if index >= 0 and index < answers_box.get_child_count():
		_on_answer_pressed(index)
