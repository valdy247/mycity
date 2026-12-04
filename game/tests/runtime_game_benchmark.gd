extends SceneTree
# Full Main runtime, with real UI, ledger, actors and rental interior. Only
# this exact copied-save profile is authorized to run or write gameplay data.
# Graph preparation is static and excluded from the measured runtime windows.
const Main = preload("res://main.gd")
const PROFILE := "/MyCityReview/RuntimePerformance"
const SAVE := "user://mycity_adaptation_v1.json"
var game: MeasuredMain
var viewport: SubViewport
var collecting := false
var stage := "setup"
var sample_seconds := 12.0
var warmup_seconds := 18.0
var process_samples: Array[float] = []
var physics_samples: Array[float] = []
var frame_samples: Array[float] = []
var total_process_calls := 0
var total_physics_calls := 0
var last_frame_usec := 0
var sample_started_usec := 0
var setup_started_usec := 0
var sample_hud_start := 0
var sample_compact_start := 0
var counter_start: Dictionary = {}
var save_before := ""
var results: Array = []
var failed := false
var frame_probe

class MeasuredMain extends Main:
	var measurement: Callable
	var hud_request_count := 0
	var compact_request_count := 0
	func _ready() -> void:
		super._ready()
		set_process(false)
		set_physics_process(false)
		set_process_input(false)
		set_process_unhandled_input(false)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	func _process(delta: float) -> void:
		var started := Time.get_ticks_usec()
		super._process(delta)
		if measurement.is_valid(): measurement.call("process",float(Time.get_ticks_usec()-started)/1000.0)
	func _physics_process(delta: float) -> void:
		var started := Time.get_ticks_usec()
		super._physics_process(delta)
		if measurement.is_valid(): measurement.call("physics",float(Time.get_ticks_usec()-started)/1000.0)
	func _update_hud() -> void:
		hud_request_count += 1
		super._update_hud()
	func _update_compact_hud() -> void:
		compact_request_count += 1
		super._update_compact_hud()
	func _input(_event: InputEvent) -> void: pass
	func _unhandled_input(_event: InputEvent) -> void: pass
	func _read_controls() -> Vector2: return Vector2.ZERO
	func gameplay_input() -> bool: return false
	func control_pressed(_key: Key) -> bool: return false
	func primary_held() -> bool: return false

func _initialize() -> void:
	root.hide()
	var directory := OS.get_user_data_dir().replace("\\","/").trim_suffix("/")
	if not (directory.ends_with(PROFILE) or directory.ends_with("/MyCityReview/RecoveryIntegration") or directory.ends_with("/MyCityReview/RecoveryBaseline")):
		printerr("RUNTIME BENCHMARK REFUSED: requires copied-save RuntimePerformance profile; actual=",directory)
		quit(1)
		return
	if DisplayServer.get_name()=="headless":
		printerr("RUNTIME BENCHMARK REFUSED: use a Hidden GL renderer process")
		quit(1)
		return
	for arg in OS.get_cmdline_user_args():
		if arg in ["--new-story","--replay-home-arrival","--review-resume","--replay-fare"]:
			printerr("RUNTIME BENCHMARK REFUSED: no reset/replay arguments")
			quit(1)
			return
		if String(arg).begins_with("--runtime-seconds="):
			sample_seconds = clampf(String(arg).trim_prefix("--runtime-seconds=").to_float(),6.0,30.0)
	if not FileAccess.file_exists(SAVE):
		printerr("RUNTIME BENCHMARK REFUSED: copied completed adaptation save is missing")
		quit(1)
		return
	if OS.get_cmdline_user_args().has("--runtime-profile-frames"):
		if not FileAccess.file_exists("res://runtime_frame_probe_qa.gd"):
			printerr("RUNTIME BENCHMARK REFUSED: QA frame helper is not installed in this isolated project")
			quit(1)
			return
		frame_probe = load("res://runtime_frame_probe_qa.gd")
	save_before = FileAccess.get_sha256(SAVE)
	Engine.physics_ticks_per_second = 60
	seed(812811)
	set_meta("mycity_adaptation",true)
	_run.call_deferred()

func _run() -> void:
	setup_started_usec = Time.get_ticks_usec()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	viewport = SubViewport.new()
	viewport.size = Vector2i(1000,562)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	game = MeasuredMain.new()
	game.name = "MyCity"
	viewport.add_child(game)
	if game.cuba_world==null or game.business==null or game.garage==null or game.monte_pedestrians==null:
		_fail("full Main setup did not create required runtime systems")
		return
	game.measurement = _record_cpu
	if game.arrival_story==null or game.arrival_story.active():
		_fail("copied checkpoint is not the completed adaptation; no story state will be overridden")
		return
	print("RUNTIME BENCHMARK setup_ms=",(Time.get_ticks_usec()-setup_started_usec)/1000.0," profile=",OS.get_user_data_dir()," checkpoint=",JSON.stringify(_state()))
	_set_outside()
	await physics_frame
	await process_frame
	stage = "static_graph_preparation"
	# Main is disabled; its real child visuals and streaming remain active.
	# Fixed parked vehicles therefore define the same graph in both runs.
	if not game.monte_services.initialized: game.monte_services.tick(0.0)
	await physics_frame
	var router = game.monte_pedestrians
	if not router.initialized and not router.building_graph:
		router.building_graph = true
		router._build()
	var deadline := Time.get_ticks_msec()+180000
	while not router.initialized:
		await process_frame
		if Time.get_ticks_msec()>deadline:
			_fail("static graph preparation exceeded 180 seconds")
			return
	game.cuba_world.cuba_clock = 0.0
	game.cuba_world.street_geometry.signal_clock = 0.0
	seed(812811)
	print("RUNTIME BENCHMARK prepared_ms=",(Time.get_ticks_usec()-setup_started_usec)/1000.0," graph=",router.graph.get_point_count()," destinations=",router.destinations.size())
	game.set_process(true)
	game.set_physics_process(true)
	stage = "outdoor_warmup"
	await _wait_ticks(int(warmup_seconds*60.0))
	await _sample("outside_home")
	if failed: return
	game.garage._enter()
	if not game.garage.inside:
		_fail("real rental interior could not be entered")
		return
	stage = "interior_warmup"
	await _wait_ticks(8*60)
	await _sample("inside_home")
	if failed: return
	stage = "done"
	game.set_process(false)
	game.set_physics_process(false)
	var summary := {"workload":"full Main, completed adaptation, real rental exterior/interior, idle controls","renderer":DisplayServer.get_name(),"size":[1000,562],"seed":812811,"physics_hz":60,"seconds_per_sample":sample_seconds,"copied_profile":OS.get_user_data_dir(),"copied_save_hash_before":save_before,"copied_save_hash_after":FileAccess.get_sha256(SAVE),"results":results,"end_state":_state()}
	var file := FileAccess.open("user://runtime_game_benchmark.json",FileAccess.WRITE)
	if file==null:
		_fail("could not write benchmark JSON")
		return
	file.store_string(JSON.stringify(summary,"\t"))
	file.close()
	print("RUNTIME BENCHMARK COMPLETE | output=",ProjectSettings.globalize_path("user://runtime_game_benchmark.json")," | end=",JSON.stringify(_state()))
	quit(0)

func _set_outside() -> void:
	# Selecting a reproducible observation in a copied QA checkpoint; this
	# does not invoke a mission, spend money or alter original player saves.
	game.garage.inside = false
	game.player.global_position = Vector3(-58.951885,.872820,-137.232697)
	game.player.velocity = Vector3.ZERO
	game.yaw = -2.351997137
	game.pitch = -.123844884
	game.pivot.rotation = Vector3(game.pitch,game.yaw,0)
	game.first_person = true
	game._apply_camera_mode()
	game._update_visual_lighting(true)

func _wait_ticks(count: int) -> void:
	var target := total_physics_calls+count
	while total_physics_calls<target: await physics_frame

func _sample(view: String) -> void:
	stage = view
	process_samples.clear()
	physics_samples.clear()
	frame_samples.clear()
	sample_hud_start = game.hud_request_count
	sample_compact_start = game.compact_request_count
	counter_start = _counters()
	var initial_state := _state()
	sample_started_usec = Time.get_ticks_usec()
	last_frame_usec = sample_started_usec
	if frame_probe!=null: frame_probe.begin_collection()
	collecting = true
	while physics_samples.size()<int(round(sample_seconds*60.0)): await physics_frame
	collecting = false
	var frame_profile: Dictionary = frame_probe.finish_collection() if frame_probe!=null else {}
	var final_counters := _counters()
	var counter_delta := {}
	for key in counter_start:
		if final_counters.has(key): counter_delta[key] = float(final_counters[key])-float(counter_start[key])
	var result := {"view":view,"wall_seconds":(Time.get_ticks_usec()-sample_started_usec)/1000000.0,"frames":_stats(frame_samples,true),"main_process_cpu_ms":_stats(process_samples),"main_physics_cpu_ms":_stats(physics_samples),"main_hud_requests":game.hud_request_count-sample_hud_start,"main_compact_hud_requests":game.compact_request_count-sample_compact_start,"runtime_counter_delta":counter_delta,"runtime_counters_available":final_counters.keys(),"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),"nodes":get_node_count(),"state_before":initial_state,"state_after":_state()}
	if not frame_profile.is_empty(): result["frame_probe"] = frame_profile
	results.append(result)
	var log_result := result.duplicate()
	if not frame_profile.is_empty(): log_result["frame_probe"] = {"event_count":frame_profile.event_count,"callback_totals":frame_profile.callback_totals,"render_wall":frame_profile.render_wall}
	print("RUNTIME BENCHMARK sample ",JSON.stringify(log_result))
	if OS.get_cmdline_user_args().has("--runtime-capture"):
		await RenderingServer.frame_post_draw
		var picture := viewport.get_texture().get_image()
		if picture!=null and not picture.is_empty(): picture.save_png("user://runtime_"+view+".png")

func _record_cpu(kind: String,elapsed_ms: float) -> void:
	if kind=="physics": total_physics_calls += 1
	else: total_process_calls += 1
	if not collecting: return
	if kind=="physics": physics_samples.append(elapsed_ms)
	else: process_samples.append(elapsed_ms)

func _process(_delta: float) -> bool:
	if not collecting: return false
	var now := Time.get_ticks_usec()
	if last_frame_usec>0:
		var wall_ms := float(now-last_frame_usec)/1000.0
		frame_samples.append(wall_ms)
		if frame_probe!=null: frame_probe.observe_completed_frame(Engine.get_process_frames()-1,wall_ms)
	last_frame_usec = now
	return false

func _counters() -> Dictionary:
	var result := {}
	var ledger = game.business.ledger
	for property in ledger.get_property_list():
		var key := String(property.name)
		if key in ["save_write_count","save_serialization_count","save_attempt_count","autosave_request_count"]:
			result["ledger_"+key] = ledger.get(key)
	for property in game.business.get_property_list():
		var key := String(property.name)
		if key in ["hud_update_count","hud_refresh_count"]: result["business_"+key] = game.business.get(key)
	return result

func _state() -> Dictionary:
	var ledger = game.business.ledger
	var adaptation: Dictionary = ledger.life_data.get("adaptation",{})
	var life: Dictionary = game.business.life.state
	return {"cash":ledger.cash,"ledger_stage":ledger.stage,"stock":ledger.stock.duplicate(),"investment_complete":bool(adaptation.get("investment_complete",false)),"investment_stage":String(adaptation.get("investment_stage","")),"arrival_phase":game.arrival_story.phase if game.arrival_story!=null else "missing","day":life.get("day",0),"minutes":life.get("minutes",0),"garage_inside":game.garage.inside,"player_position":[game.player.global_position.x,game.player.global_position.y,game.player.global_position.z],"pedestrians":game.monte_pedestrians.walkers.size(),"local_pedestrians":game.monte_pedestrians.local_walkers.size(),"vehicles":game.monte_services.vehicles.size(),"graph_points":game.monte_pedestrians.graph.get_point_count(),"active_humanoids":get_nodes_in_group("mycity_humanoid_visuals").size()}

func _stats(values: Array,frame_rate: bool = false) -> Dictionary:
	if values.is_empty(): return {"count":0}
	var sorted := values.duplicate()
	sorted.sort()
	var total := 0.0
	var over33 := 0
	var over50 := 0
	for value in sorted:
		total += float(value)
		if float(value)>33.333: over33 += 1
		if float(value)>50.0: over50 += 1
	var mean := total/float(sorted.size())
	var result := {"count":sorted.size(),"mean_ms":mean,"p50_ms":sorted[int((sorted.size()-1)*.5)],"p95_ms":sorted[int((sorted.size()-1)*.95)],"max_ms":sorted.back(),"over_33ms":over33,"over_50ms":over50}
	if frame_rate: result.mean_fps = 1000.0/mean if mean>0.0 else 0.0
	return result

func _fail(message: String) -> void:
	failed = true
	collecting = false
	stage = "done"
	if is_instance_valid(game):
		game.set_process(false)
		game.set_physics_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	printerr("RUNTIME BENCHMARK FAIL: ",message)
	quit(1)
