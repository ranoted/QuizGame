class_name FlagConsole
extends Control
## Consola del presentador para Adivina la Bandera (modo presentador).
## Abre ventana pública en segundo monitor.

const MENU_SCENE := "res://Scenes/Menu/MainMenu.tscn"
const RESULTS_SCENE := "res://Scenes/Game/Results.tscn"

const COLOR_TIMER := Color("#1E88E5")
const COLOR_TIMER_LOW := Color("#E53935")

@onready var background: ColorRect = %Background
@onready var margin: MarginContainer = %Margin
@onready var root: VBoxContainer = %Root
@onready var header: HBoxContainer = %Header
@onready var title_label: Label = %TitleLabel
@onready var status_label: Label = %StatusLabel
@onready var music_button: Button = %MusicButton
@onready var fullscreen_button: Button = %FullscreenButton
@onready var monitor_button: Button = %MonitorButton
@onready var exit_button: Button = %ExitButton
@onready var body: HBoxContainer = %Body
@onready var left_panel: PanelContainer = %LeftPanel
@onready var left_box: VBoxContainer = %LeftBox
@onready var info_label: Label = %InfoLabel
@onready var turn_label: Label = %TurnLabel
@onready var timer_bar: ProgressBar = %TimerBar
@onready var question_label: Label = %QuestionLabel
@onready var options_box: VBoxContainer = %OptionsBox
@onready var explanation_label: Label = %ExplanationLabel
@onready var lifeline_bar: HBoxContainer = %LifelineBar
@onready var public_state_label: Label = %PublicStateLabel
@onready var right_panel: PanelContainer = %RightPanel
@onready var right_box: VBoxContainer = %RightBox
@onready var score_title: Label = %ScoreTitle
@onready var teams_box: VBoxContainer = %TeamsBox
@onready var controls: HBoxContainer = %Controls
@onready var prev_button: Button = %PrevButton
@onready var next_button: Button = %NextButton
@onready var reveal_button: Button = %RevealButton
@onready var pause_button: Button = %PauseButton
@onready var goto_button: Button = %GotoButton
@onready var edit_button: Button = %EditButton
@onready var undo_button: Button = %UndoButton
@onready var finish_button: Button = %FinishButton
@onready var goto_overlay: ColorRect = %GotoOverlay
@onready var goto_panel: PanelContainer = %GotoPanel
@onready var goto_box: VBoxContainer = %GotoBox
@onready var goto_title: Label = %GotoTitle
@onready var goto_list: ItemList = %GotoList
@onready var goto_confirm: Button = %GotoConfirm
@onready var goto_cancel: Button = %GotoCancel
@onready var edit_overlay: ColorRect = %EditOverlay
@onready var edit_panel: PanelContainer = %EditPanel
@onready var edit_box: VBoxContainer = %EditBox
@onready var edit_title: Label = %EditTitle
@onready var edit_question: TextEdit = %EditQuestion
@onready var edit_options: VBoxContainer = %EditOptions
@onready var edit_correct: SpinBox = %EditCorrect
@onready var edit_confirm: Button = %EditConfirm
@onready var edit_cancel: Button = %EditCancel
@onready var finish_overlay: ColorRect = %FinishOverlay
@onready var finish_panel: PanelContainer = %FinishPanel
@onready var finish_box: VBoxContainer = %FinishBox
@onready var finish_title: Label = %FinishTitle
@onready var finish_confirm: Button = %FinishConfirm
@onready var finish_cancel: Button = %FinishCancel

var session: FlagSession
var public_window: Window
var questions: Array = []
var option_buttons: Array = []
var team_score_labels: Array = []
var team_score_panels: Array = []
var last_tick_sec: int = -1
var public_music_on: bool = true
var public_fullscreen: bool = false
var _goto_open: bool = false
var _edit_open: bool = false
var _finish_open: bool = false
var _last_selected_team: int = -1

# Estadísticas para resultados
var correct_count: int = 0
var points_total: int = 0
var streak: int = 0
var best_streak: int = 0
var team_mode: bool = false
var team_count: int = 0
var team_scores: Array = []


func _ready() -> void:
	Audio.play_music("game")
	UIFX.setup_buttons(self)
	BackgroundFX.add_to(self, true)

	session = FlagSession.new()
	session.changed.connect(_on_session_changed)
	session.question_changed.connect(_on_question_changed)
	session.game_finished.connect(_on_game_finished)

	# Forzar recarga de preguntas para detectar el nuevo flags.json
	QuestionLoader.invalidate_cache()

	_connect_signals()
	_load_questions()
	_open_public_window()


func _connect_signals() -> void:
	music_button.pressed.connect(_toggle_music)
	fullscreen_button.pressed.connect(_toggle_fullscreen)
	monitor_button.pressed.connect(_cycle_monitor)
	exit_button.pressed.connect(_go_to_menu)
	prev_button.pressed.connect(_on_prev_pressed)
	next_button.pressed.connect(_on_next_pressed)
	reveal_button.pressed.connect(_on_reveal_pressed)
	pause_button.pressed.connect(_on_pause_pressed)
	goto_button.pressed.connect(_show_goto_overlay)
	edit_button.pressed.connect(_show_edit_overlay)
	undo_button.pressed.connect(_on_undo_pressed)
	finish_button.pressed.connect(_show_finish_overlay)

	goto_confirm.pressed.connect(_on_goto_confirm)
	goto_cancel.pressed.connect(_hide_goto_overlay)
	edit_confirm.pressed.connect(_on_edit_confirm)
	edit_cancel.pressed.connect(_hide_edit_overlay)
	finish_confirm.pressed.connect(_on_finish_confirm)
	finish_cancel.pressed.connect(_hide_finish_overlay)


func _load_questions() -> void:
	var all_qs = QuestionLoader.get_questions(
		FlagConfig.topics,
		999,
		FlagConfig.difficulty
	)
	var flag_qs: Array = []
	for q in all_qs:
		if q.has("image") and q["image"] != "":
			flag_qs.append(q)

	if flag_qs.is_empty():
		_show_error("No hay preguntas de banderas disponibles.")
		return

	questions = flag_qs

	# Inicializar modo equipos y scores
	team_mode = FlagConfig.team_mode and FlagConfig.team_names.size() >= 2
	team_count = FlagConfig.team_names.size() if team_mode else 0
	team_scores.resize(team_count)
	team_scores.fill(0)

	session.init_game(questions, FlagConfig.team_names.size())
	session.start_next_question()

	# Usar las preguntas ya mezcladas por la sesión
	questions = session.questions


func _show_error(msg: String) -> void:
	var err = Label.new()
	err.text = msg
	err.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	err.add_theme_font_size_override("font_size", 28)
	err.add_theme_color_override("font_color", Color("#E53935"))
	root.add_child(err)
	err.set_anchors_and_offsets_preset(Control.PRESET_CENTER)


func _open_public_window() -> void:
	# Para que la pantalla pública sea una ventana del sistema (y se pueda mover a otro monitor)
	get_viewport().gui_embed_subwindows = false

	var public_scene := load("res://Scenes/Flags/FlagPublic.tscn") as PackedScene
	if public_scene == null:
		push_error("No se encontró res://Scenes/Flags/FlagPublic.tscn")
		return

	var public_instance = public_scene.instantiate()
	public_instance.session = session

	public_window = Window.new()
	public_window.title = "Adivina la Bandera - Pantalla Pública"
	public_window.size = Vector2i(1280, 720)
	public_window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	public_window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	public_window.content_scale_size = Vector2i(1920, 1080)
	public_window.close_requested.connect(_on_public_close_requested)
	public_window.add_child(public_instance)
	add_child(public_window)

	await get_tree().process_frame
	_place_public_window()
	_refresh_window_info()


func _place_public_window() -> void:
	var screens := DisplayServer.get_screen_count()
	if screens > 1:
		var main_screen := DisplayServer.window_get_current_screen()
		public_window.current_screen = (main_screen + 1) % screens
		public_window.mode = Window.MODE_FULLSCREEN
	else:
		public_window.mode = Window.MODE_WINDOWED
		public_window.position = Vector2i(80, 80)


func _on_public_close_requested() -> void:
	public_window.hide()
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


func _update_status_label() -> void:
	if not public_window:
		status_label.text = "Pantalla pública: cerrada"
	elif public_window.is_visible():
		status_label.text = "Pantalla pública: visible (monitor %d)" % (public_window.get_current_screen() + 1)
	else:
		status_label.text = "Pantalla pública: oculta"


func _process(delta: float) -> void:
	if session and session.timer_active and session.question_state == "answering":
		session.tick(delta)
		timer_bar.value = session.time_left

		var sec := int(ceil(session.time_left))
		if sec != last_tick_sec:
			last_tick_sec = sec
			if sec >= 1 and sec <= 5:
				Audio.play_sfx("tick")

		var time_total = float(FlagConfig.time_per_question)
		var fill := timer_bar.get_theme_stylebox("fill") as StyleBoxFlat
		if fill:
			fill.bg_color = COLOR_TIMER_LOW if session.time_left <= time_total * 0.25 else COLOR_TIMER


func _on_session_changed() -> void:
	# Juego terminado: la señal game_finished se encarga de cambiar a resultados
	if session.finished:
		return

	var q = session.get_current_question()
	if not q:
		return

	# Info
	info_label.text = "Pregunta %d / %d" % [session.current_index + 1, questions.size()]

	# Turno
	var team_mode = FlagConfig.team_mode and FlagConfig.team_names.size() >= 2
	if team_mode:
		var team_name = FlagConfig.team_names[session.current_team]
		var player = 1  # FlagSession no tiene current_player, usamos 1 por defecto
		turn_label.text = "Turno: %s · Jugador %d" % [team_name, player]
		turn_label.add_theme_color_override("font_color", FlagConfig.TEAM_COLORS[session.current_team % FlagConfig.TEAM_COLORS.size()].lightened(0.25))
	else:
		turn_label.text = ""

	# Timer
	var time_total = float(FlagConfig.time_per_question)
	timer_bar.max_value = time_total if time_total > 0 else 1.0
	timer_bar.value = session.time_left
	last_tick_sec = -1

	# Pregunta
	question_label.text = str(q.get("question", "¿De qué país es esta bandera?"))

	# Opciones (botones interactivos para presentador) - usar mismo orden que pantalla publica
	_clear_option_buttons()
	var options: Array = q.get("options", [])
	var correct_original: int = int(q.get("correct", 0))
	var display_order: Array = session.display_orders[session.current_index] if session.current_index < session.display_orders.size() else range(options.size())
	var letters = "ABCD"

	for i in display_order.size():
		var original_idx: int = display_order[i]
		var btn = Button.new()
		btn.custom_minimum_size = Vector2(0, 56)
		btn.add_theme_font_size_override("font_size", 26)
		btn.text = "%s) %s" % [letters[i], options[original_idx]]
		btn.pressed.connect(_on_option_selected.bind(original_idx))
		options_box.add_child(btn)
		option_buttons.append(btn)

		# Colorear: correcta en verde, otras en neutral
		if original_idx == correct_original:
			UIFX.paint_button(btn, Color("#43A047"))
		else:
			UIFX.paint_button(btn, Color("#546E7A"))

	# Explicación
	var explanation: String = str(q.get("explanation", ""))
	if explanation != "" and FlagConfig.show_explanations:
		explanation_label.text = "Explicación: %s" % explanation
		explanation_label.visible = true
	else:
		explanation_label.visible = false

	# Pausa
	pause_button.text = "Continuar (P)" if session.paused else "Pausar (P)"

	# Revelar
	reveal_button.text = "Ocultar (Espacio)" if session.question_state == "revealed" else "Revelar (Espacio)"

	# Estado público
	var state := session.question_state
	if state == "revealed" or state == "finished":
		public_state_label.text = "El público ve: respuesta revelada"
		public_state_label.add_theme_color_override("font_color", Color("#43A047"))
	elif state == "paused":
		public_state_label.text = "El público ve: ⏸ PAUSA"
		public_state_label.add_theme_color_override("font_color", Color("#FF9800"))
	else:
		public_state_label.text = "El público ve: respuesta oculta"
		public_state_label.add_theme_color_override("font_color", Color("#FFD54F"))

	# Actualizar marcadores
	_update_team_scores()

	# Botones de acción
	reveal_button.visible = (state == "answering" or state == "revealed")
	reveal_button.text = "Ocultar (Espacio)" if state == "revealed" else "Revelar (Espacio)"
	next_button.disabled = (session.current_index >= questions.size() - 1)
	prev_button.disabled = (session.current_index <= 0)
	pause_button.visible = (state == "answering")
	finish_button.visible = (state == "finished")


func _clear_option_buttons() -> void:
	for btn in option_buttons:
		options_box.remove_child(btn)
		btn.queue_free()
	option_buttons.clear()


func _update_team_scores() -> void:
	# Limpiar paneles existentes
	for panel in team_score_panels:
		teams_box.remove_child(panel)
		panel.queue_free()
	team_score_panels.clear()
	team_score_labels.clear()

	var team_count = FlagConfig.team_names.size()
	for i in range(team_count):
		var panel = PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var sb = StyleBoxFlat.new()
		var color = FlagConfig.TEAM_COLORS[i % FlagConfig.TEAM_COLORS.size()]
		var active = (i == session.current_team)
		sb.bg_color = color.darkened(0.2) if active else Color("#1B2A38")
		sb.border_color = color
		sb.set_border_width_all(3 if active else 1)
		sb.set_corner_radius_all(12)
		sb.content_margin_left = 14
		sb.content_margin_right = 14
		sb.content_margin_top = 10
		sb.content_margin_bottom = 10
		panel.add_theme_stylebox_override("panel", sb)

		var box = VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		panel.add_child(box)

		var name = Label.new()
		name.text = FlagConfig.team_names[i]
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name.add_theme_font_size_override("font_size", 24)
		name.add_theme_color_override("font_color", color.lightened(0.2))
		box.add_child(name)

		var score = Label.new()
		score.text = str(session.scores[i])
		score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		score.add_theme_font_size_override("font_size", 36)
		score.add_theme_color_override("font_color", color)
		box.add_child(score)

		teams_box.add_child(panel)
		team_score_panels.append(panel)
		team_score_labels.append(score)


func _on_question_changed(index: int) -> void:
	# _on_session_changed se disparará via changed signal
	pass


func _on_game_finished(final_scores: Array) -> void:
	# Guardar resultados en FlagConfig para la pantalla de resultados
	FlagConfig.correct_answers = correct_count
	FlagConfig.points = points_total
	FlagConfig.total_questions = questions.size()
	FlagConfig.best_streak = best_streak
	if team_mode:
		FlagConfig.team_scores = final_scores.duplicate()
	UIFX.change_scene(get_tree(), RESULTS_SCENE)


func _on_option_selected(index: int) -> void:
	if session.question_state != "answering":
		return

	var q = session.get_current_question()
	if not q:
		return

	var correct_idx = int(q.get("correct", 0))
	var is_correct = (index == correct_idx)

	# Actualizar estadísticas para resultados
	var earned: int
	if is_correct:
		correct_count += 1
		earned = FlagConfig.points_correct
		points_total += earned
		streak += 1
		best_streak = maxi(best_streak, streak)
	else:
		streak = 0
		earned = FlagConfig.points_incorrect
		points_total += earned

	if team_mode:
		team_scores[session.current_team] += earned

	# Marcar visualmente
	for i in option_buttons.size():
		var btn = option_buttons[i]
		if i == correct_idx:
			UIFX.paint_button(btn, Color("#43A047"))
			UIFX.pulse(btn, 1.05)
		elif i == index and not is_correct:
			UIFX.paint_button(btn, Color("#E53935"))
			UIFX.shake(btn)
		else:
			UIFX.paint_button(btn, Color("#546E7A"))
		btn.disabled = true

	# Notificar a la sesión
	session.submit_answer(index)

	# Actualizar estado público
	public_state_label.text = "El público ve: respuesta revelada"
	public_state_label.add_theme_color_override("font_color", Color("#43A047"))

	# Mostrar botón siguiente
	reveal_button.visible = false
	next_button.visible = true
	next_button.grab_focus()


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


func _on_undo_pressed() -> void:
	Audio.play_sfx("click")
	if session.undo_last_attempt():
		_toast("Se deshizo la última respuesta")
	else:
		_toast("No hay respuestas para deshacer")


func _toast(text: String) -> void:
	var t := Label.new()
	t.text = text
	t.add_theme_font_size_override("font_size", 24)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#101820")
	sb.border_color = Color("#F9A825")
	sb.set_border_width_all(2)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	t.add_theme_stylebox_override("normal", sb)
	t.anchor_left = 0.5
	t.anchor_right = 0.5
	t.anchor_top = 1.0
	t.anchor_bottom = 1.0
	t.offset_left = 0
	t.offset_top = -100
	t.offset_right = 0
	t.offset_bottom = -40
	add_child(t)
	var tw := create_tween()
	tw.tween_property(t, "modulate:a", 0.0, 2.0).set_delay(1.5)
	tw.finished.connect(func(): t.queue_free())


func _show_goto_overlay() -> void:
	if _goto_open:
		return
	_goto_open = true

	goto_list.clear()
	for i in range(questions.size()):
		var q = questions[i]
		var prefix = "✓ " if i < session.current_index else "○ "
		if i == session.current_index:
			prefix = "► "
		goto_list.add_item("%sPregunta %d" % [prefix, i + 1])

	goto_list.select(session.current_index)
	goto_list.ensure_current_is_visible()
	goto_overlay.visible = true


func _hide_goto_overlay() -> void:
	_goto_open = false
	goto_overlay.visible = false


func _on_goto_confirm() -> void:
	var idx = goto_list.get_selected_items()
	if idx.size() > 0:
		session.current_index = idx[0]
		session.emit_changed()
	_hide_goto_overlay()


func _show_edit_overlay() -> void:
	if _edit_open:
		return
	_edit_open = true

	var q = session.get_current_question()
	if q:
		edit_question.text = str(q.get("question", ""))
		edit_options.clear()
		var options: Array = q.get("options", [])
		for i in range(options.size()):
			var le = LineEdit.new()
			le.text = str(options[i])
			le.placeholder_text = "Opción %d" % (i + 1)
			le.add_theme_font_size_override("font_size", 22)
			le.custom_minimum_size = Vector2(0, 40)
			edit_options.add_child(le)

		edit_correct.value = int(q.get("correct", 0))

	edit_overlay.visible = true


func _hide_edit_overlay() -> void:
	_edit_open = false
	edit_overlay.visible = false


func _on_edit_confirm() -> void:
	var q = session.get_current_question()
	if not q:
		_hide_edit_overlay()
		return

	var new_q = q.duplicate(true)
	new_q["question"] = edit_question.text

	var new_options: Array = []
	for child in edit_options.get_children():
		if child is LineEdit:
			new_options.append(child.text)
	new_q["options"] = new_options
	new_q["correct"] = int(edit_correct.value)

	questions[session.current_index] = new_q
	session.emit_changed()
	_hide_edit_overlay()


func _show_finish_overlay() -> void:
	if _finish_open:
		return
	_finish_open = true
	finish_overlay.visible = true


func _hide_finish_overlay() -> void:
	_finish_open = false
	finish_overlay.visible = false


func _on_finish_confirm() -> void:
	session.finish()
	_hide_finish_overlay()
	# La sesión emite game_finished, que conecta a _on_game_finished


func _toggle_music() -> void:
	public_music_on = not public_music_on
	music_button.text = "Música: %s" % ("sí" if public_music_on else "no")
	if public_window and public_window.has_method("set_music"):
		public_window.call_deferred("set_music", public_music_on)


func _toggle_fullscreen() -> void:
	public_fullscreen = not public_fullscreen
	fullscreen_button.text = "Pública: %s" % ("pantalla completa" if public_fullscreen else "ventana")
	if public_window:
		public_window.set_flag(Window.FLAG_BORDERLESS, public_fullscreen)
		if public_fullscreen:
			var rect = DisplayServer.screen_get_usable_rect(public_window.get_current_screen())
			public_window.position = rect.position
			public_window.size = rect.size


func _cycle_monitor() -> void:
	if not public_window:
		return
	var screens_raw = DisplayServer.get_screen_count()
	var screens: int = int(screens_raw)
	if screens <= 1:
		return
	var current = public_window.get_current_screen()
	var next_screen = (current + 1) % screens
	var rect = DisplayServer.screen_get_usable_rect(next_screen)
	public_window.position = rect.position
	public_window.size = rect.size
	_update_status_label()


func _go_to_menu() -> void:
	if public_window:
		public_window.hide()
		public_window.queue_free()
		public_window = null
	Audio.play_sfx("click")
	UIFX.change_scene(get_tree(), MENU_SCENE)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return

	if key.keycode == KEY_ESCAPE:
		if _goto_open:
			_hide_goto_overlay()
		elif _edit_open:
			_hide_edit_overlay()
		elif _finish_open:
			_hide_finish_overlay()
		else:
			_go_to_menu()
		return

	if _goto_open or _edit_open or _finish_open:
		return

	if session and session.question_state == "answering":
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

		if index >= 0 and index < option_buttons.size():
			_on_option_selected(index)
		return

	match key.keycode:
		KEY_SPACE:
			if session and session.question_state == "answering":
				_on_reveal_pressed()
		KEY_ENTER, KEY_KP_ENTER:
			if session and (session.question_state == "revealed" or session.question_state == "finished"):
				_on_next_pressed()
		KEY_P:
			_on_pause_pressed()
		KEY_G:
			_show_goto_overlay()
		KEY_E:
			_show_edit_overlay()
		KEY_Z:
			_on_undo_pressed()