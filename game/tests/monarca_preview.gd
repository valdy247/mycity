extends SceneTree
# Isolated native GLB viewer. No city, game saves, or procedural human adapter.
const MODEL := "res://characters/monarca/monarca_mobile.glb"
var turntable: Node3D
var mount: Node3D
var model: Node3D
var camera: Camera3D
var label: Label
var player: AnimationPlayer
var rig: Skeleton3D
var head_bone := -1
var idle_clip: StringName = &""
var walk_clip: StringName = &""
var loaded := false
var walking := false
var face_view := false
var body_distance := 3.0
var face_distance := .78
var warmup := 0.0
var previous_usec := 0
var samples: Array[float] = []
var measuring := false

class Controls extends Node:
	var key_action: Callable
	var wheel_action: Callable
	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed and not event.echo:
			key_action.call(event.physical_keycode if event.physical_keycode!=0 else event.keycode)
		elif event is InputEventMouseButton and event.pressed:
			if event.button_index==MOUSE_BUTTON_WHEEL_UP: wheel_action.call(-1)
			elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN: wheel_action.call(1)

func _initialize() -> void:
	_build.call_deferred()

func _build() -> void:
	root.title = "MyCity · Tu personaje"
	var stage := Node3D.new()
	root.add_child(stage)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#30363e")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#e9edf1")
	environment.environment.ambient_light_energy = .75
	stage.add_child(environment)
	for index in range(2):
		var light := DirectionalLight3D.new()
		light.rotation_degrees = Vector3(-32,-28 if index==0 else 145,0)
		light.light_energy = 1.05 if index==0 else .40
		light.shadow_enabled = false
		stage.add_child(light)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(8,8)
	var floor_node := MeshInstance3D.new()
	floor_node.mesh = floor_mesh
	floor_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("#555b62")
	floor_material.roughness = .95
	floor_node.material_override = floor_material
	stage.add_child(floor_node)
	turntable = Node3D.new()
	stage.add_child(turntable)
	mount = Node3D.new()
	turntable.add_child(mount)
	camera = Camera3D.new()
	camera.near = .025
	camera.far = 30.0
	stage.add_child(camera)
	camera.make_current()
	_set_camera()
	var canvas := CanvasLayer.new()
	stage.add_child(canvas)
	label = Label.new()
	label.position = Vector2(16,14)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size",18)
	label.add_theme_color_override("font_color",Color("#f4eee2"))
	label.add_theme_color_override("font_outline_color",Color("#15191f"))
	label.add_theme_constant_override("outline_size",5)
	canvas.add_child(label)
	label.text = "TU PERSONAJE\nPreparando personaje...\nEsc: salir"
	var controls := Controls.new()
	controls.key_action = _key_action
	controls.wheel_action = _wheel_action
	stage.add_child(controls)
	var benchmark := OS.get_cmdline_user_args().has("--benchmark")
	Engine.max_fps = 0 if benchmark else 60
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED if benchmark else DisplayServer.VSYNC_ENABLED)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not FileAccess.file_exists(MODEL):
		_fail("Missing local GLB: "+MODEL)
		return
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var error := document.append_from_file(ProjectSettings.globalize_path(MODEL),state)
	if error!=OK:
		_fail("GLB load error: "+str(error))
		return
	model = document.generate_scene(state) as Node3D
	if model==null:
		_fail("GLB scene could not be generated")
		return
	mount.add_child(model)
	for item in model.find_children("*","AnimationPlayer",true,false):
		var candidate := item as AnimationPlayer
		var candidate_idle := _find_clip(candidate,["quieto","idle"])
		var candidate_walk := _find_clip(candidate,["caminar","walk"])
		if not candidate_idle.is_empty() and not candidate_walk.is_empty():
			player = candidate
			idle_clip = candidate_idle
			walk_clip = candidate_walk
			break
	if player==null:
		_fail("Expected native Quieto/Idle and Caminar/Walk clips")
		return
	player.get_animation(idle_clip).loop_mode = Animation.LOOP_LINEAR
	player.get_animation(walk_clip).loop_mode = Animation.LOOP_LINEAR
	player.play(idle_clip)
	player.seek(0.0,true)
	player.pause()
	for item in model.find_children("*","Skeleton3D",true,false):
		var candidate := item as Skeleton3D
		if rig==null or candidate.get_bone_count()>rig.get_bone_count(): rig = candidate
	if rig!=null:
		rig.force_update_all_bone_transforms()
		head_bone = rig.find_bone("Head")
		if head_bone<0:
			for index in range(rig.get_bone_count()):
				var name := String(rig.get_bone_name(index)).to_lower().replace("_","").replace(":","")
				if name.ends_with("head"):
					head_bone = index
					break
	# Renderer registration must complete before measuring a skinned pose.
	await process_frame
	await process_frame
	var first := true
	var bounds := AABB()
	var baked_meshes := 0
	var sources := model.find_children("*","MeshInstance3D",true,false)
	for item in sources:
		var mesh := item as MeshInstance3D
		if mesh.mesh==null: continue
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for surface in range(mesh.mesh.get_surface_count()):
			var material := mesh.mesh.surface_get_material(surface) as BaseMaterial3D
			if material!=null: material.vertex_color_use_as_albedo = true
		var geometry: Mesh = mesh.mesh
		if mesh.get_skin_reference()!=null:
			var baked := mesh.bake_mesh_from_current_skeleton_pose()
			if baked==null:
				_fail("Standing skin bounds could not be measured")
				return
			geometry = baked
			baked_meshes += 1
		var relative := mount.global_transform.affine_inverse()*mesh.global_transform
		var box: AABB = relative*geometry.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
		mesh.custom_aabb = geometry.get_aabb().grow(.35)
	if first or not bounds.size.is_finite() or bounds.size.y<=.001:
		_fail("Character bounds are empty or invalid")
		return
	var factor := 1.8/bounds.size.y
	var anchor := Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
	mount.scale = Vector3.ONE*factor
	mount.position = -anchor*factor
	loaded = true
	_select_motion(false)
	face_view = OS.get_cmdline_user_args().has("--face-view")
	_set_camera()
	print("MONARCA READY | idle=",idle_clip," | walk=",walk_clip," | height=1.8 | one_time_skin_bakes=",baked_meshes," | profile=",OS.get_user_data_dir())
	var capture_body := OS.get_cmdline_user_args().has("--capture-once")
	var capture_face := OS.get_cmdline_user_args().has("--capture-face")
	if OS.get_cmdline_user_args().has("--face-review"):
		var review_ok := await _face_review()
		quit(0 if review_ok else 1)
		return
	if OS.get_cmdline_user_args().has("--motion-review"):
		var review_ok := await _motion_review()
		quit(0 if review_ok else 1)
		return
	if capture_body and not await _capture(false): return
	if capture_face and not await _capture(true): return
	if capture_body or capture_face:
		if not benchmark:
			quit(0)
			return
	if benchmark:
		_select_motion(true)
		warmup = 0.0
		previous_usec = 0
		measuring = true

func _find_clip(candidate: AnimationPlayer,terms: Array) -> StringName:
	for name in candidate.get_animation_list():
		for term in terms:
			if String(name).to_lower().contains(String(term)): return name
	return &""

func _select_motion(value: bool) -> void:
	if not loaded: return
	walking = value
	player.play(walk_clip if walking else idle_clip,.12)
	label.text = "TU PERSONAJE · %s\n1 Quieto · 2 Caminar · Espacio Cambiar\nA/D Girar · Z Rostro · Rueda Zoom · Esc Salir" % ("Caminar" if walking else "Quieto")

func _set_camera() -> void:
	if camera==null: return
	var target := Vector3(0,.95,0)
	var distance := body_distance
	camera.fov = 42.0
	if face_view:
		target = Vector3(0,1.66,0)
		if rig!=null and head_bone>=0:
			target = rig.to_global(rig.get_bone_global_pose(head_bone).origin)+Vector3.UP*.07
		distance = face_distance
		camera.fov = 32.0
	camera.position = target+Vector3(0,.05 if not face_view else .01,distance)
	camera.look_at(target)

func _key_action(key: Key) -> void:
	if key==KEY_ESCAPE:
		quit(0)
		return
	if not loaded or measuring: return
	match key:
		KEY_1: _select_motion(false)
		KEY_2: _select_motion(true)
		KEY_SPACE: _select_motion(not walking)
		KEY_Z:
			face_view = not face_view
			_set_camera()

func _wheel_action(direction: int) -> void:
	if not loaded or measuring: return
	if face_view: face_distance = clampf(face_distance*pow(1.12,direction),.35,1.8)
	else: body_distance = clampf(body_distance*pow(1.12,direction),1.8,6.0)
	_set_camera()

func _capture(close_face: bool) -> bool:
	face_view = close_face
	_set_camera()
	for frame in range(6): await process_frame
	await RenderingServer.frame_post_draw
	var path := "user://monarca_face.png" if close_face else "user://monarca_body.png"
	var error := root.get_texture().get_image().save_png(path)
	if error!=OK:
		_fail("PNG write error: "+str(error))
		return false
	print("MONARCA CAPTURE | ",ProjectSettings.globalize_path(path))
	return true

func _motion_review() -> bool:
	# Offline inspection only: freeze native animation phases and inspect skin
	# bounds. No readback or pose baking is added to the interactive viewer.
	var records: Array = []
	face_view = false
	_set_camera()
	label.text = "TU PERSONAJE · Revisión de caminata\nCuatro fases · Frente y perfil"
	player.play(walk_clip,0.0)
	player.pause()
	var length := player.get_animation(walk_clip).length
	for view in range(2):
		turntable.rotation.y = 0.0 if view==0 else PI*.5
		for index in range(4):
			player.seek(float(index)*length/4.0,true)
			rig.force_update_all_bone_transforms()
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			var path := "user://monarca_walk_%s_%d.png" % ["front" if view==0 else "side",index]
			var error := root.get_texture().get_image().save_png(path)
			if error!=OK:
				_fail("Motion PNG write error: "+str(error))
				return false
			var minimum := INF
			for item in model.find_children("*","MeshInstance3D",true,false):
				var mesh := item as MeshInstance3D
				var baked := mesh.bake_mesh_from_current_skeleton_pose()
				if baked!=null:
					var box: AABB = mesh.global_transform*baked.get_aabb()
					minimum = minf(minimum,box.position.y)
			records.append({"view":view,"phase":float(index)/4.0,"minimum_y":minimum})
	var report := FileAccess.open("user://monarca_motion_review.json",FileAccess.WRITE)
	if report==null:
		_fail("Motion report could not be saved")
		return false
	report.store_string(JSON.stringify(records,"  "))
	print("MONARCA MOTION REVIEW | ",JSON.stringify(records))
	return true

func _face_review() -> bool:
	face_view = true
	player.play(idle_clip,0.0)
	player.seek(0.0,true)
	player.pause()
	label.text = "TU PERSONAJE · Revisión del rostro\nFrente · Tres cuartos · Perfiles"
	var views := {"front":0.0,"quarter":PI*.25,"right":PI*.5,"left":-PI*.5}
	for name in views:
		turntable.rotation.y = views[name]
		_set_camera()
		for frame in range(4): await process_frame
		await RenderingServer.frame_post_draw
		var path := "user://personal_face_%s.png" % name
		var error := root.get_texture().get_image().save_png(path)
		if error!=OK:
			_fail("Face PNG write error: "+str(error))
			return false
		print("PERSONAL FACE CAPTURE | ",ProjectSettings.globalize_path(path))
	return true

func _fail(message: String) -> void:
	printerr("MONARCA PREVIEW ERROR: ",message)
	label.text = "TU PERSONAJE\nNo se pudo preparar el personaje.\nEsc: salir"
	if OS.get_cmdline_user_args().has("--capture-once") or OS.get_cmdline_user_args().has("--capture-face") or OS.get_cmdline_user_args().has("--benchmark") or OS.get_cmdline_user_args().has("--motion-review") or OS.get_cmdline_user_args().has("--face-review"):
		quit(1)

func _process(delta: float) -> bool:
	if not loaded: return false
	if not measuring and root.has_focus():
		var direction := float(Input.is_physical_key_pressed(KEY_A))-float(Input.is_physical_key_pressed(KEY_D))
		if not is_zero_approx(direction):
			turntable.rotate_y(direction*delta*1.5)
			if face_view: _set_camera()
	if not measuring: return false
	warmup += delta
	var now := Time.get_ticks_usec()
	if warmup>3.0 and previous_usec>0: samples.append(float(now-previous_usec)/1000.0)
	previous_usec = now
	if samples.size()<180: return false
	var total := 0.0
	for sample in samples: total += sample
	samples.sort()
	print("MONARCA BENCHMARK | ",JSON.stringify({"scope":"isolated_studio_only","motion":"Caminar","view":"face" if face_view else "body","frames":samples.size(),"mean_ms":total/samples.size(),"p95_ms":samples[ceili(samples.size()*.95)-1],"draws":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"triangles":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),"memory_static_bytes":Performance.get_monitor(Performance.MEMORY_STATIC)}))
	measuring = false
	quit(0)
	return false
