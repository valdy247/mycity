extends SceneTree
# Visual/physics regression for the real mapped row, isolated from player data.
# Run with a project using MyCityReview/BuildingReview as its custom user dir.
# Optional user arg: --control-world=C:/path/to/older/cuba_world.gd.
const World = preload("res://cuba_world.gd")
const IDS := ["578108825","578108833","578108832","578108831","578108830"]
var world: Node3D
var camera: Camera3D
var view: SubViewport
var failures := 0
var control := false
var output := "user://photo_building_review"
var measurements: Array = []
func _initialize() -> void:
	root.hide()
	_run.call_deferred()
func check(ok: bool,message: String) -> void:
	print("BUILDING CHECK | ",message," | ",ok)
	if not ok: failures += 1
func _capture(label: String,front: Dictionary,wide: bool=false) -> void:
	var mid: Vector3 = front.mid
	var n: Vector3 = front.normal
	camera.position = mid+n*(26.0 if wide else 12.0)+Vector3.UP*(6.5 if wide else 4.5)
	camera.look_at(mid+Vector3.UP*4.6)
	await process_frame
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	check(image!=null and image.save_png(output.path_join(label+".png"))==OK,"render "+label)
func _run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").ends_with("/MyCityReview/BuildingReview"):
		printerr("REFUSED: isolated BuildingReview profile required")
		quit(1)
		return
	if DisplayServer.get_name()=="headless":
		printerr("REFUSED: real renderer required")
		quit(1)
		return
	for arg in OS.get_cmdline_user_args():
		if String(arg).begins_with("--control-world="):
			var script := GDScript.new()
			script.source_code = FileAccess.get_file_as_string(String(arg).trim_prefix("--control-world="))
			if script.reload()!=OK: quit(1); return
			world = script.new()
			control = true
	output += "_before" if control else "_after"
	DirAccess.make_dir_recursive_absolute(output)
	if world==null: world = World.new()
	if not world.load_map(): quit(1); return
	view = SubViewport.new()
	view.size = Vector2i(1280,720)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	view.add_child(world)
	world.set_process(false)
	world._load_map_edits()
	world.real_facades.monte_block.prepare(world)
	var pin: Vector3 = world.geography.project(23.1223007,-82.3668138)
	world.photo_home_plan = world._photo_home_target(pin)
	var expected_neighbors: Dictionary = world._photo_neighbor_targets(world.photo_home_plan,IDS[0])
	var keep: Array = []
	for fp in world.geography.footprints:
		if String(fp.id) in IDS: keep.append(fp)
	world.geography.footprints = keep
	world._make_mapped_buildings(pin)
	for id in IDS:
		check(world.editable_buildings.has(id),"rendered OSM "+id)
		if not world.editable_buildings.has(id): continue
		var record: Dictionary = world.editable_buildings[id]
		var front: Dictionary = record.front
		var width := Vector3(front.a).distance_to(front.b)
		measurements.append({"id":id,"width":width,"height":record.height})
		if not control:
			if id==IDS[0]: check(absf(width-5.8367085)<.001,"home frontage unchanged")
			else: check(record.poly==expected_neighbors[id].poly,"rendered envelope uses the safe continuous outline "+id)
			if id==IDS[1]: check(width>11.0 and width<11.3,"Alborada full width")
			if id==IDS[2]: check(width>12.0 and width<12.5,"celeste full width")
	world._flush_city_boxes()
	world._flush_monte_columns()
	world._flush_footprints()
	for entry in world.detail_stream_tiles.values():
		for item in entry.items: entry.nodes.append(world._create_city_box_batch(item))
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#aac7d9")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = .65
	view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55,-35,0)
	view.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(160,110)
	ground.mesh = plane
	ground.position = pin-Vector3.UP*.025
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("#777a75")
	ground.material_override = paint
	view.add_child(ground)
	camera = Camera3D.new()
	camera.fov = 75
	camera.far = 200
	view.add_child(camera)
	await physics_frame
	await physics_frame
	for id in IDS:
		if not world.editable_buildings.has(id): continue
		var front: Dictionary = world.editable_buildings[id].front
		await _capture(id,front)
		if not control and id!=IDS[0]:
			var capsule := CapsuleShape3D.new()
			capsule.height = 1.6
			capsule.radius = .28
			for i in range(1,10):
				var p: Vector3 = Vector3(front.a).lerp(front.b,float(i)/10.0)-Vector3(front.normal)*1.5+Vector3.UP
				var query := PhysicsShapeQueryParameters3D.new()
				query.shape = capsule
				query.transform = Transform3D(Basis.IDENTITY,p)
				query.collision_mask = 1
				check(world.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty(),"clear portal capsule "+id+" sample "+str(i))
	await _capture("row",world.editable_buildings[IDS[2]].front,true)
	var file := FileAccess.open(output.path_join("result.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"control":control,"failures":failures,"measurements":measurements},"\t"))
	file.close()
	print("BUILDINGS REVIEW COMPLETE | failures=",failures," | ",ProjectSettings.globalize_path(output))
	quit(0 if failures==0 else 1)
