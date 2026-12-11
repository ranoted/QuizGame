extends Control
## Consola privada del presentador de Pasapalabra.
## Abre ventana pública y ambas comparten la misma sesión.

const MENU_SCENE := "res://Scenes/Menu/MainMenu.tscn"
const SETUP_SCENE := "res://Scenes/Pasapalabra/PasapalabraSetup.tscn"
const PUBLIC_VIEW_PATH := "res://Scenes/Pasapalabra/PasapalabraPublic.tscn"

const PURPLE := Color("#8E24AA")
const PURPLE_LIGHT := Color("#CE93D8")
const PURPLE_DARK := Color("#4A148C")
const GOLD := Color("#FFD54F")
const PANEL_BLUE := Color("#0B2A5B")
const COLOR_PANEL := Color("#1B2A38")
const COLOR_OFF := Color("#2A3B4A")
const COLOR_OK := Color("#43A047")
const COLOR_BAD := Color("#E53935")
const COLOR_WARN := Color("#F9A825")
const COLOR_TEXT_OK := Color("#66BB6A")
const COLOR_TEXT_BAD := Color("#EF5350")

var session: PasapalabraSession
var public_window: Window

var root_box: VBoxContainer
var rosco_grid: GridContainer
var rosco_panel: PanelContainer
var letter_buttons: Array = []
var clue_panel: PanelContainer
var clue_box: VBoxContainer
var score_box: VBoxContainer
var timer_bar: ProgressBar
var timer_fill: StyleBoxFlat
var timer_label: Label
var current_player_label: Label
var pass_button: Button
var hint_label: Label
var pause_button: Button
var overlay: Control = null
var toast_label: Label = null

var last_tick_sec: int = -1
var _clue_key: String = ""

func _ready() -> void:
	GameSettings.ensure_loaded()
	BackgroundFX.add_to(self, true)
	Audio.play_music("game")

	session = PasapalabraSession.new()
	session.setup()
	if not session.has_pending():
		_show_error()
		return

	session.changed.connect(_refresh)
	session.key_forwarded.connect(_handle_key)
	session.answered.connect(_on_answered)
	session.timed_out.connect(_on_timed_out)
	session.rosco_finished.connect(_on_rosco_finished)

	_build_ui()
	UIFX.setup_buttons(self)
	_open_public_window()
	_refresh()
	UIFX.fade_in(root_box, 0.4)

func _exit_tree() -> void:
	if is_inside_tree():
		get_viewport().gui_embed_subwindows = true

func _show_error() -> void:
	var center: CenterContainer = CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 24)
	center.add_child(box)

	var label: Label = Label.new()
	label.text = "No hay suficientes preguntas de Pasapalabra.\nSe necesitan 27 (una por letra A-Z + Ñ)."
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 36)
	box.add_child(label)

	var back: Button = Button.new()
	back.text = "Volver"
	back.custom_minimum_size = Vector2(260, 70)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(_go_to.bind(SETUP_SCENE))
	box.add_child(back)
	UIFX.setup_buttons(self)

func _build_ui() -> void:
	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	root_box = VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 12)
	margin.add_child(root_box)

	# Cabecera
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	root_box.add_child(header)

	# Botón volver al menú
	var back_btn: Button = Button.new()
	back_btn.text = "← Menú"
	back_btn.custom_minimum_size = Vector2(140, 50)
	back_btn.add_theme_font_size_override("font_size", 22)
	UIFX.paint_button(back_btn, Color("#546E7A"))
	back_btn.pressed.connect(_go_to.bind(MENU_SCENE))
	UIFX.setup_button(back_btn)
	header.add_child(back_btn)

	var title: Label = Label.new()
	title.text = "PASAPALABRA — CONSOLA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_color", GOLD)
	title.add_theme_color_override("font_outline_color", PURPLE_DARK)
	title.add_theme_constant_override("outline_size", 8)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	# Temporizador
	if PasapalabraConfig.time_per_rosco > 0:
		var timer_box: VBoxContainer = VBoxContainer.new()
		timer_box.custom_minimum_size = Vector2(180, 0)
		timer_box.alignment = BoxContainer.ALIGNMENT_CENTER
		header.add_child(timer_box)

		timer_label = Label.new()
		timer_label.text = _format_time(PasapalabraConfig.time_per_rosco)
		timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		timer_label.add_theme_font_size_override("font_size", 32)
		timer_label.add_theme_color_override("font_color", GOLD)
		timer_box.add_child(timer_label)

		timer_bar = ProgressBar.new()
		timer_bar.custom_minimum_size = Vector2(160, 16)
		timer_bar.max_value = PasapalabraConfig.time_per_rosco
		timer_bar.value = PasapalabraConfig.time_per_rosco
		timer_bar.show_percentage = false
		var bar_bg: StyleBoxFlat = StyleBoxFlat.new()
		bar_bg.bg_color = Color("#2A3B4A")
		bar_bg.set_corner_radius_all(8)
		timer_fill = StyleBoxFlat.new()
		timer_fill.bg_color = PURPLE
		timer_fill.set_corner_radius_all(8)
		timer_bar.add_theme_stylebox_override("background", bar_bg)
		timer_bar.add_theme_stylebox_override("fill", timer_fill)
		timer_box.add_child(timer_bar)

	# Área principal: rosco a la izquierda, panel de pista a la derecha
	var main_area: HBoxContainer = HBoxContainer.new()
	main_area.add_theme_constant_override("separation", 20)
	main_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_box.add_child(main_area)

	# Rosco (consola)
	rosco_panel = PanelContainer.new()
	rosco_panel.custom_minimum_size = Vector2(480, 480)
	rosco_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rosco_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color("#0D1B2A")
	sb.border_color = PURPLE  # Se actualiza en _refresh()
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(20)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	rosco_panel.add_theme_stylebox_override("panel", sb)
	main_area.add_child(rosco_panel)

	rosco_grid = GridContainer.new()
	rosco_grid.columns = 5
	rosco_grid.add_theme_constant_override("h_separation", 6)
	rosco_grid.add_theme_constant_override("v_separation", 6)
	rosco_panel.add_child(rosco_grid)

	_build_rosco_letters()

	# Panel de pista (consola ve la respuesta correcta)
	clue_panel = PanelContainer.new()
	clue_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clue_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var csb: StyleBoxFlat = StyleBoxFlat.new()
	csb.bg_color = PANEL_BLUE
	csb.border_color = GOLD
	csb.set_border_width_all(4)
	csb.set_corner_radius_all(20)
	csb.content_margin_left = 30
	csb.content_margin_right = 30
	csb.content_margin_top = 25
	csb.content_margin_bottom = 25
	clue_panel.add_theme_stylebox_override("panel", csb)
	main_area.add_child(clue_panel)

	clue_box = VBoxContainer.new()
	clue_box.alignment = BoxContainer.ALIGNMENT_CENTER
	clue_box.add_theme_constant_override("separation", 14)
	clue_panel.add_child(clue_box)

	# Marcador
	_build_scoreboard()

	# Turno actual
	current_player_label = Label.new()
	current_player_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	current_player_label.add_theme_font_size_override("font_size", 26)
	current_player_label.add_theme_color_override("font_color", PURPLE_LIGHT)
	root_box.add_child(current_player_label)

	# Controles del presentador
	var controls: HBoxContainer = HBoxContainer.new()
	controls.add_theme_constant_override("separation", 16)
	controls.alignment = BoxContainer.ALIGNMENT_CENTER
	root_box.add_child(controls)

	pass_button = Button.new()
	pass_button.text = "PASAPALABRA (Espacio)"
	pass_button.custom_minimum_size = Vector2(280, 56)
	pass_button.add_theme_font_size_override("font_size", 24)
	UIFX.paint_button(pass_button, COLOR_WARN)
	pass_button.pressed.connect(_on_pass_pressed)
	UIFX.setup_button(pass_button)
	controls.add_child(pass_button)

	var reveal_btn: Button = Button.new()
	reveal_btn.text = "Mostrar respuesta (R)"
	reveal_btn.custom_minimum_size = Vector2(240, 56)
	reveal_btn.add_theme_font_size_override("font_size", 24)
	UIFX.paint_button(reveal_btn, Color("#1E88E5"))
	reveal_btn.pressed.connect(_on_reveal_pressed)
	UIFX.setup_button(reveal_btn)
	controls.add_child(reveal_btn)

	var next_btn: Button = Button.new()
	next_btn.text = "Siguiente (Enter)"
	next_btn.custom_minimum_size = Vector2(220, 56)
	next_btn.add_theme_font_size_override("font_size", 24)
	UIFX.paint_button(next_btn, Color("#43A047"))
	next_btn.pressed.connect(_on_next_pressed)
	UIFX.setup_button(next_btn)
	controls.add_child(next_btn)

	# Botón Pausa (abajo con los controles)
	pause_button = Button.new()
	pause_button.text = "Pausar (P)"
	pause_button.custom_minimum_size = Vector2(160, 56)
	pause_button.add_theme_font_size_override("font_size", 24)
	UIFX.paint_button(pause_button, COLOR_WARN)
	pause_button.pressed.connect(_on_pause_pressed)
	UIFX.setup_button(pause_button)
	controls.add_child(pause_button)

	# Ayuda de teclas
	hint_label = Label.new()
	hint_label.text = "Atajos: 1-4 responder · Espacio pasar · R revelar · Enter siguiente · P pausar"
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.modulate.a = 0.65
	hint_label.size_flags_vertical = Control.SIZE_SHRINK_END
	hint_label.add_theme_font_size_override("font_size", 20)
	root_box.add_child(hint_label)

func _build_rosco_letters() -> void:
	letter_buttons.clear()
	var rosco: Array = session.get_current_rosco()
	for i in rosco.size():
		var r: Dictionary = rosco[i]
		var b: Button = Button.new()
		b.custom_minimum_size = Vector2(60, 60)
		b.add_theme_font_size_override("font_size", 26)
		b.add_theme_color_override("font_color", Color.WHITE)
		b.focus_mode = Control.FOCUS_NONE
		b.text = str(r["letter"])
		b.disabled = true
		UIFX.paint_button(b, COLOR_PANEL)
		UIFX.setup_button(b)
		rosco_grid.add_child(b)
		letter_buttons.append(b)

func _build_scoreboard() -> void:
	score_box = VBoxContainer.new()
	score_box.add_theme_constant_override("separation", 8)
	root_box.add_child(score_box)

	var title: Label = Label.new()
	title.text = "MARCADOR"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", GOLD)
	score_box.add_child(title)

	for t in session.team_count():
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		score_box.add_child(row)

		var color: Color = GameSession.TEAM_COLORS[t % GameSession.TEAM_COLORS.size()]
		var dot: ColorRect = ColorRect.new()
		dot.color = color
		dot.custom_minimum_size = Vector2(16, 16)
		row.add_child(dot)

		var name: Label = Label.new()
		name.text = session.team_name(t)
		name.add_theme_font_size_override("font_size", 22)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name)

		var score: Label = Label.new()
		score.text = "0"
		score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		score.custom_minimum_size = Vector2(80, 0)
		score.add_theme_font_size_override("font_size", 22)
		score.add_theme_color_override("font_color", color.lightened(0.3))
		row.add_child(score)

func _refresh() -> void:
	# Reconstruir rosco si cambió de jugador
	var current_rosco: Array = session.get_current_rosco()
	if letter_buttons.size() != current_rosco.size():
		_rebuild_rosco()
	else:
		_update_rosco_letters()

	# Actualizar color del borde del rosco según jugador actual
	_update_rosco_border()

	_build_clue_panel()
	_update_scoreboard()
	_update_current_player()
	_update_timer()
	_update_controls()

func _rebuild_rosco() -> void:
	for child in rosco_grid.get_children():
		rosco_grid.remove_child(child)
		child.queue_free()
	_build_rosco_letters()

func _update_rosco_border() -> void:
	if rosco_panel == null or session == null:
		return
	var team_idx: int = session.current_player
	if team_idx >= 0 and team_idx < session.team_count():
		var team_color: Color = GameSession.TEAM_COLORS[team_idx % GameSession.TEAM_COLORS.size()]
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = Color("#0D1B2A")
		sb.border_color = team_color
		sb.set_border_width_all(6)
		sb.set_corner_radius_all(20)
		sb.content_margin_left = 16
		sb.content_margin_right = 16
		sb.content_margin_top = 16
		sb.content_margin_bottom = 16
		rosco_panel.add_theme_stylebox_override("panel", sb)

func _update_rosco_letters() -> void:
	var rosco: Array = session.get_current_rosco()
	var current_idx: int = session.get_current_letter_index()
	for i in rosco.size():
		var r: Dictionary = rosco[i]
		var b: Button = letter_buttons[i]
		match str(r["status"]):
			"correct":
				UIFX.paint_button(b, COLOR_OK)
				b.add_theme_color_override("font_color", Color("#101820"))
			"incorrect":
				UIFX.paint_button(b, COLOR_BAD)
				b.add_theme_color_override("font_color", Color.WHITE)
			"passed":
				UIFX.paint_button(b, COLOR_WARN)
				b.add_theme_color_override("font_color", Color("#101820"))
			"empty":
				UIFX.paint_button(b, Color("#37474F"))
				b.add_theme_color_override("font_color", Color("#78909C"))
			"revealed":
				UIFX.paint_button(b, Color("#1E88E5"))
				b.add_theme_color_override("font_color", Color.WHITE)
			"pending":
				if i == current_idx:
					UIFX.paint_button(b, PURPLE)
					b.add_theme_color_override("font_color", Color.WHITE)
				else:
					UIFX.paint_button(b, COLOR_PANEL)
					b.add_theme_color_override("font_color", Color.WHITE)

func _build_clue_panel() -> void:
	for child in clue_box.get_children():
		clue_box.remove_child(child)
		child.queue_free()

	if session.finished:
		_show_results()
		return

	var clue: Dictionary = session.get_current_clue()
	var status: String = str(clue["status"])

	# Si no hay clue o está en estado "entre turnos" (vacío)
	if clue.is_empty() or status == "empty":
		var waiting: Label = Label.new()
		waiting.text = "Sin pregunta activa"
		waiting.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		waiting.add_theme_font_size_override("font_size", 36)
		waiting.add_theme_color_override("font_color", PURPLE_LIGHT)
		clue_box.add_child(waiting)
		return

	var q: Dictionary = clue["question"]
	if q == null:
		return

	# Letra
	var letter_label: Label = Label.new()
	letter_label.text = "Letra:  %s" % str(clue["letter"])
	letter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	letter_label.add_theme_font_size_override("font_size", 48)
	letter_label.add_theme_color_override("font_color", GOLD)
	letter_label.add_theme_color_override("font_outline_color", PURPLE_DARK)
	letter_label.add_theme_constant_override("outline_size", 6)
	clue_box.add_child(letter_label)

	# Pregunta
	var question_label: Label = Label.new()
	question_label.text = str(q.get("question", ""))
	question_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	question_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	question_label.custom_minimum_size = Vector2(0, 100)
	question_label.add_theme_font_size_override("font_size", 36)
	clue_box.add_child(question_label)

	# Respuesta correcta (visible para el presentador siempre)
	var correct_text: String = str(clue["correct_text"])
	var answer: Label = Label.new()
	answer.text = "✓ Respuesta correcta: %s" % correct_text
	answer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	answer.add_theme_font_size_override("font_size", 28)
	answer.add_theme_color_override("font_color", COLOR_TEXT_OK)
	clue_box.add_child(answer)

	var explanation: String = str(q.get("explanation", ""))
	if explanation != "":
		var expl: Label = Label.new()
		expl.text = explanation
		expl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		expl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		expl.modulate.a = 0.85
		expl.add_theme_font_size_override("font_size", 20)
		clue_box.add_child(expl)

	# Indicador de estado para el presentador
	var status_label: Label = Label.new()
	match status:
		"pending":
			status_label.text = "Esperando respuesta del jugador..."
		"revealed":
			status_label.text = "RESPUESTA REVELADA AL PÚBLICO"
		"correct":
			status_label.text = "✓ Jugador acertó"
		"incorrect":
			status_label.text = "✗ Jugador falló"
		"passed":
			status_label.text = "Pasapalabra"
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_font_size_override("font_size", 22)
	if status == "revealed":
		status_label.add_theme_color_override("font_color", COLOR_WARN)
	elif status == "correct":
		status_label.add_theme_color_override("font_color", COLOR_TEXT_OK)
	elif status == "incorrect":
		status_label.add_theme_color_override("font_color", COLOR_TEXT_BAD)
	else:
		status_label.add_theme_color_override("font_color", PURPLE_LIGHT)
	clue_box.add_child(status_label)

	# Botones de juzgar para el presentador (solo cuando está pendiente la respuesta)
	if status == "pending":
		var btn_row: HBoxContainer = HBoxContainer.new()
		btn_row.add_theme_constant_override("separation", 20)
		btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
		clue_box.add_child(btn_row)

		var correct_btn: Button = Button.new()
		correct_btn.text = "✓  Acertó"
		correct_btn.custom_minimum_size = Vector2(200, 60)
		correct_btn.add_theme_font_size_override("font_size", 28)
		UIFX.paint_button(correct_btn, COLOR_OK)
		correct_btn.pressed.connect(_on_answer_judged.bind(true))
		UIFX.setup_button(correct_btn)
		btn_row.add_child(correct_btn)

		var wrong_btn: Button = Button.new()
		wrong_btn.text = "✗  Falló"
		wrong_btn.custom_minimum_size = Vector2(200, 60)
		wrong_btn.add_theme_font_size_override("font_size", 28)
		UIFX.paint_button(wrong_btn, COLOR_BAD)
		wrong_btn.pressed.connect(_on_answer_judged.bind(false))
		UIFX.setup_button(wrong_btn)
		btn_row.add_child(wrong_btn)

		# Pasapalabra button for host
		if PasapalabraConfig.allow_pass:
			var pass_host_btn: Button = Button.new()
			pass_host_btn.text = "Pasapalabra"
			pass_host_btn.custom_minimum_size = Vector2(200, 60)
			pass_host_btn.add_theme_font_size_override("font_size", 28)
			UIFX.paint_button(pass_host_btn, COLOR_WARN)
			pass_host_btn.pressed.connect(_on_pass_pressed)
			UIFX.setup_button(pass_host_btn)
			btn_row.add_child(pass_host_btn)

func _update_scoreboard() -> void:
	for t in session.team_count():
		var row: HBoxContainer = score_box.get_child(t + 1) as HBoxContainer
		var score_label: Label = row.get_child(2) as Label
		var new_score: int = int(session.scores[t])
		var name: String = session.team_name(t)
		var finished: bool = session.is_team_finished(t)

		var progress_text: String = ""
		if finished:
			progress_text = "  ✓"

		score_label.text = "%s\n%d%s" % [name, new_score, progress_text]

		var team_color: Color = GameSession.TEAM_COLORS[t % GameSession.TEAM_COLORS.size()]
		if t == session.current_player:
			score_label.add_theme_color_override("font_color", team_color.lightened(0.5))
		else:
			score_label.add_theme_color_override("font_color", team_color)

func _update_current_player() -> void:
	if session.finished:
		current_player_label.text = "¡Rosco completado!"
		current_player_label.add_theme_color_override("font_color", GOLD)
	else:
		current_player_label.text = "Turno: %s" % session.team_name(session.current_player)
		var team_color: Color = GameSession.TEAM_COLORS[session.current_player % GameSession.TEAM_COLORS.size()]
		current_player_label.add_theme_color_override("font_color", team_color.lightened(0.3))

func _update_timer() -> void:
	if timer_bar == null:
		return
	if session.running:
		timer_bar.max_value = session.get_time_total()
		timer_bar.value = session.get_time_left()
		timer_label.text = _format_time(session.get_time_left())
		timer_fill.bg_color = COLOR_BAD if session.get_time_left() <= session.get_time_total() * 0.2 else PURPLE
	else:
		timer_bar.value = timer_bar.max_value

	var sec: int = int(ceil(session.get_time_left()))
	if sec != last_tick_sec:
		last_tick_sec = sec
		if sec >= 1 and sec <= 5:
			Audio.play_sfx("tick")

func _update_controls() -> void:
	if session.finished:
		pass_button.visible = false
		return

	pass_button.visible = PasapalabraConfig.allow_pass
	var clue: Dictionary = session.get_current_clue()
	pass_button.disabled = clue.is_empty() or clue["status"] != "pending"

	# Actualizar texto del botón pausa
	if pause_button:
		pause_button.text = "Continuar (P)" if session.paused else "Pausar (P)"

func _format_time(seconds: float) -> String:
	var s: int = int(ceil(seconds))
	var m: int = s / 60
	s = s % 60
	return "%d:%02d" % [m, s]

# ---------- Acciones del presentador ----------

func _on_pause_pressed() -> void:
	Audio.play_sfx("click")
	session.toggle_pause()

func _on_pass_pressed() -> void:
	if session.finished:
		return
	session.pass_letter()

func _on_reveal_pressed() -> void:
	if session.finished:
		return
	session.reveal_current()

func _on_next_pressed() -> void:
	if session.finished:
		return
	var clue: Dictionary = session.get_current_clue()
	if clue.is_empty():
		return
	# Si está revelada, solo avanzar (sin penalización)
	if str(clue["status"]) == "revealed":
		session._next_turn()
		session.changed.emit()
		return
	# Si está pendiente, forzar siguiente (como si fallara)
	if str(clue["status"]) == "pending":
		clue["status"] = "incorrect"
		if PasapalabraConfig.penalty:
			session.scores[session.current_player] -= 1
		session._next_turn()
		session.changed.emit()

func _on_answered(correct: bool) -> void:
	Audio.play_sfx("correct" if correct else "wrong")

func _on_answer_judged(is_correct: bool) -> void:
	if session.finished:
		return
	session.judge_answer(is_correct)

func _on_timed_out() -> void:
	Audio.play_sfx("timeup")
	_show_toast("¡Tiempo agotado!")

func _on_rosco_finished(winner: int) -> void:
	_show_results()

func _show_results() -> void:
	for child in clue_box.get_children():
		clue_box.remove_child(child)
		child.queue_free()

	var rows: Array = []
	rows.append(_big_label("¡Rosco completado!", 60, GOLD))

	var ranking: Array = []
	for t in session.team_count():
		ranking.append({"team": t, "name": session.team_name(t), "score": int(session.scores[t])})
	ranking.sort_custom(func(a: Dictionary, b: Dictionary): return int(a["score"]) > int(b["score"]))

	for i in ranking.size():
		var e: Dictionary = ranking[i]
		var color: Color = GameSession.TEAM_COLORS[e["team"] % GameSession.TEAM_COLORS.size()].lightened(0.25)
		var font_size: int = 48 if i == 0 else 36
		rows.append(_big_label("%d.  %s  —  %d" % [i + 1, str(e["name"]), e["score"]], font_size, color))

	if ranking.size() > 0 and int(ranking[0]["score"]) == int(ranking[ranking.size() - 1]["score"]):
		rows.append(_big_label("¡Empate!", 40, Color("#42A5F5")))
	elif ranking.size() > 0:
		rows.append(_big_label("¡Ganó %s!" % str(ranking[0]["name"]), 48, Color("#42A5F5")))

	# Botón volver al menú
	var back_btn: Button = Button.new()
	back_btn.text = "Volver al menú"
	back_btn.custom_minimum_size = Vector2(300, 70)
	back_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back_btn.pressed.connect(_go_to.bind(MENU_SCENE))
	UIFX.setup_button(back_btn)
	UIFX.paint_button(back_btn, Color("#1E88E5"))
	rows.append(back_btn)

	for row in rows:
		clue_box.add_child(row)

	UIFX.stagger_in(rows, 0.2, 0.1)
	Audio.play_sfx("victory")

func _big_label(text: String, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

func _show_toast(text: String) -> void:
	if toast_label == null:
		toast_label = Label.new()
		toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		toast_label.add_theme_font_size_override("font_size", 36)
		toast_label.add_theme_color_override("font_color", GOLD)
		toast_label.add_theme_color_override("font_outline_color", Color.BLACK)
		toast_label.add_theme_constant_override("outline_size", 4)
		root_box.add_child(toast_label)
		toast_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		toast_label.offset_bottom = -120
	toast_label.text = text
	toast_label.visible = true
	toast_label.modulate.a = 1.0
	var t: Tween = toast_label.create_tween()
	t.tween_property(toast_label, "modulate:a", 0.0, 1.5)
	t.tween_callback(toast_label.hide)

# ---------- Ventana pública ----------

func _open_public_window() -> void:
	get_viewport().gui_embed_subwindows = false

	var scene: PackedScene = load(PUBLIC_VIEW_PATH) as PackedScene
	if scene == null:
		push_error("No se encontró " + PUBLIC_VIEW_PATH)
		return

	var view: Control = scene.instantiate()
	view.session = session

	public_window = Window.new()
	public_window.title = "Pasapalabra — Pantalla pública"
	public_window.size = Vector2i(1280, 720)
	public_window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	public_window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	public_window.content_scale_size = Vector2i(1920, 1080)
	public_window.close_requested.connect(_on_public_close_requested)
	public_window.add_child(view)
	add_child(public_window)

	await get_tree().process_frame
	_place_public_window()

func _place_public_window() -> void:
	var screens: int = DisplayServer.get_screen_count()
	if screens > 1:
		var main_screen: int = DisplayServer.window_get_current_screen()
		public_window.current_screen = (main_screen + 1) % screens
		public_window.mode = Window.MODE_FULLSCREEN
	else:
		public_window.mode = Window.MODE_WINDOWED
		public_window.position = Vector2i(50, 50)

func _on_public_close_requested() -> void:
	_go_to(SETUP_SCENE)

func _go_to(path: String) -> void:
	UIFX.change_scene(get_tree(), path)

func _process(delta: float) -> void:
	if session != null:
		session.tick(delta)

func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return

	if overlay != null:
		return

	_handle_key(key)

func _handle_key(key: InputEventKey) -> void:
	if session == null:
		return

	match key.keycode:
		KEY_P:
			session.toggle_pause()
		KEY_1:
			if not session.finished:
				_on_answer_judged(true)   # 1 = Acertó
		KEY_2:
			if not session.finished:
				_on_answer_judged(false)  # 2 = Falló
		KEY_SPACE:
			if not session.finished and PasapalabraConfig.allow_pass:
				_on_pass_pressed()
		KEY_R:
			if not session.finished:
				session.reveal_current()
		KEY_ENTER, KEY_KP_ENTER:
			if not session.finished:
				_on_next_pressed()
