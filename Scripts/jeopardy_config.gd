class_name JeopardyConfig
extends RefCounted
## Configuración de una partida de Jeopardy (la llena JeopardySetup y la lee JeopardyGame).
## Son variables estáticas, así que no hace falta registrar un Autoload.

static var topics: Array = []                          # categorías elegidas (3 a 6 temas)
static var rows: int = 5                               # filas de valores (100, 200, 300...)
static var team_names: Array = ["Equipo Azul", "Equipo Rojo"]
static var seconds: int = 30                           # tiempo por pista; 0 = sin límite
static var penalty: bool = true                        # restar puntos al fallar
static var daily_double: bool = true                   # una casilla secreta que vale el doble
static var show_options: bool = false                  # mostrar las opciones A-D en la pista
static var presenter: bool = false                     # Modo Presentador: consola + pantalla pública
static var team_rebound: bool = true                   # si un equipo falla, pueden responder los demás
