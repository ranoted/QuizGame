extends Control
## Pasapalabra: modo normal (una sola pantalla).
## El rosco de letras contra el reloj. Jugadores turnándose.

const MENU_SCENE := "res://Scenes/Menu/MainMenu.tscn"
const SETUP_SCENE := "res://Scenes/Pasapalabra/PasapalabraSetup.tscn"

const PURPLE := Color("#8E24AA")
const PURPLE_LIGHT := Color("#CE93D8")
const PURPLE_DARK := Color("#4A148C")
const GOLD := Color("#FFD54F")
const COLOR_OK := Color("#43A047")
const COLOR_BAD := Color("#E53935")
const COLOR_PANEL := Color("#1B2A38")
const COLOR_TEXT_OK := Color("#66BB6A")
const COLOR_TEXT_BAD := Color("#EF5350")
const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
const ROSCO_RADIUS := 200.0
const ROSCO_CENTER := Vector2(250, 250)

var session: PasapalabraSession
var root_box: VBoxContainer
var rosco_container: Control
var rosco_panel: PanelContainer
var letter_buttons: Array[Button] = []
var question_panel: PanelContainer
var question_box: VBoxContainer
var timer_bar: ProgressBar
var timer_fill: StyleBoxFlat
var timer_label: Label
var score_labels: Array = []
var score_panels: Array = []
var shown_scores: Array = []
var current_player_label: Label
var pass_button: Button
var correct_button: Button
var wrong_button: Button
var back_button: Button
var overlay: Control = null
var last_tick_sec: int = -1
var left_scoreboard_container: VBoxContainer
var right_scoreboard_container: VBoxContainer

func _ready() -> void:
	Audio.play_music("game")
	BackgroundFX.add_to(self, true)

	session = PasapalabraSession.new()
	session.setup()
	session.changed.connect(_refresh)
	session.answered.connect(_on_answered)
	session.timed_out.connect(_on_timed_out)
	session.rosco_finished.connect(_on_rosco_finished)

	_build_ui()
	_build_scoreboard()
	UIFX.setup_buttons(self)
	_refresh()
	UIFX.fade_in(root_box, 0.4)

func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	root_box = VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 10)
	margin.add_child(root_box)

	# Cabecera con título, temporizador y botón volver
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	root_box.add_child(header)

	# Botón volver al menú (esquina superior izquierda)
	back_button = Button.new()
	back_button.text = "← Menú"
	back_button.custom_minimum_size = Vector2(140, 50)
	back_button.add_theme_font_size_override("font_size", 22)
	UIFX.paint_button(back_button, Color("#546E7A"))
	back_button.pressed.connect(_go_to_menu)
	UIFX.setup_button(back_button)
	header.add_child(back_button)

	var title := Label.new()
	title.text = "PASAPALABRA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_color", GOLD)
	title.add_theme_color_override("font_outline_color", PURPLE_DARK)
	title.add_theme_constant_override("outline_size", 8)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	# Temporizador (si hay límite)
	if PasapalabraConfig.time_per_rosco > 0:
		var timer_box := VBoxContainer.new()
		timer_box.custom_minimum_size = Vector2(200, 0)
		timer_box.alignment = BoxContainer.ALIGNMENT_CENTER
		header.add_child(timer_box)

		timer_label = Label.new()
		timer_label.text = _format_time(PasapalabraConfig.time_per_rosco)
		timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		timer_label.add_theme_font_size_override("font_size", 36)
		timer_label.add_theme_color_override("font_color", GOLD)
		timer_box.add_child(timer_label)

		timer_bar = ProgressBar.new()
		timer_bar.custom_minimum_size = Vector2(180, 18)
		timer_bar.max_value = PasapalabraConfig.time_per_rosco
		timer_bar.value = PasapalabraConfig.time_per_rosco
		timer_bar.show_percentage = false
		var bar_bg := StyleBoxFlat.new()
		bar_bg.bg_color = Color("#2A3B4A")
		bar_bg.set_corner_radius_all(8)
		timer_fill = StyleBoxFlat.new()
		timer_fill.bg_color = Color("#8E24AA")
		timer_fill.set_corner_radius_all(8)
		timer_bar.add_theme_stylebox_override("background", bar_bg)
		timer_bar.add_theme_stylebox_override("fill", timer_fill)
		timer_box.add_child(timer_bar)

	# Área principal horizontal: scoreboard izquierda + centro (rosco+pregunta+botones) + scoreboard derecha
	var main_area := HBoxContainer.new()
	main_area.add_theme_constant_override("separation", 20)
	main_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_box.add_child(main_area)

	# === SCOREBOARD IZQUIERDA (equipos impares: 1, 3, ...) ===
	var left_scoreboard := VBoxContainer.new()
	left_scoreboard.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	left_scoreboard.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_scoreboard.add_theme_constant_override("separation", 10)
	left_scoreboard.alignment = BoxContainer.ALIGNMENT_CENTER
	main_area.add_child(left_scoreboard)

	# === CENTRO: Rosco + Pregunta + Botones ===
	var center_area := VBoxContainer.new()
	center_area.add_theme_constant_override("separation", 12)
	center_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_area.add_child(center_area)

	# Rosco circular
	rosco_panel = PanelContainer.new()
	rosco_panel.custom_minimum_size = Vector2(540, 540)
	rosco_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rosco_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#0D1B2A")
	sb.border_color = PURPLE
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

	# Panel de pregunta
	question_panel = PanelContainer.new()
	question_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	question_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	question_panel.custom_minimum_size = Vector2(0, 110)
	var qsb := StyleBoxFlat.new()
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

	# 3 Botones juntos: Acerté / No acerté / Pasapalabra (SIEMPRE VISIBLES)
	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	center_area.add_child(btn_row)

	var correct_btn := Button.new()
	correct_btn.text = "✓  Acerté"
	correct_btn.custom_minimum_size = Vector2(150, 50)
	correct_btn.add_theme_font_size_override("font_size", 22)
	UIFX.paint_button(correct_btn, COLOR_OK)
	correct_btn.pressed.connect(_on_answer_judged.bind(true))
	UIFX.setup_button(correct_btn)
	btn_row.add_child(correct_btn)
	correct_button = correct_btn

	var wrong_btn := Button.new()
	wrong_btn.text = "✗  Fallé"
	wrong_btn.custom_minimum_size = Vector2(150, 50)
	wrong_btn.add_theme_font_size_override("font_size", 22)
	UIFX.paint_button(wrong_btn, COLOR_BAD)
	wrong_btn.pressed.connect(_on_answer_judged.bind(false))
	UIFX.setup_button(wrong_btn)
	btn_row.add_child(wrong_btn)
	wrong_button = wrong_btn

	if PasapalabraConfig.allow_pass:
		pass_button = Button.new()
		pass_button.text = "Pasapalabra"
		pass_button.custom_minimum_size = Vector2(150, 50)
		pass_button.add_theme_font_size_override("font_size", 22)
		UIFX.paint_button(pass_button, Color("#F9A825"))
		pass_button.pressed.connect(_on_pass_pressed)
		UIFX.setup_button(pass_button)
		btn_row.add_child(pass_button)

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
	var right_scoreboard := VBoxContainer.new()
	right_scoreboard.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	right_scoreboard.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_scoreboard.add_theme_constant_override("separation", 10)
	right_scoreboard.alignment = BoxContainer.ALIGNMENT_CENTER
	main_area.add_child(right_scoreboard)

	# Guardar referencias para _build_scoreboard_in
	left_scoreboard_container = left_scoreboard
	right_scoreboard_container = right_scoreboard

func _build_rosco_letters() -> void:
	letter_buttons.clear()
	var rosco: Array = session.get_current_rosco()
	var count := rosco.size()
	# Posicionar 26 letras en círculo (empezando arriba y en sentido horario)
	# A está en la posición 0 (arriba), luego B, C... en sentido horario
	for i in count:
		var r: Dictionary = rosco[i]
		var b := Button.new()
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

func _build_scoreboard() -> void:
	# Build scoreboard into left and right containers
	_build_scoreboard_in(left_scoreboard_container, right_scoreboard_container)

func _build_scoreboard_in(left_parent: Control, right_parent: Control) -> void:
	for t in session.team_count():
		# Alternar: equipos impares (índice 0, 2...) a la izquierda, pares (1, 3...) a la derecha
		var parent: Control = left_parent if (t % 2 == 0) else right_parent

		var panel: PanelContainer = PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		panel.custom_minimum_size = Vector2(180, 0)
		var psb: StyleBoxFlat = StyleBoxFlat.new()
		psb.bg_color = COLOR_PANEL
		psb.border_color = GameSession.TEAM_COLORS[t % GameSession.TEAM_COLORS.size()]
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
		score_panels.append(panel)
		score_labels.append(label)
		shown_scores.append(0)

func _refresh() -> void:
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
	_update_pass_button()

	# Mostrar/ocultar botones de juzgar según estado
	var show_judge_buttons: bool = session != null and not session.finished and not session.get_current_clue().is_empty() and session.get_current_clue()["status"] == "pending"
	if correct_button:
		correct_button.visible = show_judge_buttons
	if wrong_button:
		wrong_button.visible = show_judge_buttons
	if pass_button:
		pass_button.visible = show_judge_buttons and PasapalabraConfig.allow_pass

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
		var team_color: Color = GameSession.TEAM_COLORS[team_idx % GameSession.TEAM_COLORS.size()]
		var sb := StyleBoxFlat.new()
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
	if clue.is_empty() or clue["status"] != "pending":
		var waiting: Label = Label.new()
		waiting.text = "Esperando turno..."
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

	# Respuesta correcta (se muestra tras responder)
	var answer_label: Label = Label.new()
	answer_label.text = "Respuesta: %s" % str(clue["correct_text"])
	answer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	answer_label.add_theme_font_size_override("font_size", 28)
	answer_label.add_theme_color_override("font_color", COLOR_OK)
	answer_label.visible = false
	answer_label.name = "answer_label"
	question_box.add_child(answer_label)

	# Instrucción
	var hint: Label = Label.new()
	hint.text = "Responde mentalmente  ·  1=Acerté  2=Fallé  ·  Espacio=Pasapalabra"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 20)
	hint.modulate.a = 0.7
	question_box.add_child(hint)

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
			UIFX.count_to(label, int(shown_scores[t]), score, 0.5, func(v: int) -> String: return "%s\n%d" % [name, v])
			UIFX.pulse(score_panels[t] as Control, 1.05)
			shown_scores[t] = score

		# Resaltar jugador actual con borde más grueso, color más brillante y pulso
		var psb := StyleBoxFlat.new()
		var team_color: Color = GameSession.TEAM_COLORS[t % GameSession.TEAM_COLORS.size()]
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
		var team_color: Color = GameSession.TEAM_COLORS[session.current_player % GameSession.TEAM_COLORS.size()]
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

	var sec := int(ceil(session.get_time_left()))
	if sec != last_tick_sec:
		last_tick_sec = sec
		if sec >= 1 and sec <= 5:
			Audio.play_sfx("tick")

func _update_pass_button() -> void:
	if session.finished or not PasapalabraConfig.allow_pass:
		pass_button.visible = false
	else:
		pass_button.visible = true
		var clue: Dictionary = session.get_current_clue()
		pass_button.disabled = clue.is_empty() or clue["status"] != "pending"

func _format_time(seconds: float) -> String:
	var s := int(ceil(seconds))
	var m := s / 60
	s = s % 60
	return "%d:%02d" % [m, s]

func _on_answer_judged(is_correct: bool) -> void:
	if session.finished:
		return
	session.judge_answer(is_correct)
	# Mostrar la respuesta correcta tras juzgar
	var answer_label: Label = question_box.find_child("answer_label") as Label
	if answer_label:
		answer_label.visible = true
	# NO ocultar botones - _refresh() los gestiona según el estado del juego

func _on_pass_pressed() -> void:
	if session.finished:
		return
	session.pass_letter()

func _on_answered(correct: bool) -> void:
	# El refresco se hace vía signal changed
	pass

func _on_timed_out() -> void:
	Audio.play_sfx("timeup")
	UIFX.shake(question_panel, 0.05)

func _on_rosco_finished(winner: int) -> void:
	_show_results()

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
		var color: Color = GameSession.TEAM_COLORS[e["team"] % GameSession.TEAM_COLORS.size()].lightened(0.25)
		var font_size: int = 56 if i == 0 else 42
		rows.append(_big_label("%d.  %s  —  %d aciertos" % [i + 1, str(e["name"]), e["score"]], font_size, color))

	if ranking.size() > 0 and int(ranking[0]["score"]) == int(ranking[ranking.size() - 1]["score"]):
		rows.append(_big_label("¡Empate!", 48, Color("#42A5F5")))
	elif ranking.size() > 0:
		rows.append(_big_label("¡Ganó %s!" % str(ranking[0]["name"]), 56, Color("#42A5F5")))

	var back_btn: Button = Button.new()
	back_btn.text = "Volver al menú"
	back_btn.custom_minimum_size = Vector2(300, 70)
	back_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back_btn.pressed.connect(_go_to_menu)
	UIFX.setup_button(back_btn)
	UIFX.paint_button(back_btn, Color("#1E88E5"))
	rows.append(back_btn)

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

func _go_to_menu() -> void:
	UIFX.change_scene(get_tree(), MENU_SCENE)

func _process(delta: float) -> void:
	if session != null and not session.finished:
		session.tick(delta)
		_update_timer()

func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return

	if session.finished:
		return

	match key.keycode:
		KEY_1:
			_on_answer_judged(true)   # 1 = Acerté
		KEY_2:
			_on_answer_judged(false)  # 2 = Fallé
		KEY_SPACE:
			if PasapalabraConfig.allow_pass:
				_on_pass_pressed()
		KEY_ESCAPE:
			if overlay == null:
				_open_exit_overlay()

func _open_exit_overlay() -> void:
	overlay = Control.new()
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center: CenterContainer = CenterContainer.new()
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	center.add_child(box)

	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color("#1B2A38")
	sb.border_color = PURPLE
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(20)
	sb.content_margin_left = 40
	sb.content_margin_right = 40
	sb.content_margin_top = 30
	sb.content_margin_bottom = 30
	box.add_theme_stylebox_override("panel", sb)

	var label: Label = Label.new()
	label.text = "¿Salir de la partida?"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 36)
	box.add_child(label)

	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 16)
	box.add_child(btn_row)

	var yes: Button = Button.new()
	yes.text = "Sí, salir"
	yes.custom_minimum_size = Vector2(200, 60)
	yes.pressed.connect(_confirm_exit)
	UIFX.setup_button(yes)
	UIFX.paint_button(yes, COLOR_BAD)
	btn_row.add_child(yes)

	var no: Button = Button.new()
	no.text = "No, seguir"
	no.custom_minimum_size = Vector2(200, 60)
	no.pressed.connect(_close_overlay)
	UIFX.setup_button(no)
	UIFX.paint_button(no, Color("#1E88E5"))
	btn_row.add_child(no)

func _confirm_exit() -> void:
	_close_overlay()
	UIFX.change_scene(get_tree(), SETUP_SCENE)

func _close_overlay() -> void:
	if overlay != null:
		overlay.queue_free()
		overlay = null