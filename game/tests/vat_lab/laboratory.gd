extends SceneTree
# Independent native-resolution laboratory. This script never loads a ledger,
# creates Main, writes a gameplay save, or captures the player's mouse.
const ModelFixture = preload("res://tests/vat_lab/model_fixture.gd")
const PROFILE := "/MyCityReview/VATLaboratory"
const CAPTURE_TIME := .4
var viewport: SubViewport
var stage: Node3D
var camera: Camera3D
var fixture
var seconds := 12.0
var warmup_seconds := 4.0
var smoke := false
var setup_only := false
var animate_fixture := false
var collecting := false
var last_frame_usec := 0
var frame_samples: Array = []
var animation_samples: Array = []
var results: Array = []
var memory_stages: Dictionary = {}
var framing: Array = []
var native_size := Vector2i.ZERO
var failed := false
var image_gate: Dictionary = {}

func _initialize() -> void:
	root.hide()
	var directory := OS.get_user_data_dir().replace("\\","/").trim_suffix("/")
	if not directory.ends_with(PROFILE):
		_fail("requires the isolated VATLaboratory profile; actual="+directory)
		return
	if OS.get_cmdline_user_args().has("--vat-image-check-only"):
		_check_existing_images.call_deferred()
		return
	if DisplayServer.get_name()=="headless":
		_fail("requires the real Compatibility renderer; headless cannot validate skinning or VAT")
		return
	for arg in OS.get_cmdline_user_args():
		if String(arg).begins_with("--vat-lab-seconds="):
			seconds = clampf(String(arg).trim_prefix("--vat-lab-seconds=").to_float(),6.0,30.0)
		if arg in ["--vat-lab-smoke","--vat-smoke"]: smoke = true
		if arg in ["--vat-lab-setup-only","--vat-validate-only"]: setup_only = true
	if smoke:
		seconds = 1.0
		warmup_seconds = .5
	Engine.physics_ticks_per_second = 60
	seed(460812)
	_run.call_deferred()

func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	native_size = DisplayServer.screen_get_size()
	if native_size.x<=0 or native_size.y<=0:
		_fail("native display dimensions are unavailable")
		return
	viewport = SubViewport.new()
	viewport.size = native_size
	viewport.scaling_3d_scale = 1.0
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	stage = Node3D.new()
	stage.name = "VATNativeLaboratory"
	viewport.add_child(stage)
	_build_scene()
	await _wait(1.0)
	memory_stages["empty_before_models"] = _memory()
	if not setup_only: await _sample("empty_fresh","empty")
	await _capture("empty_reference")
	if failed: return
	fixture = ModelFixture.new()
	fixture.character_shadows = OS.get_cmdline_user_args().has("--vat-shadows")
	var layout: Array = []
	for i in range(6): layout.append(Transform3D(Basis.IDENTITY,Vector3((float(i)-2.5)*1.10,0,0)))
	var started := Time.get_ticks_usec()
	if not await fixture.setup(stage,layout):
		_fail(fixture.error)
		return
	await _wait(.5)
	memory_stages["six_rigs_ready_before_bake"] = _memory()
	print("VAT LAB rigs_ready_ms=",(Time.get_ticks_usec()-started)/1000.0)
	if not _check_framing(): return
	fixture.set_mode("static_original")
	fixture.set_time(CAPTURE_TIME)
	await _capture("original_material_pose")
	if failed: return
	started = Time.get_ticks_usec()
	if not await fixture.prepare_vat():
		_fail(fixture.error)
		return
	await _wait(.5)
	memory_stages["rigs_and_baked_representations_ready"] = _memory()
	print("VAT LAB bake_ready_ms=",(Time.get_ticks_usec()-started)/1000.0," metrics=",JSON.stringify(fixture.metrics()))
	for comparison in [{"name":"rig_common_pose","mode":"rig","time":CAPTURE_TIME},{"name":"vat_common_pose","mode":"vat","time":CAPTURE_TIME},{"name":"hybrid_common_pose","mode":"hybrid","time":CAPTURE_TIME},{"name":"static_baked_mesh_pose","mode":"static","time":CAPTURE_TIME},{"name":"rig_common_interpolated_pose","mode":"rig","time":.375},{"name":"vat_common_interpolated_pose","mode":"vat","time":.375}]:
		fixture.set_mode(comparison.mode)
		fixture.set_time(float(comparison.time))
		await _capture(comparison.name)
		if failed: return
	if setup_only or smoke:
		fixture.set_mode("vat")
		fixture.set_time(CAPTURE_TIME)
		for diagnostic in [{"id":1,"name":"albedo"},{"id":2,"name":"normals"},{"id":3,"name":"tangents"},{"id":4,"name":"uv1"}]:
			for surface in fixture.bake_data.surfaces:
				surface.material.set_shader_parameter("vat_debug_mode",int(diagnostic.id))
			await _capture("vat_debug_"+String(diagnostic.name))
			if failed: return
		for surface in fixture.bake_data.surfaces: surface.material.set_shader_parameter("vat_debug_mode",0)
	image_gate = _image_gate()
	_write_image_gate()
	if not bool(image_gate.get("passed",false)):
		_fail("rendered image gate rejected the VAT comparison; see vat_image_gate_results.json")
		return
	if not setup_only:
		# Original material/current animation LOD is an anchor to the shipped
		# path. The controlled rig/VAT cases use a shared PBR shader and 30 Hz
		# canonical body keys. ABBA controls ordering bias between those two.
		var cases: Array = [
			{"label":"static_baked_mesh","mode":"static"},
			{"label":"rig_current_original_material","mode":"rig_current"},
			{"label":"rig_control_A","mode":"rig"},
			{"label":"vat_B","mode":"vat"},
			{"label":"hybrid_2rig_4vat","mode":"hybrid"},
			{"label":"vat_B_reverse","mode":"vat"},
			{"label":"rig_control_A_reverse","mode":"rig"}
		]
		for case in cases:
			if failed: return
			await _sample(case.label,case.mode)
	_write_results()
	if fixture!=null: fixture.dispose()
	quit(1 if failed else 0)

func _build_scene() -> void:
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color("#242c39")
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("#d7e5ff")
	settings.ambient_light_energy = .65
	environment.environment = settings
	stage.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.name = "FixedLaboratorySun"
	sun.rotation_degrees = Vector3(-48,-24,0)
	sun.light_energy = 1.8
	sun.shadow_enabled = true
	stage.add_child(sun)
	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(18,16)
	floor.mesh = plane
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#999990")
	material.roughness = .95
	floor.material_override = material
	stage.add_child(floor)
	camera = Camera3D.new()
	camera.name = "FixedNativeCamera"
	camera.fov = 50
	camera.near = .1
	camera.far = 80
	stage.add_child(camera)
	camera.position = Vector3(0,1.55,7)
	camera.look_at(Vector3(0,.95,0),Vector3.UP)
	camera.current = true

func _check_framing() -> bool:
	for i in range(fixture.actors.size()):
		var actor = fixture.actors[i]
		var foot: Vector3 = actor.global_position
		var head: Vector3 = foot+Vector3.UP*1.84
		var bottom := camera.unproject_position(foot)
		var top := camera.unproject_position(head)
		var all_visible := true
		for y in [0.0,1.84]:
			for x in [-.45,.45]:
				var point := foot+Vector3(float(x),float(y),0)
				var pixel := camera.unproject_position(point)
				if not camera.is_position_in_frustum(point) or pixel.x<8 or pixel.x>native_size.x-8 or pixel.y<8 or pixel.y>native_size.y-8:
					all_visible = false
		framing.append({"actor":i,"foot_pixel":[bottom.x,bottom.y],"head_pixel":[top.x,top.y],"height_pixels":absf(bottom.y-top.y),"whole_body_visible":all_visible})
		if not all_visible:
			_fail("character %d is not entirely inside the native camera" % i)
			return false
	print("VAT LAB native_size=",native_size," framing=",JSON.stringify(framing))
	return true

func _sample(label: String,mode: String) -> void:
	if fixture!=null:
		if not fixture.set_mode(mode):
			_fail(fixture.error)
			return
		fixture.set_time(0.0)
	animate_fixture = fixture!=null
	await _wait(warmup_seconds)
	frame_samples.clear()
	animation_samples.clear()
	var before := _memory()
	var updates_before: int = fixture.pose_updates if fixture!=null else 0
	var started := Time.get_ticks_usec()
	last_frame_usec = started
	collecting = true
	await _wait(seconds)
	collecting = false
	var elapsed := float(Time.get_ticks_usec()-started)/1000000.0
	var metadata: Dictionary = fixture.metrics() if fixture!=null else {"mode":"empty_fresh","actor_count":0,"residency_note":"Measured before creating model or VAT resources."}
	metadata["pose_updates_in_sample"] = fixture.pose_updates-updates_before if fixture!=null else 0
	var result := {"label":label,"wall_seconds":elapsed,"frames":_stats(frame_samples,true),"animation_callback_cpu_ms":_stats(animation_samples),"draw_calls_last":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives_last":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),"memory_before":before,"memory_after":_memory(),"fixture":metadata}
	results.append(result)
	print("VAT LAB SAMPLE ",JSON.stringify(result))
	animate_fixture = false

func _process(delta: float) -> bool:
	var animation_ms := 0.0
	if animate_fixture and fixture!=null: animation_ms = fixture.tick(delta)
	if collecting:
		var now := Time.get_ticks_usec()
		if last_frame_usec>0: frame_samples.append(float(now-last_frame_usec)/1000.0)
		animation_samples.append(animation_ms)
		last_frame_usec = now
	return false

func _wait(duration: float) -> void:
	var deadline := Time.get_ticks_usec()+int(duration*1000000.0)
	while Time.get_ticks_usec()<deadline: await process_frame

func _capture(name: String) -> void:
	animate_fixture = false
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var picture := viewport.get_texture().get_image()
	if picture==null or picture.is_empty():
		_fail("capture is empty: "+name)
		return
	if picture.get_width()!=native_size.x or picture.get_height()!=native_size.y:
		_fail("capture dimensions do not match native display")
		return
	var code := picture.save_png("user://vat_lab_"+name+".png")
	if code!=OK: _fail("capture could not be written: "+name)

func _read_capture(name: String) -> Image:
	var path := "user://vat_lab_"+name+".png"
	if not FileAccess.file_exists(path): return null
	return Image.load_from_file(ProjectSettings.globalize_path(path))

func _image_gate() -> Dictionary:
	# Disk loading and CPU comparison run outside every measurement window.
	# Only numeric results survive this function; Image references are released.
	if framing.size()!=6: return {"passed":false,"error":"six framing records are required"}
	var background := _read_capture("empty_reference")
	var comparisons: Array = []
	var configurations: Array = [
		{"label":"original_vs_common_keyframe","left":"original_material_pose","right":"rig_common_pose","reject":false},
		{"label":"rig_vs_vat_keyframe","left":"rig_common_pose","right":"vat_common_pose","reject":true},
		{"label":"rig_vs_vat_between_keys","left":"rig_common_interpolated_pose","right":"vat_common_interpolated_pose","reject":false}
	]
	var passed := true
	for config in configurations:
		var reference := _read_capture(config.left)
		var candidate := _read_capture(config.right)
		if reference==null or candidate==null or reference.get_size()!=native_size or candidate.get_size()!=native_size:
			return {"passed":false,"error":"missing or incorrectly sized comparison image: "+String(config.label)}
		var comparison := _compare_rois(reference,candidate,background)
		comparison["label"] = config.label
		comparison["rejects_measurement_on_failure"] = config.reject
		comparison["interpretation"] = "Material translation report only" if config.label=="original_vs_common_keyframe" else ("Conservative rendered correctness gate" if config.reject else "Approximation between baked keys; zero pixel error is not required")
		comparisons.append(comparison)
		if bool(config.reject) and not bool(comparison.passed): passed = false
	return {"passed":passed,"threshold_normalized_mae":.08,"comparison_space":"decoded PNG RGB channels in [0,1], alpha ignored","background_mask_available":background!=null,"regions":"per-character head and torso/legs; no full-screen average dominated by background","comparisons":comparisons,"scope":"Gross appearance regression gate, not proof of identical rendering or perceptual quality."}

func _compare_rois(reference: Image,candidate: Image,background: Image) -> Dictionary:
	var regions: Array = []
	var maximum_head_mae := 0.0
	var maximum_body_mae := 0.0
	var passed := true
	var use_mask := background!=null and background.get_size()==native_size
	for record in framing:
		var head := Vector2(float(record.head_pixel[0]),float(record.head_pixel[1]))
		var height := float(record.height_pixels)
		var scale := height/300.0
		var definitions: Array = [
			{"name":"head","rect":Rect2i(Vector2i(roundi(head.x-28.0*scale),roundi(head.y+5.0*scale)),Vector2i(maxi(1,roundi(56.0*scale)),maxi(1,roundi(65.0*scale))))},
			{"name":"body","rect":Rect2i(Vector2i(roundi(head.x-height*.20),roundi(head.y+height*.23)),Vector2i(maxi(1,roundi(height*.40)),maxi(1,roundi(height*.65))))}
		]
		for definition in definitions:
			var rect: Rect2i = definition.rect.intersection(Rect2i(Vector2i.ZERO,native_size))
			var sum := 0.0
			var maximum := 0.0
			var pixels := 0
			for y in range(rect.position.y,rect.end.y):
				for x in range(rect.position.x,rect.end.x):
					var a := reference.get_pixel(x,y)
					var b := candidate.get_pixel(x,y)
					if use_mask:
						var empty := background.get_pixel(x,y)
						if _color_difference(a,empty)<.03 and _color_difference(b,empty)<.03: continue
					sum += absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b)
					maximum = maxf(maximum,_color_difference(a,b))
					pixels += 1
			var enough_pixels := pixels>=maxi(8,int(rect.get_area()*.02))
			var mae := sum/(float(pixels)*3.0) if pixels>0 else 1.0
			var within := enough_pixels and mae<=.08
			if not within: passed = false
			if definition.name=="head": maximum_head_mae = maxf(maximum_head_mae,mae)
			else: maximum_body_mae = maxf(maximum_body_mae,mae)
			regions.append({"actor":record.actor,"region":definition.name,"roi":[rect.position.x,rect.position.y,rect.size.x,rect.size.y],"mae_normalized":mae,"max_channel_difference":maximum,"foreground_pixels":pixels,"roi_pixels":rect.get_area(),"background_masked":use_mask,"enough_foreground_pixels":enough_pixels,"within_tolerance":within})
	return {"passed":passed,"maximum_head_mae":maximum_head_mae,"maximum_body_mae":maximum_body_mae,"regions":regions}

func _color_difference(a: Color,b: Color) -> float:
	return maxf(absf(a.r-b.r),maxf(absf(a.g-b.g),absf(a.b-b.b)))

func _write_image_gate() -> void:
	var file := FileAccess.open("user://vat_image_gate_results.json",FileAccess.WRITE)
	if file==null:
		_fail("could not write image gate results")
		return
	file.store_string(JSON.stringify(image_gate,"\t"))
	file.close()
	var compact: Array = []
	for comparison in image_gate.get("comparisons",[]):
		compact.append({"label":comparison.label,"passed":comparison.passed,"maximum_head_mae":comparison.maximum_head_mae,"maximum_body_mae":comparison.maximum_body_mae})
	print("VAT IMAGE GATE passed=",image_gate.get("passed",false)," comparisons=",JSON.stringify(compact))

func _check_existing_images() -> void:
	var metadata: Variant = JSON.parse_string(FileAccess.get_file_as_string("user://vat_laboratory_results.json"))
	if not metadata is Dictionary or not metadata.has("framing") or not metadata.has("native_display"):
		_fail("image-only check needs an earlier laboratory results JSON for framing")
		return
	framing = metadata.framing
	native_size = Vector2i(int(metadata.native_display[0]),int(metadata.native_display[1]))
	image_gate = _image_gate()
	_write_image_gate()
	quit(0 if bool(image_gate.get("passed",false)) and not failed else 1)

func _memory() -> Dictionary:
	return {"static_bytes":Performance.get_monitor(Performance.MEMORY_STATIC),"static_peak_bytes":Performance.get_monitor(Performance.MEMORY_STATIC_MAX),"render_video_bytes":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),"render_texture_bytes":Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED),"render_buffer_bytes":Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED),"nodes":get_node_count(),"resources":Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),"monitor_caveat":"Global process monitors, not isolated per-mode VRAM; reports may lag and driver accounting can be incomplete."}

func _stats(values: Array,frames: bool = false) -> Dictionary:
	if values.is_empty(): return {"count":0}
	var sorted := values.duplicate()
	sorted.sort()
	var sum := 0.0
	var over_33 := 0
	var over_50 := 0
	for value in sorted:
		sum += float(value)
		if value>33.333333: over_33 += 1
		if value>50.0: over_50 += 1
	var result := {"count":sorted.size(),"mean_ms":sum/sorted.size(),"p50_ms":sorted[mini(sorted.size()-1,int(sorted.size()*.50))],"p95_ms":sorted[mini(sorted.size()-1,int(sorted.size()*.95))],"p99_ms":sorted[mini(sorted.size()-1,int(sorted.size()*.99))],"max_ms":sorted.back(),"over_33ms":over_33,"over_50ms":over_50}
	if frames: result["mean_fps"] = 1000.0/float(result.mean_ms)
	return result

func _write_results() -> void:
	var summary := {"laboratory":"Six airport_worker.glb models; controlled current skinning versus baked VAT","smoke_test_only":smoke,"setup_only":setup_only,"profile":OS.get_user_data_dir(),"engine":Engine.get_version_info(),"display_server":DisplayServer.get_name(),"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"vendor":RenderingServer.get_video_adapter_vendor(),"native_display":[native_size.x,native_size.y],"viewport":[viewport.size.x,viewport.size.y],"scaling_3d_scale":viewport.scaling_3d_scale,"screen_dpi":DisplayServer.screen_get_dpi(),"screen_refresh_hz":DisplayServer.screen_get_refresh_rate(),"vsync":"disabled; uncapped offscreen renderer","hidden_window":true,"physics_hz":Engine.physics_ticks_per_second,"sample_seconds":seconds,"warmup_seconds":warmup_seconds,"capture_time_seconds":CAPTURE_TIME,"framing":framing,"image_gate":image_gate,"memory_preparation_stages":memory_stages,"fixture":fixture.metrics() if fixture!=null else {},"results":results,"interpretation":"A and B share canonical periodic body poses and a common PBR shader. rig_current uses original materials and the existing humanoid LOD; it is a separate production anchor. Static is a baked mesh without Skeleton. Both representations remain resident during timed cases. This laboratory alone does not demonstrate city performance or natural new animations."}
	var output := FileAccess.open("user://vat_laboratory_results.json",FileAccess.WRITE)
	if output==null:
		_fail("could not create laboratory results JSON")
		return
	output.store_string(JSON.stringify(summary,"\t"))
	output.close()
	print("VAT LAB COMPLETE output=",ProjectSettings.globalize_path("user://vat_laboratory_results.json"))

func _fail(message: String) -> void:
	failed = true
	printerr("VAT LAB FAILED: ",message)
	quit(1)
