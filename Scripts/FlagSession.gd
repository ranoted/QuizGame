class_name FlagSession
extends RefCounted
## Estado compartido para el juego de banderas (modo normal y presentador).
## Señales: changed, answered, timed_out, question_changed, game_finished

signal changed
signal answered(is_correct: bool, points: int)
signal timed_out
signal question_changed(index: int)
signal game_finished(final_scores: Array)


var questions: Array = []
var current_index: int = -1
var scores: Array = []  # Un entero por equipo
var current_team: int = 0
var current_player: int = 1  # Jugador actual dentro del equipo (1-based)
var time_left: float = 0.0
var time_total: float = 0.0  # Tiempo total de la pregunta actual
var timer_active: bool = false
var question_state: String = "idle"  # "idle", "answering", "revealed", "finished"
var selected_option: int = -1
var answered_teams: Array = []  # Que equipos ya respondieron esta pregunta
var team_answered_correctly: Array = []  # Por equipo, si acerto la pregunta actual
# Orden de opciones mezclado por pregunta (para sincronizar consola y publico)
var display_orders: Array = []

# Pausa
var paused: bool = false
# Juego terminado
var finished: bool = false


func init_game(qs: Array, team_count: int) -> void:
	questions = qs.duplicate()
	if FlagConfig.randomize_order:
		questions.shuffle()
	questions.resize(min(FlagConfig.questions_per_game, questions.size()))

	# Generar orden mezclado para las opciones de cada pregunta
	display_orders.clear()
	for q in questions:
		var options: Array = q.get("options", [])
		var is_true_false: bool = str(q.get("type", "")) == "true_false"
		var order: Array = range(options.size())
		if not is_true_false:
			order.shuffle()
		display_orders.append(order)

	scores = []
	for i in range(team_count):
		scores.append(0)

	current_index = -1
	current_team = 0
	question_state = "idle"
	answered_teams = []
	team_answered_correctly = []
	finished = false
	emit_changed()


func start_next_question() -> bool:
	if current_index + 1 >= questions.size():
		question_state = "finished"
		finished = true
		emit_changed()
		emit_signal("game_finished", scores)
		return false

	current_index += 1
	time_total = float(FlagConfig.time_per_question)
	time_left = time_total
	question_state = "answering"
	selected_option = -1
	answered_teams = []
	team_answered_correctly = []
	for i in FlagConfig.team_names:
		team_answered_correctly.append(false)
	timer_active = true
	emit_changed()
	emit_signal("question_changed", current_index)
	return true


func submit_answer(option_index: int) -> void:
	if question_state != "answering":
		return
	if current_team in answered_teams:
		return

	var q = questions[current_index]
	var correct = (option_index == q.get("correct", 0))
	var points = FlagConfig.points_correct if correct else FlagConfig.points_incorrect

	answered_teams.append(current_team)
	team_answered_correctly[current_team] = correct
	scores[current_team] += points
	selected_option = option_index
	question_state = "revealed"
	timer_active = false

	emit_signal("answered", correct, points)
	emit_changed()


func reveal_answer() -> void:
	if question_state == "answering":
		question_state = "revealed"
		timer_active = false
		emit_changed()


func next_question() -> void:
	if question_state == "revealed" or question_state == "answering":
		# Avanzar al siguiente equipo o siguiente pregunta
		var next_team = current_team + 1
		if next_team >= FlagConfig.team_names.size():
			next_team = 0
			if not start_next_question():
				return
		current_team = next_team
		current_player = (current_player % FlagConfig.players_per_team) + 1
		question_state = "answering"
		time_total = float(FlagConfig.time_per_question)
		time_left = time_total
		selected_option = -1
		timer_active = true
		emit_changed()
		emit_signal("question_changed", current_index)


func skip_question() -> void:
	if not FlagConfig.allow_skip:
		return
	if question_state == "answering" or question_state == "revealed":
		var next_team = current_team + 1
		if next_team >= FlagConfig.team_names.size():
			next_team = 0
			if not start_next_question():
				return
		current_team = next_team
		current_player = (current_player % FlagConfig.players_per_team) + 1
		question_state = "answering"
		time_total = float(FlagConfig.time_per_question)
		time_left = time_total
		selected_option = -1
		timer_active = true
		emit_changed()
		emit_signal("question_changed", current_index)


func tick(delta: float) -> void:
	if paused:
		return
	if timer_active and time_left > 0.0:
		time_left -= delta
		if time_left <= 0.0:
			time_left = 0.0
			timer_active = false
			if question_state == "answering":
				question_state = "revealed"
				emit_signal("timed_out")
			emit_changed()


func get_current_question() -> Dictionary:
	if current_index >= 0 and current_index < questions.size():
		return questions[current_index]
	return {}


func get_current_team_name() -> String:
	if current_team < FlagConfig.team_names.size():
		return FlagConfig.team_names[current_team]
	return "Equipo %d" % (current_team + 1)


func get_progress_text() -> String:
	return "%d / %d" % [current_index + 1, questions.size()]


func emit_changed() -> void:
	emit_signal("changed")


func toggle_pause() -> void:
	paused = not paused
	emit_changed()


# Terminar la partida (para boton "Terminar" en consola)
func finish() -> void:
	finished = true
	question_state = "finished"
	emit_changed()
	emit_signal("game_finished", scores)


# ---------- Navegacion (para modo presentador) ----------

func next() -> void:
	# Usar start_next_question para que pueda terminar la partida
	start_next_question()


func previous() -> void:
	go_to(current_index - 1)


func go_to(i: int) -> void:
	var target := clampi(i, 0, questions.size() - 1)
	if target == current_index:
		return
	current_index = target
	question_state = "answering"
	time_total = float(FlagConfig.time_per_question)
	time_left = time_total
	selected_option = -1
	answered_teams = []
	team_answered_correctly = []
	for t in FlagConfig.team_names:
		team_answered_correctly.append(false)
	timer_active = true
	emit_changed()
	emit_signal("question_changed", current_index)


func toggle_reveal() -> void:
	if question_state == "answering":
		question_state = "revealed"
		timer_active = false
	elif question_state == "revealed":
		question_state = "answering"
		timer_active = true
	emit_changed()


# Deshacer ultima respuesta de la pregunta actual
func undo_last_attempt() -> bool:
	if current_index < 0 or current_index >= questions.size():
		return false
	if answered_teams.is_empty():
		return false
	var last_team: int = answered_teams.pop_back()
	team_answered_correctly[last_team] = false
	var q = questions[current_index]
	var correct = int(q.get("correct", 0))
	var points = FlagConfig.points_correct if team_answered_correctly[last_team] else FlagConfig.points_incorrect
	scores[last_team] -= points
	selected_option = -1
	if question_state == "revealed":
		question_state = "answering"
		timer_active = true
	emit_changed()
	return true
