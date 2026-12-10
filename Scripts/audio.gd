class_name Audio
extends RefCounted
## Fachada estática de sonido. Se usa así desde cualquier escena:
##   Audio.play_sfx("click")
##   Audio.play_music("menu")
## No necesita Autoload: crea un nodo AudioRuntime colgado de la raíz del árbol,
## de modo que la música sigue sonando al cambiar de escena.

const SOUNDS := {
	"click": "res://Assets/Sounds/click.wav",
	"hover": "res://Assets/Sounds/hover.wav",
	"correct": "res://Assets/Sounds/correct.wav",
	"wrong": "res://Assets/Sounds/wrong.wav",
	"tick": "res://Assets/Sounds/tick.wav",
	"timeup": "res://Assets/Sounds/timeup.wav",
	"victory": "res://Assets/Sounds/victory.wav",
}

const MUSIC := {
	"menu": "res://Assets/Music/menu.wav",
	"game": "res://Assets/Music/game.wav",
}

static var _runtime: AudioRuntime = null


static func play_sfx(sound_name: String) -> void:
	_get_runtime().play_sfx(sound_name)


static func play_music(track: String) -> void:
	_get_runtime().play_music(track)


static func stop_music() -> void:
	_get_runtime().play_music("")


## Reaplica los volúmenes guardados en GameSettings (llamar tras cambiarlos).
static func apply_volumes() -> void:
	if is_instance_valid(_runtime):
		_runtime.apply_volumes()


static func _get_runtime() -> AudioRuntime:
	if not is_instance_valid(_runtime):
		GameSettings.ensure_loaded()
		_runtime = AudioRuntime.new()
		_runtime.sounds = SOUNDS
		_runtime.music = MUSIC
		var tree := Engine.get_main_loop() as SceneTree
		tree.root.add_child.call_deferred(_runtime)
	return _runtime
