class_name TitleFX
extends Control
## Título animado del menú, en dos colores:
##   QUIZ en amarillo y GAME en rosa (cámbialos en las variables de abajo).
##
## Efectos: las letras caen con rebote al abrir el menú, flotan como una ola,
## brillan con una franja de luz que las cruza, saltan al pasar el ratón por
## encima y dan una ola de saltos al hacer clic. Tienen contorno grueso, sombra,
## un halo de color y destellos alrededor.

@export var word_a: String = "QUIZ"
@export var word_b: String = "GAME"
@export var color_a: Color = Color("#FFD54F")  # color de la primera palabra
@export var color_b: Color = Color("#FF5C9E")  # color de la segunda palabra
@export var font_size: int = 120
@export var letter_gap: float = 4.0
@export var word_gap: float = 50.0

var font: Font = null
var letters: Array = []        # {ch, word, x, w}
var total_width: float = 0.0
var sparkles: Array = []
var time: float = 0.0
var click_time: float = -10.0
var mouse_inside: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(func(): mouse_inside = true)
	mouse_exited.connect(func(): mouse_inside = false)
	gui_input.connect(_on_gui_input)

	_pick_font()
	_layout_letters()

	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in 16:
		sparkles.append({
			"fx": rng.randf_range(0.04, 0.96), "fy": rng.randf_range(0.08, 0.92),
			"phase": rng.randf() * TAU, "r": rng.randf_range(6.0, 13.0),
			"speed": rng.randf_range(1.5, 3.2),
		})


## Usa la fuente del título (Assets/Fonts/title.ttf) o la principal si existen; si no, la del tema.
func _pick_font() -> void:
	font = get_theme_default_font()
	for path in [GameSettings.FONT_TITLE, GameSettings.FONT_MAIN]:
		if ResourceLoader.exists(path):
			font = load(path)
			break


func _layout_letters() -> void:
	letters.clear()
	var x := 0.0
	var words := [word_a, word_b]
	for w in words.size():
		for ch in str(words[w]):
			var width := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			letters.append({"ch": ch, "word": w, "x": x, "w": width})
			x += width + letter_gap
		x += word_gap - letter_gap
	total_width = maxf(x - word_gap, 1.0)


func _process(delta: float) -> void:
	time += delta
	queue_redraw()


func _on_gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		click_time = time  # ola de saltos
		Audio.play_sfx("correct")


func _draw() -> void:
	if font == null or letters.is_empty():
		return

	var origin_x := (size.x - total_width) / 2.0
	var base_y := size.y / 2.0
	var ascent := font.get_ascent(font_size)
	var descent := font.get_descent(font_size)
	var mouse := get_local_mouse_position() if mouse_inside else Vector2(-9999.0, -9999.0)

	_draw_halo(Vector2(size.x / 2.0, base_y))
	for s in sparkles:
		var twinkle := 0.5 + 0.5 * sin(time * float(s["speed"]) + float(s["phase"]))
		_draw_sparkle(Vector2(float(s["fx"]) * size.x, float(s["fy"]) * size.y),
				float(s["r"]) * (0.6 + 0.6 * twinkle), Color(1, 1, 1, 0.25 + 0.65 * twinkle))

	# La franja de brillo recorre el título de izquierda a derecha y descansa un rato
	var shine_pos := fmod(time * 0.5, 2.4) - 0.7

	for i in letters.size():
		var l: Dictionary = letters[i]
		var appear := clampf((time - 0.2 - i * 0.07) / 0.55, 0.0, 1.0)
		if appear <= 0.0:
			continue

		var lx := origin_x + float(l["x"]) + float(l["w"]) / 2.0
		var wave := sin(time * 2.6 + i * 0.55) * 7.0
		var jump := 0.0

		# Salta al pasar el ratón cerca
		var dist := absf(mouse.x - lx)
		if dist < 110.0 and absf(mouse.y - base_y) < 140.0:
			jump -= (1.0 - dist / 110.0) * 22.0

		# Ola de saltos al hacer clic
		var since_click := time - click_time - i * 0.06
		if since_click > 0.0 and since_click < 0.6:
			jump -= sin(since_click / 0.6 * PI) * 32.0

		var drop := (1.0 - _ease_out_back(appear)) * -260.0  # cae desde arriba con rebote
		var pos := Vector2(lx, base_y + wave + jump + drop)
		var rot := sin(time * 1.8 + i * 0.9) * 0.05
		var pulse := 1.0 + 0.04 * sin(time * 3.0 + i)

		var base_color: Color = color_a if int(l["word"]) == 0 else color_b
		var rel := (lx - origin_x) / total_width
		var shine := clampf(1.0 - absf(rel - shine_pos) / 0.12, 0.0, 1.0)
		var fill := base_color.lerp(Color.WHITE, shine * 0.65)
		var edge := base_color.darkened(0.65)
		fill.a = appear
		edge.a = appear

		draw_set_transform(pos, rot, Vector2(pulse, pulse))
		var text_pos := Vector2(-float(l["w"]) / 2.0, (ascent - descent) / 2.0)
		var ch := str(l["ch"])

		# Sombra, contorno grueso y relleno (con un falso "negrita")
		draw_string(font, text_pos + Vector2(0, 10), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0, 0, 0, 0.35 * appear))
		draw_string_outline(font, text_pos, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 16, edge)
		for offset in [Vector2(-1.5, 0), Vector2(1.5, 0), Vector2(0, -1.5), Vector2(0, 1.5)]:
			draw_string(font, text_pos + offset, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, fill)
		draw_string(font, text_pos, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, fill)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Resplandor suave de cada color detrás de su palabra.
func _draw_halo(center: Vector2) -> void:
	var breathe := 1.0 + 0.08 * sin(time * 1.4)
	draw_set_transform(center + Vector2(-total_width * 0.22, 0), 0.0, Vector2(1.8 * breathe, 0.7 * breathe))
	for k in 3:
		draw_circle(Vector2.ZERO, 130.0 - k * 32.0, Color(color_a.r, color_a.g, color_a.b, 0.05))
	draw_set_transform(center + Vector2(total_width * 0.26, 0), 0.0, Vector2(1.8 * breathe, 0.7 * breathe))
	for k in 3:
		draw_circle(Vector2.ZERO, 130.0 - k * 32.0, Color(color_b.r, color_b.g, color_b.b, 0.05))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_sparkle(center: Vector2, r: float, color: Color) -> void:
	var points := PackedVector2Array([
		center + Vector2(0, -r), center + Vector2(r * 0.25, -r * 0.25),
		center + Vector2(r, 0), center + Vector2(r * 0.25, r * 0.25),
		center + Vector2(0, r), center + Vector2(-r * 0.25, r * 0.25),
		center + Vector2(-r, 0), center + Vector2(-r * 0.25, -r * 0.25),
	])
	draw_colored_polygon(points, color)


func _ease_out_back(t: float) -> float:
	var c1 := 1.70158
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(t - 1.0, 3.0) + c1 * pow(t - 1.0, 2.0)
