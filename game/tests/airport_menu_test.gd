extends SceneTree
const Airport = preload("res://airport.gd")
const Progress = preload("res://airport_progress.gd")
var failures := 0

func _check(ok: bool,message: String) -> void:
	if ok: return
	failures += 1
	printerr("FAIL airport menu: ",message)

func _initialize() -> void:
	var airport := Airport.new()
	# No _ready, loading, reset, save writes or gameplay simulation needed.
	airport.menu = PanelContainer.new()
	airport.prompt = Label.new()
	airport.objective = Label.new()
	airport.player = CharacterBody3D.new()
	airport.voice_id = ""
	airport.airport_audio = {}
	for stage in range(Progress.COMPLETE+1):
		airport.progress.stage = stage
		airport.progress.ride_finished = false
		airport.menu_open = false
		airport.menu.hide()
		airport.prompt.show()
		airport.migration_remaining = 2.0
		airport.departure_clock = 3.0
		airport.departure_distance = 12.0
		airport._toggle_menu()
		_check(airport.menu_open and airport.menu.visible,"menu opens at stage "+str(stage))
		if DisplayServer.get_name()!="headless": _check(Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"cursor released at stage "+str(stage))
		airport._physics_process(.5)
		_check(airport.departure_clock==3.0 and airport.departure_distance==12.0 and airport.migration_remaining==2.0,"menu pauses travel and dialogue at stage "+str(stage))
		_check(airport.progress.stage==stage and not airport.progress.ride_finished,"pause does not advance/reset checkpoint at stage "+str(stage))
		airport._toggle_menu()
		_check(not airport.menu_open and not airport.menu.visible,"continue closes menu at stage "+str(stage))
		if DisplayServer.get_name()!="headless": _check(Input.mouse_mode==Input.MOUSE_MODE_CAPTURED,"cursor recaptured on continue at stage "+str(stage))
		if stage==Progress.COMPLETE: _check(not airport.prompt.visible,"taxi gameplay prompt remains hidden")
	# Mobile continues using a visible pointer, including the taxi cinematic.
	airport.mobile = true
	airport._toggle_menu()
	airport._toggle_menu()
	if DisplayServer.get_name()!="headless": _check(Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"mobile pointer remains visible")
	airport.menu.free()
	airport.prompt.free()
	airport.objective.free()
	airport.player.free()
	airport.free()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if failures==0: print("Airport menu: all 18 stages, pause/continue in taxi, cursor and checkpoint preservation: PASS")
	quit(0 if failures==0 else 1)
