extends Control

const MENU_SCENE := "res://Scenes/Menu/MainMenu.tscn"

const COLOR_GOOD := Color("#43A047")
const COLOR_MID := Color("#F9A825")
const COLOR_BAD := Color("#E53935")
const COLOR_ACCENT := Color("#42A5F5")
const COLOR_BAR_BG := Color("#101820")
const COLOR_DELETE := Color("#C62828")
const MIN_ANSWERS_FOR_RANKING := 3  # respuestas mínimas para elegir "mejor" y "más difícil"

@onready var cards_grid: GridContainer = %CardsGrid
@onready var topics_list: VBoxContainer = %TopicsList
@onready var history_list: VBoxContainer = %HistoryList
@onready var back_button: Button = %BackButton
@onready var reset_button: Button = %ResetButton


func _ready() -> void:
	BackgroundFX.add_to(self, true)
	back_button.pressed.connect(_go_to_menu)
	reset_button.pressed.connect(_on_reset_pressed)
	_paint_button(reset_button, COLOR_DELETE)
	_refresh()
	UIFX.setup_buttons(self)


func _refresh() -> void:
	var stats := StatsManager.load_stats()
	_build_cards(stats)
	_build_topics(stats)
	_build_history(stats)


# ---------- Tarjetas de resumen ----------

func _build_cards(stats: Dictionary) -> void:
	_clear(cards_grid)

	var answered: int = int(stats["questions_answered"])
	var correct: int = int(stats["correct_answers"])
	var timed: int = int(stats["timed_answers"])

	var accuracy := "—"
	if answered > 0:
		accuracy = "%d %%" % roundi(float(correct) / float(answered) * 100.0)

	var avg_time := "—"
	if timed > 0:
		avg_time = "%.1f s" % (float(stats["total_answer_time"]) / float(timed))

	var ranked := _topic_entries(stats, MIN_ANSWERS_FOR_RANKING)
	var favorite := "—"
	var hardest := "—"
	if ranked.size() >= 1:
		favorite = str(ranked[0]["name"])
	if ranked.size() >= 2:
		hardest = str(ranked[ranked.size() - 1]["name"])

	_add_card(str(int(stats["games_played"])), "Partidas jugadas")
	_add_card(str(answered), "Preguntas respondidas")
	_add_card(accuracy, "Porcentaje de aciertos")
	_add_card(avg_time, "Tiempo promedio de respuesta")
	_add_card(str(int(stats["best_streak"])), "Mejor racha")
	_add_card(str(int(stats["team_games"])), "Partidas por equipos")
	_add_card(favorite, "Tema con más aciertos", 30)
	_add_card(hardest, "Tema más difícil", 30)
	UIFX.stagger_in(cards_grid.get_children(), 0.06)


func _add_card(value: String, caption: String, value_size: int = 44) -> void:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)

	var value_label := Label.new()
	value_label.text = value
	value_label.add_theme_font_size_override("font_size", value_size)
	value_label.add_theme_color_override("font_color", COLOR_ACCENT)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var caption_label := Label.new()
	caption_label.text = caption
	caption_label.add_theme_font_size_override("font_size", 20)
	caption_label.modulate.a = 0.8
	caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	box.add_child(value_label)
	box.add_child(caption_label)
	panel.add_child(box)
	cards_grid.add_child(panel)


# ---------- Rendimiento por tema ----------

func _build_topics(stats: Dictionary) -> void:
	_clear(topics_list)

	var entries := _topic_entries(stats, 1)
	if entries.is_empty():
		_add_empty_message(topics_list, "Aún no hay datos por tema. Juega una partida individual para verlos aquí.")
		return

	for e in entries:
		_add_topic_row(e)


## Temas con al menos `min_answers` respuestas, ordenados de mayor a menor porcentaje de aciertos.
func _topic_entries(stats: Dictionary, min_answers: int) -> Array:
	var entries: Array = []
	var topics: Dictionary = stats["topics"]
	for topic in topics:
		var answered: int = int(topics[topic].get("answered", 0))
		var correct: int = int(topics[topic].get("correct", 0))
		if answered >= min_answers and answered > 0:
			entries.append({
				"name": str(topic),
				"answered": answered,
				"correct": correct,
				"ratio": float(correct) / float(answered),
			})

	entries.sort_custom(func(a, b):
		if is_equal_approx(a["ratio"], b["ratio"]):
			return a["answered"] > b["answered"]
		return a["ratio"] > b["ratio"]
	)
	return entries


func _add_topic_row(e: Dictionary) -> void:
	var ratio: float = e["ratio"]

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)

	var name_label := Label.new()
	name_label.text = str(e["name"])
	name_label.custom_minimum_size = Vector2(190, 0)
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.add_theme_font_size_override("font_size", 24)

	var bar := ProgressBar.new()
	bar.max_value = 1.0
	bar.step = 0.01
	bar.value = 0.0  # la barra se llena animada
	bar.create_tween().tween_property(bar, "value", ratio, 0.8).set_delay(0.3) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 20)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var bg := StyleBoxFlat.new()
	bg.bg_color = COLOR_BAR_BG
	bg.set_corner_radius_all(8)
	var fill := StyleBoxFlat.new()
	fill.set_corner_radius_all(8)
	if ratio >= 0.7:
		fill.bg_color = COLOR_GOOD
	elif ratio >= 0.4:
		fill.bg_color = COLOR_MID
	else:
		fill.bg_color = COLOR_BAD
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)

	var value_label := Label.new()
	value_label.text = "%d %%  (%d/%d)" % [roundi(ratio * 100.0), int(e["correct"]), int(e["answered"])]
	value_label.custom_minimum_size = Vector2(170, 0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.add_theme_font_size_override("font_size", 22)

	row.add_child(name_label)
	row.add_child(bar)
	row.add_child(value_label)
	topics_list.add_child(row)


# ---------- Historial ----------

func _build_history(stats: Dictionary) -> void:
	_clear(history_list)

	var history: Array = stats["history"]
	if history.is_empty():
		_add_empty_message(history_list, "Todavía no has jugado ninguna partida.")
		return

	for entry in history:
		var label := Label.new()
		label.text = _history_text(entry)
		label.add_theme_font_size_override("font_size", 22)
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		history_list.add_child(label)


func _history_text(entry: Dictionary) -> String:
	var date := str(entry.get("date", "")).substr(5)  # "MM-DD HH:MM"
	var total: int = int(entry.get("total", 0))

	var tail := ""
	var lifelines: int = int(entry.get("lifelines", 0))
	if lifelines > 0:
		tail = "  ·  comodines: %d" % lifelines

	if str(entry.get("mode", "single")) == "teams":
		return "%s  ·  %s%s" % [date, _team_summary(entry), tail]

	var correct: int = int(entry.get("correct", 0))
	var percent := 0
	if total > 0:
		percent = roundi(float(correct) / float(total) * 100.0)
	return "%s  ·  Individual  ·  %d/%d (%d %%)%s" % [date, correct, total, percent, tail]


func _team_summary(entry: Dictionary) -> String:
	var teams: Array = entry.get("teams", [])
	if teams.is_empty():
		return "Equipos"

	var best := -1
	for t in teams:
		best = maxi(best, int(t.get("score", 0)))

	var winners: Array = []
	var scores: Array = []
	for t in teams:
		var score := int(t.get("score", 0))
		scores.append(str(score))
		if score == best:
			winners.append(str(t.get("name", "?")))

	var result := "Empate"
	if winners.size() == 1:
		result = "Ganó %s" % winners[0]
	return "Equipos  ·  %s (%s)" % [result, "–".join(scores)]


# ---------- Borrar ----------

func _on_reset_pressed() -> void:
	var dlg := ConfirmationDialog.new()
	dlg.title = "Borrar estadísticas"
	dlg.dialog_text = "¿Borrar todas las estadísticas y el historial? No se puede deshacer."
	dlg.ok_button_text = "Borrar"
	dlg.cancel_button_text = "Cancelar"
	dlg.confirmed.connect(_reset_stats)
	dlg.confirmed.connect(dlg.queue_free)
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered()


func _reset_stats() -> void:
	StatsManager.reset()
	_refresh()


# ---------- Utilidades ----------

func _clear(container: Node) -> void:
	for c in container.get_children():
		container.remove_child(c)
		c.queue_free()


func _add_empty_message(container: VBoxContainer, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.modulate.a = 0.7
	label.add_theme_font_size_override("font_size", 22)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	container.add_child(label)


func _paint_button(b: Button, color: Color) -> void:
	UIFX.paint_button(b, color)


func _flat(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	return sb


func _go_to_menu() -> void:
	UIFX.change_scene(get_tree(), MENU_SCENE)
