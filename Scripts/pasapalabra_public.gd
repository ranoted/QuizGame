extends Control
## Pantalla pública de Pasapalabra (televisor/proyector).
## Igual que el modo normal: rosco circular en el centro, scoreboards a los lados, pregunta abajo.
## No muestra botones de respuesta (solo vista).

const PURPLE := Color("#8E24AA")
const PURPLE_LIGHT := Color("#CE93D8")
const PURPLE_DARK := Color("#4A148C")
const GOLD := Color("#FFD54F")
const COLOR_PANEL := Color("#1B2A38")
const COLOR_OK := Color("#43A047")
const COLOR_BAD := Color("#E53935")

var session: PasapalabraSession

var root_box: VBoxContainer
var rosco_panel: PanelContainer
var rosco_container: Control
var letter_buttons: Array = []
var question_panel: PanelContainer
var question_box: VBoxContainer
var timer_bar: ProgressBar
var timer_fill: StyleBoxFlat
var timer_label: Label
var left_scoreboard: VBoxContainer
var right_scoreboard: VBoxContainer
var current_player_label: Label
var _last_finished: bool = false

var score_panels: Array = []
var score_labels: Array = []
var shown_scores: Array = []
var last_tick_sec: int = -1

var pause_overlay: ColorRect
var _pause_shown: bool = false

# Colores de equipos (igual que GameSession)
const TEAM_COLORS: Array[Color] = [
	Color("#2196F3"),  # Azul
	Color("#E91E63"),  # Rosa/Rojo
	Color("#4CAF50"),  # Verde
	Color("#FF9800"),  # Naranja
]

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
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	root_box = VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 10)
	margin.add_child(root_box)

	# Cabecera con título y timer
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	root_box.add_child(header)

	var title: Label = Label.new()
	title.text = "PASAPALABRA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 48)
	title.add_theme_color_override("font_color", GOLD)
	title.add_theme_color_override("font_outline_color", PURPLE_DARK)
	title.add_theme_constant_override("outline_size", 8)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	# Temporizador (si hay límite)
	if PasapalabraConfig.time_per_rosco > 0:
		var timer_box: VBoxContainer = VBoxContainer.new()
		timer_box.alignment = BoxContainer.ALIGNMENT_CENTER
		timer_box.custom_minimum_size = Vector2(180, 0)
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

	# Área principal horizontal: scoreboard izquierda + centro (rosco+pregunta) + scoreboard derecha
	var main_area: HBoxContainer = HBoxContainer.new()
	main_area.add_theme_constant_override("separation", 20)
	main_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_box.add_child(main_area)

	# === SCOREBOARD IZQUIERDA (equipos impares: 1, 3, ...) ===
	left_scoreboard = VBoxContainer.new()
	left_scoreboard.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	left_scoreboard.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_scoreboard.add_theme_constant_override("separation", 10)
	left_scoreboard.alignment = BoxContainer.ALIGNMENT_CENTER
	main_area.add_child(left_scoreboard)

	# === CENTRO: Rosco + Pregunta ===
	var center_area: VBoxContainer = VBoxContainer.new()
	center_area.add_theme_constant_override("separation", 12)
	center_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_area.add_child(center_area)

	# Rosco circular
	rosco_panel = PanelContainer.new()
	rosco_panel.custom_minimum_size = Vector2(540, 540)
	rosco_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rosco_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color("#0D1B2A")
	sb.border_color = PURPLE  # Se actualiza en _refresh()
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(20)
	sb.content_margin_left = 40
	sb.content_margin_right = 40
	sb.content_margin_top = 40
	sb.content_margin_bottom = 40
	rosco_panel.add_theme_stylebox_override("panel", sb)
	center_area.add_child(rosco_panel)

	rosco_container = Control.new()
	rosco_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rosco_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rosco_container.custom_minimum_size = Vector2(460, 460)
	rosco_panel.add_child(rosco_container)

	_build_rosco_letters()

	# Panel de pregunta (sin botones)
	question_panel = PanelContainer.new()
	question_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	question_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	question_panel.custom_minimum_size = Vector2(0, 110)
	var qsb: StyleBoxFlat = StyleBoxFlat.new()
	qsb.bg_color = Color("#10283A")
	qsb.border_color = PURPLE_LIGHT
	qsb.set_border_width_all(3)
	qsb.set_corner_radius_all(16)
	qsb.content_margin_left = 30
	qsb.content_margin_right = 30
	qsb.content_margin_top = 20
	qsb.content_margin_bottom = 20
	question_panel.add_theme_stylebox_override("panel", qsb)
	center_area.add_child(question_panel)

	question_box = VBoxContainer.new()
	question_box.alignment = BoxContainer.ALIGNMENT_CENTER
	question_box.add_theme_constant_override("separation", 10)
	question_panel.add_child(question_box)

	# Etiqueta de turno actual
	current_player_label = Label.new()
	current_player_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	current_player_label.add_theme_font_size_override("font_size", 26)
	current_player_label.add_theme_color_override("font_color", PURPLE_LIGHT)
	current_player_label.add_theme_color_override("font_outline_color", PURPLE_DARK)
	current_player_label.add_theme_constant_override("outline_size", 4)
	current_player_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	center_area.add_child(current_player_label)

	# === SCOREBOARD DERECHA (equipos pares: 2, 4, ...) ===
	right_scoreboard = VBoxContainer.new()
	right_scoreboard.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	right_scoreboard.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_scoreboard.add_theme_constant_override("separation", 10)
	right_scoreboard.alignment = BoxContainer.ALIGNMENT_CENTER
	main_area.add_child(right_scoreboard)

	# Construir scoreboards iniciales
	_build_scoreboards()

	# Pausa overlay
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

func _build_rosco_letters() -> void:
	letter_buttons.clear()
	var rosco: Array = session.get_current_rosco()
	var count := rosco.size()
	# Posicionar 26 letras en círculo (empezando arriba y en sentido horario)
	# A está en la posición 0 (arriba), luego B, C... en sentido horario
	for i in count:
		var r: Dictionary = rosco[i]
		var b: Button = Button.new()
		b.custom_minimum_size = Vector2(50, 50)
		b.add_theme_font_size_override("font_size", 24)
		b.add_theme_color_override("font_color", Color.WHITE)
		b.focus_mode = Control.FOCUS_NONE
		b.text = str(r["letter"])
		b.disabled = true
		UIFX.paint_button(b, COLOR_PANEL)
		UIFX.setup_button(b)
		rosco_container.add_child(b)
		letter_buttons.append(b)

	# Posicionar en círculo después de añadir todos (para que tengan tamaño correcto)
	call_deferred("_position_rosco_letters")


func _position_rosco_letters() -> void:
	var count := letter_buttons.size()
	if count == 0:
		return
	# Usar el tamaño del contenedor interno (sin márgenes) para calcular el centro
	var panel_size: Vector2 = rosco_container.size
	var center: Vector2 = panel_size / 2.0
	# Radio que deja espacio para los botones de 50px
	var radius: float = min(center.x, center.y) - 30.0
	for i in count:
		var b: Button = letter_buttons[i]
		# A (índice 0) arriba, luego sentido horario
		# Ángulo: -90° (arriba) + i * (360/count)
		var angle_deg: float = -90.0 + i * (360.0 / count)
		var angle_rad: float = deg_to_rad(angle_deg)
		var pos: Vector2 = center + Vector2(cos(angle_rad), sin(angle_rad)) * radius
		# Centrar el botón en la posición
		b.position = pos - b.size / 2.0
		# No rotar el texto para que se lea bien
		b.rotation = 0.0


func _build_scoreboards() -> void:
	for child in left_scoreboard.get_children():
		left_scoreboard.remove_child(child)
		child.queue_free()
	for child in right_scoreboard.get_children():
		right_scoreboard.remove_child(child)
		child.queue_free()

	for t in session.team_count():
		# Alternar: equipos impares (índice 0, 2...) a la izquierda, pares (1, 3...) a la derecha
		var parent: Control = left_scoreboard if (t % 2 == 0) else right_scoreboard

		var panel: PanelContainer = PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		panel.custom_minimum_size = Vector2(180, 0)
		var psb: StyleBoxFlat = StyleBoxFlat.new()
		psb.bg_color = COLOR_PANEL
		psb.border_color = TEAM_COLORS[t % TEAM_COLORS.size()]
		psb.set_border_width_all(3)
		psb.set_corner_radius_all(12)
		psb.content_margin_left = 20
		psb.content_margin_right = 20
		psb.content_margin_top = 16
		psb.content_margin_bottom = 16
		panel.add_theme_stylebox_override("panel", psb)

		var label: Label = Label.new()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 32)
		label.add_theme_color_override("font_color", Color.WHITE)
		panel.add_child(label)

		parent.add_child(panel)
		# Guardar referencias en arrays indexados por team index
		if score_panels.size() <= t:
			score_panels.resize(t + 1)
			score_labels.resize(t + 1)
			shown_scores.resize(t + 1)
		score_panels[t] = panel
		score_labels[t] = label
		shown_scores[t] = 0


func _refresh() -> void:
	var finished: bool = session.finished
	var has_clue: bool = not finished and not session.get_current_clue().is_empty()

	# Pausa (no se muestra sobre los resultados finales)
	var want_pause := session.paused and not finished
	if want_pause != _pause_shown:
		_pause_shown = want_pause
		_fade_overlay(pause_overlay, want_pause)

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
	for child in rosco_container.get_children():
		rosco_container.remove_child(child)
		child.queue_free()
	_build_rosco_letters()


func _update_rosco_border() -> void:
	if rosco_panel == null or session == null:
		return
	var team_idx: int = session.current_player
	if team_idx >= 0 and team_idx < session.team_count():
		var team_color: Color = TEAM_COLORS[team_idx % TEAM_COLORS.size()]
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = Color("#0D1B2A")
		sb.border_color = team_color
		sb.set_border_width_all(6)
		sb.set_corner_radius_all(20)
		sb.content_margin_left = 40
		sb.content_margin_right = 40
		sb.content_margin_top = 40
		sb.content_margin_bottom = 40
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
				var passed_color: Color = Color("#F9A825")
				var passed_text: Color = Color("#101820")
				UIFX.paint_button(b, passed_color)
				b.add_theme_color_override("font_color", passed_text)
			"empty":
				var empty_color: Color = Color("#37474F")
				var empty_text: Color = Color("#78909C")
				UIFX.paint_button(b, empty_color)
				b.add_theme_color_override("font_color", empty_text)
			"revealed":
				var revealed_color: Color = Color("#1E88E5")
				UIFX.paint_button(b, revealed_color)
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
		_show_results()
		return

	var clue: Dictionary = session.get_current_clue()
	var status: String = str(clue["status"])

	# Si no hay clue o está en estado "entre turnos" (vacío)
	if clue.is_empty() or status == "empty":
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

	# Letra actual (si está activado)
	if PasapalabraConfig.show_letter_hint:
		var letter_label: Label = Label.new()
		letter_label.text = "Letra:  %s" % str(clue["letter"])
		letter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		letter_label.add_theme_font_size_override("font_size", 48)
		letter_label.add_theme_color_override("font_color", GOLD)
		letter_label.add_theme_color_override("font_outline_color", PURPLE_DARK)
		letter_label.add_theme_constant_override("outline_size", 4)
		question_box.add_child(letter_label)

	# Pregunta
	var question_label: Label = Label.new()
	question_label.text = str(q.get("question", ""))
	question_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	question_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	question_label.custom_minimum_size = Vector2(0, 80)
	question_label.add_theme_font_size_override("font_size", 32)
	question_box.add_child(question_label)

	# Respuesta correcta (se muestra cuando se revela o responde)
	var show_answer: bool = status != "pending"
	var answer_label: Label = Label.new()
	answer_label.text = "Respuesta: %s" % str(clue["correct_text"])
	answer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	answer_label.add_theme_font_size_override("font_size", 28)
	answer_label.add_theme_color_override("font_color", COLOR_OK)
	answer_label.visible = show_answer
	answer_label.name = "answer_label"
	question_box.add_child(answer_label)

	# Indicador de estado
	var status_label: Label = Label.new()
	match status:
		"pending":
			status_label.text = "Jugador respondiendo..."
		"revealed":
			status_label.text = "Respuesta revelada por el presentador"
		"correct":
			status_label.text = "¡Correcto!"
		"incorrect":
			status_label.text = "Incorrecto"
		"passed":
			status_label.text = "Pasapalabra"
		"empty":
			status_label.text = ""
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_font_size_override("font_size", 20)
	status_label.add_theme_color_override("font_color", PURPLE_LIGHT)
	status_label.modulate.a = 0.7
	question_box.add_child(status_label)


func _update_scoreboard() -> void:
	for t in session.team_count():
		if t >= score_labels.size():
			continue
		var label: Label = score_labels[t]
		var name: String = session.team_name(t)
		var score: int = int(session.scores[t])
		var is_current: bool = t == session.current_player
		var finished: bool = session.is_team_finished(t)

		label.text = "%s\n%d" % [name, score]
		if finished:
			label.text += "  ✓"

		if int(shown_scores[t]) != score:
			UIFX.count_to(label, int(shown_scores[t]), score, 0.5, func(v: int) -> String: return "%s\n%d" % [name, v])
			UIFX.pulse(score_panels[t] as Control, 1.05)
			shown_scores[t] = score

		# Resaltar jugador actual con borde más grueso, color más brillante y pulso
		var psb: StyleBoxFlat = StyleBoxFlat.new()
		var team_color: Color = TEAM_COLORS[t % TEAM_COLORS.size()]
		psb.bg_color = COLOR_PANEL
		if is_current:
			psb.border_color = team_color.lightened(0.7)
			psb.set_border_width_all(6)
			psb.shadow_color = team_color
			psb.shadow_size = 12
			psb.shadow_offset = Vector2(0, 0)
			# Pulso continuo en el panel del jugador actual
			UIFX.pulse(score_panels[t] as Control, 1.04)
		elif finished:
			psb.border_color = COLOR_OK
			psb.set_border_width_all(4)
			psb.shadow_color = Color(0, 0, 0, 0.35)
			psb.shadow_size = 6
			psb.shadow_offset = Vector2(0, 4)
		else:
			psb.border_color = team_color
			psb.set_border_width_all(3)
			psb.shadow_color = Color(0, 0, 0, 0.35)
			psb.shadow_size = 6
			psb.shadow_offset = Vector2(0, 4)
		psb.set_corner_radius_all(12)
		psb.content_margin_left = 16
		psb.content_margin_right = 16
		psb.content_margin_top = 8
		psb.content_margin_bottom = 8
		(score_panels[t] as PanelContainer).add_theme_stylebox_override("panel", psb)


func _update_current_player() -> void:
	if session.finished:
		current_player_label.text = "¡Rosco completado!"
		current_player_label.add_theme_color_override("font_color", GOLD)
		current_player_label.add_theme_color_override("font_outline_color", PURPLE_DARK)
		current_player_label.add_theme_constant_override("outline_size", 4)
	else:
		var player_count: int = session.team_count()
		if player_count >= 2:
			current_player_label.text = "▶  TURNO DE: %s  ◀" % session.team_name(session.current_player).to_upper()
		else:
			current_player_label.text = "Turno de: %s" % session.team_name(session.current_player)
		var team_color: Color = TEAM_COLORS[session.current_player % TEAM_COLORS.size()]
		current_player_label.add_theme_color_override("font_color", team_color.lightened(0.3))
		current_player_label.add_theme_color_override("font_outline_color", team_color.darkened(0.5))
		current_player_label.add_theme_constant_override("outline_size", 3)
		# Pulso visual en el label del turno
		UIFX.pulse(current_player_label, 1.08)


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
	rows.append(_big_label("¡Rosco completado!", 64, GOLD))

	var ranking: Array = []
	for t in session.team_count():
		ranking.append({"team": t, "name": session.team_name(t), "score": int(session.scores[t])})
	ranking.sort_custom(func(a: Dictionary, b: Dictionary): return int(a["score"]) > int(b["score"]))

	for i in ranking.size():
		var e: Dictionary = ranking[i]
		var color: Color = TEAM_COLORS[e["team"] % TEAM_COLORS.size()].lightened(0.25)
		var font_size: int = 56 if i == 0 else 42
		rows.append(_big_label("%d.  %s  —  %d aciertos" % [i + 1, str(e["name"]), e["score"]], font_size, color))

	if ranking.size() > 0 and int(ranking[0]["score"]) == int(ranking[ranking.size() - 1]["score"]):
		rows.append(_big_label("¡Empate!", 48, Color("#42A5F5")))
	elif ranking.size() > 0:
		rows.append(_big_label("¡Ganó %s!" % str(ranking[0]["name"]), 56, Color("#42A5F5")))

	for row in rows:
		question_box.add_child(row)

	UIFX.stagger_in(rows, 0.2, 0.1)
	Audio.play_sfx("victory")


func _big_label(text: String, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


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


func _process(delta: float) -> void:
	if session != null and not session.finished:
		session.tick(delta)
		_update_timer()


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key and key.pressed and not key.echo and session != null:
		session.key_forwarded.emit(key)