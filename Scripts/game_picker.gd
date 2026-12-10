extends Control
## Pantalla "Elige un juego": el punto de entrada de Jugar.
## Cada juego es una tarjeta; los que aún no existen salen como "Próximamente".

const MENU_SCENE := "res://Scenes/Menu/MainMenu.tscn"

const GAMES := [
	{
		"title": "Quiz Game",
		"desc": "Preguntas A/B/C/D y verdadero/falso, con equipos, comodines y modo presentador.",
		"color": "#1E88E5",
		"scene": "res://Scenes/Game/GameSetup.tscn",
	},
	{
		"title": "Jeopardy",
		"desc": "Un tablero de categorías: elige una casilla, responde y suma puntos.",
		"color": "#F9A825",
		"scene": "res://Scenes/Jeopardy/JeopardySetup.tscn",
	},
	{
		"title": "Pasapalabra",
		"desc": "El rosco de letras contra el reloj.",
		"color": "#8E24AA",
		"scene": "res://Scenes/Pasapalabra/PasapalabraSetup.tscn",
	},
	{
		"title": "Adivina la bandera",
		"desc": "¿De qué país es esta bandera?",
		"color": "#43A047",
		"scene": "",
	},
	{
		"title": "Adivina el lugar",
		"desc": "Descubre el lugar con las menos pistas posibles.",
		"color": "#00897B",
		"scene": "",
	},
]


func _ready() -> void:
	BackgroundFX.add_to(self)
	Audio.play_music("menu")

	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	margin.add_child(center)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 34)
	center.add_child(content)

	var title := Label.new()
	title.text = "Elige un juego"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_outline_color", Color("#0A1F44"))
	title.add_theme_constant_override("outline_size", 10)
	content.add_child(title)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	content.add_child(row)

	var cards: Array = []
	for game in GAMES:
		var card := _make_card(game)
		row.add_child(card)
		cards.append(card)

	var back := Button.new()
	back.text = "← Menú"
	back.custom_minimum_size = Vector2(240, 64)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	UIFX.paint_button(back, Color("#546E7A"))
	back.pressed.connect(_go_to.bind(MENU_SCENE))
	content.add_child(back)

	UIFX.setup_buttons(self)
	UIFX.fade_in(title, 0.4)
	UIFX.stagger_in(cards, 0.09, 0.15)


func _make_card(game: Dictionary) -> Button:
	var available := str(game["scene"]) != ""
	var color := Color(str(game["color"])) if available else Color("#37474F")
	var light := color.get_luminance() > 0.55

	var b := Button.new()
	b.custom_minimum_size = Vector2(330, 380)
	b.disabled = not available
	UIFX.paint_button(b, color)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 16)
	box.anchor_right = 1.0
	box.anchor_bottom = 1.0
	box.offset_left = 22.0
	box.offset_right = -22.0
	box.offset_top = 20.0
	box.offset_bottom = -26.0
	b.add_child(box)

	var text_color := Color("#101820") if light else Color.WHITE

	var name_label := Label.new()
	name_label.text = str(game["title"])
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.add_theme_font_size_override("font_size", 42)
	name_label.add_theme_color_override("font_color", text_color)
	box.add_child(name_label)

	var desc_label := Label.new()
	desc_label.text = str(game["desc"])
	desc_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.add_theme_font_size_override("font_size", 24)
	desc_label.add_theme_color_override("font_color", text_color)
	desc_label.modulate.a = 0.9
	box.add_child(desc_label)

	if not available:
		var soon := Label.new()
		soon.text = "Próximamente"
		soon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		soon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		soon.add_theme_font_size_override("font_size", 26)
		soon.add_theme_color_override("font_color", Color("#FFD54F"))
		box.add_child(soon)
		return b

	b.pressed.connect(_go_to.bind(str(game["scene"])))
	return b


func _go_to(path: String) -> void:
	Audio.play_sfx("click")
	UIFX.change_scene(get_tree(), path)