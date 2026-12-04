extends SceneTree
# Eight fixed diagnostic views of the three photo-specific lots. Use an isolated
# review project/profile; this script never starts a mission or edits the map.
const World = preload("res://cuba_world.gd")
const Facade = preload("res://tejas_opposite_facade.gd")
var world
var camera: Camera3D

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.title = "MyCity · Tejas structural review"
	root.size = Vector2i(640,480)
	world = World.new()
	if not world.load_map():
		printerr("TEJAS ORBIT ERROR: local map unavailable")
		world.free()
		quit(1)
		return
	world._load_map_edits()
	root.add_child(world)
	world.havana_textures.set_quality(0)
	world.real_facades.city = world
	for id in Facade.IDS:
		world.real_facades.selected[id] = "opposite_tejas"
	var built := 0
	for fp in world.geography.footprints:
		if not String(fp.id) in Facade.IDS: continue
		var tile := Vector2i(floori(fp.center.x/96.0),floori(fp.center.z/96.0))
		if not world.real_facades.build(fp,tile):
			printerr("TEJAS ORBIT ERROR: facade build failed ",fp.id)
			quit(1)
			return
		built += 1
	if built!=3:
		printerr("TEJAS ORBIT ERROR: expected three lots, built ",built)
		quit(1)
		return
	world._flush_city_boxes()
	world._flush_footprints()
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(150,150)
	floor_mesh.mesh = plane
	floor_mesh.position = Vector3(-380,-.03,400)
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("#66685f")
	floor_mesh.material_override = floor_material
	root.add_child(floor_mesh)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#8dbfda")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = .72
	root.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45,-35,0)
	root.add_child(sun)
	camera = Camera3D.new()
	camera.far = 200.0
	root.add_child(camera)
	camera.make_current()
	Engine.max_fps = 60
	var views := [
		["front",Vector3(-408,2.5,410),Vector3(-379,5.0,403),50.0],
		["monte",Vector3(-401,7.0,378),Vector3(-379,5.0,393),50.0],
		["rear",Vector3(-350,9.5,400),Vector3(-378,5.5,402),50.0],
		["roof",Vector3(-382,32,404),Vector3(-380,1.0,403),50.0],
		["traditional_seam",Vector3(-389,12.3,387),Vector3(-382,7.2,395),45.0],
		["porch",Vector3(-391,1.65,399.8),Vector3(-386.5,3.9,396.2),65.0],
		["adjunto",Vector3(-402,10,407),Vector3(-389,1.8,402),50.0],
		["pedestrian_close",Vector3(-395,2.4,404),Vector3(-388,1.9,401),50.0]
	]
	for i in range(views.size()):
		var view: Array = views[i]
		camera.fov = float(view[3])
		camera.position = view[1]
		camera.look_at(view[2])
		world._detail_stream_update(camera.position)
		# Activate all nearby declared details before the fixed snapshots.
		for key in world.detail_stream_pending:
			var entry: Dictionary = world.detail_stream_tiles[key]
			while int(entry.next)<entry.items.size():
				entry.nodes.append(world._create_city_box_batch(entry.items[int(entry.next)]))
				entry.next = int(entry.next)+1
		world.detail_stream_pending.clear()
		for frame in range(6): await process_frame
		await RenderingServer.frame_post_draw
		var path := "user://tejas_orbit_%d.png" % i
		var error := root.get_texture().get_image().save_png(path)
		if error!=OK:
			printerr("TEJAS ORBIT ERROR: capture ",i," failed: ",error)
			quit(1)
			return
		print("TEJAS ORBIT ",i," ",view[0]," | ",ProjectSettings.globalize_path(path))
	quit(0)
