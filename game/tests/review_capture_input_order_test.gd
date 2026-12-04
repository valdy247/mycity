extends SceneTree
const Controller = preload("res://tests/review_player_controller.gd")
var failures := 0

class ClickObserver extends Node:
	var injected: Callable
	var captures := 0
	func _input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and not bool(injected.call()): captures += 1

class ClickConsumer extends Node:
	var clicks := 0
	func _input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			if event.pressed: clicks += 1
			get_viewport().set_input_as_handled()

func _check(ok: bool,message: String) -> void:
	if ok: return
	failures += 1
	printerr("FAIL capture input order: ",message)

func _event(pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	return event

func _physical_click() -> void:
	for pressed in [true,false]:
		Input.parse_input_event(_event(pressed))
		Input.flush_buffered_events()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	# The normal profile guard leaves controller processing off. No IPC or
	# gameplay state is read; only input dispatch and sibling order are tested.
	var controller := Controller.new()
	root.add_child(controller)
	var observer := ClickObserver.new()
	observer.injected = Callable(controller,"_is_injected_input")
	controller.add_child(observer)
	var game := ClickConsumer.new()
	root.add_child(game)
	_physical_click()
	_check(observer.captures==0 and game.clicks==1,"fixture reproduces a scene consuming the click first")
	controller._ensure_capture_input_order()
	_physical_click()
	_check(observer.captures==1 and game.clicks==2,"reporter observes click before consuming scene, without stealing it")
	for pressed in [true,false]: controller._dispatch_input(_event(pressed))
	_check(observer.captures==1 and game.clicks==3,"injected click reaches gameplay without producing a report")
	var next_scene := ClickConsumer.new()
	root.add_child(next_scene)
	controller._ensure_capture_input_order()
	_physical_click()
	_check(observer.captures==2 and next_scene.clicks==1,"observation order recovers after a new scene is added")
	controller.free()
	game.free()
	next_scene.free()
	if failures==0: print("Capture integration: input order, scene changes, gameplay delivery and injection suppression: PASS")
	quit(0 if failures==0 else 1)
