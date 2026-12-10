extends Control

# Escenas destino (las que aún no existen solo imprimen un aviso)
const SCENE_PLAY := "res://Scenes/Game/GamePicker.tscn"
const SCENE_EDITOR := "res://Scenes/Editor/QuestionEditor.tscn"
const SCENE_STATS := "res://Scenes/Settings/Statistics.tscn"
const SCENE_OPTIONS := "res://Scenes/Settings/Settings.tscn"

const HOVER_SCALE := Vector2(1.05, 1.05)
const PRESSED_SCALE := Vector2(0.97, 0.97)

@onready var menu: VBoxContainer = %Menu
@onready var buttons_box: VBoxContainer = %Buttons
@onready var version_label: Label = %VersionLabel


func _ready() -> void:
	GameSettings.ensure_loaded()
	GameSettings.apply_fonts(theme)  # el título elige su propia fuente en TitleFX

	# Fondo animado encima del fondo plano
	add_child(BackgroundFX.new())
	move_child(get_child(get_child_count() - 1), 1)

	Audio.play_music("menu")

	version_label.text = "v" + str(ProjectSettings.get_setting("application/config/version", "0.1"))

	for child in buttons_box.get_children():
		if child is Button:
			_setup_button(child)

	# Cada botón del menú tiene su propio color
	var palette := [
		[%PlayButton, Color("#43A047")], [%CreateButton, Color("#FB8C00")],
		[%StatsButton, Color("#8E24AA")], [%OptionsButton, Color("#00897B")],
		[%ExitButton, Color("#E53935")],
	]
	for pair in palette:
		UIFX.paint_button(pair[0] as Button, pair[1])

	%PlayButton.pressed.connect(_go_to.bind(SCENE_PLAY))
	%CreateButton.pressed.connect(_go_to.bind(SCENE_EDITOR))
	%StatsButton.pressed.connect(_go_to.bind(SCENE_STATS))
	%OptionsButton.pressed.connect(_go_to.bind(SCENE_OPTIONS))
	%ExitButton.pressed.connect(get_tree().quit)

	# Teclado/mando: el primer botón arranca enfocado
	%PlayButton.grab_focus()

	# Entrada animada: el título aparece y los botones entran uno tras otro
	UIFX.fade_in($CenterContainer/Menu/SubtitleLabel, 0.6, 0.3)
	UIFX.stagger_in(buttons_box.get_children(), 0.08, 0.35)


func _setup_button(b: Button) -> void:
	UIFX.setup_button(b, true)  # crece, gira un poco y le cruza un brillo al pasar el cursor
	b.pressed.connect(func(): Audio.play_sfx("click"))


## El título crece y se encoge muy despacio, como si respirara.
func _breathe(node: Control) -> void:
	await get_tree().create_timer(1.0).timeout  # espera a que termine la entrada
	if not is_instance_valid(node):
		return
	node.pivot_offset = node.size / 2.0
	var t := create_tween().set_loops()
	t.tween_property(node, "scale", Vector2(1.025, 1.025), 2.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(node, "scale", Vector2.ONE, 2.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _animate(b: Button, target: Vector2) -> void:
	if b.has_meta("tween"):
		var old: Tween = b.get_meta("tween")
		if old and old.is_valid():
			old.kill()
	var t := create_tween()
	t.tween_property(b, "scale", target, 0.12) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	b.set_meta("tween", t)


func _go_to(path: String) -> void:
	if ResourceLoader.exists(path):
		UIFX.change_scene(get_tree(), path)
	else:
		print("La escena todavía no existe: ", path)
