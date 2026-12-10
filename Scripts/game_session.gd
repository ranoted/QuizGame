class_name GameSession
extends RefCounted
## Datos compartidos entre escenas (configuración y resultados de la partida).
## Usa variables estáticas, así que no hace falta registrar un Autoload.

# Constantes de equipos
const DEFAULT_TEAM_NAMES := ["Equipo Azul", "Equipo Rojo", "Equipo Verde", "Equipo Amarillo"]
const TEAM_COLORS := [Color("#1E88E5"), Color("#E53935"), Color("#43A047"), Color("#F9A825")]
const POINTS_PER_CORRECT := 10  # puntos de una pregunta sin dificultad

# Puntos por acertar según el nivel de la pregunta
const POINTS_BY_DIFFICULTY := {"facil": 10, "media": 20, "dificil": 30, "experto": 50}
const DIFFICULTY_NAMES := {"facil": "Fácil", "media": "Media", "dificil": "Difícil", "experto": "Experto"}
const DIFFICULTY_COLORS := {
	"facil": Color("#43A047"), "media": Color("#F9A825"),
	"dificil": Color("#FF7043"), "experto": Color("#8E24AA"),
}

# Configuración (la llena la pantalla de configuración de partida)
static var topics: Array = []          # vacío = todos los temas
static var question_count: int = 10    # 0 = todas las disponibles
static var difficulty: String = ""     # "" = todas
static var time_per_question: int = 0  # segundos; 0 = sin límite

# Modo por equipos
static var team_mode: bool = false
static var team_names: Array = []      # un nombre por equipo
static var players_per_team: int = 5
static var pass_to_next_team: bool = true  # si un equipo falla, la pregunta pasa al siguiente

# Modo Presentador (consola del presentador + pantalla pública)
static var host_mode: bool = false

# Comodines
static var lifelines_mode: int = 0        # 0 = ninguno, 1 = básicos (50/50 y más tiempo), 2 = todos
static var call_mode: String = "virtual"  # "virtual" o "pause" (pausa para consultar a alguien real)

# Resultados de la última partida
static var correct_answers: int = 0    # modo individual
static var total_questions: int = 0
static var best_streak: int = 0        # modo individual
static var points: int = 0             # modo individual: puntos de la última partida
static var team_scores: Array = []     # modo por equipos: puntos de cada equipo


## Puntos que vale acertar una pregunta de esa dificultad.
static func points_for(difficulty: String) -> int:
	return int(POINTS_BY_DIFFICULTY.get(difficulty, POINTS_PER_CORRECT))


static func difficulty_name(difficulty: String) -> String:
	return str(DIFFICULTY_NAMES.get(difficulty, "Sin nivel"))


static func difficulty_color(difficulty: String) -> Color:
	return DIFFICULTY_COLORS.get(difficulty, Color("#546E7A"))
