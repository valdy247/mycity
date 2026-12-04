extends SceneTree
const Palette = preload("res://city_palette_batch.gd")
const World = preload("res://cuba_world.gd")
var failures := 0
func check(ok: bool,label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL palette batch: ",label)
func _initialize() -> void: _run.call_deferred()
func _view(material: StandardMaterial3D,color: Color,batched: bool,vertex_paint: bool=false) -> SubViewport:
	var view := SubViewport.new()
	view.size = Vector2i(64,64)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var camera := Camera3D.new()
	view.add_child(camera)
	camera.position.z = 3
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.0
	var mesh := BoxMesh.new()
	if batched:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = 1
		mm.set_instance_transform(0,Transform3D.IDENTITY)
		mm.set_instance_color(0,color)
		var visual := MultiMeshInstance3D.new()
		visual.multimesh = mm
		visual.material_override = material
		view.add_child(visual)
	else:
		var visual := MeshInstance3D.new()
		if vertex_paint:
			var arrays := mesh.surface_get_arrays(0)
			var colors := PackedColorArray()
			colors.resize(arrays[Mesh.ARRAY_VERTEX].size())
			colors.fill(color)
			arrays[Mesh.ARRAY_COLOR] = colors
			var painted := ArrayMesh.new()
			painted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			visual.mesh = painted
		else:
			visual.mesh = mesh
		visual.material_override = material
		view.add_child(visual)
	return view
func _run() -> void:
	var palette := Palette.new()
	var first := StandardMaterial3D.new()
	first.albedo_color = Color("#427aaf")
	first.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var second := first.duplicate() as StandardMaterial3D
	second.albedo_color = Color("#aa7651")
	var a := palette.paint(first)
	var b := palette.paint(second)
	check(a.material==b.material,"different paints share identical render state")
	check(a.color==first.albedo_color and b.color==second.albedo_color,"source paint remains exact")
	var lit := first.duplicate() as StandardMaterial3D
	lit.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	var changed := lit.duplicate() as StandardMaterial3D
	changed.roughness = .23
	check(palette.paint(changed).material!=palette.paint(lit).material,"different roughness never merges")
	changed.emission = Color.RED
	check(palette.paint(changed).material==changed,"dynamic/emissive materials remain independent")
	var world := World.new()
	root.add_child(world)
	world.set_process(false)
	world._cube(Vector3.ZERO,Vector3.ONE,first,0.0,true)
	world._cube(Vector3(2,0,0),Vector3.ONE,second,0.0,true)
	check(world.box_groups.size()==1,"box draw calls coalesce across colors")
	var item: Dictionary = world.box_groups.values()[0]
	check(item.colors.size()==2 and item.colors[0]==first.albedo_color and item.colors[1]==second.albedo_color,"batch carries both authored colors")
	var visual := world._create_city_box_batch(item)
	check(visual.multimesh.use_colors and visual.multimesh.instance_count==2,"MultiMesh color channel is active")
	world._compiled_material_table()
	var restored := world._compiled_restore_materials(world.compiled_materials)
	var index := world._compiled_id(item.material)
	check(index>=0 and restored[index].vertex_color_use_as_albedo and restored[index].vertex_color_is_srgb,"compiled cache retains vertex color decoding")
	var details := world._compiled_details_snapshot({Vector2i.ZERO:{"items":[item]}})
	check(details.size()==1 and details[0].colors==item.colors,"deferred cache retains exact per-instance paints")
	world.free()
	if DisplayServer.get_name()!="headless":
		var textured := first.duplicate() as StandardMaterial3D
		var image := Image.create(4,4,false,Image.FORMAT_RGB8)
		image.fill(Color("#baa895"))
		image.set_pixel(2,2,Color("#dfcfb0"))
		textured.albedo_texture = ImageTexture.create_from_image(image)
		for source in [first,second,textured]:
			var paint := palette.paint(source)
			var original := _view(source,Color.WHITE,false)
			var merged := _view(paint.material,paint.color,true)
			var wall := _view(paint.material,paint.color,false,true)
			await process_frame
			await RenderingServer.frame_post_draw
			var x := original.get_texture().get_image()
			var y := merged.get_texture().get_image()
			var z := wall.get_texture().get_image()
			var delta := 0.0
			for pixel in [Vector2i(25,25),Vector2i(32,32),Vector2i(38,38)]:
				var c := x.get_pixelv(pixel)
				var d := y.get_pixelv(pixel)
				delta = maxf(delta,maxf(absf(c.r-d.r),maxf(absf(c.g-d.g),absf(c.b-d.b))))
				var e := z.get_pixelv(pixel)
				delta = maxf(delta,maxf(absf(c.r-e.r),maxf(absf(c.g-e.g),absf(c.b-e.b))))
			check(delta<=3.0/255.0,"rendered color matches source within 3/255: "+str(delta))
			original.free()
			merged.free()
			wall.free()
	print("City palette batching: ","PASS" if failures==0 else "FAIL"," | failures=",failures," | renderer=",DisplayServer.get_name())
	quit(0 if failures==0 else 1)
