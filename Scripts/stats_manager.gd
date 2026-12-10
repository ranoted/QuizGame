class_name StatsManager
extends RefCounted
## Guarda y lee las estadísticas del jugador en user://stats.json.
##
## - Las partidas individuales alimentan aciertos, tiempos, rachas y rendimiento por tema.
## - Las partidas por equipos cuentan como partidas jugadas y quedan en el historial.

const STATS_FILE := "user://stats.json"
const MAX_HISTORY := 50

const INT_KEYS := [
	"games_played", "single_games", "team_games",
	"questions_answered", "correct_answers", "best_streak", "timed_answers",
]


static func default_stats() -> Dictionary:
	return {
		"games_played": 0,
		"single_games": 0,
		"team_games": 0,
		"questions_answered": 0,
		"correct_answers": 0,
		"best_streak": 0,
		"total_answer_time": 0.0,  # segundos acumulados (solo respuestas dadas a tiempo)
		"timed_answers": 0,        # cuántas respuestas entran en ese promedio
		"topics": {},              # tema -> {"answered": n, "correct": n}
		"history": [],             # más reciente primero
	}


static func load_stats() -> Dictionary:
	var stats := default_stats()
	if not FileAccess.file_exists(STATS_FILE):
		return stats

	var parsed = JSON.parse_string(FileAccess.get_file_as_string(STATS_FILE))
	if typeof(parsed) != TYPE_DICTIONARY:
		return stats

	for key in INT_KEYS:
		stats[key] = int(parsed.get(key, 0))
	stats["total_answer_time"] = float(parsed.get("total_answer_time", 0.0))
	if typeof(parsed.get("topics")) == TYPE_DICTIONARY:
		stats["topics"] = parsed["topics"]
	if typeof(parsed.get("history")) == TYPE_ARRAY:
		stats["history"] = parsed["history"]
	return stats


static func save_stats(stats: Dictionary) -> bool:
	var file := FileAccess.open(STATS_FILE, FileAccess.WRITE)
	if file == null:
		push_error("No se pudo escribir " + STATS_FILE)
		return false
	file.store_string(JSON.stringify(stats, "  "))
	file.close()
	return true


static func reset() -> void:
	save_stats(default_stats())


## Registra una partida terminada.
## game = {
##   "mode": "single" | "teams", "total": int, "topics": Array,
##   -- individual --
##   "correct": int, "best_streak": int, "topic_results": {tema: {"answered", "correct"}},
##   "answer_time_total": float, "timed_answers": int,
##   -- equipos --
##   "teams": [ {"name": String, "score": int} ]
## }
static func record_game(game: Dictionary) -> void:
	var stats := load_stats()
	var mode: String = str(game.get("mode", "single"))
	var total: int = int(game.get("total", 0))

	stats["games_played"] = int(stats["games_played"]) + 1

	var entry: Dictionary = {
		"date": Time.get_datetime_string_from_system(false, true).substr(0, 16),
		"mode": mode,
		"total": total,
		"topics": game.get("topics", []),
	}
	entry["lifelines"] = int(game.get("lifelines", 0))

	if mode == "teams":
		stats["team_games"] = int(stats["team_games"]) + 1
		entry["teams"] = game.get("teams", [])
	else:
		var correct: int = int(game.get("correct", 0))
		stats["single_games"] = int(stats["single_games"]) + 1
		stats["questions_answered"] = int(stats["questions_answered"]) + total
		stats["correct_answers"] = int(stats["correct_answers"]) + correct
		stats["best_streak"] = maxi(int(stats["best_streak"]), int(game.get("best_streak", 0)))
		stats["total_answer_time"] = float(stats["total_answer_time"]) + float(game.get("answer_time_total", 0.0))
		stats["timed_answers"] = int(stats["timed_answers"]) + int(game.get("timed_answers", 0))
		entry["correct"] = correct

		var topics: Dictionary = stats["topics"]
		var results: Dictionary = game.get("topic_results", {})
		for topic in results:
			var added: Dictionary = results[topic]
			var current: Dictionary = topics.get(topic, {"answered": 0, "correct": 0})
			current["answered"] = int(current.get("answered", 0)) + int(added.get("answered", 0))
			current["correct"] = int(current.get("correct", 0)) + int(added.get("correct", 0))
			topics[topic] = current
		stats["topics"] = topics

	var history: Array = stats["history"]
	history.push_front(entry)
	if history.size() > MAX_HISTORY:
		history.resize(MAX_HISTORY)
	stats["history"] = history

	save_stats(stats)
