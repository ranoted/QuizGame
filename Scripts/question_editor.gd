extends Control

const MENU_SCENE := "res://Scenes/Menu/MainMenu.tscn"

const COLOR_ON := Color("#1E88E5")
const COLOR_OFF := Color("#2A3B4A")
const COLOR_OFF_HOVER := Color("#364B5D")
const COLOR_CORRECT := Color("#43A047")
const COLOR_DELETE := Color("#C62828")
const COLOR_INPUT := Color("#101820")
const COLOR_ERROR_TEXT := Color("#EF5350")
const COLOR_OK_TEXT := Color("#66BB6A")

const LETTERS := ["A", "B", "C", "D"]
const TYPE_LABELS := ["Opción múltiple (A/B/C/D)", "Verdadero / Falso"]
const TYPE_VALUES := ["multiple_choice", "true_false"]
const DIFFICULTY_LABELS := ["Fácil", "Media", "Difícil", "Experto"]
const DIFFICULTY_VALUES := ["facil", "media", "dificil", "experto"]

@onready var question_list: Tree = %QuestionList
@onready var count_label: Label = %CountLabel
@onready var filter_row: HBoxContainer = %FilterRow
@onready var new_button: Button = %NewButton
@onready var back_button: Button = %BackButton
@onready var form_title: Label = %FormTitle
@onready var topic_edit: LineEdit = %TopicEdit
@onready var topic_chips: HFlowContainer = %TopicChips
@onready var type_row: HBoxContainer = %TypeRow
@onready var difficulty_row: HBoxContainer = %DifficultyRow
@onready var statement_edit: TextEdit = %StatementEdit
@onready var options_box: VBoxContainer = %OptionsBox
@onready var tf_row: HBoxContainer = %TfRow
@onready var explanation_edit: TextEdit = %ExplanationEdit
@onready var status_label: Label = %StatusLabel
@onready var save_button: Button = %SaveButton
@onready var delete_button: Button = %DeleteButton

var official_questions: Array = []  # preguntas oficiales (solo lectura; se editan creando una copia tuya)
var user_questions: Array = []      # tus preguntas y tus versiones editadas de las oficiales
var entries: Array = []             # todas, con su tipo: "official", "override" (oficial editada) o "user"
var visible_entries: Array = []     # las que se ven según el filtro
var filter_mode: int = 0            # 0 = todas, 1 = mías, 2 = oficiales
var editing_id: String = ""         # id de la pregunta que se está editando ("" = pregunta nueva)
var expanded_groups: Dictionary = {}  # grupos de temas abiertos (se recuerdan al refrescar la lista)
var _building: bool = false           # true mientras se arma el árbol (evita eventos falsos)
var q_type: String = "multiple_choice"
var q_difficulty: String = "media"
var correct_index: int = 0

var option_edits: Array = []       # LineEdit de cada opción A-D
var option_marks: Array = []       # botones A-D para marcar la correcta
var tf_buttons: Array = []         # botones Verdadero / Falso


func _ready() -> void:
	BackgroundFX.add_to(self, true)
	back_button.pressed.connect(_go_to_menu)
	new_button.pressed.connect(_on_new_pressed)
	save_button.pressed.connect(_on_save_pressed)
	delete_button.pressed.connect(_on_delete_pressed)
	question_list.item_selected.connect(_on_item_selected)
	question_list.item_collapsed.connect(_on_group_collapsed)

	_style_input(topic_edit)
	_style_input(statement_edit)
	_style_input(explanation_edit)
	_style_list()
	_paint_button(delete_button, COLOR_DELETE)
	question_list.add_theme_font_size_override("font_size", 22)

	_build_row(type_row, TYPE_LABELS, func(i): _set_type(TYPE_VALUES[i]))
	# Cada nivel muestra cuántos puntos vale
	var difficulty_labels: Array = []
	for d in DIFFICULTY_VALUES:
		difficulty_labels.append("%s · %d pts" % [GameSession.difficulty_name(d), GameSession.points_for(d)])
	_build_row(difficulty_row, difficulty_labels, func(i): _set_difficulty(DIFFICULTY_VALUES[i]))
	_build_option_rows()
	_build_tf_row()

	official_questions = QuestionLoader.load_official()
	user_questions = QuestionLoader.load_user()
	_build_filter_row()
	_refresh_list()
	_set_type("multiple_choice")
	_set_difficulty("media")
	_new_question()

	UIFX.setup_buttons(self)
	UIFX.fade_in($Margin, 0.4)


# ---------- Construcción de la interfaz ----------

func _build_row(row: HBoxContainer, labels: Array, on_pick: Callable) -> void:
	for i in labels.size():
		var b := Button.new()
		b.text = str(labels[i])
		b.custom_minimum_size = Vector2(0, 52)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 22)
		b.pressed.connect(func(): on_pick.call(i))
		row.add_child(b)


func _build_option_rows() -> void:
	for i in LETTERS.size():
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)

		var mark := Button.new()
		mark.text = LETTERS[i]
		mark.custom_minimum_size = Vector2(64, 52)
		mark.tooltip_text = "Marcar como respuesta correcta"
		mark.add_theme_font_size_override("font_size", 24)
		mark.pressed.connect(_set_correct.bind(i))

		var edit := LineEdit.new()
		edit.placeholder_text = "Opción %s" % LETTERS[i]
		edit.max_length = 120
		edit.custom_minimum_size = Vector2(0, 52)
		edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		edit.add_theme_font_size_override("font_size", 24)
		_style_input(edit)

		line.add_child(mark)
		line.add_child(edit)
		options_box.add_child(line)
		option_marks.append(mark)
		option_edits.append(edit)


func _build_tf_row() -> void:
	var labels := ["Verdadero", "Falso"]
	for i in labels.size():
		var b := Button.new()
		b.text = labels[i]
		b.custom_minimum_size = Vector2(0, 52)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 24)
		b.pressed.connect(_set_correct.bind(i))
		tf_row.add_child(b)
		tf_buttons.append(b)


# ---------- Estilos ----------

func _flat(color: Color, radius: int = 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


func _style_input(c: Control) -> void:
	var normal := _flat(COLOR_INPUT, 10)
	normal.set_border_width_all(2)
	normal.border_color = COLOR_OFF
	var focus := _flat(COLOR_INPUT, 10)
	focus.set_border_width_all(2)
	focus.border_color = Color("#42A5F5")
	c.add_theme_stylebox_override("normal", normal)
	c.add_theme_stylebox_override("focus", focus)


func _style_list() -> void:
	question_list.add_theme_stylebox_override("panel", _flat(COLOR_INPUT, 10))
	question_list.add_theme_stylebox_override("hovered", _flat(COLOR_OFF_HOVER, 8))
	question_list.add_theme_stylebox_override("selected", _flat(COLOR_ON, 8))
	question_list.add_theme_stylebox_override("selected_focus", _flat(COLOR_ON, 8))
	question_list.add_theme_constant_override("v_separation", 6)


func _style_choice(b: Button, selected: bool, on_color: Color) -> void:
	UIFX.paint_button(b, on_color if selected else COLOR_OFF)


func _paint_button(b: Button, color: Color) -> void:
	UIFX.paint_button(b, color)


func _paint_row(row: HBoxContainer, index: int) -> void:
	for i in row.get_child_count():
		_style_choice(row.get_child(i) as Button, i == index, COLOR_ON)


func _paint_correct() -> void:
	for i in option_marks.size():
		_style_choice(option_marks[i] as Button, i == correct_index, COLOR_CORRECT)
	for i in tf_buttons.size():
		_style_choice(tf_buttons[i] as Button, i == correct_index, COLOR_CORRECT)


# ---------- Estado del formulario ----------

func _set_type(t: String) -> void:
	q_type = t
	_paint_row(type_row, TYPE_VALUES.find(t))
	options_box.visible = t == "multiple_choice"
	tf_row.visible = t == "true_false"
	if t == "true_false" and correct_index > 1:
		correct_index = 0
	_paint_correct()


func _set_difficulty(d: String) -> void:
	q_difficulty = d
	_paint_row(difficulty_row, DIFFICULTY_VALUES.find(d))


func _set_correct(i: int) -> void:
	correct_index = i
	_paint_correct()


func _update_form_mode() -> void:
	var kind := _current_kind()
	match kind:
		"new":
			form_title.text = "Nueva pregunta"
		"official":
			form_title.text = "Editar pregunta oficial"
		"override":
			form_title.text = "Editar pregunta oficial (tu versión)"
		_:
			form_title.text = "Editar pregunta"

	delete_button.text = "Restaurar original" if kind == "override" else "Eliminar"
	var can_delete := kind == "user" or kind == "override"
	delete_button.disabled = not can_delete
	delete_button.modulate.a = 1.0 if can_delete else 0.4


func _new_question() -> void:
	editing_id = ""
	question_list.deselect_all()
	statement_edit.text = ""
	explanation_edit.text = ""
	for opt_edit in option_edits:
		(opt_edit as LineEdit).text = ""
	correct_index = 0
	_paint_correct()
	_update_form_mode()
	_show_status("", false)
	statement_edit.grab_focus()


func _load_into_form(entry: Dictionary) -> void:
	if entry.is_empty():
		return
	var q: Dictionary = entry["q"]
	editing_id = str(q.get("id", ""))

	topic_edit.text = str(q.get("topic", ""))
	_set_type(str(q.get("type", "multiple_choice")))
	_set_difficulty(str(q.get("difficulty", "media")))
	statement_edit.text = str(q.get("question", ""))
	explanation_edit.text = str(q.get("explanation", ""))

	var opts: Array = q.get("options", [])
	for k in option_edits.size():
		var text := ""
		if q_type == "multiple_choice" and k < opts.size():
			text = str(opts[k])
		(option_edits[k] as LineEdit).text = text

	var max_index := 1 if q_type == "true_false" else LETTERS.size() - 1
	correct_index = clampi(int(q.get("correct", 0)), 0, max_index)
	_paint_correct()
	_update_form_mode()

	if str(entry["kind"]) == "official":
		_show_status("Pregunta oficial: al guardar se crea tu copia; la original no se borra.", false)
	else:
		_show_status("", false)


# ---------- Lista y temas ----------

func _refresh_list() -> void:
	_rebuild_entries()
	visible_entries.clear()

	var official_count := 0
	var mine_count := 0
	for entry in entries:
		var kind := str(entry["kind"])
		if kind == "user":
			mine_count += 1
		else:
			official_count += 1
		var show_it := filter_mode == 0 \
			or (filter_mode == 1 and kind == "user") \
			or (filter_mode == 2 and kind != "user")
		if show_it:
			visible_entries.append(entry)

	# El grupo de la pregunta que se está editando se mantiene abierto
	for entry in visible_entries:
		var edited_q: Dictionary = entry["q"]
		if editing_id != "" and str(edited_q.get("id", "")) == editing_id:
			for key in _group_keys(str(edited_q.get("topic", ""))):
				expanded_groups[key] = true

	# Árbol: categoría (Biblia) > tema (Génesis) > preguntas
	_building = true
	question_list.clear()
	var root := question_list.create_item()
	var groups: Dictionary = {}
	var counts: Dictionary = {}
	var selected_item: TreeItem = null

	for entry in visible_entries:
		var q: Dictionary = entry["q"]
		var parts := _split_topic(str(q.get("topic", "")))
		var category: String = parts[0]
		var sub_topic: String = parts[1]

		var holder := _group_item(root, groups, category, category)
		counts[category] = int(counts.get(category, 0)) + 1
		if sub_topic != "":
			var sub_key := category + "/" + sub_topic
			holder = _group_item(holder, groups, sub_key, sub_topic)
			counts[sub_key] = int(counts.get(sub_key, 0)) + 1

		var tag := ""
		match str(entry["kind"]):
			"official":
				tag = "[O] "
			"override":
				tag = "[O*] "
		var item := question_list.create_item(holder)
		item.set_text(0, tag + _short(str(q.get("question", "")), 70))
		item.set_text_overrun_behavior(0, TextServer.OVERRUN_TRIM_ELLIPSIS)
		item.set_tooltip_text(0, str(q.get("question", "")))
		item.set_metadata(0, str(q.get("id", "")))
		if editing_id != "" and str(q.get("id", "")) == editing_id:
			selected_item = item

	# Cada grupo muestra cuántas preguntas tiene
	for key in groups:
		var group := groups[key] as TreeItem
		var meta: Dictionary = group.get_metadata(0)
		group.set_text(0, "%s  (%d)" % [str(meta["label"]), int(counts.get(key, 0))])

	count_label.text = "%d en la lista  ·  %d oficiales  ·  %d tuyas" % [visible_entries.size(), official_count, mine_count]
	_rebuild_topic_chips()

	if selected_item != null:
		selected_item.select(0)
		question_list.scroll_to_item(selected_item)
	_building = false


func _group_item(parent: TreeItem, groups: Dictionary, key: String, label: String) -> TreeItem:
	if groups.has(key):
		return groups[key]
	var item := question_list.create_item(parent)
	item.set_text(0, label)
	item.set_metadata(0, {"group": key, "label": label})
	item.set_custom_color(0, Color("#42A5F5") if parent == question_list.get_root() else Color("#9FD0FF"))
	item.collapsed = not bool(expanded_groups.get(key, false))
	groups[key] = item
	return item


## "Biblia: Génesis" -> ["Biblia", "Génesis"]. Un tema sin ": " es su propia categoría.
func _split_topic(topic: String) -> Array:
	var idx := topic.find(": ")
	if idx > 0:
		return [topic.substr(0, idx), topic.substr(idx + 2)]
	return [topic, ""]


func _group_keys(topic: String) -> Array:
	var parts := _split_topic(topic)
	var keys: Array = [parts[0]]
	if str(parts[1]) != "":
		keys.append(str(parts[0]) + "/" + str(parts[1]))
	return keys


func _load_by_id(id: String) -> void:
	for entry in visible_entries:
		if str((entry["q"] as Dictionary).get("id", "")) == id:
			_load_into_form(entry)
			return


## Un clic en un grupo lo abre o lo cierra; un clic en una pregunta la carga en el formulario.
func _on_item_selected() -> void:
	if _building:
		return
	var item := question_list.get_selected()
	if item == null:
		return
	var meta = item.get_metadata(0)
	if meta is Dictionary:
		item.collapsed = not item.collapsed
		item.deselect(0)
		return
	var id := str(meta)
	if id == "" or id == editing_id:
		return
	_load_by_id(id)


func _on_group_collapsed(item: TreeItem) -> void:
	if _building:
		return
	var meta = item.get_metadata(0)
	if meta is Dictionary:
		expanded_groups[str(meta["group"])] = not item.collapsed


## Une las oficiales con las del usuario: una pregunta tuya con el id de una oficial es su versión editada.
func _rebuild_entries() -> void:
	entries.clear()
	var official_ids: Array = []
	for oq in official_questions:
		var oid := str(oq.get("id", ""))
		official_ids.append(oid)
		var ui := _user_index_by_id(oid)
		if ui >= 0:
			entries.append({"q": user_questions[ui], "kind": "override", "user_index": ui})
		else:
			entries.append({"q": oq, "kind": "official", "user_index": -1})

	for i in user_questions.size():
		if not official_ids.has(str(user_questions[i].get("id", ""))):
			entries.append({"q": user_questions[i], "kind": "user", "user_index": i})


func _user_index_by_id(id: String) -> int:
	if id == "":
		return -1
	for i in user_questions.size():
		if str(user_questions[i].get("id", "")) == id:
			return i
	return -1


func _current_entry() -> Dictionary:
	if editing_id == "":
		return {}
	for entry in entries:
		if str((entry["q"] as Dictionary).get("id", "")) == editing_id:
			return entry
	return {}


## "new", "official", "override" (oficial con tu versión) o "user".
func _current_kind() -> String:
	var entry := _current_entry()
	if entry.is_empty():
		return "new"
	return str(entry["kind"])


func _build_filter_row() -> void:
	var labels := ["Todas", "Mías", "Oficiales"]
	for i in labels.size():
		var b := Button.new()
		b.text = labels[i]
		b.custom_minimum_size = Vector2(0, 44)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 20)
		b.pressed.connect(_on_filter_pressed.bind(i))
		filter_row.add_child(b)
	_paint_row(filter_row, filter_mode)


func _on_filter_pressed(mode: int) -> void:
	filter_mode = mode
	_paint_row(filter_row, mode)
	_refresh_list()


func _rebuild_topic_chips() -> void:
	for c in topic_chips.get_children():
		topic_chips.remove_child(c)
		c.queue_free()

	# Todos los temas (oficiales y tuyos), para poder poner preguntas nuevas en cualquiera
	var topics: Array = QuestionLoader.get_topics()

	for t in topics:
		var b := Button.new()
		b.text = t
		b.custom_minimum_size = Vector2(0, 40)
		b.add_theme_font_size_override("font_size", 20)
		_style_choice(b, false, COLOR_ON)
		b.pressed.connect(_on_chip_pressed.bind(t))
		topic_chips.add_child(b)

	topic_chips.visible = not topics.is_empty()


func _short(text: String, max_chars: int) -> String:
	var one_line := text.replace("\n", " ")
	if one_line.length() <= max_chars:
		return one_line
	return one_line.substr(0, max_chars - 1) + "…"


# ---------- Eventos ----------

func _on_chip_pressed(topic: String) -> void:
	topic_edit.text = topic


func _on_new_pressed() -> void:
	_new_question()


func _on_save_pressed() -> void:
	var topic := topic_edit.text.strip_edges()
	var statement := statement_edit.text.strip_edges()

	if topic == "":
		_show_status("Escribe el tema de la pregunta.", true)
		return
	if statement == "":
		_show_status("Escribe el enunciado de la pregunta.", true)
		return

	var options: Array = []
	if q_type == "multiple_choice":
		var seen: Array = []
		for i in option_edits.size():
			var text := (option_edits[i] as LineEdit).text.strip_edges()
			if text == "":
				_show_status("Completa las 4 opciones (falta la %s)." % LETTERS[i], true)
				return
			if seen.has(text.to_lower()):
				_show_status("Hay dos opciones iguales: «%s»." % text, true)
				return
			seen.append(text.to_lower())
			options.append(text)
	else:
		options = ["Verdadero", "Falso"]

	var kind := _current_kind()
	var entry := _current_entry()
	var id := editing_id
	if id == "":
		id = "usr_%d_%04d" % [int(Time.get_unix_time_from_system()), randi() % 10000]

	var question: Dictionary = {
		"id": id,
		"source": "user",
		"topic": topic,
		"subtopic": "",
		"type": q_type,
		"difficulty": q_difficulty,
		"question": statement,
		"options": options,
		"correct": correct_index,
		"explanation": explanation_edit.text.strip_edges(),
	}
	# Una oficial editada conserva el id de la original: así la reemplaza sin borrarla
	if kind == "official" or kind == "override":
		question["subtopic"] = str((entry["q"] as Dictionary).get("subtopic", ""))
		question["overrides"] = true

	if kind == "user" or kind == "override":
		user_questions[int(entry["user_index"])] = question
	else:
		user_questions.append(question)  # pregunta nueva, o copia tuya de una oficial
	editing_id = id

	if not QuestionLoader.save_user(user_questions):
		_show_status("No se pudo guardar el archivo de preguntas.", true)
		return

	# Si el filtro actual ocultaría la pregunta guardada, se muestran todas
	var kind_after := kind
	if kind == "official":
		kind_after = "override"
	elif kind == "new":
		kind_after = "user"
	if (filter_mode == 1 and kind_after != "user") or (filter_mode == 2 and kind_after == "user"):
		filter_mode = 0
		_paint_row(filter_row, 0)

	_refresh_list()
	_update_form_mode()
	if kind == "official":
		_show_status("Guardado como tu versión: reemplaza a la oficial en el juego.", false)
	else:
		_show_status("Pregunta guardada.", false)


func _on_delete_pressed() -> void:
	var kind := _current_kind()
	if kind != "user" and kind != "override":
		return

	var dlg := ConfirmationDialog.new()
	if kind == "override":
		dlg.title = "Restaurar pregunta oficial"
		dlg.dialog_text = "¿Volver a la pregunta oficial original? Se perderán tus cambios en ella."
		dlg.ok_button_text = "Restaurar"
	else:
		dlg.title = "Eliminar pregunta"
		dlg.dialog_text = "¿Eliminar esta pregunta? No se puede deshacer."
		dlg.ok_button_text = "Eliminar"
	dlg.cancel_button_text = "Cancelar"
	dlg.confirmed.connect(_delete_current)
	dlg.confirmed.connect(dlg.queue_free)
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered()


func _delete_current() -> void:
	var kind := _current_kind()
	var entry := _current_entry()
	if entry.is_empty() or (kind != "user" and kind != "override"):
		return

	user_questions.remove_at(int(entry["user_index"]))
	QuestionLoader.save_user(user_questions)

	if kind == "override":
		# La original vuelve a aparecer: se carga de nuevo en el formulario
		_refresh_list()
		_load_by_id(editing_id)
		_show_status("Se restauró la pregunta oficial original.", false)
	else:
		editing_id = ""
		_refresh_list()
		_new_question()
		_show_status("Pregunta eliminada.", false)


func _show_status(text: String, is_error: bool) -> void:
	status_label.text = text
	status_label.add_theme_color_override("font_color", COLOR_ERROR_TEXT if is_error else COLOR_OK_TEXT)


func _go_to_menu() -> void:
	UIFX.change_scene(get_tree(), MENU_SCENE)
