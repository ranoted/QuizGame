extends Control
## Jeopardy: tablero de categorías. Una persona (el anfitrión) lleva el ritmo:
## elige quién responde y marca si acertó. Toda la interfaz se arma en código.
##
## Flujo: tablero -> clic en una casilla -> pista a pantalla grande -> el anfitrión
## elige el equipo que responde y marca Correcto / Incorrecto -> vuelve al tablero.

const MENU_SCENE := "res://Scenes/Menu/MainMenu.tscn"
const SETUP_SCENE := "res://Scenes/Jeopardy/JeopardySetup.tscn"

const GOLD := Color("#FFD54F")
const TILE_BLUE := Color("#1E5FBF")
const TILE_USED := Color("#1B2A38")
const HEADER_BLUE := Color("#0D47A1")
const PANEL_BLUE := Color("#0B2A5B")
const COLOR_OK := Color("#43A047")
const COLOR_BAD := Color("#E53935")
const COLOR_TEXT_OK := Color("#66BB6A")
const COLOR_TEXT_BAD := Color("#EF5350")
const COLOR_PANEL := Color("#1B2A38")
const LETTERS := "ABCD"
const DIFFICULTY_RANK := {"facil": 0, "media": 1, "dificil": 2, "experto": 3}

var categories: Array = []   # [{"name", "cells": [{"question", "value", "used", "double"}]}]
var scores: Array = []
var shown_scores: Array = []
var picker: int = 0          # equipo que elige la casilla
var remaining: int = 0       # casillas con pregunta que faltan por jugar
var total_cells: int = 0
var finished: bool = false
var stats_saved: bool = false

var root_box: VBoxContainer
var board_grid: GridContainer
var tiles: Array = []        # tiles[columna][fila] -> Button
var score_panels: Array = []
var score_labels: Array = []
var picker_label: Label
var overlay: Control = null
var clue: Dictionary = {}    # estado de la pista abierta (vacío = se ve el tablero)
var last_tick_sec: int = -1


func _ready() -> void:
	Audio.play_music("game")
	BackgroundFX.add_to(self, true)

	_build_board_data()
	if remaining <= 0:
		_show_error()
		return

	var n := JeopardyConfig.team_names.size()
	scores.resize(n)
	scores.fill(0)
	shown_scores.resize(n)
	shown_scores.fill(0)

	_build_ui()
	UIFX.setup_buttons(self)
	UIFX.fade_in(root_box, 0.4)

	# Las casillas aparecen una tras otra, fila por fila
	var all_tiles: Array = []
	for r in JeopardyConfig.rows:
		for c in tiles.size():
			all_tiles.append(tiles[c][r])
	UIFX.stagger_in(all_tiles, 0.025, 0.2)


# ---------- Datos del tablero ----------

func _build_board_data() -> void:
	categories.clear()
	remaining = 0
	var all := QuestionLoader.load_all()
	var rows := JeopardyConfig.rows

	for topic in JeopardyConfig.topics:
		var pool: Array = []
		for q in all:
			if str(q.get("topic", "")) == topic and str(q.get("type", "")) == "multiple_choice":
				pool.append(q)

		# De más fácil a más difícil (dentro de cada nivel, al azar)
		pool.shuffle()
		pool.sort_custom(func(a, b): return _rank(a) < _rank(b))

		var picks := _pick_spread(pool, rows)
		var cells: Array = []
		for r in rows:
			var question = picks[r]
			cells.append({"question": question, "value": 100 * (r + 1), "used": question == null, "double": false})
			if question != null:
				remaining += 1
		categories.append({"name": str(topic), "cells": cells})

	total_cells = remaining
	if JeopardyConfig.daily_double:
		_place_double()


func _rank(q: Dictionary) -> int:
	return int(DIFFICULTY_RANK.get(str(q.get("difficulty", "media")), 1))


## Una pregunta por fila, repartidas de fácil a difícil. Si faltan preguntas, las filas de abajo quedan vacías.
func _pick_spread(pool: Array, rows: int) -> Array:
	var result: Array = []
	var n := pool.size()
	for r in rows:
		if n == 0 or r >= n:
			result.append(null)
		elif n <= rows:
			result.append(pool[r])
		else:
			result.append(pool[roundi(float(r) * float(n - 1) / float(maxi(rows - 1, 1)))])
	return result


## Una casilla secreta (que no sea de la primera fila) vale el doble.
func _place_double() -> void:
	var candidates: Array = []
	for c in categories.size():
		var cells: Array = categories[c]["cells"]
		for r in range(1, cells.size()):
			if cells[r]["question"] != null:
				candidates.append(Vector2i(c, r))
	if candidates.is_empty():
		return
	var pick: Vector2i = candidates[randi() % candidates.size()]
	categories[pick.x]["cells"][pick.y]["double"] = true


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


# ---------- Interfaz del tablero ----------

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

	# Cabecera
	var header := HBoxContainer.new()
	var title := Label.new()
	title.text = "JEOPARDY"
	title.add_theme_font_size_override("font_size", 50)
	title.add_theme_color_override("font_color", GOLD)
	title.add_theme_color_override("font_outline_color", Color("#0A1F44"))
	title.add_theme_constant_override("outline_size", 10)
	header.add_child(title)

	picker_label = Label.new()
	picker_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	picker_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	picker_label.add_theme_font_size_override("font_size", 36)
	header.add_child(picker_label)

	var exit_button := Button.new()
	exit_button.text = "Salir"
	exit_button.custom_minimum_size = Vector2(160, 54)
	exit_button.add_theme_font_size_override("font_size", 22)
	exit_button.focus_mode = Control.FOCUS_NONE
	UIFX.paint_button(exit_button, Color("#546E7A"))
	exit_button.pressed.connect(_open_exit_overlay)
	header.add_child(exit_button)
	root_box.add_child(header)

	# Tablero: encabezados de categoría y casillas
	board_grid = GridContainer.new()
	board_grid.columns = categories.size()
	board_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_grid.add_theme_constant_override("h_separation", 10)
	board_grid.add_theme_constant_override("v_separation", 10)
	root_box.add_child(board_grid)

	for c in categories.size():
		board_grid.add_child(_make_header(str(categories[c]["name"])))

	tiles.clear()
	for c in categories.size():
		tiles.append([])
	for r in JeopardyConfig.rows:
		for c in categories.size():
			var tile := _make_tile(c, r)
			board_grid.add_child(tile)
			tiles[c].append(tile)

	_build_scoreboard()
	_update_scoreboard()


func _make_header(category_name: String) -> PanelContainer:
	var sb := StyleBoxFlat.new()
	sb.bg_color = HEADER_BLUE
	sb.border_color = GOLD
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, 92)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", sb)

	var label := Label.new()
	label.text = category_name
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 28)
	label.add_theme_color_override("font_outline_color", Color("#0A1F44"))
	label.add_theme_constant_override("outline_size", 6)
	panel.add_child(label)
	return panel


func _make_tile(c: int, r: int) -> Button:
	var cell: Dictionary = categories[c]["cells"][r]
	var tile := Button.new()
	tile.custom_minimum_size = Vector2(0, 90)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tile.focus_mode = Control.FOCUS_NONE
	tile.add_theme_font_size_override("font_size", 56)

	if cell["question"] == null:
		# Esta categoría no tiene suficientes preguntas para esta fila
		UIFX.paint_button(tile, TILE_USED)
		tile.disabled = true
		tile.modulate.a = 0.25
		return tile

	tile.text = str(cell["value"])
	UIFX.paint_button(tile, TILE_BLUE)
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
		tile.add_theme_color_override(color_name, GOLD)
	tile.add_theme_color_override("font_outline_color", Color("#0A1F44"))
	tile.add_theme_constant_override("outline_size", 8)
	tile.pressed.connect(_on_tile_pressed.bind(c, r))
	return tile


func _mark_tile_used(c: int, r: int) -> void:
	var tile := tiles[c][r] as Button
	UIFX.paint_button(tile, TILE_USED)
	tile.text = ""
	tile.disabled = true
	tile.modulate.a = 0.35


func _build_scoreboard() -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)
	root_box.add_child(bar)

	var n := scores.size()
	for t in n:
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var label := Label.new()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.add_theme_font_size_override("font_size", 34 if n <= 3 else 28)

		panel.add_child(label)
		bar.add_child(panel)
		score_panels.append(panel)
		score_labels.append(label)


func _update_scoreboard() -> void:
	for t in score_panels.size():
		var color := _team_color(t)
		var active: bool = t == picker and not finished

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
		var team_name := _team_name(t)
		var formatter := func(v: int) -> String: return "%s · %d" % [team_name, v]
		var new_score := int(scores[t])
		if int(shown_scores[t]) != new_score:
			UIFX.count_to(label, int(shown_scores[t]), new_score, 0.6, formatter)
			UIFX.pulse(score_panels[t] as Control, 1.05)
			shown_scores[t] = new_score
		else:
			label.text = formatter.call(new_score)

	if finished:
		picker_label.text = ""
	else:
		picker_label.text = "Elige una casilla: %s" % _team_name(picker)
		picker_label.add_theme_color_override("font_color", _team_color(picker).lightened(0.3))


func _on_tile_pressed(c: int, r: int) -> void:
	if overlay != null or finished:
		return
	var cell: Dictionary = categories[c]["cells"][r]
	if bool(cell["used"]) or cell["question"] == null:
		return
	Audio.play_sfx("click")
	_open_clue(c, r)


# ---------- La pista ----------

func _open_clue(c: int, r: int) -> void:
	var cell: Dictionary = categories[c]["cells"][r]
	var q: Dictionary = cell["question"]
	var is_double: bool = bool(cell["double"])
	var value: int = int(cell["value"]) * (2 if is_double else 1)

	var original: Array = q.get("options", [])
	var correct_text := str(original[int(q.get("correct", 0))])
	var options: Array = original.duplicate()
	options.shuffle()

	clue = {
		"c": c, "r": r, "value": value, "double": is_double,
		"team": -1, "failed": [], "winner": -1, "revealed": false,
		"time_total": float(JeopardyConfig.seconds), "time_left": float(JeopardyConfig.seconds),
		"running": JeopardyConfig.seconds > 0,
		"question": q, "options": options, "correct_text": correct_text,
	}
	last_tick_sec = -1
	var ui: Dictionary = {}

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(1500, 0)
	box.add_theme_constant_override("separation", 8)

	# Categoría y valor
	var head := HBoxContainer.new()
	var cat_label := Label.new()
	cat_label.text = str(categories[c]["name"])
	cat_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cat_label.add_theme_font_size_override("font_size", 34)
	cat_label.add_theme_color_override("font_color", Color("#9FD0FF"))
	var value_label := Label.new()
	value_label.text = str(value)
	value_label.add_theme_font_size_override("font_size", 60)
	value_label.add_theme_color_override("font_color", GOLD)
	value_label.add_theme_color_override("font_outline_color", Color("#0A1F44"))
	value_label.add_theme_constant_override("outline_size", 10)
	head.add_child(cat_label)
	head.add_child(value_label)
	box.add_child(head)

	if is_double:
		var banner := Label.new()
		banner.text = "¡CASILLA DOBLE!  Esta pregunta vale el doble"
		banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		banner.add_theme_font_size_override("font_size", 36)
		banner.add_theme_color_override("font_color", Color("#FF7043"))
		box.add_child(banner)
		ui["banner"] = banner

	# La pista
	var question_label := Label.new()
	question_label.text = str(q.get("question", ""))
	question_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	question_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	question_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	question_label.custom_minimum_size = Vector2(0, 150)
	question_label.add_theme_font_size_override("font_size", 52)
	box.add_child(question_label)
	ui["question"] = question_label

	# Opciones como botones clicables (si se activaron en la configuración)
	var option_buttons: Array = []
	if JeopardyConfig.show_options:
		var options_box := VBoxContainer.new()
		options_box.add_theme_constant_override("separation", 8)
		for i in options.size():
			var b := Button.new()
			b.text = "%s)  %s" % [LETTERS[i], str(options[i])]
			b.custom_minimum_size = Vector2(0, 60)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.add_theme_font_size_override("font_size", 34)
			b.focus_mode = Control.FOCUS_NONE
			# Color neutro inicial
			UIFX.paint_button(b, COLOR_PANEL)
			b.pressed.connect(_on_option_pressed.bind(i))
			UIFX.setup_button(b)
			options_box.add_child(b)
			option_buttons.append(b)
		box.add_child(options_box)
	ui["option_buttons"] = option_buttons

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
		bar.max_value = float(JeopardyConfig.seconds)
		bar.value = float(JeopardyConfig.seconds)
		var bar_bg := StyleBoxFlat.new()
		bar_bg.bg_color = Color("#2A3B4A")
		bar_bg.set_corner_radius_all(10)
		var bar_fill := StyleBoxFlat.new()
		bar_fill.bg_color = Color("#1E88E5")
		bar_fill.set_corner_radius_all(10)
		bar.add_theme_stylebox_override("background", bar_bg)
		bar.add_theme_stylebox_override("fill", bar_fill)
		var time_label := Label.new()
		time_label.text = str(JeopardyConfig.seconds)
		time_label.custom_minimum_size = Vector2(70, 0)
		time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		time_label.add_theme_font_size_override("font_size", 30)
		timer_row.add_child(bar)
		timer_row.add_child(time_label)
		box.add_child(timer_row)
		ui["bar"] = bar
		ui["fill"] = bar_fill
		ui["time_label"] = time_label

	# Respuesta (aparece al revelarla; ocupa su lugar desde el inicio para que el diseño no salte)
	var answer_box := VBoxContainer.new()
	answer_box.custom_minimum_size = Vector2(0, 96)
	var answer_label := Label.new()
	answer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	answer_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	answer_label.add_theme_font_size_override("font_size", 44)
	answer_label.add_theme_color_override("font_color", COLOR_TEXT_OK)
	var explanation_label := Label.new()
	explanation_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	explanation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	explanation_label.add_theme_font_size_override("font_size", 24)
	explanation_label.modulate.a = 0.9
	answer_box.add_child(answer_label)
	answer_box.add_child(explanation_label)
	answer_box.modulate.a = 0.0
	box.add_child(answer_box)
	ui["answer_box"] = answer_box
	ui["answer"] = answer_label
	ui["explanation"] = explanation_label

	var status_label := Label.new()
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.custom_minimum_size = Vector2(0, 40)
	status_label.add_theme_font_size_override("font_size", 28)
	box.add_child(status_label)
	ui["status"] = status_label

	# Botones de equipo (solo en modo equipos)
	var team_buttons: Array = []
	if scores.size() > 1:
		var team_row := HBoxContainer.new()
		team_row.add_theme_constant_override("separation", 8)
		team_row.alignment = BoxContainer.ALIGNMENT_CENTER
		for t in scores.size():
			var b := Button.new()
			b.text = _team_name(t)
			b.custom_minimum_size = Vector2(140, 50)
			b.add_theme_font_size_override("font_size", 26)
			b.focus_mode = Control.FOCUS_NONE
			UIFX.paint_button(b, _team_color(t))
			b.pressed.connect(_select_team.bind(t))
			UIFX.setup_button(b)
			team_row.add_child(b)
			team_buttons.append(b)
		box.add_child(team_row)
	ui["team_buttons"] = team_buttons

	# Botones de control (revelar / volver)
	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 10)
	var reveal_btn := _action_button("Mostrar respuesta (Espacio)", Color("#F9A825"), _manual_reveal)
	var back_btn := _action_button("Volver al tablero (Enter)", Color("#1E88E5"), _close_clue)
	bottom_row.add_child(reveal_btn)
	bottom_row.add_child(back_btn)
	box.add_child(bottom_row)
	ui["reveal_btn"] = reveal_btn
	ui["back_btn"] = back_btn

	clue["ui"] = ui
	_show_overlay(box, true)

	# Si hay equipos, pedir quién responde; si no, esperar a que se pulse una opción
	if scores.size() > 1:
		_set_status("Elige qué equipo responde", Color.WHITE)
		_refresh_clue_buttons()
	else:
		# Modo individual: habilitar opciones directamente
		_set_status("Selecciona una respuesta", Color.WHITE)
		_set_options_enabled(true)
	UIFX.pop_in(question_label, 0.15, 0.4)
	if is_double:
		Audio.play_sfx("correct")
		UIFX.pulse(ui["banner"] as Control, 1.12)


## Se pulsa una opción: juzga automáticamente (modo individual o equipo ya seleccionado)
func _on_option_pressed(option_index: int) -> void:
	if clue.is_empty() or bool(clue["revealed"]):
		return
	# En modo equipos, si no hay equipo seleccionado, no hacer nada (esperar a _select_team)
	if scores.size() > 1 and int(clue["team"]) < 0:
		return
	Audio.play_sfx("click")
	_set_options_enabled(false)
	clue["running"] = false
	var is_correct: bool = str(clue["options"][option_index]) == str(clue["correct_text"])
	var value := int(clue["value"])
	var t := int(clue["team"])
	if t < 0:
		t = 0  # modo individual

	if is_correct:
		scores[t] += value
		clue["winner"] = t
		if scores.size() > 1:
			picker = t
		Audio.play_sfx("correct")
		_reveal("¡Correcto! +%d puntos" % value if scores.size() == 1 else "¡Correcto! +%d para %s" % [value, _team_name(t)], COLOR_TEXT_OK)
	else:
		if JeopardyConfig.penalty:
			scores[t] -= value
		(clue["failed"] as Array).append(t)
		clue["team"] = -1
		Audio.play_sfx("wrong")
		# Verificar si hay rebote a otro equipo (solo en modo equipos)
		var can_rebound := scores.size() > 1 and JeopardyConfig.team_rebound and (clue["failed"] as Array).size() < scores.size()
		if can_rebound:
			var text := "Incorrecto"
			if JeopardyConfig.penalty:
				text += " (−%d)" % value
			text += ". Pueden responder los demás equipos."
			_set_status(text, COLOR_TEXT_BAD)
			if JeopardyConfig.seconds > 0:
				clue["time_left"] = clue["time_total"]
				clue["running"] = true
			_refresh_clue_buttons()
		else:
			_reveal("Incorrecto. La respuesta era: %s" % str(clue["correct_text"]), COLOR_TEXT_BAD)

	_update_scoreboard()


## Habilita/deshabilita los botones de opciones
func _set_options_enabled(enabled: bool) -> void:
	var ui: Dictionary = clue["ui"]
	if not ui.has("option_buttons"):
		return
	for b in ui["option_buttons"]:
		(b as Button).disabled = not enabled
		(b as Button).modulate.a = 1.0 if enabled else 0.45


func _action_button(text: String, color: Color, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 58)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 24)
	b.focus_mode = Control.FOCUS_NONE
	UIFX.paint_button(b, color)
	b.pressed.connect(on_press)
	return b


func _select_team(t: int) -> void:
	if clue.is_empty() or bool(clue["revealed"]):
		return
	if (clue["failed"] as Array).has(t):
		return
	Audio.play_sfx("click")
	clue["team"] = t
	clue["running"] = false  # el reloj se detiene mientras el equipo responde
	_set_status("Responde %s. ¿Acertó?" % _team_name(t), _team_color(t).lightened(0.3))
	_refresh_clue_buttons()


func _judge(correct: bool) -> void:
	if clue.is_empty() or bool(clue["revealed"]):
		return
	var t := int(clue["team"])
	if t < 0:
		return
	var value := int(clue["value"])

	if correct:
		scores[t] += value
		clue["winner"] = t
		picker = t  # quien acierta elige la siguiente casilla
		Audio.play_sfx("correct")
		_reveal("¡Correcto! +%d para %s" % [value, _team_name(t)], COLOR_TEXT_OK)
	else:
		if JeopardyConfig.penalty:
			scores[t] -= value
		(clue["failed"] as Array).append(t)
		clue["team"] = -1
		Audio.play_sfx("wrong")
		# Verificar si hay rebote a otro equipo
		var can_rebound := JeopardyConfig.team_rebound and (clue["failed"] as Array).size() < scores.size()
		if can_rebound:
			var text := "Incorrecto"
			if JeopardyConfig.penalty:
				text += " (−%d)" % value
			text += ". Pueden responder los demás equipos."
			_set_status(text, COLOR_TEXT_BAD)
			if JeopardyConfig.seconds > 0:
				clue["time_left"] = clue["time_total"]  # el siguiente equipo tiene el tiempo completo
				clue["running"] = true
			_refresh_clue_buttons()
		else:
			_reveal("Nadie acertó." if JeopardyConfig.team_rebound else "Incorrecto. La respuesta era: %s" % str(clue["correct_text"]), COLOR_TEXT_BAD)

	_update_scoreboard()


func _manual_reveal() -> void:
	if clue.is_empty() or bool(clue["revealed"]):
		return
	Audio.play_sfx("click")
	clue["team"] = -1
	_reveal("Esta era la respuesta.", Color.WHITE)


func _time_up() -> void:
	Audio.play_sfx("timeup")
	clue["team"] = -1
	_reveal("¡Se acabó el tiempo!", COLOR_TEXT_BAD)


func _reveal(status_text: String, color: Color) -> void:
	clue["revealed"] = true
	clue["running"] = false
	var ui: Dictionary = clue["ui"]
	var q: Dictionary = clue["question"]

	(ui["answer"] as Label).text = "Respuesta: " + str(clue["correct_text"])
	var explanation := str(q.get("explanation", ""))
	(ui["explanation"] as Label).text = explanation if (explanation != "" and GameSettings.show_explanations) else ""
	var answer_box := ui["answer_box"] as Control
	answer_box.modulate.a = 1.0
	UIFX.pop_in(answer_box, 0.0, 0.4)

	# Si se muestran las opciones (botones), la correcta se pone en verde
	if ui.has("option_buttons"):
		var options: Array = clue["options"]
		for i in ui["option_buttons"].size():
			var b := ui["option_buttons"][i] as Button
			if str(options[i]) == str(clue["correct_text"]):
				UIFX.paint_button(b, COLOR_OK)
				b.add_theme_color_override("font_color", Color("#101820"))
			else:
				b.modulate.a = 0.45
			b.disabled = true

	_set_status(status_text, color)
	_refresh_clue_buttons()


func _set_status(text: String, color: Color) -> void:
	var label := (clue["ui"] as Dictionary)["status"] as Label
	label.text = text
	label.add_theme_color_override("font_color", color)


func _refresh_clue_buttons() -> void:
	var ui: Dictionary = clue["ui"]
	var revealed := bool(clue["revealed"])
	var selected := int(clue["team"])
	var failed: Array = clue["failed"]

	var team_buttons: Array = ui["team_buttons"]
	for t in team_buttons.size():
		var b := team_buttons[t] as Button
		_enable(b, not revealed and not failed.has(t))
		var team_label := _team_name(t)
		b.text = ("[ %s ]" % team_label) if t == selected else team_label

	# En modo equipos: habilitar opciones solo cuando hay equipo seleccionado y no está revelado
	if scores.size() > 1 and ui.has("option_buttons"):
		var options_enabled := not revealed and selected >= 0
		_set_options_enabled(options_enabled)

	_enable(ui["reveal_btn"] as Button, not revealed)
	_enable(ui["back_btn"] as Button, revealed)


func _enable(b: Button, enabled: bool) -> void:
	b.disabled = not enabled
	b.modulate.a = 1.0 if enabled else 0.45


## Cuenta regresiva de la pista abierta.
func _process(delta: float) -> void:
	if clue.is_empty() or not bool(clue.get("running", false)):
		return

	clue["time_left"] = maxf(float(clue["time_left"]) - delta, 0.0)
	var left := float(clue["time_left"])
	var total := maxf(float(clue["time_total"]), 1.0)
	var ui: Dictionary = clue["ui"]

	if ui.has("bar"):
		(ui["bar"] as ProgressBar).max_value = total
		(ui["bar"] as ProgressBar).value = left
		(ui["fill"] as StyleBoxFlat).bg_color = COLOR_BAD if left <= total * 0.25 else Color("#1E88E5")
		(ui["time_label"] as Label).text = str(ceili(left))

	var sec := ceili(left)
	if sec != last_tick_sec:
		last_tick_sec = sec
		if sec >= 1 and sec <= 5:
			Audio.play_sfx("tick")

	if left <= 0.0:
		_time_up()


func _close_clue() -> void:
	if clue.is_empty() or not bool(clue["revealed"]):
		return
	Audio.play_sfx("click")

	var c := int(clue["c"])
	var r := int(clue["r"])
	var winner := int(clue["winner"])
	categories[c]["cells"][r]["used"] = true
	_mark_tile_used(c, r)
	remaining -= 1
	clue = {}
	_close_overlay()

	# Elige la casilla quien acertó; si nadie acertó, el turno pasa al siguiente equipo
	if winner >= 0:
		picker = winner
	else:
		picker = (picker + 1) % scores.size()
	_update_scoreboard()

	if remaining <= 0:
		_finish_game()


# ---------- Final y paneles emergentes ----------

func _finish_game() -> void:
	if finished:
		return
	finished = true
	clue = {}
	_update_scoreboard()
	Audio.play_sfx("victory")

	if not stats_saved:
		stats_saved = true
		StatsManager.record_game(_stats_record())

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(800, 0)
	box.add_theme_constant_override("separation", 14)

	var title := Label.new()
	title.text = "Fin del juego"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 56)
	title.add_theme_color_override("font_color", GOLD)
	box.add_child(title)

	var rows: Array = []
	for e in _ranking():
		var row := Label.new()
		row.text = "%d.  %s  —  %d pts" % [int(e["rank"]), str(e["name"]), int(e["score"])]
		row.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_theme_font_size_override("font_size", 48 if int(e["rank"]) == 1 else 36)
		row.add_theme_color_override("font_color", _team_color(int(e["team"])).lightened(0.25))
		box.add_child(row)
		rows.append(row)

	var winner := Label.new()
	winner.text = _winner_text()
	winner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	winner.add_theme_font_size_override("font_size", 44)
	winner.add_theme_color_override("font_color", Color("#42A5F5"))
	box.add_child(winner)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	buttons.add_child(_action_button("Jugar de nuevo", COLOR_OK, _go_to.bind(SETUP_SCENE)))
	buttons.add_child(_action_button("Menú", Color("#546E7A"), _go_to.bind(MENU_SCENE)))
	box.add_child(buttons)

	_show_overlay(box, true)
	UIFX.stagger_in(rows, 0.25, 0.3)
	UIFX.confetti(self)


func _open_exit_overlay() -> void:
	if overlay != null or finished:
		return

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(700, 0)
	box.add_theme_constant_override("separation", 16)

	var title := Label.new()
	title.text = "¿Salir de Jeopardy?"
	title.add_theme_font_size_override("font_size", 40)
	box.add_child(title)

	var text := Label.new()
	text.text = "Puedes terminar ahora y ver los resultados (se guardan en Estadísticas) o salir sin guardar."
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(text)

	box.add_child(_action_button("Seguir jugando", Color("#1E88E5"), _close_overlay))
	box.add_child(_action_button("Terminar y ver resultados", COLOR_OK, _finish_from_exit))
	box.add_child(_action_button("Salir sin guardar", COLOR_BAD, _go_to.bind(MENU_SCENE)))

	_show_overlay(box, true)


func _finish_from_exit() -> void:
	_close_overlay()
	_finish_game()


func _show_overlay(content: Control, blue_panel: bool = false) -> PanelContainer:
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

	var panel := PanelContainer.new()
	if blue_panel:
		var sb := StyleBoxFlat.new()
		sb.bg_color = PANEL_BLUE
		sb.border_color = GOLD
		sb.set_border_width_all(4)
		sb.set_corner_radius_all(24)
		sb.content_margin_left = 36
		sb.content_margin_right = 36
		sb.content_margin_top = 24
		sb.content_margin_bottom = 24
		sb.shadow_color = Color(0, 0, 0, 0.5)
		sb.shadow_size = 16
		panel.add_theme_stylebox_override("panel", sb)
	panel.add_child(content)
	center.add_child(panel)

	UIFX.setup_buttons(panel)
	UIFX.fade_in(dim, 0.2)
	UIFX.pop_in(panel, 0.0, 0.3)
	return panel


func _close_overlay() -> void:
	if overlay != null:
		overlay.queue_free()
		overlay = null


# ---------- Utilidades ----------

func _team_name(t: int) -> String:
	var names: Array = JeopardyConfig.team_names
	if t >= 0 and t < names.size():
		return str(names[t])
	return "Equipo %d" % (t + 1)


func _team_color(t: int) -> Color:
	return GameSession.TEAM_COLORS[t % GameSession.TEAM_COLORS.size()]


## Equipos de mayor a menor puntaje; los empatados comparten posición.
func _ranking() -> Array:
	var order: Array = range(scores.size())
	order.sort_custom(func(a, b): return int(scores[a]) > int(scores[b]))

	var result: Array = []
	var rank := 0
	var last_score := -999999
	for pos in order.size():
		var t: int = order[pos]
		var s := int(scores[t])
		if s != last_score:
			rank = pos + 1
			last_score = s
		result.append({"team": t, "name": _team_name(t), "score": s, "rank": rank})
	return result


func _winner_text() -> String:
	var ranking := _ranking()
	var top: int = int(ranking[0]["score"])
	var winners: Array = []
	for e in ranking:
		if int(e["score"]) == top:
			winners.append(str(e["name"]))
	if winners.size() == 1:
		return "¡Ganó %s!" % winners[0]
	var head: Array = winners.slice(0, winners.size() - 1)
	return "¡Empate entre %s y %s!" % [", ".join(head), str(winners[winners.size() - 1])]


func _stats_record() -> Dictionary:
	var teams: Array = []
	for t in scores.size():
		teams.append({"name": _team_name(t), "score": int(scores[t])})
	return {
		"mode": "teams",
		"total": total_cells - remaining,
		"topics": JeopardyConfig.topics.duplicate(),
		"teams": teams,
		"lifelines": 0,
	}


func _go_to(path: String) -> void:
	UIFX.change_scene(get_tree(), path)


# Atajos durante una pista: 1-4 equipo que responde · A-D opción · Espacio muestra respuesta · Enter vuelve al tablero. En el tablero, Esc abre el menú de salida.
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return

	if clue.is_empty():
		if key.keycode == KEY_ESCAPE and overlay == null and not finished:
			_open_exit_overlay()
		return

	match key.keycode:
		KEY_1, KEY_2, KEY_3, KEY_4:
			var t := int(key.keycode) - int(KEY_1)
			if t < scores.size():
				_select_team(t)
		KEY_A, KEY_B, KEY_C, KEY_D:
			var opt := int(key.keycode) - int(KEY_A)
			if opt < 4:
				_on_option_pressed(opt)
		KEY_SPACE:
			_manual_reveal()
		KEY_ENTER, KEY_KP_ENTER:
			_close_clue()
