class_name GameSettings
extends RefCounted
## Ajustes del jugador, guardados en user://settings.cfg.
## Son variables estáticas, así que no hace falta registrar un Autoload.

const FILE := "user://settings.cfg"

# Fuentes opcionales: si existen estos archivos se usan automáticamente.
const FONT_MAIN := "res://Assets/Fonts/main.ttf"
const FONT_TITLE := "res://Assets/Fonts/title.ttf"

static var music_volume: float = 0.5   # 0.0 a 1.0
static var sfx_volume: float = 0.8     # 0.0 a 1.0
static var fullscreen: bool = false
static var show_explanations: bool = true
static var presenter_mode: bool = false  # modo presentador (pantalla grande)

static var _loaded: bool = false


## Lee el archivo de ajustes (solo la primera vez que se llama).
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true

	var cfg := ConfigFile.new()
	if cfg.load(FILE) == OK:
		music_volume = clampf(float(cfg.get_value("audio", "music_volume", music_volume)), 0.0, 1.0)
		sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", sfx_volume)), 0.0, 1.0)
		fullscreen = bool(cfg.get_value("display", "fullscreen", fullscreen))
		show_explanations = bool(cfg.get_value("game", "show_explanations", show_explanations))
		presenter_mode = bool(cfg.get_value("game", "presenter_mode", presenter_mode))

	if fullscreen:
		_apply_window()


static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("game", "show_explanations", show_explanations)
	cfg.set_value("game", "presenter_mode", presenter_mode)
	cfg.save(FILE)


static func set_fullscreen(value: bool) -> void:
	fullscreen = value
	_apply_window()


static func reset_defaults() -> void:
	music_volume = 0.5
	sfx_volume = 0.8
	show_explanations = true
	presenter_mode = false
	set_fullscreen(false)
	save()


static func _apply_window() -> void:
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


## Aplica las fuentes personalizadas si existen:
##   res://Assets/Fonts/main.ttf  -> fuente general del tema
##   res://Assets/Fonts/title.ttf -> fuente del título del menú
static func apply_fonts(theme: Theme, title_label: Label = null) -> void:
	if theme != null and ResourceLoader.exists(FONT_MAIN):
		theme.default_font = load(FONT_MAIN)
	if title_label != null and ResourceLoader.exists(FONT_TITLE):
		title_label.add_theme_font_override("font", load(FONT_TITLE))
