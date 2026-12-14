class_name FlagConfig
extends RefCounted
## Configuración estática para el juego de banderas.

# Configuración de partida
static var team_names: Array = ["Equipo 1", "Equipo 2", "Equipo 3", "Equipo 4"]
static var questions_per_game: int = 15
static var time_per_question: int = 20
static var points_correct: int = 100
static var points_incorrect: int = -25
static var allow_skip: bool = true
static var show_answer_after_mistake: bool = true
static var show_explanations: bool = true
static var topics: Array = []  # Vacío = todos los temas
static var difficulty: String = ""  # Vacío = todas las dificultades
static var randomize_order: bool = true

# Modos de juego
static var team_mode: bool = false
static var presenter_mode: bool = false
static var players_per_team: int = 1
static var pass_to_next_team: bool = true

# Dificultades y colores
static var TEAM_COLORS: Array = [Color("#E53935"), Color("#1E88E5"), Color("#43A047"), Color("#FB8C00")]

static var DIFFICULTY_COLORS: Dictionary = {
	"facil": Color("#43A047"),
	"media": Color("#FB8C00"),
	"dificil": Color("#E53935"),
	"experto": Color("#8E24AA"),
}

static var DIFFICULTY_NAMES: Dictionary = {
	"facil": "Fácil",
	"media": "Media",
	"dificil": "Difícil",
	"experto": "Experto",
}

static var DIFFICULTY_POINTS: Dictionary = {
	"facil": 50,
	"media": 100,
	"dificil": 200,
	"experto": 300,
}


# Resultados (se actualizan al terminar)
static var correct_answers: int = 0
static var points: int = 0
static var total_questions: int = 0
static var best_streak: int = 0
static var team_scores: Array = []


static func difficulty_color(difficulty: String) -> Color:
	return DIFFICULTY_COLORS.get(difficulty, Color("#78909C"))


static func difficulty_name(difficulty: String) -> String:
	return DIFFICULTY_NAMES.get(difficulty, difficulty.capitalize())


static func points_for(difficulty: String) -> int:
	return DIFFICULTY_POINTS.get(difficulty, 100)