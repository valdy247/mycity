extends Node3D
# Standalone traffic rendering benchmark. The approved source GLB is read-only.
const MODEL := "res://characters/local/fiesta/Patrulla_PNR_666.glb"
const COUNTS := [10,25,50,100,200]
const MAX_CARS := 200
const LANES := 8
const TRACK := 170.0
const RADIUS := .298
const LOD_DIST := [12.0,30.0,75.0]
const LOD_HYSTERESIS := 2.0
var proxy_material: StandardMaterial3D
var traffic_siren: ArrayMesh
const WHEEL_NAMES := ["Wheel_FL","Wheel_FR","Wheel_RL","Wheel_RR"]
var levels: Array[ArrayMesh] = []
var wheel_levels: Array = []
var wheel_centers: Array[Vector3] = []
var triangles: Array[int] = []
var batches: Array = []
var normal_cars: Array[Node3D] = []
var normal_wheels: Array = []
var car_transforms: Array[Transform3D] = []
var car_tiers := PackedInt32Array()
var forced_lod := -1
var lod_button: Button
var lod_counts := PackedInt32Array([0,0,0,0])
var count := 25
var optimized := true
var frozen := false
var elapsed := 0.0
var camera: Camera3D
var sun: DirectionalLight3D
var stats: Label
var message: Label
var mode_button: Button
var pause_button: Button
var run_button: Button
var anchor := Vector3.ZERO
var yaw := .90
var pitch := .35
var distance := 30.0
var dragging := false
var refresh := 0.0
var stats_time := 0.0
var frames := 0
var frame_seconds := 0.0
var displayed_fps := 0.0
var ready_to_run := false
var load_ms := 0
var build_ms := 0
var benchmark := false
var bench_index := 0
var bench_elapsed := 0.0
var bench_frames: Array[float] = []
var bench_rows: Array[String] = []
var bench_triangles := 0.0
var bench_draws := 0.0
var bench_primitives := 0.0
var bench_samples := 0
var bench_previous_frozen := false
var last_frame_us := 0
var bench_ram := 0.0
var bench_vram := 0.0

func _ready() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_environment()
	_ui()
	_update_camera()
	await get_tree().process_frame
	var start := Time.get_ticks_msec()
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	state.handle_binary_image = 3
	if not FileAccess.file_exists(MODEL) or doc.append_from_file(ProjectSettings.globalize_path(MODEL),state)!=OK:
		message.text = "Falta Patrulla_PNR_666.glb en characters/local/fiesta."
		return
	var source := doc.generate_scene(state) as Node3D
	if source==null:
		message.text = "No se pudo cargar el modelo."
		return
	add_child(source)
	source.hide()
	load_ms = Time.get_ticks_msec()-start
	message.text = "Preparando niveles de detalle y recursos compartidos..."
	await get_tree().process_frame
	start = Time.get_ticks_msec()
	_prepare_meshes(source)
	source.free()
	if levels.is_empty() or levels[0].get_surface_count()==0:
		message.text = "No se pudo preparar la geometría."
		return
	_build_batches()
	build_ms = Time.get_ticks_msec()-start
	car_transforms.resize(MAX_CARS)
	car_tiers.resize(MAX_CARS)
	car_tiers.fill(-1)
	ready_to_run = true
	last_frame_us = Time.get_ticks_usec()
	_apply_settings()
	message.text = "Listo. Mismo tráfico y cámara para comparar ambos modos. VSync desactivado."
	print("MyCity Traffic Lab | load ms ",load_ms," | prepare ms ",build_ms," | tris ",triangles)

func _environment() -> void:
	var w := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#aebac7")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#e2e8f0")
	e.ambient_light_energy = .65
	w.environment = e
	add_child(w)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48,-35,0)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	add_child(sun)
	_box(Vector3(0,-.12,0),Vector3(100,.2,220),Color("#797b77"))
	_box(Vector3(0,-.015,0),Vector3(28,.035,TRACK+12),Color("#40464d"))
	for lane in range(1,LANES):
		var x := (float(lane)-4.0)*3.3
		for z in range(-80,81,8):
			_box(Vector3(x,.008,float(z)),Vector3(.09,.008,3.0),Color("#dedbd2"))
	for x in [-14.1,14.1]:
		_box(Vector3(x,.04,0),Vector3(.18,.10,TRACK+12),Color("#c0bcb1"))
	camera = Camera3D.new()
	camera.near = .08
	camera.far = 350.0
	add_child(camera)
	camera.make_current()

func _box(p: Vector3,size: Vector3,color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.position = p

func _ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	layer.add_child(panel)
	panel.position = Vector2(12,12)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#141d28ed")
	style.set_corner_radius_all(8)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel",style)
	var col := VBoxContainer.new()
	panel.add_child(col)
	var title := Label.new()
	title.text = "MYCITY  /  TRÁFICO V2.1"
	title.add_theme_font_size_override("font_size",18)
	col.add_child(title)
	var counts := HBoxContainer.new()
	col.add_child(counts)
	for n in COUNTS:
		_button(counts,str(n),_set_count.bind(n))
	mode_button = _button(col,"Optimización: ACTIVADA",_toggle_mode)
	lod_button = _button(col,"LOD: automático",_cycle_lod)
	pause_button = _button(col,"Pausar tráfico",_toggle_pause)
	var views := HBoxContainer.new()
	col.add_child(views)
	_button(views,"Calle",_street_view)
	_button(views,"Panorámica",_overview)
	run_button = _button(col,"Benchmark automático · CSV",_start_benchmark)
	stats = Label.new()
	stats.add_theme_font_size_override("font_size",15)
	col.add_child(stats)
	message = Label.new()
	message.text = "Cargando modelo..."
	message.custom_minimum_size.x = 340
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(message)
	var help := Label.new()
	help.text = "1–5: cantidad · O: optimizar · P: pausa\nL: inspeccionar cada LOD\nRueda: zoom · clic derecho: girar\nWASD: mover vista · Q/E: altura"
	col.add_child(help)

func _button(parent: Control,caption: String,action: Callable) -> Button:
	var b := Button.new()
	b.text = caption
	b.focus_mode = Control.FOCUS_NONE
	parent.add_child(b)
	b.pressed.connect(action)
	return b

# Bake the closed vehicle into material-compatible surface groups.
# Keep all four wheels separate, using transforms relative to their pivots.
func _prepare_meshes(source: Node3D) -> void:
	var groups: Array = [{},{},{},{},{}]
	var exteriors: Array = [{},{},{},{},{}]
	var protected_shell: Dictionary = {}
	var glass_materials: Dictionary = {}
	var is_vaz := source.find_child("VAZ_Rig",true,false)!=null
	var wheel_nodes: Array[Node3D] = []
	for label in WHEEL_NAMES:
		var wheel := source.find_child(label,true,false) as Node3D
		wheel_nodes.append(wheel)
		wheel_centers.append(source.to_local(wheel.global_position) if wheel!=null else Vector3.ZERO)
	var inverse := source.global_transform.affine_inverse()
	for item in source.find_children("*","MeshInstance3D",true,false):
		var inst := item as MeshInstance3D
		if not (inst.mesh is ArrayMesh): continue
		var source_mesh := inst.mesh as ArrayMesh
		var slot := 0
		for i in range(4):
			if wheel_nodes[i]!=null and (wheel_nodes[i]==inst or wheel_nodes[i].is_ancestor_of(inst)):
				slot = i+1
				break
		var transform_value := inverse*inst.global_transform
		if slot>0: transform_value.origin -= wheel_centers[slot-1]
		var lower := String(inst.name).to_lower()
		var interior := slot==0 and (lower.begins_with("detalle_") or lower.begins_with("interior") or lower.begins_with("mampara") or lower.begins_with("marco lateral") or lower.begins_with("cierre maletero") or lower.begins_with("bandeja trasera") or lower.begins_with("panel lateral trasero"))
		for surf in range(inst.mesh.get_surface_count()):
			if source_mesh.surface_get_primitive_type(surf)!=Mesh.PRIMITIVE_TRIANGLES: continue
			var mat := inst.get_active_material(surf)
			var arrays := inst.mesh.surface_get_arrays(surf)
			# Same material and vertex channels only; preserve normals/UVs.
			var channels := ""
			for i in range(Mesh.ARRAY_MAX):
				if arrays[i]!=null and arrays[i].size()>0: channels += str(i)+","
			var key := str(mat.get_instance_id() if mat!=null else 0)+":"+channels
			_append_surface(groups[slot],key,inst.mesh,surf,transform_value,mat)
			var mat_name := String(mat.resource_name).to_lower() if mat!=null else ""
			var cabin_surface := mat_name.begins_with("interior") or mat_name=="blackback" or mat_name=="panel" or mat_name.begins_with("vinilo")
			var costly_siren := is_vaz and lower.begins_with("sirena")
			# Chassis/engine geometry is invisible on closed traffic cars.
			var hidden_mechanics := is_vaz and (lower.begins_with("frame") or lower=="stab" or lower=="floor")
			if not interior and not cabin_surface and not costly_siren and not hidden_mechanics:
				var exterior_mat := mat
				if mat is BaseMaterial3D and (mat_name.contains("windows glass") or lower.begins_with("windows")) and (mat as BaseMaterial3D).transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
					var material_id := mat.get_instance_id()
					if not glass_materials.has(material_id):
						var opaque := mat.duplicate() as BaseMaterial3D
						opaque.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
						opaque.albedo_texture = null
						opaque.albedo_color = Color("#404a50")
						opaque.metallic = .1
						opaque.roughness = .32
						glass_materials[material_id] = opaque
					exterior_mat = glass_materials[material_id]
				var exterior_key := str(exterior_mat.get_instance_id() if exterior_mat!=null else 0)+":"+channels
				# Keep the original connected outer skin exactly. ImporterMesh
				# can collapse the thin, disconnected panels in a merged paint
				# surface (hood/trunk/doors), leaving holes in the vehicle.
				var protect := is_vaz and slot==0 and (mat_name.begins_with("paint_body") or mat_name.contains("windows glass") or lower=="hood" or lower=="trunk" or lower.begins_with("windows") or lower=="pnr" or lower=="666" or lower=="registr")
				if protect:
					_append_surface(protected_shell,exterior_key,inst.mesh,surf,transform_value,exterior_mat)
				else:
					_append_surface(exteriors[slot],exterior_key,inst.mesh,surf,transform_value,exterior_mat)
	var full: Array[ArrayMesh] = []
	var outside: Array[ArrayMesh] = []
	for slot in range(5):
		full.append(_commit_groups(groups[slot]))
		outside.append(_commit_groups(exteriors[slot]))
	var lod_sources: Array[ImporterMesh] = []
	for mesh in outside: lod_sources.append(_generate_lod_source(mesh))
	var shell := _commit_groups(protected_shell)
	if is_vaz: traffic_siren = _simple_siren()
	for tier in range(4):
		var body: ArrayMesh = full[0]
		if tier>0:
			if tier==3 and is_vaz:
				body = _far_vaz()
			else:
				body = _simplified(outside[0],lod_sources[0],[1.0,.24,.075,.025][tier])
				if is_vaz:
					_append_mesh_surfaces(body,shell)
					_append_mesh_surfaces(body,traffic_siren)
		levels.append(body)
		var parts: Array[ArrayMesh] = []
		var total := _mesh_triangles(body)
		var simple_wheel: ArrayMesh = null
		if tier>0 and is_vaz: simple_wheel = _simple_wheel([32,24,12,10][tier])
		for slot in range(1,5):
			var wheel_mesh: ArrayMesh = full[slot]
			if tier>0:
				wheel_mesh = simple_wheel if simple_wheel!=null else _simplified(outside[slot],lod_sources[slot],[1.0,.24,.075,.025][tier])
			parts.append(wheel_mesh)
			total += _mesh_triangles(wheel_mesh)
		wheel_levels.append(parts)
		triangles.append(total)

func _append_mesh_surfaces(target: ArrayMesh,part: ArrayMesh) -> void:
	for surf in range(part.get_surface_count()):
		target.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,part.surface_get_arrays(surf))
		target.surface_set_material(target.get_surface_count()-1,part.surface_get_material(surf))

func _proxy_tool() -> SurfaceTool:
	if proxy_material==null:
		proxy_material = StandardMaterial3D.new()
		proxy_material.vertex_color_use_as_albedo = true
		proxy_material.vertex_color_is_srgb = true
		proxy_material.roughness = .67
		proxy_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(proxy_material)
	return st

func _tri(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,normal: Vector3,color: Color) -> void:
	# Godot front faces use clockwise winding. Keep lighting consistent.
	var n := normal.normalized()
	var points := [a,c,b] if (b-a).cross(c-a).dot(n)>0.0 else [a,b,c]
	for point in points:
		st.set_normal(n)
		st.set_color(color)
		st.add_vertex(point)

func _quad(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,normal: Vector3,color: Color) -> void:
	_tri(st,a,b,c,normal,color)
	_tri(st,a,c,d,normal,color)

func _proxy_box(st: SurfaceTool,center: Vector3,size: Vector3,color: Color) -> void:
	var h := size*.5
	var a := center+Vector3(-h.x,-h.y,-h.z)
	var b := center+Vector3(h.x,-h.y,-h.z)
	var c := center+Vector3(h.x,h.y,-h.z)
	var d := center+Vector3(-h.x,h.y,-h.z)
	var e := a+Vector3(0,0,size.z)
	var f := b+Vector3(0,0,size.z)
	var g := c+Vector3(0,0,size.z)
	var j := d+Vector3(0,0,size.z)
	_quad(st,a,b,c,d,Vector3.FORWARD,color)
	_quad(st,f,e,j,g,Vector3.BACK,color)
	_quad(st,e,a,d,j,Vector3.LEFT,color)
	_quad(st,b,f,g,c,Vector3.RIGHT,color)
	_quad(st,d,c,g,j,Vector3.UP,color)
	_quad(st,e,f,b,a,Vector3.DOWN,color)

func _simple_siren() -> ArrayMesh:
	var st := _proxy_tool()
	_proxy_box(st,Vector3(0,1.416,-.07),Vector3(.28,.04,.27),Color("#888e95"))
	_proxy_box(st,Vector3(-.068,1.502,-.07),Vector3(.108,.14,.19),Color("#164bab"))
	_proxy_box(st,Vector3(.068,1.502,-.07),Vector3(.108,.14,.19),Color("#b62b2e"))
	return st.commit()

func _simple_wheel(segments: int) -> ArrayMesh:
	var st := _proxy_tool()
	var rubber := Color("#232427")
	var steel := Color("#85878a")
	var hub := Color("#b3b6b6")
	# Tire ring, a slightly inset steel face and raised hub, all one draw surface.
	for i in range(segments):
		var a := TAU*float(i)/float(segments)
		var b := TAU*float(i+1)/float(segments)
		var u := Vector3(0,cos(a),sin(a))
		var v := Vector3(0,cos(b),sin(b))
		var normal := (u+v).normalized()
		_quad(st,u*.298+Vector3.LEFT*.092,v*.298+Vector3.LEFT*.092,v*.298+Vector3.RIGHT*.092,u*.298+Vector3.RIGHT*.092,normal,rubber)
		for side: float in [-1.0,1.0]:
			var axis: Vector3 = Vector3.RIGHT*float(side)
			_quad(st,u*.298+axis*.092,v*.298+axis*.092,v*.211+axis*.105,u*.211+axis*.105,axis,rubber)
			_quad(st,u*.211+axis*.105,v*.211+axis*.105,v*.082+axis*.113,u*.082+axis*.113,axis,steel)
			_tri(st,u*.082+axis*.113,v*.082+axis*.113,axis*.118,axis,hub)
	return st.commit()

func _far_vaz() -> ArrayMesh:
	# Only for distant traffic. Dimensions sampled from the actual VAZ master.
	# Closed silhouette, dark opaque windows, lights and simple wheel arches.
	var st := _proxy_tool()
	var white := Color("#e5e6e3")
	var dark := Color("#41494e")
	var chrome := Color("#a9adb0")
	# z, width, lower edge, upper edge. Cut the side profile around the axles.
	var sections := [
		Vector4(-2.03,.72,.34,.79),Vector4(-1.86,.80,.30,.89),
		Vector4(-1.77,.81,.41,.89),Vector4(-1.66,.82,.54,.90),Vector4(-1.495,.83,.60,.90),Vector4(-1.33,.82,.54,.90),Vector4(-1.22,.81,.41,.90),
		Vector4(-1.10,.82,.29,.90),Vector4(.69,.83,.29,.88),
		Vector4(.76,.82,.41,.88),Vector4(.87,.82,.54,.88),Vector4(1.026,.83,.60,.88),Vector4(1.19,.82,.54,.88),Vector4(1.30,.81,.41,.88),
		Vector4(1.40,.80,.30,.87),Vector4(1.94,.77,.32,.82),Vector4(2.04,.72,.35,.76)]
	for i in range(sections.size()-1):
		var a: Vector4 = sections[i]
		var b: Vector4 = sections[i+1]
		_quad(st,Vector3(-a.y,a.w,a.x),Vector3(a.y,a.w,a.x),Vector3(b.y,b.w,b.x),Vector3(-b.y,b.w,b.x),Vector3.UP,white)
		for side: float in [-1.0,1.0]:
			_quad(st,Vector3(a.y*side,a.z,a.x),Vector3(b.y*side,b.z,b.x),Vector3(b.y*side,b.w,b.x),Vector3(a.y*side,a.w,a.x),Vector3.RIGHT*side,white)
	var front: Vector4 = sections[0]
	var back: Vector4 = sections[sections.size()-1]
	_quad(st,Vector3(-front.y,front.z,front.x),Vector3(front.y,front.z,front.x),Vector3(front.y,front.w,front.x),Vector3(-front.y,front.w,front.x),Vector3.FORWARD,white)
	_quad(st,Vector3(-back.y,back.z,back.x),Vector3(back.y,back.z,back.x),Vector3(back.y,back.w,back.x),Vector3(-back.y,back.w,back.x),Vector3.BACK,white)
	# Trapezoidal cabin and roof, with opaque windows and thin white pillars.
	var fl := Vector3(-.75,.90,-1.05)
	var fr := Vector3(.75,.90,-1.05)
	var rl := Vector3(-.74,.88,1.31)
	var rr := Vector3(.74,.88,1.31)
	var ftl := Vector3(-.63,1.32,-.58)
	var ftr := Vector3(.63,1.32,-.58)
	var rtl := Vector3(-.62,1.32,.83)
	var rtr := Vector3(.62,1.32,.83)
	_quad(st,fl,fr,ftr,ftl,Vector3(0,.55,-.83),dark)
	_quad(st,rr,rl,rtl,rtr,Vector3(0,.55,.83),dark)
	_quad(st,fl,rl,rtl,ftl,Vector3(-.95,.3,0),dark)
	_quad(st,rr,fr,ftr,rtr,Vector3(.95,.3,0),dark)
	_quad(st,ftl,ftr,rtr,rtl,Vector3.UP,white)
	_proxy_box(st,Vector3(0,1.365,.12),Vector3(1.28,.064,1.48),white)
	for side: float in [-1.0,1.0]:
		_proxy_box(st,Vector3(side*.69,1.11,.19),Vector3(.075,.43,.075),white)
		_proxy_box(st,Vector3(side*.70,1.11,.90),Vector3(.10,.40,.17),white)
		_proxy_box(st,Vector3(side*.55,.70,-2.045),Vector3(.24,.18,.026),Color("#e7e3cf"))
		_proxy_box(st,Vector3(side*.59,.68,2.045),Vector3(.23,.16,.026),Color("#a72928"))
	_proxy_box(st,Vector3(0,.57,-2.047),Vector3(.97,.23,.025),dark)
	_proxy_box(st,Vector3(0,.39,-2.08),Vector3(1.59,.10,.13),chrome)
	_proxy_box(st,Vector3(0,.39,2.08),Vector3(1.59,.10,.13),chrome)
	var mesh := st.commit()
	_append_mesh_surfaces(mesh,traffic_siren)
	return mesh

func _append_surface(group: Dictionary,key: String,mesh: Mesh,surf: int,relative: Transform3D,mat: Material) -> void:
	if not group.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		group[key] = {"tool":st,"material":mat}
	var tool: SurfaceTool = group[key].tool
	tool.append_from(mesh,surf,relative)

func _commit_groups(group: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for entry in group.values():
		var st: SurfaceTool = entry.tool
		st.set_material(entry.material)
		st.commit(mesh)
	return mesh

func _mesh_triangles(mesh: ArrayMesh) -> int:
	var total := 0
	for surf in range(mesh.get_surface_count()):
		var a := mesh.surface_get_arrays(surf)
		var idx: Variant = a[Mesh.ARRAY_INDEX]
		total += int((idx.size() if idx!=null and idx.size()>0 else a[Mesh.ARRAY_VERTEX].size())/3)
	return total

func _generate_lod_source(mesh: ArrayMesh) -> ImporterMesh:
	var importer := ImporterMesh.new()
	for surf in range(mesh.get_surface_count()):
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES,mesh.surface_get_arrays(surf),[],{},mesh.surface_get_material(surf))
	if mesh.get_surface_count()>0: importer.generate_lods(60.0,25.0,[])
	return importer

func _simplified(mesh: ArrayMesh,importer: ImporterMesh,ratio: float) -> ArrayMesh:
	if mesh.get_surface_count()==0: return mesh
	var result := ArrayMesh.new()
	for surf in range(importer.get_surface_count()):
		var arrays := importer.get_surface_arrays(surf)
		var original: Variant = arrays[Mesh.ARRAY_INDEX]
		var original_count: int = original.size() if original!=null and original.size()>0 else arrays[Mesh.ARRAY_VERTEX].size()
		var goal := maxf(12.0,float(original_count)*ratio)
		var best := PackedInt32Array()
		var best_error := absf(log(maxf(1.0,float(original_count))/goal))
		for lod in range(importer.get_surface_lod_count(surf)):
			var indices := importer.get_surface_lod_indices(surf,lod)
			if indices.size()<3: continue
			var error := absf(log(float(indices.size())/goal))
			if error<best_error:
				best = indices
				best_error = error
		if not best.is_empty(): arrays[Mesh.ARRAY_INDEX] = best
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		result.surface_set_material(result.get_surface_count()-1,importer.get_surface_material(surf))
	return result

func _build_batches() -> void:
	for tier in range(4):
		var group: Array[MultiMeshInstance3D] = []
		group.append(_batch(levels[tier],tier))
		for wheel in wheel_levels[tier]:
			group.append(_batch(wheel,tier))
		batches.append(group)

func _batch(mesh: ArrayMesh,tier: int) -> MultiMeshInstance3D:
	var inst := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = MAX_CARS
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-25,-3,-95),Vector3(50,10,190))
	inst.multimesh = mm
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if tier==0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
	return inst

func _normal_instance() -> void:
	var root := Node3D.new()
	add_child(root)
	var body := MeshInstance3D.new()
	body.mesh = levels[0]
	root.add_child(body)
	var wheels: Array[MeshInstance3D] = []
	for j in range(4):
		var wheel := MeshInstance3D.new()
		wheel.mesh = wheel_levels[0][j]
		wheel.position = wheel_centers[j]
		root.add_child(wheel)
		wheels.append(wheel)
	normal_cars.append(root)
	normal_wheels.append(wheels)

func _apply_settings() -> void:
	if not ready_to_run: return
	if not optimized:
		while normal_cars.size()<count: _normal_instance()
	for i in range(normal_cars.size()):
		normal_cars[i].visible = not optimized and i<count
	for tier in range(4):
		for batch in batches[tier]:
			batch.visible = optimized
			batch.multimesh.visible_instance_count = 0
	mode_button.text = "Optimización: "+("ACTIVADA" if optimized else "DESACTIVADA")
	pause_button.text = "Reanudar tráfico" if frozen else "Pausar tráfico"
	refresh = 1.0
	car_tiers.fill(-1)
	_render_traffic()

func _set_count(value: int) -> void:
	if not ready_to_run or benchmark: return
	count = value
	_apply_settings()

func _toggle_mode() -> void:
	if not ready_to_run or benchmark: return
	optimized = not optimized
	forced_lod = -1
	lod_button.text = "LOD: automático"
	_apply_settings()

func _cycle_lod() -> void:
	if not ready_to_run or benchmark: return
	forced_lod = -1 if forced_lod>=3 else forced_lod+1
	if forced_lod>=0: optimized = true
	lod_button.text = "LOD: automático" if forced_lod<0 else "LOD: inspección "+str(forced_lod)
	_apply_settings()

func _toggle_pause() -> void:
	if benchmark: return
	frozen = not frozen
	_apply_settings()

func _street_view() -> void:
	if benchmark: return
	anchor = Vector3.ZERO
	yaw = 1.15
	pitch = .18
	distance = 12.0
	_update_camera()

func _overview() -> void:
	if benchmark: return
	_set_overview()

func _set_overview() -> void:
	anchor = Vector3.ZERO
	yaw = .75
	pitch = .84
	distance = 105.0
	_update_camera()

func _update_camera() -> void:
	var offset := Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance
	camera.position = anchor+offset
	camera.look_at(anchor+Vector3.UP*.8)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_RIGHT and not event.pressed:
		dragging = false

func _unhandled_input(event: InputEvent) -> void:
	if benchmark: return
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_RIGHT: dragging = event.pressed
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			distance = clampf(distance*(.88 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.14),4.5,150.0)
			_update_camera()
	if event is InputEventMouseMotion and dragging:
		yaw -= event.relative.x*.005
		pitch = clampf(pitch+event.relative.y*.005,.08,1.48)
		_update_camera()
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_1,KEY_2,KEY_3,KEY_4,KEY_5]: _set_count(COUNTS[event.keycode-KEY_1])
		elif event.keycode==KEY_O: _toggle_mode()
		elif event.keycode==KEY_P: _toggle_pause()
		elif event.keycode==KEY_L: _cycle_lod()

func _process(delta: float) -> void:
	if not ready_to_run: return
	var now := Time.get_ticks_usec()
	var real_delta := maxf(float(now-last_frame_us)/1000000.0,.000001)
	last_frame_us = now
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT): dragging = false
	if not benchmark:
		var move := Vector3(
			(1.0 if Input.is_physical_key_pressed(KEY_D) else 0.0)-(1.0 if Input.is_physical_key_pressed(KEY_A) else 0.0),
			(1.0 if Input.is_physical_key_pressed(KEY_E) else 0.0)-(1.0 if Input.is_physical_key_pressed(KEY_Q) else 0.0),
			(1.0 if Input.is_physical_key_pressed(KEY_S) else 0.0)-(1.0 if Input.is_physical_key_pressed(KEY_W) else 0.0))
		if move.length_squared()>0:
			anchor += move.normalized().rotated(Vector3.UP,yaw)*delta*18.0
			anchor = anchor.clamp(Vector3(-35,-1,-85),Vector3(35,25,85))
			_update_camera()
	if not frozen: elapsed += real_delta
	refresh += real_delta
	# Compare identical path motion and update rate in both modes.
	if refresh>=1.0/30.0:
		refresh = 0.0
		_render_traffic()
	frames += 1
	frame_seconds += real_delta
	stats_time += real_delta
	if stats_time>=.5:
		displayed_fps = float(frames)/maxf(frame_seconds,.001)
		frames = 0
		frame_seconds = 0.0
		stats_time = 0.0
		_show_stats()
	if benchmark: _benchmark_tick(real_delta)

func _render_traffic() -> void:
	lod_counts.fill(0)
	for i in range(count):
		var lane := i%LANES
		var row := int(i/LANES)
		var lane_count := int((count+LANES-1-lane)/LANES)
		var direction := 1.0 if lane<4 else -1.0
		var z := fposmod(float(row)*TRACK/float(maxi(lane_count,1))+float(lane)*2.7+elapsed*7.0*direction,TRACK)-TRACK*.5
		var x := (float(lane)-3.5)*3.3
		var basis := Basis(Vector3.UP,PI if direction>0.0 else 0.0)
		var t := Transform3D(basis,Vector3(x,0,z))
		car_transforms[i] = t
		var tier := 0
		if optimized:
			var d := camera.position.distance_to(t.origin)
			var previous := car_tiers[i]
			if previous<0:
				for cutoff in LOD_DIST:
					if d>cutoff: tier += 1
			else:
				tier = previous
				while tier<3 and d>float(LOD_DIST[tier])+LOD_HYSTERESIS: tier += 1
				while tier>0 and d<float(LOD_DIST[tier-1])-LOD_HYSTERESIS: tier -= 1
		if optimized and forced_lod>=0: tier = forced_lod
		car_tiers[i] = tier
		lod_counts[tier] += 1
	var used := PackedInt32Array([0,0,0,0])
	var wheel_rotation := Basis(Vector3.RIGHT,-fposmod(elapsed*7.0/RADIUS,TAU))
	for i in range(count):
		var t: Transform3D = car_transforms[i]
		if optimized:
			var tier := car_tiers[i]
			var idx := used[tier]
			var body_batch: MultiMeshInstance3D = batches[tier][0]
			body_batch.multimesh.set_instance_transform(idx,t)
			for j in range(4):
				var wheel_batch: MultiMeshInstance3D = batches[tier][j+1]
				var wheel_basis := wheel_rotation if tier<2 else Basis.IDENTITY
				wheel_batch.multimesh.set_instance_transform(idx,t*Transform3D(wheel_basis,wheel_centers[j]))
			used[tier] += 1
		else:
			normal_cars[i].transform = t
			for wheel in normal_wheels[i]:
				wheel.basis = wheel_rotation
	if optimized:
		for tier in range(4):
			for batch in batches[tier]:
				batch.multimesh.visible_instance_count = used[tier]

func _assigned_triangles() -> int:
	var result := 0
	for i in range(4): result += triangles[i]*lod_counts[i]
	return result

func _show_stats() -> void:
	var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var prim := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var ram := Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.0
	var vram := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.0
	stats.text = "%d vehículos · %.1f FPS · %.1f ms\nLOD 0 / 1 / 2 / 3: %d / %d / %d / %d\nTriángulos asignados: %d\nPrimitivas renderizadas: %d\nDraw calls: %d\nRAM del motor: %.1f MB · VRAM: %s\nTriángulos por LOD: %d / %d / %d / %d\nCarga %d ms · Preparación %d ms" % [count,displayed_fps,1000.0/maxf(displayed_fps,.01),lod_counts[0],lod_counts[1],lod_counts[2],lod_counts[3],_assigned_triangles(),prim,draws,ram,("%.1f MB"%vram if vram>0.0 else "N/D"),triangles[0],triangles[1],triangles[2],triangles[3],load_ms,build_ms]

func _start_benchmark() -> void:
	if not ready_to_run or benchmark: return
	benchmark = true
	forced_lod = -1
	lod_button.text = "LOD: automático"
	bench_previous_frozen = frozen
	frozen = false
	bench_index = 0
	bench_rows = ["vehiculos,modo,fps_promedio,fps_1pct_lento,ms_promedio,triangulos_asignados,primitivas_promedio,draw_calls_promedio,ram_motor_mb,vram_mb"]
	_set_overview()
	run_button.disabled = true
	_begin_case()

func _begin_case() -> void:
	count = COUNTS[int(bench_index/2)]
	optimized = bench_index%2==1
	elapsed = 0.0
	bench_elapsed = 0.0
	bench_frames.clear()
	bench_triangles = 0.0
	bench_draws = 0.0
	bench_primitives = 0.0
	bench_samples = 0
	bench_ram = 0.0
	bench_vram = 0.0
	_apply_settings()
	frames = 0
	frame_seconds = 0.0
	stats_time = 0.0
	displayed_fps = 0.0
	stats.text = "%d vehículos · estabilizando medición...\nLOD 0 / 1 / 2 / 3: %d / %d / %d / %d\nTriángulos asignados: %d" % [count,lod_counts[0],lod_counts[1],lod_counts[2],lod_counts[3],_assigned_triangles()]
	last_frame_us = Time.get_ticks_usec()
	message.text = "Benchmark %d/10 · %d carros · %s" % [bench_index+1,count,"optimizado" if optimized else "sin optimizar"]

func _benchmark_tick(delta: float) -> void:
	bench_elapsed += delta
	# Identical fixed camera and moving traffic; each case restarts at the same phase.
	if bench_elapsed<2.0: return
	bench_frames.append(delta)
	bench_triangles += _assigned_triangles()
	bench_draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	bench_primitives += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	bench_ram += Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.0
	bench_vram += Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.0
	bench_samples += 1
	if bench_elapsed<7.0: return
	var sum := 0.0
	for value in bench_frames: sum += value
	bench_frames.sort()
	var slow_count := maxi(1,ceili(float(bench_frames.size())*.01))
	var slow_sum := 0.0
	for i in range(slow_count): slow_sum += bench_frames[bench_frames.size()-1-i]
	var fps := float(bench_frames.size())/maxf(sum,.001)
	var low := float(slow_count)/maxf(slow_sum,.001)
	bench_rows.append("%d,%s,%.2f,%.2f,%.2f,%d,%d,%d,%.2f,%s" % [count,"optimizado" if optimized else "base",fps,low,sum*1000.0/float(bench_frames.size()),roundi(bench_triangles/bench_samples),roundi(bench_primitives/bench_samples),roundi(bench_draws/bench_samples),bench_ram/bench_samples,("%.2f"%(bench_vram/bench_samples) if bench_vram>0.0 else "N/D")])
	bench_index += 1
	if bench_index<10:
		_begin_case()
		return
	benchmark = false
	frozen = bench_previous_frozen
	run_button.disabled = false
	var folder := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if folder.is_empty(): folder = OS.get_user_data_dir()
	var path := folder.path_join("MyCity_Traffic_"+str(int(Time.get_unix_time_from_system()))+".csv")
	var file := FileAccess.open(path,FileAccess.WRITE)
	if file!=null:
		file.store_string("\n".join(bench_rows)+"\n")
		file.close()
		message.text = "Benchmark terminado. CSV: "+path.get_file()
	else:
		message.text = "No se pudo guardar el CSV. Resultados en consola."
	print("\n".join(bench_rows))
	_apply_settings()
