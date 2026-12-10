extends Control
## Consola privada del presentador (monitor de la PC).
## Abre una segunda ventana nativa con la pantalla pública (televisor/proyector)
## y ambas comparten el mismo PresenterSession.

const MENU_SCENE := "res://Scenes/Menu/MainMenu.tscn"
const PUBLIC_VIEW_PATH := "res://Scenes/Presenter/PublicView.tscn"

const COLOR_PANEL := Color("#1B2A38")
const COLOR_OFF := Color("#2A3B4A")
const COLOR_OFF_HOVER := Color("#364B5D")
const COLOR_CORRECT := Color("#43A047")
const COLOR_CORRECT_BG := Color("#1F4D2B")
const COLOR_WARN := Color("#F9A825")
const COLOR_DANGER := Color("#C62828")
const COLOR_WRONG_BG := Color("#5A2323")
const COLOR_TEXT_OK := Color("#66BB6A")
const COLOR_TEXT_BAD := Color("#EF5350")
const LETTERS := "ABCDEF"
const DIFFICULTY_NAMES := {"facil": "Fácil", "media": "Media", "dificil": "Difícil", "experto": "Experto"}

@onready var status_label: Label = %StatusLabel
@onready var music_button: Button = %MusicButton
@onready var fullscreen_button: Button = %FullscreenButton
@onready var monitor_button: Button = %MonitorButton
@onready var exit_button: Button = %ExitButton
@onready var info_label: Label = %InfoLabel
@onready var question_label: Label = %QuestionLabel
@onready var options_box: VBoxContainer = %OptionsBox
@onready var explanation_label: Label = %ExplanationLabel
@onready var public_state_label: Label = %PublicStateLabel
@onready var teams_box: VBoxContainer = %TeamsBox
@onready var prev_button: Button = %PrevButton
@onready var next_button: Button = %NextButton
@onready var reveal_button: Button = %RevealButton
@onready var pause_button: Button = %PauseButton
@onready var goto_button: Button = %GotoButton
@onready var edit_button: Button = %EditButton
@onready var finish_button: Button = %FinishButton
@onready var lifeline_bar: HBoxContainer = %LifelineBar
@onready var undo_button: Button = %UndoButton
@onready var turn_label: Label = %TurnLabel
@onready var timer_bar: ProgressBar = %TimerBar

var session: PresenterSession
var public_window: Window
var team_cards: Array = []   # un Dictionary por equipo con sus controles
var overlay: Control = null  # panel emergente (ir a pregunta, salir...)
var music_on: bool = true
var shown_scores: Array = []                # último puntaje mostrado por equipo (para animar la cuenta)
var last_index: int = -1
var lifeline_toggles: Dictionary = {}       # id -> botón que habilita/deshabilita el comodín
var all_toggle: Button = null
var end_call_button: Button = null
var toast_label: Label = null
var timer_fill: StyleBoxFlat = null
var last_tick_sec: int = -1


func _ready() -> void:
	GameSettings.ensure_loaded()
	BackgroundFX.add_to(self, true)

	var questions := QuestionLoader.get_questions(
		GameSession.topics, GameSession.question_count, GameSession.difficulty
	)
	if questions.is_empty():
		info_label.text = ""
		question_label.text = "No se encontraron preguntas.\nRevisa los temas elegidos o la carpeta Data/Questions/."
		for b in [prev_button, next_button, reveal_button, pause_button, goto_button, edit_button, undo_button, finish_button, music_button, fullscreen_button, monitor_button]:
			(b as Button).disabled = true
		exit_button.pressed.connect(_go_to_menu)
		return

	# Con "Por equipos" hay varios equipos; en individual hay un solo jugador
	var names: Array = ["Jugador"]
	if GameSession.team_mode and GameSession.team_names.size() >= 2:
		names = GameSession.team_names

	session = PresenterSession.new()
	session.setup(questions, names)
	session.changed.connect(_refresh)
	session.key_forwarded.connect(_handle_key)
	session.answered.connect(_on_answered)
	session.timed_out.connect(_on_timed_out)

	# Los botones no toman el foco: así Espacio y las flechas siempre llegan a los atajos
	for b in [prev_button, next_button, reveal_button, pause_button, goto_button, edit_button, undo_button, finish_button, music_button, fullscreen_button, monitor_button, exit_button]:
		(b as Button).focus_mode = Control.FOCUS_NONE

	UIFX.setup_buttons(self)  # los botones fijos crecen al pasar el cursor
	prev_button.pressed.connect(_on_prev_pressed)
	next_button.pressed.connect(_on_next_pressed)
	reveal_button.pressed.connect(_on_reveal_pressed)
	pause_button.pressed.connect(_on_pause_pressed)
	goto_button.pressed.connect(_open_goto_overlay)
	edit_button.pressed.connect(_open_edit_overlay)
	undo_button.pressed.connect(_on_undo_pressed)
	finish_button.pressed.connect(_open_finish_overlay)
	music_button.pressed.connect(_on_music_pressed)
	fullscreen_button.pressed.connect(_on_fullscreen_pressed)
	monitor_button.pressed.connect(_on_monitor_pressed)
	exit_button.pressed.connect(_open_exit_overlay)

	_paint_button(pause_button, COLOR_WARN)
	pause_button.add_theme_color_override("font_color", Color("#101820"))
	pause_button.add_theme_color_override("font_hover_color", Color("#101820"))
	pause_button.add_theme_color_override("font_pressed_color", Color("#101820"))

	# Cada botón de control tiene su propio color
	_paint_button(reveal_button, Color("#00897B"))
	_paint_button(goto_button, Color("#8E24AA"))
	_paint_button(edit_button, Color("#FB8C00"))
	_paint_button(undo_button, Color("#546E7A"))
	_paint_button(finish_button, Color("#E53935"))

	_build_team_cards()
	_build_lifeline_bar()
	_style_timer_bar()
	UIFX.fade_in($Margin, 0.4)
	UIFX.stagger_in(teams_box.get_children(), 0.1, 0.25)
	_open_public_window()
	_refresh()
	Audio.play_music("game")


func _exit_tree() -> void:
	# Las ventanas emergentes del resto del juego vuelven a ser internas
	if is_inside_tree():
		get_viewport().gui_embed_subwindows = true


# ---------- Ventana pública ----------

func _open_public_window() -> void:
	# Para que la pantalla pública sea una ventana del sistema (y se pueda mover a otro monitor)
	get_viewport().gui_embed_subwindows = false

	var scene := load(PUBLIC_VIEW_PATH) as PackedScene
	if scene == null:
		push_error("No se encontró " + PUBLIC_VIEW_PATH)
		return

	var view := scene.instantiate()
	view.session = session

	public_window = Window.new()
	public_window.title = "Quiz Game — Pantalla pública"
	public_window.size = Vector2i(1280, 720)
	# La vista está diseñada a 1920x1080 y se escala a cualquier tamaño de ventana
	public_window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	public_window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	public_window.content_scale_size = Vector2i(1920, 1080)
	public_window.close_requested.connect(_on_public_close_requested)
	public_window.add_child(view)
	add_child(public_window)

	await get_tree().process_frame
	_place_public_window()
	_refresh_window_info()


func _place_public_window() -> void:
	var screens := DisplayServer.get_screen_count()
	if screens > 1:
		# Con dos pantallas, la pública va a pantalla completa en el otro monitor
		var main_screen := DisplayServer.window_get_current_screen()
		public_window.current_screen = (main_screen + 1) % screens
		public_window.mode = Window.MODE_FULLSCREEN
	else:
		public_window.mode = Window.MODE_WINDOWED
		public_window.position = Vector2i(80, 80)


func _on_public_close_requested() -> void:
	public_window.hide()
	_refresh_window_info()


func _on_fullscreen_pressed() -> void:
	if public_window == null:
		return
	if not public_window.visible:
		public_window.show()
		_place_public_window()
	elif public_window.mode == Window.MODE_FULLSCREEN:
		public_window.mode = Window.MODE_WINDOWED
	else:
		public_window.mode = Window.MODE_FULLSCREEN
	_refresh_window_info()


func _on_monitor_pressed() -> void:
	var screens := DisplayServer.get_screen_count()
	if public_window == null or screens < 2 or not public_window.visible:
		return
	var was_fullscreen := public_window.mode == Window.MODE_FULLSCREEN
	public_window.mode = Window.MODE_WINDOWED
	await get_tree().process_frame
	public_window.current_screen = (public_window.current_screen + 1) % screens
	if was_fullscreen:
		await get_tree().process_frame
		public_window.mode = Window.MODE_FULLSCREEN
	_refresh_window_info()


func _refresh_window_info() -> void:
	if public_window == null:
		return
	var screens := DisplayServer.get_screen_count()
	monitor_button.disabled = screens < 2 or not public_window.visible
	monitor_button.modulate.a = 0.4 if monitor_button.disabled else 1.0

	if not public_window.visible:
		status_label.text = "Pantalla pública cerrada"
		fullscreen_button.text = "Abrir pantalla pública"
		return

	var is_full := public_window.mode == Window.MODE_FULLSCREEN
	fullscreen_button.text = "Pública: ventana" if is_full else "Pública: pantalla completa"
	status_label.text = "Pública: %s · monitor %d de %d" % [
		"pantalla completa" if is_full else "ventana", public_window.current_screen + 1, screens
	]


# ---------- Actualizar la consola ----------

func _refresh() -> void:
	var q := session.current()
	var total := session.questions.size()

	info_label.text = "Pregunta %d / %d  ·  %s  ·  %s (%d pts)" % [
		session.index + 1, total, str(q.get("topic", "")),
		str(DIFFICULTY_NAMES.get(str(q.get("difficulty", "")), "Sin dificultad")),
		session.points_for_question(session.index)
	]
	question_label.text = str(q.get("question", ""))
	_update_turn_label()
	_rebuild_options(q)
	if session.index != last_index:
		last_index = session.index
		UIFX.pop_in(question_label, 0.0, 0.3)
		UIFX.stagger_in(options_box.get_children(), 0.06, 0.05)

	var explanation := str(q.get("explanation", ""))
	explanation_label.text = ("Explicación: " + explanation) if explanation != "" else ""

	var state := "respuesta VISIBLE" if session.answer_revealed else "respuesta oculta"
	if session.paused:
		state += "  ·  EN PAUSA"
	public_state_label.text = "El público ve: " + state

	reveal_button.text = "Ocultar (Espacio)" if session.answer_revealed else "Revelar (Espacio)"
	pause_button.text = "Continuar (P)" if session.paused else "Pausar (P)"
	_set_enabled(prev_button, session.index > 0)
	_set_enabled(next_button, session.index < total - 1)
	_set_enabled(undo_button, not session.attempts_of(session.index).is_empty())

	_update_lifeline_bar()
	_update_team_cards()


func _set_enabled(b: Button, enabled: bool) -> void:
	b.disabled = not enabled
	b.modulate.a = 1.0 if enabled else 0.4


func _rebuild_options(q: Dictionary) -> void:
	for c in options_box.get_children():
		options_box.remove_child(c)
		c.queue_free()

	var options: Array = q.get("options", [])
	var correct: int = int(q.get("correct", 0))
	var is_true_false: bool = str(q.get("type", "")) == "true_false"
	var hidden: Array = session.effects_of(session.index).get("fifty", [])
	var attempts := session.attempts_of(session.index)
	var locked := session.answer_block_reason() != ""

	for i in options.size():
		var is_correct: bool = i == correct

		# ¿Qué equipos eligieron esta opción?
		var picked_by: Array = []
		var wrong_pick := false
		for a in attempts:
			if int(a["option"]) == i:
				picked_by.append(int(a["team"]))
				if not bool(a["correct"]):
					wrong_pick = true

		var text := str(options[i]) if is_true_false else "%s)  %s" % [LETTERS[i], str(options[i])]
		if is_correct:
			text += "        ← CORRECTA"
		for t in picked_by:
			if session.individual:
				text += "      [elegida]"
			else:
				text += "      [%s]" % session.team_name(t)

		var bg := COLOR_PANEL
		var border := COLOR_OFF
		if is_correct:
			bg = COLOR_CORRECT_BG
			border = COLOR_CORRECT
		if wrong_pick:
			bg = COLOR_WRONG_BG
			border = COLOR_DANGER
		elif not picked_by.is_empty():
			border = _team_color(int(picked_by[0]))

		var b := Button.new()
		b.text = text
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 58)
		b.add_theme_font_size_override("font_size", 28)
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "Clic (o tecla %s): el equipo en turno eligió esta opción" % LETTERS[i]
		_paint_option(b, bg, border)
		b.disabled = locked or hidden.has(i)
		if hidden.has(i):
			b.modulate.a = 0.35
		b.pressed.connect(_on_option_pressed.bind(i))
		UIFX.setup_button(b)
		options_box.add_child(b)


# ---------- Tarjetas de equipo ----------

func _build_team_cards() -> void:
	for t in session.team_count():
		var card := PanelContainer.new()

		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 8)

		var top := HBoxContainer.new()
		var name_label := Label.new()
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.add_theme_font_size_override("font_size", 28)
		var score_label := Label.new()
		score_label.add_theme_font_size_override("font_size", 48)
		# "Turno": elige qué equipo responde la pregunta actual
		var turn_button := Button.new()
		turn_button.text = "Turno"
		turn_button.custom_minimum_size = Vector2(84, 40)
		turn_button.add_theme_font_size_override("font_size", 18)
		turn_button.focus_mode = Control.FOCUS_NONE
		turn_button.visible = not session.individual
		turn_button.pressed.connect(_on_turn_pressed.bind(t))
		UIFX.setup_button(turn_button)

		top.add_child(turn_button)
		top.add_child(name_label)
		top.add_child(score_label)

		var bottom := HBoxContainer.new()
		bottom.add_theme_constant_override("separation", 6)

		var award := Button.new()
		award.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		award.custom_minimum_size = Vector2(0, 52)
		award.add_theme_font_size_override("font_size", 22)
		award.focus_mode = Control.FOCUS_NONE
		award.pressed.connect(_on_award_pressed.bind(t))
		UIFX.setup_button(award)
		bottom.add_child(award)

		for delta in [-10, -1, 1, 10]:
			var b := Button.new()
			b.text = "%+d" % delta
			b.custom_minimum_size = Vector2(58, 52)
			b.add_theme_font_size_override("font_size", 20)
			b.focus_mode = Control.FOCUS_NONE
			_paint_button(b, COLOR_OFF)
			b.pressed.connect(_on_adjust_pressed.bind(t, delta))
			UIFX.setup_button(b)
			bottom.add_child(b)

		# Comodines del equipo: clic = usarlo; clic en uno usado = devolverlo
		var chips := HBoxContainer.new()
		chips.add_theme_constant_override("separation", 6)
		var chip_buttons: Dictionary = {}
		for id in PresenterSession.LIFELINES:
			var chip := Button.new()
			chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			chip.custom_minimum_size = Vector2(0, 38)
			chip.add_theme_font_size_override("font_size", 16)
			chip.focus_mode = Control.FOCUS_NONE
			chip.pressed.connect(_on_lifeline_pressed.bind(t, id))
			UIFX.setup_button(chip)
			chips.add_child(chip)
			chip_buttons[id] = chip

		box.add_child(top)
		box.add_child(bottom)
		box.add_child(chips)
		card.add_child(box)
		teams_box.add_child(card)
		team_cards.append({"card": card, "name": name_label, "score": score_label, "award": award, "chips": chips, "chip_buttons": chip_buttons, "turn": turn_button})
		shown_scores.append(0)


func _update_team_cards() -> void:
	for t in team_cards.size():
		var c: Dictionary = team_cards[t]
		var color := _team_color(t)
		var is_awarded: bool = session.team_scored(session.index, t)

		var sb := StyleBoxFlat.new()
		sb.bg_color = color.darkened(0.55) if is_awarded else COLOR_PANEL
		sb.border_color = color
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(12)
		sb.content_margin_left = 14
		sb.content_margin_right = 14
		sb.content_margin_top = 10
		sb.content_margin_bottom = 10
		(c["card"] as PanelContainer).add_theme_stylebox_override("panel", sb)

		var name_label := c["name"] as Label
		name_label.text = "[%d]  %s" % [t + 1, session.team_name(t)]
		name_label.add_theme_color_override("font_color", color.lightened(0.25))
		# La puntuación sube contando y la tarjeta late
		var score_label := c["score"] as Label
		var new_score := session.score(t)
		if int(shown_scores[t]) != new_score:
			UIFX.count_to(score_label, int(shown_scores[t]), new_score, 0.5)
			UIFX.pulse(c["card"] as Control, 1.04)
			shown_scores[t] = new_score
		else:
			score_label.text = str(new_score)

		var award := c["award"] as Button
		award.text = "Acertó  (+%d)" % session.points_for_question(session.index) if is_awarded else "Acertó en esta pregunta"
		_paint_button(award, COLOR_CORRECT if is_awarded else COLOR_OFF)
		_update_chips(t, c)

		var turn_button := c["turn"] as Button
		var is_turn: bool = t == session.turn_team and not session.is_closed(session.index)
		_paint_button(turn_button, COLOR_WARN if is_turn else COLOR_OFF)
		_set_chip_text_color(turn_button, Color("#101820") if is_turn else Color.WHITE)


# ---------- Comodines ----------

## Barra "Comodines:" (izquierda): el presentador habilita o deshabilita cada comodín.
func _build_lifeline_bar() -> void:
	var title := Label.new()
	title.text = "Comodines:"
	title.modulate.a = 0.85
	title.add_theme_font_size_override("font_size", 22)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lifeline_bar.add_child(title)

	all_toggle = _make_toggle("Todos")
	all_toggle.pressed.connect(func(): session.set_all_lifelines_enabled(not session.all_lifelines_enabled()))
	lifeline_bar.add_child(all_toggle)

	for id in PresenterSession.LIFELINES:
		var b := _make_toggle(str(PresenterSession.LIFELINE_NAMES[id]))
		b.pressed.connect(_on_lifeline_toggle.bind(id))
		lifeline_bar.add_child(b)
		lifeline_toggles[id] = b

	end_call_button = _make_toggle("Terminar llamada")
	end_call_button.visible = false
	_paint_button(end_call_button, COLOR_DANGER)
	end_call_button.pressed.connect(func(): session.end_call())
	lifeline_bar.add_child(end_call_button)


func _make_toggle(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 44)
	b.add_theme_font_size_override("font_size", 20)
	b.focus_mode = Control.FOCUS_NONE
	UIFX.setup_button(b)
	return b


func _on_lifeline_toggle(id: String) -> void:
	var enabled := not bool(session.lifelines_enabled.get(id, false))
	session.set_lifeline_enabled(id, enabled)
	_toast("%s %s." % [PresenterSession.LIFELINE_NAMES[id], "habilitado" if enabled else "deshabilitado"])


func _update_lifeline_bar() -> void:
	if all_toggle == null:
		return
	var all_on := session.all_lifelines_enabled()
	all_toggle.text = "Todos: sí" if all_on else "Todos"
	_paint_button(all_toggle, COLOR_CORRECT if all_on else COLOR_OFF)

	for id in lifeline_toggles:
		var enabled := bool(session.lifelines_enabled.get(id, false))
		var b := lifeline_toggles[id] as Button
		b.text = "%s: %s" % [PresenterSession.LIFELINE_NAMES[id], "sí" if enabled else "no"]
		_paint_button(b, COLOR_CORRECT if enabled else COLOR_OFF)

	end_call_button.visible = session.call_active()


## Pinta los botones de comodín de una tarjeta de equipo según su estado.
func _update_chips(t: int, c: Dictionary) -> void:
	(c["chips"] as Control).visible = session.any_lifeline_enabled()
	var buttons: Dictionary = c["chip_buttons"]
	for id in PresenterSession.LIFELINES:
		var chip := buttons[id] as Button
		var state := session.lifeline_state(t, id)
		var base := str(PresenterSession.LIFELINE_NAMES[id])
		chip.visible = state != "disabled"
		if state == "used":
			chip.text = base + " (usado)"
			chip.tooltip_text = "Clic para devolver el comodín"
			_paint_button(chip, COLOR_OFF)
			_set_chip_text_color(chip, Color(1, 1, 1, 0.55))
		else:
			chip.text = base
			chip.tooltip_text = "Clic para usarlo en esta pregunta"
			_paint_button(chip, COLOR_WARN)
			_set_chip_text_color(chip, Color("#101820"))


func _set_chip_text_color(chip: Button, color: Color) -> void:
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		chip.add_theme_color_override(color_name, color)


func _on_lifeline_pressed(team: int, id: String) -> void:
	if session.lifeline_state(team, id) == "used":
		session.restore_lifeline(team, id)
		_toast("Se devolvió %s a %s." % [PresenterSession.LIFELINE_NAMES[id], session.team_name(team)])
		return

	var reason := session.lifeline_block_reason(team, id)
	if reason != "":
		_toast(reason)
		return

	session.use_lifeline(team, id)
	Audio.play_sfx("correct")
	_toast("%s usó %s." % [session.team_name(team), PresenterSession.LIFELINE_NAMES[id]])


## Cada cuadro: avanza el cronómetro y actualiza la cuenta regresiva de la llamada.
func _process(delta: float) -> void:
	if session == null:
		return
	session.tick(delta)

	# Barra de tiempo: ocupa siempre su lugar y solo cambia la transparencia
	var show_timer := session.has_timer() and not session.finished \
		and not session.is_closed(session.index) and not session.answer_revealed
	timer_bar.modulate.a = 1.0 if show_timer else 0.0
	if show_timer:
		timer_bar.max_value = maxf(session.time_total, 1.0)
		timer_bar.value = session.time_left
		timer_fill.bg_color = COLOR_DANGER if session.time_left <= session.time_total * 0.25 else Color("#1E88E5")

		var sec := ceili(session.time_left)
		if sec != last_tick_sec and sec >= 1 and sec <= 5 and not session.paused:
			Audio.play_sfx("tick")
		last_tick_sec = sec

	# Llamada con pausa
	if session.call_end_msec != 0:
		if session.call_active():
			public_state_label.text = "LLAMADA EN CURSO — %s — %d s" % [session.team_name(session.call_team), session.call_seconds_left()]
		else:
			session.end_call()


## Aviso breve que aparece abajo y se desvanece.
func _toast(text: String) -> void:
	if toast_label == null:
		toast_label = Label.new()
		toast_label.add_theme_font_size_override("font_size", 26)
		toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := _flat(Color("#101820"))
		sb.set_border_width_all(2)
		sb.border_color = COLOR_WARN
		sb.content_margin_left = 28
		sb.content_margin_right = 28
		sb.content_margin_top = 12
		sb.content_margin_bottom = 12
		toast_label.add_theme_stylebox_override("normal", sb)
		toast_label.anchor_left = 0.5
		toast_label.anchor_right = 0.5
		toast_label.anchor_top = 1.0
		toast_label.anchor_bottom = 1.0
		toast_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
		toast_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
		toast_label.offset_left = 0.0
		toast_label.offset_right = 0.0
		toast_label.offset_top = -110.0
		toast_label.offset_bottom = -110.0
		add_child(toast_label)

	toast_label.text = text
	if toast_label.has_meta("fx_tween"):
		var old: Tween = toast_label.get_meta("fx_tween")
		if old and old.is_valid():
			old.kill()
	toast_label.modulate.a = 0.0
	var t := toast_label.create_tween()
	toast_label.set_meta("fx_tween", t)
	t.tween_property(toast_label, "modulate:a", 1.0, 0.15)
	t.tween_interval(1.8)
	t.tween_property(toast_label, "modulate:a", 0.0, 0.4)


# ---------- Acciones ----------

func _on_prev_pressed() -> void:
	Audio.play_sfx("click")
	session.previous()


func _on_next_pressed() -> void:
	Audio.play_sfx("click")
	session.next()


func _on_reveal_pressed() -> void:
	Audio.play_sfx("click")
	session.toggle_reveal()


func _on_pause_pressed() -> void:
	Audio.play_sfx("click")
	session.toggle_pause()


func _on_award_pressed(team: int) -> void:
	session.set_award(session.index, team)
	if session.award_of(session.index) == team:
		Audio.play_sfx("correct")


func _on_adjust_pressed(team: int, delta: int) -> void:
	Audio.play_sfx("click")
	session.adjust(team, delta)


func _on_music_pressed() -> void:
	music_on = not music_on
	if music_on:
		Audio.play_music("game")
	else:
		Audio.stop_music()
	music_button.text = "Música: sí" if music_on else "Música: no"


# ---------- Responder ----------

## El presentador elige la opción que dijo el equipo en turno.
func _on_option_pressed(option: int) -> void:
	var reason := session.answer_block_reason()
	if reason != "":
		_toast(reason)
		return
	if not session.submit_answer(option):
		_toast("Esa opción no se puede elegir.")


func _on_undo_pressed() -> void:
	if session.undo_last_attempt():
		Audio.play_sfx("click")
		_toast("Se deshizo la última respuesta.")
	else:
		_toast("No hay respuestas para deshacer en esta pregunta.")


func _on_turn_pressed(team: int) -> void:
	if session.is_closed(session.index):
		_toast("La pregunta ya está resuelta. Usa «Deshacer» para corregir.")
		return
	session.set_turn(team)


func _on_answered(correct: bool) -> void:
	Audio.play_sfx("correct" if correct else "wrong")


func _on_timed_out() -> void:
	Audio.play_sfx("timeup")


## Línea de turno o resultado (arriba de las opciones).
func _update_turn_label() -> void:
	var text := session.status_text()
	var color := Color.WHITE
	if session.is_closed(session.index):
		color = COLOR_TEXT_OK if session.scorer_of(session.index) >= 0 else COLOR_TEXT_BAD
	elif text != "":
		color = _team_color(session.turn_team).lightened(0.3)
	turn_label.text = text
	turn_label.add_theme_color_override("font_color", color)


func _style_timer_bar() -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = COLOR_OFF
	bg.set_corner_radius_all(8)
	timer_fill = StyleBoxFlat.new()
	timer_fill.bg_color = Color("#1E88E5")
	timer_fill.set_corner_radius_all(8)
	timer_bar.add_theme_stylebox_override("background", bg)
	timer_bar.add_theme_stylebox_override("fill", timer_fill)
	timer_bar.modulate.a = 0.0


## Estilo de un botón de opción: color de fondo y borde, igual en todos sus estados.
## Estilo de un botón de opción: color de fondo y borde, igual en todos sus estados.
func _paint_option(b: Button, bg: Color, border: Color) -> void:
	UIFX.paint_button(b, bg, border)


# ---------- Atajos de teclado ----------
# A-D elegir la respuesta del equipo · 1-4 cambiar el turno · ← → navegar · Espacio revelar/ocultar
# P pausa · G ir a… · E editar · Z deshacer la última respuesta

func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo:
		_handle_key(key)


func _handle_key(key: InputEventKey) -> void:
	if session == null or overlay != null:
		return

	match key.keycode:
		KEY_RIGHT:
			_on_next_pressed()
		KEY_LEFT:
			_on_prev_pressed()
		KEY_SPACE:
			_on_reveal_pressed()
		KEY_P:
			_on_pause_pressed()
		KEY_G:
			_open_goto_overlay()
		KEY_E:
			_open_edit_overlay()
		KEY_Z:
			_on_undo_pressed()
		KEY_A, KEY_B, KEY_C, KEY_D:
			_on_option_pressed(int(key.keycode) - int(KEY_A))
		KEY_1, KEY_2, KEY_3, KEY_4:
			var team := int(key.keycode) - int(KEY_1)
			if team < session.team_count():
				_on_turn_pressed(team)


# ---------- Paneles emergentes ----------

func _show_overlay(content: Control) -> void:
	_close_overlay()
	overlay = Control.new()
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.add_child(content)
	center.add_child(panel)

	UIFX.setup_buttons(panel)
	UIFX.fade_in(dim, 0.2)
	UIFX.pop_in(panel, 0.0, 0.3)


func _close_overlay() -> void:
	if overlay != null:
		overlay.queue_free()
		overlay = null


func _open_goto_overlay() -> void:
	if session == null or overlay != null:
		return

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(1000, 0)
	box.add_theme_constant_override("separation", 12)

	var title := Label.new()
	title.text = "Ir a una pregunta"
	title.add_theme_font_size_override("font_size", 36)
	box.add_child(title)

	var list := ItemList.new()
	list.custom_minimum_size = Vector2(0, 520)
	list.add_theme_font_size_override("font_size", 24)
	list.allow_reselect = true
	for i in session.questions.size():
		var q: Dictionary = session.questions[i]
		var mark := "  ✔" if session.award_of(i) >= 0 else ""
		list.add_item("%d.  %s%s" % [i + 1, _short(str(q.get("question", "")), 80), mark])
	list.select(session.index)
	list.ensure_current_is_visible()
	box.add_child(list)

	var hint := Label.new()
	hint.text = "Doble clic para ir directamente. ✔ = ya tiene equipo que acertó."
	hint.modulate.a = 0.7
	hint.add_theme_font_size_override("font_size", 20)
	box.add_child(hint)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	var cancel := Button.new()
	cancel.text = "Cancelar"
	cancel.custom_minimum_size = Vector2(200, 60)
	cancel.pressed.connect(_close_overlay)
	var go := Button.new()
	go.text = "Ir"
	go.custom_minimum_size = Vector2(0, 60)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.pressed.connect(func():
		var selected := list.get_selected_items()
		_close_overlay()
		if selected.size() > 0:
			session.go_to(int(selected[0]))
	)
	list.item_activated.connect(func(i: int):
		_close_overlay()
		session.go_to(i)
	)
	buttons.add_child(cancel)
	buttons.add_child(go)
	box.add_child(buttons)

	_show_overlay(box)
	list.grab_focus()


func _open_exit_overlay() -> void:
	if overlay != null:
		return

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(700, 0)
	box.add_theme_constant_override("separation", 16)

	var title := Label.new()
	title.text = "¿Salir al menú?"
	title.add_theme_font_size_override("font_size", 36)
	box.add_child(title)

	var text := Label.new()
	text.text = "Se cerrará la pantalla pública y el marcador se perderá. Para guardar la partida en las estadísticas usa «Terminar»."
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(text)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	var cancel := Button.new()
	cancel.text = "Seguir jugando"
	cancel.custom_minimum_size = Vector2(0, 60)
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(_close_overlay)
	var leave := Button.new()
	leave.text = "Salir sin guardar"
	leave.custom_minimum_size = Vector2(300, 60)
	_paint_button(leave, COLOR_DANGER)
	leave.pressed.connect(_go_to_menu)
	buttons.add_child(cancel)
	buttons.add_child(leave)
	box.add_child(buttons)

	_show_overlay(box)


# ---------- Editar la pregunta actual ----------

func _open_edit_overlay() -> void:
	if session == null or overlay != null:
		return

	var q: Dictionary = session.current()
	var is_true_false: bool = str(q.get("type", "")) == "true_false"
	var options: Array = q.get("options", [])
	# Estado compartido con los botones (un Dictionary se pasa por referencia)
	var state := {"correct": int(q.get("correct", 0)), "library": false}

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(1000, 0)
	box.add_theme_constant_override("separation", 10)

	var title := Label.new()
	title.text = "Editar pregunta"
	title.add_theme_font_size_override("font_size", 36)
	box.add_child(title)

	box.add_child(_small_label("Enunciado"))
	var statement_edit := TextEdit.new()
	statement_edit.custom_minimum_size = Vector2(0, 110)
	statement_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	statement_edit.add_theme_font_size_override("font_size", 26)
	statement_edit.text = str(q.get("question", ""))
	_style_input(statement_edit)
	box.add_child(statement_edit)

	box.add_child(_small_label("Respuestas (pulsa el botón de la correcta)"))
	var option_edits: Array = []
	var marks: Array = []
	var repaint := func():
		for k in marks.size():
			_paint_button(marks[k], COLOR_CORRECT if k == int(state["correct"]) else COLOR_OFF)

	if is_true_false:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		for k in 2:
			var b := Button.new()
			b.text = "Verdadero" if k == 0 else "Falso"
			b.custom_minimum_size = Vector2(0, 52)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.add_theme_font_size_override("font_size", 24)
			b.pressed.connect(func():
				state["correct"] = k
				repaint.call()
			)
			row.add_child(b)
			marks.append(b)
		box.add_child(row)
	else:
		for k in 4:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)

			var mark := Button.new()
			mark.text = str(LETTERS[k])
			mark.custom_minimum_size = Vector2(64, 52)
			mark.add_theme_font_size_override("font_size", 24)
			mark.pressed.connect(func():
				state["correct"] = k
				repaint.call()
			)

			var edit := LineEdit.new()
			edit.max_length = 120
			edit.custom_minimum_size = Vector2(0, 52)
			edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			edit.add_theme_font_size_override("font_size", 24)
			edit.text = str(options[k]) if k < options.size() else ""
			_style_input(edit)

			row.add_child(mark)
			row.add_child(edit)
			box.add_child(row)
			marks.append(mark)
			option_edits.append(edit)
	repaint.call()

	box.add_child(_small_label("Explicación (solo la ve el presentador)"))
	var explanation_edit := TextEdit.new()
	explanation_edit.custom_minimum_size = Vector2(0, 80)
	explanation_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	explanation_edit.add_theme_font_size_override("font_size", 24)
	explanation_edit.text = str(q.get("explanation", ""))
	_style_input(explanation_edit)
	box.add_child(explanation_edit)

	var library_button := Button.new()
	library_button.custom_minimum_size = Vector2(0, 52)
	library_button.add_theme_font_size_override("font_size", 22)
	library_button.text = "Guardar también en mi biblioteca: No"
	_paint_button(library_button, COLOR_OFF)
	library_button.pressed.connect(func():
		state["library"] = not bool(state["library"])
		library_button.text = "Guardar también en mi biblioteca: " + ("Sí" if state["library"] else "No")
		_paint_button(library_button, COLOR_CORRECT if state["library"] else COLOR_OFF)
	)
	box.add_child(library_button)

	var status := Label.new()
	status.add_theme_font_size_override("font_size", 22)
	status.add_theme_color_override("font_color", Color("#EF5350"))
	box.add_child(status)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	var cancel := Button.new()
	cancel.text = "Cancelar"
	cancel.custom_minimum_size = Vector2(200, 60)
	cancel.pressed.connect(_close_overlay)
	var save := Button.new()
	save.text = "Guardar cambios"
	save.custom_minimum_size = Vector2(0, 60)
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save.pressed.connect(_save_edit.bind(statement_edit, option_edits, explanation_edit, state, status, is_true_false))
	buttons.add_child(cancel)
	buttons.add_child(save)
	box.add_child(buttons)

	_show_overlay(box)
	statement_edit.grab_focus()


func _save_edit(statement_edit: TextEdit, option_edits: Array, explanation_edit: TextEdit, state: Dictionary, status: Label, is_true_false: bool) -> void:
	var statement := statement_edit.text.strip_edges()
	if statement == "":
		status.text = "Escribe el enunciado."
		return

	var options: Array = []
	if is_true_false:
		options = ["Verdadero", "Falso"]
	else:
		var seen: Array = []
		for i in option_edits.size():
			var text := (option_edits[i] as LineEdit).text.strip_edges()
			if text == "":
				status.text = "Completa las 4 opciones (falta la %s)." % LETTERS[i]
				return
			if seen.has(text.to_lower()):
				status.text = "Hay dos opciones iguales: «%s»." % text
				return
			seen.append(text.to_lower())
			options.append(text)

	var edited: Dictionary = session.current().duplicate(true)
	edited["question"] = statement
	edited["options"] = options
	edited["correct"] = int(state["correct"])
	edited["explanation"] = explanation_edit.text.strip_edges()

	if bool(state["library"]):
		_save_to_library(edited)

	_close_overlay()
	session.update_question(session.index, edited)


## Guarda la pregunta editada en la biblioteca del usuario.
## Si ya era una pregunta tuya se actualiza; si era oficial se guarda como copia nueva.
func _save_to_library(q: Dictionary) -> void:
	var user_questions := QuestionLoader.load_user()
	var copy: Dictionary = q.duplicate(true)
	copy["source"] = "user"

	# Si ya existe una versión tuya con ese id (pregunta tuya, o una oficial ya editada), se actualiza
	var replaced := false
	var id := str(q.get("id", ""))
	if id != "":
		for i in user_questions.size():
			if str(user_questions[i].get("id", "")) == id:
				user_questions[i] = copy
				replaced = true
				break

	if not replaced:
		if str(q.get("source", "")) == "official":
			copy["overrides"] = true  # conserva el id: reemplaza a la oficial en lugar de duplicarla
		else:
			copy["id"] = "usr_%d_%04d" % [int(Time.get_unix_time_from_system()), randi() % 10000]
		user_questions.append(copy)

	QuestionLoader.save_user(user_questions)


# ---------- Terminar la partida ----------

func _open_finish_overlay() -> void:
	if session == null or overlay != null:
		return

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(700, 0)
	box.add_theme_constant_override("separation", 16)

	var title := Label.new()
	title.text = "¿Terminar la partida?"
	title.add_theme_font_size_override("font_size", 36)
	box.add_child(title)

	var text := Label.new()
	text.text = "Se mostrará el ranking final en ambas pantallas. Podrás volver a la partida si te equivocas."
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(text)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	var cancel := Button.new()
	cancel.text = "Seguir jugando"
	cancel.custom_minimum_size = Vector2(0, 60)
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(_close_overlay)
	var finish := Button.new()
	finish.text = "Terminar"
	finish.custom_minimum_size = Vector2(260, 60)
	finish.pressed.connect(_finish_game)
	buttons.add_child(cancel)
	buttons.add_child(finish)
	box.add_child(buttons)

	_show_overlay(box)


func _finish_game() -> void:
	session.finish()
	_open_results_overlay()


func _open_results_overlay() -> void:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(800, 0)
	box.add_theme_constant_override("separation", 14)

	var title := Label.new()
	title.text = "Resultados de la partida"
	title.add_theme_font_size_override("font_size", 40)
	box.add_child(title)

	for e in session.ranking():
		var row := Label.new()
		row.text = "%d.  %s  —  %d pts" % [int(e["rank"]), str(e["name"]), int(e["score"])]
		row.add_theme_font_size_override("font_size", 40 if int(e["rank"]) == 1 else 32)
		row.add_theme_color_override("font_color", _team_color(int(e["team"])).lightened(0.25))
		box.add_child(row)

	var winner := Label.new()
	winner.text = session.winner_text()
	winner.add_theme_font_size_override("font_size", 36)
	winner.add_theme_color_override("font_color", Color("#42A5F5"))
	box.add_child(winner)

	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)

	var back := Button.new()
	back.text = "Volver a la partida"
	back.custom_minimum_size = Vector2(0, 60)
	back.pressed.connect(func():
		_close_overlay()
		session.resume()
	)
	var save := Button.new()
	save.text = "Guardar en estadísticas y salir al menú"
	save.custom_minimum_size = Vector2(0, 60)
	save.pressed.connect(_save_and_exit)
	var leave := Button.new()
	leave.text = "Salir sin guardar"
	leave.custom_minimum_size = Vector2(0, 60)
	_paint_button(leave, COLOR_DANGER)
	leave.pressed.connect(_go_to_menu)

	buttons.add_child(back)
	buttons.add_child(save)
	buttons.add_child(leave)
	box.add_child(buttons)

	_show_overlay(box)


func _save_and_exit() -> void:
	StatsManager.record_game(session.to_stats_record())
	_go_to_menu()


# ---------- Utilidades ----------

func _small_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.modulate.a = 0.85
	label.add_theme_font_size_override("font_size", 22)
	return label


func _style_input(c: Control) -> void:
	var normal := _flat(Color("#101820"))
	normal.set_border_width_all(2)
	normal.border_color = COLOR_OFF
	var focus := _flat(Color("#101820"))
	focus.set_border_width_all(2)
	focus.border_color = Color("#42A5F5")
	c.add_theme_stylebox_override("normal", normal)
	c.add_theme_stylebox_override("focus", focus)


func _team_color(t: int) -> Color:
	return GameSession.TEAM_COLORS[t % GameSession.TEAM_COLORS.size()]


func _short(text: String, max_chars: int) -> String:
	var one_line := text.replace("\n", " ")
	if one_line.length() <= max_chars:
		return one_line
	return one_line.substr(0, max_chars - 1) + "…"


func _flat(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


func _paint_button(b: Button, color: Color) -> void:
	UIFX.paint_button(b, color)


func _go_to_menu() -> void:
	UIFX.change_scene(get_tree(), MENU_SCENE)
