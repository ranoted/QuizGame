class_name QuestionLoader
extends RefCounted
## Carga las preguntas oficiales (res://Data/Questions/*.json) y las del usuario
## (user://user_questions.json), y entrega listas filtradas por tema y barajadas.

const QUESTIONS_DIR := "res://Data/Questions/"
const USER_FILE := "user://user_questions.json"

static var _cache: Array = []


## Devuelve todas las preguntas válidas: oficiales + del usuario.
static func load_all(force_reload: bool = false) -> Array:
	if not _cache.is_empty() and not force_reload:
		return _cache

	var all: Array = load_official()

	# Una pregunta del usuario con el mismo id que una oficial es su versión editada:
	# reemplaza a la original. Las demás se añaden al final.
	var position_by_id: Dictionary = {}
	for i in all.size():
		position_by_id[str(all[i].get("id", ""))] = i

	for uq in load_user():
		var uid := str(uq.get("id", ""))
		if uid != "" and position_by_id.has(uid):
			all[int(position_by_id[uid])] = uq
		else:
			all.append(uq)

	_cache = all
	return all


## Solo las preguntas oficiales (res://Data/Questions/*.json), sin las versiones editadas.
static func load_official() -> Array:
	var all: Array = []
	var dir := DirAccess.open(QUESTIONS_DIR)
	if dir == null:
		push_error("No se pudo abrir la carpeta de preguntas: " + QUESTIONS_DIR)
		return all
	for file_name in dir.get_files():
		if file_name.ends_with(".json"):
			all.append_array(_load_file(QUESTIONS_DIR + file_name, "official"))
	return all


## Solo las preguntas creadas por el usuario (se lee siempre del archivo).
static func load_user() -> Array:
	if not FileAccess.file_exists(USER_FILE):
		return []
	return _load_file(USER_FILE, "user")


## Guarda la lista completa de preguntas del usuario. Devuelve false si falla.
static func save_user(questions: Array) -> bool:
	var file := FileAccess.open(USER_FILE, FileAccess.WRITE)
	if file == null:
		push_error("No se pudo escribir " + USER_FILE)
		return false
	file.store_string(JSON.stringify(questions, "  "))
	file.close()
	invalidate_cache()
	return true


## Fuerza a releer los archivos la próxima vez que se pidan preguntas.
static func invalidate_cache() -> void:
	_cache = []


## Lista de temas disponibles (sin repetir). Se ordenan sin distinguir
## mayúsculas ni acentos, para que "Éxodo" quede junto a "Daniel" y "Génesis".
static func get_topics() -> Array:
	var keyed: Array = []  # pares [clave de orden, tema]
	var seen: Array = []
	for q in load_all():
		var topic: String = q.get("topic", "")
		if topic != "" and not seen.has(topic):
			seen.append(topic)
			keyed.append([_sort_key(topic), topic])
	keyed.sort()

	var topics: Array = []
	for pair in keyed:
		topics.append(pair[1])
	return topics


## Devuelve hasta `count` preguntas barajadas.
## - topics: lista de temas; vacía = todos los temas.
## - count: cantidad máxima; 0 o menos = todas las disponibles.
## - difficulty: "facil", "media", "dificil", "experto" o "" para todas.
static func get_questions(topics: Array = [], count: int = 10, difficulty: String = "") -> Array:
	var pool: Array = []
	for q in load_all():
		if not topics.is_empty() and not topics.has(q.get("topic", "")):
			continue
		if difficulty != "" and q.get("difficulty", "") != difficulty:
			continue
		pool.append(q)

	pool.shuffle()
	if count > 0 and count < pool.size():
		pool = pool.slice(0, count)
	return pool


static func _load_file(path: String, source: String) -> Array:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("Archivo vacío o ilegible: " + path)
		return []

	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_ARRAY:
		push_error("Formato inválido (se esperaba una lista de preguntas): " + path)
		return []

	var valid: Array = []
	for q in parsed:
		if _is_valid(q):
			q["source"] = source
			valid.append(q)
		else:
			push_warning("Pregunta inválida en %s: %s" % [path, str(q)])
	return valid


static func _is_valid(q) -> bool:
	if typeof(q) != TYPE_DICTIONARY:
		return false
	if not q.has("question") or not q.has("options") or not q.has("correct"):
		return false
	if typeof(q["options"]) != TYPE_ARRAY or q["options"].size() < 2:
		return false
	var correct = q["correct"]
	if typeof(correct) != TYPE_INT and typeof(correct) != TYPE_FLOAT:
		return false
	return int(correct) >= 0 and int(correct) < q["options"].size()


static func _sort_key(text: String) -> String:
	var key := text.to_lower()
	for pair in [["á", "a"], ["é", "e"], ["í", "i"], ["ó", "o"], ["ú", "u"], ["ü", "u"], ["ñ", "n"]]:
		key = key.replace(pair[0], pair[1])
	return key
