class_name FlagPublic
extends Control
## Pantalla pública para Adivina la Bandera (modo presentador).
## Se muestra en segundo monitor, sin controles de presentador.

signal pause_requested

const RESULTS_SCENE := "res://Scenes/Game/Results.tscn"

const COLOR_CORRECT := Color("#43A047")
const COLOR_WRONG := Color("#E53935")
const COLOR_NEUTRAL := Color("#2A3B4A")
const COLOR_TEXT_CORRECT := Color("#66BB6A")
const COLOR_TEXT_WRONG := Color("#EF5350")
const COLOR_TIMER := Color("#1E88E5")
const COLOR_TIMER_LOW := Color("#E53935")
const COLOR_PANEL := Color("#1B2A38")
const LETTERS := "ABCD"
const ANSWER_HEIGHT := 64

@onready var content: VBoxContainer = %Content
@onready var progress_label: Label = %ProgressLabel
@onready var score_bar: HBoxContainer = %ScoreBar
@onready var turn_label: Label = %TurnLabel
@onready var level_badge: Label = %LevelBadge
@onready var question_label: Label = %QuestionLabel
@onready var flag_texture: TextureRect = %FlagTexture
@onready var answers_box: VBoxContainer = %AnswersBox
@onready var feedback_label: Label = %FeedbackLabel
@onready var timer_bar: ProgressBar = %TimerBar
@onready var top_bar: HBoxContainer = %TopBar
@onready var question_panel: PanelContainer = %QuestionPanel
@onready var pause_overlay: ColorRect = %PauseOverlay
@onready var pause_label: Label = %PauseLabel

var session: FlagSession
var questions: Array = []
var current_index: int = 0
var current_question: Dictionary = {}
var display_order: Array = []
var answered: bool = false

# Modo individual
var correct_count: int = 0
var points_total: int = 0
var streak: int = 0
var best_streak: int = 0

# Modo por equipos
var team_mode: bool = false
var team_count: int = 0
var team_scores: Array = []
var team_questions_started: Array = []
var current_team: int = 0
var current_player: int = 1
var tried_teams: Array = []
var score_panels: Array = []
var score_labels: Array = []

# Cronómetro
var time_total: float = 0.0
var time_left: float = 0.0
var timer_running: bool = false
var last_tick_sec: int = -1

# Comodines
var hidden_options: Array = []
var consulting: bool = false


func _ready() -> void:
	Audio.play_music("game")
	UIFX.setup_buttons(self)
	BackgroundFX.add_to(self, true)

	session.changed.connect(_on_session_changed)
	session.question_changed.connect(_on_question_changed)

	# Leer configuración desde FlagConfig
	team_mode = FlagConfig.team_mode and FlagConfig.team_names.size() >= 2
	team_count = FlagConfig.team_names.size() if team_mode else 0

	# Usar las preguntas ya cargadas y mezcladas por la sesión
	questions = session.questions

	if questions.is_empty():
		score_bar.visible = false
		turn_label.visible = false
		progress_label.text = ""
		question_label.text = "No se encontraron preguntas de banderas.\nRevisa la carpeta Data/Questions/."
		return

	content.custom_minimum_size = Vector2(1200, 980 if team_mode else 880)
	_apply_public_layout()
	score_bar.visible = team_mode
	turn_label.visible = team_mode

	if team_mode:
		team_scores.resize(team_count)
		team_scores.fill(0)
		team_questions_started.resize(team_count)
		team_questions_started.fill(0)
		_build_scoreboard()

	# Obtener la pregunta actual de la sesión
	_on_session_changed()


var _pause_shown: bool = false


func _process(delta: float) -> void:
	# Pausa (sincronizada con la sesión)
	var want_pause := session.paused
	if want_pause != _pause_shown:
		_pause_shown = want_pause
		show_pause_overlay(want_pause)

	if not timer_running or session.paused:
		return

	time_left = maxf(time_left - delta, 0.0)
	timer_bar.value = time_left

	# Tic de cuenta regresiva en los últimos 5 segundos
	var sec := int(ceil(time_left))
	if sec != last_tick_sec:
		last_tick_sec = sec
		if sec >= 1 and sec <= 5:
			Audio.play_sfx("tick")

	var fill := timer_bar.get_theme_stylebox("fill") as StyleBoxFlat
	if fill:
		fill.bg_color = COLOR_TIMER_LOW if time_left <= time_total * 0.25 else COLOR_TIMER

	if time_left <= 0.0:
		# En modo público no hacemos nada cuando se acaba el tiempo,
		# la sesión se encarga de avanzar
		pass


# ---------- Sincronización con la sesión ----------

func _on_session_changed() -> void:
	# Juego terminado: mostrar resultados en pantalla pública
	if session.finished:
		question_label.text = "¡Juego terminado!"
		question_label.add_theme_color_override("font_color", Color("#FFD54F"))
		question_label.add_theme_font_size_override("font_size", 48)
		flag_texture.texture = null
		timer_bar.visible = false
		progress_label.text = ""
		feedback_label.text = ""

		# Encontrar ganador
		var final_scores = session.scores
		var best_score = -999
		var best_team = 0
		for i in range(final_scores.size()):
			if final_scores[i] > best_score:
				best_score = final_scores[i]
				best_team = i

		var opts = ["Ganador: %s" % FlagConfig.team_names[best_team], "Puntuación: %d" % best_score, "", ""]
		for i in range(4):
			if i < answers_box.get_child_count():
				var b := answers_box.get_child(i) as Button
				b.text = opts[i]
				b.add_theme_font_size_override("font_size", 32)
				if i == 0:
					_paint_button(b, Color("#FFD54F"))
				else:
					_paint_button(b, Color("#546E7A"))
			elif i == 0:
				# Crear botones si no existen
				var b := Button.new()
				b.custom_minimum_size = Vector2(0, ANSWER_HEIGHT)
				b.alignment = HORIZONTAL_ALIGNMENT_LEFT
				b.add_theme_font_size_override("font_size", 32)
				b.disabled = true
				b.text = opts[i]
				if i == 0:
					_paint_button(b, Color("#FFD54F"))
				else:
					_paint_button(b, Color("#546E7A"))
				answers_box.add_child(b)
		return

	var q = session.get_current_question()
	if not q:
		return

	current_question = q
	current_index = session.current_index
	answered = session.question_state != "answering"

	progress_label.text = "Pregunta %d / %d" % [current_index + 1, questions.size()]
	# En modo individual, el score se ve en la barra superior (top_bar)
	# En modo equipos, usa score_bar con paneles por equipo
	_update_level_badge()
	question_label.text = str(q.get("question", "¿De qué país es esta bandera?"))
	feedback_label.text = ""

	# Sincronizar puntuaciones del equipo desde la sesión
	if team_mode:
		team_scores = session.scores.duplicate()
		_update_scoreboard()

	# Cargar imagen de la bandera
	var tex: Texture2D = null
	if q.has("image") and q["image"] != "":
		tex = load(q["image"])

	# Si no hay imagen en el JSON o falla la carga, intentar auto-detectar por país
	if not tex:
		var correct_idx: int = int(q.get("correct", 0))
		var options: Array = q.get("options", [])
		if correct_idx < options.size():
			var country_name: String = str(options[correct_idx])
			var code: String = _country_name_to_code(country_name)
			tex = FlagRenderer.get_flag_texture(code)

	flag_texture.texture = tex

	# Limpiar respuestas anteriores
	for child in answers_box.get_children():
		answers_box.remove_child(child)
		child.queue_free()

	var options: Array = q.get("options", [])
	var is_true_false: bool = q.get("type", "") == "true_false"

	# Usar el mismo orden mezclado que la consola (desde la sesión)
	display_order = session.display_orders[session.current_index] if session.current_index < session.display_orders.size() else range(options.size())

	for i in display_order.size():
		var option_text: String = str(options[display_order[i]])
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, ANSWER_HEIGHT)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 28)
		if is_true_false:
			b.text = option_text
		else:
			b.text = "%s)  %s" % [LETTERS[i], option_text]
		b.disabled = true  # En pantalla pública los botones están deshabilitados
		answers_box.add_child(b)

	# Colorear botones según estado
	var correct_original: int = int(q.get("correct", 0))
	var state := session.question_state
	var selected_original: int = session.selected_option
	for i in answers_box.get_child_count():
		var b := answers_box.get_child(i) as Button
		var opt_original := int(display_order[i])
		var color := COLOR_NEUTRAL
		if state == "revealed" or state == "finished":
			if opt_original == correct_original:
				color = COLOR_CORRECT  # Respuesta correcta en verde
			elif opt_original == selected_original and selected_original != correct_original:
				color = COLOR_WRONG  # Respuesta elegida (incorrecta) en rojo
		_paint_button(b, color)

	if team_mode:
		current_team = session.current_team
		current_player = 1  # FlagSession no tiene current_player, usamos 1 por defecto
		_update_turn_label(false)
		_update_scoreboard()

	_start_timer()

	# Entrada animada
	UIFX.pop_in(question_label, 0.0, 0.3)
	UIFX.stagger_in(answers_box.get_children(), 0.07, 0.1)


func _on_question_changed(index: int) -> void:
	# La sesión ya actualizó el estado, _on_session_changed se disparará via changed signal
	pass


# ---------- Temporizador ----------

func _start_timer() -> void:
	if FlagConfig.time_per_question > 0:
		time_total = float(FlagConfig.time_per_question)
		time_left = time_total
		timer_bar.max_value = time_total
		timer_bar.value = time_total
		timer_bar.visible = true
		timer_running = true
		last_tick_sec = -1
	else:
		timer_bar.visible = false
		timer_running = false


# ---------- Marcador y turnos ----------

func _individual_score_text() -> String:
	return "Aciertos: %d  ·  Puntos: %d" % [correct_count, points_total]


func _update_level_badge() -> void:
	var difficulty := str(current_question.get("difficulty", ""))
	if difficulty == "":
		level_badge.visible = false
		return
	level_badge.visible = true

	var color := FlagConfig.difficulty_color(difficulty)
	level_badge.text = "Nivel: %s" % [FlagConfig.difficulty_name(difficulty)]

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


func _team_name(t: int) -> String:
	if t >= 0 and t < FlagConfig.team_names.size():
		return str(FlagConfig.team_names[t])
	return "Equipo %d" % (t + 1)


func _team_color(t: int) -> Color:
	return FlagConfig.TEAM_COLORS[t % FlagConfig.TEAM_COLORS.size()]


func _build_scoreboard() -> void:
	for t in team_count:
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var label := Label.new()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var base_size := 28 if team_count <= 3 else 24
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


# ---------- Modo público (pantalla completa) ----------

func _apply_public_layout() -> void:
	content.custom_minimum_size = Vector2(1700, 1000 if team_mode else 940)
	content.add_theme_constant_override("separation", 10)
	answers_box.add_theme_constant_override("separation", 10)
	top_bar.visible = false

	question_panel.custom_minimum_size = Vector2(0, 250)
	level_badge.add_theme_font_size_override("font_size", 26)
	question_label.add_theme_font_size_override("font_size", 56)
	feedback_label.add_theme_font_size_override("font_size", 32)
	feedback_label.custom_minimum_size = Vector2(0, 120)
	turn_label.add_theme_font_size_override("font_size", 44)
	timer_bar.custom_minimum_size = Vector2(0, 20)


# ---------- Utilidades ----------

func _paint_button(b: Button, color: Color) -> void:
	UIFX.paint_button(b, color)


func show_pause_overlay(show: bool) -> void:
	pause_overlay.visible = show
	if show:
		pause_overlay.modulate.a = 0.0
		var tween = create_tween()
		tween.tween_property(pause_overlay, "modulate:a", 1.0, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		var tween = create_tween()
		tween.tween_property(pause_overlay, "modulate:a", 0.0, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.finished.connect(func(): pause_overlay.visible = false)

func _country_name_to_code(name: String) -> String:
	## Convierte nombre de país (español) a código ISO de 2 letras
	var names: Dictionary = {
		"españa": "es", "francia": "fr", "italia": "it", "portugal": "pt",
		"alemania": "de", "reino unido": "gb", "uk": "gb",
		"estados unidos": "us", "eeuu": "us", "ee. uu.": "us", "canadá": "ca", "canada": "ca", "méxico": "mx", "mexico": "mx",
		"brasil": "br", "argentina": "ar", "chile": "cl", "colombia": "co",
		"perú": "pe", "peru": "pe", "venezuela": "ve", "uruguay": "uy", "paraguay": "py",
		"bolivia": "bo", "ecuador": "ec", "costa rica": "cr", "panamá": "pa", "panama": "pa",
		"cuba": "cu", "república dominicana": "do", "republica dominicana": "do", "puerto rico": "pr",
		"japón": "jp", "japon": "jp", "china": "cn", "corea del sur": "kr", "corea del norte": "kp",
		"india": "in", "australia": "au", "nueva zelanda": "nz",
		"sudáfrica": "za", "sudafrica": "za", "egipto": "eg", "marruecos": "ma", "nigeria": "ng",
		"kenia": "ke", "etiopía": "et", "etiopia": "et", "ghana": "gh", "tanzania": "tz",
		"rusia": "ru", "turquía": "tr", "turquia": "tr", "arabia saudita": "sa", "irán": "ir", "iran": "ir",
		"israel": "il", "irak": "iq", "afganistán": "af", "afganistan": "af", "pakistán": "pk", "pakistan": "pk",
		"bangladés": "bd", "banglades": "bd", "tailandia": "th", "vietnam": "vn", "filipinas": "ph",
		"indonesia": "id", "malasia": "my", "singapur": "sg", "taiwán": "tw", "taiwan": "tw",
		"hong kong": "hk", "macao": "mo", "suiza": "ch", "austria": "at",
		"bélgica": "be", "belgica": "be", "países bajos": "nl", "paises bajos": "nl", "polonia": "pl",
		"república checa": "cz", "republica checa": "cz", "eslovaquia": "sk", "hungría": "hu", "hungria": "hu",
		"rumanía": "ro", "rumania": "ro", "bulgaria": "bg", "croacia": "hr", "serbia": "rs",
		"eslovenia": "si", "bosnia": "ba", "montenegro": "me", "macedonia": "mk", "albania": "al",
		"grecia": "gr", "chipre": "cy", "malta": "mt", "irlanda": "ie", "islandia": "is",
		"noruega": "no", "suecia": "se", "finlandia": "fi", "dinamarca": "dk",
		"estonia": "ee", "letonia": "lv", "lituania": "lt", "luxemburgo": "lu",
		"guatemala": "gt", "fiyi": "fj", "papúa nueva guinea": "pg", "papua nueva guinea": "pg",
		"nicaragua": "ni", "el salvador": "sv", "honduras": "hn",
		"belice": "bz", "guyana": "gy", "surinam": "sr", "guayana francesa": "gf",
		"trinidad y tobago": "tt", "jamaica": "jm", "barbados": "bb",
		"santa lucía": "lc", "santa lucia": "lc", "san vicente y las granadinas": "vc",
		"granada": "gd", "san cristóbal y nieves": "kn", "san cristobal y nieves": "kn",
		"dominica": "dm", "antigua y barbuda": "ag",
		"bahamas": "bs", "haití": "ht", "haiti": "ht"
	}
	var normalized := name.to_lower().strip_edges()
	return names.get(normalized, normalized.left(2))
