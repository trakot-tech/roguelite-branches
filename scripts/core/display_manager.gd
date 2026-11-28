class_name DisplayManager
extends Node
## Affichage PC : résolution interne 640×360 [V], stretch viewport + échelle entière [V].
## En fenêtré, choisit le plus grand multiple entier qui tient dans ~90 % de l'écran
## (×2 sur 1080p, ×3 sur 1440p, ×5 sur 4K). En plein écran : ×3 (1080p), ×4 (1440p), ×6 (4K).

const BASE_SIZE := Vector2i(640, 360)
const SCREEN_FILL := 0.9


func _ready() -> void:
	if DisplayServer.get_name() == "headless" or Engine.get_write_movie_path() != "":
		return
	fit_window_to_screen()


func fit_window_to_screen() -> void:
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		return
	var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	var scale_x := int(screen.size.x * SCREEN_FILL) / BASE_SIZE.x
	var scale_y := int(screen.size.y * SCREEN_FILL) / BASE_SIZE.y
	var factor := maxi(1, mini(scale_x, scale_y))
	var size := BASE_SIZE * factor
	DisplayServer.window_set_size(size)
	DisplayServer.window_set_position(screen.position + (screen.size - size) / 2)


func toggle_fullscreen() -> void:
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		fit_window_to_screen()
	# J7 : le réglage est conservé (même choix qu'à l'écran Options).
	GameSettings.fullscreen = DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED
	GameSettings.save_settings()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_fullscreen"):
		toggle_fullscreen()
		get_viewport().set_input_as_handled()
