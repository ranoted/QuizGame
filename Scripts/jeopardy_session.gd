class_name JeopardySession
extends RefCounted
## Estado único de una partida de Jeopardy en Modo Presentador.
## La consola (ventana del anfitrión) lo modifica y la pantalla pública lo lee:
## ambas escuchan la señal `changed` y se redibujan al instante.

signal changed
signal key_forwarded(event: InputEventKey)  # teclas pulsadas en la ventana pública
signal answered(correct: bool)              # se calificó una respuesta (para el sonido)
signal timed_out                            # se acabó el tiempo de la pista
signal clue_opened(is_double: bool)         # se abrió una pista

const DIFFICULTY_RANK := {"facil": 0, "media": 1, "dificil": 2, "experto": 3}
const LETTERS := "ABCD"

var categories: Array = []   # [{"name", "cells": [{"question", "value", "used", "double"}]}]
var team_names: Array = []
var scores: Array = []
var picker: int = 0          # equipo que elige la casilla
var remaining: int = 0       # casillas con pregunta que faltan por jugar
var total_cells: int = 0
var finished: bool = false
var paused: bool = false
var clue: Dictionary = {}    # pista abierta (vacío = se ve el tablero)


func setup() -> void:
	team_names = JeopardyConfig.team_names.duplicate()
	scores.resize(team_names.size())
	scores.fill(0)
	picker = 0
	finished = false
	paused = false
	clue = {}
	_build_board()


func has_clue() -> bool:
	return not clue.is_empty()


func team_count() -> int:
	return team_names.size()


func team_name(t: int) -> String:
	if t >= 0 and t < team_names.size():
		return str(team_names[t])
	return "Equipo %d" % (t + 1)


# ---------- Tablero ----------

func _build_board() -> void:
	categories.clear()
	remaining = 0
	var all := QuestionLoader.load_all()
	var rows := JeopardyConfig.rows

	for topic in JeopardyConfig.topics:
		var pool: Array = []
		for q in all:
			if str(q.get("topic", "")) == topic and str(q.get("type", "")) == "multiple_choice":
				pool.append(q)

		# De más fácil a más difícil (dentro de cada nivel, al azar)
		pool.shuffle()
		pool.sort_custom(func(a, b): return _rank(a) < _rank(b))

		var picks := _pick_spread(pool, rows)
		var cells: Array = []
		for r in rows:
			var question = picks[r]
			cells.append({"question": question, "value": 100 * (r + 1), "used": question == null, "double": false})
			if question != null:
				remaining += 1
		categories.append({"name": str(topic), "cells": cells})

	total_cells = remaining
	if JeopardyConfig.daily_double:
		_place_double()


func _rank(q: Dictionary) -> int:
	return int(DIFFICULTY_RANK.get(str(q.get("difficulty", "media")), 1))


## Una pregunta por fila, repartidas de fácil a difícil. Si faltan preguntas, las filas de abajo quedan vacías.
func _pick_spread(pool: Array, rows: int) -> Array:
	var result: Array = []
	var n := pool.size()
	for r in rows:
		if n == 0 or r >= n:
			result.append(null)
		elif n <= rows:
			result.append(pool[r])
		else:
			result.append(pool[roundi(float(r) * float(n - 1) / float(maxi(rows - 1, 1)))])
	return result


## Una casilla secreta (que no sea de la primera fila) vale el doble.
func _place_double() -> void:
	var candidates: Array = []
	for c in categories.size():
		var cells: Array = categories[c]["cells"]
		for r in range(1, cells.size()):
			if cells[r]["question"] != null:
				candidates.append(Vector2i(c, r))
	if candidates.is_empty():
		return
	var pick: Vector2i = candidates[randi() % candidates.size()]
	categories[pick.x]["cells"][pick.y]["double"] = true


func cell_at(c: int, r: int) -> Dictionary:
	return categories[c]["cells"][r]


# ---------- La pista ----------

func open_clue(c: int, r: int) -> bool:
	if finished or paused or has_clue():
		return false
	if c < 0 or c >= categories.size() or r < 0 or r >= (categories[c]["cells"] as Array).size():
		return false
	var cell := cell_at(c, r)
	if bool(cell["used"]) or cell["question"] == null:
		return false

	var q: Dictionary = cell["question"]
	var is_double: bool = bool(cell["double"])
	var original: Array = q.get("options", [])
	var correct_text := str(original[int(q.get("correct", 0))])
	var options: Array = original.duplicate()
	options.shuffle()

	clue = {
		"c": c, "r": r, "value": int(cell["value"]) * (2 if is_double else 1), "double": is_double,
		"team": -1, "failed": [], "winner": -1, "revealed": false,
		"time_total": float(JeopardyConfig.seconds), "time_left": float(JeopardyConfig.seconds),
		"running": JeopardyConfig.seconds > 0,
		"question": q, "options": options, "correct_text": correct_text,
		"status": "Elige qué equipo responde", "status_kind": "info",
	}
	changed.emit()
	clue_opened.emit(is_double)
	return true


func clue_block_reason() -> String:
	if finished:
		return "La partida ya terminó."
	if paused:
		return "El juego está en pausa."
	if not has_clue():
		return "No hay ninguna pista abierta."
	if bool(clue["revealed"]):
		return "La pista ya se resolvió."
	return ""


## El anfitrión indica qué equipo va a responder.
func select_team(t: int) -> bool:
	if clue_block_reason() != "" or t < 0 or t >= team_count():
		return false
	if (clue["failed"] as Array).has(t):
		return false
	clue["team"] = t
	clue["running"] = false  # el reloj se detiene mientras el equipo responde
	clue["status"] = "Responde %s. ¿Acertó?" % team_name(t)
	clue["status_kind"] = "team"
	changed.emit()
	return true


func judge(correct: bool) -> bool:
	if clue_block_reason() != "":
		return false
	var t := int(clue["team"])
	if t < 0:
		return false
	var value := int(clue["value"])

	if correct:
		scores[t] += value
		clue["winner"] = t
		picker = t  # quien acierta elige la siguiente casilla
		_reveal("¡Correcto! +%d para %s" % [value, team_name(t)], "ok")
	else:
		if JeopardyConfig.penalty:
			scores[t] -= value
		(clue["failed"] as Array).append(t)
		clue["team"] = -1
		# Verificar si hay rebote a otro equipo
		var can_rebound := JeopardyConfig.team_rebound and (clue["failed"] as Array).size() < team_count()
		if can_rebound:
			var text := "Incorrecto"
			if JeopardyConfig.penalty:
				text += " (−%d)" % value
			clue["status"] = text + ". Pueden responder los demás equipos."
			clue["status_kind"] = "bad"
			if JeopardyConfig.seconds > 0:
				clue["time_left"] = clue["time_total"]  # el siguiente equipo tiene el tiempo completo
				clue["running"] = true
		else:
			_reveal("Nadie acertó." if JeopardyConfig.team_rebound else "Incorrecto. La respuesta era: " + str(clue["correct_text"]), "bad")

	answered.emit(correct)
	changed.emit()
	return true


## Muestra la respuesta sin dar puntos.
func reveal_manual() -> bool:
	if clue_block_reason() != "":
		return false
	clue["team"] = -1
	_reveal("Esta era la respuesta.", "info")
	changed.emit()
	return true


func _reveal(status_text: String, kind: String) -> void:
	clue["revealed"] = true
	clue["running"] = false
	clue["status"] = status_text
	clue["status_kind"] = kind


## El equipo en turno elige una opción (0-3). Juzga automáticamente.
func submit_answer(option_index: int) -> bool:
	if clue_block_reason() != "":
		return false
	if option_index < 0 or option_index >= (clue["options"] as Array).size():
		return false
	if (clue["options"] as Array).is_empty():
		return false

	var t := int(clue["team"])
	if t < 0:
		return false  # no hay equipo seleccionado

	var is_correct: bool = str(clue["options"][option_index]) == str(clue["correct_text"])
	var value := int(clue["value"])

	if is_correct:
		scores[t] += value
		clue["winner"] = t
		picker = t  # quien acierta elige la siguiente casilla
		_reveal("¡Correcto! +%d para %s" % [value, team_name(t)], "ok")
	else:
		if JeopardyConfig.penalty:
			scores[t] -= value
		(clue["failed"] as Array).append(t)
		clue["team"] = -1
		# Verificar si hay rebote a otro equipo
		var can_rebound := JeopardyConfig.team_rebound and (clue["failed"] as Array).size() < team_count()
		if can_rebound:
			var text := "Incorrecto"
			if JeopardyConfig.penalty:
				text += " (−%d)" % value
			clue["status"] = text + ". Pueden responder los demás equipos."
			clue["status_kind"] = "bad"
			if JeopardyConfig.seconds > 0:
				clue["time_left"] = clue["time_total"]
				clue["running"] = true
		else:
			_reveal("Nadie acertó." if JeopardyConfig.team_rebound else "Incorrecto. La respuesta era: " + str(clue["correct_text"]), "bad")

	answered.emit(is_correct)
	changed.emit()
	return true


## La consola lo llama en cada cuadro.
func tick(delta: float) -> void:
	if not has_clue() or finished or paused:
		return
	if not bool(clue["running"]) or bool(clue["revealed"]):
		return
	clue["time_left"] = maxf(float(clue["time_left"]) - delta, 0.0)
	if float(clue["time_left"]) <= 0.0:
		clue["team"] = -1
		_reveal("¡Se acabó el tiempo!", "bad")
		timed_out.emit()
		changed.emit()


## Cierra la pista resuelta y vuelve al tablero.
func close_clue() -> bool:
	if not has_clue() or not bool(clue["revealed"]) or finished:
		return false
	var winner := int(clue["winner"])
	cell_at(int(clue["c"]), int(clue["r"]))["used"] = true
	remaining -= 1
	clue = {}

	# Elige la casilla quien acertó; si nadie acertó, el turno pasa al siguiente equipo
	if winner >= 0:
		picker = winner
	else:
		picker = (picker + 1) % team_count()

	if remaining <= 0:
		finished = true
	changed.emit()
	return true


# ---------- Marcador y estado ----------

func adjust_score(t: int, delta: int) -> void:
	if t < 0 or t >= scores.size():
		return
	scores[t] += delta
	changed.emit()


func set_picker(t: int) -> void:
	if t < 0 or t >= team_count() or finished:
		return
	picker = t
	changed.emit()


func toggle_pause() -> void:
	paused = not paused
	changed.emit()


func finish() -> void:
	if finished:
		return
	clue = {}
	finished = true
	changed.emit()


# ---------- Resultados ----------

## Equipos de mayor a menor puntaje; los empatados comparten posición.
func ranking() -> Array:
	var order: Array = range(scores.size())
	order.sort_custom(func(a, b): return int(scores[a]) > int(scores[b]))

	var result: Array = []
	var rank := 0
	var last_score := -999999
	for pos in order.size():
		var t: int = order[pos]
		var s := int(scores[t])
		if s != last_score:
			rank = pos + 1
			last_score = s
		result.append({"team": t, "name": team_name(t), "score": s, "rank": rank})
	return result


func winner_text() -> String:
	var r := ranking()
	if r.is_empty():
		return ""
	var top: int = int(r[0]["score"])
	var winners: Array = []
	for e in r:
		if int(e["score"]) == top:
			winners.append(str(e["name"]))
	if winners.size() == 1:
		return "¡Ganó %s!" % winners[0]
	var head: Array = winners.slice(0, winners.size() - 1)
	return "¡Empate entre %s y %s!" % [", ".join(head), str(winners[winners.size() - 1])]


## Datos de la partida en el formato que espera StatsManager.record_game().
func stats_record() -> Dictionary:
	var teams: Array = []
	for t in team_count():
		teams.append({"name": team_name(t), "score": int(scores[t])})
	return {
		"mode": "teams",
		"total": total_cells - remaining,
		"topics": JeopardyConfig.topics.duplicate(),
		"teams": teams,
		"lifelines": 0,
	}
