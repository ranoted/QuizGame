class_name PasapalabraConfig
extends RefCounted
## Configuración de una partida de Pasapalabra.
## Variables estáticas, se llenan en PasapalabraSetup y se leen en PasapalabraGame.

static var topics: Array = ["Pasapalabra"]          # temas elegidos
static var time_per_rosco: int = 120                # segundos totales para el rosco (0 = sin límite)
static var team_names: Array = ["Jugador 1", "Jugador 2"]
static var penalty: bool = false                    # restar puntos al fallar
static var show_letter_hint: bool = true            # mostrar la letra al inicio de la pregunta
static var allow_pass: bool = true                  # permitir pasar pregunta ("pasapalabra")
static var presenter: bool = false                  # Modo Presentador (consola + pantalla pública)