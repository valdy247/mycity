extends SceneTree
# Component benchmark: real OSM geometry, physics, buses, taxis, traffic and
# pedestrians. It deliberately does not instantiate main, Business or stories,
# so no gameplay ledger, mission progression or interactions can write saves.
# Run a Hidden GL process in the dedicated MyCityReview/TrafficPerformance
# profile. This measures this workload, not the FPS of the complete game.
# Default controlled protocol prepares the graph with stationary vehicles and
# disabled rendering, then starts the same seeded 60 Hz simulation clock.
# --sim-live-start retains the original all-systems-running startup protocol.
const World = preload("res://cuba_world.gd")
const Builder = preload("res://city_builder.gd")
const Buses = preload("res://urban_buses.gd")
const Taxis = preload("res://taxi_service.gd")
const Services = preload("res://monte_services.gd")
const Pedestrians = preload("res://monte_pedestrians.gd")
const GAMEPLAY_FILES := ["mycity_adaptation_v1.json","mycity_adaptation_inventory_v1.json","mycity_chapter1_v2.json","pilar_business_v1.json","pilar_atares_inventory.json","pilar_atares_objects_v1.json","pilar_atares_buildings.json"]
const SYSTEMS := ["world","buses","taxis","traffic","pedestrians"]
var viewport: SubViewport
var host: BenchmarkHost
var world: World
var buses: Buses
var taxis: Taxis
var services: Services
var pedestrians: Pedestrians
var camera: Camera3D
var player: CharacterBody3D
var before_saves: Dictionary = {}
var started_usec := 0
var frame_last_usec := 0
var phase_started_usec := 0
var phase := "setup"
var seconds_per_view := 15.0
var population_warmup := 18.0
var views: Array[String] = ["home","mipyme","interior_simulation"]
var view_index := 0
var collecting := false
var frame_samples: Array[float] = []
var startup_frames: Array[float] = []
var cpu_samples: Dictionary = {}
var startup_cpu_peak: Dictionary = {}
var all_results: Array = []
var starting_positions: Dictionary = {}
var startup_reported := false
var failed := false
var simulation_ticks := 0
var sample_ticks := 0
var controlled_start := true
var preparation_watchers: Array[Node] = []
var preceding_warmup_cpu_peak: Dictionary = {}

class BenchmarkHost extends Node3D:
	var graphics_quality := 0
	var home_exit_loading := false
	var tick_callback: Callable
	func ambient_city_suspended() -> bool: return false
	func _physics_process(delta: float) -> void:
		if tick_callback.is_valid(): tick_callback.call(delta)

func _initialize() -> void:
	root.hide()
	var directory := OS.get_user_data_dir().replace("\\","/").trim_suffix("/")
	if not directory.ends_with("/MyCityReview/TrafficPerformance"):
		printerr("CITY SIMULATION REFUSED: requires isolated MyCityReview/TrafficPerformance profile; actual=",directory)
		quit(1)
		return
	for arg in OS.get_cmdline_user_args():
		if arg=="--sim-live-start": controlled_start = false
		if arg in ["--new-story","--replay-home-arrival","--review-resume"]:
			printerr("CITY SIMULATION REFUSED: no story/reset arguments")
			quit(1)
			return
		if String(arg).begins_with("--sim-seconds="):
			seconds_per_view = clampf(String(arg).trim_prefix("--sim-seconds=").to_float(),3.0,60.0)
		if String(arg).begins_with("--sim-views="):
			views.clear()
			for view in String(arg).trim_prefix("--sim-views=").split(",",false):
				if view in ["home","mipyme","interior_simulation"]: views.append(view)
	if views.is_empty():
		printerr("CITY SIMULATION REFUSED: no valid views")
		quit(1)
		return
	before_saves = _save_fingerprints()
	Engine.physics_ticks_per_second = 60
	seed(812811)
	_run.call_deferred()

func _save_fingerprints() -> Dictionary:
	var result := {}
	for file in GAMEPLAY_FILES:
		var path := "user://"+String(file)
		result[file] = FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "missing"
	return result

func _run() -> void:
	started_usec = Time.get_ticks_usec()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	viewport = SubViewport.new()
	viewport.size = Vector2i(1000,562)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	host = BenchmarkHost.new()
	viewport.add_child(host)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#a7c6d3")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = .7
	host.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55,-35,0)
	sun.shadow_enabled = false
	host.add_child(sun)
	world = World.new()
	# No interactions are invoked; a separate nonexistent inventory path is
	# another guard against reading or writing an actual player inventory.
	world.inventory_path = "user://benchmark_inventory_disabled.json"
	if not world.load_map():
		_fail("real OSM map could not load")
		return
	host.add_child(world)
	var builder := Builder.new()
	builder.native_city = true
	builder.save_path = "user://benchmark_builder_disabled.json"
	host.add_child(builder)
	builder.set_physics_process(false)
	builder.set_process(false)
	world.setup(builder)
	world.set_graphics_quality(0)
	player = CharacterBody3D.new()
	player.name = "BenchmarkPlayer"
	player.collision_layer = 1
	player.collision_mask = 1|2|4|8|16|32
	host.add_child(player)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = .33
	capsule.height = 1.6
	shape.shape = capsule
	player.add_child(shape)
	camera = Camera3D.new()
	camera.fov = 68.0
	camera.far = 1250.0
	host.add_child(camera)
	camera.current = true
	_set_view("home")
	taxis = Taxis.new()
	host.add_child(taxis)
	taxis.setup(world.geography,world.street_geometry,world.home_spawn,Vector3(0,-100,0))
	var avoid: Array = [player.global_position]
	for taxi in taxis.taxis: avoid.append(taxi.body.global_position)
	buses = Buses.new()
	host.add_child(buses)
	buses.setup(world.geography,world.street_geometry,world.home_spawn,avoid,world)
	for bus in buses.buses: avoid.append(bus.body.global_position)
	services = Services.new()
	host.add_child(services)
	var home: Dictionary = world.garage_home_site
	var anchor: Vector3 = home.get("road",world.home_spawn)
	services.setup(world,anchor,avoid,player,camera,buses.stops)
	services.prioritize_home_traffic = true
	pedestrians = Pedestrians.new()
	host.add_child(pedestrians)
	# Null city life: no resident save state or economy in this benchmark.
	pedestrians.setup(world,buses)
	buses.stop_priority.connect(taxis.yield_to_bus)
	buses.stop_priority.connect(pedestrians.yield_to_bus)
	for system in SYSTEMS:
		cpu_samples[system] = []
		startup_cpu_peak[system] = 0.0
	print("CITY SIMULATION setup_ms=",(Time.get_ticks_usec()-started_usec)/1000.0," renderer=",DisplayServer.get_name()," size=",viewport.size," roads=",world.geography.roads.size()," doors=",world.npc_doorways.size()," save_guard=",OS.get_user_data_dir())
	host.tick_callback = _tick
	phase = "initialization"
	phase_started_usec = Time.get_ticks_usec()
	frame_last_usec = phase_started_usec
	await _measure_run()

func _tick(delta: float) -> void:
	if failed: return
	if controlled_start and phase=="initialization": return
	simulation_ticks += 1
	if collecting: sample_ticks += 1
	var start := Time.get_ticks_usec()
	world.tick(delta)
	_record_cpu("world",start)
	start = Time.get_ticks_usec()
	buses.tick(delta)
	_record_cpu("buses",start)
	start = Time.get_ticks_usec()
	taxis.tick(delta,world.cuba_clock)
	_record_cpu("taxis",start)
	start = Time.get_ticks_usec()
	services.tick(delta)
	_record_cpu("traffic",start)
	start = Time.get_ticks_usec()
	pedestrians.tick(delta)
	_record_cpu("pedestrians",start)

func _record_cpu(system: String,start: int) -> void:
	var ms := float(Time.get_ticks_usec()-start)/1000.0
	if collecting: cpu_samples[system].append(ms)
	else: startup_cpu_peak[system] = maxf(float(startup_cpu_peak[system]),ms)

func _process(_delta: float) -> bool:
	if phase in ["setup","done"]: return false
	var now := Time.get_ticks_usec()
	if frame_last_usec>0:
		var ms := float(now-frame_last_usec)/1000.0
		if collecting: frame_samples.append(ms)
		elif phase=="initialization": startup_frames.append(ms)
	frame_last_usec = now
	return false

func _measure_run() -> void:
	if controlled_start:
		# Keep all physical obstacles at deterministic initial positions while
		# building the graph. Otherwise a slower build allows more traffic
		# travel, changing congestion and even the graph's collision probes.
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var service_started := Time.get_ticks_usec()
		services.tick(0.0)
		_record_cpu("traffic",service_started)
		for watcher in get_nodes_in_group("city_human_stream_watchers"):
			preparation_watchers.append(watcher)
			watcher.set_process(false)
		await physics_frame
		pedestrians.building_graph = true
		seed(812811)
		pedestrians._build()
	var deadline := Time.get_ticks_msec()+180000
	while not pedestrians.initialized or not services.initialized:
		await process_frame
		if Time.get_ticks_msec()>deadline:
			_fail("initialization exceeded 180 seconds")
			return
	if controlled_start:
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		for watcher in preparation_watchers:
			if is_instance_valid(watcher): watcher.set_process(true)
		preparation_watchers.clear()
		world.cuba_clock = 0.0
		world.street_geometry.signal_clock = 0.0
		seed(812811)
	print("CITY SIMULATION startup ",JSON.stringify({"protocol":"controlled static graph preparation; not live startup" if controlled_start else "live startup","elapsed_ms":(Time.get_ticks_usec()-started_usec)/1000.0,"frames":{} if controlled_start else _stats(startup_frames,true),"cpu_peak_ms":startup_cpu_peak,"graph_points":pedestrians.graph.get_point_count(),"destinations":pedestrians.destinations.size(),"build_phases":pedestrians.build_phase_stats}))
	for system in SYSTEMS: startup_cpu_peak[system] = 0.0
	phase = "population_warmup"
	await _wait_simulation_seconds(population_warmup)
	for index in range(views.size()):
		view_index = index
		_set_view(views[index])
		phase = "view_warmup"
		await _wait_simulation_seconds(8.0 if index>0 else 2.0)
		preceding_warmup_cpu_peak = startup_cpu_peak.duplicate()
		for system in SYSTEMS: startup_cpu_peak[system] = 0.0
		frame_samples.clear()
		sample_ticks = 0
		for system in SYSTEMS: cpu_samples[system] = []
		starting_positions = _positions()
		phase = "sampling"
		phase_started_usec = Time.get_ticks_usec()
		frame_last_usec = phase_started_usec
		collecting = true
		if controlled_start:
			while sample_ticks<int(round(seconds_per_view*60.0)): await physics_frame
		else:
			await create_timer(seconds_per_view).timeout
		collecting = false
		var result := _sample_result(views[index])
		all_results.append(result)
		print("CITY SIMULATION sample ",JSON.stringify(result))
		if OS.get_cmdline_user_args().has("--sim-capture") and DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			var picture := viewport.get_texture().get_image()
			if picture!=null and not picture.is_empty():
				picture.save_png("user://city_simulation_"+views[index]+".png")
	phase = "done"
	host.tick_callback = Callable()
	var unchanged := before_saves==_save_fingerprints()
	var output := {"workload":"real OSM city simulation components; excludes story/business/interiors","protocol":"controlled static preparation + fixed 60Hz tick counts" if controlled_start else "live startup + wall-time windows", "renderer":DisplayServer.get_name(),"seed":812811,"view_seconds":seconds_per_view,"save_files_unchanged":unchanged,"results":all_results}
	var file := FileAccess.open("user://city_simulation_benchmark.json",FileAccess.WRITE)
	if file!=null:
		file.store_string(JSON.stringify(output,"\t"))
		file.close()
	if not unchanged:
		_fail("gameplay save fingerprints changed")
		return
	print("CITY SIMULATION COMPLETE | saves unchanged | result=",ProjectSettings.globalize_path("user://city_simulation_benchmark.json"))
	quit(0)

func _wait_simulation_seconds(seconds: float) -> void:
	if controlled_start:
		var target := simulation_ticks+int(round(seconds*60.0))
		while simulation_ticks<target: await physics_frame
	else:
		await create_timer(seconds).timeout

func _set_view(view: String) -> void:
	if not is_instance_valid(camera): return
	match view:
		"mipyme":
			var factory: Dictionary = world.food_factory
			if factory.is_empty():
				_fail("real food factory anchor is missing")
				return
			var road: Vector3 = factory.get("road",factory.center)
			camera.global_position = road+Vector3.UP*1.52
			camera.look_at(Vector3(factory.center)+Vector3.UP*1.3)
		"interior_simulation":
			# Matches the high interior coordinate convention; no interior mesh
			# is built. Report frame time only as this reduced simulation view.
			camera.global_position = Vector3(-3,111.5,2)
			camera.rotation = Vector3(-.1,PI,0)
		_:
			camera.global_position = Vector3(-58.951885,1.522820,-137.232697)
			camera.global_rotation = Vector3(-.123844884,-2.351997137,0)
	player.global_position = camera.global_position-Vector3.UP*.65
	world._detail_stream_update(camera.global_position)

func _positions() -> Dictionary:
	var result := {}
	for vehicle in services.vehicles:
		if is_instance_valid(vehicle.body): result[vehicle.body.get_instance_id()] = vehicle.body.global_position
	for agent in pedestrians.walkers+pedestrians.local_walkers:
		if is_instance_valid(agent.node): result[agent.node.get_instance_id()] = agent.node.global_position
	return result

func _sample_result(view: String) -> Dictionary:
	var moved_vehicles := 0
	var moved_walkers := 0
	for vehicle in services.vehicles:
		if is_instance_valid(vehicle.body) and starting_positions.has(vehicle.body.get_instance_id()):
			if vehicle.body.global_position.distance_to(starting_positions[vehicle.body.get_instance_id()])>.5: moved_vehicles += 1
	for agent in pedestrians.walkers+pedestrians.local_walkers:
		if is_instance_valid(agent.node) and starting_positions.has(agent.node.get_instance_id()):
			if agent.node.global_position.distance_to(starting_positions[agent.node.get_instance_id()])>.25: moved_walkers += 1
	var cpu := {}
	for system in SYSTEMS: cpu[system] = _stats(cpu_samples[system])
	return {"view":view,"wall_seconds":(Time.get_ticks_usec()-phase_started_usec)/1000000.0,"physics_ticks":sample_ticks,"frames":_stats(frame_samples,true),"cpu_tick_ms":cpu,"preceding_warmup_cpu_peak_ms":preceding_warmup_cpu_peak,"vehicles":services.vehicles.size(),"buses":buses.buses.size(),"taxis":taxis.taxis.size(),"walkers":pedestrians.walkers.size(),"local_walkers":pedestrians.local_walkers.size(),"moved_vehicles":moved_vehicles,"moved_walkers":moved_walkers,"graph_ready":pedestrians.initialized,"corner_jobs_done":services.corner_cursor,"corner_jobs_total":services.corner_jobs.size(),"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),"nodes":get_node_count()}

func _stats(values: Array,include_frame_rate: bool = false) -> Dictionary:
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
	if include_frame_rate: result["mean_fps"] = 1000.0/mean if mean>0 else 0.0
	return result

func _fail(message: String) -> void:
	failed = true
	collecting = false
	phase = "done"
	if is_instance_valid(host): host.tick_callback = Callable()
	printerr("CITY SIMULATION FAIL: ",message)
	quit(1)
