extends Control
## Pantalla pública de Pasapalabra (televisor/proyector).
## Solo muestra el rosco del jugador actual, la pregunta actual y el marcador.

const PURPLE := Color("#8E24AA")
const PURPLE_LIGHT := Color("#CE93D8")
const PURPLE_DARK := Color("#4A148C")
const GOLD := Color("#FFD54F")
const PANEL_BLUE := Color("#0B2A5B")
const COLOR_PANEL := Color("#1B2A38")
const COLOR_OK := Color("#43A047")
const COLOR_BAD := Color("#E53935")
const COLOR_TEXT_OK := Color("#66BB6A")
const COLOR_TEXT_BAD := Color("#EF5350")

var session: PasapalabraSession

var root_box: VBoxContainer
var rosco_grid: GridContainer
var letter_buttons: Array = []
var rosco_panel: PanelContainer
var question_panel: PanelContainer
var question_box: VBoxContainer
var timer_bar: ProgressBar
var timer_fill: StyleBoxFlat
var timer_label: Label
var score_bar: HBoxContainer
var score_labels: Array = []
var score_panels: Array = []
var shown_scores: Array = []
var current_player_label: Label
var _last_finished: bool = false

func _ready() -> void:
	BackgroundFX.add_to(self)
	if session == null:
		return

	_build_ui()
	session.changed.connect(_refresh)
	_refresh()
	UIFX.fade_in(root_box, 0.5)

func _build_ui() -> void:
	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 40)
	margin.add_theme_constant_override("margin_right", 40)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 26)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	root_box = VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 12)
	margin.add_child(root_box)

	var title: Label = Label.new()
	title.text = "PASAPALABRA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 56)
	title.add_theme_color_override("font_color", GOLD)
	title.add_theme_color_override("font_outline_color", PURPLE_DARK)
	title.add_theme_constant_override("outline_size", 10)
	root_box.add_child(title)

	# Área principal: rosco a la izquierda, pregunta a la derecha
	var main_area: HBoxContainer = HBoxContainer.new()
	main_area.add_theme_constant_override("separation", 24)
	main_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_box.add_child(main_area)

	# Rosco público - circular como en el juego
	rosco_panel = PanelContainer.new()
	rosco_panel.custom_minimum_size = Vector2(500, 500)
	rosco_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rosco_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color("#0D1B2A")
	sb.border_color = PURPLE  # Se actualiza en _refresh()
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(20)
	sb.content_margin_left = 30
	sb.content_margin_right = 30
	sb.content_margin_top = 30
	sb.content_margin_bottom = 30
	rosco_panel.add_theme_stylebox_override("panel", sb)
	main_area.add_child(rosco_panel)

	rosco_grid = GridContainer.new()
	rosco_grid.columns = 5
	rosco_grid.add_theme_constant_override("h_separation", 8)
	rosco_grid.add_theme_constant_override("v_separation", 8)
	rosco_panel.add_child(rosco_grid)

	_build_rosco_letters()

	# Panel de pregunta
	question_panel = PanelContainer.new()
	question_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	question_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var qsb: StyleBoxFlat = StyleBoxFlat.new()
	qsb.bg_color = Color("#10283A")
	qsb.border_color = PURPLE_LIGHT
	qsb.set_border_width_all(3)
	qsb.set_corner_radius_all(16)
	qsb.content_margin_left = 30
	qsb.content_margin_right = 30
	qsb.content_margin_top = 25
	qsb.content_margin_bottom = 25
	question_panel.add_theme_stylebox_override("panel", qsb)
	main_area.add_child(question_panel)

	question_box = VBoxContainer.new()
	question_box.alignment = BoxContainer.ALIGNMENT_CENTER
	question_box.add_theme_constant_override("separation", 16)
	question_panel.add_child(question_box)

	# Marcador
	_build_scoreboard()

	# Turno actual
	current_player_label = Label.new()
	current_player_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	current_player_label.add_theme_font_size_override("font_size", 30)
	current_player_label.add_theme_color_override("font_color", PURPLE_LIGHT)
	root_box.add_child(current_player_label)

	# Temporizador (si hay límite)
	if PasapalabraConfig.time_per_rosco > 0:
		var timer_box: VBoxContainer = VBoxContainer.new()
		timer_box.alignment = BoxContainer.ALIGNMENT_CENTER
		timer_box.custom_minimum_size = Vector2(0, 60)
		root_box.add_child(timer_box)

		timer_label = Label.new()
		timer_label.text = _format_time(PasapalabraConfig.time_per_rosco)
		timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		timer_label.add_theme_font_size_override("font_size", 42)
		timer_label.add_theme_color_override("font_color", GOLD)
		timer_box.add_child(timer_label)

		timer_bar = ProgressBar.new()
		timer_bar.custom_minimum_size = Vector2(400, 22)
		timer_bar.max_value = PasapalabraConfig.time_per_rosco
		timer_bar.value = PasapalabraConfig.time_per_rosco
		timer_bar.show_percentage = false
		var bar_bg: StyleBoxFlat = StyleBoxFlat.new()
		bar_bg.bg_color = Color("#2A3B4A")
		bar_bg.set_corner_radius_all(10)
		timer_fill = StyleBoxFlat.new()
		timer_fill.bg_color = PURPLE
		timer_fill.set_corner_radius_all(10)
		timer_bar.add_theme_stylebox_override("background", bar_bg)
		timer_bar.add_theme_stylebox_override("fill", timer_fill)
		timer_box.add_child(timer_bar)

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
	score_bar = HBoxContainer.new()
	score_bar.add_theme_constant_override("separation", 16)
	score_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	root_box.add_child(score_bar)

	for t in session.team_count():
		var panel: PanelContainer = PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var team_color: Color = GameSession.TEAM_COLORS[t % GameSession.TEAM_COLORS.size()]
		var psb: StyleBoxFlat = StyleBoxFlat.new()
		psb.bg_color = COLOR_PANEL
		psb.border_color = team_color
		psb.set_border_width_all(4)
		psb.set_corner_radius_all(16)
		psb.content_margin_left = 24
		psb.content_margin_right = 24
		psb.content_margin_top = 12
		psb.content_margin_bottom = 12
		panel.add_theme_stylebox_override("panel", psb)

		var box: VBoxContainer = VBoxContainer.new()
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_theme_constant_override("separation", 4)
		panel.add_child(box)

		var name: Label = Label.new()
		name.text = session.team_name(t)
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name.add_theme_font_size_override("font_size", 28)
		name.add_theme_color_override("font_color", Color.WHITE)
		box.add_child(name)

		var score: Label = Label.new()
		score.text = "0"
		score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		score.add_theme_font_size_override("font_size", 42)
		score.add_theme_color_override("font_color", team_color.lightened(0.3))
		box.add_child(score)

		score_bar.add_child(panel)
		score_panels.append(panel)
		score_labels.append(score)
		shown_scores.append(0)

func _refresh() -> void:
	var finished: bool = session.finished
	var has_clue: bool = not finished and not session.get_current_clue().is_empty()

	# Reconstruir rosco si cambió de jugador
	var current_rosco: Array = session.get_current_rosco()
	if letter_buttons.size() != current_rosco.size():
		_rebuild_rosco()
	else:
		_update_rosco_letters()

	# Actualizar color del borde del rosco según jugador actual
	_update_rosco_border()

	_update_question_panel()
	_update_scoreboard()
	_update_current_player()
	_update_timer()

	if finished and not _last_finished:
		_last_finished = true
		_show_results()
	elif not finished:
		_last_finished = false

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
		sb.content_margin_left = 30
		sb.content_margin_right = 30
		sb.content_margin_top = 30
		sb.content_margin_bottom = 30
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
				UIFX.paint_button(b, Color("#F9A825"))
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
					UIFX.pulse(b, 1.1)
				else:
					UIFX.paint_button(b, COLOR_PANEL)
					b.add_theme_color_override("font_color", Color.WHITE)

func _update_question_panel() -> void:
	for child in question_box.get_children():
		question_box.remove_child(child)
		child.queue_free()

	if session.finished:
		return

	var clue: Dictionary = session.get_current_clue()
	if clue.is_empty() or clue["status"] != "pending":
		var waiting: Label = Label.new()
		waiting.text = "Esperando respuesta..."
		waiting.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		waiting.add_theme_font_size_override("font_size", 36)
		waiting.add_theme_color_override("font_color", PURPLE_LIGHT)
		question_box.add_child(waiting)
		return

	var q: Dictionary = clue["question"]
	if q == null:
		return

	# Letra (si está activado)
	if PasapalabraConfig.show_letter_hint:
		var letter_label: Label = Label.new()
		letter_label.text = "Letra:  %s" % str(clue["letter"])
		letter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		letter_label.add_theme_font_size_override("font_size", 64)
		letter_label.add_theme_color_override("font_color", GOLD)
		letter_label.add_theme_color_override("font_outline_color", PURPLE_DARK)
		letter_label.add_theme_constant_override("outline_size", 8)
		question_box.add_child(letter_label)

	# Pregunta
	var question_label: Label = Label.new()
	question_label.text = str(q.get("question", ""))
	question_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	question_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	question_label.custom_minimum_size = Vector2(0, 140)
	question_label.add_theme_font_size_override("font_size", 42)
	question_box.add_child(question_label)

	# Indicador de estado (el público no ve la respuesta hasta que se revela)
	var status_label: Label = Label.new()
	status_label.text = "Jugador respondiendo..."
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_font_size_override("font_size", 28)
	status_label.add_theme_color_override("font_color", PURPLE_LIGHT)
	status_label.modulate.a = 0.8
	question_box.add_child(status_label)

func _update_scoreboard() -> void:
	for t in session.team_count():
		var label: Label = score_labels[t]
		var name: String = session.team_name(t)
		var score: int = int(session.scores[t])
		var is_current: bool = t == session.current_player
		var finished: bool = session.is_team_finished(t)

		label.text = "%s\n%d" % [name, score]
		if finished:
			label.text += "  ✓"

		if int(shown_scores[t]) != score:
			UIFX.count_to(label, int(shown_scores[t]), score, 0.5)
			UIFX.pulse(score_panels[t] as Control, 1.05)
			shown_scores[t] = score

		var team_color: Color = GameSession.TEAM_COLORS[t % GameSession.TEAM_COLORS.size()]
		var psb: StyleBoxFlat = StyleBoxFlat.new()
		psb.bg_color = COLOR_PANEL
		if is_current:
			psb.border_color = team_color.lightened(0.5)
			psb.set_border_width_all(6)
		elif finished:
			psb.border_color = COLOR_OK
			psb.set_border_width_all(4)
		else:
			psb.border_color = team_color
			psb.set_border_width_all(4)
		psb.set_corner_radius_all(16)
		psb.content_margin_left = 24
		psb.content_margin_right = 24
		psb.content_margin_top = 12
		psb.content_margin_bottom = 12
		(score_panels[t] as PanelContainer).add_theme_stylebox_override("panel", psb)

func _update_current_player() -> void:
	if session.finished:
		current_player_label.text = "¡Rosco completado!"
		current_player_label.add_theme_color_override("font_color", GOLD)
	else:
		current_player_label.text = "Turno de: %s" % session.team_name(session.current_player)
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

func _format_time(seconds: float) -> String:
	var s: int = int(ceil(seconds))
	var m: int = s / 60
	s = s % 60
	return "%d:%02d" % [m, s]

func _show_results() -> void:
	for child in question_box.get_children():
		question_box.remove_child(child)
		child.queue_free()

	var rows: Array = []
	rows.append(_big_label("¡Rosco completado!", 72, GOLD))

	var ranking: Array = []
	for t in session.team_count():
		ranking.append({"team": t, "name": session.team_name(t), "score": int(session.scores[t])})
	ranking.sort_custom(func(a: Dictionary, b: Dictionary): return int(a["score"]) > int(b["score"]))

	for i in ranking.size():
		var e: Dictionary = ranking[i]
		var color: Color = GameSession.TEAM_COLORS[e["team"] % GameSession.TEAM_COLORS.size()].lightened(0.25)
		var font_size: int = 64 if i == 0 else 48
		rows.append(_big_label("%d.  %s  —  %d aciertos" % [i + 1, str(e["name"]), e["score"]], font_size, color))

	if ranking.size() > 0 and int(ranking[0]["score"]) == int(ranking[ranking.size() - 1]["score"]):
		rows.append(_big_label("¡Empate!", 56, Color("#42A5F5")))
	elif ranking.size() > 0:
		rows.append(_big_label("¡Ganó %s!" % str(ranking[0]["name"]), 64, Color("#42A5F5")))

	for row in rows:
		question_box.add_child(row)

	UIFX.stagger_in(rows, 0.3, 0.2)
	UIFX.confetti(self)
	Audio.play_sfx("victory")

func _big_label(text: String, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

func _process(delta: float) -> void:
	if session != null and not session.finished:
		session.tick(delta)
		_update_timer()

func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key and key.pressed and not key.echo and session != null:
		session.key_forwarded.emit(key)