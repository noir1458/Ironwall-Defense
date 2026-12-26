extends Node2D

const Siege = preload("res://game/siege.gd")
# A fixed update clock keeps attack chains independent of monitor refresh rate.
const TICK := 1.0 / 64.0
var game := Siege.new()
var remainder := 0.0

func _ready() -> void:
	_fit_window()
	$Field.game = game
	$HUD.game = game

func _process(delta: float) -> void:
	remainder += minf(delta, 0.05)
	while remainder >= TICK:
		game.step(TICK * 1000 * game.speed)
		remainder -= TICK
	var offset := Vector2.ZERO
	for fx in game.field.effects:
		var t: float = game.now - fx.born
		if fx.kind == "slam" and t < 150:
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
