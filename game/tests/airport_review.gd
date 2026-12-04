extends SceneTree
const Progress = preload("res://airport_progress.gd")
# QA entry point. Refuse to load any gameplay in the real save directory.
var airport: Node3D
var ready_at := 0
var started_at := 0
var samples: Array[float] = []
var last_tick := 0
var done := false

func _initialize() -> void:
	var folder := OS.get_user_data_dir().replace("\\","/")
	if not folder.ends_with("/MyCityReview/Airport") and not folder.ends_with("/MyCityReview/AirportBenchmark") and not folder.ends_with("/MyCityReview/AirportPlaythrough"):
		printerr("REVIEW REFUSED: a separate MyCityReview/Airport profile is required; actual=",folder)
		quit(1)
		return
	print("AIRPORT REVIEW isolated saves=",folder)
	start.call_deferred()

func start() -> void:
	started_at = Time.get_ticks_msec()
	if OS.get_cmdline_user_args().has("--review-controls"):
		var controls := load("res://tests/review_player_controller.gd").new() as Node
		root.add_child(controls)
	if OS.get_cmdline_user_args().has("--review-resume"):
		# Continue the existing isolated chapter without seeding any checkpoint.
		done = true
		set_meta("mycity_adaptation",true)
		change_scene_to_file("res://main.tscn")
		root.title = "MyCity — Partida de prueba"
		return
	# Seed only the guarded review profile before the scene reads its state.
	var progress := Progress.new()
	if OS.get_cmdline_user_args().has("--review-view=migration"):
		progress.stage = 1
		progress.checkpoint = Vector3(-2.7,.91,-24.8)
	if not OS.get_cmdline_user_args().has("--review-continue") and not progress.save_game():
		printerr("AIRPORT REVIEW: could not seed isolated checkpoint")
		quit(1)
		return
	var scene := load("res://airport.tscn") as PackedScene
	airport = scene.instantiate()
	root.add_child(airport)
	current_scene = airport
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if OS.get_cmdline_user_args().has("--review-benchmark"):
		airport.set_process_unhandled_input(false)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	root.title = "MyCity — Revisión del aeropuerto (partida de prueba)"
	if OS.get_user_data_dir().replace("\\","/").ends_with("/AirportBenchmark"):
		root.title = "MyCity — Verificación del aeropuerto (copia independiente)"

func _process(_delta: float) -> bool:
	if not is_instance_valid(airport) or done: return false
	if airport.airport_preparing: return false
	var now := Time.get_ticks_usec()
	if ready_at==0:
		ready_at = Time.get_ticks_msec()
		print("AIRPORT REVIEW ready_ms=",ready_at-started_at," | humans=",airport.airport_human_count)
		for arg in OS.get_cmdline_user_args():
			if not String(arg).begins_with("--review-view="): continue
			match String(arg).trim_prefix("--review-view="):
				"migration":
					airport.player.position = Vector3(-2.7,.91,-24.8)
					airport.yaw = PI
					airport.pitch = -.14
				"baggage":
					airport.player.position = Vector3(1.0,.91,-16.8)
					airport.yaw = -PI*.5
				"taxi":
					airport.player.position = Vector3(7.5,.91,8.0)
					airport.yaw = PI
		airport.player.rotation.y = airport.yaw
		airport.camera.rotation.x = airport.pitch
		last_tick = now
		return false
	if not OS.get_cmdline_user_args().has("--review-benchmark"): return false
	if Time.get_ticks_msec()-ready_at<5000:
		last_tick = now
		return false
	samples.append(float(now-last_tick)/1000.0)
	last_tick = now
	if samples.size()<240: return false
	done = true
	var total := 0.0
	for value in samples: total += value
	samples.sort()
	print("AIRPORT REVIEW benchmark | mean_ms=",total/samples.size()," | p95_ms=",samples[228]," | draws=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," | primitives=",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	quit()
	return false
