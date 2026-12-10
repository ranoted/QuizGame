class_name PresenterSession
extends RefCounted
## Estado único de una partida en Modo Presentador (individual o por equipos).
## La consola (ventana del presentador) lo modifica y la pantalla pública lo lee:
## ambas escuchan la señal `changed` y se redibujan al instante.
##
## Cuando un equipo dice su respuesta, el presentador la elige en la consola
## (`submit_answer`) y el juego aplica las mismas reglas que en "Jugar": acierto,
## error, rebote al siguiente equipo, cronómetro, comodines y estadísticas.
##
## El marcador no es un número suelto: se calcula a partir de quién acertó cada
## pregunta más los ajustes manuales. Así, si el presentador retrocede o deshace
## una respuesta, el marcador se corrige solo.

signal changed
signal key_forwarded(event: InputEventKey)  # teclas pulsadas en la ventana pública
signal answered(correct: bool)              # se registró una respuesta (para el sonido)
signal timed_out                            # se acabó el tiempo

const LIFELINES := ["fifty", "time", "call", "public"]
const LIFELINE_NAMES := {"fifty": "50/50", "time": "+15 s", "call": "Llamada", "public": "Público"}
const CALL_SECONDS := 30
const EXTRA_TIME := 15.0

var questions: Array = []        # copias de las preguntas (se pueden editar sin tocar la biblioteca)
var team_names: Array = []       # un solo nombre = partida individual
var individual: bool = false
var index: int = 0               # pregunta actual
var answer_revealed: bool = false
var paused: bool = false
var awards: Dictionary = {}      # puntos dados a mano: pregunta -> equipo
var adjustments: Array = []      # ajustes manuales de puntos por equipo
var finished: bool = false       # la partida terminó y se muestran los resultados

# Turnos y respuestas
var turn_team: int = 0
var attempts: Dictionary = {}    # pregunta -> [{"team", "option", "correct", "seconds"}]
var closed: Dictionary = {}      # pregunta -> true cuando ya quedó resuelta
var question_start_msec: int = 0

# Cronómetro (solo si la partida tiene tiempo por pregunta)
var time_total: float = 0.0
var time_left: float = 0.0

# Comodines
var lifelines_enabled: Dictionary = {}  # id -> habilitado por el presentador
var lifelines_used: Array = []          # por equipo: {id: índice de la pregunta donde lo usó}
var effects: Dictionary = {}            # pregunta -> {"fifty": [...], "public": [...], "friend": {...}}
var call_end_msec: int = 0              # 0 = no hay llamada en curso
var call_team: int = -1


func setup(source_questions: Array, names: Array) -> void:
	questions.clear()
	for q in source_questions:
		questions.append(_prepare(q))

	team_names = names.duplicate()
	individual = team_names.size() < 2
	adjustments.resize(team_names.size())
	adjustments.fill(0)

	index = 0
	answer_revealed = false
	paused = false
	finished = false
	awards.clear()
	attempts.clear()
	closed.clear()

	# Comodines: el modo elegido en la configuración solo decide cuáles empiezan habilitados.
	# El presentador puede cambiarlo en cualquier momento desde la consola.
	lifelines_enabled = {"fifty": false, "time": false, "call": false, "public": false}
	match GameSession.lifelines_mode:
		1:
			lifelines_enabled["fifty"] = true
			lifelines_enabled["time"] = true
		2:
			for id in LIFELINES:
				lifelines_enabled[id] = true
	lifelines_used.clear()
	for t in team_names.size():
		lifelines_used.append({})
	effects.clear()
	call_end_msec = 0
	call_team = -1

	_begin_question()


## Copia la pregunta y mezcla las opciones A/B/C/D una sola vez, de modo que
## lo que ve el presentador es exactamente lo que ve el público.
func _prepare(src: Dictionary) -> Dictionary:
	var q: Dictionary = src.duplicate(true)
	if str(q.get("type", "")) != "true_false":
		var options: Array = q.get("options", [])
		var order: Array = range(options.size())
		order.shuffle()
		var shuffled: Array = []
		for i in order:
			shuffled.append(options[i])
		q["correct"] = order.find(int(q.get("correct", 0)))
		q["options"] = shuffled
	return q


## Sustituye una pregunta de esta partida (por ejemplo, tras editarla).
func update_question(i: int, data: Dictionary) -> void:
	if i < 0 or i >= questions.size():
		return
	questions[i] = data
	effects.erase(i)  # los efectos de comodines dependían de las opciones anteriores

	# Las respuestas ya dadas se vuelven a calificar con la nueva correcta
	var new_correct: int = int(data.get("correct", 0))
	for a in attempts.get(i, []):
		a["correct"] = int(a["option"]) == new_correct
	changed.emit()


func current() -> Dictionary:
	return questions[index]


func team_count() -> int:
	return team_names.size()


func team_name(t: int) -> String:
	if t >= 0 and t < team_names.size():
		return str(team_names[t])
	return "Equipo %d" % (t + 1)


# ---------- Navegación ----------

func next() -> void:
	go_to(index + 1)


func previous() -> void:
	go_to(index - 1)


func go_to(i: int) -> void:
	var target := clampi(i, 0, questions.size() - 1)
	if target == index:
		return
	index = target
	answer_revealed = closed.has(index)  # una pregunta ya resuelta vuelve a mostrar su respuesta
	_begin_question()
	changed.emit()


## Prepara el turno y el cronómetro al entrar en una pregunta.
func _begin_question() -> void:
	call_end_msec = 0
	call_team = -1
	question_start_msec = Time.get_ticks_msec()

	var n := team_count()
	turn_team = 0
	if n > 0:
		# Empieza el equipo que toca por rotación; si ya hubo intentos, el siguiente que no haya jugado
		var tried := _tried_teams(index)
		for k in n:
			var t: int = (index + k) % n
			if not tried.has(t):
				turn_team = t
				break
	_reset_timer()


# ---------- Estado de la pantalla pública ----------

func toggle_reveal() -> void:
	answer_revealed = not answer_revealed
	changed.emit()


func toggle_pause() -> void:
	paused = not paused
	changed.emit()


# ---------- Turnos ----------

func set_turn(team: int) -> void:
	if team < 0 or team >= team_count() or closed.has(index):
		return
	turn_team = team
	changed.emit()


func _tried_teams(q_index: int) -> Array:
	var result: Array = []
	for a in attempts.get(q_index, []):
		if not result.has(int(a["team"])):
			result.append(int(a["team"]))
	return result


## Siguiente equipo, en orden, que todavía no ha respondido esta pregunta (-1 si no queda ninguno).
func _next_untried_team() -> int:
	var tried := _tried_teams(index)
	var n := team_count()
	for k in range(1, n):
		var t: int = (turn_team + k) % n
		if not tried.has(t):
			return t
	return -1


## "Turno de X · Jugador N" o "Rebote para X". Vacío en partidas individuales.
func turn_text() -> String:
	if individual or closed.has(index):
		return ""
	var n := team_count()
	var tried := _tried_teams(index)
	if tried.is_empty():
		var player := floori(float(index) / float(n)) % maxi(GameSession.players_per_team, 1) + 1
		return "Turno de %s · Jugador %d" % [team_name(turn_team), player]
	return "Rebote para %s" % team_name(turn_team)


## Línea de estado de la pregunta actual: el turno, o el resultado si ya quedó resuelta.
func status_text() -> String:
	if closed.has(index):
		var scorer := scorer_of(index)
		if individual:
			return ("¡Correcto!  +%d puntos" % points_for_question(index)) if scorer >= 0 else "Incorrecto"
		if scorer >= 0:
			return "¡Correcto!  +%d para %s" % [points_for_question(index), team_name(scorer)]
		return "Nadie acertó"
	return turn_text()


# ---------- Responder ----------

func answer_block_reason() -> String:
	if finished:
		return "La partida ya terminó."
	if paused:
		return "El juego está en pausa."
	if call_active():
		return "Hay una llamada en curso."
	if closed.has(index):
		return "Esta pregunta ya está resuelta. Usa «Deshacer» para corregir."
	return ""


## El presentador elige la opción que dijo el equipo en turno.
func submit_answer(option: int) -> bool:
	if answer_block_reason() != "":
		return false
	var q := current()
	var options: Array = q.get("options", [])
	if option < 0 or option >= options.size():
		return false
	if (effects_of(index).get("fifty", []) as Array).has(option):
		return false  # opción eliminada con el 50/50

	var is_correct: bool = option == int(q.get("correct", 0))
	_add_attempt(turn_team, option, is_correct)

	if is_correct:
		closed[index] = true
		answer_revealed = true
	else:
		_after_wrong()

	answered.emit(is_correct)
	changed.emit()
	return true


## Se acabó el tiempo del equipo en turno: cuenta como respuesta incorrecta.
func _timeout() -> void:
	_add_attempt(turn_team, -1, false)
	_after_wrong()
	timed_out.emit()
	changed.emit()


func _after_wrong() -> void:
	var next_team := -1
	if GameSession.pass_to_next_team and not individual:
		next_team = _next_untried_team()

	if next_team != -1:
		turn_team = next_team          # rebote: la pregunta sigue abierta para otro equipo
		question_start_msec = Time.get_ticks_msec()
		_reset_timer()
	else:
		closed[index] = true
		answer_revealed = true


func _add_attempt(team: int, option: int, is_correct: bool) -> void:
	var list: Array = attempts.get(index, [])
	list.append({
		"team": team,
		"option": option,
		"correct": is_correct,
		"seconds": (Time.get_ticks_msec() - question_start_msec) / 1000.0,
	})
	attempts[index] = list


func attempts_of(q_index: int) -> Array:
	return attempts.get(q_index, [])


func is_closed(q_index: int) -> bool:
	return closed.has(q_index)


## Quita la última respuesta de la pregunta actual (por si el presentador se equivocó).
func undo_last_attempt() -> bool:
	var list: Array = attempts.get(index, [])
	if list.is_empty():
		return false
	var removed: Dictionary = list.pop_back()
	attempts[index] = list
	closed.erase(index)
	answer_revealed = false
	turn_team = int(removed["team"])
	question_start_msec = Time.get_ticks_msec()
	_reset_timer()
	changed.emit()
	return true


# ---------- Cronómetro ----------

func has_timer() -> bool:
	return GameSession.time_per_question > 0


func _reset_timer() -> void:
	time_total = float(GameSession.time_per_question)
	time_left = time_total


## La consola lo llama en cada cuadro. El tiempo se detiene en pausa, durante una
## llamada, con la respuesta revelada o cuando la pregunta ya está resuelta.
func tick(delta: float) -> void:
	if not has_timer() or finished or paused or call_active():
		return
	if closed.has(index) or answer_revealed:
		return
	time_left = maxf(time_left - delta, 0.0)
	if time_left <= 0.0:
		_timeout()


# ---------- Puntos ----------

## Marca (o desmarca) a mano qué equipo acertó la pregunta `q_index`.
func set_award(q_index: int, team: int) -> void:
	if int(awards.get(q_index, -1)) == team:
		awards.erase(q_index)
	else:
		awards[q_index] = team
	changed.emit()


func award_of(q_index: int) -> int:
	return int(awards.get(q_index, -1))


func adjust(team: int, delta: int) -> void:
	if team < 0 or team >= adjustments.size():
		return
	adjustments[team] = int(adjustments[team]) + delta
	changed.emit()


## ¿Sumó puntos este equipo en esa pregunta? (acierto registrado o punto dado a mano)
func team_scored(q_index: int, team: int) -> bool:
	if int(awards.get(q_index, -1)) == team:
		return true
	for a in attempts.get(q_index, []):
		if int(a["team"]) == team and bool(a["correct"]):
			return true
	return false


## Puntos que vale acertar esa pregunta (según su dificultad).
func points_for_question(q_index: int) -> int:
	return GameSession.points_for(str(questions[q_index].get("difficulty", "")))


## Primer equipo que sumó puntos en esa pregunta (-1 si ninguno).
func scorer_of(q_index: int) -> int:
	for t in team_count():
		if team_scored(q_index, t):
			return t
	return -1


func score(team: int) -> int:
	var total: int = int(adjustments[team])
	for q_index in questions.size():
		if team_scored(q_index, team):
			total += points_for_question(q_index)
	return total


# ---------- Comodines ----------

## "disabled" (lo apagó el presentador), "used" (ya lo gastó el equipo) o "available".
func lifeline_state(team: int, id: String) -> String:
	if not bool(lifelines_enabled.get(id, false)):
		return "disabled"
	if (lifelines_used[team] as Dictionary).has(id):
		return "used"
	return "available"


func any_lifeline_enabled() -> bool:
	for id in LIFELINES:
		if bool(lifelines_enabled.get(id, false)):
			return true
	return false


func all_lifelines_enabled() -> bool:
	for id in LIFELINES:
		if not bool(lifelines_enabled.get(id, false)):
			return false
	return true


func set_lifeline_enabled(id: String, enabled: bool) -> void:
	lifelines_enabled[id] = enabled
	changed.emit()


func set_all_lifelines_enabled(enabled: bool) -> void:
	for id in LIFELINES:
		lifelines_enabled[id] = enabled
	changed.emit()


func effects_of(q_index: int) -> Dictionary:
	return effects.get(q_index, {})


## Motivo por el que un comodín no se puede usar ahora ("" si se puede).
func lifeline_block_reason(team: int, id: String) -> String:
	match lifeline_state(team, id):
		"disabled":
			return "Ese comodín está deshabilitado."
		"used":
			return "Ese equipo ya usó este comodín."
	if closed.has(index):
		return "La pregunta ya está resuelta."

	var fx := effects_of(index)
	var q := current()
	match id:
		"fifty":
			if str(q.get("type", "")) != "multiple_choice":
				return "El 50/50 solo sirve en opción múltiple."
			if fx.has("fifty"):
				return "El 50/50 ya se usó en esta pregunta."
		"time":
			if not has_timer():
				return "Esta partida no tiene cronómetro."
		"public":
			if fx.has("public"):
				return "El público ya votó en esta pregunta."
		"call":
			if call_active():
				return "Ya hay una llamada en curso."
	return ""


## Usa un comodín para un equipo en la pregunta actual. Devuelve false si no se pudo.
func use_lifeline(team: int, id: String) -> bool:
	if lifeline_block_reason(team, id) != "":
		return false

	(lifelines_used[team] as Dictionary)[id] = index
	var fx: Dictionary = effects_of(index).duplicate()

	match id:
		"fifty":
			fx["fifty"] = _make_fifty()
		"time":
			time_total += EXTRA_TIME
			time_left += EXTRA_TIME
		"public":
			fx["public"] = _make_public(fx.get("fifty", []))
		"call":
			if GameSession.call_mode == "pause":
				call_end_msec = Time.get_ticks_msec() + CALL_SECONDS * 1000
				call_team = team
			else:
				fx["friend"] = _make_friend(fx.get("fifty", []))

	effects[index] = fx
	changed.emit()
	return true


## Devuelve el comodín al equipo (y quita su efecto de la pregunta donde se usó).
func restore_lifeline(team: int, id: String) -> void:
	var used: Dictionary = lifelines_used[team]
	if not used.has(id):
		return
	var q_index: int = int(used[id])
	used.erase(id)

	var fx: Dictionary = effects_of(q_index).duplicate()
	match id:
		"fifty":
			fx.erase("fifty")
		"public":
			fx.erase("public")
		"call":
			fx.erase("friend")
			if call_team == team:
				call_end_msec = 0
				call_team = -1
	effects[q_index] = fx
	changed.emit()


func call_active() -> bool:
	return call_end_msec > Time.get_ticks_msec()


func call_seconds_left() -> int:
	if call_end_msec == 0:
		return 0
	return maxi(ceili((call_end_msec - Time.get_ticks_msec()) / 1000.0), 0)


func end_call() -> void:
	if call_end_msec == 0:
		return
	call_end_msec = 0
	call_team = -1
	changed.emit()


## Dos opciones incorrectas que se eliminan.
func _make_fifty() -> Array:
	var q := current()
	var correct: int = int(q.get("correct", 0))
	var candidates: Array = []
	for i in (q.get("options", []) as Array).size():
		if i != correct:
			candidates.append(i)
	candidates.shuffle()
	return candidates.slice(0, 2)


## Porcentajes simulados del público (uno por opción). Más fiables en preguntas fáciles.
func _make_public(hidden: Array) -> Array:
	var q := current()
	var n: int = (q.get("options", []) as Array).size()
	var correct: int = int(q.get("correct", 0))

	var bases := {"facil": 0.72, "media": 0.58, "dificil": 0.42, "experto": 0.32}
	var base: float = float(bases.get(str(q.get("difficulty", "media")), 0.55))
	var p_correct := clampf(base + randf_range(-0.10, 0.10), 0.15, 0.92)

	var visible_idx: Array = []
	for i in n:
		if not hidden.has(i):
			visible_idx.append(i)

	var weights: Dictionary = {}
	var weights_total := 0.0
	for i in visible_idx:
		if i != correct:
			weights[i] = randf_range(0.2, 1.0)
			weights_total += float(weights[i])

	var percents: Array = []
	percents.resize(n)
	percents.fill(0)
	var sum := 0
	for i in visible_idx:
		var pct := roundi(p_correct * 100.0)
		if i != correct:
			pct = roundi((1.0 - p_correct) * 100.0 * float(weights[i]) / maxf(weights_total, 0.001))
		percents[i] = pct
		sum += pct
	percents[correct] = maxi(int(percents[correct]) + (100 - sum), 0)  # que sume 100
	return percents


## Amigo virtual: acierta con más probabilidad en preguntas fáciles que en difíciles.
func _make_friend(hidden: Array) -> Dictionary:
	var q := current()
	var n: int = (q.get("options", []) as Array).size()
	var correct: int = int(q.get("correct", 0))

	var chances := {"facil": 0.90, "media": 0.75, "dificil": 0.55, "experto": 0.40}
	var p_correct: float = float(chances.get(str(q.get("difficulty", "media")), 0.7))

	var wrong: Array = []
	for i in n:
		if i != correct and not hidden.has(i):
			wrong.append(i)

	var friend: int = correct
	if randf() > p_correct and not wrong.is_empty():
		friend = int(wrong[randi() % wrong.size()])

	var phrases := ["Estoy casi seguro de que es", "Me suena que es", "Yo diría que es", "Creo que es"]
	return {"index": friend, "phrase": str(phrases[randi() % phrases.size()])}


# ---------- Final de la partida ----------

func finish() -> void:
	finished = true
	changed.emit()


func resume() -> void:
	finished = false
	changed.emit()


## Equipos ordenados de mayor a menor puntaje. Los empatados comparten posición.
func ranking() -> Array:
	var order: Array = range(team_count())
	order.sort_custom(func(a, b): return score(a) > score(b))

	var result: Array = []
	var rank := 0
	var last_score := -999999
	for pos in order.size():
		var t: int = order[pos]
		var s := score(t)
		if s != last_score:
			rank = pos + 1
			last_score = s
		result.append({"team": t, "name": team_name(t), "score": s, "rank": rank})
	return result


func winner_text() -> String:
	if individual:
		return "Aciertos: %d de %d  ·  %d puntos" % [correct_count(), closed.size(), score(0)]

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
	return "¡Empate entre %s!" % _join_names(winners)


func _join_names(names: Array) -> String:
	if names.size() == 1:
		return str(names[0])
	var head: Array = names.slice(0, names.size() - 1)
	return ", ".join(head) + " y " + str(names[names.size() - 1])


# ---------- Estadísticas ----------

## Preguntas que el jugador individual acertó.
func correct_count() -> int:
	var n := 0
	for q_index in questions.size():
		if closed.has(q_index) and team_scored(q_index, 0):
			n += 1
	return n


func _best_streak() -> int:
	var best := 0
	var streak := 0
	for q_index in questions.size():
		if not closed.has(q_index):
			continue
		if team_scored(q_index, 0):
			streak += 1
			best = maxi(best, streak)
		else:
			streak = 0
	return best


## Datos de la partida en el formato que espera StatsManager.record_game().
func to_stats_record() -> Dictionary:
	var topics: Array = []
	for q in questions:
		var topic := str(q.get("topic", ""))
		if topic != "" and not topics.has(topic):
			topics.append(topic)

	var lifelines_total := 0
	for t in team_count():
		lifelines_total += (lifelines_used[t] as Dictionary).size()

	if not individual:
		var teams: Array = []
		for t in team_count():
			teams.append({"name": team_name(t), "score": score(t)})
		return {
			"mode": "teams",
			"total": questions.size(),
			"topics": topics,
			"teams": teams,
			"lifelines": lifelines_total,
		}

	# Partida individual: mismas estadísticas que en "Jugar"
	var topic_results: Dictionary = {}
	var time_sum := 0.0
	var timed := 0
	for q_index in questions.size():
		if not closed.has(q_index):
			continue
		var topic := str(questions[q_index].get("topic", "Sin tema"))
		var entry: Dictionary = topic_results.get(topic, {"answered": 0, "correct": 0})
		entry["answered"] = int(entry["answered"]) + 1
		if team_scored(q_index, 0):
			entry["correct"] = int(entry["correct"]) + 1
		topic_results[topic] = entry

		for a in attempts.get(q_index, []):
			if int(a["option"]) >= 0:
				time_sum += float(a["seconds"])
				timed += 1

	return {
		"mode": "single",
		"total": closed.size(),
		"correct": correct_count(),
		"best_streak": _best_streak(),
		"topics": topics,
		"topic_results": topic_results,
		"answer_time_total": time_sum,
		"timed_answers": timed,
		"lifelines": lifelines_total,
	}
