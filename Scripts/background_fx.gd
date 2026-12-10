class_name BackgroundFX
extends Control
## Fondo animado estilo caricatura: degradado que respira, nubes que flotan,
## burbujas con letras y signos de pregunta que suben, estrellas y destellos.
##
## Uso desde el script de una escena (se coloca encima del fondo plano):
##   BackgroundFX.add_to(self)          # versión completa (menús)
##   BackgroundFX.add_to(self, true)    # versión suave (mientras se juega)

var calm: bool = false  # true = menos elementos y más suaves, para no distraer

const SHADER_CODE := """
shader_type canvas_item;

uniform vec4 col_a : source_color = vec4(0.06, 0.14, 0.34, 1.0);
uniform vec4 col_b : source_color = vec4(0.10, 0.42, 0.70, 1.0);
uniform vec4 col_c : source_color = vec4(0.36, 0.24, 0.62, 1.0);
uniform float strength = 1.0;

void fragment() {
	vec2 uv = UV;
	float t = TIME * 0.12;
	float k = uv.y + 0.10 * sin(uv.x * 3.2 + t * 4.0) + 0.06 * sin(uv.x * 7.0 - t * 3.0);
	vec3 c = mix(col_a.rgb, col_b.rgb, smoothstep(0.05, 0.65, k));
	c = mix(c, col_c.rgb, smoothstep(0.60, 1.10, k));

	// Manchas de luz que se mueven despacio
	vec2 p1 = vec2(0.22 + 0.10 * sin(t * 3.1), 0.30 + 0.10 * cos(t * 2.3));
	vec2 p2 = vec2(0.78 + 0.08 * cos(t * 2.7), 0.62 + 0.10 * sin(t * 3.4));
	c += strength * 0.16 * (1.0 - smoothstep(0.0, 0.40, distance(uv, p1))) * vec3(0.35, 0.75, 1.0);
	c += strength * 0.14 * (1.0 - smoothstep(0.0, 0.38, distance(uv, p2))) * vec3(0.95, 0.55, 0.95);

	COLOR = vec4(c, 1.0);
}
"""


## Crea el fondo y lo coloca justo encima del primer hijo (el fondo plano de la escena).
static func add_to(parent: Control, calm_mode: bool = false) -> BackgroundFX:
	var fx := BackgroundFX.new()
	fx.calm = calm_mode
	parent.add_child(fx)
	parent.move_child(fx, 1)
	return fx


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var shader := Shader.new()
	shader.code = SHADER_CODE
	var shader_mat := ShaderMaterial.new()
	shader_mat.shader = shader
	shader_mat.set_shader_parameter("strength", 0.55 if calm else 1.0)

	var gradient := ColorRect.new()
	gradient.material = shader_mat
	gradient.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(gradient)
	gradient.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var layer := CartoonLayer.new()
	layer.calm = calm
	add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Nubes, burbujas y destellos dibujados a mano en cada cuadro.
class CartoonLayer extends Control:
	const COLORS := [
		Color("#FFD54F"), Color("#FF7EB6"), Color("#69F0AE"),
		Color("#4DD0E1"), Color("#FFAB40"), Color("#B388FF"),
	]
	const GLYPHS := ["?", "!", "A", "B", "C", "D", "star", "?", "star", "!"]

	var calm: bool = false
	var clouds: Array = []
	var bubbles: Array = []
	var sparkles: Array = []
	var time: float = 0.0
	var rng := RandomNumberGenerator.new()


	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		rng.randomize()
		var area := _area()

		for i in (4 if calm else 6):
			clouds.append({
				"x": rng.randf_range(0.0, area.x), "y": rng.randf_range(40.0, area.y * 0.8),
				"s": rng.randf_range(0.8, 1.6), "v": rng.randf_range(8.0, 22.0),
			})

		for i in (8 if calm else 15):
			bubbles.append({
				"x": rng.randf_range(0.0, area.x), "y": rng.randf_range(0.0, area.y),
				"r": rng.randf_range(26.0, 46.0), "v": rng.randf_range(14.0, 34.0),
				"phase": rng.randf() * TAU, "sway": rng.randf_range(10.0, 35.0),
				"color": COLORS[rng.randi() % COLORS.size()],
				"glyph": GLYPHS[rng.randi() % GLYPHS.size()],
			})

		for i in (14 if calm else 28):
			sparkles.append({
				"fx": rng.randf(), "fy": rng.randf(),
				"phase": rng.randf() * TAU, "r": rng.randf_range(5.0, 11.0),
			})


	func _area() -> Vector2:
		return size if size.x > 10.0 else get_viewport_rect().size


	func _process(delta: float) -> void:
		time += delta
		var area := _area()

		for c in clouds:
			c["x"] += float(c["v"]) * delta
			if float(c["x"]) > area.x + 280.0:
				c["x"] = -280.0
				c["y"] = rng.randf_range(40.0, area.y * 0.8)

		for b in bubbles:
			b["y"] -= float(b["v"]) * delta
			if float(b["y"]) < -90.0:
				b["y"] = area.y + 90.0
				b["x"] = rng.randf_range(0.0, area.x)

		queue_redraw()


	func _draw() -> void:
		var area := _area()

		# Destellos que parpadean
		for s in sparkles:
			var twinkle := 0.5 + 0.5 * sin(time * 2.0 + float(s["phase"]))
			var alpha := (0.25 + 0.6 * twinkle) * (0.6 if calm else 1.0)
			_draw_sparkle(Vector2(float(s["fx"]) * area.x, float(s["fy"]) * area.y), float(s["r"]) * (0.7 + 0.5 * twinkle), Color(1, 1, 1, alpha))

		# Nubes (opacas, con contorno claro, para que se vean como dibujo)
		var cloud_fill := Color(0.18, 0.34, 0.62) if calm else Color(0.27, 0.48, 0.80)
		var cloud_edge := Color(0.30, 0.50, 0.80) if calm else Color(0.60, 0.80, 1.0)
		for c in clouds:
			_draw_cloud(Vector2(float(c["x"]), float(c["y"])), float(c["s"]), cloud_fill, cloud_edge)

		# Burbujas con letras y signos
		for b in bubbles:
			_draw_bubble(b)


	func _draw_cloud(p: Vector2, s: float, fill: Color, edge: Color) -> void:
		var parts := [Vector3(-70, 12, 34), Vector3(-30, -8, 48), Vector3(25, -2, 42), Vector3(68, 14, 30), Vector3(0, 22, 40)]
		for part in parts:
			draw_circle(p + Vector2(part.x, part.y) * s, part.z * s + 4.0, edge)
		for part in parts:
			draw_circle(p + Vector2(part.x, part.y) * s, part.z * s, fill)


	func _draw_bubble(b: Dictionary) -> void:
		var wobble := sin(time * 0.9 + float(b["phase"]))
		var pos := Vector2(float(b["x"]) + wobble * float(b["sway"]), float(b["y"]))
		var r: float = float(b["r"]) * (1.0 + 0.05 * sin(time * 2.0 + float(b["phase"])))
		var rot := 0.25 * sin(time * 0.8 + float(b["phase"]))
		var color: Color = b["color"]
		var a := 0.5 if calm else 0.88
		var glyph := str(b["glyph"])

		# Sombra y contorno blanco grueso (estilo caricatura)
		draw_circle(pos + Vector2(4, 6), r + 5.0, Color(0, 0, 0, 0.16 * a))
		if glyph == "star":
			_draw_star(pos, r * 1.05, rot, Color(1, 1, 1, a), true)
			_draw_star(pos, r * 0.95, rot, Color(color.r, color.g, color.b, a), false)
		else:
			draw_circle(pos, r + 5.0, Color(1, 1, 1, a))
			draw_circle(pos, r, Color(color.r, color.g, color.b, a))
			# Letra o signo
			var font := ThemeDB.fallback_font
			var font_size := int(r * 1.15)
			draw_set_transform(pos, rot, Vector2.ONE)
			draw_string(font, Vector2(-r, font_size * 0.34), glyph, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, font_size, Color(1, 1, 1, a))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# Brillo
		draw_circle(pos + Vector2(-r * 0.35, -r * 0.4), r * 0.16, Color(1, 1, 1, 0.55 * a))


	func _draw_star(center: Vector2, radius: float, rot: float, color: Color, with_outline: bool) -> void:
		var points := PackedVector2Array()
		for i in 10:
			var angle := rot - PI / 2.0 + i * PI / 5.0
			var rad := radius if i % 2 == 0 else radius * 0.45
			points.append(center + Vector2(cos(angle), sin(angle)) * rad)
		draw_colored_polygon(points, color)
		if with_outline:
			points.append(points[0])
			draw_polyline(points, color, 5.0)


	func _draw_sparkle(center: Vector2, r: float, color: Color) -> void:
		var points := PackedVector2Array([
			center + Vector2(0, -r), center + Vector2(r * 0.25, -r * 0.25),
			center + Vector2(r, 0), center + Vector2(r * 0.25, r * 0.25),
			center + Vector2(0, r), center + Vector2(-r * 0.25, r * 0.25),
			center + Vector2(-r, 0), center + Vector2(-r * 0.25, -r * 0.25),
		])
		draw_colored_polygon(points, color)
