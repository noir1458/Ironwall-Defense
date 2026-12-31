extends Node2D

const Siege = preload("res://game/siege.gd")
const RECORD_PATH := "user://record.cfg"
var game := Siege.new()
var record_path := RECORD_PATH

var record := ConfigFile.new()

func _ready() -> void:
	_fit_window()
	game.language = "ko"
	# Godot derives user:// from the project name. Only import on a fresh player profile.
	var source := record_path
	if record_path == RECORD_PATH and not FileAccess.file_exists(record_path):
		source = OS.get_user_data_dir().get_base_dir().path_join("Eternal Siege/record.cfg")
	if record.load(source) == OK:
		var best = record.get_value("siege", "best_round", 0)
		if best is int and best > 0:
			game.best_round = best
		if record.get_value("siege","language","ko") == "en":
			game.language = "en"
		if source != record_path:
			_save_record(game.best_round)
	$HUD.language_requested.connect(_change_language)
	$HUD.restart_requested.connect(_restart)
	_bind_game()

func _bind_game() -> void:
	game.new_record.connect(_save_record)
	$Arena.language = game.language
	$Arena.queue_redraw()
	$Field.game = game
	$HUD.game = game

func _save_record(best: int) -> void:
	record.set_value("siege", "best_round", best)
	record.set_value("siege","language",game.language)
	if record.save(record_path) != OK:
		push_warning("Could not save progress to " + record_path)

func _change_language(language: String) -> void:
	if game.language == language:
		return
	game.language = language
	game.message = ""
	$Arena.language = language
	$Arena.queue_redraw()
	_save_record(game.best_round)

func _restart() -> void:
	var best := game.best_round
	var language := game.language
	game = Siege.new()
	game.best_round = best
	game.language = language
	_bind_game()

func _process(delta: float) -> void:
	game.step(minf(delta, 0.05) * 1000.0)
	var offset := Vector2.ZERO
	for fx in game.field.effects:
		var t: float = game.now - fx.born
		if not game.over and fx.kind == "slam" and t < 150:
			offset = Vector2(sin(t * 0.17) * 5.76, cos(t * 0.23) * 3.24) * (1.0 - t / 150)
	position = offset
	$Field.queue_redraw()
	$HUD.queue_redraw()

# Keep layout and game coordinates at 1280×720, even on a 2× Retina display.
func _fit_window() -> void:
	var win := get_window()
	if DisplayServer.get_name() == "headless" or win.mode != Window.MODE_WINDOWED:
		return
	if "--resolution" in OS.get_cmdline_args() or "--wid" in OS.get_cmdline_args():
		return
	var area := DisplayServer.screen_get_usable_rect(win.current_screen)
	var trim := win.get_size_with_decorations() - win.size
	var w := area.size.x * 0.90 - trim.x
	var h := area.size.y * 0.90 - trim.y
	var unit := floori(minf(w / 16.0, h / 9.0))
	if unit <= 0:
		return
	win.size = Vector2i(16,9) * unit
	win.position = area.get_center() - win.size / 2

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var win := get_window()
	if event.keycode in [KEY_F, KEY_F11]:
		win.mode = Window.MODE_WINDOWED if win.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
	elif event.keycode == KEY_ESCAPE and win.mode == Window.MODE_FULLSCREEN:
		win.mode = Window.MODE_WINDOWED
