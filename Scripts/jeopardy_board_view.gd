class_name JeopardyBoardView
extends GridContainer
## Tablero de Jeopardy: encabezados de categoría y casillas con su valor.
## Lo usan la consola (interactivo: las casillas se pueden pulsar) y la pantalla
## pública (solo se ve). Se actualiza con refresh() cuando cambia la partida.

signal tile_pressed(column: int, row: int)

const GOLD := Color("#FFD54F")
const TILE_BLUE := Color("#1E5FBF")
const TILE_USED := Color("#1B2A38")
const HEADER_BLUE := Color("#0D47A1")

var session: JeopardySession = null
var interactive: bool = false
var tile_font_size: int = 56
var header_font_size: int = 28
var tiles: Array = []  # tiles[columna][fila] -> Button


func build(p_session: JeopardySession, p_interactive: bool, p_tile_font: int = 56, p_header_font: int = 28) -> void:
	session = p_session
	interactive = p_interactive
	tile_font_size = p_tile_font
	header_font_size = p_header_font

	columns = session.categories.size()
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("h_separation", 10)
	add_theme_constant_override("v_separation", 10)

	for category in session.categories:
		add_child(_make_header(str(category["name"])))

	tiles.clear()
	for c in columns:
		tiles.append([])
	var rows := (session.categories[0]["cells"] as Array).size()
	for r in rows:
		for c in columns:
			var tile := _make_tile(c, r)
			add_child(tile)
			tiles[c].append(tile)

	refresh()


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
	label.add_theme_font_size_override("font_size", header_font_size)
	label.add_theme_color_override("font_outline_color", Color("#0A1F44"))
	label.add_theme_constant_override("outline_size", 6)
	panel.add_child(label)
	return panel


func _make_tile(c: int, r: int) -> Button:
	var tile := Button.new()
	tile.custom_minimum_size = Vector2(0, 80)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tile.focus_mode = Control.FOCUS_NONE
	tile.add_theme_font_size_override("font_size", tile_font_size)

	if interactive:
		tile.pressed.connect(func(): tile_pressed.emit(c, r))
		UIFX.setup_button(tile)
	else:
		tile.mouse_filter = Control.MOUSE_FILTER_IGNORE  # en la pantalla pública solo se mira
	return tile


## Pinta cada casilla según su estado: lista, ya jugada o sin pregunta.
func refresh() -> void:
	for c in tiles.size():
		for r in (tiles[c] as Array).size():
			var tile := tiles[c][r] as Button
			var cell := session.cell_at(c, r)

			var state := "ready"
			if cell["question"] == null:
				state = "empty"
			elif bool(cell["used"]):
				state = "used"
			if str(tile.get_meta("state", "")) == state:
				continue
			tile.set_meta("state", state)

			match state:
				"ready":
					tile.text = str(cell["value"])
					tile.disabled = false
					tile.modulate.a = 1.0
					UIFX.paint_button(tile, TILE_BLUE)
					for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
						tile.add_theme_color_override(color_name, GOLD)
					tile.add_theme_color_override("font_outline_color", Color("#0A1F44"))
					tile.add_theme_constant_override("outline_size", 8)
				"used":
					tile.text = ""
					tile.disabled = true
					tile.modulate.a = 0.35
					UIFX.paint_button(tile, TILE_USED)
				_:
					tile.text = ""
					tile.disabled = true
					tile.modulate.a = 0.25
					UIFX.paint_button(tile, TILE_USED)
