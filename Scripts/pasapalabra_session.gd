class_name PasapalabraSession
extends RefCounted
## Estado único de una partida de Pasapalabra (Modo Normal y Presentador).
## Cada equipo tiene su propio rosco independiente.
## En modo presentador, la consola lo modifica y la pantalla pública lo lee.

signal changed
signal key_forwarded(event: InputEventKey)
signal answered(correct: bool)
signal timed_out
signal clue_opened
signal rosco_finished(winner: int)

const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ"

var categories: Array = []
var team_names: Array = []
var scores: Array = []
var current_player: int = 0
var roscas: Array = []              # Array de roscos, uno por equipo
var current_letter_indices: Array = []  # Índice actual por equipo
var passed_letters: Array = []      # Array de arrays de letras pasadas por equipo
var time_left_per_player: Array = []  # Tiempo restante por jugador
var time_total: float = 0.0
var running: bool = false
var finished: bool = false
var paused: bool = false
var teams_finished: Array = []      # Bool por equipo: true si terminó su rosco

func setup() -> void:
	team_names = PasapalabraConfig.team_names.duplicate()
	var n: int = team_names.size()
	scores.resize(n)
	scores.fill(0)
	current_player = 0
	finished = false
	paused = false
	teams_finished.resize(n)
	teams_finished.fill(false)
	passed_letters.clear()
	_build_all_roscas()
	time_total = float(PasapalabraConfig.time_per_rosco)
	time_left_per_player.resize(n)
	time_left_per_player.fill(time_total)
	running = PasapalabraConfig.time_per_rosco > 0

func _build_all_roscas() -> void:
	roscas.clear()
	current_letter_indices.clear()
	passed_letters.clear()

	var n_teams: int = team_names.size()
	for team_idx in n_teams:
		var rosco: Array = _build_single_rosco()
		roscas.append(rosco)
		current_letter_indices.append(0)
		passed_letters.append([])

	# Encontrar primera letra pendiente para el primer jugador
	_find_next_pending_for_player(0)

func _build_single_rosco() -> Array:
	var rosco: Array = []
	var all: Array = QuestionLoader.load_all()
	var pool: Array = []
	for q in all:
		if str(q.get("topic", "")) == "Pasapalabra" and str(q.get("type", "")) == "multiple_choice":
			pool.append(q)

	pool.shuffle()

	var by_letter: Dictionary = {}
	for q in pool:
		var question_text: String = str(q.get("question", ""))
		var letter: String = question_text.get_slice(":", 0).strip_edges().to_upper()
		if letter.length() == 1 and LETTERS.find(letter) >= 0:
			if not by_letter.has(letter):
				by_letter[letter] = q

	for letter in LETTERS:
		if by_letter.has(letter):
			var q: Dictionary = by_letter[letter]
			var original: Array = q.get("options", [])
			var correct_idx: int = int(q.get("correct", 0))
			var correct_text: String = str(original[correct_idx])
			var options: Array = original.duplicate()
			options.shuffle()
			rosco.append({
				"letter": letter,
				"question": q,
				"options": options,
				"correct_text": correct_text,
				"status": "pending",
				"answer": -1
			})
		else:
			# Letra sin pregunta: la marcamos como vacía
			rosco.append({
				"letter": letter,
				"question": null,
				"options": [],
				"correct_text": "",
				"status": "empty",
				"answer": -1
			})

	return rosco

func _find_next_pending_for_player(player_idx: int) -> void:
	var rosco: Array = roscas[player_idx]
	var idx: int = current_letter_indices[player_idx]
	for i in rosco.size():
		var check_idx: int = (idx + i) % rosco.size()
		if rosco[check_idx]["status"] == "pending":
			current_letter_indices[player_idx] = check_idx
			return
	# Este jugador terminó su rosco
	teams_finished[player_idx] = true
	_check_all_finished()

func _check_all_finished() -> void:
	var all_done: bool = true
	for done in teams_finished:
		if not done:
			all_done = false
			break
	if all_done:
		finished = true
		running = false
		rosco_finished.emit(_get_winner())

func _get_winner() -> int:
	var best: int = -1
	var best_score: int = -1
	for i in scores.size():
		if scores[i] > best_score:
			best_score = scores[i]
			best = i
	return best

func get_current_rosco() -> Array:
	if current_player >= 0 and current_player < roscas.size():
		return roscas[current_player]
	return []

func get_current_clue() -> Dictionary:
	var rosco: Array = get_current_rosco()
	var idx: int = current_letter_indices[current_player] if current_player < current_letter_indices.size() else 0
	if idx >= 0 and idx < rosco.size():
		return rosco[idx]
	return {}

func get_clue_for_player(player_idx: int) -> Dictionary:
	if player_idx >= 0 and player_idx < roscas.size():
		var rosco: Array = roscas[player_idx]
		var idx: int = current_letter_indices[player_idx]
		if idx >= 0 and idx < rosco.size():
			return rosco[idx]
	return {}

func get_rosco_status(player_idx: int) -> Array:
	if player_idx >= 0 and player_idx < roscas.size():
		var result: Array = []
		for r in roscas[player_idx]:
			result.append(str(r["status"]))
		return result
	return []

func get_current_letter_index() -> int:
	return current_letter_indices[current_player] if current_player < current_letter_indices.size() else 0

func has_pending() -> bool:
	var rosco: Array = get_current_rosco()
	for r in rosco:
		if r["status"] == "pending":
			return true
	return false

func team_count() -> int:
	return team_names.size()

func team_name(t: int) -> String:
	if t >= 0 and t < team_names.size():
		return str(team_names[t])
	return "Jugador %d" % (t + 1)

func is_team_finished(team_idx: int) -> bool:
	return team_idx >= 0 and team_idx < teams_finished.size() and teams_finished[team_idx]

func select_answer(option_index: int) -> bool:
	if finished or paused:
		return false
	var clue: Dictionary = get_current_clue()
	if clue.is_empty() or clue["status"] != "pending":
		return false
	if option_index < 0 or option_index >= (clue["options"] as Array).size():
		return false

	running = false
	var is_correct: bool = str(clue["options"][option_index]) == str(clue["correct_text"])
	clue["answer"] = option_index

	if is_correct:
		scores[current_player] += 1
		clue["status"] = "correct"
		Audio.play_sfx("correct")
		# Si acierta, buscar la siguiente letra pendiente DEL MISMO JUGADOR
		_find_next_pending_for_player(current_player)
		# NO cambiar de jugador - sigue el mismo
		if PasapalabraConfig.time_per_rosco == 0:
			running = false
		else:
			running = true
	else:
		if PasapalabraConfig.penalty:
			scores[current_player] -= 1
		clue["status"] = "incorrect"
		Audio.play_sfx("wrong")
		# Si falla, pasa al siguiente jugador
		_next_turn()

	answered.emit(is_correct)
	changed.emit()
	return true


func judge_answer(is_correct: bool) -> bool:
	if finished or paused:
		return false
	var clue: Dictionary = get_current_clue()
	if clue.is_empty() or clue["status"] != "pending":
		return false

	running = false
	clue["answer"] = -1

	if is_correct:
		scores[current_player] += 1
		clue["status"] = "correct"
		Audio.play_sfx("correct")
		# Si acierta, buscar la siguiente letra pendiente DEL MISMO JUGADOR
		_find_next_pending_for_player(current_player)
		# NO cambiar de jugador - sigue el mismo
		if PasapalabraConfig.time_per_rosco == 0:
			running = false
		else:
			running = true
	else:
		if PasapalabraConfig.penalty:
			scores[current_player] -= 1
		clue["status"] = "incorrect"
		Audio.play_sfx("wrong")
		# Si falla, pasa al siguiente jugador
		_next_turn()

	answered.emit(is_correct)
	changed.emit()
	return true

func pass_letter() -> bool:
	if finished or paused:
		return false
	if not PasapalabraConfig.allow_pass:
		return false
	var clue: Dictionary = get_current_clue()
	if clue.is_empty() or clue["status"] != "pending":
		return false

	clue["status"] = "passed"
	passed_letters[current_player].append(current_letter_indices[current_player])
	Audio.play_sfx("click")
	_next_turn()
	changed.emit()
	return true

func _next_turn() -> void:
	# Cambiar de jugador
	var n: int = team_count()
	current_player = (current_player + 1) % n

	# Saltar jugadores que ya terminaron
	var attempts: int = 0
	while teams_finished[current_player] and attempts < n:
		current_player = (current_player + 1) % n
		attempts += 1

	# Buscar siguiente letra pendiente para este jugador
	_find_next_pending_for_player(current_player)

	# NO reiniciar el tiempo - es tiempo total por rosco
	if PasapalabraConfig.time_per_rosco == 0:
		running = false
	else:
		running = true

func tick(delta: float) -> void:
	if not running or finished or paused:
		return
	# Solo disminuye el tiempo del jugador actual
	time_left_per_player[current_player] = maxf(time_left_per_player[current_player] - delta, 0.0)
	if time_left_per_player[current_player] <= 0.0:
		running = false
		var clue: Dictionary = get_current_clue()
		if not clue.is_empty() and clue["status"] == "pending":
			clue["status"] = "incorrect"
			if PasapalabraConfig.penalty:
				scores[current_player] -= 1
		timed_out.emit()
		_next_turn()
		changed.emit()

func reveal_current() -> void:
	var clue: Dictionary = get_current_clue()
	if not clue.is_empty() and clue["status"] == "pending":
		clue["status"] = "revealed"
		running = false
		_next_turn()
		changed.emit()

func toggle_pause() -> void:
	paused = not paused
	if paused:
		running = false
	else:
		running = time_left_per_player[current_player] > 0.0 and not finished
	changed.emit()

# Propiedades de compatibilidad para las vistas
func get_time_left() -> float:
	return time_left_per_player[current_player] if current_player < time_left_per_player.size() else 0.0

func get_time_total() -> float:
	return time_total

func finish() -> void:
	finished = true
	running = false
	changed.emit()

func stats_record() -> Dictionary:
	var teams: Array = []
	for t in team_count():
		teams.append({"name": team_name(t), "score": int(scores[t])})
	return {
		"mode": "pasapalabra",
		"total": roscas[0].size() if roscas.size() > 0 else 0,
		"topics": PasapalabraConfig.topics.duplicate(),
		"teams": teams,
		"lifelines": 0,
	}