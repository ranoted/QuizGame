extends Control
## Consola privada del anfitrión de Jeopardy (monitor de la PC).
## Abre una segunda ventana nativa con la pantalla pública (televisor/proyector)
## y ambas comparten el mismo JeopardySession. Toda la interfaz se arma en código.

const MENU_SCENE := "res://Scenes/Menu/MainMenu.tscn"
const SETUP_SCENE := "res://Scenes/Jeopardy/JeopardySetup.tscn"
const PUBLIC_VIEW_PATH := "res://Scenes/Jeopardy/JeopardyPublic.tscn"

const GOLD := Color("#FFD54F")
const PANEL_BLUE := Color("#0B2A5B")
const COLOR_PANEL := Color("#1B2A38")
const COLOR_OFF := Color("#2A3B4A")
const COLOR_OK := Color("#43A047")
const COLOR_BAD := Color("#E53935")
const COLOR_WARN := Color("#F9A825")
const COLOR_TEXT_OK := Color("#66BB6A")
const COLOR_TEXT_BAD := Color("#EF5350")
const LETTERS := "ABCD"
const ADJUST_STEPS := [-100, -50, 50, 100]

var session: JeopardySession
var public_window: Window

var root_box: VBoxContainer
var board_view: JeopardyBoardView
var clue_panel: PanelContainer
var clue_box: VBoxContainer
var score_box: VBoxContainer
var status_label: Label
var music_button: Button
var fullscreen_button: Button
var monitor_button: Button
var pause_button: Button
var header_buttons: Array = []

var team_cards: Array = []   # un Dictionary por equipo con sus controles
var shown_scores: Array = []
var clue_ui: Dictionary = {} # referencias de la pista abierta (barra de tiempo)
var overlay: Control = null
var toast_label: Label = null

var music_on: bool = true
var last_tick_sec: int = -1
var _clue_key: String = ""
var _results_opened: bool = false


func _ready() -> void:
	GameSettings.ensure_loaded()
	BackgroundFX.add_to(self, true)
	Audio.play_music("game")

	session = JeopardySession.new()
	session.setup()
	if session.remaining <= 0:
		_show_error()
		return

	session.changed.connect(_refresh)
	session.key_forwarded.connect(_handle_key)
	session.answered.connect(_on_answered)
	session.timed_out.connect(_on_timed_out)
	session.clue_opened.connect(_on_clue_opened)

	_build_ui()
	UIFX.setup_buttons(self)
	_style_header_buttons()
	_open_public_window()
	_refresh()
	UIFX.fade_in(root_box, 0.4)


func _exit_tree() -> void:
	# Las ventanas emergentes del resto del juego vuelven a ser internas
	if is_inside_tree():
		get_viewport().gui_embed_subwindows = true


func _show_error() -> void:
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 24)
	center.add_child(box)

	var label := Label.new()
	label.text = "No hay preguntas suficientes para armar el tablero.\nVuelve y elige otras categorías."
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 36)
	box.add_child(label)

	var back := Button.new()
	back.text = "Volver"
	back.custom_minimum_size = Vector2(260, 70)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(_go_to.bind(SETUP_SCENE))
	box.add_child(back)
	UIFX.setup_buttons(self)


# ---------- Construcción ----------

func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	root_box = VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 14)
	margin.add_child(root_box)

	# Cabecera
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	var title := Label.new()
	title.text = "Consola de Jeopardy"
	title.add_theme_font_size_override("font_size", 36)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(title)

	status_label = Label.new()
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_label.modulate.a = 0.75
	status_label.add_theme_font_size_override("font_size", 22)
	status_label.text = "Abriendo pantalla pública..."
	header.add_child(status_label)

	music_button = _header_button("Música: sí", _on_music_pressed)
	fullscreen_button = _header_button("Pública: pantalla completa", _on_fullscreen_pressed)
	monitor_button = _header_button("Cambiar monitor", _on_monitor_pressed)
	pause_button = _header_button("Pausar (P)", _on_pause_pressed)
	var finish_button := _header_button("Terminar", _open_finish_overlay)
	var exit_button := _header_button("Salir", _open_exit_overlay)
	for b in [music_button, fullscreen_button, monitor_button, pause_button, finish_button, exit_button]:
		header.add_child(b)
	root_box.add_child(header)
	header_buttons = [finish_button, exit_button]

	# Cuerpo: tablero o pista a la izquierda, marcador a la derecha
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 20)
	root_box.add_child(body)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(left)

	board_view = JeopardyBoardView.new()
	left.add_child(board_view)
	board_view.build(session, true, 48, 24)
	board_view.tile_pressed.connect(_on_tile_pressed)

	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BLUE
	sb.border_color = GOLD
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(22)
	sb.content_margin_left = 30
	sb.content_margin_right = 30
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	clue_panel = PanelContainer.new()
	clue_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	clue_panel.add_theme_stylebox_override("panel", sb)
	left.add_child(clue_panel)

	clue_box = VBoxContainer.new()
	clue_box.add_theme_constant_override("separation", 8)
	clue_panel.add_child(clue_box)

	var right := PanelContainer.new()
	right.custom_minimum_size = Vector2(520, 0)
	body.add_child(right)

	var right_box := VBoxContainer.new()
	right_box.add_theme_constant_override("separation", 10)
	right.add_child(right_box)

	var score_title := Label.new()
	score_title.text = "Marcador"
	score_title.add_theme_font_size_override("font_size", 32)
	right_box.add_child(score_title)

	score_box = VBoxContainer.new()
	score_box.add_theme_constant_override("separation", 10)
	right_box.add_child(score_box)
	_build_score_cards()

	var hint := Label.new()
	hint.text = "Atajos con una pista abierta: 1-4 equipo que responde · A-D elegir opción · Espacio revela la respuesta · Enter vuelve al tablero · P pausa"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.modulate.a = 0.65
	hint.size_flags_vertical = Control.SIZE_SHRINK_END
	hint.add_theme_font_size_override("font_size", 20)
	right_box.add_child(hint)


func _header_button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 48)
	b.add_theme_font_size_override("font_size", 20)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b


func _style_header_buttons() -> void:
	UIFX.paint_button(pause_button, COLOR_WARN)
	UIFX.paint_button(header_buttons[0] as Button, COLOR_BAD)       # Terminar
	UIFX.paint_button(header_buttons[1] as Button, Color("#546E7A"))  # Salir


func _build_score_cards() -> void:
	for t in session.team_count():
		var card := PanelContainer.new()
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 8)

		var top := HBoxContainer.new()
		var turn_button := Button.new()
		turn_button.text = "Elige"
		turn_button.custom_minimum_size = Vector2(84, 40)
		turn_button.add_theme_font_size_override("font_size", 18)
		turn_button.focus_mode = Control.FOCUS_NONE
		turn_button.tooltip_text = "Este equipo elige la siguiente casilla"
		turn_button.pressed.connect(func(): session.set_picker(t))
		UIFX.setup_button(turn_button)

		var name_label := Label.new()
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.add_theme_font_size_override("font_size", 28)
		var score_label := Label.new()
		score_label.add_theme_font_size_override("font_size", 48)
		top.add_child(turn_button)
		top.add_child(name_label)
		top.add_child(score_label)

		var adjust := HBoxContainer.new()
		adjust.add_theme_constant_override("separation", 6)
		for step in ADJUST_STEPS:
			var b := Button.new()
			b.text = "%+d" % step
			b.custom_minimum_size = Vector2(0, 44)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.add_theme_font_size_override("font_size", 20)
			b.focus_mode = Control.FOCUS_NONE
			UIFX.paint_button(b, COLOR_OFF)
			b.pressed.connect(func(): session.adjust_score(t, step))
			UIFX.setup_button(b)
			adjust.add_child(b)

		box.add_child(top)
		box.add_child(adjust)
		card.add_child(box)
		score_box.add_child(card)
		team_cards.append({"card": card, "name": name_label, "score": score_label, "turn": turn_button})
		shown_scores.append(0)


# ---------- Actualización ----------

func _refresh() -> void:
	var has_clue := session.has_clue()
	board_view.visible = not has_clue and not session.finished
	clue_panel.visible = has_clue and not session.finished
	pause_button.text = "Continuar (P)" if session.paused else "Pausar (P)"

	board_view.refresh()
	if has_clue:
		var key := "%d:%d" % [int(session.clue["c"]), int(session.clue["r"])]
		_build_clue_panel()
		if key != _clue_key:
			_clue_key = key
			UIFX.pop_in(clue_panel, 0.0, 0.3)
	else:
		clue_ui.clear()
		_clue_key = ""

	_update_cards()

	if session.finished and not _results_opened:
		_results_opened = true
		_open_results_overlay()


func _update_cards() -> void:
	for t in team_cards.size():
		var c: Dictionary = team_cards[t]
		var color := _team_color(t)
		var is_picker: bool = t == session.picker and not session.finished

		var sb := StyleBoxFlat.new()
		sb.bg_color = color.darkened(0.55) if is_picker else COLOR_PANEL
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

		# El puntaje sube o baja contando
		var score_label := c["score"] as Label
		var new_score := int(session.scores[t])
		if int(shown_scores[t]) != new_score:
			UIFX.count_to(score_label, int(shown_scores[t]), new_score, 0.5)
			UIFX.pulse(c["card"] as Control, 1.04)
			shown_scores[t] = new_score
		else:
			score_label.text = str(new_score)

		var turn_button := c["turn"] as Button
		UIFX.paint_button(turn_button, COLOR_WARN if is_picker else COLOR_OFF)


## Panel de la pista abierta: aquí el anfitrión ve la respuesta correcta (el público no).
func _build_clue_panel() -> void:
	for child in clue_box.get_children():
		clue_box.remove_child(child)
		child.queue_free()
	clue_ui.clear()

	var clue := session.clue
	var q: Dictionary = clue["question"]
	var revealed := bool(clue["revealed"])
	var c := int(clue["c"])

	# Categoría y valor
	var head := HBoxContainer.new()
	var cat_label := Label.new()
	cat_label.text = str(session.categories[c]["name"])
	cat_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cat_label.add_theme_font_size_override("font_size", 32)
	cat_label.add_theme_color_override("font_color", Color("#9FD0FF"))
	var value_label := Label.new()
	value_label.text = str(clue["value"])
	value_label.add_theme_font_size_override("font_size", 54)
	value_label.add_theme_color_override("font_color", GOLD)
	value_label.add_theme_color_override("font_outline_color", Color("#0A1F44"))
	value_label.add_theme_constant_override("outline_size", 10)
	head.add_child(cat_label)
	head.add_child(value_label)
	clue_box.add_child(head)

	if bool(clue["double"]):
		var banner := Label.new()
		banner.text = "¡CASILLA DOBLE!  Esta pregunta vale el doble"
		banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		banner.add_theme_font_size_override("font_size", 30)
		banner.add_theme_color_override("font_color", Color("#FF7043"))
		clue_box.add_child(banner)

	var question_label := Label.new()
	question_label.text = str(q.get("question", ""))
	question_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	question_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	question_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	question_label.custom_minimum_size = Vector2(0, 110)
	question_label.add_theme_font_size_override("font_size", 42)
	clue_box.add_child(question_label)

	# Opciones como botones clicables (si se activaron): el anfitrión puede pulsar por el equipo
	if JeopardyConfig.show_options:
		var options: Array = clue["options"]
		for i in options.size():
			var b := Button.new()
			b.text = "%s)  %s" % [LETTERS[i], str(options[i])]
			b.custom_minimum_size = Vector2(0, 48)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.add_theme_font_size_override("font_size", 28)
			b.focus_mode = Control.FOCUS_NONE
			if revealed:
				if str(options[i]) == str(clue["correct_text"]):
					UIFX.paint_button(b, COLOR_OK)
					b.add_theme_color_override("font_color", Color("#101820"))
				else:
					b.modulate.a = 0.45
				b.disabled = true
			else:
				UIFX.paint_button(b, COLOR_PANEL)
				b.pressed.connect(_on_option_pressed.bind(i))
				UIFX.setup_button(b)
			clue_box.add_child(b)

	# Respuesta privada
	var answer := Label.new()
	answer.text = "Respuesta correcta (solo tú la ves): " + str(clue["correct_text"])
	answer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	answer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	answer.add_theme_font_size_override("font_size", 34)
	answer.add_theme_color_override("font_color", COLOR_TEXT_OK)
	clue_box.add_child(answer)

	var explanation := str(q.get("explanation", ""))
	if explanation != "":
		var explanation_label := Label.new()
		explanation_label.text = explanation
		explanation_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		explanation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		explanation_label.modulate.a = 0.85
		explanation_label.add_theme_font_size_override("font_size", 22)
		clue_box.add_child(explanation_label)

	var public_state := Label.new()
	public_state.text = "El público ve la respuesta." if revealed else "El público NO ve todavía la respuesta."
	public_state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	public_state.add_theme_font_size_override("font_size", 22)
	public_state.add_theme_color_override("font_color", COLOR_WARN)
	clue_box.add_child(public_state)

	# Cronómetro
	if JeopardyConfig.seconds > 0:
		var timer_row := HBoxContainer.new()
		timer_row.add_theme_constant_override("separation", 14)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 22)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.show_percentage = false
		bar.step = 0.01
		var bg := StyleBoxFlat.new()
		bg.bg_color = COLOR_OFF
		bg.set_corner_radius_all(10)
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color("#1E88E5")
		fill.set_corner_radius_all(10)
		bar.add_theme_stylebox_override("background", bg)
		bar.add_theme_stylebox_override("fill", fill)
		var time_label := Label.new()
		time_label.custom_minimum_size = Vector2(70, 0)
		time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		time_label.add_theme_font_size_override("font_size", 28)
		timer_row.add_child(bar)
		timer_row.add_child(time_label)
		clue_box.add_child(timer_row)
		clue_ui["bar"] = bar
		clue_ui["fill"] = fill
		clue_ui["time_label"] = time_label
		_update_timer_bar()

	# Estado
	var status := Label.new()
	status.text = str(clue["status"])
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.custom_minimum_size = Vector2(0, 36)
	status.add_theme_font_size_override("font_size", 28)
	status.add_theme_color_override("font_color", _status_color())
	clue_box.add_child(status)

	# ¿Qué equipo responde?
	var team_row := HBoxContainer.new()
	team_row.add_theme_constant_override("separation", 10)
	var selected := int(clue["team"])
	var failed: Array = clue["failed"]
	for t in session.team_count():
		var tb := _action_button(("[ %s ]" % session.team_name(t)) if t == selected else session.team_name(t),
				_team_color(t), _on_team_pressed.bind(t))
		_enable(tb, not revealed and not failed.has(t))
		team_row.add_child(tb)
	clue_box.add_child(team_row)

	# Correcto / Incorrecto
	var judge_row := HBoxContainer.new()
	judge_row.add_theme_constant_override("separation", 10)
	var correct_btn := _action_button("Correcto (C)", COLOR_OK, _on_judge_pressed.bind(true))
	var wrong_btn := _action_button("Incorrecto (X)", COLOR_BAD, _on_judge_pressed.bind(false))
	_enable(correct_btn, not revealed and selected >= 0)
	_enable(wrong_btn, not revealed and selected >= 0)
	judge_row.add_child(correct_btn)
	judge_row.add_child(wrong_btn)
	clue_box.add_child(judge_row)

	# Revelar / volver
	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 10)
	var reveal_btn := _action_button("Mostrar respuesta al público (Espacio)", COLOR_WARN, _on_reveal_pressed)
	var back_btn := _action_button("Volver al tablero (Enter)", Color("#1E88E5"), _on_back_pressed)
	_enable(reveal_btn, not revealed)
	_enable(back_btn, revealed)
	bottom_row.add_child(reveal_btn)
	bottom_row.add_child(back_btn)
	clue_box.add_child(bottom_row)


func _status_color() -> Color:
	match str(session.clue.get("status_kind", "info")):
		"ok":
			return COLOR_TEXT_OK
		"bad":
			return COLOR_TEXT_BAD
		"team":
			return _team_color(int(session.clue["team"])).lightened(0.3)
	return Color.WHITE


func _action_button(text: String, color: Color, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 54)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 22)
	b.focus_mode = Control.FOCUS_NONE
	UIFX.paint_button(b, color)
	b.pressed.connect(on_press)
	UIFX.setup_button(b)
	return b


func _enable(b: Button, enabled: bool) -> void:
	b.disabled = not enabled
	b.modulate.a = 1.0 if enabled else 0.45


## Cada cuadro: avanza el reloj de la pista y actualiza la barra.
func _process(delta: float) -> void:
	if session == null:
		return
	session.tick(delta)
	if not session.has_clue():
		return

	_update_timer_bar()
	if bool(session.clue["running"]) and not bool(session.clue["revealed"]) and not session.paused:
		var sec := ceili(float(session.clue["time_left"]))
		if sec != last_tick_sec:
			last_tick_sec = sec
			if sec >= 1 and sec <= 5:
				Audio.play_sfx("tick")


func _update_timer_bar() -> void:
	if not clue_ui.has("bar") or not is_instance_valid(clue_ui["bar"]):
		return
	var total := maxf(float(session.clue["time_total"]), 1.0)
	var left := float(session.clue["time_left"])
	(clue_ui["bar"] as ProgressBar).max_value = total
	(clue_ui["bar"] as ProgressBar).value = left
	(clue_ui["fill"] as StyleBoxFlat).bg_color = COLOR_BAD if left <= total * 0.25 else Color("#1E88E5")
	(clue_ui["time_label"] as Label).text = str(ceili(left))


# ---------- Acciones ----------

func _on_tile_pressed(c: int, r: int) -> void:
	if session.paused:
		_toast("El juego está en pausa.")
		return
	if not session.open_clue(c, r):
		_toast("Esa casilla no está disponible.")


func _on_team_pressed(t: int) -> void:
	_check(session.select_team(t))


func _on_judge_pressed(correct: bool) -> void:
	if int(session.clue.get("team", -1)) < 0 and session.has_clue():
		_toast("Primero elige qué equipo responde.")
		return
	_check(session.judge(correct))


## Se pulsa una opción en la consola: envía a la sesión para juzgar automáticamente
func _on_option_pressed(option_index: int) -> void:
	if not session.has_clue() or bool(session.clue["revealed"]):
		return
	if int(session.clue.get("team", -1)) < 0:
		_toast("Primero elige qué equipo responde.")
		return
	_check(session.submit_answer(option_index))


func _on_reveal_pressed() -> void:
	_check(session.reveal_manual())


func _on_back_pressed() -> void:
	if session.has_clue() and not bool(session.clue["revealed"]):
		_toast("Primero muestra la respuesta.")
		return
	session.close_clue()


func _on_pause_pressed() -> void:
	Audio.play_sfx("click")
	session.toggle_pause()


## Si la acción no se pudo hacer, explica por qué.
func _check(ok: bool) -> void:
	if ok:
		return
	var reason := session.clue_block_reason()
	if reason != "":
		_toast(reason)


func _on_clue_opened(is_double: bool) -> void:
	last_tick_sec = -1
	Audio.play_sfx("correct" if is_double else "click")


func _on_answered(correct: bool) -> void:
	Audio.play_sfx("correct" if correct else "wrong")


func _on_timed_out() -> void:
	Audio.play_sfx("timeup")


func _on_music_pressed() -> void:
	music_on = not music_on
	if music_on:
		Audio.play_music("game")
	else:
		Audio.stop_music()
	music_button.text = "Música: sí" if music_on else "Música: no"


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
	public_window.title = "Jeopardy — Pantalla pública"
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


# ---------- Teclado ----------

func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo:
		_handle_key(key)


func _handle_key(key: InputEventKey) -> void:
	if session == null or overlay != null:
		return

	if key.keycode == KEY_P:
		_on_pause_pressed()
		return
	if not session.has_clue():
		return

	match key.keycode:
		KEY_1, KEY_2, KEY_3, KEY_4:
			var t := int(key.keycode) - int(KEY_1)
			if t < session.team_count():
				_on_team_pressed(t)
		KEY_A, KEY_B, KEY_C, KEY_D:
			var opt := int(key.keycode) - int(KEY_A)
			if opt < 4:
				_on_option_pressed(opt)
		KEY_SPACE:
			_on_reveal_pressed()
		KEY_ENTER, KEY_KP_ENTER:
			_on_back_pressed()


# ---------- Paneles emergentes ----------

func _show_overlay(content: Control) -> void:
	_close_overlay()
	overlay = Control.new()
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BLUE
	sb.border_color = GOLD
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(24)
	sb.content_margin_left = 36
	sb.content_margin_right = 36
	sb.content_margin_top = 24
	sb.content_margin_bottom = 24
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", sb)
	panel.add_child(content)
	center.add_child(panel)

	UIFX.setup_buttons(panel)
	UIFX.fade_in(dim, 0.2)
	UIFX.pop_in(panel, 0.0, 0.3)


func _close_overlay() -> void:
	if overlay != null:
		overlay.queue_free()
		overlay = null


func _open_exit_overlay() -> void:
	if overlay != null:
		return
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(700, 0)
	box.add_theme_constant_override("separation", 16)

	var title := Label.new()
	title.text = "¿Salir al menú?"
	title.add_theme_font_size_override("font_size", 40)
	box.add_child(title)

	var text := Label.new()
	text.text = "Se cerrará la pantalla pública y la partida se perderá. Para guardarla en las estadísticas usa «Terminar»."
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(text)

	box.add_child(_action_button("Seguir jugando", Color("#1E88E5"), _close_overlay))
	box.add_child(_action_button("Salir sin guardar", COLOR_BAD, _go_to.bind(MENU_SCENE)))
	_show_overlay(box)


func _open_finish_overlay() -> void:
	if overlay != null or session.finished:
		return
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(700, 0)
	box.add_theme_constant_override("separation", 16)

	var title := Label.new()
	title.text = "¿Terminar la partida?"
	title.add_theme_font_size_override("font_size", 40)
	box.add_child(title)

	var text := Label.new()
	text.text = "Se mostrará el ranking final en ambas pantallas."
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(text)

	box.add_child(_action_button("Seguir jugando", Color("#1E88E5"), _close_overlay))
	box.add_child(_action_button("Terminar", COLOR_OK, _finish_game))
	_show_overlay(box)


func _finish_game() -> void:
	_close_overlay()
	session.finish()  # _refresh abre el panel de resultados


func _open_results_overlay() -> void:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(800, 0)
	box.add_theme_constant_override("separation", 14)

	var title := Label.new()
	title.text = "Resultados de Jeopardy"
	title.add_theme_font_size_override("font_size", 44)
	title.add_theme_color_override("font_color", GOLD)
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

	box.add_child(_action_button("Guardar en estadísticas y salir al menú", COLOR_OK, _save_and_go.bind(MENU_SCENE)))
	box.add_child(_action_button("Guardar y jugar de nuevo", Color("#1E88E5"), _save_and_go.bind(SETUP_SCENE)))
	box.add_child(_action_button("Salir sin guardar", COLOR_BAD, _go_to.bind(MENU_SCENE)))
	_show_overlay(box)


func _save_and_go(path: String) -> void:
	StatsManager.record_game(session.stats_record())
	_go_to(path)


# ---------- Utilidades ----------

func _team_color(t: int) -> Color:
	return GameSession.TEAM_COLORS[t % GameSession.TEAM_COLORS.size()]


func _go_to(path: String) -> void:
	UIFX.change_scene(get_tree(), path)


## Aviso breve que aparece abajo y se desvanece.
func _toast(text: String) -> void:
	if toast_label == null:
		toast_label = Label.new()
		toast_label.add_theme_font_size_override("font_size", 26)
		toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#101820")
		sb.border_color = COLOR_WARN
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(12)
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
