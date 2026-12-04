extends SceneTree
# Integration experiment only. The six specimens are visuals, not citizens:
# they have no gameplay groups/colliders and do not replace narrative actors.
# Run one mode per process, restoring the same copied QA checkpoint between
# processes. The city continues simulating during warmup and measurement.
const Main = preload("res://main.gd")
const ModelFixture = preload("res://tests/vat_lab/model_fixture.gd")
const PROFILE := "/MyCityReview/VATLaboratory"
const SAVE := "user://mycity_adaptation_v1.json"
const VALID_MODES := ["rig", "rig_control", "rig_current", "vat", "hybrid", "empty", "static"]
var mode := ""
var sequence: Array[String] = []
var sample_seconds := 12.0
var warmup_seconds := 18.0
var mode_warmup_seconds := 4.0
var capture := true
var layout_only := false
var game: MeasuredMain
var viewport: SubViewport
var camera: Camera3D
var specimen_root: Node3D
var fixture
var animate_fixture := false
var collecting := false
var failed := false
var total_physics_calls := 0
var last_frame_usec := 0
var frame_samples: Array[float] = []
var process_samples: Array[float] = []
var physics_samples: Array[float] = []
var animation_samples: Array[float] = []
var save_before := ""
var native_size := Vector2i.ZERO
var native_screen := 0
var layout: Dictionary = {}
var setup_started_usec := 0
var initial_memory: Dictionary = {}
var pre_fixture_memory: Dictionary = {}
var post_fixture_memory: Dictionary = {}
var results: Array[Dictionary] = []
var layout_clearance_shape: BoxShape3D

class MeasuredMain extends Main:
	var measurement: Callable
	func _ready() -> void:
		super._ready()
		# _ready has loaded the copied checkpoint but no simulation tick has
		# run yet. Economic state remains live in memory, without disk saves.
		if business!=null: business.ledger.persistence_enabled = false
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
	func _input(_event: InputEvent) -> void: pass
	func _unhandled_input(_event: InputEvent) -> void: pass
	func _read_controls() -> Vector2: return Vector2.ZERO
	func gameplay_input() -> bool: return false
	func control_pressed(_key: Key) -> bool: return false
	func primary_held() -> bool: return false

func _initialize() -> void:
	root.hide()
	var directory := OS.get_user_data_dir().replace("\\","/").trim_suffix("/")
	if not directory.ends_with(PROFILE):
		_fail("requires exact copied VATLaboratory profile: "+directory)
		return
	if not OS.get_cmdline_user_args().has("--vat-read-only-checkpoint"):
		_fail("--vat-read-only-checkpoint and the QA-only ledger guard are required before Main setup")
		return
	if DisplayServer.get_name()=="headless":
		_fail("requires an actual GL renderer process, not headless")
		return
	for arg in OS.get_cmdline_user_args():
		if arg in ["--new-story","--replay-home-arrival","--review-resume","--replay-fare"]:
			_fail("reset/replay arguments are not allowed")
			return
		if String(arg).begins_with("--vat-city-mode="): mode = String(arg).trim_prefix("--vat-city-mode=")
		if String(arg).begins_with("--vat-city-sequence="):
			for item in String(arg).trim_prefix("--vat-city-sequence=").split(",",false): sequence.append(String(item).strip_edges())
		if String(arg).begins_with("--vat-seconds="): sample_seconds = clampf(String(arg).trim_prefix("--vat-seconds=").to_float(),6.0,30.0)
		if String(arg).begins_with("--vat-city-warmup="): warmup_seconds = clampf(String(arg).trim_prefix("--vat-city-warmup=").to_float(),12.0,30.0)
		if String(arg).begins_with("--vat-mode-warmup="): mode_warmup_seconds = clampf(String(arg).trim_prefix("--vat-mode-warmup=").to_float(),2.0,15.0)
		if arg=="--vat-no-capture": capture = false
		if arg=="--vat-city-layout-only": layout_only = true
	if layout_only and sequence.is_empty() and mode.is_empty(): mode = "rig_current"
	if sequence.is_empty() and mode in VALID_MODES: sequence.append(mode)
	if sequence.is_empty():
		_fail("explicit --vat-city-mode=MODE or exploratory --vat-city-sequence=MODE,MODE required")
		return
	for item in sequence:
		if item not in VALID_MODES:
			_fail("unknown city mode: "+item)
			return
	mode = sequence[0]
	if not FileAccess.file_exists(SAVE):
		_fail("copied completed adaptation checkpoint is missing")
		return
	var document: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if not document is Dictionary or not document.get("city_life",{}).get("adaptation",{}).get("investment_complete",false):
		_fail("checkpoint must already have completed the Albertico investment")
		return
	if not OS.get_cmdline_user_args().has("--monte-architecture-test"):
		_fail("--monte-architecture-test is required for the real photo frontage")
		return
	save_before = FileAccess.get_sha256(SAVE)
	Engine.physics_ticks_per_second = 60
	seed(812811)
	set_meta("mycity_adaptation",true)
	_run.call_deferred()

func _run() -> void:
	setup_started_usec = Time.get_ticks_usec()
	native_screen = DisplayServer.window_get_current_screen()
	native_size = DisplayServer.screen_get_size(native_screen)
	if native_size.x<=0 or native_size.y<=0:
		_fail("native screen dimensions are unavailable")
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	initial_memory = _memory()
	viewport = SubViewport.new()
	viewport.size = native_size
	viewport.own_world_3d = true
	viewport.scaling_3d_scale = 1.0
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	game = MeasuredMain.new()
	game.name = "MyCityVATIntegration"
	viewport.add_child(game)
	game.measurement = _record_main_cpu
	if game.cuba_world==null or game.business==null or game.monte_pedestrians==null or game.garage==null:
		_fail("Main did not build the required real city systems")
		return
	if game.arrival_story==null or game.arrival_story.active():
		_fail("copied story checkpoint must be inactive/completed")
		return
	_set_observer()
	await physics_frame
	await process_frame
	layout = _layout()
	if layout.is_empty(): return
	camera = Camera3D.new()
	camera.name = "VATIntegrationCamera"
	camera.fov = 52.0
	camera.near = .05
	camera.far = 1800.0
	game.add_child(camera)
	camera.global_position = layout.camera_position
	camera.look_at(layout.target,Vector3.UP)
	camera.make_current()
	specimen_root = Node3D.new()
	specimen_root.name = "VATIntegrationSpecimens"
	game.add_child(specimen_root)
	pre_fixture_memory = _memory()
	fixture = ModelFixture.new()
	if not await fixture.setup(specimen_root,layout.placements):
		_fail("six visual specimens could not initialize: "+str(fixture.error))
		return
	if layout_only:
		await _finish_layout_only()
		return
	if not await fixture.prepare_vat():
		_fail("offline VAT preparation failed: "+str(fixture.error))
		return
	# The city first settles with all six specimens hidden. Each measured
	# mode then gets the same additional activation/shader warmup.
	if not fixture.set_mode("empty"):
		_fail("fixture could not enter empty warmup mode: "+str(fixture.error))
		return
	fixture.set_time(0.0)
	post_fixture_memory = _memory()
	await physics_frame
	await process_frame
	if not _verify_visual_only(): return
	# Build the same navigation graph from parked traffic. Main is still
	# disabled, while original child streaming remains active as in the
	# established full-game benchmark. Baking is outside timed windows.
	if not game.monte_services.initialized: game.monte_services.tick(0.0)
	await physics_frame
	var router = game.monte_pedestrians
	if not router.initialized and not router.building_graph:
		router.building_graph = true
		router._build()
	var graph_deadline := Time.get_ticks_msec()+240000
	while not router.initialized:
		await process_frame
		if Time.get_ticks_msec()>graph_deadline:
			_fail("static graph preparation exceeded 240 seconds")
			return
	game.cuba_world.cuba_clock = 0.0
	game.cuba_world.street_geometry.signal_clock = 0.0
	seed(812811)
	fixture.set_time(0.0)
	animate_fixture = true
	game.set_process(true)
	game.set_physics_process(true)
	print("VAT CITY prepared | mode=",mode," native=",native_size," setup_ms=",(Time.get_ticks_usec()-setup_started_usec)/1000.0," state=",JSON.stringify(_state()))
	await _wait_ticks(int(round(warmup_seconds*60.0)))
	if failed: return
	for index in range(sequence.size()):
		mode = sequence[index]
		if not fixture.set_mode(mode):
			_fail("fixture rejected mode "+mode+": "+str(fixture.error))
			return
		fixture.set_time(0.0)
		animate_fixture = true
		game.set_process(true)
		game.set_physics_process(true)
		await _wait_ticks(int(round(mode_warmup_seconds*60.0)))
		if failed: return
		var label := mode if sequence.size()==1 else "%02d_%s" % [index,mode]
		await _sample(label)
		if failed: return
	if sequence.size()>1:
		var file := FileAccess.open("user://vat_city_sequence.json",FileAccess.WRITE)
		if file==null:
			_fail("could not write exploratory sequence JSON")
			return
		file.store_string(JSON.stringify({"kind":"exploratory sequence in one evolving city; not independent reset controls","results":results},"\t"))
		file.close()
	fixture.dispose()
	print("VAT CITY ALL COMPLETE | cases=",results.size()," sequence=",sequence)
	quit(0)

func _finish_layout_only() -> void:
	if not fixture.set_mode("static_original"):
		_fail("layout preview could not show the original static rigs: "+str(fixture.error))
		return
	fixture.set_time(.4)
	await process_frame
	await RenderingServer.frame_post_draw
	if not _verify_visual_only(): return
	var unchanged := FileAccess.get_sha256(SAVE)==save_before
	var result := {"kind":"layout-only preflight; original static rigs, no VAT baking or navigation graph preparation","native_screen_size":[native_size.x,native_size.y],"viewport_size":[viewport.size.x,viewport.size.y],"qa_read_only_checkpoint_guard":true,"checkpoint_unchanged":unchanged,"layout":_serialized_layout(),"fixture":fixture.metrics(),"state":_state()}
	if capture:
		var picture := viewport.get_texture().get_image()
		if picture!=null and not picture.is_empty(): picture.save_png("user://vat_city_layout.png")
	var file := FileAccess.open("user://vat_city_layout.json",FileAccess.WRITE)
	if file==null:
		_fail("could not write layout-only JSON")
		return
	file.store_string(JSON.stringify(result,"\t"))
	file.close()
	print("VAT CITY LAYOUT COMPLETE | ",JSON.stringify(result))
	fixture.dispose()
	if not unchanged:
		_fail("copied checkpoint changed during layout-only setup")
		return
	quit(0)

func _set_observer() -> void:
	game.garage.inside = false
	game.player.global_position = Vector3(-58.951885,.872820,-137.232697)
	game.player.velocity = Vector3.ZERO
	game.yaw = -2.351997137
	game.pitch = -.123844884
	game.pivot.rotation = Vector3(game.pitch,game.yaw,0)
	game.first_person = true
	game._apply_camera_mode()
	game._update_visual_lighting(true)

func _layout() -> Dictionary:
	var world = game.cuba_world
	var pin: Vector3 = world.geography.project(23.1223007,-82.3668138)
	var home: Dictionary = world._photo_home_target(pin)
	if home.is_empty():
		_fail("the mapped photo-home frontage could not be located")
		return {}
	var front: Dictionary = home.front
	var a: Vector3 = front.a
	var b: Vector3 = front.b
	var normal: Vector3 = front.normal
	normal.y = 0.0
	normal = normal.normalized()
	var tangent := (b-a).normalized()
	var center := (a+b)*.5
	var diagnostics := {"home_id":String(home.id),"front_width_m":a.distance_to(b),"home_pin":_xyz(pin),"front_a":_xyz(a),"front_b":_xyz(b),"front_normal":_xyz(normal),"trials":[],"failures":{}}
	print("VAT CITY layout frontage | ",JSON.stringify(diagnostics))
	# The reference building may be narrow. Search actual adjacent pavement
	# and its open porch, validating every pose against geometry instead of
	# inventing a wider frontage or requiring an arbitrary building width.
	var compact: Array[Vector2] = []
	var wide: Array[Vector2] = []
	for i in range(6):
		compact.append(Vector2((float(i)-2.5)*.90,0))
		wide.append(Vector2((float(i)-2.5)*1.15,0))
	var staggered: Array[Vector2] = [Vector2(-2.25,.6),Vector2(-.45,.6),Vector2(1.35,.6),Vector2(-1.35,-.6),Vector2(.45,-.6),Vector2(2.25,-.6)]
	var patterns := [{"name":"compact_line_six","points":compact},{"name":"staggered_two_by_three","points":staggered},{"name":"wide_line_six","points":wide}]
	for shift in [0.0,-.8,.8,-1.6,1.6,-2.4,2.4,-4.0,4.0,-6.0,6.0,-8.0,8.0]:
		for pattern in patterns:
			for offset in [.85,.70,.55,1.0,.25,0.0,-.4,-.8,-1.2,-1.6]:
				var trial := {"pattern":pattern.name,"anchor_shift_m":shift,"normal_offset_m":offset,"valid_positions":0,"reason":""}
				var placements: Array[Transform3D] = []
				for point in pattern.points:
					var at: Vector3 = center+tangent*(float(shift)+point.x)+normal*(float(offset)+point.y)
					if world.street_geometry.point_on_road(at):
						trial.reason = "road"
						break
					var ground := _ground(at)
					if ground.is_empty():
						trial.reason = "no_walkable_ground"
						break
					at.y = float(ground.y)+.015
					if not _static_space_clear(at):
						trial.reason = "static_obstacle"
						break
					placements.append(Transform3D(Basis(Vector3.UP,atan2(normal.x,normal.z)),at))
				trial.valid_positions = placements.size()
				if placements.size()==6:
					var view := _layout_camera(placements,normal,tangent)
					if not view.is_empty():
						trial.reason = "selected"
						diagnostics.trials.append(trial)
						print("VAT CITY layout selected | ",JSON.stringify(trial))
						_write_layout_diagnostic(diagnostics)
						return {"placements":placements.duplicate(),"camera_position":view.position,"target":view.target,"home_id":String(home.id),"front_width_m":float(diagnostics.front_width_m),"pattern":String(pattern.name),"spacing_m":_minimum_separation(placements),"anchor_shift_m":float(shift),"normal_offset_m":float(offset),"projected_body_rects":view.rects,"placement_policy":"six verified off-road ground poses on existing pavement/open porch; static-body clearance, no model occlusion, no added geometry/colliders"}
					trial.reason = "camera_occlusion_or_body_overlap"
				diagnostics.trials.append(trial)
				diagnostics.failures[trial.reason] = int(diagnostics.failures.get(trial.reason,0))+1
				if diagnostics.trials.size()<=12: print("VAT CITY layout rejected | ",JSON.stringify(trial))
	_write_layout_diagnostic(diagnostics)
	print("VAT CITY layout exhausted | trials=",diagnostics.trials.size()," failures=",JSON.stringify(diagnostics.failures))
	_fail("no six-person layout was verified near the mapped frontage; see vat_city_layout_diagnostic.json")
	return {}

func _layout_camera(placements: Array[Transform3D],normal: Vector3,tangent: Vector3) -> Dictionary:
	var center := Vector3.ZERO
	for transform in placements: center += transform.origin
	center /= float(placements.size())
	var target := center+Vector3.UP*.92
	var aspect := float(native_size.x)/float(native_size.y)
	var horizontal_width := 0.0
	for transform in placements: horizontal_width = maxf(horizontal_width,absf((transform.origin-center).dot(tangent))+.38)
	var minimum_distance := horizontal_width/(tan(deg_to_rad(52.0)*.5)*aspect*.90)
	for distance_option in [6.5,8.5,10.5,12.5,14.5]:
		var distance := maxf(float(distance_option),minimum_distance)
		for lateral in [0.0,-1.0,1.0,-2.0,2.0]:
			var position := center+normal*distance+tangent*float(lateral)+Vector3.UP*1.65
			var inverse_view := Transform3D(Basis.looking_at(target-position,Vector3.UP),position).affine_inverse()
			var rects: Array[Rect2] = []
			var clear := true
			for transform in placements:
				for height in [.35,1.0,1.65]:
					var query := PhysicsRayQueryParameters3D.create(position,transform.origin+Vector3.UP*float(height),1|4|8|32)
					if not game.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
						clear = false
						break
				if not clear: break
				var rect := _body_rect(transform,inverse_view,aspect)
				if rect.size==Vector2.ZERO or rect.position.x<float(native_size.x)*.02 or rect.end.x>float(native_size.x)*.98 or rect.position.y<float(native_size.y)*.28 or rect.end.y>float(native_size.y)*.80:
					clear = false
					break
				for other in rects:
					if rect.intersects(other):
						clear = false
						break
				if not clear: break
				rects.append(rect)
			if clear: return {"position":position,"target":target,"rects":rects}
	return {}

func _body_rect(transform: Transform3D,inverse_view: Transform3D,aspect: float) -> Rect2:
	var first := true
	var rect := Rect2()
	var tangent_half_fov := tan(deg_to_rad(52.0)*.5)
	for x in [-.34,.34]:
		for y in [0.0,1.84]:
			for z in [-.42,.42]:
				var local: Vector3 = inverse_view*(transform*Vector3(float(x),float(y),float(z)))
				var depth := -local.z
				if depth<=.05: return Rect2()
				var screen := Vector2((local.x/(depth*tangent_half_fov*aspect)*.5+.5)*float(native_size.x),(.5-local.y/(depth*tangent_half_fov)*.5)*float(native_size.y))
				rect = Rect2(screen,Vector2.ZERO) if first else rect.expand(screen)
				first = false
	return rect

func _minimum_separation(placements: Array[Transform3D]) -> float:
	var separation := INF
	for i in range(placements.size()):
		for j in range(i+1,placements.size()): separation = minf(separation,placements[i].origin.distance_to(placements[j].origin))
	return separation

func _xyz(value: Vector3) -> Array:
	return [value.x,value.y,value.z]

func _write_layout_diagnostic(diagnostics: Dictionary) -> void:
	var file := FileAccess.open("user://vat_city_layout_diagnostic.json",FileAccess.WRITE)
	if file!=null:
		file.store_string(JSON.stringify(diagnostics,"\t"))
		file.close()

func _ground(at: Vector3) -> Dictionary:
	# Start below beams/ceilings and include the actual porch/curb top.
	var query := PhysicsRayQueryParameters3D.create(at+Vector3.UP*.8,at-Vector3.UP*2.0,1|2)
	var hit := game.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty(): return {}
	var normal: Vector3 = hit.normal
	if normal.y<.85: return {}
	if absf(float(hit.position.y)-at.y)>.4: return {}
	return {"y":float(hit.position.y)}

func _static_space_clear(at: Vector3) -> bool:
	if layout_clearance_shape==null:
		layout_clearance_shape = BoxShape3D.new()
		layout_clearance_shape.size = Vector3(.60,1.70,.60)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = layout_clearance_shape
	query.transform = Transform3D(Basis.IDENTITY,at+Vector3.UP*.93)
	query.collision_mask = 1
	return game.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func _verify_visual_only() -> bool:
	if fixture.actors.size()!=6 or fixture.humans.size()!=6:
		_fail("fixture must retain exactly six source actors and rigs in every mode")
		return false
	for actor in fixture.actors:
		for group in ["social_people","pedestrian_spacing","bus_yield_walkers","autonomous_traffic"]:
			if actor.is_in_group(group):
				_fail("visual specimen leaked into gameplay group "+String(group))
				return false
		if actor.has_node("CityHumanStream"):
			_fail("visual specimen created an ambient stream watcher")
			return false
		if not camera.is_position_in_frustum(actor.global_position+Vector3.UP*.9):
			_fail("a specimen is outside the fixed camera frustum")
			return false
		var head := camera.unproject_position(actor.global_position+Vector3.UP*1.78)
		var foot := camera.unproject_position(actor.global_position)
		if head.y<float(native_size.y)*.28 or foot.y>float(native_size.y)*.80:
			_fail("specimen body overlaps the reserved top/bottom HUD bands")
			return false
		for object in actor.find_children("*","CollisionObject3D",true,false):
			var collider := object as CollisionObject3D
			if collider.collision_layer!=0 or collider.collision_mask!=0:
				_fail("visual specimen retained an active collision object")
				return false
	for human in fixture.humans:
		if human.is_in_group("mycity_humanoid_visuals"):
			_fail("fixture rig leaked into the world-wide human adapter group")
			return false
	return true

func _wait_ticks(count: int) -> void:
	var target := total_physics_calls+count
	while total_physics_calls<target and not failed: await physics_frame

func _sample(label: String) -> void:
	frame_samples.clear()
	process_samples.clear()
	physics_samples.clear()
	animation_samples.clear()
	var before := _state()
	var memory_before := _memory()
	var started := Time.get_ticks_usec()
	last_frame_usec = started
	collecting = true
	while physics_samples.size()<int(round(sample_seconds*60.0)): await physics_frame
	collecting = false
	var elapsed := float(Time.get_ticks_usec()-started)/1000000.0
	var after := _state()
	var fixture_metrics: Dictionary = fixture.metrics()
	var saved_unchanged := FileAccess.get_sha256(SAVE)==save_before
	var methodology := "one mode per process; restore copied QA checkpoint and use same seed/placements/warmup/physics ticks between runs; city uses wall-time reactions so subsequent trajectories are not guaranteed pixel-identical"
	if sequence.size()>1: methodology = "exploratory multiple modes in one evolving city, with equal per-mode activation warmup; no checkpoint/world reset between modes, so compare finalists again in independent copied-checkpoint processes"
	var result := {"mode":mode,"label":label,"exploratory_sequence":sequence.size()>1,"workload":"full Main active city plus six collisionless visual laboratory specimens","sample_simulation_seconds":sample_seconds,"sample_wall_seconds":elapsed,"city_warmup_simulation_seconds":warmup_seconds,"mode_activation_warmup_simulation_seconds":mode_warmup_seconds,"native_screen_size":[native_size.x,native_size.y],"viewport_size":[viewport.size.x,viewport.size.y],"scaling_3d_scale":viewport.scaling_3d_scale,"display_backend":DisplayServer.get_name(),"rendering_method":RenderingServer.get_current_rendering_method(),"screen_dpi":DisplayServer.screen_get_dpi(native_screen),"screen_scale":DisplayServer.screen_get_scale(native_screen),"vsync_disabled":true,"physics_hz":60,"frames":_stats(frame_samples,true),"main_process_cpu_ms":_stats(process_samples),"main_physics_cpu_ms":_stats(physics_samples),"specimen_animation_cpu_ms":_stats(animation_samples),"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),"nodes":get_node_count(),"memory_initial":initial_memory,"memory_before_fixture":pre_fixture_memory,"memory_after_fixture_and_bake":post_fixture_memory,"memory_before_sample":memory_before,"memory_after_sample":_memory(),"memory_policy":"rigs and VAT data coexist in every mode, including empty normal-city case; compare incremental preparation, not hidden-mode VRAM savings","fixture":fixture_metrics,"state_before":before,"state_after":after,"checkpoint_unchanged":saved_unchanged,"layout":_serialized_layout(),"methodology":methodology}
	result["qa_read_only_checkpoint_guard"] = true
	game.set_process(false)
	game.set_physics_process(false)
	animate_fixture = false
	if capture:
		# Capture a common exact baked keyframe, outside timed samples. The
		# measured run above remains continuous; this is only visual evidence.
		fixture.set_time(.4)
		result["capture_pose_seconds"] = .4
		await RenderingServer.frame_post_draw
		var picture := viewport.get_texture().get_image()
		if picture!=null and not picture.is_empty(): picture.save_png("user://vat_city_"+label+".png")
	if not saved_unchanged:
		_fail("copied checkpoint was modified despite disabled ledger persistence")
		return
	var destination := "user://vat_city_"+label+".json"
	var file := FileAccess.open(destination,FileAccess.WRITE)
	if file==null:
		_fail("could not open result JSON")
		return
	file.store_string(JSON.stringify(result,"\t"))
	file.close()
	results.append(result)
	print("VAT CITY COMPLETE | ",JSON.stringify(result))

func _process(delta: float) -> bool:
	var now := Time.get_ticks_usec()
	if collecting and last_frame_usec>0: frame_samples.append(float(now-last_frame_usec)/1000.0)
	last_frame_usec = now
	if animate_fixture and fixture!=null:
		var elapsed: float = fixture.tick(delta)
		if collecting: animation_samples.append(elapsed)
	return false

func _record_main_cpu(kind: String,elapsed_ms: float) -> void:
	if kind=="physics": total_physics_calls += 1
	if not collecting: return
	if kind=="physics": physics_samples.append(elapsed_ms)
	else: process_samples.append(elapsed_ms)

func _serialized_layout() -> Dictionary:
	var result := {"home_id":layout.home_id,"front_width_m":layout.front_width_m,"pattern":layout.pattern,"anchor_shift_m":layout.anchor_shift_m,"normal_offset_m":layout.normal_offset_m,"minimum_body_separation_m":layout.spacing_m,"policy":layout.placement_policy,"camera_position":[camera.global_position.x,camera.global_position.y,camera.global_position.z],"camera_fov":camera.fov,"positions":[],"projected_head_foot_y_pixels":[],"projected_body_rects":[]}
	for rect in layout.projected_body_rects: result.projected_body_rects.append([rect.position.x,rect.position.y,rect.size.x,rect.size.y])
	for transform in layout.placements:
		var at: Vector3 = transform.origin
		result.positions.append([at.x,at.y,at.z])
		var head := camera.unproject_position(at+Vector3.UP*1.78)
		var foot := camera.unproject_position(at)
		result.projected_head_foot_y_pixels.append([head.y,foot.y])
	return result

func _state() -> Dictionary:
	var ledger = game.business.ledger
	var chapter: Dictionary = ledger.life_data.get("adaptation",{})
	return {"cash":ledger.cash,"stock":ledger.stock.duplicate(),"stage":ledger.stage,"investment_complete":bool(chapter.get("investment_complete",false)),"investment_stage":String(chapter.get("investment_stage","")),"pedestrians":game.monte_pedestrians.walkers.size(),"local_pedestrians":game.monte_pedestrians.local_walkers.size(),"vehicles":game.monte_services.vehicles.size(),"graph_points":game.monte_pedestrians.graph.get_point_count(),"world_human_adapters":get_nodes_in_group("mycity_humanoid_visuals").size(),"minutes":game.business.life.state.get("minutes",0),"day":game.business.life.state.get("day",0)}

func _memory() -> Dictionary:
	return {"static_bytes":int(Performance.get_monitor(Performance.MEMORY_STATIC)),"video_bytes_monitor":int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),"texture_bytes_monitor":int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),"buffer_bytes_monitor":int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)),"caveat":"renderer-provided counters; zero may mean unsupported, not zero physical usage; not per-mode exclusive residency"}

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
	var result := {"count":sorted.size(),"mean_ms":mean,"p50_ms":sorted[int((sorted.size()-1)*.5)],"p95_ms":sorted[int((sorted.size()-1)*.95)],"p99_ms":sorted[int((sorted.size()-1)*.99)],"max_ms":sorted.back(),"over_33ms":over33,"over_50ms":over50}
	if frame_rate: result.mean_fps = 1000.0/mean if mean>0.0 else 0.0
	return result

func _fail(message: String) -> void:
	failed = true
	collecting = false
	animate_fixture = false
	if is_instance_valid(game):
		game.set_process(false)
		game.set_physics_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	printerr("VAT CITY FAIL: ",message)
	quit(1)
