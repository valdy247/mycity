extends SceneTree
# A view of the actual city generator and map. No mission, character controller,
# terrain approximation or replacement street is created by this review script.
const World = preload("res://cuba_world.gd")
const Builder = preload("res://city_builder.gd")
const FreeCamera = preload("res://review_free_camera.gd")
const NODE_IDS := ["258610915","7352251074","2402002946","2924689069","2924689068","2924689070","258610916","327550968","258610917","7745279105","7745279106","9872311347","2402002949","7745279107","2924689071","258610918","2924689072","471548210"]
const BUILDING_IDS := ["408213199","408213196","578108825","578108833","578108832","578108831","578108830","578108828","578108827","578108826","656857810","656857811","656857812","656857813","656857814","656857805","656857804","656857803","578271672","578271671","578271670","578665349","578665350","578665348","656857786","656857785","656857802","656857800","656857797","656857796","656857795","668462335","668462334","668462333"]
var world
var camera: Camera3D
var caption: Label
var path: Array[Vector3] = []
var path_length := 0.0
var view_index := 0
var variant := "candidate"
var ready_for_input := false
var measuring := false
var warmup := 0.0
var previous_usec := 0
var samples: Array[float] = []
var geometry_before: Dictionary

class Controls extends Node:
	var select: Callable
	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode>=KEY_1 and event.keycode<=KEY_5: select.call(int(event.keycode-KEY_1))
			elif event.keycode==KEY_ESCAPE: get_tree().quit()

func _initialize() -> void:
	_run.call_deferred()

func _argument(prefix: String,default_value: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(prefix): return argument.trim_prefix(prefix)
	return default_value

func _geometry_signature() -> Dictionary:
	var streets: Array = []
	for road in world.geography.roads:
		streets.append([String(road.a_id),String(road.b_id),road.a,road.b,float(road.width)])
	return {"points":hash(var_to_bytes(world.geography.points)),"roads":hash(var_to_bytes(streets)),"road_count":streets.size(),"osm_sha256":FileAccess.get_sha256("res://pilar_atares_v2.osm")}

func _run() -> void:
	variant = _argument("--variant=","candidate")
	root.title = "MyCity · Monte entre Matadero y Pila"
	world = World.new()
	if not world.load_map():
		_fail("No se pudo cargar el mapa OSM actual")
		return
	geometry_before = _geometry_signature()
	for id in NODE_IDS:
		if not world.geography.points.has(id):
			_fail("Falta el nodo del tramo "+id)
			return
		path.append(world.geography.points[id])
	for index in range(path.size()-1): path_length += path[index].distance_to(path[index+1])
	root.add_child(world)
	var builder := Builder.new()
	root.add_child(builder)
	world.havana_textures.set_quality(0)
	world.setup(builder)
	if _geometry_signature()!=geometry_before:
		_fail("La generación cambió el eje o ancho de las calles")
		return
	var report := _integration_report()
	if variant=="candidate" and not report.has("module"):
		_fail("El módulo Monte-Pila no está integrado en esta copia")
		return
	if variant=="candidate" and OS.get_cmdline_user_args().has("--validate-only"):
		report["full_world_arcades"] = await _validate_arcades()
		if not report.full_world_arcades.blocked.is_empty():
			_write_json("user://monte_pila_validation.json",{"variant":variant,"streets":geometry_before,"integration":report})
			_fail("Un portal nuevo tiene obstáculos: "+JSON.stringify(report.full_world_arcades.blocked))
			return
	_write_json("user://monte_pila_validation.json",{"variant":variant,"streets":geometry_before,"length_m":path_length,"integration":report})
	if OS.get_cmdline_user_args().has("--validate-only"):
		print("MONTE PILA CPU VALIDATION | ",JSON.stringify({"variant":variant,"streets":geometry_before,"length_m":path_length,"integration":report,"profile":OS.get_user_data_dir()}))
		_write_json("user://monte_pila_validation.json",{"variant":variant,"streets":geometry_before,"length_m":path_length,"integration":report})
		quit(0)
		return
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#b4cedc")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#eef0e8")
	environment.environment.ambient_light_energy = .70
	root.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52,-32,0)
	sun.light_color = Color("#fff5dc")
	sun.light_energy = 1.0
	sun.shadow_enabled = false
	root.add_child(sun)
	camera = FreeCamera.new()
	camera.fov = 55
	camera.far = 850
	root.add_child(camera)
	camera.make_current()
	var layer := CanvasLayer.new()
	root.add_child(layer)
	caption = Label.new()
	caption.position = Vector2(12,10)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.add_theme_font_size_override("font_size",16)
	caption.add_theme_color_override("font_color",Color("#fff5df"))
	caption.add_theme_color_override("font_outline_color",Color("#152332"))
	caption.add_theme_constant_override("outline_size",6)
	layer.add_child(caption)
	var controls := Controls.new()
	controls.select = _select_view
	root.add_child(controls)
	var requested := clampi(int(_argument("--view=","1"))-1,0,4)
	_show_view(requested)
	var benchmark := OS.get_cmdline_user_args().has("--benchmark")
	Engine.max_fps = 0 if benchmark else 60
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED if benchmark else DisplayServer.VSYNC_ENABLED)
	print("MONTE PILA READY | ",JSON.stringify({"variant":variant,"length_m":path_length,"streets":geometry_before,"integration":report,"profile":OS.get_user_data_dir(),"view":requested+1}))
	if OS.get_cmdline_user_args().has("--capture-all"):
		if not await _capture_all(): return
		_show_view(requested)
		if not benchmark:
			quit(0)
			return
	ready_for_input = true
	if benchmark:
		await _settle_details()
		warmup = 0.0
		previous_usec = 0
		measuring = true

func _point(station: float,height: float=0.0,across: float=0.0) -> Vector3:
	var remaining := clampf(station,0.0,path_length)
	for index in range(path.size()-1):
		var a := path[index]
		var b := path[index+1]
		var length := a.distance_to(b)
		if remaining<=length or index==path.size()-2:
			var axis := (b-a).normalized()
			return a.lerp(b,clampf(remaining/length,0.0,1.0))+Vector3(-axis.z,0,axis.x)*across+Vector3.UP*height
		remaining -= length
	return path.back()+Vector3.UP*height

func _show_view(index: int) -> void:
	view_index = clampi(index,0,4)
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	var positions := [_point(0,1.85),_point(87,1.85),_point(path_length,1.85),_point(12,1.70,-7.10),_point(path_length*.5)+Vector3(-175,215,160)]
	var targets := [_point(45,3.0),_point(132,3.1),_point(path_length-60,3.4),_point(34,4.0,-9.5),_point(path_length*.5,3.0)]
	camera.position = positions[view_index]
	camera.look_at(targets[view_index])
	world._detail_stream_update(camera.position)
	caption.text = "MONTE · MATADERO → PILA · %s\n1 Matadero · 2 Estévez · 3 Pila · 4 A pie · 5 Aérea\nWASD volar · E/Espacio subir · Q/Ctrl bajar · Shift rápido\nClic derecho: mirar · Rueda: velocidad · Esc: soltar/salir" % ("ANTES" if variant=="baseline" else "REFERENCIAS REALES")

func _select_view(index: int) -> void:
	if ready_for_input and not measuring: _show_view(index)

func _settle_details() -> void:
	for frame in range(240):
		await process_frame
		if frame>=10 and world.detail_stream_pending.is_empty(): break
	await RenderingServer.frame_post_draw

func _capture_all() -> bool:
	for index in range(5):
		_show_view(index)
		await _settle_details()
		var path_name := "user://monte_pila_%s_view_%d.png" % [variant,index+1]
		var error := root.get_texture().get_image().save_png(path_name)
		if error!=OK:
			_fail("No se pudo guardar la captura: "+str(error))
			return false
		print("MONTE PILA CAPTURE | ",ProjectSettings.globalize_path(path_name))
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 335.0
	camera.position = _point(path_length*.5,400.0)
	camera.look_at(_point(path_length*.5),Vector3.FORWARD)
	caption.text = "MONTE · MATADERO → PILA · MAPA CENITAL\n%s · Calle y parcelas actuales" % ("ANTES" if variant=="baseline" else "REFERENCIAS REALES")
	await _settle_details()
	var map_path := "user://monte_pila_%s_map.png" % variant
	var map_error := root.get_texture().get_image().save_png(map_path)
	if map_error!=OK:
		_fail("No se pudo guardar el mapa: "+str(map_error))
		return false
	print("MONTE PILA CAPTURE | ",ProjectSettings.globalize_path(map_path))
	return true

func _integration_report() -> Dictionary:
	var report := {"profiled_buildings":[],"door_count":world.npc_doorways.size(),"kept_footprints":world.kept_footprints.size(),"legacy_buildings":{}}
	var footprints := {}
	for fp in world.kept_footprints:
		var id := String(fp.id)
		if not BUILDING_IDS.has(id): continue
		var polygon: Array = []
		for point in fp.poly: polygon.append([point.x,point.y])
		footprints[id] = polygon
	report["block_footprints"] = footprints
	for id in ["578108825","578108833","578108832","578108831","578108830"]:
		if not world.editable_buildings.has(id): continue
		var building: Dictionary = world.editable_buildings[id]
		var entry := {"height":float(building.height),"doors":[]}
		for door in world.npc_doorways:
			var threshold: Vector3 = door.threshold
			if Geometry2D.is_point_in_polygon(Vector2(threshold.x,threshold.z),building.poly):
				var n: Vector3 = door.normal
				entry.doors.append({"threshold":[threshold.x,threshold.y,threshold.z],"normal":[n.x,n.y,n.z],"kind":String(door.kind),"width":float(door.width)})
		report.legacy_buildings[id] = entry
	var home: Dictionary = world._photo_home_target(world.geography.project(23.1223007,-82.3668138))
	if not home.is_empty():
		var threshold: Vector3 = home.door
		var nearest: Dictionary = {}
		var distance := INF
		for door in world.npc_doorways:
			var gap: float = threshold.distance_to(door.threshold)
			if gap<distance: distance = gap; nearest = door
		report["home"] = {"id":String(home.id),"threshold":[threshold.x,threshold.y,threshold.z],"nearest_npc_distance_m":distance,"nearest_npc_kind":String(nearest.get("kind",""))}
	for id in world.editable_buildings:
		var item: Dictionary = world.editable_buildings[id]
		if String(item.get("facade_profile","")).begins_with("monte_pila_matadero"):
			report.profiled_buildings.append({"id":String(id),"profile":item.facade_profile})
	for property in world.real_facades.get_property_list():
		if String(property.name)=="monte_block":
			var module = world.real_facades.get("monte_block")
			if module!=null and module.has_method("report"): report["module"] = module.report()
	return report

func _write_json(path_name: String,value: Dictionary) -> void:
	var file := FileAccess.open(path_name,FileAccess.WRITE)
	if file!=null: file.store_string(JSON.stringify(value,"  "))

func _validate_arcades() -> Dictionary:
	await physics_frame
	await physics_frame
	var result := {"runs":0,"probes":0,"blocked":[]}
	var module = world.real_facades.get("monte_block")
	var capsule := CapsuleShape3D.new()
	capsule.radius = .27
	capsule.height = 1.55
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = 1
	for fp in world.kept_footprints:
		if not String(fp.id) in BUILDING_IDS: continue
		var plan: Dictionary = module.make_plan(fp)
		if plan.is_empty() or float(plan.depth)<=.1: continue
		for face in plan.faces:
			var a: Vector3 = face.a
			var b: Vector3 = face.b
			var t := (b-a).normalized()
			var n: Vector3 = face.normal
			var length := a.distance_to(b)
			var count := maxi(2,ceili((length-1.7)/.35))
			var blocked := false
			for index in range(count+1):
				query.transform = Transform3D(Basis.IDENTITY,a+t*lerpf(.85,length-.85,float(index)/count)-n*((float(plan.depth)+.70)*.5)+Vector3.UP*.82)
				if not world.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty(): blocked = true
				result.probes += 1
			result.runs += 1
			if blocked: result.blocked.append(String(fp.id))
	return result

func _process(delta: float) -> bool:
	if not measuring: return false
	warmup += delta
	var now := Time.get_ticks_usec()
	if warmup>3.0 and previous_usec>0: samples.append(float(now-previous_usec)/1000.0)
	previous_usec = now
	if samples.size()<180: return false
	measuring = false
	var total := 0.0
	for sample in samples: total += sample
	samples.sort()
	var result := {"scope":"actual_mapped_city_fixed_view","variant":variant,"view":view_index+1,"frames":samples.size(),"mean_ms":total/samples.size(),"p95_ms":samples[ceili(samples.size()*.95)-1],"draws":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),"memory_static_bytes":Performance.get_monitor(Performance.MEMORY_STATIC)}
	_write_json("user://monte_pila_benchmark.json",result)
	print("MONTE PILA BENCHMARK | ",JSON.stringify(result))
	quit(0)
	return false

func _fail(message: String) -> void:
	printerr("MONTE PILA REVIEW ERROR | ",message)
	quit(1)
