class_name UIFX
extends RefCounted
## Animaciones reutilizables para darle vida a la interfaz.
## Todas usan escala, rotación o transparencia (nunca la posición), así que
## funcionan dentro de contenedores sin romper el diseño.
##
##   UIFX.setup_buttons(self)            -> los botones crecen al pasar el cursor y se hunden al pulsar
##   UIFX.pop_in(nodo, retraso)          -> aparece con un pequeño rebote
##   UIFX.stagger_in([nodos])            -> aparecen uno tras otro
##   UIFX.pulse(nodo) / UIFX.shake(nodo) -> acierto / error
##   UIFX.count_to(label, de, a)         -> número que sube o baja contando
##   UIFX.confetti(nodo)                 -> lluvia de confeti
##   UIFX.change_scene(tree, ruta)       -> cambio de escena con fundido a negro

const HOVER_SCALE := Vector2(1.04, 1.04)
const PRESS_SCALE := Vector2(0.96, 0.96)

static var _layer: CanvasLayer = null
static var _rect: ColorRect = null
static var _busy: bool = false


# ---------- Botones ----------

## Anima todos los botones que haya dentro de `root` (hover y pulsación).
static func setup_buttons(root: Node, hover_sound: bool = false) -> void:
	for n in root.find_children("*", "Button", true, false):
		setup_button(n as Button, hover_sound)


static func setup_button(b: Button, hover_sound: bool = false) -> void:
	if b == null or b.has_meta("ui_fx"):
		return
	b.set_meta("ui_fx", true)

	# El escalado y el giro deben salir desde el centro del botón
	b.resized.connect(func(): b.pivot_offset = b.size / 2.0)
	b.pivot_offset = b.size / 2.0

	b.mouse_entered.connect(func():
		if b.disabled:
			return
		_scale_to(b, HOVER_SCALE, 0.12)
		_wiggle(b)
		_shine(b)
		if hover_sound:
			Audio.play_sfx("hover")
	)
	b.mouse_exited.connect(func():
		if not is_instance_valid(b):
			return
		# Si el botón se deshabilitó mientras estaba en hover, forzar reset
		if b.disabled:
			b.scale = Vector2.ONE
			b.rotation = 0.0
			if b.has_meta("shine"):
				var shine = b.get_meta("shine") as ColorRect
				if is_instance_valid(shine):
					if shine.has_meta("fx_tween"):
						var st: Tween = shine.get_meta("fx_tween")
						if st and st.is_valid():
							st.kill()
					shine.position = Vector2(-60.0, -b.size.y * 0.5)
			# Forzar stylebox a "normal"
			b.remove_theme_stylebox_override("hover")
			b.remove_theme_stylebox_override("hover_pressed")
			return
		_scale_to(b, Vector2.ONE, 0.12)
	)
	b.button_down.connect(func(): _scale_to(b, PRESS_SCALE, 0.06))
	b.button_up.connect(func(): _release(b))


static func _scale_to(node: Control, target: Vector2, duration: float) -> void:
	if not is_instance_valid(node):
		return
	if node.has_meta("fx_tween"):
		var old: Tween = node.get_meta("fx_tween")
		if old and old.is_valid():
			old.kill()
	var t := node.create_tween()
	t.tween_property(node, "scale", target, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	node.set_meta("fx_tween", t)


# ---------- Estilo de botones (caricatura) ----------

## Caja de un botón con relieve: borde grueso, "escalón" abajo y sombra.
## state: "normal", "hover" o "pressed". El borde, si no se indica, es un tono más oscuro del color.
static func box(bg: Color, state: String = "normal", border: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.border_color = border if border.a > 0.0 else bg.darkened(0.45)
	sb.set_corner_radius_all(18)
	sb.set_border_width_all(3)
	sb.content_margin_left = 18
	sb.content_margin_right = 18

	match state:
		"hover":
			sb.bg_color = bg.lightened(0.14)
			sb.border_width_bottom = 7
			sb.shadow_color = Color(bg.r, bg.g, bg.b, 0.55)  # resplandor del color del botón
			sb.shadow_size = 14
			sb.shadow_offset = Vector2(0, 2)
			sb.content_margin_top = 6
			sb.content_margin_bottom = 10
		"pressed":
			sb.bg_color = bg.darkened(0.12)
			sb.shadow_color = Color(0, 0, 0, 0.25)
			sb.shadow_size = 3
			sb.shadow_offset = Vector2(0, 1)
			sb.content_margin_top = 10  # el texto baja: el botón parece hundido
			sb.content_margin_bottom = 6
		_:
			sb.bg_color = bg
			sb.border_width_bottom = 7
			sb.shadow_color = Color(0, 0, 0, 0.35)
			sb.shadow_size = 6
			sb.shadow_offset = Vector2(0, 4)
			sb.content_margin_top = 6
			sb.content_margin_bottom = 10
	return sb


## Pinta un botón con ese color en todos sus estados y elige texto claro u oscuro según el fondo.
static func paint_button(b: Button, color: Color, border: Color = Color(0, 0, 0, 0)) -> void:
	if b == null:
		return
	b.add_theme_stylebox_override("normal", box(color, "normal", border))
	b.add_theme_stylebox_override("hover", box(color, "hover", border))
	b.add_theme_stylebox_override("pressed", box(color, "pressed", border))
	b.add_theme_stylebox_override("hover_pressed", box(color, "pressed", border))
	b.add_theme_stylebox_override("disabled", box(color, "normal", border))

	var light := color.get_luminance() > 0.55
	var text_color := Color("#101820") if light else Color.WHITE
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(color_name, text_color)
	b.add_theme_color_override("font_outline_color", color.darkened(0.55))
	b.add_theme_constant_override("outline_size", 0 if light else 4)


## Giro breve al pasar el cursor.
static func _wiggle(b: Button) -> void:
	if b.has_meta("fx_rot"):
		var old: Tween = b.get_meta("fx_rot")
		if old and old.is_valid():
			old.kill()
	var t := b.create_tween()
	t.tween_property(b, "rotation", 0.022, 0.06)
	t.tween_property(b, "rotation", -0.018, 0.08)
	t.tween_property(b, "rotation", 0.0, 0.08)
	b.set_meta("fx_rot", t)


## Franja de brillo que cruza el botón al pasar el cursor.
static func _shine(b: Button) -> void:
	var shine := _ensure_shine(b)
	if shine.has_meta("fx_tween"):
		var old: Tween = shine.get_meta("fx_tween")
		if old and old.is_valid():
			old.kill()
	shine.size = Vector2(28.0, b.size.y * 2.0)
	shine.position = Vector2(-60.0, -b.size.y * 0.5)
	var t := shine.create_tween()
	t.tween_property(shine, "position:x", b.size.x + 40.0, 0.5) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	shine.set_meta("fx_tween", t)


## El brillo vive dentro de un contenedor que recorta (así no se sale del botón ni se corta su sombra).
static func _ensure_shine(b: Button) -> ColorRect:
	if b.has_meta("shine") and is_instance_valid(b.get_meta("shine")):
		return b.get_meta("shine") as ColorRect

	var clip := Control.new()
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.anchor_right = 1.0
	clip.anchor_bottom = 1.0
	b.add_child(clip)

	var shine := ColorRect.new()
	shine.color = Color(1, 1, 1, 0.30)
	shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shine.rotation = 0.35
	clip.add_child(shine)

	b.set_meta("shine", shine)
	return shine


## Al soltar el botón rebota un poco antes de quedar en reposo.
static func _release(b: Button) -> void:
	if not is_instance_valid(b):
		return
	if b.disabled:
		_scale_to(b, Vector2.ONE, 0.12)
		return
	if b.has_meta("fx_tween"):
		var old: Tween = b.get_meta("fx_tween")
		if old and old.is_valid():
			old.kill()
	var rest := HOVER_SCALE if b.is_hovered() else Vector2.ONE
	var t := b.create_tween()
	t.tween_property(b, "scale", Vector2(1.1, 1.1), 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(b, "scale", rest, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	b.set_meta("fx_tween", t)


## Fuerza el reset visual de un botón (escala, tween, brillo, stylebox).
## Útil al deshabilitar un botón que pudiera estar en hover.
static func reset_button(b: Button) -> void:
	if not is_instance_valid(b):
		return
	if b.has_meta("fx_tween"):
		var old: Tween = b.get_meta("fx_tween")
		if old and old.is_valid():
			old.kill()
	b.scale = Vector2.ONE
	b.rotation = 0.0
	# Forzar stylebox a "normal" (por si estaba en hover)
	b.remove_theme_stylebox_override("hover")
	b.remove_theme_stylebox_override("hover_pressed")
	# Limpiar brillo si existe
	if b.has_meta("shine"):
		var shine = b.get_meta("shine") as ColorRect
		if is_instance_valid(shine):
			if shine.has_meta("fx_tween"):
				var st: Tween = shine.get_meta("fx_tween")
				if st and st.is_valid():
					st.kill()
			shine.position = Vector2(-60.0, -b.size.y * 0.5)


# ---------- Entradas ----------

## Aparece con un pequeño rebote y fundido. Conserva la transparencia que ya tuviera el nodo.
static func pop_in(node: Control, delay: float = 0.0, duration: float = 0.35) -> void:
	if not is_instance_valid(node) or not node.is_inside_tree():
		return
	var target_alpha := node.modulate.a
	node.modulate.a = 0.0
	node.scale = Vector2(0.88, 0.88)

	# Hay que esperar un cuadro para conocer el tamaño real y escalar desde el centro
	await node.get_tree().process_frame
	if not is_instance_valid(node):
		return
	node.pivot_offset = node.size / 2.0

	var t := node.create_tween()
	t.set_parallel(true)
	t.tween_property(node, "scale", Vector2.ONE, duration).set_delay(delay) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(node, "modulate:a", target_alpha, duration * 0.7).set_delay(delay)


## Los nodos aparecen uno tras otro.
static func stagger_in(nodes: Array, step: float = 0.07, start_delay: float = 0.0) -> void:
	for i in nodes.size():
		pop_in(nodes[i] as Control, start_delay + i * step)


static func fade_in(node: CanvasItem, duration: float = 0.35, delay: float = 0.0) -> void:
	if not is_instance_valid(node):
		return
	var target_alpha := node.modulate.a
	node.modulate.a = 0.0
	node.create_tween().tween_property(node, "modulate:a", target_alpha, duration).set_delay(delay)


# ---------- Acierto / error ----------

## Latido: crece un poco y vuelve.
static func pulse(node: Control, amount: float = 1.06) -> void:
	if not is_instance_valid(node):
		return
	node.pivot_offset = node.size / 2.0
	var t := node.create_tween()
	t.tween_property(node, "scale", Vector2(amount, amount), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(node, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Sacudida lateral (se hace girando un poco el nodo).
static func shake(node: Control, strength: float = 0.03) -> void:
	if not is_instance_valid(node):
		return
	node.pivot_offset = node.size / 2.0
	var t := node.create_tween()
	for angle in [strength, -strength, strength * 0.6, -strength * 0.6, 0.0]:
		t.tween_property(node, "rotation", angle, 0.05)


# ---------- Números ----------

## Cuenta de `from` a `to`. `formatter` recibe el entero y devuelve el texto (opcional).
static func count_to(label: Label, from: int, to: int, duration: float = 0.6, formatter: Callable = Callable()) -> void:
	if not is_instance_valid(label):
		return
	if from == to:
		label.text = formatter.call(to) if formatter.is_valid() else str(to)
		return
	var t := label.create_tween()
	t.tween_method(_set_count_text.bind(label, formatter), float(from), float(to), duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


static func _set_count_text(value: float, label: Label, formatter: Callable) -> void:
	if not is_instance_valid(label):
		return
	var n := roundi(value)
	label.text = formatter.call(n) if formatter.is_valid() else str(n)


# ---------- Confeti ----------

static func confetti(parent: Node) -> void:
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var area := Vector2(1920, 1080)
	var viewport := parent.get_viewport()
	if viewport:
		area = viewport.get_visible_rect().size

	var colors := Gradient.new()
	colors.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8, 1.0])
	colors.colors = PackedColorArray([
		Color("#42A5F5"), Color("#F9A825"), Color("#66BB6A"),
		Color("#EF5350"), Color("#AB47BC"), Color("#FFFFFF"),
	])

	var p := CPUParticles2D.new()
	p.one_shot = true
	p.amount = 160
	p.lifetime = 4.5
	p.explosiveness = 0.0  # cae de forma continua durante todo el tiempo de vida
	p.position = Vector2(area.x / 2.0, -20.0)
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(area.x / 2.0, 10.0)
	p.direction = Vector2(0, 1)
	p.spread = 25.0
	p.gravity = Vector2(0, 520)
	p.initial_velocity_min = 150.0
	p.initial_velocity_max = 450.0
	p.angular_velocity_min = -360.0
	p.angular_velocity_max = 360.0
	p.scale_amount_min = 4.0
	p.scale_amount_max = 9.0
	p.color_initial_ramp = colors
	p.z_index = 100
	p.finished.connect(p.queue_free)
	parent.add_child(p)
	p.emitting = true


# ---------- Cambio de escena con fundido ----------

static func change_scene(tree: SceneTree, path: String) -> void:
	if _busy:
		return
	_busy = true

	if not is_instance_valid(_layer):
		_layer = CanvasLayer.new()
		_layer.layer = 100
		_rect = ColorRect.new()
		_rect.color = Color(0.04, 0.07, 0.1, 0.0)
		_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_layer.add_child(_rect)
		_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tree.root.add_child.call_deferred(_layer)
		await tree.process_frame

	_rect.mouse_filter = Control.MOUSE_FILTER_STOP  # bloquea clics durante la transición
	var fade_out := tree.create_tween()
	fade_out.tween_property(_rect, "color:a", 1.0, 0.18)
	await fade_out.finished

	tree.change_scene_to_file(path)
	await tree.process_frame
	await tree.process_frame

	var fade_in_tween := tree.create_tween()
	fade_in_tween.tween_property(_rect, "color:a", 0.0, 0.25)
	await fade_in_tween.finished
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_busy = false
