extends Control
## Pantalla pública del Modo Presentador (televisor o proyector).
## Solo muestra: ronda, turno, pregunta, respuestas y marcador. No tiene controles
## y no enseña la respuesta correcta hasta que se resuelva o el presentador la revele.

const COLOR_ANSWER := Color("#1E88E5")
const COLOR_CORRECT := Color("#43A047")
const COLOR_WRONG := Color("#E53935")
const COLOR_WRONG_SOFT := Color("#8E3B3B")  # opción ya descartada por un equipo (la pregunta sigue abierta)
const COLOR_DIM := Color("#2A3B4A")
const COLOR_PANEL := Color("#1B2A38")
const COLOR_LIFELINE := Color("#F9A825")
const COLOR_TEXT_OK := Color("#66BB6A")
const COLOR_TEXT_BAD := Color("#EF5350")
const COLOR_TIMER := Color("#1E88E5")
const COLOR_TIMER_LOW := Color("#E53935")
const LETTERS := "ABCDEF"
const HIDDEN_ALPHA := 0.18  # opciones eliminadas con el 50/50

var session: PresenterSession  # lo asigna la consola antes de añadir esta vista

@onready var info_label: Label = %InfoLabel
@onready var turn_label: Label = %TurnLabel
@onready var timer_bar: ProgressBar = %TimerBar
@onready var question_panel: PanelContainer = %QuestionPanel
@onready var question_label: Label = %QuestionLabel
@onready var banner_label: Label = %BannerLabel
@onready var answers_box: VBoxContainer = %AnswersBox
@onready var explanation_label: Label = %ExplanationLabel
@onready var results_box: VBoxContainer = %ResultsBox
@onready var score_bar: HBoxContainer = %ScoreBar
@onready var pause_overlay: Control = %PauseOverlay
@onready var call_overlay: Control = %CallOverlay
@onready var call_count_label: Label = %CallCountLabel
@onready var call_team_label: Label = %CallTeamLabel

var score_panels: Array = []
var score_labels: Array = []
var pip_rows: Array = []        # fila de indicadores de comodines de cada equipo
var shown_scores: Array = []    # último puntaje mostrado (para animar la cuenta)
var timer_fill: StyleBoxFlat = null

var _last_index: int = -1
var _last_revealed: bool = false
var _last_turn_text: String = ""
var _pause_shown: bool = false
var _call_shown: bool = false
var _last_call_seconds: int = -1
var _results_shown: bool = false
var _explanation_key: String = ""
var _seen_effects: Dictionary = {}  # efectos ya animados, para no repetirlos al redibujar


func _ready() -> void:
	BackgroundFX.add_to(self)

	pause_overlay.modulate.a = 0.0
	call_overlay.modulate.a = 0.0
	_style_timer_bar()

	if session == null:
		question_label.text = "Sin partida"
		return

	_build_scoreboard()
	session.changed.connect(_refresh)
	_refresh()
	UIFX.fade_in($CenterContainer, 0.5)


func _process(_delta: float) -> void:
	if session == null:
		return
	_update_timer_bar()

	# Llamada con pausa: cuenta regresiva grande en pantalla
	var active := session.call_active()
	if active != _call_shown:
		_call_shown = active
		_fade_overlay(call_overlay, active)
		_last_call_seconds = -1
		if active:
			call_team_label.text = session.team_name(session.call_team)

	if active:
		var seconds := session.call_seconds_left()
		if seconds != _last_call_seconds:
			_last_call_seconds = seconds
			call_count_label.text = str(seconds)
			UIFX.pulse(call_count_label, 1.12)


func _refresh() -> void:
	var finished := session.finished

	# Pausa (no se muestra sobre el ranking final)
	var want_pause := session.paused and not finished
	if want_pause != _pause_shown:
		_pause_shown = want_pause
		_fade_overlay(pause_overlay, want_pause)

	# Al terminar la partida se reemplaza la pregunta por el ranking final
	info_label.visible = not finished
	turn_label.visible = not finished
	question_panel.visible = not finished
	banner_label.visible = not finished
	answers_box.visible = not finished
	explanation_label.visible = not finished
	score_bar.visible = not finished
	results_box.visible = finished
	if finished:
		timer_bar.modulate.a = 0.0
		_show_results()
		return
	_results_shown = false

	var q := session.current()
	var question_changed := session.index != _last_index
	var reveal_changed := session.answer_revealed != _last_revealed
	_last_index = session.index
	_last_revealed = session.answer_revealed

	var difficulty := str(q.get("difficulty", ""))
	var info := "Pregunta %d de %d  ·  %s" % [session.index + 1, session.questions.size(), str(q.get("topic", ""))]
	if difficulty != "":
		info += "  ·  %s (%d pts)" % [GameSession.difficulty_name(difficulty), GameSession.points_for(difficulty)]
	info_label.text = info
	question_label.text = str(q.get("question", ""))
	_update_turn_label()
	_rebuild_answers(q, question_changed)
	_update_banner(q)
	_update_explanation(q)
	_update_scoreboard()

	if question_changed:
		UIFX.pop_in(info_label, 0.0, 0.3)
		UIFX.pop_in(question_panel, 0.05, 0.4)
	elif reveal_changed and session.answer_revealed:
		_pulse_correct(q)


# ---------- Turno y cronómetro ----------

func _update_turn_label() -> void:
	var text := session.status_text()
	var color := Color.WHITE
	if session.is_closed(session.index):
		color = COLOR_TEXT_OK if session.scorer_of(session.index) >= 0 else COLOR_TEXT_BAD
	elif text != "":
		color = _team_color(session.turn_team).lightened(0.3)

	turn_label.text = text
	turn_label.add_theme_color_override("font_color", color)
	if text != _last_turn_text and text != "":
		UIFX.pop_in(turn_label, 0.0, 0.35)
	_last_turn_text = text


func _style_timer_bar() -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = COLOR_DIM
	bg.set_corner_radius_all(8)
	timer_fill = StyleBoxFlat.new()
	timer_fill.bg_color = COLOR_TIMER
	timer_fill.set_corner_radius_all(8)
	timer_bar.add_theme_stylebox_override("background", bg)
	timer_bar.add_theme_stylebox_override("fill", timer_fill)
	timer_bar.modulate.a = 0.0


## La barra se mantiene ocupando su lugar (solo cambia la transparencia) para que el diseño no salte.
func _update_timer_bar() -> void:
	var show_bar := session.has_timer() and not session.finished \
		and not session.is_closed(session.index) and not session.answer_revealed
	timer_bar.modulate.a = 1.0 if show_bar else 0.0
	if not show_bar:
		return
	timer_bar.max_value = maxf(session.time_total, 1.0)
	timer_bar.value = session.time_left
	timer_fill.bg_color = COLOR_TIMER_LOW if session.time_left <= session.time_total * 0.25 else COLOR_TIMER


# ---------- Respuestas ----------

func _rebuild_answers(q: Dictionary, entrance: bool) -> void:
	for c in answers_box.get_children():
		answers_box.remove_child(c)
		c.queue_free()

	var options: Array = q.get("options", [])
	var correct: int = int(q.get("correct", 0))
	var is_true_false: bool = str(q.get("type", "")) == "true_false"

	var fx := session.effects_of(session.index)
	var hidden: Array = fx.get("fifty", [])
	var percents: Array = fx.get("public", [])
	var fifty_new := _effect_is_new("fifty", fx.has("fifty"))
	var public_new := _effect_is_new("public", fx.has("public"))
	var attempts := session.attempts_of(session.index)

	var rows: Array = []
	for i in options.size():
		# ¿Qué equipos eligieron esta opción y se equivocaron?
		var picked_by: Array = []
		var wrong_pick := false
		for a in attempts:
			if int(a["option"]) == i:
				picked_by.append(int(a["team"]))
				if not bool(a["correct"]):
					wrong_pick = true

		var color := COLOR_ANSWER
		if session.answer_revealed:
			if i == correct:
				color = COLOR_CORRECT
			else:
				color = COLOR_WRONG if wrong_pick else COLOR_DIM
		elif wrong_pick:
			color = COLOR_WRONG_SOFT

		var sb := StyleBoxFlat.new()
		sb.bg_color = color
		sb.set_corner_radius_all(16)
		sb.content_margin_left = 28
		sb.content_margin_right = 28
		sb.content_margin_top = 10
		sb.content_margin_bottom = 10

		var row := Control.new()
		row.custom_minimum_size = Vector2(0, 76)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", sb)
		panel.anchor_right = 1.0
		panel.anchor_bottom = 1.0

		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 16)
		var label := Label.new()
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.add_theme_font_size_override("font_size", 40)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.text = str(options[i]) if is_true_false else "%s)  %s" % [LETTERS[i], str(options[i])]
		if session.answer_revealed and i != correct and not wrong_pick:
			label.modulate.a = 0.55
		line.add_child(label)

		# Etiqueta con el equipo que eligió esta opción
		if not session.individual:
			for t in picked_by:
				var tag := Label.new()
				tag.text = session.team_name(t)
				tag.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				tag.custom_minimum_size = Vector2(0, 0)
				tag.add_theme_font_size_override("font_size", 28)
				tag.add_theme_color_override("font_color", _team_color(t).lightened(0.55))
				tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				line.add_child(tag)

		# Pregunta al público: porcentaje y barra
		var is_hidden := hidden.has(i)
		if percents.size() > i and not is_hidden:
			var pct: int = int(percents[i])
			var pct_label := Label.new()
			pct_label.add_theme_font_size_override("font_size", 40)
			pct_label.add_theme_color_override("font_color", COLOR_LIFELINE)
			pct_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			line.add_child(pct_label)

			var bar := ColorRect.new()
			bar.color = Color(COLOR_LIFELINE.r, COLOR_LIFELINE.g, COLOR_LIFELINE.b, 0.95)
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bar.anchor_top = 1.0
			bar.anchor_bottom = 1.0
			bar.offset_top = -10.0
			bar.offset_bottom = -4.0
			row.add_child(panel)
			row.add_child(bar)

			var target := float(pct) / 100.0
			if public_new:
				pct_label.text = "0 %"
				UIFX.count_to(pct_label, 0, pct, 0.9, func(n: int) -> String: return "%d %%" % n)
				bar.create_tween().tween_property(bar, "anchor_right", target, 0.9) \
					.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			else:
				pct_label.text = "%d %%" % pct
				bar.anchor_right = target
		else:
			row.add_child(panel)

		panel.add_child(line)
		answers_box.add_child(row)
		rows.append(row)

		# 50/50: las opciones eliminadas se desvanecen
		if is_hidden:
			if fifty_new:
				row.create_tween().tween_property(row, "modulate:a", HIDDEN_ALPHA, 0.6).set_delay(0.3)
			else:
				row.modulate.a = HIDDEN_ALPHA

	if entrance:
		UIFX.stagger_in(rows, 0.08, 0.15)


func _pulse_correct(q: Dictionary) -> void:
	var correct: int = int(q.get("correct", 0))
	if correct >= 0 and correct < answers_box.get_child_count():
		UIFX.pulse(answers_box.get_child(correct) as Control, 1.05)


## Amigo virtual: mensaje bajo la pregunta.
func _update_banner(q: Dictionary) -> void:
	var friend: Dictionary = session.effects_of(session.index).get("friend", {})
	var is_new := _effect_is_new("friend", not friend.is_empty())
	if friend.is_empty():
		banner_label.text = ""
		return

	var options: Array = q.get("options", [])
	var idx: int = int(friend.get("index", 0))
	var option_text := str(options[idx]) if idx < options.size() else ""
	var answer := option_text
	if str(q.get("type", "")) != "true_false":
		answer = "la %s (%s)" % [LETTERS[idx], option_text]

	banner_label.text = "Tu amigo dice: «%s %s»" % [str(friend.get("phrase", "Creo que es")), answer]
	if is_new:
		UIFX.pop_in(banner_label, 0.0, 0.45)


## Explicación de la respuesta, visible cuando se revela (si está activada en Opciones).
func _update_explanation(q: Dictionary) -> void:
	var explanation := str(q.get("explanation", ""))
	var show_it := session.answer_revealed and explanation != "" and GameSettings.show_explanations
	if not show_it:
		explanation_label.text = ""
		_explanation_key = ""
		return

	explanation_label.text = "Explicación: " + explanation
	var key := "%d:%s" % [session.index, explanation]
	if key != _explanation_key:
		_explanation_key = key
		UIFX.pop_in(explanation_label, 0.2, 0.4)


## true la primera vez que aparece un efecto (para animarlo solo entonces).
func _effect_is_new(effect_name: String, present: bool) -> bool:
	var key := "%d:%s" % [session.index, effect_name]
	if not present:
		_seen_effects.erase(key)
		return false
	if _seen_effects.has(key):
		return false
	_seen_effects[key] = true
	return true


# ---------- Resultados finales ----------

func _show_results() -> void:
	for c in results_box.get_children():
		results_box.remove_child(c)
		c.queue_free()

	var rows: Array = []
	rows.append(_big_label("¡Fin de la partida!", 80, Color.WHITE))
	for e in session.ranking():
		var color := _team_color(int(e["team"])).lightened(0.25)
		var font_size := 72 if int(e["rank"]) == 1 else 56
		var text := "%d.  %s  —  %d pts" % [int(e["rank"]), str(e["name"]), int(e["score"])]
		if session.individual:
			text = "%s  —  %d pts" % [str(e["name"]), int(e["score"])]
		rows.append(_big_label(text, font_size, color))
	rows.append(_big_label(session.winner_text(), 64, Color("#42A5F5")))

	for r in rows:
		results_box.add_child(r)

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


# ---------- Marcador ----------

func _build_scoreboard() -> void:
	var n := session.team_count()
	for t in n:
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)

		var label := Label.new()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.add_theme_font_size_override("font_size", 38 if n <= 3 else 30)

		# Indicadores de comodines de este equipo
		var pips := HBoxContainer.new()
		pips.alignment = BoxContainer.ALIGNMENT_CENTER
		pips.add_theme_constant_override("separation", 6)
		for id in PresenterSession.LIFELINES:
			var pip := PanelContainer.new()
			var pip_label := Label.new()
			pip_label.text = str(PresenterSession.LIFELINE_NAMES[id])
			pip_label.add_theme_font_size_override("font_size", 15)
			pip.add_child(pip_label)
			pips.add_child(pip)

		box.add_child(label)
		box.add_child(pips)
		panel.add_child(box)
		score_bar.add_child(panel)
		score_panels.append(panel)
		score_labels.append(label)
		pip_rows.append(pips)
		shown_scores.append(0)


func _update_scoreboard() -> void:
	# Con la pregunta resuelta se resalta al equipo que sumó puntos
	var highlighted := -1
	if session.answer_revealed or session.is_closed(session.index):
		highlighted = session.scorer_of(session.index)

	for t in score_panels.size():
		var color := _team_color(t)
		var active: bool = t == highlighted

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

		# La puntuación sube contando
		var label := score_labels[t] as Label
		var team_name := session.team_name(t)
		var formatter := func(v: int) -> String: return "%s · %d" % [team_name, v]
		var new_score := session.score(t)
		if int(shown_scores[t]) != new_score:
			UIFX.count_to(label, int(shown_scores[t]), new_score, 0.6, formatter)
			UIFX.pulse(panel, 1.05)
			shown_scores[t] = new_score
		else:
			label.text = formatter.call(new_score)

		_update_pips(t)


func _update_pips(t: int) -> void:
	var row := pip_rows[t] as HBoxContainer
	row.visible = session.any_lifeline_enabled()

	for i in PresenterSession.LIFELINES.size():
		var id: String = PresenterSession.LIFELINES[i]
		var pip := row.get_child(i) as PanelContainer
		var state := session.lifeline_state(t, id)
		pip.visible = state != "disabled" and not (id == "time" and not session.has_timer())

		var available := state == "available"
		var sb := StyleBoxFlat.new()
		sb.bg_color = COLOR_LIFELINE if available else COLOR_DIM
		sb.set_corner_radius_all(12)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 1
		sb.content_margin_bottom = 1
		pip.add_theme_stylebox_override("panel", sb)

		var pip_label := pip.get_child(0) as Label
		pip_label.add_theme_color_override("font_color", Color("#101820") if available else Color(1, 1, 1, 0.45))


func _team_color(t: int) -> Color:
	return GameSession.TEAM_COLORS[t % GameSession.TEAM_COLORS.size()]


# ---------- Superposiciones (pausa y llamada) ----------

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


# Si el presentador hace clic en esta ventana, las teclas se reenvían a la consola
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and session != null:
		session.key_forwarded.emit(key)
