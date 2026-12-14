extends Control

const GAME_SCENE := "res://Scenes/Game/Game.tscn"
const SETUP_SCENE := "res://Scenes/Game/GameSetup.tscn"
const MENU_SCENE := "res://Scenes/Menu/MainMenu.tscn"

@onready var title_label: Label = %TitleLabel
@onready var score_label: Label = %ScoreLabel
@onready var percent_label: Label = %PercentLabel
@onready var streak_label: Label = %StreakLabel
@onready var teams_box: VBoxContainer = %TeamsBox
@onready var message_label: Label = %MessageLabel
@onready var play_again_button: Button = %PlayAgainButton
@onready var setup_button: Button = %SetupButton
@onready var menu_button: Button = %MenuButton


func _ready() -> void:
	# Fondo animado encima del fondo plano
	add_child(BackgroundFX.new())
	move_child(get_child(get_child_count() - 1), 1)
	Audio.play_music("menu")

	# Detectar modo banderas si GameSession no tiene datos
	var is_flag_game := GameSession.total_questions == 0 and FlagConfig.total_questions > 0
	var team_mode_active := (GameSession.team_mode and GameSession.team_scores.size() >= 2) or (is_flag_game and FlagConfig.team_mode and FlagConfig.team_scores.size() >= 2)

	if team_mode_active:
		_show_team_results(is_flag_game)
	else:
		_show_single_results(is_flag_game)

	play_again_button.pressed.connect(_go_to.bind(GAME_SCENE))
	setup_button.pressed.connect(_go_to.bind(SETUP_SCENE))
	menu_button.pressed.connect(_go_to.bind(MENU_SCENE))
	play_again_button.grab_focus()

	UIFX.setup_buttons(self)
	UIFX.paint_button(play_again_button, Color("#43A047"))
	UIFX.paint_button(setup_button, Color("#FB8C00"))
	_animate_entrance()


## Todo aparece poco a poco; el puntaje sube contando y, si fue buena partida, cae confeti.
func _animate_entrance() -> void:
	UIFX.pop_in(title_label, 0.0, 0.5)

	var celebrate := false
	if teams_box.visible:
		UIFX.stagger_in(teams_box.get_children(), 0.25, 0.4)
		celebrate = true
	else:
		var total: int = GameSession.total_questions
		var correct: int = GameSession.correct_answers
		var text_for := func(n: int) -> String: return "%d / %d" % [n, total]
		UIFX.count_to(score_label, 0, correct, 0.9, text_for)
		UIFX.pop_in(score_label, 0.15, 0.45)
		UIFX.stagger_in([percent_label, streak_label], 0.12, 0.6)
		celebrate = total > 0 and correct * 2 >= total

	UIFX.pop_in(message_label, 0.0, 0.4)
	UIFX.stagger_in([play_again_button, setup_button, menu_button], 0.1, 1.0)
	if celebrate:
		UIFX.confetti(self)


func _show_single_results(is_flag_game: bool) -> void:
	teams_box.visible = false

	var total: int = GameSession.total_questions
	var correct: int = GameSession.correct_answers
	var best_streak: int = GameSession.best_streak
	var points: int = GameSession.points
	if is_flag_game:
		total = FlagConfig.total_questions
		correct = FlagConfig.correct_answers
		best_streak = FlagConfig.best_streak
		points = FlagConfig.points

	var percent: int = 0
	if total > 0:
		percent = roundi(float(correct) / float(total) * 100.0)

	score_label.text = "%d / %d" % [correct, total]
	percent_label.text = "%d %% de aciertos" % percent
	streak_label.text = "Mejor racha: %d  ·  Puntos: %d" % [best_streak, points]

	if percent >= 90:
		message_label.text = "¡Excelente trabajo!"
	elif percent >= 70:
		message_label.text = "¡Muy bien!"
	elif percent >= 50:
		message_label.text = "Vas por buen camino."
	else:
		message_label.text = "¡Sigue practicando!"

	if percent >= 50:
		Audio.play_sfx("victory")


func _show_team_results(is_flag_game: bool) -> void:
	score_label.visible = false
	percent_label.visible = false
	streak_label.visible = false
	teams_box.visible = true

	var scores: Array = GameSession.team_scores
	if is_flag_game:
		scores = FlagConfig.team_scores
	var order: Array = range(scores.size())
	order.sort_custom(func(a, b): return int(scores[a]) > int(scores[b]))

	# Ranking: los equipos empatados comparten posición
	var rank := 0
	var last_score := -1
	for pos in range(order.size()):
		var t: int = order[pos]
		var s: int = int(scores[t])
		if s != last_score:
			rank = pos + 1
			last_score = s

		var color: Color = GameSession.TEAM_COLORS[t % GameSession.TEAM_COLORS.size()]
		var row := Label.new()
		row.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_theme_font_size_override("font_size", 44 if rank == 1 else 36)
		row.add_theme_color_override("font_color", color.lightened(0.25))
		row.text = "%d.  %s  —  %d pts" % [rank, _team_name(t, is_flag_game), s]
		teams_box.add_child(row)

	# Ganador o empate
	var best: int = int(scores[order[0]])
	var winners: Array = []
	for t in range(scores.size()):
		if int(scores[t]) == best:
			winners.append(_team_name(t, is_flag_game))

	if winners.size() == 1:
		message_label.text = "¡Ganó %s!" % winners[0]
	else:
		message_label.text = "¡Empate entre %s!" % _join_names(winners)

	Audio.play_sfx("victory")


func _join_names(names: Array) -> String:
	if names.size() == 1:
		return str(names[0])
	var head: Array = names.slice(0, names.size() - 1)
	return ", ".join(head) + " y " + str(names[names.size() - 1])


func _team_name(t: int, is_flag_game: bool = false) -> String:
	var names: Array = GameSession.team_names
	if is_flag_game:
		names = FlagConfig.team_names
	if t >= 0 and t < names.size():
		return str(names[t])
	return "Equipo %d" % (t + 1)


func _go_to(path: String) -> void:
	UIFX.change_scene(get_tree(), path)
