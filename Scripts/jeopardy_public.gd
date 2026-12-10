extends Control
## Pantalla pública de Jeopardy (televisor o proyector).
## Solo muestra el tablero, la pista abierta, el marcador y los resultados.
## No tiene controles y no enseña la respuesta hasta que se revele.

const GOLD := Color("#FFD54F")
const PANEL_BLUE := Color("#0B2A5B")
const COLOR_PANEL := Color("#1B2A38")
const COLOR_OK := Color("#43A047")
const COLOR_TEXT_OK := Color("#66BB6A")
const COLOR_TEXT_BAD := Color("#EF5350")
const COLOR_BAD := Color("#E53935")
const LETTERS := "ABCD"

var session: JeopardySession  # lo asigna la consola antes de añadir esta vista

var root_box: VBoxContainer
var board_view: JeopardyBoardView
var clue_panel: PanelContainer
var clue_box: VBoxContainer
var results_box: VBoxContainer
var score_bar: HBoxContainer
var pause_overlay: ColorRect
var score_panels: Array = []
var score_labels: Array = []
var shown_scores: Array = []
var clue_ui: Dictionary = {}  # referencias de la pista abierta (barra de tiempo)

var _clue_key: String = ""
var _last_revealed: bool = false
var _pause_shown: bool = false
var _results_shown: bool = false


func _ready() -> void:
	BackgroundFX.add_to(self)
	if session == null:
		return

	_build_ui()
	session.changed.connect(_refresh)
	_refresh()
	UIFX.fade_in(root_box, 0.5)


# ---------- Construcción ----------

func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 40)
	margin.add_theme_constant_override("margin_right", 40)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 26)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	root_box = VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 12)
	margin.add_child(root_box)

	var title := Label.new()
	title.text = "JEOPARDY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 50)
	title.add_theme_color_override("font_color", GOLD)
	title.add_theme_color_override("font_outline_color", Color("#0A1F44"))
	title.add_theme_constant_override("outline_size", 10)
	root_box.add_child(title)

	# Zona central: tablero, pista o resultados (se muestra solo uno)
	var main_area := VBoxContainer.new()
	main_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_box.add_child(main_area)

	board_view = JeopardyBoardView.new()
	main_area.add_child(board_view)
	board_view.build(session, false, 64, 30)

	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BLUE
	sb.border_color = GOLD
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(24)
	sb.content_margin_left = 36
	sb.content_margin_right = 36
	sb.content_margin_top = 20
	sb.content_margin_bottom = 20
	clue_panel = PanelContainer.new()
	clue_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	clue_panel.add_theme_stylebox_override("panel", sb)
	main_area.add_child(clue_panel)

	clue_box = VBoxContainer.new()
	clue_box.alignment = BoxContainer.ALIGNMENT_CENTER
	clue_box.add_theme_constant_override("separation", 10)
	clue_panel.add_child(clue_box)

	results_box = VBoxContainer.new()
	results_box.alignment = BoxContainer.ALIGNMENT_CENTER
	results_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	results_box.add_theme_constant_override("separation", 18)
	main_area.add_child(results_box)

	_build_scoreboard()

	# Pausa
	pause_overlay = ColorRect.new()
	pause_overlay.color = Color(0, 0, 0, 0.78)
	pause_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_overlay.visible = false
	pause_overlay.modulate.a = 0.0
	add_child(pause_overlay)
	pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var pause_label := Label.new()
	pause_label.text = "PAUSA"
	pause_label.add_theme_font_size_override("font_size", 140)
	pause_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pause_overlay.add_child(pause_label)
	pause_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_scoreboard() -> void:
	score_bar = HBoxContainer.new()
	score_bar.add_theme_constant_override("separation", 12)
	root_box.add_child(score_bar)

	var n := session.team_count()
	for t in n:
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var label := Label.new()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.add_theme_font_size_override("font_size", 38 if n <= 3 else 30)

		panel.add_child(label)
		score_bar.add_child(panel)
		score_panels.append(panel)
		score_labels.append(label)
		shown_scores.append(0)


# ---------- Actualización ----------

func _refresh() -> void:
	var finished := session.finished
	var has_clue := session.has_clue()

	# Pausa (no se muestra sobre los resultados finales)
	var want_pause := session.paused and not finished
	if want_pause != _pause_shown:
		_pause_shown = want_pause
		_fade_overlay(pause_overlay, want_pause)

	board_view.visible = not has_clue and not finished
	clue_panel.visible = has_clue and not finished
	results_box.visible = finished
	score_bar.visible = not finished

	if finished:
		_show_results()
		return
	_results_shown = false

	board_view.refresh()
	_update_scoreboard()

	if has_clue:
		var key := "%d:%d" % [int(session.clue["c"]), int(session.clue["r"])]
		var revealed := bool(session.clue["revealed"])
		var is_new := key != _clue_key
		_build_clue_content()
		if is_new:
			_clue_key = key
			UIFX.pop_in(clue_panel, 0.0, 0.35)
		elif revealed and not _last_revealed:
			UIFX.pulse(clue_ui["answer_box"] as Control, 1.05)
		_last_revealed = revealed
	elif _clue_key != "":
		# Se cerró la pista: el tablero vuelve con un pequeño rebote
		_clue_key = ""
		_last_revealed = false
		UIFX.pop_in(board_view, 0.0, 0.3)


func _build_clue_content() -> void:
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
	cat_label.add_theme_font_size_override("font_size", 38)
	cat_label.add_theme_color_override("font_color", Color("#9FD0FF"))
	var value_label := Label.new()
	value_label.text = str(clue["value"])
	value_label.add_theme_font_size_override("font_size", 70)
	value_label.add_theme_color_override("font_color", GOLD)
	value_label.add_theme_color_override("font_outline_color", Color("#0A1F44"))
	value_label.add_theme_constant_override("outline_size", 12)
	head.add_child(cat_label)
	head.add_child(value_label)
	clue_box.add_child(head)

	if bool(clue["double"]):
		var banner := Label.new()
		banner.text = "¡CASILLA DOBLE!  Esta pregunta vale el doble"
		banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		banner.add_theme_font_size_override("font_size", 40)
		banner.add_theme_color_override("font_color", Color("#FF7043"))
		clue_box.add_child(banner)

	# La pista
	var question_label := Label.new()
	question_label.text = str(q.get("question", ""))
	question_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	question_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	question_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	question_label.custom_minimum_size = Vector2(0, 170)
	question_label.add_theme_font_size_override("font_size", 60)
	clue_box.add_child(question_label)

	# Opciones como botones clicables (si se activaron): los equipos pueden responder directamente en la pantalla pública
	if JeopardyConfig.show_options:
		var options: Array = clue["options"]
		for i in options.size():
			var b := Button.new()
			b.text = "%s)  %s" % [LETTERS[i], str(options[i])]
			b.custom_minimum_size = Vector2(0, 56)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.add_theme_font_size_override("font_size", 36)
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

	# Cronómetro
	if JeopardyConfig.seconds > 0 and not revealed:
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 26)
		bar.show_percentage = false
		bar.step = 0.01
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color("#2A3B4A")
		bg.set_corner_radius_all(12)
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color("#1E88E5")
		fill.set_corner_radius_all(12)
		bar.add_theme_stylebox_override("background", bg)
		bar.add_theme_stylebox_override("fill", fill)
		clue_box.add_child(bar)
		clue_ui["bar"] = bar
		clue_ui["fill"] = fill
		_update_timer_bar()

	# Respuesta (aparece al revelarla; ocupa su lugar desde el inicio)
	var answer_box := VBoxContainer.new()
	answer_box.custom_minimum_size = Vector2(0, 120)
	if revealed:
		var answer_label := Label.new()
		answer_label.text = "Respuesta: " + str(clue["correct_text"])
		answer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		answer_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		answer_label.add_theme_font_size_override("font_size", 52)
		answer_label.add_theme_color_override("font_color", COLOR_TEXT_OK)
		answer_box.add_child(answer_label)

		var explanation := str(q.get("explanation", ""))
		if explanation != "" and GameSettings.show_explanations:
			var explanation_label := Label.new()
			explanation_label.text = explanation
			explanation_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			explanation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			explanation_label.add_theme_font_size_override("font_size", 28)
			explanation_label.modulate.a = 0.9
			answer_box.add_child(explanation_label)
	clue_box.add_child(answer_box)
	clue_ui["answer_box"] = answer_box

	# Línea de estado: quién responde o el resultado
	var status := Label.new()
	status.text = str(clue["status"])
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.custom_minimum_size = Vector2(0, 50)
	status.add_theme_font_size_override("font_size", 38)
	status.add_theme_color_override("font_color", _status_color())
	clue_box.add_child(status)


func _status_color() -> Color:
	match str(session.clue.get("status_kind", "info")):
		"ok":
			return COLOR_TEXT_OK
		"bad":
			return COLOR_TEXT_BAD
		"team":
			return _team_color(int(session.clue["team"])).lightened(0.3)
	return Color.WHITE


## La barra de tiempo se actualiza en cada cuadro (la consola es quien hace avanzar el reloj).
func _process(_delta: float) -> void:
	if session != null and session.has_clue():
		_update_timer_bar()


func _update_timer_bar() -> void:
	if not clue_ui.has("bar") or not is_instance_valid(clue_ui["bar"]):
		return
	var total := maxf(float(session.clue["time_total"]), 1.0)
	var left := float(session.clue["time_left"])
	var bar := clue_ui["bar"] as ProgressBar
	bar.max_value = total
	bar.value = left
	(clue_ui["fill"] as StyleBoxFlat).bg_color = COLOR_BAD if left <= total * 0.25 else Color("#1E88E5")


# ---------- Marcador ----------

func _update_scoreboard() -> void:
	for t in score_panels.size():
		var color := _team_color(t)
		var active: bool = t == session.picker

		var sb := StyleBoxFlat.new()
		sb.bg_color = color.darkened(0.2) if active else COLOR_PANEL
		sb.border_color = color
		sb.set_border_width_all(4 if active else 3)
		sb.set_corner_radius_all(14)
		sb.content_margin_left = 14
		sb.content_margin_right = 14
		sb.content_margin_top = 10
		sb.content_margin_bottom = 10
		(score_panels[t] as PanelContainer).add_theme_stylebox_override("panel", sb)

		# El puntaje sube o baja contando
		var label := score_labels[t] as Label
		var team_name := session.team_name(t)
		var formatter := func(v: int) -> String: return "%s · %d" % [team_name, v]
		var new_score := int(session.scores[t])
		if int(shown_scores[t]) != new_score:
			UIFX.count_to(label, int(shown_scores[t]), new_score, 0.6, formatter)
			UIFX.pulse(score_panels[t] as Control, 1.05)
			shown_scores[t] = new_score
		else:
			label.text = formatter.call(new_score)


# ---------- Resultados ----------

func _show_results() -> void:
	for child in results_box.get_children():
		results_box.remove_child(child)
		child.queue_free()

	var rows: Array = []
	rows.append(_big_label("Fin del juego", 80, GOLD))
	for e in session.ranking():
		var color := _team_color(int(e["team"])).lightened(0.25)
		var font_size := 72 if int(e["rank"]) == 1 else 56
		rows.append(_big_label("%d.  %s  —  %d pts" % [int(e["rank"]), str(e["name"]), int(e["score"])], font_size, color))
	rows.append(_big_label(session.winner_text(), 64, Color("#42A5F5")))

	for row in rows:
		results_box.add_child(row)

	# La primera vez: aparecen uno por uno y cae confeti
	if not _results_shown:
		_results_shown = true
		UIFX.stagger_in(rows, 0.3, 0.2)
		UIFX.confetti(self)
		Audio.play_sfx("victory")


func _big_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


# ---------- Utilidades ----------

func _team_color(t: int) -> Color:
	return GameSession.TEAM_COLORS[t % GameSession.TEAM_COLORS.size()]


func _fade_overlay(overlay: Control, show_it: bool) -> void:
	if overlay.has_meta("fx_tween"):
		var old: Tween = overlay.get_meta("fx_tween")
		if old and old.is_valid():
			old.kill()

	var t := overlay.create_tween()
	overlay.set_meta("fx_tween", t)
	if show_it:
		overlay.visible = true
		t.tween_property(overlay, "modulate:a", 1.0, 0.3)
	else:
		t.tween_property(overlay, "modulate:a", 0.0, 0.25)
		t.tween_callback(overlay.hide)


## Se pulsa una opción en la pantalla pública: envía a la sesión para juzgar automáticamente
func _on_option_pressed(option_index: int) -> void:
	if session == null or not session.has_clue() or bool(session.clue["revealed"]):
		return
	session.submit_answer(option_index)


# Si el anfitrión hace clic en esta ventana, las teclas se reenvían a la consola
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and session != null:
		session.key_forwarded.emit(key)
