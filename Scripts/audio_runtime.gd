class_name AudioRuntime
extends Node
## Nodo interno de sonido. No se usa directamente: usa la clase Audio.
## Crea los buses "Music" y "SFX" si no existen y reproduce con un grupo de
## reproductores para que los efectos puedan sonar a la vez.

const SFX_POOL_SIZE := 6

var sounds: Dictionary = {}  # nombre -> ruta (lo rellena Audio)
var music: Dictionary = {}

var _music_player: AudioStreamPlayer
var _sfx_players: Array = []
var _streams: Dictionary = {}
var _current_music: String = ""
var _wanted_music: String = ""
var _is_ready: bool = false
var _pending_sfx: Array = []
var _fade_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_bus("Music")
	_ensure_bus("SFX")

	_music_player = AudioStreamPlayer.new()
	_music_player.bus = "Music"
	_music_player.finished.connect(_on_music_finished)
	add_child(_music_player)

	for i in SFX_POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_sfx_players.append(p)

	apply_volumes()
	_is_ready = true

	# Lo que se pidió antes de que el nodo estuviera listo
	for n in _pending_sfx:
		play_sfx(n)
	_pending_sfx.clear()
	if _wanted_music != "":
		play_music(_wanted_music)


func play_sfx(sound_name: String) -> void:
	if not _is_ready:
		if _pending_sfx.size() < 8:
			_pending_sfx.append(sound_name)
		return

	var stream := _get_stream(str(sounds.get(sound_name, "")))
	if stream == null:
		return

	for p in _sfx_players:
		if not p.playing:
			p.stream = stream
			p.play()
			return

	# Todos ocupados: reutiliza el primero
	_sfx_players[0].stream = stream
	_sfx_players[0].play()


func play_music(track: String) -> void:
	_wanted_music = track
	if not _is_ready:
		return

	if track == "":
		_current_music = ""
		_music_player.stop()
		return

	if track == _current_music and _music_player.playing:
		return

	var stream := _get_stream(str(music.get(track, "")))
	if stream == null:
		return

	_current_music = track
	_music_player.stream = stream
	_music_player.volume_db = -30.0
	_music_player.play()

	# Entrada suave de la música
	if _fade_tween and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.tween_property(_music_player, "volume_db", 0.0, 1.2)


func apply_volumes() -> void:
	_set_bus_volume("Music", GameSettings.music_volume)
	_set_bus_volume("SFX", GameSettings.sfx_volume)


func _on_music_finished() -> void:
	# Bucle de la música
	if _current_music != "":
		_music_player.play()


func _set_bus_volume(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	AudioServer.set_bus_mute(idx, linear <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))


func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return
	AudioServer.add_bus()
	var idx := AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, "Master")


func _get_stream(path: String) -> AudioStream:
	if path == "" or not ResourceLoader.exists(path):
		return null
	if not _streams.has(path):
		_streams[path] = load(path)
	return _streams[path]


# F11 alterna pantalla completa (útil para proyectar el juego)
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.keycode == KEY_F11:
		GameSettings.set_fullscreen(not GameSettings.fullscreen)
		GameSettings.save()
