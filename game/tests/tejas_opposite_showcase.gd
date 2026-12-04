extends SceneTree
const World = preload("res://cuba_world.gd")
const Module = preload("res://tejas_opposite_facade.gd")
var world
var camera: Camera3D
func _initialize() -> void: run.call_deferred()
func run() -> void:
	world = World.new()
	if not world.load_map(): quit(1); return
	world._load_map_edits()
	root.add_child(world)
	world.havana_textures.set_quality(0)
	world.real_facades.city = world
	for id in Module.IDS: world.real_facades.selected[id] = "opposite_tejas"
	for fp in world.geography.footprints:
		if not String(fp.id) in Module.IDS: continue
		var front := Module.new()
		front.city = world
		var plan: Dictionary = front.build(fp,Vector2i(floori(fp.center.x/96),floori(fp.center.z/96)))
		print("SHOWCASE PARTS | ",fp.id," | tanks=",plan.get("tanks")," | boxes=",plan.get("boxes")," | upper=",plan.get("upper"))
	world._flush_city_boxes()
	world._flush_footprints()
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(150,150)
	floor_mesh.mesh = plane
	floor_mesh.position = Vector3(-380,-.03,400)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#66685f")
	floor_mesh.material_override = mat
	root.add_child(floor_mesh)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#8dbfda")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = .72
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45,-35,0)
	root.add_child(sun)
	camera = Camera3D.new()
	camera.fov = 50
	root.add_child(camera)
	camera.position = Vector3(-408,2.5,410)
	camera.look_at(Vector3(-379,5.0,403))
	camera.make_current()
	world._detail_stream_update(camera.position)
	for i in range(8): await process_frame
	await RenderingServer.frame_post_draw
	var path := OS.get_user_data_dir()+"/tejas_opposite_showcase.png"
	root.get_texture().get_image().save_png(path)
	print("OPPOSITE SHOWCASE: ",path)
	quit(0)
