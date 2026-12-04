extends SceneTree
const Main = preload("res://main.gd")
const Arrival = preload("res://arrival_story.gd")
const Menu = preload("res://game_menu.gd")

class MinimalGame extends Main:
	func _ready() -> void: pass
	func _process(_delta: float) -> void: pass
	func _physics_process(_delta: float) -> void: pass

class ActiveStory extends Arrival:
	var look_calls := 0
	var interaction_calls := 0
	func active() -> bool: return true
	func cinematic() -> bool: return true
	func handle_look(_relative: Vector2) -> void: look_calls += 1
	func interact() -> void: interaction_calls += 1

var failures := 0

func _check(ok: bool,message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL story window input: ",message)

func _check_display(ok: bool,message: String) -> void:
	# The headless DisplayServer cannot capture pointers or change window mode.
	# The graphical run exercises these assertions on the actual Windows backend.
	if DisplayServer.get_name()=="headless": return
	_check(ok,message)

func _key(code: Key,physical: bool = false) -> InputEventKey:
	var event := InputEventKey.new()
	event.pressed = true
	if physical: event.physical_keycode = code
	else: event.keycode = code
	return event

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game := MinimalGame.new()
	root.add_child(game)
	var story := ActiveStory.new()
	game.add_child(story)
	game.arrival_story = story
	var menu := Menu.new()
	game.add_child(menu)
	menu.setup(game)
	game.game_menu = menu
	var original_mode := Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	game._input(_key(KEY_ESCAPE,true))
	_check_display(Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"Escape releases captured pointer during a cinematic")
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(12,8)
	game._unhandled_input(motion)
	_check(story.look_calls==0,"released pointer cannot rotate story camera")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	game._input(click)
	_check_display(Input.mouse_mode==Input.MOUSE_MODE_CAPTURED,"click recaptures story pointer")
	game._unhandled_input(motion)
	_check_display(story.look_calls==1,"captured story look reaches its owner once")
	game._input(_key(KEY_E))
	_check(story.interaction_calls==1,"story interaction still routes to its owner once")
	game._input(_key(KEY_F10))
	_check(menu.menu_open and paused,"F10 pauses even while story cinematic blocks gameplay")
	_check_display(Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"pause releases pointer")
	for action in menu.actions.get_children():
		_check(not (action is Button and action.text=="Recuperar punto de control"),"arrival pause does not offer generic checkpoint recovery")
	_check(not game._arrival_window_input(click),"pause buttons retain their mouse click")
	menu._input(_key(KEY_ESCAPE))
	_check(not menu.menu_open and not paused,"Escape resumes existing pause menu")
	_check_display(Input.mouse_mode==Input.MOUSE_MODE_CAPTURED,"resume restores pointer capture")
	var before := root.mode
	game._input(_key(KEY_F11))
	_check_display(root.mode in [Window.MODE_FULLSCREEN,Window.MODE_EXCLUSIVE_FULLSCREEN],"F11 remains reachable during story")
	game._input(_key(KEY_F11))
	_check_display(root.mode==Window.MODE_WINDOWED,"F11 returns to windowed mode")
	root.mode = before
	Input.mouse_mode = original_mode
	game.free()
	if failures==0: print("Story window keys, pointer release/recapture, pause/resume and interaction ownership: PASS")
	quit(0 if failures==0 else 1)
